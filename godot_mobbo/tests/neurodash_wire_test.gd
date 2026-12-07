extends SceneTree
## Needs a fake server on NEURODASH_SERVER_IP/PORT: checks sync, claim and CSV upload framing.
func _initialize() -> void:
	var nd = load("res://scripts/core/neurodash.gd")
	var dir := OS.get_environment("MOBBO_DATA_DIR")
	var cfg := {"ip": "127.0.0.1", "port": 59999, "device": "MOBBO", "client": "T", "patients_file": dir.path_join("patients.json"), "patient_dir": "", "last_patient_dir": ""}
	var r = nd.sync_task(cfg)
	print("sync: ", r)
	print("patients.json: ", FileAccess.file_exists(cfg.patients_file))
	print("claim ok: ", nd.claim_task(cfg, "P001"))
	print("claim busy: ", nd.claim_task(cfg, "BUSY"))
	var f := FileAccess.open(dir.path_join("sessions.csv"), FileAccess.WRITE)
	f.store_string("a,b\n1,2\n"); f.close()
	print("upload: ", nd.send_file_task(cfg, dir.path_join("sessions.csv")))
	cfg.port = 59998
	print("down claim (must be granted): ", nd.claim_task(cfg, "P001"))
	quit()
