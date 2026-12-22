class_name QualityPicker
extends RefCounted
## 第一次進關卡時依這台電腦實際量到的速度挑光影品質（NE-581）。
## 在轉場還蓋著畫面的時候，從高檔開始真的畫幾格剛載入的關卡、量顯示卡花的時間；太慢就換下一檔再量。
## 玩家在設定裡選過、或之前挑過就不再量；設定頁按「恢復預設」之後，下次進關卡重新量。

## 每一檔先丟掉幾格（換檔與時間回報都會晚幾格），再量幾格取中位數。
const SKIP := 6
const SAMPLES := 9
## 剛進場、沒有戰鬥的畫面最多花多少毫秒：60 FPS 的顯示卡預算是 12 毫秒，最重的戰鬥大約是進場的 1.3 倍。
const LIMIT_MS := 9.0
const LADDER: Array[int] = [LightQuality.Tier.HIGH, LightQuality.Tier.MEDIUM, LightQuality.Tier.LOW]


static func needed() -> bool:
	return not Settings.has_light_quality() and DisplayServer.get_name() != "headless"


## 挑好之後存進設定，回傳選到的檔位。host 是還在場景樹裡的任何節點。
static func run(host: Node) -> int:
	var tree := host.get_tree()
	var vsync := DisplayServer.window_get_vsync_mode()
	# 垂直同步開著時顯示卡會降頻，量到的時間偏長。
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var chosen := await choose(func(tier: int) -> float:
		Settings.set_light_quality(tier)
		return await _measure(tree))
	DisplayServer.window_set_vsync_mode(vsync)
	if chosen != Settings.get_light_quality():
		Settings.set_light_quality(chosen)
	return chosen


## 從高檔往下試，第一個夠快的就用；都不夠快就用低檔（低檔不用量，沒有更低的可選）。measure(檔位) 回傳毫秒。
static func choose(measure: Callable) -> int:
	for tier in LADDER:
		if tier == LADDER.back() or float(await measure.call(tier)) <= LIMIT_MS:
			return tier
	return LADDER.back()


static func _measure(tree: SceneTree) -> float:
	var window := tree.root
	var rids: Array[RID] = []
	for i in SKIP:
		if i == 1:
			rids.append(window.get_viewport_rid())
			for node: Node in window.find_children("*", "SubViewport", true, false):
				rids.append((node as SubViewport).get_viewport_rid())
			for rid in rids:
				RenderingServer.viewport_set_measure_render_time(rid, true)
		await tree.process_frame
	var times := PackedFloat32Array()
	var last := Time.get_ticks_usec()
	for i in SAMPLES:
		await tree.process_frame
		var now := Time.get_ticks_usec()
		var gpu := 0.0
		for rid in rids:
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		# 有些驅動不回報顯示卡時間：改用整格的間隔。
		times.append(gpu if gpu > 0.0 else (now - last) / 1000.0)
		last = now
	for rid in rids:
		RenderingServer.viewport_set_measure_render_time(rid, false)
	times.sort()
	return times[times.size() / 2]
