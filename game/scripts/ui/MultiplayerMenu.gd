class_name MultiplayerMenu
extends Control
## Online Multiplayer Menu implementing:
## - Host: Local WebSocket server + automatic Cloudflare Quick Tunnel (shows ONLY short slug, copyable)
## - Connect: Short slug input (auto-strips https:// and .trycloudflare.com), connects via WSS, displays 4-digit PIN
## - Host Approval: Popup card per knocking player to type their 4-digit PIN -> instant verified lobby join ("Boom, fertig!")
## - Live Lobby: Car/Livery picker, Track/Laps/AI-Fill settings, Ready state, Ping ms, Synchronized Race Launch.

enum View {
	HUB,
	JOIN_INPUT,
	JOIN_WAIT_PIN,
	LOBBY,
}

var _current_view: View = View.HUB

var _root_vbox: VBoxContainer
var _content_slot: Control
var _name_input: LineEdit
var _status_toast: Label

# Join view references
var _code_input: LineEdit
var _resolved_lbl: Label
var _join_err_lbl: Label
var _pin_digits_lbl: Label
var _wait_status_lbl: Label

# Lobby view references
var _room_code_lbl: Label
var _copy_btn: Button
var _tunnel_status_lbl: Label
var _local_hint_lbl: Label
var _requests_panel: PanelContainer
var _requests_vbox: VBoxContainer
var _req_error_labels: Dictionary = {}
var _players_header_lbl: Label
var _players_vbox: VBoxContainer
var _car_grid: HBoxContainer
var _livery_row: HBoxContainer
var _track_row: GridContainer
var _laps_row: HBoxContainer
var _ai_fill_check: CheckButton
var _mirror_check: CheckButton
var _stock_check: CheckButton
var _weather_row: HBoxContainer
var _mp_mode_row: HBoxContainer
var _diff_row: HBoxContainer
var _chat_log: VBoxContainer
var _chat_input: LineEdit
var _action_cta_btn: Button

var _copy_reset_timer: float = 0.0
var _toast_timer: float = 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_shell()
	AudioManager.play_music("res://assets/audio/music/music_menu.wav")

	NetworkManager.tunnel_status_changed.connect(_on_tunnel_status_changed)
	NetworkManager.cloudflared_download_progress.connect(_on_cloudflared_progress)
	NetworkManager.tunnel_ready.connect(_on_tunnel_ready)
	NetworkManager.tunnel_failed.connect(_on_tunnel_failed)
	NetworkManager.pending_join_request.connect(_on_pending_join_request)
	NetworkManager.pending_join_removed.connect(_on_pending_join_removed)
	NetworkManager.pin_attempt_failed.connect(_on_pin_attempt_failed)
	NetworkManager.peer_verified.connect(_on_peer_verified)
	NetworkManager.client_pin_received.connect(_on_client_pin_received)
	NetworkManager.chat_message_received.connect(_on_lobby_chat_received)
	NetworkManager.client_approved.connect(_on_client_approved)
	NetworkManager.client_rejected.connect(_on_client_rejected)
	NetworkManager.session_disconnected.connect(_on_session_disconnected)
	NetworkManager.lobby_updated.connect(_on_lobby_updated)
	EventBus.language_changed.connect(_on_language_changed)

	# If returning from a multiplayer race while still connected, jump right back to live Lobby!
	if NetworkManager.is_multiplayer_active() and (NetworkManager.is_host() or not NetworkManager.local_peer_id.is_empty()):
		_switch_view(View.LOBBY)
	else:
		_switch_view(View.HUB)


func _process(delta: float) -> void:
	if _copy_reset_timer > 0.0:
		_copy_reset_timer -= delta
		if _copy_reset_timer <= 0.0 and _copy_btn != null and is_instance_valid(_copy_btn):
			_copy_btn.text = Localization.t("mp_copy")
	if _toast_timer > 0.0:
		_toast_timer -= delta
		if _toast_timer <= 0.0 and _status_toast != null:
			_status_toast.visible = false


func _on_language_changed(_lang: String) -> void:
	_switch_view(_current_view)


func _show_toast(msg: String, col: Color = UITheme.COL_CYAN) -> void:
	if _status_toast == null:
		return
	_status_toast.text = msg
	_status_toast.add_theme_color_override("font_color", col)
	_status_toast.visible = true
	_toast_timer = 3.2


func _build_shell() -> void:
	# Background art + dark scrim
	var bg := TextureRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	if ResourceLoader.exists("res://assets/ui/title_bg.png"):
		bg.texture = load("res://assets/ui/title_bg.png") as Texture2D
	add_child(bg)

	var scrim := ColorRect.new()
	scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scrim.color = Color(0.04, 0.06, 0.11, 0.84)
	add_child(scrim)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 32)
	margin.add_theme_constant_override("margin_right", 32)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 22)
	add_child(margin)

	_root_vbox = VBoxContainer.new()
	_root_vbox.add_theme_constant_override("separation", 14)
	margin.add_child(_root_vbox)

	# Header bar
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	_root_vbox.add_child(header)

	var back_btn := Button.new()
	back_btn.text = "←  %s" % Localization.t("common_back")
	back_btn.custom_minimum_size = Vector2(130, 42)
	UITheme.style_button(back_btn, false)
	back_btn.pressed.connect(_on_back_pressed)
	header.add_child(back_btn)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title_box)

	title_box.add_child(UITheme.make_label(Localization.t("mp_title"), 26, UITheme.COL_TEXT))
	title_box.add_child(UITheme.make_label(Localization.t("mp_subtitle"), 13, UITheme.COL_CYAN))

	_status_toast = UITheme.make_label("", 15, UITheme.COL_GREEN)
	_status_toast.visible = false
	header.add_child(_status_toast)

	_content_slot = Control.new()
	_content_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root_vbox.add_child(_content_slot)


func _on_back_pressed() -> void:
	AudioManager.play_sfx("ui_click", -5.0)
	if _current_view == View.JOIN_INPUT:
		_switch_view(View.HUB)
	elif _current_view == View.JOIN_WAIT_PIN or _current_view == View.LOBBY:
		NetworkManager.stop_session(false)
		_switch_view(View.HUB)
	else:
		NetworkManager.stop_session(false)
		GameState.goto_main_menu()


