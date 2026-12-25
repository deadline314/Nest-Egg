extends RefCounted
## 地下室門邊的滴水（NE-685）：開始以後一滴接一滴、間隔不一樣，叫停以後最多再落一滴，水面就靜下來。

const STAGE := &"ch1_pawnshop_shop_dawn"
const STEP := 1.0 / 30.0


static func run(s: TestSuite) -> void:
	var player := CutscenePlayer.new()
	var stage := StageLibrary.build(STAGE)
	player._stage = stage
	var water: StageLayers._Drip = stage.prop_node("basement_drip")
	s.check(water != null and water.still(), "the puddle by the basement door starts out still")
	if water == null:
		stage.free()
		player.free()
		return
	player._do_fx({"do": "fx", "kind": "drip", "sound": "amb_drip", "volume": -60.0})
	var landed := _landings(player, water, 12.0)
	s.check(landed.size() >= 7, "drops keep falling until the script stops them (%d in 12 s)" % landed.size())
	var gaps: Array[float] = []
	for i in range(1, landed.size()):
		gaps.append(landed[i] - landed[i - 1])
	s.check(gaps.max() - gaps.min() > 0.15 and gaps.max() < 2.0, "the gaps are uneven but never long enough to be taken for the water stopping (%.2f to %.2f)" % [gaps.min(), gaps.max()])
	player._do_fx({"do": "fx", "kind": "drip", "on": false})
	s.check(_landings(player, water, 1.0).size() <= 1, "after the water stops only the drop already falling lands")
	s.check(_landings(player, water, 6.0).is_empty() and water.still(), "and the puddle goes still for good")
	stage.free()
	player.free()


## 接下來 seconds 秒裡，每一滴碰到水面的時刻。
static func _landings(player: CutscenePlayer, water: StageLayers._Drip, seconds: float) -> Array[float]:
	var landed: Array[float] = []
	for i in roundi(seconds / STEP):
		var falling := player._drip_land >= 0.0
		player._step_drip(STEP)
		water._process(STEP)
		if falling and player._drip_land < 0.0:
			landed.append(i * STEP)
	return landed
