class_name HaulPlaySuite
extends TestSuite
## 老鬼的後巷好不好跑（NE-559）：照真的按鍵從頭跑到底，一般玩家每一段平均被抓不超過一次、三十到六十秒跑完；完全不看他的人也到得了門口。
## 抓一次之後有幾秒不會再抓、從頭到尾不扣血。

## 用四倍速跑，每一步仍是六十分之一秒，結果和正常速度一樣。
const SPEED := 4
const PEOPLE := {"average": 3, "careless": 1}


func run() -> void:
	Engine.time_scale = SPEED
	Engine.physics_ticks_per_second *= SPEED
	for skill: String in PEOPLE:
		var play := HaulScenario.new()
		runner.get_tree().root.add_child(play)
		var average := await play.count(skill, PEOPLE[skill])
		check(average.size() == HaulScenario.ROUTES.size() and (skill == "careless" or average.max() <= 1.0), "%s: caught %s times in each stretch" % [skill, average])
		for i in play.results.size():
			var one := play.results[i]
			check(one["done"], "%s %d gets to the basement" % [skill, i + 1])
			check(one["seen"] >= 0.4, "%s %d can see him coming after her (%.0f%% of the run)" % [skill, i + 1, one["seen"] * 100.0])
			check(one["hurt"] == 0, "%s %d is never hurt" % [skill, i + 1])
			check(one["closest"] < 0.0 or one["closest"] >= HaulEncounter.SAFE_SECONDS, "%s %d is left alone after being caught (%.1f s)" % [skill, i + 1, one["closest"]])
		play.queue_free()
		await frames(3)
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second /= SPEED