func _switch_view(v: View) -> void:
	_current_view = v
	for ch in _content_slot.get_children():
		ch.queue_free()
	_req_error_labels.clear()

	match v:
		View.HUB:
			_build_hub_view()
		View.JOIN_INPUT:
			_build_join_input_view()
		View.JOIN_WAIT_PIN:
			_build_join_wait_pin_view()
		View.LOBBY:
			_build_lobby_view()
	if not _content_slot.get_children().is_empty():
		UITheme.animate_menu_in(_content_slot.get_child(0) as Control, 0.20)


# ==============================================================================
# VIEW 1: ENTRY HUB (DRIVER NAME + HOSTEN / CONNECTEN CARDS)
# ==============================================================================
func _build_hub_view() -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content_slot.add_child(center)

	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 22)
	stack.custom_minimum_size = Vector2(
		minf(880.0, maxf(320.0, _content_slot.get_viewport_rect().size.x - 72.0)),
		0.0
	)
	center.add_child(stack)

	# Driver Name bar
	var name_panel := PanelContainer.new()
	name_panel.add_theme_stylebox_override("panel", UITheme.make_menu_panel_style(UITheme.COL_PANEL, UITheme.COL_BORDER, 12))
	stack.add_child(name_panel)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 16)
	name_panel.add_child(name_row)

	var nl := UITheme.make_label(Localization.t("mp_driver_name") + ":", 17, UITheme.COL_TEXT)
	nl.custom_minimum_size = Vector2(150, 0)
	name_row.add_child(nl)

	_name_input = LineEdit.new()
	_name_input.text = SaveManager.get_player_name()
	_name_input.max_length = 18
	_name_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name_input.custom_minimum_size = Vector2(0, 42)
	_name_input.add_theme_font_size_override("font_size", 18)
	UITheme.style_line_edit(_name_input)
	_name_input.text_changed.connect(func(new_txt: String): SaveManager.set_player_name(new_txt))
	name_row.add_child(_name_input)

	# Two Hero Action Cards side-by-side: HOSTEN & CONNECTEN
	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 24)
	stack.add_child(cards)

	# HOST CARD
	var host_card := PanelContainer.new()
	host_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	host_card.custom_minimum_size = Vector2(0, 290)
	host_card.add_theme_stylebox_override("panel", UITheme.make_menu_panel_style(UITheme.COL_PANEL_LIGHT, UITheme.COL_CYAN, 16))
	cards.add_child(host_card)

	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 14)
	host_card.add_child(hv)

	hv.add_child(UITheme.make_label("🌐  " + Localization.t("mp_host_title"), 28, UITheme.COL_CYAN))
	var hdesc := UITheme.make_label(Localization.t("mp_host_desc"), 15, UITheme.COL_TEXT_DIM)
	hdesc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hdesc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	hv.add_child(hdesc)

	var host_btn := Button.new()
	host_btn.text = Localization.t("mp_host_btn")
	host_btn.custom_minimum_size = Vector2(0, 56)
	UITheme.style_button(host_btn, true, UITheme.COL_CYAN)
	host_btn.pressed.connect(_on_host_clicked)
	hv.add_child(host_btn)

	# CONNECT CARD
	var join_card := PanelContainer.new()
	join_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_card.custom_minimum_size = Vector2(0, 290)
	join_card.add_theme_stylebox_override("panel", UITheme.make_menu_panel_style(UITheme.COL_PANEL_LIGHT, UITheme.COL_ACCENT, 16))
	cards.add_child(join_card)

	var jv := VBoxContainer.new()
	jv.add_theme_constant_override("separation", 14)
	join_card.add_child(jv)

	jv.add_child(UITheme.make_label("🔑  " + Localization.t("mp_join_title"), 28, UITheme.COL_ACCENT))
	var jdesc := UITheme.make_label(Localization.t("mp_join_desc"), 15, UITheme.COL_TEXT_DIM)
	jdesc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	jdesc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	jv.add_child(jdesc)

	var join_btn := Button.new()
	join_btn.text = Localization.t("mp_join_btn")
	join_btn.custom_minimum_size = Vector2(0, 56)
	UITheme.style_button(join_btn, true, UITheme.COL_ACCENT)
	join_btn.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -5.0)
		_switch_view(View.JOIN_INPUT)
	)
	jv.add_child(join_btn)


func _on_host_clicked() -> void:
	AudioManager.play_sfx("ui_click", -4.0)
	var pname: String = _name_input.text.strip_edges() if _name_input != null else SaveManager.get_player_name()
	var car_id: String = SaveManager.get_selected_car()
	var liv: int = SaveManager.get_car_livery_index(car_id)
	if NetworkManager.start_host(pname, car_id, liv, true):
		_switch_view(View.LOBBY)
	else:
		_show_toast("Failed to start local server port!", UITheme.COL_RED)


# ==============================================================================
# VIEW 2A: CONNECT INPUT (AUTO-STRIPS https:// AND .trycloudflare.com!)
# ==============================================================================
func _build_join_input_view() -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content_slot.add_child(center)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UITheme.make_menu_panel_style(UITheme.COL_PANEL_LIGHT, UITheme.COL_ACCENT, 16))
	center.add_child(card)
	UITheme.fit_panel_to_viewport(card, Vector2(680, 320), 36.0)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	card.add_child(vb)

	vb.add_child(UITheme.make_label(Localization.t("mp_enter_code_label"), 22, UITheme.COL_TEXT))
	var hint := UITheme.make_label(Localization.t("mp_enter_code_hint"), 13, UITheme.COL_TEXT_DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(hint)

	_code_input = LineEdit.new()
	_code_input.placeholder_text = "myapp123"
	_code_input.custom_minimum_size = Vector2(0, 54)
	_code_input.add_theme_font_size_override("font_size", 24)
	UITheme.style_line_edit(_code_input)
	_code_input.text_changed.connect(_on_code_input_changed)
	_code_input.text_submitted.connect(func(_t: String): _submit_connect())
	vb.add_child(_code_input)

	_resolved_lbl = UITheme.make_label("", 14, UITheme.COL_CYAN)
	vb.add_child(_resolved_lbl)

	_join_err_lbl = UITheme.make_label("", 14, UITheme.COL_RED)
	_join_err_lbl.visible = false
	vb.add_child(_join_err_lbl)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 14)
	vb.add_child(btn_row)

	var cancel_b := Button.new()
	cancel_b.text = Localization.t("common_back")
	cancel_b.custom_minimum_size = Vector2(150, 52)
	UITheme.style_button(cancel_b, false)
	cancel_b.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -5.0)
		_switch_view(View.HUB)
	)
	btn_row.add_child(cancel_b)

	var conn_b := Button.new()
	conn_b.text = Localization.t("mp_connect_now")
	conn_b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	conn_b.custom_minimum_size = Vector2(0, 52)
	UITheme.style_button(conn_b, true, UITheme.COL_ACCENT)
	conn_b.pressed.connect(_submit_connect)
	btn_row.add_child(conn_b)

	_code_input.grab_focus()


