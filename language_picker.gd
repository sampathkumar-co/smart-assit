extends Control
## Voice-only language selection. No clickable language choices.
signal chosen(code: String, confirmation: String)
const CONFIRM := {"en": "English is selected.", "te": "తెలుగు భాష ఎంపిక చేయబడింది.", "hi": "हिंदी भाषा चुनी गई है।"}
var bridge: JavaScriptObject
var message: Label
var language := ""
var helper_pid := -1
var state_path := ""
var poll_time := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 100
	var shade := ColorRect.new()
	shade.color = Color(0.035, 0.065, 0.09, 0.96)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var card := PanelContainer.new()
	card.custom_minimum_size.x = 480
	center.add_child(card)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	card.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)
	var title := Label.new()
	title.text = "Welcome to Smart Assit"
	title.add_theme_font_size_override("font_size", 28)
	column.add_child(title)
	var question := Label.new()
	question.text = "Please say your preferred language."
	question.add_theme_font_size_override("font_size", 20)
	column.add_child(question)
	var options := Label.new()
	options.text = "Telugu  /  English  /  Hindi"
	options.add_theme_font_size_override("font_size", 24)
	column.add_child(options)
	message = Label.new()
	message.text = "Preparing microphone..."
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(message)
	if DisplayServer.get_name() != "headless":
		_begin.call_deferred()

func _begin() -> void:
	if bridge != null:
		bridge.smartAssistBeginLanguageSelection()
		return
	if OS.get_name() != "macOS":
		message.text = "Native voice selection currently supports macOS. Use the Chrome web build on other systems."
		return
	var python := ProjectSettings.globalize_path("res://.voice-venv/bin/python")
	var script := ProjectSettings.globalize_path("res://scripts/voice_language.py")
	if not FileAccess.file_exists(python):
		message.text = "Microphone helper is not installed. Run the macOS setup commands in README.md, then restart."
		return
	state_path = ProjectSettings.globalize_path("user://voice-language-%s.json" % str(Time.get_ticks_usec()))
	helper_pid = OS.create_process(python, PackedStringArray([script, state_path]))
	if helper_pid < 0:
		message.text = "Could not launch the microphone helper. Check the setup instructions."

func _finish(code: String, confirmation: String) -> void:
	language = code
	hide()
	chosen.emit(code, confirmation)

func _process(delta: float) -> void:
	if not visible or message == null:
		return
	poll_time += delta
	if poll_time < 0.15:
		return
	poll_time = 0.0
	var data: Variant = null
	if bridge != null:
		data = JSON.parse_string(str(bridge.smartAssistLanguageState()))
	elif not state_path.is_empty() and FileAccess.file_exists(state_path):
		data = JSON.parse_string(FileAccess.get_file_as_string(state_path))
	elif helper_pid > 0 and not OS.is_process_running(helper_pid):
		message.text = "Microphone helper stopped. Check microphone permissions and restart."
		return
	if not data is Dictionary:
		return
	message.text = str(data.get("message", ""))
	var code := str(data.get("selected", ""))
	if CONFIRM.has(code):
		_finish(code, message.text)

func _exit_tree() -> void:
	if helper_pid > 0 and OS.is_process_running(helper_pid):
		OS.kill(helper_pid)
	if not state_path.is_empty() and FileAccess.file_exists(state_path):
		DirAccess.remove_absolute(state_path)
