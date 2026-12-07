extends Node
## Autoload "PatientRecords": the per-patient files the NeuroDash server reads.
##   <Trail_data>/<id>/configdata.csv           patient profile (12 columns, one row per save)
##   <Trail_data>/<id>/sessions/sessions.csv    one row per finished trial (24 columns, exact order)
## The per-session raw/game data stays where SessionPaths puts it; this is the summary layer on top.
## GameRecorder calls begin_trial()/finish_trial(), so every game is covered without touching its code.
## A failed write never loses the trial: raw data is already on disk and the next finish retries nothing
## silently -- `error` holds the reason for the UI.

const SESSIONS_HEADER := "SessionNumber,DateTime,TrialNumberDay,TrialNumberSession,TrialStartTime,TrialStopTime,TrialRawDataFile,Movement,TrainingPlaneAngle,GameName,ReachSpeed,GameParameter,GameDuration,SuccessRate,MoveTime,CurrentTargets,CurrentHits,CurrentMisses,CummulativeTargets,CummulativeHits,CummulativeMisses,currentStar,CummulativeStars,RawDataFileName"
const CONFIG_HEADER := "HomerID,StartDate,EndDate,TotalTime,ML,AP,MLAP,ForeArmLength,UpperArmLength,TrainingSide,Location,Group"
const MOVEMENT := "balance"

var user_id := ""
var session_number := 0
var session_datetime := ""
var error := ""
## Rows already in sessions.csv (dictionaries of Movement/date/session) for the trial counters.
var history: Array = []
var _trial := {}

static func valid_id(id: String) -> bool:
	return id != "" and id.length() <= 40 and id == id.validate_filename() and id != "." and id != ".."

func patient_dir() -> String:
	return SessionPaths.new_path_signin.path_join(user_id)

func sessions_file() -> String:
	return patient_dir().path_join("sessions/sessions.csv")

func config_file() -> String:
	return patient_dir().path_join("configdata.csv")

func location() -> String:
	return str(Services.settings.get_value("app", "location", ""))

## Called at login. Returns "" or an error text. Creates the folders and files, continues session numbers.
func configure(id: String) -> String:
	user_id = ""
	error = ""
	if not valid_id(id):
		return "Use a hospital number containing letters, numbers, underscores or dashes."
	user_id = id
	DirAccess.make_dir_recursive_absolute(patient_dir().path_join("sessions"))
	history.clear()
	session_number = 1
	session_datetime = Time.get_datetime_string_from_system(false, true)
	var path := sessions_file()
	if FileAccess.file_exists(path):
		var problem := _load_history(path)
		if problem != "":
			error = problem
			return problem
	else:
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f == null:
			error = "Cannot create %s" % path
			return error
		f.store_line(":Location: %s" % location())
		f.store_line(":Device: %s" % NeuroDash.effective_device())
		f.store_line(":User: %s" % id)
		f.store_line(SESSIONS_HEADER)
		f.close()
	_ensure_config()
	return ""

func _load_history(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return "Cannot read %s" % path
	var header_seen := false
	var highest := 0
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() == 0 or (row.size() == 1 and row[0] == ""):
			continue
		if not header_seen:
			if row[0].begins_with(":"):
				continue
			if ",".join(row).trim_prefix("﻿") != SESSIONS_HEADER:
				return "Existing sessions.csv has an incompatible header; no data changed."
			header_seen = true
			continue
		if row.size() != 24:
			continue
		history.append({"session": row[0].to_int(), "date": row[4].get_slice(" ", 0).get_slice("T", 0), "movement": row[7]})
		highest = maxi(highest, row[0].to_int())
	f.close()
	if not header_seen:
		return "Existing sessions.csv has no header; no data changed."
	session_number = highest + 1
	return ""

## configdata.csv starts with one row from the master list; the server reads HomerID from it.
func _ensure_config() -> void:
	var path := config_file()
	if FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return
	f.store_line(CONFIG_HEADER)
	var side := SessionPaths.amp_side if SessionPaths.hosp_num == user_id else ""
	f.store_csv_line(PackedStringArray([user_id, Time.get_date_string_from_system(), "", "", "", "", "", "", "", side, location(), ""]))
	f.close()

## Called by GameRecorder when a trial starts. raw_file = the trial's raw data file.
func begin_trial(game: String, raw_file: String) -> void:
	_trial = {}
	if user_id == "" or error != "":
		return
	_trial = {"game": game, "raw": raw_file, "start": Time.get_datetime_string_from_system(false, true), "start_ms": Time.get_ticks_msec()}

## Called by GameRecorder when the trial ends. Appends exactly one row, then asks Services to upload.
func finish_trial() -> void:
	if _trial.is_empty():
		return
	var trial := _trial
	_trial = {}
	var game: String = trial.game
	var today := Time.get_date_string_from_system()
	var day_n := 1
	var session_n := 1
	for h in history:
		if h.movement == game and h.date == today:
			day_n += 1
		if h.movement == game and h.session == session_number:
			session_n += 1
	var raw_name: String = str(trial.raw).get_file()
	var duration := (Time.get_ticks_msec() - int(trial.start_ms)) / 1000.0
	# Numeric result columns the boards/games don't produce are left empty.
	var row := PackedStringArray([
		str(session_number), session_datetime, str(day_n), str(session_n),
		trial.start, Time.get_datetime_string_from_system(false, true),
		"%s/%s" % [user_id, raw_name], MOVEMENT, "", game, "", "", "%.1f" % duration, "", "",
		"", "", "", "", "", "", "", "", raw_name,
	])
	if row.size() != 24:
		error = "Record column count mismatch"
		push_error(error)
		return
	var f := FileAccess.open(sessions_file(), FileAccess.READ_WRITE)
	if f == null:
		error = "Session summary could not be saved. Raw data is preserved."
		push_error(error)
		return
	f.seek_end()
	f.store_csv_line(row)
	f.flush()
	var failed := f.get_error() != OK
	f.close()
	if failed:
		error = "Session summary could not be saved. Raw data is preserved."
		push_error(error)
		return
	history.append({"session": session_number, "date": today, "movement": game})
	SessionPaths.log_event("sessions.csv row added: %s" % game)
	Services.trial_ended()

func end_patient() -> void:
	user_id = ""
	_trial = {}
	history.clear()