func _on_code_input_changed(raw: String) -> void:
	if _join_err_lbl != null:
		_join_err_lbl.visible = false
	var parsed: Dictionary = NetworkManager.normalize_room_input(raw)
	if bool(parsed.get("ok", false)):
		_resolved_lbl.text = Localization.t("mp_resolved_target") % str(parsed["display_url"])
		_resolved_lbl.add_theme_color_override("font_color", UITheme.COL_GREEN)
	elif raw.strip_edges().is_empty():
		_resolved_lbl.text = ""
	else:
		_resolved_lbl.text = "—"
		_resolved_lbl.add_theme_color_override("font_color", UITheme.COL_TEXT_DIM)


func _submit_connect() -> void:
	AudioManager.play_sfx("ui_click", -4.0)
	var raw: String = _code_input.text.strip_edges()
	var pname: String = SaveManager.get_player_name()
	var car_id: String = SaveManager.get_selected_car()
	var liv: int = SaveManager.get_car_livery_index(car_id)
	var res: Dictionary = NetworkManager.connect_to_room(raw, pname, car_id, liv)
	if not bool(res.get("ok", false)):
		if _join_err_lbl != null:
			_join_err_lbl.text = "Invalid room code (use e.g. myapp123)"
			_join_err_lbl.visible = true
		return
	_switch_view(View.JOIN_WAIT_PIN)


# ==============================================================================
# VIEW 2B: WAITING FOR HOST APPROVAL + HUGE 4-DIGIT PIN DISPLAY
# ==============================================================================
func _build_join_wait_pin_view() -> void:
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_content_slot.add_child(center)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UITheme.make_menu_panel_style(UITheme.COL_PANEL_LIGHT, UITheme.COL_CYAN, 16))
	center.add_child(card)
	UITheme.fit_panel_to_viewport(card, Vector2(680, 360), 36.0)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 18)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(vb)

	vb.add_child(UITheme.make_label(Localization.t("mp_waiting_pin_title"), 24, UITheme.COL_GOLD, HORIZONTAL_ALIGNMENT_CENTER))
	_wait_status_lbl = UITheme.make_label(Localization.t("mp_connecting"), 15, UITheme.COL_TEXT_DIM, HORIZONTAL_ALIGNMENT_CENTER)
	vb.add_child(_wait_status_lbl)

	var pin_box := PanelContainer.new()
	pin_box.custom_minimum_size = Vector2(360, 110)
	pin_box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	pin_box.add_theme_stylebox_override("panel", UITheme.make_menu_panel_style(Color(0.05, 0.09, 0.16, 0.96), UITheme.COL_CYAN, 16))
	vb.add_child(pin_box)

	var pin_txt: String = _format_pin_spaced(NetworkManager.client_assigned_pin) if not NetworkManager.client_assigned_pin.is_empty() else "• • • •"
	_pin_digits_lbl = UITheme.make_label(pin_txt, 54, UITheme.COL_CYAN, HORIZONTAL_ALIGNMENT_CENTER)
	pin_box.add_child(_pin_digits_lbl)

	var cancel_btn := Button.new()
	cancel_btn.text = Localization.t("common_back")
	cancel_btn.custom_minimum_size = Vector2(200, 46)
	cancel_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	UITheme.style_button(cancel_btn, false)
	cancel_btn.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -5.0)
		NetworkManager.stop_session(false)
		_switch_view(View.JOIN_INPUT)
	)
	vb.add_child(cancel_btn)


func _format_pin_spaced(pin: String) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for i in range(pin.length()):
		parts.append(pin.substr(i, 1))
	return "  ".join(parts)


