extends Control

const Overlay = preload("res://overlay.gd")
const Depth = preload("res://simulator_depth.gd")
const AlertPolicy = preload("res://alert_policy.gd")
const Surround = preload("res://surround_vision.gd")
const Traffic = preload("res://traffic_motion.gd")
const GroundHazards = preload("res://ground_hazards.gd")
const NavigationFeatures = preload("res://navigation_features.gd")
var side_views: Dictionary = {}
var side_preview: Dictionary = {}
var scan_cursor := 0
var capture_sector := 0
var traffic_memory: Dictionary = {}
var forecast_encounters: Dictionary = {}
var live_timer := 0.0
var native_directions: Dictionary = {}
var native_roi_cursor := 0
var native_tracks: Dictionary = {}
var native_nav_tracks: Dictionary = {}
var native_nav_model:=false
var native_history: Dictionary = {}
var native_attempts: Dictionary = {}
var native_current: Dictionary = {}
var native_heartbeat := 0
var native_alert_caption := ""
var native_cancel_id := -1
var native_cancel_urgent:=false
var native_quiet_until := 0
var native_last_finished: Dictionary = {}
var capture_depth: Dictionary = {}
var capture_time_ms := 0
var native_last_distance: Dictionary = {}
const LanguagePicker = preload("res://language_picker.gd")
var language_picker: Control
var language_status: Label
var conversation_status: Label
var voice_poll := 0.0
var current_scene := "corridor"
var environment_status: Label
var scene_actions: HBoxContainer
var scene_switching := false
var scene_warmup := 0.0
var side_panel: PanelContainer
var camera_only := false
var fullscreen_button: Button
var dashboard: MarginContainer
var camera_screen: TextureRect
var camera_aspect: AspectRatioContainer
var camera_hud: Control
var camera_caption: Label
var selected_language := "en"
var native_pid := -1
var native_folder := ""
var native_started_at := 0
var native_speech_id := 0
var last_native_speech := -10000
var native_spoken: Dictionary = {}
var native_phrases: Dictionary = {}
const Campus = preload("res://campus.gd")
const VIEW_SIZE := Vector2i(1152, 648)
const FULL_VIEW_SIZE := Vector2i(1280, 720)
const BRIDGE_SIZE := Vector2i(640, 360)
const SPAWN := Vector3(0, .015, 4)
const INK := Color("#e6edf2")
const MUTED := Color("#a7bbc6")
const MINT := Color("#75dfce")
var view: SubViewport
var campus: Node3D
var player: CharacterBody3D
var camera: Camera3D
var overlay: Control
var status: Label
var result: Label
var counter: Label
var latency: Label
var voice: CheckButton
var inspect_frame: CheckButton
var analyzed_preview: TextureRect
var analyzed_texture: ImageTexture
var submitted_image: Image
var analyzed_image: Image
var analyzed_detections: Array = []
var web: JavaScriptObject
var smoke := false
var smoke_timer := 0.0
var first_contact: Array[float] = []
var pending := false
var seq := 0
var last_seq := -1
var active := false
var timer := 0.0
var elapsed := 0.0
var speed := 2.2
var period := 1.0
var pitch := 0.0
var capture_position := Vector3.ZERO
var capture_angles := Vector2.ZERO
var analyzed_position := Vector3.ZERO
var analyzed_angles := Vector2.ZERO
var analyzed_seq := -1

