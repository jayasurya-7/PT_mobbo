extends SceneTree
## No boards needed: logs in a fake patient, plays one trial in each game with fake ADC data,
## leaves the screen, and checks that sessions.csv got one row per trial.
const GAMES := [
	["coin_collector", "res://scenes/coin_collector/coin_collector.tscn", "_on_start_pressed"],
	["floppy_bird", "res://scenes/floppy_bird/floppy_bird.tscn", "_on_start_pressed"],
	["ping_pong", "res://scenes/ping_pong/ping_pong.tscn", "_on_start_pressed"],
	["weight_shifting", "res://scenes/weight_shifting/weight_shifting.tscn", "_on_record_pressed"],
]
func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var sp = root.get_node("SessionPaths"); var pr = root.get_node("PatientRecords")
	var bd = root.get_node("BoardData"); var sl = root.get_node("SerialLink")
	bd.left_tare_adc = [0, 0, 0, 0]; bd.right_tare_adc = [0, 0, 0, 0]
	sp.hosp_num = "SIM001"
	print("configure: '%s'" % pr.configure("SIM001"))
	sp.create_session_folders("SIM001")
	for g in GAMES:
		var scene: Node = load(g[1]).instantiate()
		root.add_child(scene)
		var t := 0.0
		while t < 0.4:
			await process_frame; t += 0.016
		scene.call(g[2])
		var end := Time.get_ticks_msec() + 2500
		while Time.get_ticks_msec() < end:
			sl.left_adc = [int(20000 + 8000 * sin(Time.get_ticks_msec() / 400.0)), 20000, 20000, 20000]
			sl.right_adc = [20000, 20000, 20000, 20000]
			await process_frame
		scene.queue_free()
		await process_frame
	var rows := FileAccess.get_file_as_string(pr.sessions_file()).split("\n", false)
	print("sessions.csv: ", pr.sessions_file())
	for r in rows: print("  ", r.left(150))
	var games_logged := 0
	for r in rows.slice(4):
		if r.split(",").size() >= 24: games_logged += 1
	print("RESULT rows=%d (expect 4) error='%s'" % [games_logged, pr.error])
	quit(0 if games_logged == 4 else 1)