# ==============================================================================
# VIEW 3: LIVE MULTIPLAYER LOBBY (HOST ROOM CODE + PIN APPROVAL + ROSTER + TRACK)
# ==============================================================================
func _build_lobby_view() -> void:
	var outer := VBoxContainer.new()
	outer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	outer.add_theme_constant_override("separation", 12)
	_content_slot.add_child(outer)

	# 1. Host Cloudflare Room Code Banner
	if NetworkManager.is_host():
		var banner := PanelContainer.new()
		banner.add_theme_stylebox_override("panel", UITheme.make_menu_panel_style(Color(0.06, 0.11, 0.19, 0.95), UITheme.COL_CYAN, 12))
		outer.add_child(banner)

		var brow := HBoxContainer.new()
		brow.add_theme_constant_override("separation", 16)
		banner.add_child(brow)

		var code_col := VBoxContainer.new()
		code_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		brow.add_child(code_col)

		code_col.add_child(UITheme.make_label(Localization.t("mp_room_code"), 12, UITheme.COL_TEXT_DIM))
		var shown_slug: String = NetworkManager.room_code if not NetworkManager.room_code.is_empty() else "..."
		_room_code_lbl = UITheme.make_label(shown_slug, 28, UITheme.COL_CYAN)
		code_col.add_child(_room_code_lbl)

		var status_col := VBoxContainer.new()
		status_col.alignment = BoxContainer.ALIGNMENT_CENTER
		brow.add_child(status_col)

		var st_text: String = Localization.t("mp_tunnel_live") if NetworkManager.tunnel_live else Localization.t("mp_tunnel_starting")
		_tunnel_status_lbl = UITheme.make_label(st_text, 14, UITheme.COL_GREEN if NetworkManager.tunnel_live else UITheme.COL_GOLD, HORIZONTAL_ALIGNMENT_RIGHT)
		status_col.add_child(_tunnel_status_lbl)

		_local_hint_lbl = UITheme.make_label(Localization.t("mp_tunnel_local_hint") % NetworkManager.local_port, 12, UITheme.COL_TEXT_DIM, HORIZONTAL_ALIGNMENT_RIGHT)
		status_col.add_child(_local_hint_lbl)

		_copy_btn = Button.new()
		_copy_btn.text = Localization.t("mp_copy")
		_copy_btn.custom_minimum_size = Vector2(130, 48)
		UITheme.style_button(_copy_btn, true, UITheme.COL_CYAN)
		_copy_btn.disabled = NetworkManager.room_code.is_empty()
		_copy_btn.pressed.connect(func():
			if not NetworkManager.room_code.is_empty():
				DisplayServer.clipboard_set(NetworkManager.room_code)
				AudioManager.play_sfx("ui_click", -4.0)
				_copy_btn.text = Localization.t("mp_copied")
				_copy_reset_timer = 2.0
		)
		brow.add_child(_copy_btn)

		# 2. Incoming Join Requests Panel (4-Digit PIN Verification Box!)
		_requests_panel = PanelContainer.new()
		_requests_panel.add_theme_stylebox_override("panel", UITheme.make_menu_panel_style(Color(0.16, 0.12, 0.04, 0.96), UITheme.COL_GOLD, 12))
		_requests_panel.visible = false
		outer.add_child(_requests_panel)

		var req_root := VBoxContainer.new()
		req_root.add_theme_constant_override("separation", 8)
		_requests_panel.add_child(req_root)

		req_root.add_child(UITheme.make_label("🔔  " + Localization.t("mp_join_requests"), 14, UITheme.COL_GOLD))
		_requests_vbox = VBoxContainer.new()
		_requests_vbox.add_theme_constant_override("separation", 8)
		req_root.add_child(_requests_vbox)
		_rebuild_pending_requests_ui()

	# 3. Main Two-Column Lobby Workspace
	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 16)
	outer.add_child(cols)

	# LEFT COLUMN: Players Roster + Local Car/Livery Selector
	var left_panel := PanelContainer.new()
	left_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_panel.add_theme_stylebox_override("panel", UITheme.make_menu_panel_style(UITheme.COL_PANEL, UITheme.COL_BORDER, 12))
	cols.add_child(left_panel)

	var lvb := VBoxContainer.new()
	lvb.add_theme_constant_override("separation", 10)
	left_panel.add_child(lvb)

	_players_header_lbl = UITheme.make_label(Localization.t("mp_players") % NetworkManager.lobby_players.size(), 16, UITheme.COL_CYAN)
	lvb.add_child(_players_header_lbl)

	_players_vbox = VBoxContainer.new()
	_players_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_players_vbox.add_theme_constant_override("separation", 6)
	lvb.add_child(_players_vbox)

	var sep := HSeparator.new()
	lvb.add_child(sep)

	lvb.add_child(UITheme.make_label(Localization.t("setup_choose_car"), 13, UITheme.COL_TEXT_DIM))
	_car_grid = HBoxContainer.new()
	_car_grid.add_theme_constant_override("separation", 6)
	lvb.add_child(_car_grid)

	_livery_row = HBoxContainer.new()
	_livery_row.add_theme_constant_override("separation", 8)
	lvb.add_child(_livery_row)

	# Lobby Chat & Quick Emotes Strip
	var chat_sep := HSeparator.new()
	lvb.add_child(chat_sep)
	lvb.add_child(UITheme.make_label(Localization.t("mp_chat_title"), 13, UITheme.COL_CYAN))

	var chat_box := PanelContainer.new()
	chat_box.custom_minimum_size = Vector2(0, 74)
	chat_box.add_theme_stylebox_override("panel", UITheme.make_menu_panel_style(Color(0.03, 0.05, 0.09, 0.85), UITheme.COL_BORDER, 8, 1, 8, 6))
	lvb.add_child(chat_box)

	_chat_log = VBoxContainer.new()
	_chat_log.add_theme_constant_override("separation", 2)
	chat_box.add_child(_chat_log)

	var emote_row := HBoxContainer.new()
	emote_row.add_theme_constant_override("separation", 4)
	lvb.add_child(emote_row)
	for ek in ["mp_emote_1", "mp_emote_2", "mp_emote_3", "mp_emote_4"]:
		var eb := Button.new()
		var etxt: String = Localization.t(ek)
		eb.text = etxt
		eb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		eb.add_theme_font_size_override("font_size", 11)
		UITheme.style_button(eb, false, UITheme.COL_GOLD)
		var cap_e: String = etxt
		eb.pressed.connect(func():
			AudioManager.play_sfx("ui_click", -6.0)
			NetworkManager.send_chat_message(cap_e, true)
		)
		emote_row.add_child(eb)

	var chat_in_row := HBoxContainer.new()
	chat_in_row.add_theme_constant_override("separation", 6)
	lvb.add_child(chat_in_row)
	_chat_input = LineEdit.new()
	_chat_input.placeholder_text = Localization.t("mp_chat_placeholder")
	_chat_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_chat_input.max_length = 80
	UITheme.style_line_edit(_chat_input)
	var send_chat_fn := func():
		var txt: String = _chat_input.text.strip_edges()
		if not txt.is_empty():
			NetworkManager.send_chat_message(txt, false)
			_chat_input.text = ""
	_chat_input.text_submitted.connect(func(_s: String): send_chat_fn.call())
	chat_in_row.add_child(_chat_input)
	var send_btn := Button.new()
	send_btn.text = Localization.t("mp_chat_send")
	UITheme.style_button(send_btn, false, UITheme.COL_CYAN)
	send_btn.pressed.connect(send_chat_fn)
	chat_in_row.add_child(send_btn)

	# RIGHT COLUMN: Track & Match Settings + Action CTA
	var right_panel := PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.add_theme_stylebox_override("panel", UITheme.make_menu_panel_style(UITheme.COL_PANEL, UITheme.COL_BORDER, 12))
	cols.add_child(right_panel)

	var rvb := VBoxContainer.new()
	rvb.add_theme_constant_override("separation", 8)
	right_panel.add_child(rvb)

	rvb.add_child(UITheme.make_label(Localization.t("setup_choose_track"), 15, UITheme.COL_CYAN))
	_track_row = GridContainer.new()
	_track_row.columns = 3
	_track_row.add_theme_constant_override("h_separation", 6)
	_track_row.add_theme_constant_override("v_separation", 6)
	rvb.add_child(_track_row)

	var laps_hdr := HBoxContainer.new()
	laps_hdr.add_theme_constant_override("separation", 10)
	rvb.add_child(laps_hdr)
	laps_hdr.add_child(UITheme.make_label(Localization.t("setup_laps") + ":", 13, UITheme.COL_TEXT))
	_laps_row = HBoxContainer.new()
	_laps_row.add_theme_constant_override("separation", 5)
	laps_hdr.add_child(_laps_row)

	var mode_hdr := HBoxContainer.new()
	mode_hdr.add_theme_constant_override("separation", 10)
	rvb.add_child(mode_hdr)
	mode_hdr.add_child(UITheme.make_label(Localization.t("mp_mode_label") + ":", 13, UITheme.COL_TEXT))
	_mp_mode_row = HBoxContainer.new()
	_mp_mode_row.add_theme_constant_override("separation", 5)
	mode_hdr.add_child(_mp_mode_row)

	var w_hdr := HBoxContainer.new()
	w_hdr.add_theme_constant_override("separation", 8)
	rvb.add_child(w_hdr)
	w_hdr.add_child(UITheme.make_label(Localization.t("setup_weather") + ":", 13, UITheme.COL_TEXT))
	_weather_row = HBoxContainer.new()
	_weather_row.add_theme_constant_override("separation", 4)
	w_hdr.add_child(_weather_row)

	var checks_row := HBoxContainer.new()
	checks_row.add_theme_constant_override("separation", 12)
	rvb.add_child(checks_row)

	_ai_fill_check = CheckButton.new()
	_ai_fill_check.text = Localization.t("mp_ai_fill")
	UITheme.style_check_button(_ai_fill_check)
	_ai_fill_check.button_pressed = bool(NetworkManager.lobby_settings.get("ai_fill", true))
	_ai_fill_check.disabled = not NetworkManager.is_host()
	_ai_fill_check.toggled.connect(func(on: bool):
		if NetworkManager.is_host():
			NetworkManager.host_update_settings(
				str(NetworkManager.lobby_settings["track_id"]),
				int(NetworkManager.lobby_settings["laps"]),
				on,
				int(NetworkManager.lobby_settings["difficulty"])
			)
	)
	checks_row.add_child(_ai_fill_check)

	_mirror_check = CheckButton.new()
	_mirror_check.text = Localization.t("mirror_badge")
	UITheme.style_check_button(_mirror_check)
	_mirror_check.button_pressed = bool(NetworkManager.lobby_settings.get("mirror", false))
	_mirror_check.disabled = not NetworkManager.is_host()
	_mirror_check.toggled.connect(func(on: bool):
		if NetworkManager.is_host():
			NetworkManager.host_update_extra_settings(
				str(NetworkManager.lobby_settings.get("weather", "clear")),
				on,
				str(NetworkManager.lobby_settings.get("mp_mode", "race")),
				bool(NetworkManager.lobby_settings.get("stock_only", false))
			)
	)
	checks_row.add_child(_mirror_check)

	_stock_check = CheckButton.new()
	_stock_check.text = Localization.t("mp_stock_cars")
	UITheme.style_check_button(_stock_check)
	_stock_check.button_pressed = bool(NetworkManager.lobby_settings.get("stock_only", false))
	_stock_check.disabled = not NetworkManager.is_host()
	_stock_check.toggled.connect(func(on: bool):
		if NetworkManager.is_host():
			NetworkManager.host_update_extra_settings(
				str(NetworkManager.lobby_settings.get("weather", "clear")),
				bool(NetworkManager.lobby_settings.get("mirror", false)),
				str(NetworkManager.lobby_settings.get("mp_mode", "race")),
				on
			)
	)
	checks_row.add_child(_stock_check)

	var diff_hdr := HBoxContainer.new()
	diff_hdr.add_theme_constant_override("separation", 12)
	rvb.add_child(diff_hdr)
	diff_hdr.add_child(UITheme.make_label(Localization.t("setup_difficulty") + ":", 14, UITheme.COL_TEXT))
	_diff_row = HBoxContainer.new()
	_diff_row.add_theme_constant_override("separation", 6)
	diff_hdr.add_child(_diff_row)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rvb.add_child(spacer)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	rvb.add_child(foot)

	var leave_btn := Button.new()
	leave_btn.text = Localization.t("mp_leave_lobby")
	leave_btn.custom_minimum_size = Vector2(165, 50)
	UITheme.style_button(leave_btn, false)
	leave_btn.pressed.connect(func():
		AudioManager.play_sfx("ui_click", -5.0)
		NetworkManager.stop_session(false)
		_switch_view(View.HUB)
	)
	foot.add_child(leave_btn)

	_action_cta_btn = Button.new()
	_action_cta_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_action_cta_btn.custom_minimum_size = Vector2(0, 50)
	if NetworkManager.is_host():
		_action_cta_btn.text = Localization.t("mp_start_race")
		UITheme.style_button(_action_cta_btn, true, UITheme.COL_ACCENT)
		_action_cta_btn.pressed.connect(func():
			AudioManager.play_sfx("ui_click", -3.0)
			NetworkManager.host_start_race()
		)
	else:
		_action_cta_btn.text = Localization.t("mp_ready")
		UITheme.style_button(_action_cta_btn, true, UITheme.COL_GREEN)
		_action_cta_btn.pressed.connect(func():
			AudioManager.play_sfx("ui_click", -4.0)
			NetworkManager.set_local_ready(not NetworkManager.local_ready)
			_refresh_lobby_ui()
		)
	foot.add_child(_action_cta_btn)

	_refresh_lobby_ui()


