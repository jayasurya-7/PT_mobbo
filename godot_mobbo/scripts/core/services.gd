extends Node
## Autoload "Services": settings (user://application.cfg), login/logout orchestration for the NeuroDash
## server, the trial-end upload hook, and the hidden developer toggle (Ctrl+Shift+X).
## Server work itself lives in NeuroDash. Nothing here can block therapy: every call fails open.
signal session_checked(allowed, message)
signal advanced_changed

var settings = ConfigFile.new()
var session_lost = false
var login_pending = false
var message = "NeuroDash off"
## Developer widgets (server settings button) are only visible while this is true.
var advanced = false

func _ready() -> void:
	settings.load("user://application.cfg")
	get_tree().set_auto_accept_quit(false)

func save() -> void:
	settings.save("user://application.cfg")

## Scripted test runs must never reach the real server on this computer.
static func scripted() -> bool:
	return "--script" in OS.get_cmdline_args()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.ctrl_pressed and event.shift_pressed and event.keycode == KEY_X:
		advanced = not advanced
		advanced_changed.emit()
		get_viewport().set_input_as_handled()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_app()

## Frees the patient for other laptops, then quits.
func quit_app() -> void:
	NeuroDash.release_blocking()
	get_tree().quit()

## Asks the server whether this laptop may train `id`. Returns [allowed, message] (also emits session_checked).
func login(id: String) -> Array:
	if login_pending: return [false, "Login already in progress."]
	session_lost = false
	if scripted() or not NeuroDash.enabled():
		session_checked.emit(true, "")
		return [true, ""]
	login_pending = true
	var box: Array = []
	NeuroDash.claim(id, func(result): box.append(result))
	while box.is_empty(): await get_tree().process_frame
	login_pending = false
	var granted = bool(box[0].granted)
	var text = "" if granted else NeuroDash.holder_text(id, box[0].holder)
	if not granted: session_lost = true
	session_checked.emit(granted, text)
	return [granted, text]

## Called after the trial's sessions.csv row is on disk: upload, and confirm the lock is still ours.
func trial_ended() -> void:
	if scripted() or not NeuroDash.enabled(): return
	NeuroDash.upload_session()
	NeuroDash.renew_claim()

func logout() -> void:
	NeuroDash.release()
	session_lost = false

## "Upload data now". Returns what was started.
func upload_all() -> String:
	if not NeuroDash.enabled(): return "NeuroDash is off. Switch it on in the developer screen (Ctrl+Shift+X)."
	NeuroDash.upload_session()
	return "Uploading sessions, config and assessments to the NeuroDash server…"

func neurodash(login_mode: bool) -> void:
	if login_mode: NeuroDash.sync_patients()
	else: NeuroDash.upload_session()
	message = "NeuroDash: working…"
