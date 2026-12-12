extends CanvasLayer
## Esc (or Start on a controller) pauses the game and shows this panel:
## resume, mouse sensitivity, invert Y, volume, card game assist, fullscreen, new run, quit. Settings save as
## they change; Quit saves the run first (main.gd listens for the close request).

const Settings := preload("res://scripts/settings.gd")
const Controls := preload("res://scripts/controls.gd")

var panel: PanelContainer
var pause_on_focus_loss := DisplayServer.get_name() != "headless"  # tests turn it on
var _box: VBoxContainer
var _resume: Button
var _fullscreen: CheckBox
var about: Label  # goal, controls and credits, from the HUD
var _new_run: Button

func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("pause_menu")
	_build()
	visible = false

func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	panel = PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.05, 0.05, 0.06, 0.92)
	sb.set_corner_radius_all(4)
	sb.set_content_margin_all(24)
	panel.add_theme_stylebox_override("panel", sb)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(640, 0)  # wide enough for the credits on one line each
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)

	_box = VBoxContainer.new()
	_box.add_theme_constant_override("separation", 12)
	panel.add_child(_box)

	var title := Label.new()
	title.text = "PAUSED"
	title.add_theme_font_size_override("font_size", 40)
	title.add_theme_color_override("font_color", Color(1, 0.9, 0.6))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_box.add_child(title)

	_resume = add_button("Resume", close)
	_add_slider("Mouse sensitivity", "mouse_sensitivity", 0.0008, 0.008, 0.0002)
	_add_check("Invert camera Y", "invert_y")
	_add_slider("Volume", "volume", 0.0, 1.0, 0.05)
	_add_check("Card game assist (slower card, wider zone)", "card_assist")
	_fullscreen = _add_check("Fullscreen (F11)", "fullscreen")
	_new_run = add_button("New run", _on_new_run)
	add_button("Save and quit", _quit)
	about = Label.new()
	about.add_theme_font_size_override("font_size", 14)
	about.add_theme_color_override("font_color", Color(0.8, 0.8, 0.78))
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	about.custom_minimum_size = Vector2(592, 0)
	_box.add_child(about)

## Adds a button to the end of the panel. Other scripts use this for their own entries.
func add_button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", 22)
	b.pressed.connect(action)
	_box.add_child(b)
	return b

func _add_slider(text: String, key: String, lo: float, hi: float, step: float) -> HSlider:
	var l := Label.new()
	l.text = text
	_box.add_child(l)
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = Settings.get_value(key)
	s.value_changed.connect(func(v): Settings.set_value(key, v))
	# The default slider shows no focus; frame it like the buttons' focus outline.
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", _frame_style(false))
	frame.add_child(s)
	s.focus_entered.connect(func(): frame.add_theme_stylebox_override("panel", _frame_style(true)))
	s.focus_exited.connect(func(): frame.add_theme_stylebox_override("panel", _frame_style(false)))
	_box.add_child(frame)
	return s

## Space around a slider, with a white outline while it has focus.
static func _frame_style(focused: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.set_content_margin_all(6)
	sb.set_corner_radius_all(3)
	if focused:
		sb.border_color = Color(1, 1, 1, 0.95)
		sb.set_border_width_all(2)
	return sb

## Checkbox icon that reads on the dark panel: a light outlined box, filled when checked.
static func box_icon(checked: bool) -> ImageTexture:
	var n := 22
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in n:
		for x in n:
			var edge := x < 2 or y < 2 or x >= n - 2 or y >= n - 2
			var inside := x >= 5 and y >= 5 and x < n - 5 and y < n - 5
			if edge:
				img.set_pixel(x, y, Color(0.85, 0.85, 0.85))
			elif checked and inside:
				img.set_pixel(x, y, Color(1, 0.85, 0.3))
	return ImageTexture.create_from_image(img)

func _add_check(text: String, key: String) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.add_theme_icon_override("checked", box_icon(true))
	c.add_theme_icon_override("unchecked", box_icon(false))
	c.button_pressed = Settings.get_value(key)
	c.toggled.connect(func(on): Settings.set_value(key, on))
	_box.add_child(c)
	return c

func is_open() -> bool:
	return visible

func open() -> void:
	# Only pause a running game: another screen may already hold the pause.
	if visible or get_tree().paused:
		return
	visible = true
	_new_run.text = "New run"
	_show_about()
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_resume.grab_focus.call_deferred()

## The goal, controls and credits, worded for the device in use.
func _show_about() -> void:
	var hud = get_tree().get_first_node_in_group("hud")
	about.text = hud.info_text() if hud else ""
	about.visible = about.text != ""

func close() -> void:
	if not visible:
		return
	visible = false
	get_tree().paused = false
	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

## Alt-tabbing away pauses, so the cops don't catch you while you're gone.
## Coming back leaves the menu up; the player resumes when ready.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and pause_on_focus_loss:
		open()

func _input(event: InputEvent) -> void:
	# The HUD follows the device, but it is paused while this menu is up and never
	# sees the Start press that opens it, so note the device here too.
	if Controls.note(event):
		var hud = get_tree().get_first_node_in_group("hud")
		if hud:
			hud.device_changed()
		if visible:
			_show_about()
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		_fullscreen.button_pressed = not _fullscreen.button_pressed  # its toggled signal saves it
		get_viewport().set_input_as_handled()
		return
	var esc: bool = event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE
	var start: bool = event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START
	if not (esc or start):
		return
	if visible:
		close()
		get_viewport().set_input_as_handled()
	elif not get_tree().paused:
		open()
		get_viewport().set_input_as_handled()

## New run throws the current run away, so it asks for a second press.
func _on_new_run() -> void:
	if _new_run.text == "New run":
		_new_run.text = "New run: press again to lose this run"
		return
	visible = false
	GameState.new_run()

func _quit() -> void:
	get_tree().root.propagate_notification(NOTIFICATION_WM_CLOSE_REQUEST)
	get_tree().quit()