func _ready() -> void:
	if not OS.has_feature("web") and DisplayServer.get_name() != "headless":
		var mode := DisplayServer.window_get_mode()
		if mode != DisplayServer.WINDOW_MODE_FULLSCREEN and mode != DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED)
		period = .35
		# Walking demo pace, still adjustable in the dashboard.
		speed = 1.35
	var base := ColorRect.new()
	base.color = Color("#101a23")
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(base)
	var margin := MarginContainer.new()
	dashboard = margin
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	add_child(margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 14)
	margin.add_child(layout)
	label(layout, "Smart Assit", 32, INK)
	label(layout, "Assistive vision simulator  /  School of Engineering", 16, MUTED)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 20)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(columns)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 10)
	columns.add_child(left)
	label(left, "SMART GLASSES CAMERA", 14, MINT)
	var aspect := AspectRatioContainer.new()
	camera_aspect = aspect
	aspect.ratio = 16.0 / 9.0
	aspect.custom_minimum_size = Vector2(530, 300)
	aspect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(aspect)
	var screen := TextureRect.new()
	camera_screen = screen
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	aspect.add_child(screen)
	view = SubViewport.new()
	view.size = VIEW_SIZE
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.own_world_3d = true
	screen.add_child(view)
	screen.texture = view.get_texture()
	analyzed_preview = TextureRect.new()
	analyzed_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	analyzed_preview.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	analyzed_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	analyzed_preview.hide()
	screen.add_child(analyzed_preview)
	campus = Campus.new()
	view.add_child(campus)
	overlay = Overlay.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(overlay)
	label(left, "WASD move   ·   Arrows look   ·   R reset   ·   F11 full screen   ·   F camera view", 15, MUTED)
	label(left, "Research prototype. A missed detection does not establish a clear path.", 14, MUTED)
	scene_actions = HBoxContainer.new()
	left.add_child(scene_actions)
	environment_status = label(scene_actions, "Corridor", 14, MINT)
	environment_status.autowrap_mode = TextServer.AUTOWRAP_OFF
	scene_actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for item in ["corridor", "classroom", "road", "park"]:
		button(scene_actions, str(item).capitalize(), _switch_scene.bind(str(item)))
	fullscreen_button = Button.new()
	fullscreen_button.text = "Full screen"
	fullscreen_button.pressed.connect(_toggle_fullscreen)
	scene_actions.add_child(fullscreen_button)
	button(scene_actions, "Camera view", _toggle_camera_only)
	conversation_status = label(left, "Voice assistant: awaiting language selection", 14, MUTED)
	conversation_status.max_lines_visible = 2

	var card := PanelContainer.new()
	side_panel = card
	card.custom_minimum_size.x = 276
	card.add_theme_stylebox_override("panel", style(Color("#172632"), 12, 15))
	columns.add_child(card)
	var panel := VBoxContainer.new()
	panel.add_theme_constant_override("separation", 7)
	card.add_child(panel)
	language_status = Label.new()
	language_status.text = "Language: not selected"
	language_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(language_status)
	label(panel, "AI ASSISTANCE", 14, MINT)
	status = label(panel, "AI not started", 15, INK)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	panel.add_child(actions)
	button(actions, "Start AI", _start_ai, true)
	button(actions, "Stop", _stop_ai)
	button(panel, "Reset position", _reset)
	voice = CheckButton.new()
	voice.text = "Voice assistance"
	voice.button_pressed = true
	voice.toggled.connect(_set_voice)
	panel.add_child(voice)
	slider(panel, "Movement speed", 1.0, 3.5, .1, speed, " m/s", func(value: float): speed = value)
	slider(panel, "Inference interval", .35, 3.0, .05, period, " s", func(value: float): period = value)
	panel.add_child(HSeparator.new())
	counter = label(panel, "Frames processed   0", 15, INK)
	latency = label(panel, "Processing latency   —", 15, INK)
	panel.add_child(HSeparator.new())
	label(panel, "LATEST DETECTIONS", 14, MINT)
	result = label(panel, "Awaiting inference.", 14, MUTED)
	inspect_frame = CheckButton.new()
	inspect_frame.text = "Inspect analyzed frame"
	inspect_frame.toggled.connect(_toggle_inspection)
	panel.add_child(inspect_frame)
	_build_player()
	if OS.has_feature("web"):
		web = JavaScriptBridge.get_interface("window")
		if web != null:
			smoke = bool(web.smartAssistSmokeMode())
			_refresh_voice()
			if smoke:
				_start_ai()
	else:
		status.text = "Native AI: waiting for spoken language selection."
	if not smoke:
		language_picker = LanguagePicker.new()
		language_picker.set("bridge", web)
		language_picker.connect("chosen", _language_chosen)
		add_child(language_picker)
	else:
		language_status.text = "English is selected (automated test)."
		language_status.hide()
		conversation_status.hide()
		scene_actions.hide()
		view.size = Vector2i(896,504)
	resized.connect(_resize_full_camera)

func _language_chosen(code: String, confirmation: String) -> void:
	selected_language = code
	language_status.text = confirmation
	if web != null:
		web.smartAssistStartConversation()
	else:
		conversation_status.text = "Native object announcements enabled after model loads."
	_start_ai()
	if not camera_only:
		_toggle_camera_only()

func _switch_scene(kind: String) -> void:
	if kind not in ["corridor", "classroom", "road", "park"] or kind == current_scene or scene_switching:
		return
	if is_instance_valid(language_picker) and language_picker.visible:
		return
	scene_switching = true
	_perform_scene_switch.call_deferred(kind)

func _perform_scene_switch(kind: String) -> void:
	# Keep the loaded detector, selected language and recognition session alive.
	# Invalidate the old inference epoch before changing the camera.
	if web != null:
		web.smartAssistSceneChanged()
	pending = false
	timer = 0.0
	elapsed = 0.0
	_clear_analysis()
	inspect_frame.set_pressed_no_signal(false)
	result.text = "Waiting for a new camera frame..."
	_clear_side_views()
	view.remove_child(campus)
	campus.queue_free()
	campus = Campus.new()
	campus.set("scene_kind", kind)
	view.add_child(campus)
	current_scene = kind
	environment_status.text = kind.capitalize()
	_build_player()
	scene_warmup = .35
	scene_switching = false
	native_spoken.clear()
	native_last_distance.clear()
	last_native_speech = -10000
	if web == null:
		native_speech_id += 1
		_native_write("speech.json",{"id":native_speech_id,"text":""})
	if not active:
		_start_ai()

func _toggle_fullscreen() -> void:
	if OS.has_feature("web") and web != null:
		web.smartAssistToggleFullscreen()
	elif DisplayServer.get_name() != "headless":
		var mode := DisplayServer.window_get_mode()
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED if mode == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)

func _toggle_camera_only() -> void:
	camera_only = not camera_only
	if camera_only:
		dashboard.hide()
		camera_screen.reparent(self, false)
		camera_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_build_camera_hud()
		_resize_full_camera()
	else:
		if is_instance_valid(camera_hud):
			camera_hud.queue_free()
		side_preview.clear()
		camera_screen.reparent(camera_aspect, false)
		dashboard.show()
		view.size = VIEW_SIZE
	analyzed_texture = null
	inspect_frame.set_pressed_no_signal(false)
	_clear_analysis()

func _resize_full_camera() -> void:
	if not camera_only or size.x < 10 or size.y < 10:
		return
	var factor := minf(1600.0/size.x, 1000.0/size.y)
	view.size = Vector2i(maxi(640, int(size.x*factor)), maxi(360,int(size.y*factor)))
	overlay.queue_redraw()