func _rebuild_pending_requests_ui() -> void:
	if _requests_panel == null or _requests_vbox == null or not is_instance_valid(_requests_vbox):
		return
	for ch in _requests_vbox.get_children():
		ch.queue_free()
	_req_error_labels.clear()

	var reqs: Array[Dictionary] = NetworkManager.get_pending_requests()
	_requests_panel.visible = not reqs.is_empty()
	for r in reqs:
		var req_id: String = str(r["req_id"])
		var pname: String = str(r["name"])

		var row_box := VBoxContainer.new()
		row_box.add_theme_constant_override("separation", 4)
		_requests_vbox.add_child(row_box)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row_box.add_child(row)

		var lbl := UITheme.make_label(Localization.t("mp_join_request_from") % pname, 15, UITheme.COL_TEXT)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)

		var pin_edit := LineEdit.new()
		pin_edit.placeholder_text = Localization.t("mp_pin_placeholder")
		pin_edit.max_length = 4
		pin_edit.custom_minimum_size = Vector2(130, 38)
		pin_edit.add_theme_font_size_override("font_size", 20)
		UITheme.style_line_edit(pin_edit)
		pin_edit.alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(pin_edit)

		var approve_btn := Button.new()
		approve_btn.text = Localization.t("mp_approve")
		approve_btn.custom_minimum_size = Vector2(125, 38)
		UITheme.style_button(approve_btn, true, UITheme.COL_GREEN)
		var submit_fn := func():
			var ok: bool = NetworkManager.submit_host_pin(req_id, pin_edit.text)
			if not ok:
				pin_edit.text = ""
				pin_edit.grab_focus()
		approve_btn.pressed.connect(submit_fn)
		pin_edit.text_submitted.connect(func(_t: String): submit_fn.call())
		row.add_child(approve_btn)

		var reject_btn := Button.new()
		reject_btn.text = Localization.t("mp_reject")
		reject_btn.custom_minimum_size = Vector2(105, 38)
		UITheme.style_button(reject_btn, false)
		reject_btn.pressed.connect(func():
			AudioManager.play_sfx("ui_click", -5.0)
			NetworkManager.reject_join_request(req_id)
		)
		row.add_child(reject_btn)

		var err_l := UITheme.make_label("", 13, UITheme.COL_RED)
		err_l.visible = false
		row_box.add_child(err_l)
		_req_error_labels[req_id] = err_l

		pin_edit.grab_focus()


