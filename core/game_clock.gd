class_name GameClock
## 戰鬥停頓、慢動作、壓低音樂、連發上限用的時鐘（毫秒）。平常就是真實時間。
## 用 --write-movie 錄影時改用影片的時間：錄影通常比實際慢，照真實時間算，停頓在影片裡會縮成一半。

static var _recording := OS.has_feature("movie")


static func msec() -> int:
	return movie_msec() if _recording else Time.get_ticks_msec()


## 影片走到第幾毫秒：物理格數不受慢動作影響，每秒固定。
static func movie_msec() -> int:
	return int(Engine.get_physics_frames() * 1000 / Engine.physics_ticks_per_second)