func _build_camera_hud() -> void:
	camera_hud = Control.new()
	camera_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	camera_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	camera_hud.z_index = 20
	add_child(camera_hud)
	var top := PanelContainer.new()
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 12
	top.offset_right = -12
	top.offset_top = 10
	top.add_theme_stylebox_override("panel", style(Color(.045,.075,.1,.87), 8, 8))
	camera_hud.add_child(top)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 5)
	top.add_child(bar)
	for item in ["corridor", "classroom", "road", "park"]:
		button(bar, str(item).capitalize(), _switch_scene.bind(str(item)))
	button(bar, "Full screen", _toggle_fullscreen)
	button(bar, "Settings", _toggle_camera_only)
	_build_side_previews()
	var bottom := PanelContainer.new()
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_left = 12
	bottom.offset_right = -12
	bottom.offset_top = -75
	bottom.offset_bottom = -10
	bottom.add_theme_stylebox_override("panel", style(Color(.045,.075,.1,.87), 8, 8))
	camera_hud.add_child(bottom)
	var info := VBoxContainer.new()
	bottom.add_child(info)
	camera_caption = label(info, "", 16, INK)
	camera_caption.max_lines_visible = 3
	label(info, "WASD move  |  Arrow keys look  |  R reset  |  F settings  |  F11 fullscreen", 13, MUTED)

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F11:
			_toggle_fullscreen()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F and (language_picker == null or not language_picker.visible):
			_toggle_camera_only()
			get_viewport().set_input_as_handled()

func style(color: Color, radius: int, padding: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	box.set_content_margin_all(padding)
	return box

func label(parent: Control, caption: String, size_px: int, color: Color) -> Label:
	var item := Label.new()
	item.text = caption
	item.add_theme_font_size_override("font_size", size_px)
	item.add_theme_color_override("font_color", color)
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(item)
	return item

func button(parent: Control, caption: String, action: Callable, primary := false) -> void:
	var item := Button.new()
	item.text = caption
	item.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	item.custom_minimum_size.y = 32
	item.add_theme_stylebox_override("normal", style(Color("#32786e") if primary else Color("#263b49"), 6, 3))
	item.add_theme_stylebox_override("hover", style(Color("#438e82") if primary else Color("#374f5d"), 6, 3))
	item.add_theme_stylebox_override("pressed", style(Color("#31524e"), 6, 3))
	item.pressed.connect(action)
	parent.add_child(item)

func slider(parent: VBoxContainer, caption: String, low: float, high: float, step: float, initial: float, unit: String, apply: Callable) -> void:
	var title := label(parent, "%s   %.1f%s" % [caption, initial, unit], 14, MUTED)
	var item := HSlider.new()
	item.min_value = low
	item.max_value = high
	item.step = step
	item.value = initial
	item.value_changed.connect(func(value: float):
		title.text = "%s   %.1f%s" % [caption, value, unit]
		apply.call(value)
	)
	parent.add_child(item)

func _build_player() -> void:
	player = CharacterBody3D.new()
	player.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	campus.add_child(player)
	var body := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = .27
	capsule.height = 1.6
	body.shape = capsule
	body.position.y = .8
	player.add_child(body)
	camera = Camera3D.new()
	camera.position.y = 1.62
	camera.fov = 72 if current_scene in ["road","park"] else 65
	camera.near = .12
	camera.far = 65
	player.add_child(camera)
	camera.current = true
	if not OS.has_feature("web") and DisplayServer.get_name() != "headless":
		_setup_side_views()
	_reset()

func _reset() -> void:
	player.position = Vector3(-5.5,.015,4) if current_scene == "road" else SPAWN
	player.rotation = Vector3(0,-.28,0) if current_scene == "road" else Vector3.ZERO
	player.velocity = Vector3.ZERO
	pitch = 0.0
	camera.rotation.x = 0.0
	_sync_side_views()
	_clear_analysis()
	pending = false
	if web != null:
		web.smartAssistSceneChanged()
	else:
		native_speech_id += 1
		_native_write("speech.json",{"id":native_speech_id,"text":""})
	native_spoken.clear()
	native_last_distance.clear()
	first_contact.clear()
	last_seq = seq

func _physics_process(delta: float) -> void:
	if scene_switching:
		return
	if is_instance_valid(language_picker) and language_picker.visible:
		return
	if not is_instance_valid(player):
		return
	var turn := float(Input.is_physical_key_pressed(KEY_LEFT)) - float(Input.is_physical_key_pressed(KEY_RIGHT))
	player.rotate_y(turn * delta * 1.6)
	pitch = clampf(pitch + (float(Input.is_physical_key_pressed(KEY_UP)) - float(Input.is_physical_key_pressed(KEY_DOWN))) * delta, -.6, .6)
	camera.rotation.x = pitch
	var axes := Vector3(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)), 0, float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	var target := player.basis * axes.normalized() * speed
	player.velocity = player.velocity.move_toward(target, delta * 12.0)
	player.move_and_slide()
	_sync_side_views()
	if active and web == null and not native_folder.is_empty():
		live_timer += delta
		if live_timer >= .10:
			live_timer = 0.0
			_native_live_update()
	if smoke and first_contact.is_empty() and player.get_slide_collision_count() > 0:
		var normal := player.get_slide_collision(0).get_normal()
		first_contact.assign([player.position.x, player.position.z, normal.x, normal.z])
	if Input.is_physical_key_pressed(KEY_R):
		_reset()

func _toggle_inspection(value: bool) -> void:
	overlay.call("set_detections", [])
	if value and analyzed_image != null:
		_show_analyzed_frame()
	else:
		analyzed_preview.hide()

func _show_analyzed_frame() -> void:
	if analyzed_texture == null:
		analyzed_texture = ImageTexture.create_from_image(analyzed_image)
		analyzed_preview.texture = analyzed_texture
	else:
		if Vector2i(analyzed_texture.get_size()) != analyzed_image.get_size():
			analyzed_texture.set_image(analyzed_image)
		else:
			analyzed_texture.update(analyzed_image)
	analyzed_preview.show()
	overlay.call("set_detections", analyzed_detections)