func _refresh_lobby_ui() -> void:
	if _current_view != View.LOBBY or _players_vbox == null or not is_instance_valid(_players_vbox):
		return

	# 1. Players Roster
	_players_header_lbl.text = Localization.t("mp_players") % NetworkManager.lobby_players.size()
	for ch in _players_vbox.get_children():
		ch.queue_free()

	for p in NetworkManager.lobby_players:
		var pid: String = str(p.get("peer_id", ""))
		var pname: String = str(p.get("name", "RACER"))
		var cid: String = str(p.get("car_id", "solaris_gt"))
		var liv_idx: int = int(p.get("livery", 0))
		var is_h: bool = bool(p.get("is_host", false))
		var is_r: bool = bool(p.get("ready", false))
		var ping_ms: int = int(p.get("ping_ms", 0))

		var card := PanelContainer.new()
		card.add_theme_stylebox_override("panel", UITheme.make_menu_panel_style(UITheme.COL_PANEL_LIGHT, UITheme.COL_GOLD if pid == NetworkManager.local_peer_id else UITheme.COL_BORDER, 8))
		_players_vbox.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)

		var liv_d: Dictionary = DataManager.get_car_livery(cid, liv_idx)
		var swatch := ColorRect.new()
		swatch.custom_minimum_size = Vector2(14, 28)
		swatch.color = Color(str(liv_d.get("primary", "#ff4d2d")))
		row.add_child(swatch)

		var prefix: String = "[%s] " % Localization.t("mp_host_badge") if is_h else ""
		var name_l := UITheme.make_label(prefix + pname, 15, UITheme.COL_GOLD if is_h else UITheme.COL_TEXT)
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_l)

		var car_d: Dictionary = DataManager.get_car(cid)
		row.add_child(UITheme.make_label(str(car_d.get("name", cid)), 13, UITheme.COL_TEXT_DIM))

		if not is_h and ping_ms > 0:
			row.add_child(UITheme.make_label("%dms" % ping_ms, 12, UITheme.COL_CYAN))

		var r_lbl := UITheme.make_label("✓ " + Localization.t("mp_ready") if is_r else Localization.t("mp_not_ready"), 13, UITheme.COL_GREEN if is_r else UITheme.COL_TEXT_DIM)
		row.add_child(r_lbl)

		if NetworkManager.is_host() and not is_h:
			var kb := Button.new()
			kb.text = Localization.t("mp_kick")
			kb.custom_minimum_size = Vector2(58, 28)
			UITheme.style_button(kb, false)
			kb.pressed.connect(func(): NetworkManager.kick_player(pid))
			row.add_child(kb)

	# 2. Local Car & Livery Picker (all 7 cars available in Multiplayer!)
	for ch in _car_grid.get_children():
		ch.queue_free()
	for car_d in DataManager.get_all_cars():
		var cid: String = str(car_d["id"])
		var selected: bool = (cid == NetworkManager.local_car_id)
		var cb := Button.new()
		cb.text = str(car_d["name"]).split(" ")[0]
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.custom_minimum_size = Vector2(0, 36)
		UITheme.style_button(cb, selected, UITheme.COL_ACCENT if selected else UITheme.COL_PANEL_LIGHT)
		cb.pressed.connect(func():
			AudioManager.play_sfx("ui_click", -5.0)
			NetworkManager.update_local_car(cid, SaveManager.get_car_livery_index(cid))
			_refresh_lobby_ui()
		)
		_car_grid.add_child(cb)

	for ch in _livery_row.get_children():
		ch.queue_free()
	var cur_car: Dictionary = DataManager.get_car(NetworkManager.local_car_id)
	var liveries: Array = cur_car.get("liveries", [])
	for li in range(liveries.size()):
		var ld: Dictionary = liveries[li] as Dictionary
		var col: Color = Color(str(ld.get("primary", "#ffffff")))
		var lb := Button.new()
		lb.custom_minimum_size = Vector2(36, 28)
		var is_sel: bool = (li == NetworkManager.local_livery)
		var sb := StyleBoxFlat.new()
		sb.bg_color = col
		sb.set_corner_radius_all(6)
		sb.set_border_width_all(3 if is_sel else 1)
		sb.border_color = UITheme.COL_GOLD if is_sel else Color(1, 1, 1, 0.3)
		lb.add_theme_stylebox_override("normal", sb)
		lb.add_theme_stylebox_override("hover", sb)
		lb.add_theme_stylebox_override("pressed", sb)
		var idx_copy: int = li
		lb.pressed.connect(func():
			AudioManager.play_sfx("ui_click", -5.0)
			NetworkManager.update_local_car(NetworkManager.local_car_id, idx_copy)
			_refresh_lobby_ui()
		)
		_livery_row.add_child(lb)

	# 3. Track Selector
	for ch in _track_row.get_children():
		ch.queue_free()
	var sel_track: String = str(NetworkManager.lobby_settings.get("track_id", "coastal_sunset"))
	for tr in DataManager.get_all_tracks():
		var tid: String = str(tr["id"])
		var active: bool = (tid == sel_track)
		var tb := Button.new()
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 74)
		tb.disabled = not NetworkManager.is_host()
		UITheme.style_button(tb, active, UITheme.COL_CYAN if active else UITheme.COL_PANEL_LIGHT)

		var inner := VBoxContainer.new()
		inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tb.add_child(inner)

		var tpath: String = str(tr.get("thumbnail", ""))
		if ResourceLoader.exists(tpath):
			var img := TextureRect.new()
			img.texture = load(tpath) as Texture2D
			img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			img.custom_minimum_size = Vector2(0, 46)
			img.mouse_filter = Control.MOUSE_FILTER_IGNORE
			inner.add_child(img)

		var tlbl := UITheme.make_label(Localization.t(str(tr["name_key"])), 12, UITheme.COL_TEXT, HORIZONTAL_ALIGNMENT_CENTER)
		tlbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(tlbl)

		tb.pressed.connect(func():
			if NetworkManager.is_host():
				AudioManager.play_sfx("ui_click", -5.0)
				NetworkManager.host_update_settings(
					tid,
					int(NetworkManager.lobby_settings["laps"]),
					bool(NetworkManager.lobby_settings["ai_fill"]),
					int(NetworkManager.lobby_settings["difficulty"])
				)
		)
		_track_row.add_child(tb)

	# 4. Laps & Difficulty
	for ch in _laps_row.get_children():
		ch.queue_free()
	var cur_laps: int = int(NetworkManager.lobby_settings.get("laps", 3))
	for l_cnt: int in [1, 2, 3, 5]:
		var lb2 := Button.new()
		lb2.text = str(l_cnt)
		lb2.custom_minimum_size = Vector2(46, 34)
		lb2.disabled = not NetworkManager.is_host()
		UITheme.style_button(lb2, l_cnt == cur_laps, UITheme.COL_ACCENT if l_cnt == cur_laps else UITheme.COL_PANEL_LIGHT)
		lb2.pressed.connect(func():
			if NetworkManager.is_host():
				AudioManager.play_sfx("ui_click", -5.0)
				NetworkManager.host_update_settings(sel_track, l_cnt, bool(NetworkManager.lobby_settings["ai_fill"]), int(NetworkManager.lobby_settings["difficulty"]))
		)
		_laps_row.add_child(lb2)

	if _ai_fill_check != null:
		_ai_fill_check.set_pressed_no_signal(bool(NetworkManager.lobby_settings.get("ai_fill", true)))
	if _mirror_check != null:
		_mirror_check.set_pressed_no_signal(bool(NetworkManager.lobby_settings.get("mirror", false)))
	if _stock_check != null:
		_stock_check.set_pressed_no_signal(bool(NetworkManager.lobby_settings.get("stock_only", false)))

	# Match Mode (Race / Elimination)
	if _mp_mode_row != null:
		for ch in _mp_mode_row.get_children():
			ch.queue_free()
		var cur_mm: String = str(NetworkManager.lobby_settings.get("mp_mode", "race"))
		for pair in [["race", "mp_mode_race"], ["elimination", "mp_mode_elimination"]]:
			var m_id: String = str(pair[0])
			var mb := Button.new()
			mb.text = Localization.t(str(pair[1]))
			mb.custom_minimum_size = Vector2(106, 30)
			mb.disabled = not NetworkManager.is_host()
			UITheme.style_button(mb, m_id == cur_mm, UITheme.COL_ACCENT if m_id == cur_mm else UITheme.COL_PANEL_LIGHT)
			var cap_m: String = m_id
			mb.pressed.connect(func():
				if NetworkManager.is_host():
					AudioManager.play_sfx("ui_click", -5.0)
					NetworkManager.host_update_extra_settings(
						str(NetworkManager.lobby_settings.get("weather", "clear")),
						bool(NetworkManager.lobby_settings.get("mirror", false)),
						cap_m,
						bool(NetworkManager.lobby_settings.get("stock_only", false))
					)
			)
			_mp_mode_row.add_child(mb)

	# Weather selector
	if _weather_row != null:
		for ch in _weather_row.get_children():
			ch.queue_free()
		var cur_w: String = str(NetworkManager.lobby_settings.get("weather", "clear"))
		for wm in GameState.WEATHER_MODES:
			var wb := Button.new()
			wb.text = Localization.t("weather_" + wm)
			wb.custom_minimum_size = Vector2(72, 28)
			wb.add_theme_font_size_override("font_size", 12)
			wb.disabled = not NetworkManager.is_host()
			UITheme.style_button(wb, wm == cur_w, UITheme.COL_CYAN if wm == cur_w else UITheme.COL_PANEL_LIGHT)
			var cap_w: String = wm
			wb.pressed.connect(func():
				if NetworkManager.is_host():
					AudioManager.play_sfx("ui_click", -5.0)
					NetworkManager.host_update_extra_settings(
						cap_w,
						bool(NetworkManager.lobby_settings.get("mirror", false)),
						str(NetworkManager.lobby_settings.get("mp_mode", "race")),
						bool(NetworkManager.lobby_settings.get("stock_only", false))
					)
			)
			_weather_row.add_child(wb)

	_rebuild_lobby_chat()

	for ch in _diff_row.get_children():
		ch.queue_free()
	var cur_diff: int = int(NetworkManager.lobby_settings.get("difficulty", 1))
	var dkeys: Array[String] = ["diff_easy", "diff_normal", "diff_pro"]
	for di in range(3):
		var db := Button.new()
		db.text = Localization.t(dkeys[di])
		db.custom_minimum_size = Vector2(88, 34)
		db.disabled = not NetworkManager.is_host()
		UITheme.style_button(db, di == cur_diff, UITheme.COL_GOLD if di == cur_diff else UITheme.COL_PANEL_LIGHT)
		var di_copy: int = di
		db.pressed.connect(func():
			if NetworkManager.is_host():
				AudioManager.play_sfx("ui_click", -5.0)
				NetworkManager.host_update_settings(sel_track, cur_laps, bool(NetworkManager.lobby_settings["ai_fill"]), di_copy)
		)
		_diff_row.add_child(db)

	if not NetworkManager.is_host() and _action_cta_btn != null:
		_action_cta_btn.text = ("✓ " + Localization.t("mp_ready")) if NetworkManager.local_ready else Localization.t("mp_ready")
		UITheme.style_button(_action_cta_btn, NetworkManager.local_ready, UITheme.COL_GREEN if NetworkManager.local_ready else UITheme.COL_PANEL_LIGHT)


