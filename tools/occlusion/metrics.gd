extends RefCounted
## 遮擋量測（NE-550）：比對「角色單獨畫」與「全部一起畫」兩張識別色圖，算出角色每一段被誰蓋住多少，再依
## data/staging/occlusion_rules.json 的門檻判斷問題。只看畫面內（黑邊之間）的像素。

const IdPass := preload("res://tools/occlusion/id_pass.gd")


## solo：只畫這個角色的識別色圖；ids：全部一起畫的識別色圖（兩張同尺寸 RGBA8）。rect：要看的範圍（已夾在畫面內）。
## 回傳 {total, region_total[5], occluders: {key: {mark, id, count, region[5], box}}, box, columns, rows}。
static func measure(solo: Image, ids: Image, rect: Rect2i, actor_id: int) -> Dictionary:
	var width := solo.get_width()
	var a := solo.get_data()
	var b := ids.get_data()
	var region_total := PackedInt32Array([0, 0, 0, 0, 0])
	var occluders := {}
	var columns := PackedInt32Array()
	columns.resize(rect.size.x)
	var rows := PackedInt32Array()
	rows.resize(rect.size.y)
	var low := Vector2i(1 << 30, 1 << 30)
	var high := Vector2i(-1, -1)
	var total := 0
	for y in range(rect.position.y, rect.end.y):
		var row := (y * width) * 4
		for x in range(rect.position.x, rect.end.x):
			var i := row + x * 4
			if a[i + 2] != IdPass.ACTOR_MARK or a[i] != actor_id:
				continue
			var region := clampi(a[i + 1], 0, 4)
			total += 1
			region_total[region] += 1
			low = Vector2i(mini(low.x, x), mini(low.y, y))
			high = Vector2i(maxi(high.x, x), maxi(high.y, y))
			if b[i] == actor_id and b[i + 2] == IdPass.ACTOR_MARK:
				columns[x - rect.position.x] += 1
				rows[y - rect.position.y] += 1
				continue
			var mark := int(b[i + 2])
			var key := (mark << 8) | int(b[i])
			if not (mark == IdPass.ACTOR_MARK or mark == IdPass.LAYER_MARK):
				key = 0  # 讀不出是誰：沒登記的畫面
			var entry: Dictionary = occluders.get(key, {})
			if entry.is_empty():
				entry = {"mark": mark if key != 0 else 0, "id": int(b[i]) if key != 0 else 0, "count": 0,
						"region": PackedInt32Array([0, 0, 0, 0, 0]), "low": Vector2i(x, y), "high": Vector2i(x, y)}
				occluders[key] = entry
			entry["count"] += 1
			var counts: PackedInt32Array = entry["region"]  # 打包陣列是值型別：改完要寫回
			counts[region] += 1
			entry["region"] = counts
			entry["low"] = Vector2i(mini(entry["low"].x, x), mini(entry["low"].y, y))
			entry["high"] = Vector2i(maxi(entry["high"].x, x), maxi(entry["high"].y, y))
	return {"total": total, "region_total": region_total, "occluders": occluders, "low": low, "high": high,
			"columns": columns, "rows": rows, "origin": rect.position}


