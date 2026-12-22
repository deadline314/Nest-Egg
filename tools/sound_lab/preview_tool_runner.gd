class_name PreviewToolRunner
extends RefCounted
## 在背景執行 tools/audio/build_candidates.py，用本機的原始素材補齊預聽檔（NE-576）；不下載。
## 工具把進度寫成 JSON 檔，實驗室輪詢那個檔。測試時換成假的（覆寫 _spawn、_is_running、_read_progress）。

const SCRIPT := "res://tools/audio/build_candidates.py"
const PROGRESS_PATH := "user://preview_progress.json"
const PYTHON_NAMES: Array[String] = ["python", "python3", "py"]


## 開始產生；回傳程序編號，啟動不了回傳 -1。
func start() -> int:
	var progress := ProjectSettings.globalize_path(PROGRESS_PATH)
	DirAccess.remove_absolute(progress)
	return _spawn(PackedStringArray([ProjectSettings.globalize_path(SCRIPT), "--jobs", "2", "--progress", progress]))


## {"running", "done", "total", "failed", "missing_packs", "ok"}；ok=false 代表工具沒做完就結束了。
func poll(handle: int) -> Dictionary:
	var running := _is_running(handle)  # 先問程序再讀檔，才不會漏掉最後一次寫入
	var data := _read_progress()
	return {"running": running, "ok": bool(data.get("finished", false)), "done": int(data.get("done", 0)), "total": int(data.get("total", 0)),
		"failed": int(data.get("failed", 0)), "missing_packs": int(data.get("missing_packs", 0))}


func _spawn(args: PackedStringArray) -> int:
	for python in PYTHON_NAMES:
		var pid := OS.create_process(python, args)
		if pid > 0:
			return pid
	return -1


func _is_running(handle: int) -> bool:
	return OS.is_process_running(handle)


func _read_progress() -> Dictionary:
	if not FileAccess.file_exists(PROGRESS_PATH):
		return {}
	var json := JSON.new()  # 讀到一半的檔 parse 失敗就當作還沒有進度
	return json.data if json.parse(FileAccess.get_file_as_string(PROGRESS_PATH)) == OK and json.data is Dictionary else {}