# ==============================================================================
# NETWORK SIGNAL CALLBACKS
# ==============================================================================
func _on_tunnel_status_changed(status_key: String, detail: String) -> void:
	if _tunnel_status_lbl == null or not is_instance_valid(_tunnel_status_lbl):
		return
	match status_key:
		"downloading":
			_tunnel_status_lbl.text = Localization.t("mp_tunnel_downloading") % int(detail)
			_tunnel_status_lbl.add_theme_color_override("font_color", UITheme.COL_GOLD)
		"starting":
			_tunnel_status_lbl.text = Localization.t("mp_tunnel_starting")
			_tunnel_status_lbl.add_theme_color_override("font_color", UITheme.COL_GOLD)
		"live":
			_tunnel_status_lbl.text = Localization.t("mp_tunnel_live")
			_tunnel_status_lbl.add_theme_color_override("font_color", UITheme.COL_GREEN)


func _on_cloudflared_progress(pct: int) -> void:
	if _tunnel_status_lbl != null and is_instance_valid(_tunnel_status_lbl):
		_tunnel_status_lbl.text = Localization.t("mp_tunnel_downloading") % pct


func _on_tunnel_ready(slug: String, _full_url: String) -> void:
	AudioManager.play_sfx("lap_chime", -4.0, 1.1)
	if _room_code_lbl != null and is_instance_valid(_room_code_lbl):
		_room_code_lbl.text = slug
	if _copy_btn != null and is_instance_valid(_copy_btn):
		_copy_btn.disabled = false
	if _tunnel_status_lbl != null and is_instance_valid(_tunnel_status_lbl):
		_tunnel_status_lbl.text = Localization.t("mp_tunnel_live")
		_tunnel_status_lbl.add_theme_color_override("font_color", UITheme.COL_GREEN)


