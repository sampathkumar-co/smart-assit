extends Control
# All detection input comes from a clean RGB viewport. Scene labels and geometry
# are never passed to the detector.
const Overlay = preload("res://overlay.gd")
const LanguagePicker = preload("res://language_picker.gd")
var language_picker: Control
var language_status: Label
const WIDTH = 640
const HEIGHT = 360
var view: SubViewport
var world: Node3D
var player: CharacterBody3D
var camera: Camera3D
var overlay: Control
var status: Label
var result: Label
var counter: Label
var timer := 0.0
var web: JavaScriptObject
var pending := false
var seq := 0
var last_seq := -1
var active := false
var elapsed := 0.0
var pitch := 0.0

func _ready() -> void:
	var base := ColorRect.new()
	base.color = Color("#101923")
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	base.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(base)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	add_child(margin)
	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	margin.add_child(layout)
	var header := Label.new()
	header.text = "SMART ASSIT   |   Assistive vision lab"
	header.add_theme_font_size_override("font_size", 28)
	layout.add_child(header)
	var subtitle := Label.new()
	subtitle.text = "SIMULATION 01  /  Campus corridor   •   RGB-only perception"
	layout.add_child(subtitle)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 16)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(columns)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	columns.add_child(left)
	var screen := SubViewportContainer.new()
	screen.custom_minimum_size = Vector2(WIDTH, HEIGHT)
	screen.stretch = true
	screen.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(screen)
	view = SubViewport.new()
	view.size = Vector2i(WIDTH, HEIGHT)
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	view.own_world_3d = true
	screen.add_child(view)
	world = Node3D.new()
	view.add_child(world)
	overlay = Overlay.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(overlay)
	var controls := Label.new()
	controls.text = "WASD move  •  Arrow keys look  •  R reset  •  Click Start AI to enable speech"
	controls.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(controls)
	var panel := VBoxContainer.new()
	panel.custom_minimum_size = Vector2(300, 0)
	panel.add_theme_constant_override("separation", 14)
	columns.add_child(panel)
	language_status = Label.new()
	language_status.text = "Language: not selected"
	language_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(language_status)
	status = Label.new()
	status.text = "AI not started"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(status)
	var start := Button.new()
	start.text = "Start AI + voice"
	start.pressed.connect(_start_ai)
	panel.add_child(start)
	var stop := Button.new()
	stop.text = "Stop AI"
	stop.pressed.connect(_stop_ai)
	panel.add_child(stop)
	var reset := Button.new()
	reset.text = "Reset position"
	reset.pressed.connect(_reset)
	panel.add_child(reset)
	result = Label.new()
	result.text = "No inference yet."
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result.add_theme_font_size_override("font_size", 18)
	panel.add_child(result)
	counter = Label.new()
	counter.text = "Processed frames: 0"
	panel.add_child(counter)
	var notes := Label.new()
	notes.text = "Distance and OCR: next milestone.\nNo detection does not mean a clear path.\nResearch prototype, not a mobility aid."
	notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	panel.add_child(notes)
	_build_world()
	if OS.has_feature("web"):
		web = JavaScriptBridge.get_interface("window")
		if web != null and bool(web.smartAssistSmokeMode()):
			_start_ai()
	else:
		status.text = "Native preview: movement only. Use the Web export for AI."
	if not (web != null and bool(web.smartAssistSmokeMode())):
		language_picker = LanguagePicker.new()
		language_picker.set("bridge", web)
		language_picker.connect("chosen", _language_chosen)
		add_child(language_picker)
	else:
		language_status.text = "English is selected (automated test)."
		language_status.hide()

func _language_chosen(_code: String, confirmation: String) -> void:
	language_status.text = confirmation

func _box(pos: Vector3, dim: Vector3, color: Color, solid := true) -> void:
	var mesh := MeshInstance3D.new()
	var shape := BoxMesh.new()
	shape.size = dim
	mesh.mesh = shape
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material_override = mat
	if solid:
		var body := StaticBody3D.new()
		body.position = pos
		world.add_child(body)
		body.add_child(mesh)
		var collision := CollisionShape3D.new()
		var bounds := BoxShape3D.new()
		bounds.size = dim
		collision.shape = bounds
		body.add_child(collision)
	else:
		mesh.position = pos
		world.add_child(mesh)

func _chair(x: float, z: float) -> void:
	var wood := Color("#b36b38")
	var metal := Color("#344455")
	_box(Vector3(x, .48, z), Vector3(.53,.09,.54), wood)
	_box(Vector3(x,.82,z-.24),Vector3(.53,.59,.08),wood)
	for dx in [-.21,.21]:
		for dz in [-.21,.21]:
			_box(Vector3(x+dx,.22,z+dz),Vector3(.065,.44,.065),metal)

func _table(x: float, z: float) -> void:
	_box(Vector3(x,.79,z),Vector3(1.45,.09,.72),Color("#8a654b"))
	for dx in [-.63,.63]:
		for dz in [-.28,.28]:
			_box(Vector3(x+dx,.38,z+dz),Vector3(.09,.76,.09),Color("#465463"))

func _person(x: float, z: float) -> void:
	var skin := Color("#b98868")
	var shirt := Color("#347baf")
	_box(Vector3(x,1.29,z),Vector3(.44,.56,.25),shirt)
	var head := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = .15
	sphere.height = .30
	head.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = skin
	head.material_override = mat
	head.position = Vector3(x,1.73,z)
	world.add_child(head)
	for dx in [-.13,.13]:
		_box(Vector3(x+dx,.47,z),Vector3(.17,.9,.19),Color("#293e52"))
		_box(Vector3(x+dx,.07,z+.05),Vector3(.19,.14,.29),Color("#18212b"))
	for dx in [-.29,.29]:
		_box(Vector3(x+dx,1.22,z),Vector3(.13,.61,.15),shirt)

