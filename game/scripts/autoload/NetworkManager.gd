extends Node
## Online Multiplayer Manager using Local WebSocket Server + Cloudflare Quick Tunnels (trycloudflare.com)
## + 4-Digit Host Approval PIN Handshake. Zero port-forwarding required.

enum Mode {
	OFFLINE,
	HOST,
	CLIENT,
}

const PORT_MIN: int = 17840
const PORT_MAX: int = 17899
const MAX_PLAYERS: int = 6
const PIN_MAX_ATTEMPTS: int = 5
const PING_INTERVAL: float = 2.0

# Lifecycle & Tunnel signals
signal tunnel_status_changed(status_key: String, detail: String)
signal cloudflared_download_progress(percent: int)
signal tunnel_ready(room_code: String, full_url: String)
signal tunnel_failed(reason: String, local_port: int)

# 4-Digit PIN Handshake signals
signal pending_join_request(req_id: String, peer_name: String)
signal pending_join_removed(req_id: String)
signal pin_attempt_failed(req_id: String, attempts_left: int)
signal peer_verified(peer_id: String, peer_name: String)

signal client_connecting(target_display: String)
signal client_pin_received(pin: String, host_name: String)
signal client_approved()
signal client_rejected(reason: String)
signal session_disconnected(reason: String)

# Lobby & Race sync signals
signal lobby_updated()
signal race_start_received(config: Dictionary)
signal race_countdown_go()
signal remote_telemetry_received(peer_id: String, payload: Dictionary)
signal ai_telemetry_received(ai_list: Array)
signal race_results_received(results: Dictionary)
signal return_to_lobby_received()
signal chat_message_received(sender: String, text: String, is_emote: bool)
signal peer_eliminated_received(racer_id: String)

var mode: Mode = Mode.OFFLINE
var local_peer_id: String = ""
var local_name: String = "LEGEND DRIVER"
var local_car_id: String = "solaris_gt"
var local_livery: int = 0
var local_ready: bool = false

# Host server state
var _tcp_server: TCPServer = null
var local_port: int = 0
var room_code: String = ""
var tunnel_url: String = ""
var tunnel_live: bool = false
var _cloudflared_pid: int = -1
var _cloudflared_log_path: String = ""
var _tunnel_poll_timer: float = 0.0
var _tunnel_timeout: float = 0.0
var _http_dl: HTTPRequest = null
var _dl_target_path: String = ""
var _dl_is_tgz: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()

# Pending (awaiting 4-digit PIN approval) & Verified peer tables (Host side)
# req_id -> {ws: WebSocketPeer, name: String, car_id: String, livery: int, pin: String, attempts_left: int, hello_received: bool, connected_at: float}
var _pending_peers: Dictionary = {}
# peer_id -> {ws: WebSocketPeer, ping_ms: int, last_ping_sent: int, race_loaded: bool}
var _verified_sockets: Dictionary = {}
var _next_req_seq: int = 1
var _next_peer_seq: int = 1

# Client socket state
var _client_ws: WebSocketPeer = null
var _client_hello_sent: bool = false
var _client_was_open: bool = false
var client_assigned_pin: String = ""
var connected_host_name: String = ""

# Shared synchronized lobby state (Authoritative on Host, mirrored on Clients)
# Array of {peer_id, name, car_id, livery, ready, is_host, ping_ms}
var lobby_players: Array[Dictionary] = []
var lobby_settings: Dictionary = {
	"track_id": "coastal_sunset",
	"laps": 3,
	"ai_fill": true,
	"difficulty": 1,
	"weather": "clear",
	"mirror": false,
	"mp_mode": "race",
	"stock_only": false,
}
var chat_history: Array[Dictionary] = []

var in_race: bool = false
var _waiting_for_all_loaded: bool = false
var _load_wait_timer: float = 0.0
var _ping_timer: float = 0.0
var _last_client_ping_ms: int = 0


func _ready() -> void:
	_rng.randomize()
	set_process(true)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		_kill_cloudflared()


func _exit_tree() -> void:
	stop_session(false)


func is_multiplayer_active() -> bool:
	return mode != Mode.OFFLINE


func is_host() -> bool:
	return mode == Mode.HOST


func is_client() -> bool:
	return mode == Mode.CLIENT


