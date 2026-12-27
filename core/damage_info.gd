class_name DamageInfo
extends RefCounted
## 一次傷害的完整描述。source_id 會被敗北圖鑑用來判斷死因。

var amount: int = 1
var team: Combat.Team = Combat.Team.ENEMY
var source_id: StringName = &""
var knockback: Vector2 = Vector2.ZERO
var origin: Vector2 = Vector2.ZERO
## 破防值（目前保留給未來的破防量表系統）。
var stagger: int = 1
var is_finisher: bool = false
## 掉落深淵等強制傷害會無視無敵時間。
var ignore_invulnerability: bool = false
## 爆炸與終結技可無視盾牌格擋（讓「換武器／換打法」成為有效應對）。
var bypass_guard: bool = false
## 破甲等級（NE-433，與敵人線對定）：子彈打到格擋、盾或裝甲時，等級不小於對方的護甲強度就穿過去照常受傷。
## 手槍、步槍、霰彈 0，雷射 1，軌道砲 2；比較與護甲強度在受擊盒（敵人線）。爆炸與終結技仍走 bypass_guard。
var guard_pierce: int = 0
## 傷害來自玩家觸發的環境機關（落下的貨箱、通電的積水等；區域挑戰用，NE-410）。
var environmental: bool = false
## 攻擊是否來自子彈（只有子彈能被反彈；接觸攻擊被完美格擋時改為讓攻擊者暈眩）。
var is_projectile: bool = false
## 這發子彈已經先穿過別的東西了（背在背後的燃料罐要這樣才會從正面被打到）。
var went_through := false
## 發動攻擊的節點（弱參照，可能已被移除）。
var attacker: WeakRef = null
## 一次近戰的後續目標只凍結受擊方，仍保留 attacker 身分與傷害來源。
var freeze_attacker := true
## 衝擊力（決定被打的敵人畏縮、硬直或只閃白）。負值＝由傷害與擊退推算；近戰、爆炸、反彈等重擊直接指定。
var impact := -1.0
## 把人轟飛的力道（NE-593，霰彈槍重彈）；null＝一般攻擊。power 是相對力道，被飛過來的人撞到時小於 1。
var launch: LaunchData = null
var launch_power := 1.0
## 重招打出來的（NE-648）：轟不飛的人與頭目隔一段時間才會再被重招打得站不穩。
var heavy := false
## 打中會壞的部位時直接打壞。
var breaks_parts := false
## 揮砍的方向：1＝由上往下劈、-1＝由下往上撩、0＝直刺、子彈、爆炸。只給被打的人做姿勢。
var swing := 0.0
## 打中的部位（受擊框的部位 id，空字串＝整體）；打中傷害倍率大於 1 的部位（弱點）時 weak_hit 為 true。
var part: StringName = &""
var weak_hit := false
## 近距離的霰彈：木板會整塊斷掉（NE-662）。
var point_blank := false
## 部位磨損算幾倍（ProjectileSpec.wear）。
var wear := 1
## 打中之後沾上的狀態（燒、電）；null＝沒有。over_time＝這一下是狀態慢慢扣的，被打的人不做受擊反應。
var status: HitStatusData = null
var over_time := false
## 打中的那一片掛在哪根骨頭或哪個零件（NE-599）；沒有外形資料的目標是空的。
var bone: StringName = &""
## 攻擊實際碰到的點（世界座標，NE-268）；INF＝不知道，受擊方改用自己的身體中心。
var contact_point := Vector2.INF


## 這次攻擊的衝擊力：沒指定時，傷害 + 擊退力道 / 100（手槍約 1.5、狙擊槍約 2.5、電磁砲約 7）。
func get_impact() -> float:
	return impact if impact >= 0.0 else float(amount) + knockback.length() / 100.0


func get_attacker() -> Node:
	return attacker.get_ref() as Node if attacker != null else null


func attacker_feedback_target() -> Node:
	return get_attacker() if freeze_attacker else null


static func create(p_amount: int, p_team: Combat.Team, p_source: StringName, p_knockback := Vector2.ZERO) -> DamageInfo:
	var info := DamageInfo.new()
	info.amount = p_amount
	info.team = p_team
	info.source_id = p_source
	info.knockback = p_knockback
	return info