func _clear_analysis() -> void:
	if web == null:
		_native_clear_alerts()
	analyzed_preview.hide()
	overlay.call("set_detections", [])
	submitted_image = null
	analyzed_image = null
	analyzed_detections = []
	analyzed_seq = -1

func _set_voice(value: bool) -> void:
	if web != null:
		web.smartAssistSetVoice(value)
		_refresh_voice()
	elif not value:
		_native_clear_alerts()

func _refresh_voice(state: Dictionary = {}) -> void:
	if state.is_empty():
		state = JSON.parse_string(str(web.smartAssistState()))
	var available: bool = state.get("voiceAvailable", false)
	voice.disabled = not available
	var detail: String = state.get("voiceStatus", "On")
	match detail:
		"On", "Off":
			voice.text = "Voice assistance · " + detail.to_lower() if available else "Voice API unavailable"
		_:
			voice.text = detail

func _start_ai() -> void:
	if is_instance_valid(language_picker) and language_picker.visible:
		return
	if active:
		return
	if web == null and not _start_native():
		return
	pending = false
	elapsed = 0.0
	timer = period
	last_seq = seq
	active = true
	if web != null:
		web.smartAssistEnable()
	status.text = "Loading AI model…"

func _stop_ai() -> void:
	active = false
	pending = false
	if web != null:
		web.smartAssistDisable()
	else:
		_stop_native()
	status.text = "AI stopped"
	result.text = "No active inference."
	latency.text = "Processing latency   —"
	_clear_analysis()

func _capture_matches_camera() -> bool:
	return analyzed_seq >= 0 and analyzed_image != null and analyzed_image.get_size() == view.size and player.position.distance_to(analyzed_position) < .17 and Vector2(player.rotation.y, pitch).distance_to(analyzed_angles) < .09

