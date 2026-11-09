extends Node
## Autoload "CSPBridge": runs python/protocol.py as a subprocess and exchanges one JSON
## object per line over stdin/stdout (see python/protocol.py for the message types).
##
## Gameplay never blocks: a background thread reads the engine's stdout, the main thread
## polls the results, and callers simply `await CSPBridge.call_engine("discover", {...})`.
## Requires Godot 4.3+ (OS.execute_with_pipe).

signal engine_ready()
signal engine_failed(message: String)

const REQUEST_TIMEOUT_MS := 8000
const HANDSHAKE_TIMEOUT_MS := 5000
const PROTOCOL_VERSION := 1

var ready_flag: bool = false
var status_text: String = "Engine not started."
var python_command: String = ""
var evidence_links: Dictionary = {}

var _pid: int = -1
var _stdio: FileAccess = null
var _stderr: FileAccess = null
var _reader: Thread = null
var _err_reader: Thread = null
var _mutex := Mutex.new()
var _inbox: Array = []
var _err_lines: Array = []
var _running: bool = false
var _starting: bool = false
var _next_id: int = 0
var _pending: Dictionary = {}


# ------------------------------------------------------------------ lifecycle
func start() -> bool:
	## Finds Python, launches the engine and performs the handshake. Safe to call again.
	if ready_flag:
		return true
	if _starting:
		while _starting:
			await get_tree().process_frame
		return ready_flag
	_starting = true
	_shutdown_process(false)

	var script_path: String = _find_path("python/protocol.py")
	var data_dir: String = _find_path("data")
	if script_path == "" or data_dir == "":
		_fail("Could not find the 'python' and 'data' folders next to the game. See README.md.")
		_starting = false
		return false

	var tried: PackedStringArray = []
	var last_err: String = ""
	for cand in _python_candidates():
		var cmd: String = cand[0]
		var args: PackedStringArray = PackedStringArray(cand[1])
		args.append(script_path)
		args.append("--data")
		args.append(data_dir)
		var info: Dictionary = OS.execute_with_pipe(cmd, args)
		if info.is_empty():
			tried.append(cmd)
			continue
		_attach(info)
		var ok: bool = await _handshake()
		if ok:
			python_command = cmd
			ready_flag = true
			status_text = "CSP engine ready (%s)." % cmd
			_starting = false
			engine_ready.emit()
			return true
		last_err = _collect_stderr()
		tried.append(cmd)
		_shutdown_process(true)

	var msg := "Python 3 was not found (tried: %s)." % ", ".join(tried)
	if last_err != "":
		msg += " Last error: " + last_err
	msg += " Install Python 3 from python.org and tick 'Add python.exe to PATH'."
	_fail(msg)
	_starting = false
	return false


func stop() -> void:
	_shutdown_process(true)


func _exit_tree() -> void:
	_shutdown_process(true)


func _fail(message: String) -> void:
	ready_flag = false
	status_text = message
	engine_failed.emit(message)


func _python_candidates() -> Array:
	if OS.get_name() == "Windows":
		return [["python", []], ["py", ["-3"]], ["python3", []]]
	return [["python3", []], ["python", []]]


func _find_path(rel: String) -> String:
	var p: String = ProjectSettings.globalize_path("res://" + rel)
	if FileAccess.file_exists(p) or DirAccess.dir_exists_absolute(p):
		return p
	p = OS.get_executable_path().get_base_dir().path_join(rel)
	if FileAccess.file_exists(p) or DirAccess.dir_exists_absolute(p):
		return p
	return ""


func _attach(info: Dictionary) -> void:
	_pid = int(info["pid"])
	_stdio = info["stdio"]
	_stderr = info["stderr"]
	_running = true
	_inbox.clear()
	_err_lines.clear()
	_pending.clear()
	_reader = Thread.new()
	_reader.start(_reader_loop)
	_err_reader = Thread.new()
	_err_reader.start(_stderr_loop)