func _on_tunnel_failed(_reason: String, port: int) -> void:
	if _tunnel_status_lbl != null and is_instance_valid(_tunnel_status_lbl):
		_tunnel_status_lbl.text = Localization.t("mp_tunnel_failed") % port
		_tunnel_status_lbl.add_theme_color_override("font_color", UITheme.COL_GOLD)
	if _room_code_lbl != null and is_instance_valid(_room_code_lbl):
		_room_code_lbl.text = "localhost:%d" % port
	if _copy_btn != null and is_instance_valid(_copy_btn):
		_copy_btn.disabled = false


func _on_pending_join_request(_req_id: String, _peer_name: String) -> void:
	AudioManager.play_sfx("lap_chime", -2.0, 1.25)
	_rebuild_pending_requests_ui()


func _on_pending_join_removed(_req_id: String) -> void:
	_rebuild_pending_requests_ui()


func _on_pin_attempt_failed(req_id: String, attempts_left: int) -> void:
	AudioManager.play_sfx("collision", -8.0, 0.8)
	if _req_error_labels.has(req_id):
		var el: Label = _req_error_labels[req_id]
		if el != null and is_instance_valid(el):
			el.text = Localization.t("mp_pin_wrong") % attempts_left
			el.visible = true


func _on_peer_verified(_peer_id: String, peer_name: String) -> void:
	AudioManager.play_sfx("ui_unlock", -2.0)
	_show_toast("%s — %s" % [peer_name, Localization.t("mp_approved_boom")], UITheme.COL_GREEN)
	_refresh_lobby_ui()


func _on_client_pin_received(pin: String, host_name: String) -> void:
	AudioManager.play_sfx("lap_chime", -3.0, 1.15)
	if _pin_digits_lbl != null and is_instance_valid(_pin_digits_lbl):
		_pin_digits_lbl.text = _format_pin_spaced(pin)
	if _wait_status_lbl != null and is_instance_valid(_wait_status_lbl):
		_wait_status_lbl.text = "%s (%s)" % [Localization.t("mp_waiting_pin_sub"), host_name]


func _on_client_approved() -> void:
	AudioManager.play_sfx("ui_unlock", -1.5)
	_show_toast(Localization.t("mp_approved_boom"), UITheme.COL_GREEN)
	_switch_view(View.LOBBY)


func _on_client_rejected(_reason: String) -> void:
	AudioManager.play_sfx("collision", -6.0, 0.75)
	_show_toast(Localization.t("mp_rejected"), UITheme.COL_RED)
	_switch_view(View.JOIN_INPUT)


func _on_session_disconnected(_reason: String) -> void:
	_show_toast(Localization.t("mp_disconnected"), UITheme.COL_RED)
	_switch_view(View.HUB)


func _on_lobby_updated() -> void:
	_refresh_lobby_ui()


func _on_lobby_chat_received(_sender: String, _text: String, _is_emote: bool) -> void:
	_rebuild_lobby_chat()


func _rebuild_lobby_chat() -> void:
	if _chat_log == null or not is_instance_valid(_chat_log):
		return
	for ch in _chat_log.get_children():
		ch.queue_free()
	var total: int = NetworkManager.chat_history.size()
	var start_idx: int = maxi(0, total - 4)
	for i in range(start_idx, total):
		var e: Dictionary = NetworkManager.chat_history[i]
		var lbl := Label.new()
		lbl.text = "[%s] %s" % [str(e["sender"]), str(e["text"])]
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", UITheme.COL_GOLD if bool(e.get("is_emote", false)) else UITheme.COL_TEXT)
		_chat_log.add_child(lbl)
