extends Control
## Port of login_handlr.cs + the login_mobbo.unity scene: a hospital number
## ("hosp no") identifies a patient. Login looks it up in the master list and
## starts a session; Sign Up adds a new patient to the master list.
##
## Deviation from the original: Unity's Update() also triggered login on any
## Return keypress anywhere in the scene (in addition to the login button
## doing the same two calls) -- that looked like a leftover debugging hook,
## not an intended second way to log in, so it wasn't carried over. Only the
## button (and Enter inside the hosp-no field, which is standard LineEdit
## behavior) submits login here.

const HUB_SCENE := "res://scenes/hub/hub.tscn"
const DEVELOPER_SCENE := "res://scenes/developer/developer.tscn"

var message_label: Label

var login_panel: PanelContainer
var login_hospno: LineEdit
var login_trial_duration: LineEdit
var suggestions_label: Label
var refresh_button: Button
var sync_label: Label
var dev_button: Button
var logging_in := false
var main_buttons: HBoxContainer

var signup_panel: PanelContainer
var signup_hospno: LineEdit
var signup_name: LineEdit
var signup_gender: OptionButton
var signup_age: LineEdit
var signup_diagnosis: LineEdit
var signup_amp_side: OptionButton
var signup_amp_type: OptionButton

const LOGO_H_BIG := 190.0
const LOGO_H_SMALL := 104.0
var title_logo: Control
var tagline_label: Label

func _ready() -> void:
	theme = UiTheme.theme
	var bg := UiTheme.make_background("bg_main")
	bg.color = UiTheme.COLOR_BACKGROUND
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	# Main screen: animated illustration of the rig (left) + login column (right).
	var split := HBoxContainer.new()
	split.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	split.add_theme_constant_override("separation", 24)
	add_child(split)
	# Rendered art if it's there (sprites/rig_hero_cut.png), else the code-drawn rig.
	var showcase: RigShowcase = RigPhotoShowcase.new() if RigPhotoShowcase.available() else RigShowcase.new()
	showcase.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	showcase.size_flags_stretch_ratio = 1.1
	split.add_child(showcase)

	# Right column scrolls if a form ever doesn't fit (small windows); it
	# stays vertically centred when everything fits.
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	split.add_child(scroll)
	var root := VBoxContainer.new()
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_theme_constant_override("separation", 20)
	scroll.add_child(root)

	title_logo = UiTheme.make_app_title(LOGO_H_BIG)
	root.add_child(title_logo)
	tagline_label = UiTheme.make_muted_label("Balance-board rehab sessions")
	root.add_child(tagline_label)

	message_label = UiTheme.make_muted_label("")
	root.add_child(message_label)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	root.add_child(buttons)
	main_buttons = buttons

	var login_btn := UiTheme.make_primary_button("Login")
	login_btn.pressed.connect(_show_login)
	buttons.add_child(login_btn)

	var signup_btn := UiTheme.make_secondary_button("Sign Up")
	signup_btn.pressed.connect(_show_signup)
	buttons.add_child(signup_btn)

	var exit_btn := UiTheme.make_destructive_button("Exit")
	exit_btn.pressed.connect(Services.quit_app)
	buttons.add_child(exit_btn)

	# Server settings: hidden until Ctrl+Shift+X.
	dev_button = UiTheme.make_secondary_button("Server / Developer")
	dev_button.visible = Services.advanced
	dev_button.pressed.connect(func(): get_tree().change_scene_to_file(DEVELOPER_SCENE))
	root.add_child(dev_button)
	Services.advanced_changed.connect(func(): dev_button.visible = Services.advanced)
	NeuroDash.sync_finished.connect(_on_sync_finished)
	if NeuroDash.enabled() and not Services.scripted():
		_refresh_patients()

	_build_login_panel(root)
	_build_signup_panel(root)