## 依門檻判斷：回傳問題清單 [{code, occluder_key, value, note}]。只判斷物件（舞台圖層、關卡擺設）造成的遮擋；
## 角色擋角色另外記錄，不算問題（前後站位是演出決定）。
## walk_keys：和角色同一條走線上的家具（過場的 actor_slot、之後的 walk 宣告）。角色站在它後面時它本來就會蓋住腰腿，
## 所以軀幹不算；頭、切成兩半、腳被切一半照樣算。
static func judge(result: Dictionary, rules: Dictionary, walk_keys := {}) -> Array[Dictionary]:
	var issues: Array[Dictionary] = []
	var total := int(result["total"])
	if total < int(rules.get("min_visible_pixels", 400)):
		return issues
	var region_total: PackedInt32Array = result["region_total"]
	var size: Vector2i = result["high"] - result["low"] + Vector2i.ONE
	# 頭、軀幹、腳：所有物件加起來算（底座常是好幾層疊成的），問題記在蓋最多的那一層。
	var covered := PackedInt32Array([0, 0, 0, 0, 0])
	var top := PackedInt32Array([-1, -1, -1, -1, -1])
	var top_count := PackedInt32Array([0, 0, 0, 0, 0])
	for key: int in result["occluders"]:
		var entry: Dictionary = result["occluders"][key]
		if int(entry["mark"]) == IdPass.ACTOR_MARK or key == 0:
			continue
		var region: PackedInt32Array = entry["region"]
		for r in 5:
			if r == IdPass.REGION_TORSO and walk_keys.has(key):
				continue
			covered[r] += region[r]
			if region[r] > top_count[r]:
				top_count[r] = region[r]
				top[r] = key
	var share := func(r: int) -> float: return float(covered[r]) / float(region_total[r]) if region_total[r] > 0 else 0.0
	if share.call(IdPass.REGION_HEAD) >= float(rules.get("head_ratio", 0.1)):
		issues.append({"code": "head", "key": top[IdPass.REGION_HEAD], "value": share.call(IdPass.REGION_HEAD), "note": "頭被前景蓋住"})
	if share.call(IdPass.REGION_TORSO) >= float(rules.get("torso_ratio", 0.25)):
		issues.append({"code": "torso", "key": top[IdPass.REGION_TORSO], "value": share.call(IdPass.REGION_TORSO), "note": "軀幹被前景蓋住"})
	var feet := share.call(IdPass.REGION_FEET) as float
	if feet >= float(rules.get("feet_cut_min", 0.15)) and feet <= float(rules.get("feet_cut_max", 0.85)) and share.call(IdPass.REGION_LEGS) < float(rules.get("feet_cut_legs_max", 0.4)):
		issues.append({"code": "feet_cut", "key": top[IdPass.REGION_FEET], "value": feet, "note": "腳被地面、底座切掉一部分"})
	for key: int in result["occluders"]:
		var entry: Dictionary = result["occluders"][key]
		if int(entry["mark"]) == IdPass.ACTOR_MARK:
			continue
		if key == 0:
			if float(entry["count"]) / total >= float(rules.get("unknown_ratio", 0.1)):
				issues.append({"code": "unknown", "key": key, "value": float(entry["count"]) / total, "note": "被沒有登記的畫面蓋住（檢查工具沒涵蓋到的圖層）"})
			continue
		# 幾個像素的雜訊（兩次渲染邊緣的反鋸齒差）不算切開。
		if int(entry["count"]) < maxi(int(rules.get("split_min_pixels", 30)), int(total * float(rules.get("split_min_share", 0.02)))):
			continue
		var low: Vector2i = entry["low"]
		var high: Vector2i = entry["high"]
		var box := high - low + Vector2i.ONE
		var origin: Vector2i = result["origin"]
		var columns: PackedInt32Array = result["columns"]
		var rows: PackedInt32Array = result["rows"]
		# 細長的東西把身體切成兩半：遮擋範圍又高又窄，左右兩邊都還看得到身體。
		if box.y >= size.y * float(rules.get("split_min_height", 0.45)) and box.x <= size.x * float(rules.get("split_max_width", 0.35)):
			var left := _sum(columns, 0, low.x - origin.x)
			var right := _sum(columns, high.x - origin.x + 1, columns.size())
			var side := float(rules.get("split_side_ratio", 0.08))
			# 細線（直框、桿）：只有壓在身體中線附近才算（移開幾像素就好）；粗的柱子照兩邊都露出來判。
			var thin := box.x <= size.x * float(rules.get("line_max_width", 0.12))
			if (thin and on_centre(left, right, rules)) or (not thin and left >= total * side and right >= total * side):
				issues.append({"code": "split", "key": key, "value": float(box.y) / size.y, "note": "細長的東西把身體直直切成兩半"})
		if box.x >= size.x * float(rules.get("split_h_min_width", 0.5)) and box.y <= size.y * float(rules.get("split_h_max_height", 0.25)):
			var above := _sum(rows, 0, low.y - origin.y)
			var below := _sum(rows, high.y - origin.y + 1, rows.size())
			var side := float(rules.get("split_h_side_ratio", 0.05))
			if above >= total * side and below >= total * side:
				issues.append({"code": "split_h", "key": key, "value": float(box.x) / size.x, "note": "橫的東西把身體攔腰切開"})
	return issues