func _process(delta: float) -> void:
	if scene_switching:
		return
	if scene_warmup > 0.0:
		scene_warmup = maxf(0.0,scene_warmup-delta)
	if web != null and not smoke:
		voice_poll += delta
		if voice_poll >= .15:
			voice_poll = 0.0
			var dialogue = JSON.parse_string(str(web.smartAssistConversationState()))
			if dialogue is Dictionary:
				conversation_status.text = "Voice: " + str(dialogue.get("status", "")) + " | " + str(dialogue.get("reply", ""))
				var action = dialogue.get("action")
				if action is Dictionary:
					web.smartAssistConsumeAction(int(action.get("id", 0)))
					_switch_scene(str(action.get("scene", "")))
					if scene_switching:
						return
				var code := str(dialogue.get("language", "en"))
				if is_instance_valid(language_picker) and not language_picker.visible:
					language_status.text = "Language: " + str({"en":"English", "te":"Telugu", "hi":"Hindi"}.get(code, code))
			web.smartAssistSetViewCurrent(active and analyzed_image != null and _capture_matches_camera(), analyzed_seq)
	if smoke:
		var requested_scene := str(web.smartAssistSmokeSceneRequest())
		if not requested_scene.is_empty():
			_switch_scene(requested_scene)
			if scene_switching:
				return
		smoke_timer += delta
		if smoke_timer >= .1:
			smoke_timer = 0.0
			var viewport_rect: Rect2 = overlay.get_global_rect()
			var walker := Vector3.ZERO
			var walker_node: Variant = campus.get("walker")
			if is_instance_valid(walker_node):
				walker = walker_node.position
			web.smartAssistTelemetry(JSON.stringify({
				"scene": current_scene,
				"motion": campus.call("motion_snapshot"),
				"analyzed_seq": analyzed_seq,
				"analyzed_detections": analyzed_detections,
				"pose": [player.position.x, player.position.y, player.position.z, player.rotation.y, pitch],
				"collisions": player.get_slide_collision_count(),
				"first_contact": first_contact,
				"velocity_x": player.velocity.x,
				"walker": [walker.x, walker.z],
				"viewport": [viewport_rect.position.x, viewport_rect.position.y, viewport_rect.size.x, viewport_rect.size.y],
				"overlay": overlay.get("detections"),
				"overlay_seq": last_seq,
				"inspecting": analyzed_preview.visible,
				"inspect_control": [inspect_frame.global_position.x, inspect_frame.global_position.y, inspect_frame.size.x, inspect_frame.size.y],
				"speed": speed,
				"period": period,
			}))
	if camera_only and is_instance_valid(camera_caption):
		camera_caption.text = current_scene.capitalize() + " | " + status.text + " | " + counter.text + "\n" + result.text.replace("\n", "   •   ")
		if web == null and not native_alert_caption.is_empty():
			camera_caption.text += "\nVoice: " + native_alert_caption
	if not active:
		return
	elapsed += delta
	timer += delta
	var state = JSON.parse_string(str(web.smartAssistState())) if web != null else _native_state()
	if not state is Dictionary:
		return
	if web != null:
		_refresh_voice(state)
	status.text = str(state.get("status", "Connecting"))
	if web==null:
		native_nav_model=bool(state.get("navigation_model",false))
		if not native_nav_model:
			native_nav_tracks.clear()
	if web == null and side_views.size()==2 and state.get("ready",false):
		status.text += " · 240° vision"
	if state.get("error", false):
		pending = false
		active = false
		result.text = "AI unavailable. " + str(state.get("status", ""))
		latency.text = "Processing latency   —"
		_clear_analysis()
		return
	if not analyzed_preview.visible and not _capture_matches_camera() and not overlay.get("detections").is_empty():
		overlay.call("set_detections", [])
	var received := int(state.get("seq", -1))
	if pending and received == seq:
		pending = false
		counter.text = "Frames processed   " + str(state.get("frames", 0))
		latency.text = "Processing latency   %.0f ms" % float(state.get("latencyMs", 0))
		if received != last_seq:
			last_seq = received
			var detections: Array = Depth.enrich(state.get("detections", []), capture_depth)
			if capture_sector == 0:
				analyzed_image = submitted_image
				analyzed_position = capture_position
				analyzed_angles = capture_angles
				analyzed_seq = received
				analyzed_detections = detections
			if web != null:
				web.smartAssistAcceptDepth(received, JSON.stringify(detections), Time.get_ticks_msec()-capture_time_ms <= 2500)
			if capture_sector == 0:
				if inspect_frame.button_pressed and analyzed_image != null:
					_show_analyzed_frame()
				elif _capture_matches_camera():
					overlay.call("set_detections", detections)
			var speech_candidates := detections.duplicate()
			if web == null and submitted_image != null and Time.get_ticks_msec()-capture_time_ms <= 1500:
				_native_learn_tracks(detections)
			var lines: PackedStringArray = []
			for item in Depth.rank(speech_candidates).slice(0, 3):
				var meters: Variant = item.get("distance_m")
				var range_text := "%.1f m" % float(meters) if meters != null else "range unavailable"
				lines.append("%s  ·  %s  ·  %s" % [item["label"], item["direction"], range_text])
			if web != null:
				result.text = "\n".join(lines) if not lines.is_empty() else "No confident detections."
			# Native speech uses current simulated range, not old inference frames.
	if pending and elapsed > 30.0:
		_stop_ai()
		status.text = "Inference timed out. Select Start AI to retry."
		return
	if scene_switching or scene_warmup > 0.0 or timer < period or pending or not state.get("ready", false) or state.get("busy", false):
		return
	timer = 0.0
	elapsed = 0.0
	var source_view: SubViewport = view
	var source_camera: Camera3D = camera
	capture_sector=0
	if web == null and side_views.size()==2:
		capture_sector=Surround.sector(scan_cursor)
		scan_cursor+=1
		if capture_sector!=0:
			source_view=side_views[capture_sector]["view"]
			source_camera=side_views[capture_sector]["camera"]
	var image := source_view.get_texture().get_image()
	if image == null or image.is_empty():
		return
	submitted_image = image
	capture_position = player.position
	capture_angles = Vector2(player.rotation.y, pitch)
	capture_time_ms = Time.get_ticks_msec()
	capture_depth = Depth.capture(source_camera,player,image.get_size())
	seq += 1
	pending = true
	var bridge_frame: Image = image.duplicate()
	var ratio := minf(640.0/bridge_frame.get_width(), 480.0/bridge_frame.get_height()) if camera_only else minf(640.0/bridge_frame.get_width(),360.0/bridge_frame.get_height())
	bridge_frame.resize(maxi(1,roundi(bridge_frame.get_width()*ratio)), maxi(1,roundi(bridge_frame.get_height()*ratio)), Image.INTERPOLATE_BILINEAR)
	if web != null:
		web.smartAssistSubmit(Marshalls.raw_to_base64(bridge_frame.save_png_to_buffer()), seq, true)
	else:
		var path := native_folder.path_join("frame-%s.png" % seq)
		var proposals: Array = []
		for region in Depth.localized_regions(capture_depth):
			var id := int(region["collider_id"])
			if float(region["distance_m"])<=4.5 and not native_tracks.has(id):
				proposals.append(region["box"])
		var roi: Array = []
		if not proposals.is_empty():
			roi=proposals[native_roi_cursor % proposals.size()]
			native_roi_cursor+=1
		if bridge_frame.save_png(path) != OK or not _native_write("request.json", {"seq":seq,"roi":roi}):
			pending = false
			status.text = "Cannot submit native camera frame."

func _start_native() -> bool:
	if OS.get_name() != "macOS" or DisplayServer.get_name() == "headless":
		status.text = "Native AI currently requires macOS."
		return false
	var python := ProjectSettings.globalize_path("res://.voice-venv/bin/python")
	var worker := ProjectSettings.globalize_path("res://scripts/native_detector.py")
	var model := ProjectSettings.globalize_path("res://build/yolov8n.onnx")
	if not FileAccess.file_exists(python) or not FileAccess.file_exists(model):
		status.text = "Run native AI setup in Terminal (README)."
		return false
	_stop_native()
	native_folder = ProjectSettings.globalize_path("user://native-ai-%s" % Time.get_ticks_usec())
	if DirAccess.make_dir_recursive_absolute(native_folder) != OK:
		status.text = "Cannot create native AI session."
		return false
	var phrases = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/native_phrases.json"))
	if phrases is Dictionary:
		native_phrases = phrases
	native_started_at = Time.get_ticks_msec()
	native_pid = OS.create_process(python, PackedStringArray([worker,native_folder,selected_language]))
	if native_pid < 0:
		status.text = "Native AI worker could not start."
		return false
	return true

func _native_write(filename: String, payload: Dictionary) -> bool:
	if native_folder.is_empty():
		return false
	var path := native_folder.path_join(filename)
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(payload))
	file.close()
	return DirAccess.rename_absolute(tmp,path) == OK

