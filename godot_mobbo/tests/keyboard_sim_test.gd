extends SceneTree
## KeyboardSim: pressing arrows must move the combined COP the right way, through the real BoardData math.
func _key(code: int, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)

func _cop() -> Vector2:
	var sl = root.get_node("SerialLink")
	var c = root.get_node("BoardData").combined_cop(sl.left_forces(), sl.right_forces())
	return c if c != null else Vector2.INF

func _hold(code: int, secs: float) -> void:
	_key(code, true)
	var end := Time.get_ticks_msec() + int(secs * 1000)
	while Time.get_ticks_msec() < end:
		await process_frame
	_key(code, false)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var sim = root.get_node("KeyboardSim")
	sim.set_active(true)
	for i in 10: await process_frame
	var c0 := _cop()
	print("centre COP: ", c0, " total kg ", root.get_node("BoardData").total_weight(root.get_node("SerialLink").left_forces()) + root.get_node("BoardData").total_weight(root.get_node("SerialLink").right_forces()))
	await _hold(KEY_RIGHT, 0.5); var cr := _cop()
	for i in 90: await process_frame
	await _hold(KEY_LEFT, 0.5); var cl := _cop()
	for i in 90: await process_frame
	await _hold(KEY_UP, 0.5); var cu := _cop()
	for i in 90: await process_frame
	await _hold(KEY_DOWN, 0.5); var cd := _cop()
	print("right x=%.2f  left x=%.2f  up y=%.2f  down y=%.2f" % [cr.x, cl.x, cu.y, cd.y])
	var ok: bool = cr.x > c0.x + 1.0 and cl.x < c0.x - 1.0 and cu.y != cd.y
	print("RESULT ", "PASS" if ok else "FAIL", "  (up-vs-down y: ", "front positive" if cu.y > cd.y else "front negative", ")")
	sim.set_active(false)
	quit(0 if ok else 1)