# ==============================================================================
# SMART URL & ROOM CODE NORMALIZATION
# ==============================================================================
static func normalize_room_input(raw_input: String) -> Dictionary:
	var s: String = raw_input.strip_edges()
	if s.is_empty():
		return {"ok": false, "error": "empty"}

	var lower: String = s.to_lower()

	# Support local LAN / same-PC direct testing (e.g. localhost:17840 or 127.0.0.1:17840)
	var stripped_scheme: String = lower
	for prefix: String in ["wss://", "ws://", "https://", "http://"]:
		if stripped_scheme.begins_with(prefix):
			stripped_scheme = stripped_scheme.substr(prefix.length())
			break
	var slash_pos: int = stripped_scheme.find("/")
	if slash_pos != -1:
		stripped_scheme = stripped_scheme.substr(0, slash_pos)

	if stripped_scheme.begins_with("localhost:") or stripped_scheme.begins_with("127.0.0.1:"):
		var ws_local: String = "ws://%s" % stripped_scheme.replace("localhost:", "127.0.0.1:")
		return {
			"ok": true,
			"slug": stripped_scheme,
			"ws_url": ws_local,
			"display_url": ws_local,
			"is_local": true,
		}

	# Strip .trycloudflare.com suffix if user pasted the whole URL or hostname!
	var slug: String = stripped_scheme
	var cf_suffix: String = ".trycloudflare.com"
	if slug.ends_with(cf_suffix):
		slug = slug.substr(0, slug.length() - cf_suffix.length())
	# Strip any trailing port or dot
	var colon_pos: int = slug.find(":")
	if colon_pos != -1:
		slug = slug.substr(0, colon_pos)
	slug = slug.strip_edges()

	var rx := RegEx.new()
	rx.compile("^[a-z0-9][a-z0-9-]{1,62}$")
	if rx.search(slug) == null:
		return {"ok": false, "error": "invalid_slug", "slug": slug}

	return {
		"ok": true,
		"slug": slug,
		"ws_url": "wss://%s.trycloudflare.com" % slug,
		"display_url": "https://%s.trycloudflare.com" % slug,
		"is_local": false,
	}


static func extract_tunnel_slug(log_text: String) -> String:
	var rx := RegEx.new()
	rx.compile("https://([a-z0-9-]+)\\.trycloudflare\\.com")
	var m := rx.search(log_text)
	if m != null:
		return m.get_string(1)
	return ""


# ==============================================================================
# HOSTING (LOCAL WEBSOCKET SERVER + AUTOMATIC CLOUDFLARE QUICK TUNNEL)
# ==============================================================================
func start_host(driver_name: String, car_id: String, livery_idx: int, launch_tunnel: bool = true) -> bool:
	stop_session(false)

	local_name = driver_name.strip_edges().substr(0, 18)
	if local_name.is_empty():
		local_name = "HOST"
	local_car_id = car_id
	local_livery = livery_idx
	local_ready = true
	local_peer_id = "host"
	SaveManager.set_player_name(local_name)

	_tcp_server = TCPServer.new()
	local_port = 0
	for port_candidate in range(PORT_MIN, PORT_MAX + 1):
		if _tcp_server.listen(port_candidate, "127.0.0.1") == OK:
			local_port = port_candidate
			break

	if local_port == 0:
		push_error("NetworkManager: Could not bind any local port in %d..%d" % [PORT_MIN, PORT_MAX])
		_tcp_server = null
		return false

	mode = Mode.HOST
	in_race = false
	room_code = ""
	tunnel_url = ""
	tunnel_live = false
	_pending_peers.clear()
	_verified_sockets.clear()
	_next_req_seq = 1
	_next_peer_seq = 1

	lobby_players = [{
		"peer_id": "host",
		"name": local_name,
		"car_id": local_car_id,
		"livery": local_livery,
		"ready": true,
		"is_host": true,
		"ping_ms": 0,
	}]
	lobby_updated.emit()

	if launch_tunnel:
		_launch_cloudflared_or_download()
	return true


func _launch_cloudflared_or_download() -> void:
	var bin_path: String = _find_cloudflared_binary()
	if not bin_path.is_empty():
		_spawn_cloudflared(bin_path)
	else:
		_download_cloudflared()


func _find_cloudflared_binary() -> String:
	var is_win: bool = OS.get_name() == "Windows"
	var exe_name: String = "cloudflared.exe" if is_win else "cloudflared"
	var game_dir: String = OS.get_executable_path().get_base_dir()

	var candidates: Array[String] = [
		game_dir.path_join(exe_name),
		game_dir.path_join("../Resources").path_join(exe_name),
		ProjectSettings.globalize_path("user://bin").path_join(exe_name),
	]
	if not is_win:
		candidates.append("/app/bin/cloudflared")
		candidates.append("/opt/racing-legends/cloudflared")
		candidates.append("/usr/lib/racing-legends/cloudflared")
		candidates.append("/usr/local/bin/cloudflared")
		candidates.append("/usr/bin/cloudflared")
		candidates.append("/opt/homebrew/bin/cloudflared")

	for p: String in candidates:
		if FileAccess.file_exists(p):
			return p

	# Fallback: check system PATH via which / where
	var out: Array = []
	var cmd: String = "where" if is_win else "which"
	var rc: int = OS.execute(cmd, ["cloudflared"], out, true)
	if rc == 0 and out.size() > 0:
		var lines: PackedStringArray = str(out[0]).strip_edges().split("\n")
		if lines.size() > 0:
			var found: String = lines[0].strip_edges()
			if not found.is_empty() and FileAccess.file_exists(found):
				return found
	return ""