func _build_login_panel(root: VBoxContainer) -> void:
	login_panel = PanelContainer.new()
	login_panel.visible = false
	login_panel.custom_minimum_size = Vector2(420, 0)
	login_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	root.add_child(login_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	login_panel.add_child(box)

	box.add_child(UiTheme.make_field_label("Hospital No."))
	login_hospno = UiTheme.make_line_edit("e.g. 000123")
	login_hospno.text_submitted.connect(func(_t): _do_login())
	login_hospno.text_changed.connect(func(_t): _update_suggestions())
	box.add_child(login_hospno)
	suggestions_label = UiTheme.make_muted_label("")
	suggestions_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(suggestions_label)

	refresh_button = UiTheme.make_secondary_button("Refresh patient list")
	refresh_button.pressed.connect(_refresh_patients)
	box.add_child(refresh_button)
	sync_label = UiTheme.make_muted_label("")
	sync_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sync_label.visible = false
	box.add_child(sync_label)
	suggestions_label.visible = false

	box.add_child(UiTheme.make_field_label("Trial Duration (seconds)"))
	login_trial_duration = UiTheme.make_line_edit()
	login_trial_duration.text = "60"
	box.add_child(login_trial_duration)

	var button_row := HBoxContainer.new()
	button_row.add_theme_constant_override("separation", 12)
	box.add_child(button_row)

	var cancel := UiTheme.make_secondary_button("Cancel")
	cancel.pressed.connect(_hide_panels)
	button_row.add_child(cancel)

	var submit := UiTheme.make_primary_button("Start session")
	submit.pressed.connect(_do_login)
	button_row.add_child(submit)

func _build_signup_panel(root: VBoxContainer) -> void:
	signup_panel = PanelContainer.new()
	signup_panel.visible = false
	signup_panel.custom_minimum_size = Vector2(540, 0)
	signup_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	root.add_child(signup_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	signup_panel.add_child(box)

	# Two columns so the whole form fits on screen under the logo.
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 10)
	box.add_child(grid)

	signup_hospno = UiTheme.make_line_edit()
	_form_cell(grid, "Hospital No.", signup_hospno)
	signup_name = UiTheme.make_line_edit()
	_form_cell(grid, "Name", signup_name)
	signup_gender = _option_button(["Male", "Female", "Other"])
	_form_cell(grid, "Gender", signup_gender)
	signup_age = UiTheme.make_line_edit()
	_form_cell(grid, "Age", signup_age)
	signup_diagnosis = UiTheme.make_line_edit()
	_form_cell(grid, "Diagnosis", signup_diagnosis)
	signup_amp_side = _option_button(["Left", "Right", "N/A"])
	_form_cell(grid, "Amputation Side", signup_amp_side)
	signup_amp_type = _option_button(["Transtibial", "Transfemoral", "N/A"])
	_form_cell(grid, "Amputation Type", signup_amp_type)

	var button_row := HBoxContainer.new()
	button_row.add_theme_constant_override("separation", 12)
	button_row.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(button_row)

	var cancel := UiTheme.make_secondary_button("Cancel")
	cancel.pressed.connect(_hide_panels)
	button_row.add_child(cancel)

	var submit := UiTheme.make_primary_button("Create patient")
	submit.pressed.connect(_do_signup)
	button_row.add_child(submit)

## One form field: caption above the control, half the grid's width.
func _form_cell(grid: GridContainer, caption: String, field: Control) -> void:
	var cell := VBoxContainer.new()
	cell.add_theme_constant_override("separation", 4)
	cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.add_child(UiTheme.make_field_label(caption))
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cell.add_child(field)
	grid.add_child(cell)

## Shrink the big logo (and hide the tagline) while a form is open, so the
## form has room; grow it back when the form closes.
func _set_compact(on: bool) -> void:
	tagline_label.visible = not on
	var h := LOGO_H_SMALL if on else LOGO_H_BIG
	var tw := title_logo.create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(title_logo, "custom_minimum_size", Vector2(h * 3.15, h), 0.3)

func _hide_panels() -> void:
	login_panel.visible = false
	signup_panel.visible = false
	main_buttons.visible = true
	_set_compact(false)

func _option_button(options: Array) -> OptionButton:
	var ob := OptionButton.new()
	ob.custom_minimum_size = UiTheme.MIN_TOUCH_SIZE
	for opt in options:
		ob.add_item(opt)
	return ob

## Esc closes an open form.
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and (login_panel.visible or signup_panel.visible):
		_hide_panels()

func _show_login() -> void:
	main_buttons.visible = false
	signup_panel.visible = false
	refresh_button.visible = NeuroDash.enabled()
	_update_suggestions()
	_set_compact(true)
	UiTheme.pop_in(login_panel)
	login_hospno.grab_focus()

func _show_signup() -> void:
	main_buttons.visible = false
	login_panel.visible = false
	_set_compact(true)
	UiTheme.pop_in(signup_panel)
	signup_hospno.grab_focus()

## Patients on this PC (master list) plus the ones the server assigned to this device.
func _known_patients() -> Array:
	var found: Array = []
	if FileAccess.file_exists(SessionPaths.mobbo_masterlist):
		var f := FileAccess.open(SessionPaths.mobbo_masterlist, FileAccess.READ)
		f.get_line()
		while not f.eof_reached():
			var id := f.get_line().get_slice(",", 0)
			if id != "" and not found.has(id):
				found.append(id)
	for p in NeuroDash.assigned_patients():
		if p.id != "" and not found.has(p.id):
			found.append(p.id)
	return found

func _update_suggestions() -> void:
	var typed := login_hospno.text.strip_edges().to_lower()
	var starts: Array = []
	var contains: Array = []
	for id in _known_patients():
		var low: String = id.to_lower()
		if typed == "" or low.begins_with(typed):
			starts.append(id)
		elif low.contains(typed):
			contains.append(id)
	var shown := (starts + contains).slice(0, 5)
	suggestions_label.text = ("Known patients: " + ", ".join(shown)) if not shown.is_empty() else ""
	suggestions_label.visible = not shown.is_empty()

func _refresh_patients() -> void:
	if NeuroDash.syncing:
		return
	if not NeuroDash.enabled():
		UiTheme.set_status(sync_label, "NeuroDash is off (Ctrl+Shift+X to set it up).", "neutral")
		return
	refresh_button.disabled = true
	refresh_button.text = "Refreshing..."
	NeuroDash.sync_patients()

func _on_sync_finished(result: Dictionary) -> void:
	refresh_button.disabled = false
	refresh_button.text = "Refresh patient list"
	sync_label.visible = true
	UiTheme.set_status(sync_label, str(result.message), "success" if result.ok else "error")
	_update_suggestions()

func _do_login() -> void:
	if logging_in:
		return
	var hosp_no := login_hospno.text.strip_edges()
	if hosp_no.is_empty():
		UiTheme.set_status(message_label, "enter a hospital number.", "error")
		return
	if not PatientRecords.valid_id(hosp_no):
		UiTheme.set_status(message_label, "use letters, numbers, underscores or dashes only.", "error")
		return
	if not SessionPaths.look_for_existing_user(hosp_no):
		# Assigned to this device on the server: register locally on first login.
		var assigned := false
		for p in NeuroDash.assigned_patients():
			assigned = assigned or p.id == hosp_no
		if not assigned:
			UiTheme.set_status(message_label, "hospital number not found. Sign up first.", "error")
			return
		SessionPaths.write_to_mobbo_userlist(hosp_no, "", "", "", "", p_side(hosp_no), "")
		SessionPaths.look_for_existing_user(hosp_no)
	var problem := PatientRecords.configure(hosp_no)
	if problem != "":
		UiTheme.set_status(message_label, problem, "error")
		return
	logging_in = true
	UiTheme.set_status(message_label, "checking the server...", "neutral")
	var result: Array = await Services.login(hosp_no)
	logging_in = false
	if not result[0]:
		PatientRecords.end_patient()
		UiTheme.set_status(message_label, str(result[1]), "error")
		return
	SessionPaths.trial_duration = int(login_trial_duration.text) if login_trial_duration.text.is_valid_int() else 60
	SessionPaths.create_session_folders(hosp_no)
	AppData.start_session(hosp_no)
	UiTheme.set_status(message_label, "logged in.", "success")
	get_tree().change_scene_to_file(HUB_SCENE)

func p_side(id: String) -> String:
	var side := NeuroDash.assigned_side(id)
	return "Left" if side == "LEFT" else ("Right" if side == "RIGHT" else "N/A")

func _do_signup() -> void:
	var hosp_no := signup_hospno.text.strip_edges()
	if hosp_no.is_empty():
		UiTheme.set_status(message_label, "enter a hospital number.", "error")
		return
	if not PatientRecords.valid_id(hosp_no):
		UiTheme.set_status(message_label, "use letters, numbers, underscores or dashes only.", "error")
		return
	if SessionPaths.look_for_existing_user(hosp_no):
		UiTheme.set_status(message_label, "this hospital number already exists. Use Login.", "error")
		return
	SessionPaths.write_to_mobbo_userlist(
		hosp_no,
		signup_name.text,
		signup_gender.get_item_text(signup_gender.selected),
		signup_age.text,
		signup_diagnosis.text,
		signup_amp_side.get_item_text(signup_amp_side.selected),
		signup_amp_type.get_item_text(signup_amp_type.selected)
	)
	UiTheme.set_status(message_label, "patient created. Press Start session.", "success")
	# Straight on to login with the new number filled in.
	_show_login()
	login_hospno.text = hosp_no
	_update_suggestions()