## 半透明的前景（玻璃、紗、霧面板）只罩住身體的一部分：看起來半身在玻璃後面、半身在前面。
## veil：只畫「在角色前面的物件」、不透明度門檻降到 VEIL_CUT 的識別色圖；opaque：一般的 measure 結果。
static func judge_veil(veil: Dictionary, opaque: Dictionary, rules: Dictionary) -> Array[Dictionary]:
	var issues: Array[Dictionary] = []
	var total := int(veil["total"])
	if total < int(rules.get("min_visible_pixels", 400)):
		return issues
	for key: int in veil["occluders"]:
		if key == 0:
			continue
		var count := int(veil["occluders"][key]["count"])
		var solid := int(opaque["occluders"].get(key, {}).get("count", 0))
		var ratio := float(count) / total
		if ratio >= float(rules.get("veil_min", 0.1)) and ratio <= float(rules.get("veil_max", 0.9)) and solid < count * 0.5:
			issues.append({"code": "veil_split", "key": key, "value": ratio, "note": "半透明的前景只罩住身體的一部分（半身在玻璃後、半身在前）"})
	return issues


## 角色畫在 box（畫面像素）裡、而且是最上面的像素數，依身體段落分（站進畫在背景裡的家具時用）。
static func visible_in(solo: Image, ids: Image, box: Rect2i, actor_id: int) -> PackedInt32Array:
	var counts := PackedInt32Array([0, 0, 0, 0, 0])
	var width := solo.get_width()
	var a := solo.get_data()
	var b := ids.get_data()
	var area := box.intersection(Rect2i(Vector2i.ZERO, solo.get_size()))
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var i := (y * width + x) * 4
			if a[i + 2] == IdPass.ACTOR_MARK and a[i] == actor_id and b[i] == actor_id and b[i + 2] == IdPass.ACTOR_MARK:
				counts[clampi(a[i + 1], 0, 4)] += 1
	return counts


## box 裡角色的像素（x＝被 keys 裡的物件蓋住的、y＝全部），物件與角色前後順序的檢查用。
static func covered_in(solo: Image, ids: Image, box: Rect2i, actor_id: int, keys: Dictionary) -> Vector2i:
	var counts := Vector2i.ZERO
	var width := solo.get_width()
	var a := solo.get_data()
	var b := ids.get_data()
	var area := box.intersection(Rect2i(Vector2i.ZERO, solo.get_size()))
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var i := (y * width + x) * 4
			if a[i + 2] != IdPass.ACTOR_MARK or a[i] != actor_id:
				continue
			counts.y += 1
			if keys.has((int(b[i + 2]) << 8) | int(b[i])):
				counts.x += 1
	return counts