func _native_state() -> Dictionary:
	var path := native_folder.path_join("state.json")
	if FileAccess.file_exists(path):
		var data = JSON.parse_string(FileAccess.get_file_as_string(path))
		if data is Dictionary:
			if native_pid > 0 and not OS.is_process_running(native_pid) and not data.get("error",false):
				return {"error":true,"status":"Native AI worker stopped."}
			return data
	if native_pid > 0 and not OS.is_process_running(native_pid) or Time.get_ticks_msec()-native_started_at > 30000:
		return {"error":true,"status":"Native AI worker did not start. Run setup and retry."}
	return {"ready":false,"status":"Loading native YOLO model..."}

func _native_clear_alerts() -> void:
	native_tracks.clear()
	native_nav_tracks.clear()
	traffic_memory.clear()
	forecast_encounters.clear()
	scan_cursor=0
	native_directions.clear()
	native_history.clear()
	native_attempts.clear()
	native_current.clear()
	native_cancel_id=-1
	native_cancel_urgent=false
	native_quiet_until=Time.get_ticks_msec()+600
	native_last_finished.clear()
	native_alert_caption = ""
	native_heartbeat += 1
	_native_write("speech-valid.json",{"tick":native_heartbeat,"keys":[]})
	native_speech_id += 1
	_native_write("speech.json",{"id":native_speech_id,"text":""})

func _native_learn_tracks(detections: Array) -> void:
	var now := Time.get_ticks_msec()
	var seen: Dictionary = {}
	for d in detections:
		var id := int(d.get("collider_id",0))
		var label_name := str(d.get("label",""))
		if bool(d.get("navigation_yolo",false)):
			if id!=0 and d.get("distance_m")!=null:
				var previous_nav: Dictionary=native_nav_tracks.get(id,{})
				if previous_nav.is_empty() or int(previous_nav.get("seen",-1))!=now or float(d.get("score",0))>float(previous_nav.get("score",0)):
					native_nav_tracks[id]={"label":label_name,"score":float(d.get("score",0)),"seen":now}
			continue
		if id==0 or d.get("distance_m")==null or label_name in ["door","window"]:
			continue
		var previous: Dictionary = seen.get(id,{})
		var broad: bool = label_name in ["wall","railing"]
		var previous_broad: bool = str(previous.get("label","")) in ["wall","railing"]
		if previous.is_empty() or (previous_broad and not broad) or (broad==previous_broad and float(d.get("score",0))>float(previous.get("score",0))):
			seen[id]={"label":label_name,"score":float(d.get("score",0)),"seen":now,"last_live":now}
	for id in seen:
		var prior: Dictionary = native_tracks.get(id,{})
		var current: Dictionary = seen[id]
		# One low-confidence class flip should not rename a tracked object.
		if not prior.is_empty() and prior["label"]!=current["label"] and now-int(prior["seen"])<1000 and float(current["score"])<float(prior["score"])+.12:
			continue
		native_tracks[id]=current

func _native_live_update() -> void:
	if not is_instance_valid(camera) or not is_instance_valid(player):
		return
	var now := Time.get_ticks_msec()
	var road_mode := current_scene=="road"
	if road_mode:
		var risks:=Traffic.forecast_road_actors(campus.get("moving_actors"),player,GroundHazards.on_road(player))
		var current_keys: Dictionary={}
		for risk in risks:
			current_keys[risk["key"]]=true
		for key in forecast_encounters:
			if not current_keys.has(key):
				native_history.erase(key)
				native_attempts.erase(key)
		forecast_encounters=current_keys
		if voice.button_pressed and not risks.is_empty():
			_native_announce(risks)
			return
		if native_cancel_id<0 and not native_current.is_empty() and bool(native_current["detection"].get("simulation_vehicle",false)):
			# A pending/playing forecast must not continue after risk passes.
			_native_cancel_speech(true)
			return
	var continuity_ms:=1000 if road_mode else 400
	for id in native_tracks.keys():
		if now-int(native_tracks[id].get("seen",0))>15000 or now-int(native_tracks[id].get("last_live",0))>continuity_ms:
			native_tracks.erase(id)
	var grid := Depth.capture(camera,player,view.size,3)
	var detections := Depth.current_candidates(grid,Depth.body_hits(player,true,road_mode,road_mode and GroundHazards.on_road(player)),native_tracks,now,native_directions,road_mode)
	native_directions.clear()
	for d in detections:
		native_directions[d["key"]]=d["direction"]
		var id:=int(d.get("collider_id",0))
		if native_tracks.has(id):
			native_tracks[id]["last_live"]=now
	detections=Traffic.update(detections,traffic_memory,now,player.velocity.length(),road_mode)
	for id in native_nav_tracks.keys():
		var nav: Dictionary=native_nav_tracks[id]
		var lifetime:=1500 if str(nav.get("label","")).begins_with("traffic signal ") else 3000
		if now-int(nav.get("seen",0))>lifetime:
			native_nav_tracks.erase(id)
	var navigation:=NavigationFeatures.scan(player,road_mode,native_nav_tracks,native_nav_model)
	# Prefer a confirmed fixture warning to a duplicate generic range alert.
	for feature in navigation:
		for i in range(detections.size()-1,-1,-1):
			if int(detections[i].get("collider_id",0))==int(feature["collider_id"]):
				detections.remove_at(i)
	detections.append_array(navigation)
	if road_mode:
		detections.append_array(GroundHazards.scan(player,native_nav_tracks,native_nav_model))
		var using_road:=GroundHazards.on_road(player)
		for d in detections:
			d["on_road"]=using_road
		var guidance:=Traffic.crossing_guidance(campus.get("moving_actors"),player,float(campus.get("signal_clock")),speed)
		if not guidance.is_empty():
			# Avoid duplicate lamp/paint narration at the crossing.
			for i in range(detections.size()-1,-1,-1):
				if bool(detections[i].get("nav_info",false)):
					detections.remove_at(i)
			detections.append(guidance)
	if not voice.button_pressed:
		_native_heartbeat_for({})
		return
	_native_announce(detections)

