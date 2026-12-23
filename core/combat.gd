class_name Combat
extends RefCounted
## 戰鬥共用定義。

enum Team { PLAYER, ENEMY }


## 回傳「會被此陣營攻擊打到」的受擊框碰撞層。
static func hurtbox_mask_against(team: Team) -> int:
	return Layers.ENEMY_HURTBOX if team == Team.PLAYER else Layers.PLAYER_HURTBOX


## 子彈會碰到的受擊框碰撞層（敵人的另外分一層，見 Layers.ENEMY_BULLET_TARGET）。
static func bullet_mask_against(team: Team) -> int:
	return Layers.ENEMY_BULLET_TARGET if team == Team.PLAYER else Layers.PLAYER_HURTBOX