func _handshake() -> bool:
	var t0: int = Time.get_ticks_msec()
	var waiter: Dictionary = {"resp": null}
	_request_into(waiter, "hello", {})
	while waiter["resp"] == null:
		await get_tree().process_frame
		if Time.get_ticks_msec() - t0 > HANDSHAKE_TIMEOUT_MS:
			return false
		if _pid > 0 and not OS.is_process_running(_pid) and _inbox.is_empty():
			return false
	var resp: Dictionary = waiter["resp"]
	if not resp.get("ok", false):
		return false
	var data: Dictionary = resp.get("data", {})
	if int(data.get("protocol", -1)) != PROTOCOL_VERSION:
		status_text = "Engine protocol mismatch."
		return false
	evidence_links = data.get("evidence_links", {})
	return true


func _request_into(waiter: Dictionary, type: String, payload: Dictionary) -> void:
	_next_id += 1
	var id: int = _next_id
	var msg: Dictionary = payload.duplicate(true)
	msg["id"] = id
	msg["type"] = type
	_pending[id] = {"t": Time.get_ticks_msec(), "waiter": waiter}
	_write_line(JSON.stringify(msg))


func _write_line(line: String) -> void:
	if _stdio != null:
		_stdio.store_line(line)
		_stdio.flush()


func _shutdown_process(kill_now: bool) -> void:
	_running = false
	ready_flag = false
	if _pid > 0:
		if kill_now and _stdio != null and OS.is_process_running(_pid):
			_write_line(JSON.stringify({"id": 0, "type": "shutdown"}))
			var t0: int = Time.get_ticks_msec()
			while OS.is_process_running(_pid) and Time.get_ticks_msec() - t0 < 400:
				OS.delay_msec(10)
		if OS.is_process_running(_pid):
			OS.kill(_pid)
	_pid = -1
	if _reader != null:
		_reader.wait_to_finish()
		_reader = null
	if _err_reader != null:
		_err_reader.wait_to_finish()
		_err_reader = null
	_stdio = null
	_stderr = null
	for id in _pending.keys():
		_pending[id]["waiter"]["resp"] = {"id": id, "ok": false, "error": {"code": "engine_offline", "message": "The engine stopped."}}
	_pending.clear()


# ------------------------------------------------------------------ threads
func _reader_loop() -> void:
	while _running:
		var line: String = _stdio.get_line()
		if line.is_empty():
			if _pid <= 0 or not OS.is_process_running(_pid):
				break
			OS.delay_msec(2)
			continue
		_mutex.lock()
		_inbox.append(line)
		_mutex.unlock()


func _stderr_loop() -> void:
	while _running:
		var line: String = _stderr.get_line()
		if line.is_empty():
			if _pid <= 0 or not OS.is_process_running(_pid):
				break
			OS.delay_msec(10)
			continue
		_mutex.lock()
		_err_lines.append(line)
		_mutex.unlock()


func _collect_stderr() -> String:
	_mutex.lock()
	var text: String = " ".join(PackedStringArray(_err_lines))
	_mutex.unlock()
	return text.strip_edges()


# ------------------------------------------------------------------ main-thread polling
func _process(_delta: float) -> void:
	if _inbox.is_empty() and _pending.is_empty():
		return
	_mutex.lock()
	var lines: Array = _inbox.duplicate()
	_inbox.clear()
	_mutex.unlock()
	for line in lines:
		var parsed: Variant = JSON.parse_string(line)
		if parsed is Dictionary:
			var id: int = int(parsed.get("id", -1))
			if _pending.has(id):
				var entry: Dictionary = _pending[id]
				_pending.erase(id)
				entry["waiter"]["resp"] = parsed
	var now: int = Time.get_ticks_msec()
	for id in _pending.keys():
		var entry: Dictionary = _pending[id]
		if now - int(entry["t"]) > REQUEST_TIMEOUT_MS:
			_pending.erase(id)
			entry["waiter"]["resp"] = {"id": id, "ok": false, "error": {"code": "timeout", "message": "The CSP engine did not answer in time."}}


# ------------------------------------------------------------------ public API
func call_engine(type: String, payload: Dictionary = {}) -> Dictionary:
	## Sends a request and awaits the response. Always returns a Dictionary with "ok".
	if _stdio == null or not _running:
		return {"ok": false, "error": {"code": "engine_offline", "message": "The CSP engine is not running."}}
	var waiter: Dictionary = {"resp": null}
	_request_into(waiter, type, payload)
	while waiter["resp"] == null:
		await get_tree().process_frame
	return waiter["resp"]
