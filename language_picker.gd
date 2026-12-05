extends Control
## Initial language selection. Web speech uses the existing JavaScript bridge;
## native preview uses Godot TTS when a suitable OS voice exists.
signal chosen(code: String, confirmation: String)

const CONFIRM := {
	"en": "English is selected.",
	"te": "తెలుగు భాష ఎంపిక చేయబడింది.",
	"hi": "हिंदी भाषा चुनी गई है।"
}
var bridge: JavaScriptObject
var message: Label
var first_button: Button
var language: String = ""
var listening_button: Button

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
	card.custom_minimum_size.x = 450
	center.add_child(card)
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	card.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	var title := Label.new()
	title.text = "Welcome to Smart Assit"
	title.add_theme_font_size_override("font_size", 28)
	column.add_child(title)
	var question := Label.new()
	question.text = "Please select your language."
	question.add_theme_font_size_override("font_size", 20)
	column.add_child(question)
	for entry in [["te", "Telugu"], ["en", "English"], ["hi", "Hindi"]]:
		var b := Button.new()
		b.text = entry[1]
		b.custom_minimum_size.y = 45
		b.pressed.connect(_choose.bind(str(entry[0])))
		column.add_child(b)
		if first_button == null:
			first_button = b
	var prompt := Button.new()
	prompt.text = "Listen to language options"
	prompt.custom_minimum_size.y = 36
	prompt.pressed.connect(_prompt)
	column.add_child(prompt)
	if bridge != null:
		listening_button = Button.new()
		listening_button.text = "Speak language name (microphone)"
		listening_button.custom_minimum_size.y = 36
		listening_button.pressed.connect(_listen)
		column.add_child(listening_button)
	message = Label.new()
	message.text = "Choose a button, or use the microphone in a supported browser."
	if bridge == null:
		message.text = "Select using a button. Native voice output needs an installed system voice."
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(message)
	first_button.grab_focus.call_deferred()
	if bridge == null and DisplayServer.get_name() != "headless":
		_prompt.call_deferred()

func _native_speak(text: String, code: String) -> bool:
	if DisplayServer.get_name() == "headless":
		return false
	var voices := DisplayServer.tts_get_voices_for_language(code)
	if voices.is_empty():
		return false
	DisplayServer.tts_stop()
	DisplayServer.tts_speak(text, voices[0])
	return true

func _prompt() -> void:
	if bridge != null:
		bridge.smartAssistPromptLanguage()
	elif not _native_speak("Please select your language. Telugu, English, or Hindi.", "en"):
		message.text = "Speech unavailable. Please choose a language button."

func _listen() -> void:
	if bridge != null:
		bridge.smartAssistListenLanguage()

func _choose(code: String) -> void:
	if bridge != null:
		bridge.smartAssistSelectLanguage(code)
		_finish(code, str(CONFIRM[code]))
	else:
		var confirmation := str(CONFIRM[code])
		if not _native_speak(confirmation, code):
			confirmation += " (Install a matching system voice for audio.)"
		_finish(code, confirmation)

func _finish(code: String, confirmation: String) -> void:
	language = code
	hide()
	chosen.emit(code, confirmation)

func _process(_delta: float) -> void:
	if not visible or bridge == null or message == null:
		return
	var data = JSON.parse_string(str(bridge.smartAssistLanguageState()))
	if not data is Dictionary:
		return
	message.text = str(data.get("message", ""))
	if listening_button != null:
		listening_button.disabled = bool(data.get("listening", false))
	var code := str(data.get("selected", ""))
	if CONFIRM.has(code) and code != language:
		_finish(code, str(CONFIRM[code]))