## 被擋要連續（NE-551，LAYER_ORDER.md §3.6）：細的東西橫過一段肢體（腿、軀幹與手臂），這段肢體在它兩側都還看得到
## ＝只切掉中間一截（紅色握把橫過大腿、橫桿切過小腿）。從一端連續擋住（櫃台擋下半身）不算。
static func judge_limbs(solo: Image, ids: Image, result: Dictionary, actor_id: int, rules: Dictionary) -> Array[Dictionary]:
	var issues: Array[Dictionary] = []
	var total := int(result["total"])
	if total < int(rules.get("min_visible_pixels", 400)):
		return issues
	var keys: Array[int] = []
	for key: int in result["occluders"]:
		var entry: Dictionary = result["occluders"][key]
		if key != 0 and int(entry["mark"]) != IdPass.ACTOR_MARK and int(entry["count"]) >= int(rules.get("split_min_pixels", 30)):
			keys.append(key)
	if keys.is_empty():
		return issues
	var rect := Rect2i(result["low"], result["high"] - result["low"] + Vector2i.ONE)
	var width := solo.get_width()
	var a := solo.get_data()
	var b := ids.get_data()
	for region in [IdPass.REGION_LEGS, IdPass.REGION_TORSO]:
		# 第一遍：這段肢體的外框、每個物件蓋在這段上的外框與像素數。
		var low := Vector2i(1 << 30, 1 << 30)
		var high := Vector2i(-1, -1)
		var boxes := {}
		var count := 0
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				var i := (y * width + x) * 4
				if a[i + 2] != IdPass.ACTOR_MARK or a[i] != actor_id or a[i + 1] != region:
					continue
				count += 1
				low = Vector2i(mini(low.x, x), mini(low.y, y))
				high = Vector2i(maxi(high.x, x), maxi(high.y, y))
				var key := (int(b[i + 2]) << 8) | int(b[i])
				if keys.has(key):
					var box: Array = boxes.get(key, [x, y, x, y, 0])
					box[0] = mini(box[0], x); box[1] = mini(box[1], y); box[2] = maxi(box[2], x); box[3] = maxi(box[3], y); box[4] += 1
					boxes[key] = box
		if count < int(rules.get("limb_min_pixels", 300)):
			continue
		var size := high - low + Vector2i.ONE
		for key: int in boxes:
			var box: Array = boxes[key]
			if int(box[4]) < count * float(rules.get("limb_cut_min", 0.03)):
				continue
			var wide := int(box[2]) - int(box[0]) + 1
			var tall := int(box[3]) - int(box[1]) + 1
			var thin := float(rules.get("limb_thin", 0.35))
			# 只看被擋那一塊旁邊的同一段：直的東西看左右（同樣的列），橫的看上下（同樣的欄），往外最多看一個物件寬。
			# 手伸到東西後面、只有指尖被擋時，另一側沒有手，不算切斷（不能拿整個上半身算「兩側都看得到」）。
			var need := float(box[4]) * float(rules.get("limb_side", 0.25))
			var cut := false
			if wide <= size.x * thin:
				cut = _own_pixels(a, b, width, Rect2i(int(box[0]) - wide, int(box[1]), wide, tall), actor_id, region, solo.get_size()) >= need 						and _own_pixels(a, b, width, Rect2i(int(box[2]) + 1, int(box[1]), wide, tall), actor_id, region, solo.get_size()) >= need
			if not cut and tall <= size.y * thin:
				cut = _own_pixels(a, b, width, Rect2i(int(box[0]), int(box[1]) - tall, wide, tall), actor_id, region, solo.get_size()) >= need 						and _own_pixels(a, b, width, Rect2i(int(box[0]), int(box[3]) + 1, wide, tall), actor_id, region, solo.get_size()) >= need
			if cut:
				issues.append({"code": "limb_cut" if region == IdPass.REGION_LEGS else "limb_cut_arm", "key": key, "value": float(box[4]) / count,
						"note": "細的東西橫過%s，兩側都還看得到：只切掉中間一截" % ("腿" if region == IdPass.REGION_LEGS else "軀幹或手臂")})
	return issues