func _native_heartbeat_for(target: Dictionary) -> void:
	native_heartbeat+=1
	var keys: Array=[] if target.is_empty() else [str(target["key"])]
	_native_write("speech-valid.json",{"tick":native_heartbeat,"keys":keys})

func _native_show_target(target: Dictionary) -> void:
	if target.is_empty():
		result.text="No current measured obstacle."
		return
	if bool(target.get("crossing_guidance",false)):
		var state:=str(target.get("signal_state","wait"))
		var side:=str(target.get("direction","ahead")).to_upper()
		match state:
			"locate": result.text="SIM zebra crossing: "+side+" · stay on footpath"
			"align": result.text="SIM zebra crossing: turn "+side+" · wait"
			"cross": result.text="SIM pedestrian phase: MOVE FORWARD"
			_: result.text="SIM pedestrian phase: WAIT"
		return
	var motion_text: String=" · getting closer" if bool(target.get("approaching",false)) else (" · moving away" if bool(target.get("receding",false)) else "")
	var risk_text: String="PRIORITY · " if AlertPolicy.hazard_tier(target)!=99 else ""
	if bool(target.get("navigation_yolo",false)):
		motion_text+=" · YOLO"
	if target.has("vehicle_speed_mps"):
		motion_text+=" · %.0f km/h"% (float(target["vehicle_speed_mps"])*3.6)
	if bool(target.get("simulation_forecast",false)):
		motion_text+=" · SIM collision forecast %.1f s"%AlertPolicy.predicted_time(target)
	elif AlertPolicy.critical_trajectory(target):
		motion_text+=" · predicted proximity %.1f s"%AlertPolicy.predicted_time(target)
	elif bool(target.get("simulation_vehicle",false)) and is_finite(AlertPolicy.approach_time(target)):
		motion_text+=" · approach %.1f s"%AlertPolicy.approach_time(target)
	if not str(target.get("signal_state","")).is_empty():
		motion_text+=" · "+str(target["signal_state"]).to_upper()
	result.text=risk_text+"%s  ·  %s  ·  %.1f m%s" % [target["label"],target["direction"],float(target["distance_m"]),motion_text]

func _native_announce(detections: Array) -> void:
	var now:=Time.get_ticks_msec()
	var ack_path:=native_folder.path_join("speech-state.json")
	var ack: Variant=JSON.parse_string(FileAccess.get_file_as_string(ack_path)) if FileAccess.file_exists(ack_path) else null
	# Cancellation is a separate transaction. Do not overwrite it with another
	# utterance until the audio owner confirms it has stopped.
	if native_cancel_id>=0:
		_native_heartbeat_for({})
		if ack is Dictionary and int(ack.get("id",-1))==native_cancel_id and not bool(ack.get("busy",false)):
			native_cancel_id=-1
			native_current.clear()
			native_quiet_until=now+(120 if native_cancel_urgent else 550)
			native_cancel_urgent=false
		else:
			return
	if not native_current.is_empty():
		var matching: bool=ack is Dictionary and int(ack.get("id",-1))==int(native_current["id"])
		if matching and not bool(ack.get("busy",false)):
			if ack.get("result")=="done":
				var completed: Dictionary=native_current["detection"].duplicate()
				completed["at"]=now
				completed["hazard_tier"]=AlertPolicy.hazard_tier(completed)
				completed["moving_traffic"]=AlertPolicy.moving_traffic(completed)
				native_history[completed["key"]]=completed
				native_last_finished=completed
			if ack.get("result")=="failed":
				native_alert_caption="Audio output failed: "+native_alert_caption
			native_current.clear()
			native_quiet_until=now+550
		elif now-int(native_current["sent"])>18000:
			_native_cancel_speech()
			return
	var available:=AlertPolicy.choose(detections,native_history,native_attempts,now)
	if native_current.is_empty() and bool(available.get("simulation_forecast",false)) and native_quiet_until>now+120:
		native_quiet_until=now+120
	if not native_current.is_empty():
		var old: Dictionary=native_current["detection"]
		var current: Dictionary={}
		for d in detections:
			if d["key"]==old["key"]:
				current=d
				break
		if bool(old.get("crossing_guidance",false)) and (current.is_empty() or current.get("signal_state")!=old.get("signal_state") or current.get("direction")!=old.get("direction")):
			_native_cancel_speech(true)
			return
		# A moving-road warning is a committed sentence: even if the next
		# vehicle becomes closer, finish playback before selecting again.
		# Stop/mute/reset and timeout still cancel through their own paths.
		if AlertPolicy.moving_traffic(old):
			if bool(old.get("simulation_vehicle",false)) and current.is_empty():
				_native_cancel_speech(true)
				return
			var current_risk:=current if not current.is_empty() else old
			if bool(available.get("simulation_forecast",false)) and available.get("key")==old.get("key") and not bool(old.get("simulation_forecast",false)) and not AlertPolicy.critical_trajectory(old):
				_native_cancel_speech(true)
				return
			if AlertPolicy.critical_trajectory(available) and AlertPolicy.predicted_time(available)<=1.5 and AlertPolicy.should_interrupt(available,current_risk,float(old["distance_m"]),now-int(native_current["sent"]),native_history):
				_native_cancel_speech(true)
				return
			_native_heartbeat_for(old)
			_native_show_target(current_risk)
			return
		if bool(available.get("crossing_guidance",false)) and not bool(old.get("crossing_guidance",false)) and AlertPolicy.hazard_tier(old)>0:
			# A timed crossing phase should not wait behind ordinary
			# object narration. Stop and acknowledge before speaking.
			_native_cancel_speech(true)
			return
		var elapsed:=now-int(native_current["sent"])
		# A small visibility gap is normal during movement; do not chop a
		# phrase on a single missing frame. Cancel after sustained loss.
		var obsolete:=false
		if current.is_empty():
			if not native_current.has("lost_at"):
				native_current["lost_at"]=now
			obsolete=now-int(native_current["lost_at"])>=450
		else:
			native_current.erase("lost_at")
			obsolete=AlertPolicy.opposite_sides(str(old.get("direction","")),str(current.get("direction",""))) or (bool(old.get("approaching",false)) and bool(current.get("receding",false)))
		if obsolete or AlertPolicy.should_interrupt(available,old,float(current.get("distance_m",old["distance_m"])),elapsed,native_history):
			_native_cancel_speech(AlertPolicy.critical_trajectory(available))
			return
		_native_heartbeat_for(old if current.is_empty() else current)
		_native_show_target(old if current.is_empty() else current)
		return
	# Choose again after the quiet interval, never speak a queued stale phrase.
	_native_heartbeat_for({})
	_native_show_target(available if not available.is_empty() else AlertPolicy.nearest(detections))
	if available.is_empty():
		return
	if now<native_quiet_until:
		return
	var key:=str(available["key"])
	var lang: Dictionary=native_phrases.get(selected_language,{})
	var phrase:=AlertPolicy.phrase_for(available,selected_language,lang)
	if phrase.is_empty():
		return
	_native_heartbeat_for(available)
	native_speech_id+=1
	var cache_key:=str(available.get("direction","ahead")) if bool(available.get("simulation_vehicle",false)) else ""
	if bool(available.get("crossing_guidance",false)):
		var crossing_state:=str(available.get("signal_state","wait"))
		if crossing_state=="locate" or crossing_state=="align":
			cache_key="cross_"+crossing_state+"_"+str(available.get("direction","ahead"))
		else:
			cache_key="cross_forward" if crossing_state=="cross" else "cross_wait"
	var request: Dictionary={"id":native_speech_id,"key":key,"language":selected_language,"text":phrase,"cache_direction":cache_key,"urgent":AlertPolicy.critical_trajectory(available) or (bool(available.get("approaching",false)) and AlertPolicy.hazard_tier(available)==0)}
	if cache_key=="cross_forward":
		# Never start a delayed "cross" utterance after the permitted window.
		request["expires_at"]=Time.get_unix_time_from_system()+float(available.get("valid_for_s",0))
	if _native_write("speech.json",request):
		native_attempts[key]=now
		native_alert_caption=phrase
		native_current={"id":native_speech_id,"sent":now,"detection":available.duplicate()}

