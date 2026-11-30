extends RefCounted
## NE-503：過場舞台與劇本 JSON 一律是 UTF-8。Windows 的 Python 預設寫 cp950，Godot 讀進來不會報錯、只是中文變亂碼，所以逐位元組檢查。

const FOLDERS: PackedStringArray = ["res://data/cutscene/stages", "res://data/cutscene", "res://data/story"]


static func run(suite: TestSuite) -> void:
	var count := 0
	for folder in FOLDERS:
		for file_name in DirAccess.get_files_at(folder):
			if not file_name.ends_with(".json"):
				continue
			var path := folder.path_join(file_name)
			var bad := first_invalid_byte(FileAccess.get_file_as_bytes(path))
			suite.check(bad < 0, "%s 是 UTF-8%s" % [path, "" if bad < 0 else "（第 %d 個位元組起不是 UTF-8，多半是用 cp950 寫的）" % bad])
			count += 1
	suite.check(count >= 40, "檢查了舞台與劇本 JSON（%d 個）" % count)
	# 負面：「說明」的 cp950 位元組要被抓到；UTF-8 的同一詞通過。
	suite.check(first_invalid_byte(PackedByteArray([0x7B, 0xBB, 0xA1, 0xA9, 0xFA, 0x7D])) == 1, "cp950 的中文會被指出位置")
	suite.check(first_invalid_byte("{\"說明\"}".to_utf8_buffer()) < 0, "UTF-8 的中文通過")


## 回傳第一個不合法位元組的索引；整段合法時回傳 -1。不呼叫 get_string_from_utf8（它遇到壞位元組只印錯誤）。
static func first_invalid_byte(bytes: PackedByteArray) -> int:
	var i := 0
	while i < bytes.size():
		var lead := bytes[i]
		var extra := 0
		if lead < 0x80:
			extra = 0
		elif lead >= 0xC2 and lead <= 0xDF:
			extra = 1
		elif lead >= 0xE0 and lead <= 0xEF:
			extra = 2
		elif lead >= 0xF0 and lead <= 0xF4:
			extra = 3
		else:
			return i
		if i + extra >= bytes.size():
			return i
		for k in range(1, extra + 1):
			if (bytes[i + k] & 0xC0) != 0x80:
				return i
		i += extra + 1
	return -1