## box 裡看得到的、這個角色這一段肢體的像素數。
static func _own_pixels(a: PackedByteArray, b: PackedByteArray, width: int, box: Rect2i, actor_id: int, region: int, image_size: Vector2i) -> int:
	var count := 0
	var area := box.intersection(Rect2i(Vector2i.ZERO, image_size))
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var i := (y * width + x) * 4
			if a[i + 2] == IdPass.ACTOR_MARK and a[i] == actor_id and a[i + 1] == region and b[i] == actor_id and b[i + 2] == IdPass.ACTOR_MARK:
				count += 1
	return count


## 角色某幾段身體最低的一列（畫面 y）與那一列的 x 範圍：回傳 (x0, x1, y)，沒有就 y = -1。從下往上找，找到就停。
static func lowest(solo: Image, rect: Rect2i, actor_id: int, regions: PackedInt32Array) -> Vector3i:
	var width := solo.get_width()
	var a := solo.get_data()
	for y in range(rect.end.y - 1, rect.position.y - 1, -1):
		var x0 := -1
		var x1 := -1
		for x in range(rect.position.x, rect.end.x):
			var i := (y * width + x) * 4
			if a[i + 2] == IdPass.ACTOR_MARK and a[i] == actor_id and regions.has(a[i + 1]):
				x0 = x if x0 < 0 else x0
				x1 = x
		if x0 >= 0:
			return Vector3i(x0, x1, y)
	return Vector3i(0, 0, -1)


## 從 below_y 往下最多 limit 列，key 這個物件最高的那一列（畫面 y）；在 x0～x1 之間找。找不到回傳 -1。
static func top_of(ids: Image, key: int, x0: int, x1: int, below_y: int, limit: int) -> int:
	var width := ids.get_width()
	var b := ids.get_data()
	for y in range(below_y, mini(ids.get_height(), below_y + limit)):
		for x in range(maxi(0, x0), mini(width, x1 + 1)):
			var i := (y * width + x) * 4
			if ((int(b[i + 2]) << 8) | int(b[i])) == key:
				return y
	return -1


## 站在兩個面的交界線上（構圖的「相切」）：身後一條細長的直線（門框、玻璃隔間的立柱、牆角）從頭頂上方一路
## 露到腳邊，而且穿過身體中段——看起來人被這條線剖開，或半身在玻璃裡、半身在門前。只看畫在角色後面的圖層。
static func judge_seam(ids: Image, result: Dictionary, rules: Dictionary) -> Array[Dictionary]:
	var issues: Array[Dictionary] = []
	if int(result["total"]) < int(rules.get("min_visible_pixels", 400)):
		return issues
	var low: Vector2i = result["low"]
	var high: Vector2i = result["high"]
	var size := high - low + Vector2i.ONE
	var above := int(size.y * float(rules.get("seam_above", 0.12)))
	var area := Rect2i(low.x, low.y - above, size.x, size.y + above).intersection(Rect2i(Vector2i.ZERO, ids.get_size()))
	var width := ids.get_width()
	var b := ids.get_data()
	var boxes := {}
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var i := (y * width + x) * 4
			if b[i + 2] != IdPass.LAYER_MARK:
				continue
			var key := (IdPass.LAYER_MARK << 8) | int(b[i])
			var box: Array = boxes.get(key, [])
			if box.is_empty():
				boxes[key] = [x, y, x, y]
			else:
				box[0] = mini(box[0], x); box[1] = mini(box[1], y); box[2] = maxi(box[2], x); box[3] = maxi(box[3], y)
	var columns: PackedInt32Array = result["columns"]
	var origin: Vector2i = result["origin"]
	var total := int(result["total"])
	for key: int in boxes:
		if result["occluders"].has(key):
			continue  # 蓋在角色前面的由 split 判斷
		var box: Array = boxes[key]
		var line_width := int(box[2]) - int(box[0]) + 1
		var center := (float(box[0] + box[2]) * 0.5 - low.x) / size.x
		if line_width > size.x * float(rules.get("seam_max_width", 0.12)):
			continue
		if int(box[1]) >= low.y or int(box[3]) < high.y - int(size.y * float(rules.get("seam_feet_gap", 0.1))):
			continue  # 沒有從頭頂上方一路露到腳邊
		var left := _sum(columns, 0, int(box[0]) - origin.x)
		var right := _sum(columns, int(box[2]) - origin.x + 1, columns.size())
		if OS.get_cmdline_user_args().has("--dump"):
			print("seam key=%d center=%.2f left=%.2f right=%.2f" % [key, center, float(left) / total, float(right) / total])
		if on_centre(left, right, rules):
			issues.append({"code": "seam", "key": key, "value": center, "note": "站在兩個面的交界線上：身後的直線從頭頂上方穿到腳邊，人看起來被剖開"})
	return issues