func _native_cancel_speech(urgent:=false) -> void:
	_native_heartbeat_for({})
	native_speech_id+=1
	if _native_write("speech.json",{"id":native_speech_id,"text":"","urgent":urgent}):
		native_cancel_id=native_speech_id
		native_cancel_urgent=urgent
	native_alert_caption=""

func _stop_native() -> void:
	_native_clear_alerts()
	if not native_folder.is_empty():
		var stop_file := FileAccess.open(native_folder.path_join("stop"),FileAccess.WRITE)
		if stop_file != null:
			stop_file.close()
		elif native_pid>0 and OS.is_process_running(native_pid):
			OS.kill(native_pid)
	native_pid = -1
	native_folder = ""

func _exit_tree() -> void:
	_stop_native()

func _clear_side_views() -> void:
	for entry in side_views.values():
		var vp: SubViewport=entry["view"]
		if is_instance_valid(vp):
			vp.queue_free()
	side_views.clear()
	for preview in side_preview.values():
		if is_instance_valid(preview):
			preview.texture=null

func _setup_side_views() -> void:
	for side in [1,-1]:
		side_views[side]=Surround.make_side(self,view.find_world_3d(),side)
	_sync_side_views()
	for side in side_preview:
		if is_instance_valid(side_preview[side]):
			side_preview[side].texture=side_views[side]["view"].get_texture()

func _sync_side_views() -> void:
	if not is_instance_valid(player):
		return
	var head:=Transform3D(player.global_transform.basis,player.global_position+Vector3.UP*1.62)
	for entry in side_views.values():
		Surround.sync_side(entry,head)

func _build_side_previews() -> void:
	side_preview.clear()
	if side_views.size()!=2:
		return
	# Keep the full-resolution forward view; show the real side cameras as
	# two compact insets so the user can see traffic outside the main frame.
	for side in [1,-1]:
		var panel:=PanelContainer.new()
		panel.mouse_filter=Control.MOUSE_FILTER_IGNORE
		camera_hud.add_child(panel)
		if side==1:
			panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
			panel.offset_left=12
			panel.offset_right=224
		else:
			panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
			panel.offset_left=-224
			panel.offset_right=-12
		panel.offset_top=62
		panel.offset_bottom=206
		panel.add_theme_stylebox_override("panel",style(Color(.045,.075,.1,.87),8,6))
		var stack:=VBoxContainer.new()
		stack.mouse_filter=Control.MOUSE_FILTER_IGNORE
		panel.add_child(stack)
		label(stack,"LEFT CAMERA  ·  75°" if side==1 else "RIGHT CAMERA  ·  75°",12,MINT)
		var preview:=TextureRect.new()
		preview.mouse_filter=Control.MOUSE_FILTER_IGNORE
		preview.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		preview.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		preview.custom_minimum_size=Vector2(200,112)
		preview.texture=side_views[side]["view"].get_texture()
		stack.add_child(preview)
		side_preview[side]=preview