func _download_cloudflared() -> void:
	var os_name: String = OS.get_name()
	var url: String = ""
	var is_win: bool = (os_name == "Windows")
	_dl_is_tgz = false

	if is_win:
		url = "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-windows-amd64.exe"
	elif os_name == "macOS":
		_dl_is_tgz = true
		var arch: String = Engine.get_architecture_name().to_lower()
		if arch.contains("arm") or arch.contains("aarch"):
			url = "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-darwin-arm64.tgz"
		else:
			url = "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-darwin-amd64.tgz"
	else:
		url = "https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64"

	var bin_dir: String = ProjectSettings.globalize_path("user://bin")
	DirAccess.make_dir_recursive_absolute(bin_dir)
	var fname: String = "cloudflared.exe" if is_win else ("cloudflared.tgz" if _dl_is_tgz else "cloudflared")
	_dl_target_path = bin_dir.path_join(fname)

	if _http_dl != null and is_instance_valid(_http_dl):
		_http_dl.queue_free()
	_http_dl = HTTPRequest.new()
	_http_dl.max_redirects = 8
	_http_dl.download_file = _dl_target_path
	_http_dl.request_completed.connect(_on_cloudflared_downloaded)
	add_child(_http_dl)

	tunnel_status_changed.emit("downloading", "0")
	cloudflared_download_progress.emit(0)
	var err: int = _http_dl.request(url)
	if err != OK:
		tunnel_failed.emit("Download request failed (%d)" % err, local_port)