func _build_world() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color("#b6cadd")
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = .72
	world.add_child(env)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55,-28,0)
	light.light_energy = 1.2
	world.add_child(light)
	_box(Vector3(0,-.1,-4),Vector3(8,.2,22),Color("#b5b1a4"))
	_box(Vector3(-4,1.5,-4),Vector3(.2,3,22),Color("#e7e2d4"))
	_box(Vector3(4,1.5,-4),Vector3(.2,3,22),Color("#e7e2d4"))
	_box(Vector3(0,1.5,-15),Vector3(8,3,.2),Color("#d2d9d8"))
	_box(Vector3(0,1.5,7),Vector3(8,3,.2),Color("#d2d9d8"))
	for z in range(-13,7,4):
		_box(Vector3(-3.87,1.1,z),Vector3(.06,2.2,1.35),Color("#456277"),false)
		_box(Vector3(3.87,1.65,z),Vector3(.06,1.25,1.8),Color("#8ab8cf"),false)
	_chair(-1.1,-1.3)
	_chair(1.4,-4.5)
	_table(-2.0,-7)
	_person(.65,-3)
	_person(-.8,-10)
	var sign := Label3D.new()
	sign.text = "COMPUTER SCIENCE"
	sign.font_size = 72
	sign.pixel_size = .006
	sign.position = Vector3(0,2.35,-14.85)
	sign.modulate = Color("#19364b")
	world.add_child(sign)
	player = CharacterBody3D.new()
	player.motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	world.add_child(player)
	var c := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = .27
	capsule.height = 1.6
	c.shape = capsule
	c.position = Vector3(0,.8,0)
	player.add_child(c)
	camera = Camera3D.new()
	camera.position = Vector3(0,1.63,0)
	camera.fov = 75
	player.add_child(camera)
	camera.current = true
	_reset()

func _reset() -> void:
	player.position = Vector3(0,0.01,4)
	player.rotation = Vector3.ZERO
	pitch = 0.0
	camera.rotation.x = 0.0
	player.velocity = Vector3.ZERO
	overlay.call("set_detections", [])

func _physics_process(delta: float) -> void:
	if is_instance_valid(language_picker) and language_picker.visible:
		return
	if not is_instance_valid(player):
		return
	var turn := float(Input.is_physical_key_pressed(KEY_LEFT)) - float(Input.is_physical_key_pressed(KEY_RIGHT))
	player.rotate_y(turn * delta * 1.6)
	pitch = clampf(pitch + (float(Input.is_physical_key_pressed(KEY_UP))-float(Input.is_physical_key_pressed(KEY_DOWN))) * delta, -.6,.6)
	camera.rotation.x = pitch
	var d := Vector3(float(Input.is_physical_key_pressed(KEY_D))-float(Input.is_physical_key_pressed(KEY_A)),0,float(Input.is_physical_key_pressed(KEY_S))-float(Input.is_physical_key_pressed(KEY_W)))
	player.velocity = player.basis * d.normalized() * 2.2
	player.move_and_slide()
	if Input.is_physical_key_pressed(KEY_R):
		_reset()

func _start_ai() -> void:
	if is_instance_valid(language_picker) and language_picker.visible:
		return
	if web == null:
		status.text = "AI requires the browser export."
		return
	if active:
		return
	pending = false
	elapsed = 0.0
	timer = 0.0
	last_seq = seq
	active = true
	web.smartAssistEnable()
	status.text = "Loading AI model..."

func _stop_ai() -> void:
	active = false
	pending = false
	if web != null:
		web.smartAssistDisable()
	status.text = "AI stopped"
	result.text = "No active inference."
	overlay.call("set_detections", [])

func _process(delta: float) -> void:
	if not active or web == null:
		return
	elapsed += delta
	timer += delta
	var state = JSON.parse_string(str(web.smartAssistState()))
	if not state is Dictionary:
		return
	status.text = str(state.get("status", "Connecting"))
	if state.get("error", false):
		pending = false
		active = false
		result.text = "AI unavailable. No inference."
		overlay.call("set_detections", [])
		return
	var received := int(state.get("seq", -1))
	if received == seq and received != last_seq:
		last_seq = received
		pending = false
		var detections: Array = state.get("detections", [])
		overlay.call("set_detections", detections)
		counter.text = "Processed frames: " + str(state.get("frames", 0))
		var lines: PackedStringArray = []
		for item in detections.slice(0,5):
			lines.append("%s · %s · %.0f%%" % [item["label"],item["direction"],float(item["score"])*100.0])
		result.text = "\n".join(lines) if not lines.is_empty() else "No confident detections. Path safety unknown."
	if pending and elapsed > 30.0:
		_stop_ai()
		status.text = "Inference timeout. Assistance unavailable."
		return
	if timer >= 1.0 and not pending and bool(state.get("ready", false)) and not bool(state.get("busy", false)):
		timer = 0.0
		elapsed = 0.0
		var image := view.get_texture().get_image()
		if image == null or image.is_empty():
			return
		image.resize(WIDTH,HEIGHT)
		seq += 1
		pending = true
		web.smartAssistSubmit(Marshalls.raw_to_base64(image.save_png_to_buffer()),seq)
