class_name GameHud
extends RefCounted
## Shared layout for the minigame screens, so every game looks the same:
##
##   [ title + hint ]            [chip][chip][chip]   [buttons...] [snd][mus]   <- one slim bar
##   [                  arena (fills everything else)                      ]
##
## There is no footer: buttons and sound toggles live in the bar, and transient status
## messages float over the arena's bottom-left corner (hidden while empty).
## Pure layout: the scene still creates its own labels/buttons/arena and keeps every
## connection; this only decides where they sit.

const BAR_MARGIN := 10

## Builds the skeleton under `host` (and starts `music`, faded out again when
## the screen closes) and returns
## {"chips": HBoxContainer, "arena_slot": VBoxContainer,
##  "status": VBoxContainer, "buttons": HBoxContainer}.
static func build(host: Control, title: String, hint: String, music: String = "", _eyebrow: String = "") -> Dictionary:
	host.theme = UiTheme.theme
	var bg := UiTheme.make_background()
	bg.color = UiTheme.COLOR_BACKGROUND
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	host.add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "bottom"]:
		margin.add_theme_constant_override("margin_%s" % side, BAR_MARGIN)
	margin.add_theme_constant_override("margin_top", 6)
	host.add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 8)
	margin.add_child(root)

	# One slim bar: title + hint left, stat chips, then action buttons and sound toggles.
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	root.add_child(top)
	var title_box := VBoxContainer.new()
	title_box.add_theme_constant_override("separation", -2)
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_box.custom_minimum_size.x = 120
	top.add_child(title_box)
	var heading := UiTheme.make_heading(title)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	heading.add_theme_font_size_override("font_size", 22)
	heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title_box.add_child(heading)
	var hint_label := UiTheme.make_muted_label(hint)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	hint_label.add_theme_font_size_override("font_size", 12)
	hint_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	hint_label.clip_text = true
	title_box.add_child(hint_label)
	title_box.tooltip_text = hint
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 8)
	chips.alignment = BoxContainer.ALIGNMENT_END
	chips.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(chips)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 6)
	buttons.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(buttons)
	# Every button the scene adds here gets the compact game style + game icon.
	buttons.child_entered_tree.connect(func(n: Node):
		if n is Button:
			UiTheme.style_game_button(n, "", true))
	var toggles := UiTheme.make_sound_toggles(true, true)
	toggles.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(toggles)

	var arena_slot := VBoxContainer.new()
	arena_slot.size_flags_vertical = Control.SIZE_EXPAND_FILL
	arena_slot.alignment = BoxContainer.ALIGNMENT_CENTER
	root.add_child(arena_slot)

	# Status messages: a small pill floating over the arena's bottom-left, shown only while it has text.
	var status_pill := PanelContainer.new()
	status_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_pill.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	status_pill.grow_vertical = Control.GROW_DIRECTION_BEGIN
	status_pill.offset_left = BAR_MARGIN + 12
	status_pill.offset_bottom = -(BAR_MARGIN + 12)
	status_pill.offset_top = status_pill.offset_bottom  # zero height: it grows upward to fit its text
	var pill_style := StyleBoxFlat.new()
	pill_style.bg_color = Color(0.03, 0.05, 0.08, 0.72)
	pill_style.set_corner_radius_all(10)
	pill_style.content_margin_left = 12
	pill_style.content_margin_right = 12
	pill_style.content_margin_top = 6
	pill_style.content_margin_bottom = 6
	status_pill.add_theme_stylebox_override("panel", pill_style)
	status_pill.visible = false
	status_pill.custom_minimum_size.x = 300  # wrapped labels need a width to wrap against
	host.add_child(status_pill)
	var status := VBoxContainer.new()
	status.add_theme_constant_override("separation", 2)
	status_pill.add_child(status)
	var watcher := Timer.new()
	watcher.wait_time = 0.2
	watcher.autostart = true
	watcher.timeout.connect(func():
		var any := false
		for c in status.get_children():
			if c is Label and c.text.strip_edges() != "":
				any = true
		status_pill.visible = any)
	host.add_child(watcher)

	if music != "":
		Sfx.play_music(music)
		host.tree_exiting.connect(Sfx.stop_music)

	return {"chips": chips, "arena_slot": arena_slot, "status": status, "buttons": buttons}

## A left-aligned status line for the bottom bar (works with UiTheme.set_status).
static func make_status_label(big: bool = false) -> Label:
	var l := UiTheme.make_subheading("") if big else UiTheme.make_muted_label("")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l
