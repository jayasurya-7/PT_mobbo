extends Control
## Hidden developer screen (Ctrl+Shift+X reveals its button on the login and hub screens):
## NeuroDash server address, test connection, device/laptop names, patient-list fetch and upload.
## Every control writes through NeuroDash.set_value(), so changes apply immediately, no restart.

const LOGIN_SCENE := "res://scenes/login/login.tscn"
const DEVICE_PRESETS := ["MOBBO", "MARS", "NOARK", "PLUTO", "ATOBOT"]

var server_edit: LineEdit
var server_status: Label
var device_edit: LineEdit
var client_edit: LineEdit
var location_edit: LineEdit
var action_status: Label

func _ready() -> void:
	theme = UiTheme.theme
	var bg := UiTheme.make_background()
	bg.color = UiTheme.COLOR_BACKGROUND
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_%s" % side, 40)
	add_child(margin)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	margin.add_child(scroll)
	# One centred, readable column instead of full-width fields.
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(center)
	var root := VBoxContainer.new()
	root.custom_minimum_size.x = 640
	root.add_theme_constant_override("separation", 8)
	center.add_child(root)

	var header := HBoxContainer.new()
	root.add_child(header)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(titles)
	titles.add_child(UiTheme.make_eyebrow("Developer"))
	var title := UiTheme.make_heading("Server & uploads")
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	titles.add_child(title)
	var back := UiTheme.make_secondary_button("Back")
	back.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	back.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/hub/hub.tscn" if SessionPaths.session_folder != "" else LOGIN_SCENE))
	header.add_child(back)

	var enabled := CheckBox.new()
	enabled.text = "Connect to the NeuroDash server"
	enabled.button_pressed = NeuroDash.enabled()
	enabled.toggled.connect(func(on): NeuroDash.set_value("enabled", on))
	root.add_child(enabled)

	root.add_child(UiTheme.make_field_label("Server address (host or host:port)"))
	server_edit = UiTheme.make_line_edit("%s:%d" % [NeuroDash.DEFAULT_SERVER, NeuroDash.DEFAULT_PORT])
	server_edit.text = NeuroDash.server_address()
	server_edit.text_changed.connect(_on_server_text)
	root.add_child(server_edit)
	server_status = UiTheme.make_muted_label("")
	server_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	root.add_child(server_status)
	var test := UiTheme.make_accent_button("Test connection")
	test.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	test.pressed.connect(NeuroDash.test_connection)
	root.add_child(test)

	root.add_child(UiTheme.make_field_label("Device name (empty = automatic: %s)" % NeuroDash.DEFAULT_DEVICE))
	device_edit = UiTheme.make_line_edit(NeuroDash.DEFAULT_DEVICE + " (automatic)")
	device_edit.text = NeuroDash.explicit("device_id")
	device_edit.text_changed.connect(func(t): NeuroDash.set_value("device_id", t.strip_edges()))
	root.add_child(device_edit)
	var presets := HBoxContainer.new()
	presets.add_theme_constant_override("separation", 8)
	for name in DEVICE_PRESETS:
		var b := UiTheme.make_secondary_button(name)
		b.pressed.connect(func():
			device_edit.text = name
			NeuroDash.set_value("device_id", name))
		presets.add_child(b)
	var auto_dev := UiTheme.make_secondary_button("Automatic")
	auto_dev.pressed.connect(func():
		device_edit.text = ""
		NeuroDash.set_value("device_id", ""))
	presets.add_child(auto_dev)
	root.add_child(presets)

	root.add_child(UiTheme.make_field_label("This laptop's name (empty = automatic: %s)" % NeuroDash.computer_name()))
	client_edit = UiTheme.make_line_edit(NeuroDash.computer_name() + " (automatic)")
	client_edit.text = NeuroDash.explicit("client_id")
	client_edit.text_changed.connect(func(t): NeuroDash.set_value("client_id", t.strip_edges()))
	root.add_child(client_edit)

	root.add_child(UiTheme.make_field_label("Location (written into sessions.csv of new patients)"))
	location_edit = UiTheme.make_line_edit("e.g. Ward 3")
	location_edit.text = PatientRecords.location()
	location_edit.text_changed.connect(func(t):
		Services.settings.set_value("app", "location", t.strip_edges())
		Services.save())
	root.add_child(location_edit)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 12)
	root.add_child(actions)
	var fetch := UiTheme.make_secondary_button("Fetch patient list now")
	fetch.pressed.connect(func(): Services.neurodash(true))
	actions.add_child(fetch)
	var send := UiTheme.make_secondary_button("Send current patient data now")
	send.pressed.connect(func():
		if PatientRecords.user_id == "":
			UiTheme.set_status(action_status, "log in first: there is no current patient.", "error")
			return
		Services.neurodash(false))
	actions.add_child(send)

	action_status = UiTheme.make_muted_label(NeuroDash.status)
	action_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	action_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(action_status)
	NeuroDash.status_changed.connect(func(): action_status.text = NeuroDash.status)
	NeuroDash.test_finished.connect(func(r): UiTheme.set_status(action_status, str(r.message), "success" if r.ok else "error"))

func _on_server_text(text: String) -> void:
	if text.strip_edges() == "":
		NeuroDash.set_value("server_ip", "")
		NeuroDash.set_value("server_port", "")
		UiTheme.set_status(server_status, "using the default server.", "neutral")
	elif NeuroDash.set_server(text):
		UiTheme.set_status(server_status, "saved: %s" % NeuroDash.server_address(), "success")
	else:
		UiTheme.set_status(server_status, "enter host or host:port (port 1-65535).", "error")
