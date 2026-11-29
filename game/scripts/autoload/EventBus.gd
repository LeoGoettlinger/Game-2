extends Node
## Decoupled Signal Event Bus (SKILL.md Event System pattern).
## Connects RaceManager, Vehicle Systems, Audio, Camera, and UI without tight coupling.

signal game_state_changed(old_state: int, new_state: int)
signal language_changed(lang_code: String)
signal settings_changed()
signal save_data_changed()

# Race lifecycle signals
signal countdown_tick(step: int) # 3, 2, 1, 0 (GO)
signal race_started()
signal lap_completed(racer_id: String, lap_number: int, lap_time: float, is_best: bool)
signal final_lap_started()
signal race_finished(results: Dictionary)

# Player telemetry / feedback signals
signal drift_boost_triggered(tier: int, points_awarded: int)
signal drift_score_updated(active_points: int, tier: int)
signal boost_pad_hit(racer_id: String)
signal slipstream_changed(active: bool, intensity: float)
signal car_collision(racer_id: String, intensity: float, world_pos: Vector3)
signal wrong_way_changed(is_wrong_way: bool)
signal camera_mode_changed(mode_index: int, mode_key: String)
signal hud_banner_requested(text: String, color: Color, duration: float)
signal sector_split_updated(sector_idx: int, delta_sec: float, has_ref: bool)
signal perfect_launch_triggered()
signal achievement_unlocked(ach_id: String, title_key: String, reward: int)
signal elimination_countdown(seconds_left: float, last_place_name: String)
signal racer_eliminated(racer_id: String, racer_name: String)
signal chat_message_received(sender: String, text: String, is_emote: bool)
signal spectate_target_changed(racer_name: String)
