extends Node
## 全域事件匯流排：跨系統溝通（HUD、圖鑑、統計、鏡頭）一律走這裡，
## 讓遊戲物件與 UI 互不持有參照，任一方被移除都不會出錯。

## Actual panel visibility/owner lifecycle, independent of Story completion.
signal radio_visibility_changed
## A dialogue or animated presentation has accepted its content, before freezing the world.
signal cinematic_started

signal player_spawned(player: Node2D)
signal player_health_changed(current: int, maximum: int)
signal player_loadout_changed(loadout: Loadout)
signal player_consumables_changed(bag: ConsumableBag)
signal player_died(cause_id: StringName)
signal player_guard_changed(current: float, maximum: float, broken: bool)
## 義體能力狀態：電量 0~100、是否可用、能力名稱（空字串 = 沒有裝備）、冷卻或持續的進度 0~1。
signal player_cyber_changed(charge: float, ready: bool, ability_name: String, progress: float)
signal player_parried(world_position: Vector2)

signal vehicle_mounted(vehicle: Node2D)
signal vehicle_dismounted
signal vehicle_health_changed(current: int, maximum: int)

signal enemy_killed(enemy_id: StringName, by_finisher: bool)
## 敵人死於玩家觸發的環境機關（區域挑戰用，NE-410）。
signal enemy_killed_by_environment(enemy_id: StringName, source_id: StringName)
## 玩家的攻擊命中（準星命中標記用）。
signal hit_confirmed(world_position: Vector2, killed: bool)
## 準星上的命中標記種類：hit（命中）、weak（弱點）、kill（擊殺）、blocked（被擋）。
signal hit_marker(kind: StringName)
## 傷害數字：位置、傷害、種類（weak、crit、blocked）、目標 id（合併同目標用）；設定關閉時沒有人顯示。
signal damage_number(world_position: Vector2, amount: int, kind: StringName, target_id: int)
## 空槍（彈匣空了還扣扳機）與換彈完成：準星與彈藥提示做回饋用。
signal dry_fired
signal reload_completed

signal boss_started(display_name: String, max_health: int)
signal boss_phase_marks_changed(marks: PackedFloat64Array)
signal boss_health_changed(current: int, maximum: int)
signal boss_defeated
## 迷你頭目被擊敗：只收起頭目血條，不會結束關卡（boss_defeated 才會）。
signal boss_bar_closed
## 換階段演出時血條先淡掉，演完再淡回來。
signal boss_bar_set_aside(aside: bool)
## 頭目血條下面的小圖示（還剩幾次；look 是 data/ui/boss_cells.json 的名字）；第一次送出時才出現。
signal boss_cells_changed(left: float, total: int, look: String)

## 機關頻道切換（開關 → 同頻道的閘門與升降梯）。
signal mechanism_toggled(channel: StringName, active: bool)
## 世界裡的大聲響（開槍、爆炸、東西碎掉）：附近的場景人物會縮一下、轉頭看（NE-240）。loudness 1＝一聲槍響。
signal world_noise(world_position: Vector2, loudness: float)
## 主角的一步踩在地上（腳底的位置、0～1 的輕重）：濕的地面濺起水花（BG-113）。
signal footfall(world_position: Vector2, loudness: float)
## 主角開了一槍（槍口的位置）。
signal player_shot(muzzle: Vector2)
signal checkpoint_reached(position: Vector2)
signal lives_changed(lives: int)
signal codex_card_unlocked(card_id: StringName, is_new: bool)

signal screen_shake(px: float, duration: float, direction: Vector2, origin: Vector2)
signal camera_zoom_pulse(amount: float, duration: float)
## 全螢幕效果（data/feel/screen_fx.json 的種類）；由 PostProcess 播放。
signal screen_pulse(kind: StringName)
signal camera_kick(offset: Vector2)
signal toast_requested(text: String)
## 區域挑戰的說明與結果：和 toast 同一條橫幅，但比劇情的話與操作提示不急，會等畫面靜下來（NE-591）。
signal challenge_notice_requested(text: String)
## 獲得物品使用拾取紀錄；kind 是七類之一（PickupKind），和顯示語言無關。
signal pickup_notice_requested(text: String, kind: StringName)
## 拿到一把新武器（NE-433）：HUD 武器欄讓那一格亮起，hint 是那一格旁邊的一句操作提示（可空白）。
signal weapon_acquired(slot: int, hint: String)
## Withdraw only this message; a newer unrelated banner must remain visible.
signal toast_dismiss_requested(expected_text: String)

## 玩家所在的光影區段換了（zone_id 是光影設定的 id）；離開關卡時送出空 id。環境音與背景音樂依此切換。
signal zone_changed(zone_id: StringName)
## 光影事件：暫時覆蓋區段光影（停電、警報…），id 相同的覆蓋會被取代；清除後平滑回到區段光影。
signal lighting_override_requested(id: StringName, profile: LightingProfile, fade_time: float)
signal lighting_override_cleared(id: StringName, fade_time: float)
## 環境光瞬間閃亮（爆炸、閃電）：顏色疊加到環境光上，strength 為峰值亮度，duration 秒內衰減回去。
signal ambient_flash_requested(color: Color, strength: float, duration: float)
