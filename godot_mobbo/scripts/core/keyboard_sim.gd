extends Node
## Autoload "KeyboardSim": stands in for the two boards so everything can be tested from the keyboard.
## F9 toggles it. While on, arrows (or WASD) lean the simulated patient:
##   Left/Right (A/D)  shift weight left/right      Up/Down (W/S)  shift front/back
##   Shift = bigger lean, R = back to centre, [ / ] = less / more total weight
## Lean springs back to centre when the keys are released. The fake packets go through the same path as
## real ones (SerialLink.left_adc/right_adc, tare, BoardData.log_packet), so force, COP, games, raw logs and
## sessions.csv behave exactly as with boards. Don't switch it on while real boards are streaming.

const RATE_HZ := 50.0
const LEAN_SPEED := 1.6     # lean units per second while a key is held
const SPRING := 3.0         # return speed when released
const MAX_LEAN := 0.8

var active := false
var ml := 0.0               # -1 left ... +1 right
var ap := 0.0               # -1 back ... +1 front
var total_kg := 60.0
var _accum := 0.0
var _label: Label
var _saved_ports := ["", ""]

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(12, 8)
	_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	_label.add_theme_color_override("font_outline_color", Color.BLACK)
	_label.add_theme_constant_override("outline_size", 6)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.visible = false
	layer.add_child(_label)

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	if event.pressed and not event.echo and event.keycode == KEY_F9:
		set_active(not active)
		get_viewport().set_input_as_handled()
		return
	if not active:
		return
	# Keep the lean keys away from the UI's focus navigation.
	if event.physical_keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_A, KEY_D, KEY_W, KEY_S]:
		get_viewport().set_input_as_handled()
	elif event.pressed and not event.echo:
		if event.physical_keycode == KEY_R:
			ml = 0.0
			ap = 0.0
		elif event.physical_keycode == KEY_BRACKETLEFT:
			total_kg = maxf(10.0, total_kg - 5.0)
		elif event.physical_keycode == KEY_BRACKETRIGHT:
			total_kg = minf(150.0, total_kg + 5.0)

func set_active(on: bool) -> void:
	active = on
	_label.visible = on
	if on:
		_saved_ports = [SerialLink.left_port, SerialLink.right_port]
		SerialLink.left_port = "KEYBOARD"
		SerialLink.right_port = "KEYBOARD"
		BoardData.left_tare_adc = [0, 0, 0, 0]   # zero tare: forces come straight from the gains
		BoardData.right_tare_adc = [0, 0, 0, 0]
	else:
		SerialLink.left_port = _saved_ports[0]
		SerialLink.right_port = _saved_ports[1]
		SerialLink.left_adc = []
		SerialLink.right_adc = []
		BoardData.left_tare_adc = []
		BoardData.right_tare_adc = []
		ml = 0.0
		ap = 0.0

func _process(delta: float) -> void:
	if not active:
		return
	_update_lean(delta)
	_label.text = "KEYBOARD SIM  -  arrows/WASD lean, Shift more, R centre, [ ] weight (%d kg), F9 off   |   ML %+.2f  AP %+.2f" % [total_kg, ml, ap]
	_accum += delta
	var step := 1.0 / RATE_HZ
	while _accum >= step:
		_accum -= step
		_emit_packets()

func _update_lean(delta: float) -> void:
	var dx := int(Input.is_physical_key_pressed(KEY_RIGHT) or Input.is_physical_key_pressed(KEY_D)) \
		- int(Input.is_physical_key_pressed(KEY_LEFT) or Input.is_physical_key_pressed(KEY_A))
	var dy := int(Input.is_physical_key_pressed(KEY_UP) or Input.is_physical_key_pressed(KEY_W)) \
		- int(Input.is_physical_key_pressed(KEY_DOWN) or Input.is_physical_key_pressed(KEY_S))
	var boost := 1.8 if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0
	ml = _approach(ml, dx, delta, boost)
	ap = _approach(ap, dy, delta, boost)

func _approach(value: float, direction: int, delta: float, boost: float) -> float:
	if direction != 0:
		return clampf(value + direction * LEAN_SPEED * boost * delta, -1.0, 1.0)
	return move_toward(value, 0.0, SPRING * delta)

## Per-sensor weights (kg) of both boards for the current lean, in the active layout.
func sensor_kg() -> Array:
	var l := ml * MAX_LEAN
	var f := ap * MAX_LEAN
	var tb := BoardData.is_top_bottom()
	var weights := []   # [board0 x4, board1 x4]
	for board in 2:
		for i in 4:
			var w := 1.0
			var front := i < 2                    # sensors 1,2 = front edge
			var left_side := i == 0 or i == 3     # sensors 1,4 = left edge
			if tb:
				w *= (1.0 + f) if board == 0 else (1.0 - f)   # board 0 = top/front
				w *= (1.0 - l) if left_side else (1.0 + l)
			else:
				w *= (1.0 - l) if board == 0 else (1.0 + l)   # board 0 = left
				w *= (1.0 + f * 0.75) if front else (1.0 - f * 0.75)
			weights.append(maxf(w, 0.0))
	var sum := 0.0
	for w in weights:
		sum += w
	for i in weights.size():
		weights[i] = weights[i] / sum * total_kg
	return weights

func _emit_packets() -> void:
	var kg := sensor_kg()
	for board in 2:
		var side := "left" if board == 0 else "right"
		var gains: Array = BoardData.gains_for(side)
		var adc := []
		for i in 4:
			adc.append(int(round(kg[board * 4 + i] / gains[i])))
		if board == 0:
			SerialLink.left_adc = adc
			SerialLink.left_received_ms = Time.get_ticks_msec()
		else:
			SerialLink.right_adc = adc
			SerialLink.right_received_ms = Time.get_ticks_msec()
		BoardData.log_packet(side, adc)
		SerialLink.board_updated.emit(side)