## 一條細線壓在身體中線附近：線左邊的身體占左右合計的 line_centre_min～line_centre_max（看得到的像素，不看外框）。
static func on_centre(left: int, right: int, rules: Dictionary) -> bool:
	if left + right <= 0:
		return false
	var share := float(left) / float(left + right)
	return share >= float(rules.get("line_centre_min", 0.3)) and share <= float(rules.get("line_centre_max", 0.7))


## 互動物、拾取物被物件蓋住（NE-551）：被所有物件加起來蓋住 object_covered_ratio 以上就算；角色擋住不算（主角站在旁邊）。
static func judge_object(result: Dictionary, rules: Dictionary) -> Array[Dictionary]:
	var issues: Array[Dictionary] = []
	var total := int(result["total"])
	if total < int(rules.get("object_min_pixels", 60)):
		return issues
	var covered := 0
	var top := -1
	var top_count := 0
	for key: int in result["occluders"]:
		var entry: Dictionary = result["occluders"][key]
		if int(entry["mark"]) == IdPass.ACTOR_MARK:
			continue
		covered += int(entry["count"])
		if int(entry["count"]) > top_count:
			top_count = int(entry["count"])
			top = key
	if float(covered) / total >= float(rules.get("object_covered_ratio", 0.25)):
		issues.append({"code": "object_covered", "key": top, "value": float(covered) / total, "note": "互動物或拾取物被前景、擺設蓋住，玩家看不清楚"})
	return issues


static func _sum(values: PackedInt32Array, from: int, to: int) -> int:
	var total := 0
	for i in range(maxi(0, from), mini(values.size(), to)):
		total += values[i]
	return total


## 一個角色被物件蓋住的比例（不含角色擋角色）。
static func layer_ratio(result: Dictionary) -> float:
	var total := int(result["total"])
	if total <= 0:
		return 0.0
	var covered := 0
	for key: int in result["occluders"]:
		if int(result["occluders"][key]["mark"]) != IdPass.ACTOR_MARK:
			covered += int(result["occluders"][key]["count"])
	return float(covered) / total


## 證據圖：原畫面上，被物件蓋住的角色像素塗洋紅、被別的角色蓋住的塗青，看得出「蓋在哪」。
static func highlight(solo: Image, ids: Image, rect: Rect2i, actor_id: int, into: Image) -> void:
	var width := solo.get_width()
	var a := solo.get_data()
	var b := ids.get_data()
	var sx := float(into.get_width()) / width
	var sy := float(into.get_height()) / solo.get_height()
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var i := (y * width + x) * 4
			if a[i + 2] != IdPass.ACTOR_MARK or a[i] != actor_id:
				continue
			if b[i] == actor_id and b[i + 2] == IdPass.ACTOR_MARK:
				continue
			var color := Color(0.1, 0.9, 1.0) if b[i + 2] == IdPass.ACTOR_MARK else Color(1.0, 0.1, 0.8)
			var px := Vector2i(int(x * sx), int(y * sy))
			if px.x < into.get_width() and px.y < into.get_height():
				into.set_pixelv(px, into.get_pixelv(px).lerp(color, 0.7))