func _on_cloudflared_downloaded(result: int, response_code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	if _http_dl != null and is_instance_valid(_http_dl):
		_http_dl.queue_free()
		_http_dl = null

	if mode != Mode.HOST:
		return

	if result != HTTPRequest.RESULT_SUCCESS or response_code < 200 or response_code >= 300:
		tunnel_failed.emit("cloudflared download failed (HTTP %d)" % response_code, local_port)
		return

	var bin_dir: String = ProjectSettings.globalize_path("user://bin")
	var final_bin: String = _dl_target_path

	if _dl_is_tgz:
		var out: Array = []
		OS.execute("tar", ["-xzf", _dl_target_path, "-C", bin_dir], out, true)
		final_bin = bin_dir.path_join("cloudflared")

	if OS.get_name() != "Windows":
		var out2: Array = []
		OS.execute("chmod", ["+x", final_bin], out2, true)

	if FileAccess.file_exists(final_bin):
		_spawn_cloudflared(final_bin)
	else:
		tunnel_failed.emit("Downloaded cloudflared binary missing", local_port)


func _spawn_cloudflared(bin_path: String) -> void:
	_kill_cloudflared()
	_cloudflared_log_path = ProjectSettings.globalize_path("user://cloudflared_tunnel.log")
	# Truncate previous log cleanly before spawning
	var f_clear := FileAccess.open(_cloudflared_log_path, FileAccess.WRITE)
	if f_clear != null:
		f_clear.store_string("")
		f_clear.close()

	var args: PackedStringArray = PackedStringArray([
		"tunnel",
		"--no-autoupdate",
		"--logfile",
		_cloudflared_log_path,
		"--url",
		"http://127.0.0.1:%d" % local_port,
	])

	tunnel_status_changed.emit("starting", "")
	_cloudflared_pid = OS.create_process(bin_path, args, false)
	if _cloudflared_pid <= 0:
		tunnel_failed.emit("Failed to launch cloudflared process", local_port)
		return

	_tunnel_poll_timer = 0.0
	_tunnel_timeout = 28.0


func _kill_cloudflared() -> void:
	if _cloudflared_pid > 0:
		OS.kill(_cloudflared_pid)
		_cloudflared_pid = -1


# ==============================================================================
# CLIENT CONNECTION (VIA CLOUDFLARE QUICK TUNNEL WSS OR LOCAL WS)
# ==============================================================================
func connect_to_room(raw_input: String, driver_name: String, car_id: String, livery_idx: int) -> Dictionary:
	var parsed: Dictionary = normalize_room_input(raw_input)
	if not bool(parsed.get("ok", false)):
		return parsed

	stop_session(false)

	local_name = driver_name.strip_edges().substr(0, 18)
	if local_name.is_empty():
		local_name = "RACER"
	local_car_id = car_id
	local_livery = livery_idx
	local_ready = false
	local_peer_id = ""
	client_assigned_pin = ""
	connected_host_name = ""
	SaveManager.set_player_name(local_name)

	var ws_url: String = str(parsed["ws_url"])
	_client_ws = WebSocketPeer.new()
	_client_ws.inbound_buffer_size = 1048576
	_client_ws.outbound_buffer_size = 1048576

	var tls: TLSOptions = null
	if ws_url.begins_with("wss://"):
		tls = TLSOptions.client()
	var err: int = _client_ws.connect_to_url(ws_url, tls)
	if err != OK:
		_client_ws = null
		return {"ok": false, "error": "connect_failed_%d" % err}

	mode = Mode.CLIENT
	in_race = false
	_client_hello_sent = false
	_client_was_open = false
	room_code = str(parsed["slug"])
	tunnel_url = str(parsed["display_url"])
	client_connecting.emit(str(parsed["display_url"]))
	return parsed


func stop_session(emit_signal: bool = true, reason: String = "left") -> void:
	var was_active: bool = (mode != Mode.OFFLINE)

	if _http_dl != null and is_instance_valid(_http_dl):
		_http_dl.cancel_request()
		_http_dl.queue_free()
		_http_dl = null

	_kill_cloudflared()

	for req_id in _pending_peers.keys():
		var p_info: Dictionary = _pending_peers[req_id]
		var ws: WebSocketPeer = p_info["ws"]
		if ws != null:
			ws.close(1000, "Host closed session")
	_pending_peers.clear()

	for pid in _verified_sockets.keys():
		var v_info: Dictionary = _verified_sockets[pid]
		var ws: WebSocketPeer = v_info["ws"]
		if ws != null:
			ws.close(1000, "Host closed session")
	_verified_sockets.clear()

	if _tcp_server != null:
		_tcp_server.stop()
		_tcp_server = null

	if _client_ws != null:
		_client_ws.close(1000, "Client left")
		_client_ws = null

	mode = Mode.OFFLINE
	in_race = false
	_waiting_for_all_loaded = false
	local_port = 0
	room_code = ""
	tunnel_url = ""
	tunnel_live = false
	local_peer_id = ""
	client_assigned_pin = ""
	connected_host_name = ""
	_client_hello_sent = false
	_client_was_open = false
	lobby_players.clear()

	if emit_signal and was_active:
		session_disconnected.emit(reason)


# ==============================================================================
# 4-DIGIT PIN APPROVAL ACTIONS (HOST SIDE)
# ==============================================================================
func get_pending_requests() -> Array[Dictionary]:
	var arr: Array[Dictionary] = []
	for req_id in _pending_peers.keys():
		var info: Dictionary = _pending_peers[req_id]
		if bool(info.get("hello_received", false)):
			arr.append({
				"req_id": str(req_id),
				"name": str(info.get("name", "Player")),
				"attempts_left": int(info.get("attempts_left", PIN_MAX_ATTEMPTS)),
			})
	return arr


func submit_host_pin(req_id: String, typed_pin: String) -> bool:
	if mode != Mode.HOST or not _pending_peers.has(req_id):
		return false

	var info: Dictionary = _pending_peers[req_id]
	var expected: String = str(info.get("pin", ""))
	var cleaned: String = typed_pin.strip_edges()

	if cleaned == expected and not expected.is_empty():
		if lobby_players.size() >= MAX_PLAYERS:
			_reject_pending(req_id, "lobby_full")
			return false

		# BOOM — Verified! Promote peer to verified lobby player
		var ws: WebSocketPeer = info["ws"]
		_pending_peers.erase(req_id)
		pending_join_removed.emit(req_id)

		var peer_id: String = "p_%d" % _next_peer_seq
		_next_peer_seq += 1

		_verified_sockets[peer_id] = {
			"ws": ws,
			"ping_ms": 0,
			"last_ping_sent": 0,
			"race_loaded": false,
		}
		var peer_name: String = str(info.get("name", "RACER"))
		lobby_players.append({
			"peer_id": peer_id,
			"name": peer_name,
			"car_id": str(info.get("car_id", "solaris_gt")),
			"livery": int(info.get("livery", 0)),
			"ready": false,
			"is_host": false,
			"ping_ms": 0,
		})

		_ws_send(ws, {
			"t": "approved",
			"peer_id": peer_id,
			"lobby": _build_lobby_snapshot(),
		})
		_broadcast_lobby_state()
		peer_verified.emit(peer_id, peer_name)
		return true

	# Wrong PIN entered by host
	var left: int = int(info.get("attempts_left", PIN_MAX_ATTEMPTS)) - 1
	info["attempts_left"] = left
	pin_attempt_failed.emit(req_id, left)
	if left <= 0:
		_reject_pending(req_id, "pin_attempts_exceeded")
	return false


func reject_join_request(req_id: String) -> void:
	if mode == Mode.HOST and _pending_peers.has(req_id):
		_reject_pending(req_id, "host_declined")


func _reject_pending(req_id: String, reason: String) -> void:
	if not _pending_peers.has(req_id):
		return
	var info: Dictionary = _pending_peers[req_id]
	var ws: WebSocketPeer = info["ws"]
	if ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws_send(ws, {"t": "rejected", "reason": reason})
		ws.close(1000, reason)
	_pending_peers.erase(req_id)
	pending_join_removed.emit(req_id)


func kick_player(peer_id: String) -> void:
	if mode != Mode.HOST or peer_id == "host":
		return
	if _verified_sockets.has(peer_id):
		var ws: WebSocketPeer = _verified_sockets[peer_id]["ws"]
		if ws != null:
			_ws_send(ws, {"t": "kicked", "reason": "host_kicked"})
			ws.close(1000, "Kicked")
		_verified_sockets.erase(peer_id)
	_remove_lobby_player(peer_id)
	_broadcast_lobby_state()


# ==============================================================================
# LOBBY UPDATES & SYNCHRONIZED RACE START
# ==============================================================================
func update_local_car(car_id: String, livery_idx: int) -> void:
	local_car_id = car_id
	local_livery = livery_idx
	if mode == Mode.HOST:
		for p in lobby_players:
			if str(p["peer_id"]) == "host":
				p["car_id"] = car_id
				p["livery"] = livery_idx
				break
		_broadcast_lobby_state()
	elif mode == Mode.CLIENT and _client_ws != null and _client_ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws_send(_client_ws, {"t": "car_update", "car_id": car_id, "livery": livery_idx})


func set_local_ready(ready_state: bool) -> void:
	local_ready = ready_state
	if mode == Mode.HOST:
		for p in lobby_players:
			if str(p["peer_id"]) == "host":
				p["ready"] = ready_state
				break
		_broadcast_lobby_state()
	elif mode == Mode.CLIENT and _client_ws != null and _client_ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws_send(_client_ws, {"t": "ready_update", "ready": ready_state})


func host_update_settings(track_id: String, laps: int, ai_fill: bool, diff: int) -> void:
	if mode != Mode.HOST:
		return
	lobby_settings["track_id"] = track_id
	lobby_settings["laps"] = clampi(laps, 1, 5)
	lobby_settings["ai_fill"] = ai_fill
	lobby_settings["difficulty"] = clampi(diff, 0, 2)
	_broadcast_lobby_state()


func host_update_extra_settings(weather: String, mirror: bool, mp_mode: String, stock_only: bool) -> void:
	if mode != Mode.HOST:
		return
	lobby_settings["weather"] = weather
	lobby_settings["mirror"] = mirror
	lobby_settings["mp_mode"] = mp_mode
	lobby_settings["stock_only"] = stock_only
	_broadcast_lobby_state()


func send_chat_message(text: String, is_emote: bool = false) -> void:
	var clean: String = text.strip_edges().substr(0, 80)
	if clean.is_empty():
		return
	var entry: Dictionary = {"sender": local_name, "text": clean, "is_emote": is_emote}
	if mode == Mode.HOST:
		_push_chat(entry)
		_broadcast_to_verified({"t": "chat", "sender": local_name, "text": clean, "emote": is_emote})
	elif mode == Mode.CLIENT and _client_ws != null and _client_ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws_send(_client_ws, {"t": "chat", "text": clean, "emote": is_emote})


func host_broadcast_eliminated(racer_id: String) -> void:
	if mode == Mode.HOST:
		_broadcast_to_verified({"t": "eliminated", "id": racer_id})


func _push_chat(entry: Dictionary) -> void:
	chat_history.append(entry)
	if chat_history.size() > 24:
		chat_history.remove_at(0)
	chat_message_received.emit(str(entry["sender"]), str(entry["text"]), bool(entry["is_emote"]))
	EventBus.chat_message_received.emit(str(entry["sender"]), str(entry["text"]), bool(entry["is_emote"]))


func host_start_race() -> void:
	if mode != Mode.HOST:
		return

	var grid: Array[Dictionary] = []
	for p in lobby_players:
		grid.append({
			"id": str(p["peer_id"]),
			"name": str(p["name"]),
			"car_id": str(p["car_id"]),
			"livery": int(p["livery"]),
			"is_human": true,
		})

	var ai_fill: bool = bool(lobby_settings.get("ai_fill", true))
	if ai_fill:
		var ai_pool: Array = DataManager.championship.get("ai_drivers", [])
		var ai_idx: int = 0
		while grid.size() < MAX_PLAYERS and ai_idx < ai_pool.size():
			var d: Dictionary = ai_pool[ai_idx]
			grid.append({
				"id": "ai_%d" % ai_idx,
				"name": str(d.get("name", "Rival %d" % (ai_idx + 1))),
				"car_id": str(d.get("car_id", "solaris_gt")),
				"livery": int(d.get("livery", 0)),
				"is_human": false,
				"ai_cfg": d,
			})
			ai_idx += 1

	var config: Dictionary = {
		"track_id": str(lobby_settings.get("track_id", "coastal_sunset")),
		"laps": int(lobby_settings.get("laps", 3)),
		"difficulty": int(lobby_settings.get("difficulty", 1)),
		"weather": str(lobby_settings.get("weather", "clear")),
		"mirror": bool(lobby_settings.get("mirror", false)),
		"mp_mode": str(lobby_settings.get("mp_mode", "race")),
		"stock_only": bool(lobby_settings.get("stock_only", false)),
		"grid": grid,
	}

	in_race = true
	_waiting_for_all_loaded = true
	_load_wait_timer = 5.0
	for pid in _verified_sockets.keys():
		_verified_sockets[pid]["race_loaded"] = false

	_broadcast_to_verified({"t": "start_race", "config": config})
	race_start_received.emit(config)
	GameState.start_multiplayer_race(config)


func notify_race_scene_loaded() -> void:
	if mode == Mode.CLIENT and _client_ws != null and _client_ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws_send(_client_ws, {"t": "race_loaded"})
	elif mode == Mode.HOST:
		_check_all_peers_loaded()


func send_race_telemetry(payload: Dictionary) -> void:
	if mode == Mode.HOST:
		_broadcast_to_verified({"t": "state", "peer_id": "host", "d": payload})
	elif mode == Mode.CLIENT and _client_ws != null and _client_ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_ws_send(_client_ws, {"t": "state", "d": payload})


func host_broadcast_ai_telemetry(ai_list: Array) -> void:
	if mode == Mode.HOST and _verified_sockets.size() > 0:
		_broadcast_to_verified({"t": "ai_states", "list": ai_list})


func host_broadcast_race_finished(results: Dictionary) -> void:
	if mode == Mode.HOST:
		_broadcast_to_verified({"t": "race_finished", "results": results})


func host_return_to_lobby() -> void:
	if mode != Mode.HOST:
		return
	in_race = false
	_waiting_for_all_loaded = false
	for p in lobby_players:
		if not bool(p.get("is_host", false)):
			p["ready"] = false
	_broadcast_to_verified({"t": "return_lobby", "lobby": _build_lobby_snapshot()})
	return_to_lobby_received.emit()
	GameState.goto_multiplayer()


# ==============================================================================
# FRAME POLLING LOOP
# ==============================================================================
func _process(delta: float) -> void:
	if mode == Mode.OFFLINE:
		return

	if mode == Mode.HOST:
		_poll_cloudflared_status(delta)
		_poll_host_server(delta)
	elif mode == Mode.CLIENT:
		_poll_client_socket(delta)


func _poll_cloudflared_status(delta: float) -> void:
	if _http_dl != null and is_instance_valid(_http_dl):
		var total: int = _http_dl.get_body_size()
		var got: int = _http_dl.get_downloaded_bytes()
		if total > 0:
			var pct: int = clampi(int(round(float(got) * 100.0 / float(total))), 0, 99)
			cloudflared_download_progress.emit(pct)

	if _cloudflared_pid <= 0 or tunnel_live:
		return

	_tunnel_poll_timer += delta
	_tunnel_timeout -= delta
	if _tunnel_poll_timer >= 0.22:
		_tunnel_poll_timer = 0.0
		if FileAccess.file_exists(_cloudflared_log_path):
			var f := FileAccess.open(_cloudflared_log_path, FileAccess.READ)
			if f != null:
				var txt: String = f.get_as_text()
				f.close()
				var slug: String = extract_tunnel_slug(txt)
				if not slug.is_empty():
					room_code = slug
					tunnel_url = "https://%s.trycloudflare.com" % slug
					tunnel_live = true
					tunnel_status_changed.emit("live", room_code)
					tunnel_ready.emit(room_code, tunnel_url)
					return

	if _tunnel_timeout <= 0.0 and not tunnel_live:
		tunnel_failed.emit("Timed out waiting for trycloudflare.com URL", local_port)
		_tunnel_timeout = 99999.0


func _poll_host_server(delta: float) -> void:
	if _tcp_server == null:
		return

	# Accept new incoming TCP connections & upgrade to WebSocket
	while _tcp_server.is_connection_available():
		var tcp: StreamPeerTCP = _tcp_server.take_connection()
		if tcp == null:
			break
		var ws := WebSocketPeer.new()
		ws.inbound_buffer_size = 1048576
		ws.outbound_buffer_size = 1048576
		if ws.accept_stream(tcp) == OK:
			var req_id: String = "req_%d" % _next_req_seq
			_next_req_seq += 1
			_pending_peers[req_id] = {
				"ws": ws,
				"name": "",
				"car_id": "solaris_gt",
				"livery": 0,
				"pin": "%04d" % _rng.randi_range(1000, 9999),
				"attempts_left": PIN_MAX_ATTEMPTS,
				"hello_received": false,
			}

	# Poll pending peers awaiting 4-digit PIN verification
	var dead_pending: Array[String] = []
	for req_id in _pending_peers.keys():
		var info: Dictionary = _pending_peers[req_id]
		var ws: WebSocketPeer = info["ws"]
		ws.poll()
		var st: int = ws.get_ready_state()
		if st == WebSocketPeer.STATE_OPEN:
			while ws.get_available_packet_count() > 0:
				var msg: Dictionary = _parse_packet(ws)
				if str(msg.get("t", "")) == "hello" and not bool(info["hello_received"]):
					var pname: String = str(msg.get("name", "RACER")).strip_edges().substr(0, 18)
					if pname.is_empty():
						pname = "RACER"
					info["name"] = pname
					info["car_id"] = str(msg.get("car_id", "solaris_gt"))
					info["livery"] = int(msg.get("livery", 0))
					info["hello_received"] = true
					# Send the secret 4-digit PIN ONLY to the joining client!
					_ws_send(ws, {
						"t": "pin_assigned",
						"pin": str(info["pin"]),
						"host_name": local_name,
					})
					pending_join_request.emit(str(req_id), pname)
		elif st == WebSocketPeer.STATE_CLOSED:
			dead_pending.append(str(req_id))

	for req_id: String in dead_pending:
		var was_shown: bool = bool(_pending_peers[req_id].get("hello_received", false))
		_pending_peers.erase(req_id)
		if was_shown:
			pending_join_removed.emit(req_id)

	# Poll verified peers
	var dead_verified: Array[String] = []
	for pid in _verified_sockets.keys():
		var v_info: Dictionary = _verified_sockets[pid]
		var ws: WebSocketPeer = v_info["ws"]
		ws.poll()
		var st: int = ws.get_ready_state()
		if st == WebSocketPeer.STATE_OPEN:
			while ws.get_available_packet_count() > 0:
				var msg: Dictionary = _parse_packet(ws)
				_handle_host_verified_message(str(pid), msg)
		elif st == WebSocketPeer.STATE_CLOSED:
			dead_verified.append(str(pid))

	for pid: String in dead_verified:
		_verified_sockets.erase(pid)
		_remove_lobby_player(pid)
		_broadcast_lobby_state()
		if _waiting_for_all_loaded:
			_check_all_peers_loaded()

	# Synchronized race countdown wait grace timer
	if _waiting_for_all_loaded:
		_load_wait_timer -= delta
		if _load_wait_timer <= 0.0:
			_fire_go_countdown()

	# Periodic ping to measure latency for each verified client
	_ping_timer += delta
	if _ping_timer >= PING_INTERVAL:
		_ping_timer = 0.0
		var now_ms: int = Time.get_ticks_msec()
		for pid in _verified_sockets.keys():
			var v_info: Dictionary = _verified_sockets[pid]
			v_info["last_ping_sent"] = now_ms
			_ws_send(v_info["ws"], {"t": "ping", "ts": now_ms})


func _handle_host_verified_message(peer_id: String, msg: Dictionary) -> void:
	var t: String = str(msg.get("t", ""))
	match t:
		"car_update":
			for p in lobby_players:
				if str(p["peer_id"]) == peer_id:
					p["car_id"] = str(msg.get("car_id", "solaris_gt"))
					p["livery"] = int(msg.get("livery", 0))
					break
			_broadcast_lobby_state()
		"ready_update":
			for p in lobby_players:
				if str(p["peer_id"]) == peer_id:
					p["ready"] = bool(msg.get("ready", false))
					break
			_broadcast_lobby_state()
		"race_loaded":
			if _verified_sockets.has(peer_id):
				_verified_sockets[peer_id]["race_loaded"] = true
				_check_all_peers_loaded()
		"state":
			var data: Dictionary = msg.get("d", {})
			remote_telemetry_received.emit(peer_id, data)
			# Relay to all OTHER verified clients
			var relay_pkt: Dictionary = {"t": "state", "peer_id": peer_id, "d": data}
			for other_id in _verified_sockets.keys():
				if str(other_id) != peer_id:
					_ws_send(_verified_sockets[other_id]["ws"], relay_pkt)
		"chat":
			var sender_name: String = "RACER"
			for p in lobby_players:
				if str(p["peer_id"]) == peer_id:
					sender_name = str(p["name"])
					break
			var clean_txt: String = str(msg.get("text", "")).strip_edges().substr(0, 80)
			var is_em: bool = bool(msg.get("emote", false))
			if not clean_txt.is_empty():
				_push_chat({"sender": sender_name, "text": clean_txt, "is_emote": is_em})
				_broadcast_to_verified({"t": "chat", "sender": sender_name, "text": clean_txt, "emote": is_em})
		"pong":
			var sent_ts: int = int(msg.get("ts", 0))
			if sent_ts > 0 and _verified_sockets.has(peer_id):
				var rtt: int = maxi(1, Time.get_ticks_msec() - sent_ts)
				_verified_sockets[peer_id]["ping_ms"] = rtt
				for p in lobby_players:
					if str(p["peer_id"]) == peer_id:
						p["ping_ms"] = rtt
						break
				if not in_race:
					_broadcast_lobby_state()


func _check_all_peers_loaded() -> void:
	if not _waiting_for_all_loaded:
		return
	for pid in _verified_sockets.keys():
		if not bool(_verified_sockets[pid].get("race_loaded", false)):
			return
	_fire_go_countdown()


func _fire_go_countdown() -> void:
	_waiting_for_all_loaded = false
	_broadcast_to_verified({"t": "go_countdown"})
	race_countdown_go.emit()


func _poll_client_socket(_delta: float) -> void:
	if _client_ws == null:
		return
	_client_ws.poll()
	var st: int = _client_ws.get_ready_state()

	if st == WebSocketPeer.STATE_OPEN:
		_client_was_open = true
		if not _client_hello_sent:
			_client_hello_sent = true
			_ws_send(_client_ws, {
				"t": "hello",
				"name": local_name,
				"car_id": local_car_id,
				"livery": local_livery,
			})
		while _client_ws.get_available_packet_count() > 0:
			var msg: Dictionary = _parse_packet(_client_ws)
			_handle_client_message(msg)
	elif st == WebSocketPeer.STATE_CLOSED:
		var reason: String = "connection_failed" if not _client_was_open else "host_disconnected"
		stop_session(true, reason)


func _handle_client_message(msg: Dictionary) -> void:
	var t: String = str(msg.get("t", ""))
	match t:
		"pin_assigned":
			client_assigned_pin = str(msg.get("pin", ""))
			connected_host_name = str(msg.get("host_name", "HOST"))
			client_pin_received.emit(client_assigned_pin, connected_host_name)
		"approved":
			local_peer_id = str(msg.get("peer_id", ""))
			_apply_lobby_snapshot(msg.get("lobby", {}))
			client_approved.emit()
		"rejected":
			var r: String = str(msg.get("reason", "declined"))
			stop_session(false)
			client_rejected.emit(r)
		"kicked":
			stop_session(true, "kicked")
		"lobby_state":
			_apply_lobby_snapshot(msg.get("lobby", {}))
		"start_race":
			in_race = true
			var cfg: Dictionary = msg.get("config", {})
			race_start_received.emit(cfg)
			GameState.start_multiplayer_race(cfg)
		"go_countdown":
			race_countdown_go.emit()
		"state":
			var pid: String = str(msg.get("peer_id", ""))
			var data: Dictionary = msg.get("d", {})
			if pid != local_peer_id:
				remote_telemetry_received.emit(pid, data)
		"ai_states":
			var ai_list: Array = msg.get("list", [])
			ai_telemetry_received.emit(ai_list)
		"race_finished":
			var res: Dictionary = msg.get("results", {})
			race_results_received.emit(res)
		"return_lobby":
			in_race = false
			_apply_lobby_snapshot(msg.get("lobby", {}))
			return_to_lobby_received.emit()
			GameState.goto_multiplayer()
		"ping":
			_ws_send(_client_ws, {"t": "pong", "ts": int(msg.get("ts", 0))})
		"chat":
			var sender_n: String = str(msg.get("sender", "RACER"))
			var c_txt: String = str(msg.get("text", ""))
			var c_em: bool = bool(msg.get("emote", false))
			if not c_txt.is_empty():
				_push_chat({"sender": sender_n, "text": c_txt, "is_emote": c_em})
		"eliminated":
			var elim_id: String = str(msg.get("id", ""))
			if not elim_id.is_empty():
				peer_eliminated_received.emit(elim_id)


# ==============================================================================
# HELPERS
# ==============================================================================
func _build_lobby_snapshot() -> Dictionary:
	return {
		"players": lobby_players.duplicate(true),
		"settings": lobby_settings.duplicate(true),
	}


func _apply_lobby_snapshot(snap: Dictionary) -> void:
	var raw_players: Array = snap.get("players", [])
	lobby_players.clear()
	for p in raw_players:
		lobby_players.append(p as Dictionary)
	var raw_settings: Dictionary = snap.get("settings", {})
	if not raw_settings.is_empty():
		lobby_settings = raw_settings.duplicate(true)
	lobby_updated.emit()


func _broadcast_lobby_state() -> void:
	_broadcast_to_verified({"t": "lobby_state", "lobby": _build_lobby_snapshot()})
	lobby_updated.emit()


func _broadcast_to_verified(msg: Dictionary) -> void:
	var txt: String = JSON.stringify(msg)
	for pid in _verified_sockets.keys():
		var ws: WebSocketPeer = _verified_sockets[pid]["ws"]
		if ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
			ws.send_text(txt)


func _remove_lobby_player(peer_id: String) -> void:
	for i in range(lobby_players.size() - 1, -1, -1):
		if str(lobby_players[i].get("peer_id", "")) == peer_id:
			lobby_players.remove_at(i)


func _ws_send(ws: WebSocketPeer, msg: Dictionary) -> void:
	if ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(JSON.stringify(msg))


func _parse_packet(ws: WebSocketPeer) -> Dictionary:
	var raw: PackedByteArray = ws.get_packet()
	var txt: String = raw.get_string_from_utf8()
	var parsed: Variant = JSON.parse_string(txt)
	if parsed is Dictionary:
		return parsed as Dictionary
	return {}
