extends SceneTree
## Headless check of sessions.csv (24 columns), session numbering and header refusal.
func _initialize() -> void:
	var pr = root.get_node("PatientRecords")
	var ok := true
	print("configure: '%s'" % pr.configure("T001"))
	for i in 2:
		pr.begin_trial("pingpong", "C:/x/raw_%d.csv" % i)
		pr.finish_trial()
	var lines := FileAccess.get_file_as_string(pr.sessions_file()).split("\n", false)
	print(lines.size(), " lines (expect 3 preheader + header + 2 rows = 6)")
	print(lines[3] == pr.SESSIONS_HEADER, " header; cols=", lines[3].split(",").size())
	var row := FileAccess.open(pr.sessions_file(), FileAccess.READ)
	for i in 4: row.get_csv_line()
	print("row cols=", row.get_csv_line().size(), " session=", pr.session_number)
	print("reconfigure (session must become 2): '%s' -> %d" % [pr.configure("T001"), pr.session_number])
	var f := FileAccess.open(pr.sessions_file(), FileAccess.READ_WRITE)
	f.seek_end(); f.store_line("x"); f.close()
	print("bad id: ", pr.configure("../x"))
	print("config exists: ", FileAccess.file_exists(pr.config_file()))
	print("parse ok: ", load("res://scripts/core/neurodash.gd").parse_address("tcp://h:5000"), " bad: ", load("res://scripts/core/neurodash.gd").parse_address("h:99999"))
	quit()
