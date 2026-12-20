extends Node3D
## Procedural campus assets. All detector input is captured by the player camera.

const TrafficController=preload("res://traffic_motion.gd")
const WALL := Color("#e5ddce")
const TRIM := Color("#344c54")
const WOOD := Color("#956446")
const DARK := Color("#26343a")
const STUDENT = preload("res://assets/student/student.glb")
const FLOOR_TEXTURE = preload("res://assets/campus/floor.jpg")
const OAK_TEXTURE = preload("res://assets/campus/oak.jpg")
const COURTYARD_TEXTURE = preload("res://assets/campus/courtyard.jpg")
const OAK_FINISH := Color("#f4e4cf")
var contact_texture: ImageTexture
var materials: Dictionary = {}
var walker: AnimatableBody3D
var student_animation: AnimationPlayer
var walk_time := 0.0
var scene_kind := "corridor"
var training_mode := false
var moving_actors: Array[Dictionary] = []
var stationary_actors: Array[Node3D] = []
var signal_units: Array[Dictionary] = []
var signal_clock:=0.0

func _ready() -> void:
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("#859caf")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("#e2effa")
	environment.environment.ambient_light_energy = .70
	add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -38, 0)
	sun.light_color = Color("#fff2dd")
	sun.light_energy = .71
	add_child(sun)
	if scene_kind != "corridor":
		environment.environment.background_color = Color("#a8c9e4")
		environment.environment.ambient_light_energy = .88
		sun.light_energy = .95
		match scene_kind:
			"classroom": classroom()
			"road": road()
			"park": park()
		batch_static_meshes()
		_add_scene_motion()
		return

	var floor := StaticBody3D.new()
	add_child(floor)
	var bounds := BoxShape3D.new()
	bounds.size = Vector3(7.2,.24,22)
	collider(floor, Vector3(0,-.12,-4), bounds)
	var tiles := PlaneMesh.new()
	tiles.size = Vector2(7.2,22)
	mesh_at(floor, tiles, Vector3(0,0,-4), Color.WHITE, false, FLOOR_TEXTURE)
	box(self, Vector3(0,3.34,-4), Vector3(7.2,.2,22), Color("#d6dacf"))
	for x in [-3.6,3.6]:
		box(self, Vector3(x,1.65,-4), Vector3(.18,3.3,22), WALL, true).set_meta("train_label","wall")
		box(self, Vector3(x-signf(x)*.10,.47,-4), Vector3(.04,.92,22), Color("#77908b"))
		box(self, Vector3(x-signf(x)*.13,.09,-4), Vector3(.055,.18,22), TRIM)
	for z in [-15.0,7.0]:
		box(self, Vector3(0,1.65,z), Vector3(7.2,3.3,.18), WALL, true).set_meta("train_label","wall")
	for x in [-3.15,3.15]:
		box(self, Vector3(x,.010,-4), Vector3(.28,.014,21.8), Color("#657974"))
	for i in range(4):
		var z := 2.3-float(i)*4.4
		door(z, "A%02d" % (101+i), ["DESIGN STUDIO", "COMPUTER LAB", "LECTURE ROOM", "PROJECT LAB"][i])
		window_unit(z)
		box(self, Vector3(0,3.20,z), Vector3(7.02,.18,.20), TRIM)
		box(self, Vector3(0,3.13,z+.70), Vector3(.52,.070,1.29), Color("#626b67"))
		box(self, Vector3(0,3.079,z+.70), Vector3(.46,.04,1.22), Color("#f9f5df"), false, true)
		if i < 3:
			noticeboard(z - 2.1)
	for z in [1.4,-7.4]:
		box(self, Vector3(3.29,1.65,z), Vector3(.55,3.3,.42), Color("#c8c4b5"), true)
		box(self, Vector3(3.25,.16,z), Vector3(.63,.32,.49), TRIM)
	planter(Vector3(2.91,0,-5.36))
	box(self, Vector3(0,2.61,-14.86), Vector3(4.7,.59,.08), TRIM)
	signboard(self, Vector3(0,2.61,-14.80), "SCHOOL OF ENGINEERING", Color("#f5f1df"), .005)
	signboard(self, Vector3(0,2.13,-14.86), "NORTH WING   /   LEVEL 01", DARK, .004)
	furniture()
	raised_feature(Vector3(1.9,0,-2.5),1)
	raised_feature(Vector3(-2.1,0,-11.0),4)
	batch_static_meshes()
	add_student()
	pedestrian(Vector3(-1.17,0,-8.7), Color("#a25742"), Color("#7b4b39"))

func batch_static_meshes() -> void:
	if training_mode:
		return
	var batches: Dictionary = {}
	for instance in find_children("*", "MeshInstance3D", true, false):
		var surface: Material = instance.mesh.surface_get_material(0)
		if not batches.has(surface):
			var batch := SurfaceTool.new()
			batch.begin(Mesh.PRIMITIVE_TRIANGLES)
			batches[surface] = batch
		batches[surface].append_from(instance.mesh, 0, global_transform.affine_inverse() * instance.global_transform)
		instance.hide()
		instance.queue_free()
	for surface in batches:
		var batch: SurfaceTool = batches[surface]
		batch.set_material(surface)
		var result := MeshInstance3D.new()
		result.mesh = batch.commit()
		add_child(result)

func material(color: Color, glow: bool, texture: Texture2D) -> StandardMaterial3D:
	var key := [color, glow, texture]
	if not materials.has(key):
		var surface := StandardMaterial3D.new()
		surface.albedo_color = color
		surface.roughness = .88
		surface.albedo_texture = texture
		surface.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		if color.a < 1.0:
			surface.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if glow:
			surface.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		materials[key] = surface
	return materials[key]

func mesh_at(parent: Node3D, mesh: PrimitiveMesh, pos: Vector3, color: Color, glow := false, texture: Texture2D = null) -> MeshInstance3D:
	mesh.material = material(color, glow, texture)
	var model := MeshInstance3D.new()
	model.mesh = mesh
	parent.add_child(model)
	model.position = pos
	return model

func collider(parent: CollisionObject3D, pos: Vector3, shape: Shape3D) -> void:
	var collision := CollisionShape3D.new()
	collision.shape = shape
	parent.add_child(collision)
	collision.position = pos

func box(parent: Node3D, pos: Vector3, size: Vector3, color: Color, solid := false, glow := false, texture: Texture2D = null) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	if solid:
		var body := StaticBody3D.new()
		parent.add_child(body)
		body.position = pos
		var bounds := BoxShape3D.new()
		bounds.size = size
		collider(body, Vector3.ZERO, bounds)
		return mesh_at(body, mesh, Vector3.ZERO, color, glow, texture)
	return mesh_at(parent, mesh, pos, color, glow, texture)

func rounded(parent: Node3D, pos: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = .5
	mesh.height = 1.0
	mesh.radial_segments = 12
	mesh.rings = 6
	var model := mesh_at(parent, mesh, pos, color)
	model.scale = size
	return model

func cylinder(parent: Node3D, pos: Vector3, height: float, top: float, bottom: float, color: Color) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top
	mesh.bottom_radius = bottom
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 0
	return mesh_at(parent, mesh, pos, color)

func signboard(parent: Node3D, pos: Vector3, caption: String, color: Color, scale_px: float) -> void:
	var label := Label3D.new()
	label.text = caption
	label.font_size = 58
	label.pixel_size = scale_px
	label.modulate = color
	label.outline_size = 0
	label.no_depth_test = false
	parent.add_child(label)
	label.position = pos

func door(z: float, room: String, caption: String) -> void:
	var unit := Node3D.new()
	unit.set_meta("train_label","door")
	add_child(unit)
	unit.position = Vector3(-3.46,0,z)
	unit.rotation.y = PI/2
	box(unit, Vector3(0,1.12,.01), Vector3(1.43,2.29,.13), TRIM)
	box(unit, Vector3(0,1.08,.09), Vector3(1.26,2.15,.065), OAK_FINISH, false, false, OAK_TEXTURE)
	box(unit, Vector3(.24,1.53,.13), Vector3(.39,.66,.02), DARK)
	box(unit, Vector3(.24,1.53,.15), Vector3(.32,.59,.016), Color("#90b4bb"))
	box(unit, Vector3(-.43,1.03,.15), Vector3(.11,.18,.028), DARK)
	box(unit, Vector3(-.38,1.05,.20), Vector3(.18,.025,.055), Color("#d2baa1"))
	box(unit, Vector3(0,2.54,.04), Vector3(1.48,.30,.11), TRIM)
	signboard(unit, Vector3(0,2.54,.11), room + "  /  " + caption, Color("#f4eddf"), .0021)

func window_unit(z: float) -> void:
	var unit := Node3D.new()
	unit.set_meta("train_label","window")
	add_child(unit)
	unit.position = Vector3(3.46,1.89,z)
	unit.rotation.y = -PI/2
	box(unit, Vector3.ZERO, Vector3(2.95,1.48,.1), TRIM)
	var exterior := QuadMesh.new()
	exterior.size = Vector2(2.77,1.3)
	mesh_at(unit, exterior, Vector3(0,0,.064), Color("#e2f1f0"), true, COURTYARD_TEXTURE)
	box(unit, Vector3(0,-.08,.09), Vector3(2.77,.07,.035), TRIM)
	for x in [-.9,0.0,.9]:
		box(unit, Vector3(x,0,.09), Vector3(.055,1.31,.039), TRIM)
	box(unit, Vector3(0,-.76,.09), Vector3(3.07,.09,.28), Color("#d5ccb9"))
	box(unit, Vector3(0,.72,.07), Vector3(3.10,.09,.19), Color("#d7d4be"))
	for x in [-1.51,1.51]:
		box(unit, Vector3(x,0,.07), Vector3(.12,1.47,.19), Color("#d7d4be"))

func noticeboard(z: float) -> void:
	var board := Node3D.new()
	add_child(board)
	board.position = Vector3(-3.48,1.67,z)
	board.rotation.y = PI / 2
	box(board, Vector3.ZERO, Vector3(1.14,.70,.05), TRIM)
	box(board, Vector3(0,-.055,.03), Vector3(1.07,.50,.02), Color("#807b69"))
	signboard(board, Vector3(0,.245,.037), "STUDENT PROJECTS", Color("#f3e7d3"), .00165)
	for i in range(3):
		var x := -.33 + i * .33
		box(board, Vector3(x,-.062,.048), Vector3(.235,.33,.012), [Color("#e4dac8"), Color("#b5c9c6"), Color("#dad2b8")][i])
		for line in range(3):
			box(board, Vector3(x,-.075-line*.035,.058), Vector3(.154,.011,.005), Color("#707975"))

func planter(pos: Vector3) -> void:
	var pot := StaticBody3D.new()
	pot.set_meta("train_label","potted plant")
	add_child(pot)
	pot.position = pos
	cylinder(pot, Vector3(0,.23,0), .46,.27,.195, Color("#8c7768"))
	cylinder(pot, Vector3(0,.47,0), .063,.28,.28, Color("#a18b77"))
	cylinder(pot, Vector3(0,.503,0), .024,.24,.24, Color("#4f493a"))
	var bounds := CylinderShape3D.new()
	bounds.radius = .28
	bounds.height = .52
	collider(pot, Vector3(0,.26,0), bounds)
	contact_shadow(pot, Vector2(.94,.92))
	for i in range(9):
		var phase := i * 2.39996
		var reach := .18 + (i % 3) * .055
		var height := .68 + (i % 4) * .10
		var puff := rounded(pot, Vector3(cos(phase)*reach,height,sin(phase)*reach),
			Vector3(.13,.46,.084), Color("#3a653d").lightened((i % 4)*.095))
		puff.rotation = Vector3(sin(phase)*.63,phase,cos(phase)*.72)
	cylinder(pot, Vector3(0,.77,0), .54,.013,.019, Color("#4f6942"))

func furniture() -> void:
	chair(Vector3(-1.32,0,.79), -.21)
	chair(Vector3(-2.45,0,-5.5), .6)
	box(self, Vector3(-2.55,.76,-6.75), Vector3(1.47,.085,.75), OAK_FINISH, true, false, OAK_TEXTURE)
	for x in [-3.19,-1.91]:
		for z in [-7.02,-6.48]:
			box(self, Vector3(x,.36,z), Vector3(.075,.72,.075), DARK, true)
	bench_at(Vector3(2.73,0,-3.6),-PI/2)
	var bin := StaticBody3D.new()
	bin.set_meta("train_label","dustbin")
	add_child(bin)
	bin.position = Vector3(2.75,0,.30)
	cylinder(bin, Vector3(0,.33,0), .66, .24, .20, Color("#42675c"))
	cylinder(bin, Vector3(0,.65,0), .09, .25, .25, DARK)
	cylinder(bin, Vector3(0,.7,0), .018, .15, .15, Color("#202a2a"))
	var bounds := CylinderShape3D.new()
	bounds.radius = .25
	bounds.height = .72
	collider(bin, Vector3(0,.36,0), bounds)

func chair(pos: Vector3, yaw: float) -> void:
	var unit := StaticBody3D.new()
	unit.set_meta("train_label","chair")
	add_child(unit)
	unit.position = pos
	unit.rotation.y = yaw
	box(unit, Vector3(0,.46,0), Vector3(.54,.075,.55), OAK_FINISH, false, false, OAK_TEXTURE)
	var back := box(unit, Vector3(0,.77,-.24), Vector3(.53,.36,.065), OAK_FINISH, false, false, OAK_TEXTURE)
	back.rotation.x = -.11
	for x in [-.19,.19]:
		rounded(unit, Vector3(x,.80,-.202), Vector3(.028,.028,.012), Color("#6c5b4b"))
	contact_shadow(unit, Vector2(.90,.92))
	for x in [-.21,.21]:
		for z in [-.20,.20]:
			cylinder(unit, Vector3(x,.23,z), .46, .027, .029, DARK)
		box(unit, Vector3(x,.61,-.23), Vector3(.042,.33,.05), DARK)
	var bounds := BoxShape3D.new()
	bounds.size = Vector3(.53,.9,.56)
	collider(unit, Vector3(0,.45,0), bounds)

func contact_shadow(parent: Node3D, size: Vector2) -> void:
	if contact_texture == null:
		var mask := Image.create(32, 32, false, Image.FORMAT_RGBA8)
		for y in range(32):
			for x in range(32):
				var distance := Vector2(x - 15.5, y - 15.5).length() / 15.5
				mask.set_pixel(x, y, Color(1, 1, 1, 1.0 - smoothstep(.12, 1.0, distance)))
		contact_texture = ImageTexture.create_from_image(mask)
	var shadow := PlaneMesh.new()
	shadow.size = size
	mesh_at(parent, shadow, Vector3(0,.022,0), Color(.18,.14,.10,.46), true, contact_texture).set_meta("train_shadow",true)

func add_student() -> void:
	walker = AnimatableBody3D.new()
	walker.set_meta("train_label","person")
	walker.sync_to_physics = false
	add_child(walker)
	walker.position = Vector3(.53,0,-.50)
	var bounds := CapsuleShape3D.new()
	bounds.radius = .24
	bounds.height = 1.75
	collider(walker, Vector3(0,.88,0), bounds)
	contact_shadow(walker, Vector2(.72,.83))
	var student := STUDENT.instantiate() as Node3D
	walker.add_child(student)
	student_animation = student.find_child("AnimationPlayer", true, false) as AnimationPlayer
	student_animation.get_animation("Walk").loop_mode = Animation.LOOP_LINEAR
	student_animation.play("Walk")

func pedestrian(pos: Vector3, shirt: Color, skin: Color) -> void:
	var body := StaticBody3D.new()
	body.set_meta("train_label","person")
	add_child(body)
	stationary_actors.append(body)
	body.position = pos
	body.rotation.y = .65
	var bounds := CapsuleShape3D.new()
	bounds.radius = .24
	bounds.height = 1.75
	collider(body, Vector3(0,.88,0), bounds)
	contact_shadow(body, Vector2(.78,.82))
	var trousers := Color("#35414b")
	rounded(body, Vector3(0,1.22,0), Vector3(.43,.56,.27), shirt)
	rounded(body, Vector3(0,1.43,-.11), Vector3(.31,.20,.20), shirt.darkened(.12))
	rounded(body, Vector3(0,1.25,-.17), Vector3(.35,.40,.21), Color("#424851"))
	for x in [-.135,.135]:
		var strap := rounded(body, Vector3(x,1.30,.119), Vector3(.045,.32,.041), Color("#424851"))
		strap.rotation.z = x * .6
	box(body, Vector3(0,1.16,.134), Vector3(.14,.037,.016), shirt.darkened(.16))
	rounded(body, Vector3(0,.93,0), Vector3(.31,.24,.23), trousers)
	cylinder(body, Vector3(0,1.51,0), .15,.058,.065,skin)
	rounded(body, Vector3(0,1.67,.024), Vector3(.235,.30,.228), skin)
	rounded(body, Vector3(0,1.745,-.005), Vector3(.241,.177,.225), Color("#312b29"))
	rounded(body, Vector3(0,1.655,.134), Vector3(.039,.053,.049), skin.lightened(.08))
	for side in [-1.0,1.0]:
		rounded(body, Vector3(side*.118,1.662,.012), Vector3(.056,.084,.046), skin)
		rounded(body, Vector3(side*.045,1.686,.128), Vector3(.027,.013,.015), DARK)
		var leg := Node3D.new()
		body.add_child(leg)
		leg.position = Vector3(side*.10,.94,0)
		cylinder(leg, Vector3(0,-.23,0), .46,.091,.072,trousers)
		var shin := Node3D.new()
		leg.add_child(shin)
		shin.position.y = -.45
		cylinder(shin, Vector3(0,-.20,0), .41,.071,.052,trousers)
		rounded(shin, Vector3(0,-.415,.052), Vector3(.145,.117,.25), Color("#30373e"))
		rounded(shin, Vector3(0,-.454,.058), Vector3(.15,.033,.261), Color("#e6dfcf"))
		var arm := Node3D.new()
		body.add_child(arm)
		arm.position = Vector3(side*.22,1.40,0)
		arm.rotation.z = side*.16
		rounded(arm, Vector3(0,-.105,0), Vector3(.151,.29,.158), shirt)
		rounded(arm, Vector3(0,-.33,.019), Vector3(.106,.29,.114), shirt.darkened(.06))
		rounded(arm, Vector3(0,-.485,.035), Vector3(.091,.114,.097), skin)
func _physics_process(delta: float) -> void:
	_update_actors(delta)
	if scene_kind=="road":
		signal_clock=fposmod(signal_clock+delta,TrafficController.SIGNAL_CYCLE)
		for signal_unit in signal_units:
			_set_signal(signal_unit,TrafficController.signal_state(signal_clock,float(signal_unit["offset"])))
	if scene_kind != "corridor" or not is_instance_valid(walker) or not is_instance_valid(student_animation):
		return
	walk_time += delta
	var phase := walk_time * .68
	walker.position.x = 1.03 - cos(phase) * .50
	walker.position.z = -.50 + sin(phase) * .92
	var tangent := Vector2(sin(phase) * .50, cos(phase) * .92)
	walker.rotation.y = atan2(tangent.x, tangent.y)
	student_animation.speed_scale = .74 + .28 * tangent.length()


func classroom() -> void:
	box(self, Vector3(0,-.12,-3), Vector3(12,.24,18), Color("#e0d9ca"), true)
	var tiles := PlaneMesh.new()
	tiles.size = Vector2(11.9,17.9)
	mesh_at(self,tiles,Vector3(0,.008,-3),Color.WHITE,false,FLOOR_TEXTURE)
	box(self, Vector3(0,3.7,-3), Vector3(12,.15,18), Color("#f5f2e9"))
	for x in [-6.0,6.0]:
		box(self, Vector3(x,1.8,-3), Vector3(.18,3.6,18), Color("#eae5d8"), true).set_meta("train_label","wall")
		box(self, Vector3(x-signf(x)*.11,.45,-3), Vector3(.04,.9,18), Color("#829b98"))
	for z in [-12.0,6.0]:
		box(self, Vector3(0,1.8,z), Vector3(12,3.6,.18), Color("#eae5d8"), true).set_meta("train_label","wall")
	box(self, Vector3(0,1.85,-11.82), Vector3(7,1.75,.12), Color("#2c5350")).set_meta("train_label","blackboard")
	box(self, Vector3(0,.94,-11.72), Vector3(7.2,.09,.19), WOOD)
	signboard(self, Vector3(0,2.90,-11.70), "COMPUTER SCIENCE CLASSROOM", DARK, .004)
	signboard(self, Vector3(0,1.85,-11.70), "ARTIFICIAL INTELLIGENCE", Color("#f4f3dc"), .004)
	for row in range(3):
		var z := -1.0 - row*2.7
		for x in [-3.2,3.2]:
			for dx in [-.70,.70]:
				desk(Vector3(x+dx,0,z))
				chair(Vector3(x+dx,0,z+.82), PI)
	for z in [-8.0,-3.0,2.0]:
		scene_window(Vector3(5.85,1.95,z), -PI/2)
		box(self, Vector3(0,3.53,z), Vector3(3.4,.08,.35), Color("#fff8e8"), false, true)
	desk(Vector3(-2.0,0,-9.4))
	pedestrian(Vector3(.9,0,-8.9), Color("#456caa"), Color("#ad795b"))
	planter(Vector3(-5.15,0,-10.6))
	chair(Vector3(1.3,0,1.25),.25)
	dustbin(Vector3(-4.8,0,2.5))

func desk(pos: Vector3) -> void:
	var unit := StaticBody3D.new()
	unit.set_meta("train_label","desk")
	add_child(unit)
	unit.position = pos
	box(unit, Vector3(0,.78,0), Vector3(1.18,.075,.75), OAK_FINISH, false, false, OAK_TEXTURE)
	for dx in [-.48,.48]:
		for dz in [-.27,.27]:
			box(unit, Vector3(dx,.38,dz), Vector3(.065,.76,.065), DARK)
	var bounds := BoxShape3D.new()
	bounds.size = Vector3(1.18,.82,.75)
	collider(unit, Vector3(0,.41,0), bounds)
	box(unit, Vector3(.21,.84,-.05), Vector3(.23,.035,.31), Color("#37639a")).set_meta("train_label","book")

func scene_window(pos: Vector3, yaw: float) -> void:
	var unit := Node3D.new()
	unit.set_meta("train_label","window")
	add_child(unit)
	unit.position = pos
	unit.rotation.y = yaw
	box(unit, Vector3.ZERO, Vector3(3.1,1.6,.08), TRIM)
	var quad := QuadMesh.new()
	quad.size = Vector2(2.94,1.44)
	mesh_at(unit, quad, Vector3(0,0,.06), Color.WHITE, true, COURTYARD_TEXTURE)
	for x in [-.75,0.0,.75]:
		box(unit, Vector3(x,0,.09), Vector3(.05,1.45,.04), TRIM)

# Actual recessed collision geometry, not decals on an intact floor.
func road_ground() -> void:
	var pits: Array[Dictionary] = [
		{"kind":"pothole","parts":[Rect2(-3.95,.15,.95,.35),Rect2(-4.15,.50,1.35,.65),Rect2(-3.85,1.15,.95,.35)],"depth":.28},
		{"kind":"open drain","parts":[Rect2(-6.25,-3.0,.75,2.5)],"depth":.48},
		{"kind":"open manhole","parts":[Rect2(1.20,-12.8,.50,.22),Rect2(.98,-12.58,.94,.22),Rect2(.87,-12.36,1.16,.46),Rect2(.98,-11.90,.94,.22),Rect2(1.20,-11.68,.50,.22)],"depth":.48}
	]
	var xs: Array[float]=[-12.0,-7.85,-4.55,-4.5,4.5,4.55,7.85,12.0]
	var zs: Array[float]=[-36.0,12.0]
	for pit in pits:
		var body:=StaticBody3D.new()
		body.set_meta("ground_hazard",pit["kind"])
		body.set_meta("train_label",pit["kind"])
		add_child(body)
		var first_part: Rect2=pit["parts"][0]
		var anchor:=first_part.get_center()
		body.position=Vector3(anchor.x,0,anchor.y)
		for item in pit["parts"]:
			var part: Rect2=item
			xs.append(part.position.x)
			xs.append(part.end.x)
			zs.append(part.position.y)
			zs.append(part.end.y)
			var center:=part.get_center()
			var depth:=float(pit["depth"])
			var pos:=Vector3(center.x-anchor.x,-depth-.08,center.y-anchor.y)
			var size:=Vector3(part.size.x,.16,part.size.y)
			var shape:=BoxShape3D.new()
			shape.size=size
			collider(body,pos,shape)
			box(body,pos,size,Color("#282529"))
	xs.sort()
	zs.sort()
	for zi in range(zs.size()-1):
		var z0:=zs[zi]
		var z1:=zs[zi+1]
		if z1-z0<.001:
			continue
		for xi in range(xs.size()-1):
			var x0:=xs[xi]
			var x1:=xs[xi+1]
			if x1-x0<.001:
				continue
			var center:=Vector2((x0+x1)*.5,(z0+z1)*.5)
			var recessed:=false
			for pit in pits:
				for item in pit["parts"]:
					var part: Rect2=item
					if part.has_point(center):
						recessed=true
			if recessed:
				continue
			var road_surface:=absf(center.x)<=4.5
			var sidewalk:=absf(center.x)>=4.55 and absf(center.x)<=7.85
			var color:=Color("#41474c") if road_surface else (Color("#d9d5cb") if sidewalk else Color("#757e74"))
			box(self,Vector3(center.x,-.15,center.y),Vector3(x1-x0,.30,z1-z0),color,true)

func road() -> void:
	road_ground()
	for x in [-6.2,6.2]:
		box(self, Vector3(signf(x)*4.55,.08,-12), Vector3(.22,.16,48), Color("#c9c5bb"))
	for z in range(-34,11,5):
		box(self, Vector3(0,.031,z), Vector3(.14,.014,2.6), Color("#f2d477"))
	zebra_crossing(Vector3(0,0,-4))
	# Stop bars just before each approach to the painted crosswalk.
	for z in [-2.45,-5.55]:
		box(self,Vector3(0,.038,z),Vector3(9.0,.018,.20),Color("#f4f3eb"))
	raised_feature(Vector3(-6.6,0,-10.5),4)
	raised_feature(Vector3(6.0,0,-10.5),1)
	for x in [-10.0,10.0]:
		for z in [-27.0,-13.0,1.0]:
			box(self, Vector3(x,3.0,z), Vector3(3.4,6,10), Color("#ded9ce"), true)
			for y in [1.5,3.7,5.1]:
				for dz in [-3.0,0.0,3.0]:
					box(self, Vector3(x-signf(x)*1.73,y,z+dz), Vector3(.07,.82,1.6), Color("#7296aa"))
			tree_at(Vector3(x-signf(x)*2.6,0,z+5.5))
	road_car(Vector3(3.48,0,-8.0), Color("#d6d9d8"))
	large_vehicle(Vector3(-2.0,0,-23.0),"truck",Color("#d6bd86"))
	large_vehicle(Vector3(2.4,0,-28.0),"bus",Color("#e4b83e"))
	two_wheeler(Vector3(-6.5,0,-7.0),false)
	two_wheeler(Vector3(5.7,0,1.0),true)
	dustbin(Vector3(-7.2,0,-5.0))
	street_pole(Vector3(-7.5,0,3.0))
	pedestrian(Vector3(-5.6,0,-2.4), Color("#c18048"), Color("#a8755a"))
	pedestrian(Vector3(5.6,0,-8.1), Color("#43679a"), Color("#79533f"))
	pedestrian(Vector3(-.8,0,-3.4), Color("#f0c166"), Color("#9e6e50"))
	for x in [-12.0,12.0]:
		box(self, Vector3(x,.45,-12), Vector3(.2,.9,48), Color("#a1b29d"), true)
	for z in [-36.0,12.0]:
		box(self, Vector3(0,.45,z), Vector3(24,.9,.2), Color("#a1b29d"), true)

func road_car(pos: Vector3, paint: Color, moving := false) -> PhysicsBody3D:
	var body: PhysicsBody3D
	if moving:
		var actor := AnimatableBody3D.new()
		actor.sync_to_physics = false
		body = actor
	else:
		body = StaticBody3D.new()
		stationary_actors.append(body)
	add_child(body)
	body.position = pos
	body.set_meta("train_label","car")
	box(body, Vector3(0,.59,0), Vector3(1.78,.65,3.9), paint)
	box(body, Vector3(0,1.04,.12), Vector3(1.58,.46,1.94), paint)
	box(body, Vector3(0,1.07,-.88), Vector3(1.39,.36,.055), Color("#526b7a"))
	box(body, Vector3(0,1.07,1.11), Vector3(1.39,.36,.055), Color("#526b7a"))
	for x in [-.79,.79]:
		box(body, Vector3(x,1.08,.12), Vector3(.035,.33,1.63), Color("#526b7a"))
		for z in [-1.23,1.23]:
			var wheel := cylinder(body, Vector3(x,.32,z), .24,.34,.34, DARK)
			wheel.rotation.z = PI/2
			var hub := cylinder(body, Vector3(x*1.15,.32,z), .045,.17,.17, Color("#b6c0c5"))
			hub.rotation.z = PI/2
		for z in [-1.97,1.97]:
			box(body, Vector3(x*.8,.65,z), Vector3(.38,.21,.055), Color("#fff0b5") if z>0 else Color("#b22527"), false, true)
	box(body, Vector3(0,.48,1.97), Vector3(.90,.24,.065), DARK)
	box(body, Vector3(0,.69,-1.99), Vector3(.44,.16,.045), Color("#e8e9df"))
	for x in [-.84,.84]:
		box(body, Vector3(x,.99,.24), Vector3(.055,.075,.50), paint.darkened(.25))
		box(body, Vector3(x*1.19,1.08,.85), Vector3(.18,.13,.24), DARK)
	var bounds := BoxShape3D.new()
	bounds.size = Vector3(1.86,1.4,4.0)
	collider(body, Vector3(0,.7,0), bounds)
	contact_shadow(body, Vector2(2.2,4.3))
	return body

# Markings use an isolated query layer; they are visible and ray-testable
# without blocking the player's or vehicles' movement.
func zebra_crossing(pos: Vector3) -> StaticBody3D:
	var unit:=StaticBody3D.new()
	unit.collision_layer=8
	unit.collision_mask=0
	unit.set_meta("nav_feature","zebra crossing")
	unit.set_meta("train_label","zebra crossing")
	unit.add_to_group("navigation_fixtures")
	add_child(unit)
	unit.position=pos
	var samples: Array[Vector3]=[]
	for x in range(-4,5):
		var center:=Vector3(x,.035,0)
		var size:=Vector3(.52,.015,2.4)
		box(unit,center,size,Color("#f4f3eb"))
		var bounds:=BoxShape3D.new()
		bounds.size=Vector3(.52,.035,2.4)
		collider(unit,center,bounds)
		for z in [-.8,0.0,.8]:
			samples.append(center+Vector3(0,0,z))
	unit.set_meta("nav_samples",samples)
	return unit

func raised_feature(pos: Vector3, count: int) -> StaticBody3D:
	var unit:=StaticBody3D.new()
	unit.set_meta("nav_feature","staircase" if count>1 else "step")
	unit.set_meta("train_label","staircase" if count>1 else "step")
	unit.add_to_group("navigation_fixtures")
	add_child(unit)
	unit.position=pos
	var samples: Array[Vector3]=[]
	for i in range(count):
		var rise:=.17*float(i+1)
		var depth:=.42 if count>1 else .65
		var center:=Vector3(0,rise*.5,-float(i)*depth)
		var size:=Vector3(1.2,rise,depth)
		box(unit,center,size,Color("#998e7d"))
		box(unit,Vector3(0,rise-.008,center.z+depth*.5-.045),Vector3(1.2,.016,.09),Color("#d7c9a5"))
		var bounds:=BoxShape3D.new()
		bounds.size=size
		collider(unit,center,bounds)
		for x in [-.38,0.0,.38]:
			samples.append(Vector3(x,rise-.015,center.z))
	unit.set_meta("nav_samples",samples)
	return unit

func traffic_signal(pos: Vector3, offset:=0.0) -> StaticBody3D:
	var unit:=StaticBody3D.new()
	unit.set_meta("train_label","traffic light")
	unit.set_meta("nav_feature","traffic signal")
	unit.set_meta("nav_samples",[Vector3(0,2.6,0)])
	unit.add_to_group("navigation_fixtures")
	add_child(unit)
	unit.position=pos
	var pole:=BoxShape3D.new()
	pole.size=Vector3(.13,2.7,.13)
	collider(unit,Vector3(0,1.35,0),pole)
	var head:=BoxShape3D.new()
	head.size=Vector3(.33,.79,.28)
	collider(unit,Vector3(0,2.6,0),head)
	box(unit,Vector3(0,1.35,0),pole.size,DARK)
	# Head is a separate training instance; its class follows the lit state.
	var head_node:=Node3D.new()
	unit.add_child(head_node)
	head_node.position=Vector3(0,2.6,0)
	head_node.set_meta("train_label","traffic signal red")
	box(head_node,Vector3.ZERO,head.size,DARK)
	var lamps: Array[MeshInstance3D]=[]
	for i in range(3):
		var lamp:=rounded(head_node,Vector3(0,.26-i*.25,.15),Vector3(.19,.19,.065),DARK)
		lamp.material_override=StandardMaterial3D.new()
		lamps.append(lamp)
	var entry: Dictionary={"unit":unit,"head":head_node,"lamps":lamps,"offset":offset,"state":""}
	signal_units.append(entry)
	_set_signal(entry,TrafficController.signal_state(signal_clock,offset))
	return unit

func _set_signal(entry: Dictionary, state: String) -> void:
	if entry["state"]==state:
		return
	entry["state"]=state
	entry["unit"].set_meta("signal_state",state)
	entry["head"].set_meta("train_label","traffic signal "+state)
	var active_colors: Array[Color]=[Color("#ff3f38"),Color("#ffcb37"),Color("#31f77d")]
	var names:=["red","yellow","green"]
	for i in range(3):
		var lamp: MeshInstance3D=entry["lamps"][i]
		var surface: StandardMaterial3D=lamp.material_override
		var lit: bool=names[i]==state
		surface.albedo_color=active_colors[i] if lit else active_colors[i].darkened(.8)
		surface.emission_enabled=lit
		surface.emission=active_colors[i]
		surface.emission_energy_multiplier=1.5

func tree_at(pos: Vector3) -> void:
	var trunk := StaticBody3D.new()
	trunk.set_meta("train_label","tree")
	add_child(trunk)
	trunk.position = pos
	cylinder(trunk,Vector3(0,1.05,0),2.1,.13,.22,Color("#76543c"))
	var bounds := CylinderShape3D.new()
	bounds.radius = .22
	bounds.height = 2.1
	collider(trunk,Vector3(0,1.05,0),bounds)
	for dx in [-.6,.6]:
		rounded(trunk,Vector3(dx,2.7,0),Vector3(1.8,2.2,1.9),Color("#5e884c"))
	rounded(trunk,Vector3(0,3.5,0),Vector3(1.9,1.6,1.9),Color("#719c56"))

func park() -> void:
	box(self,Vector3(0,-.15,-5),Vector3(22,.30,32),Color("#7fa36a"),true)
	box(self,Vector3(0,.015,-5),Vector3(3.6,.03,32),Color("#d5c9ad"))
	box(self,Vector3(0,.020,-6),Vector3(22,.04,2.6),Color("#d5c9ad"))
	for x in [-8.0,8.0]:
		for z in [-16.0,-9.0,0.0,7.0]:
			tree_at(Vector3(x,0,z))
	for x in [-3.5,3.5]:
		bench_at(Vector3(x,0,-3),0.0)
	planter(Vector3(2.7,0,1.0))
	pedestrian(Vector3(.8,0,-6.6),Color("#ad5c45"),Color("#a77a58"))
	chair(Vector3(-1.2,0,-1.2),.15)
	dustbin(Vector3(2.7,0,2.6))
	street_pole(Vector3(-2.5,0,-9.5))
	rail_segment(Vector3(4.0,0,-7.5))
	raised_feature(Vector3(-1.0,0,-9.5),4)
	raised_feature(Vector3(1.0,0,-2.2),1)
	for x in [-11.0,11.0]:
		box(self,Vector3(x,.35,-5),Vector3(.18,.7,32),Color("#788d64"),true)
	for z in [-21.0,11.0]:
		box(self,Vector3(0,.35,z),Vector3(22,.7,.18),Color("#788d64"),true)

# Moving bodies are created AFTER static mesh batching: their render meshes and
# collision shapes stay together, and are never baked into stationary scenery.
func _add_scene_motion() -> void:
	match scene_kind:
		"classroom":
			add_walking_actor(Vector3(.65,0,-1.4), Vector3(.65,0,-7.4), 1.05, .25)
			add_walking_actor(Vector3(-.65,0,-7.8), Vector3(-.65,0,-2.4), .78, .68)
		"road":
			# Keep stateful lamps out of static mesh batching.
			traffic_signal(Vector3(-4.9,0,-5.9),0.0)
			traffic_signal(Vector3(4.9,0,-2.3),8.0).rotation.y=PI
			add_walking_actor(Vector3(-6.25,0,1.8), Vector3(-6.25,0,-15.0), 1.25, .15)
			add_walking_actor(Vector3(5.5,0,-4.0), Vector3(-3.8,0,-4.0), 1.0, .25)
			add_moving_car(Vector3(-2.15,0,8.0), Vector3(-2.15,0,-32.0), Color("#c74a38"), 5.5, .10)
			add_moving_car(Vector3(1.1,0,-30.0), Vector3(1.1,0,8.0), Color("#4076a8"), 4.6, .45)
		"park":
			add_walking_actor(Vector3(.5,0,1.0), Vector3(.5,0,-15.5), 1.1, .16)
			add_walking_actor(Vector3(-7.0,0,-6.0), Vector3(7.0,0,-6.0), .95, .25)

func add_walking_actor(start: Vector3, end: Vector3, speed_mps: float, phase: float) -> void:
	var body := AnimatableBody3D.new()
	body.set_meta("train_label","person")
	body.sync_to_physics = false
	add_child(body)
	body.position = start
	var bounds := CapsuleShape3D.new()
	bounds.radius = .24
	bounds.height = 1.75
	collider(body, Vector3(0,.88,0), bounds)
	contact_shadow(body, Vector2(.72,.83))
	var model := STUDENT.instantiate() as Node3D
	body.add_child(model)
	var animation := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	if animation != null and animation.has_animation("Walk"):
		animation.get_animation("Walk").loop_mode = Animation.LOOP_LINEAR
		animation.play("Walk")
		animation.speed_scale = speed_mps / 1.1
	moving_actors.append({"body":body,"start":start,"end":end,"speed":speed_mps,"phase":phase,"kind":"person"})
	_place_actor(moving_actors.back(), 0.0)

func add_moving_car(start: Vector3, end: Vector3, paint: Color, speed_mps: float, phase: float) -> void:
	var body := road_car(start, paint, true)
	moving_actors.append({"body":body,"start":start,"end":end,"speed":speed_mps,"phase":phase,"kind":"car","signal_controlled":scene_kind=="road","actual_speed":speed_mps,"traffic_clock":signal_clock})
	_place_actor(moving_actors.back(), 0.0)

func _place_actor(actor: Dictionary, delta: float) -> void:
	var body := actor["body"] as Node3D
	var start: Vector3 = actor["start"]
	var end: Vector3 = actor["end"]
	var length := start.distance_to(end)
	if bool(actor.get("signal_controlled",false)):
		# Integrate small steps, also when tools advance the scene manually.
		var remaining:=delta
		while remaining>.00001:
			var dt:=minf(remaining,.05)
			TrafficController.advance_road_actor(actor,dt)
			remaining-=dt
	else:
		actor["phase"]=fposmod(float(actor["phase"])+delta*float(actor["speed"])/maxf(length,.01),2.0)
	var phase: float=actor["phase"]
	var forward := phase < 1.0
	var t := phase if forward else 2.0-phase
	var target := start.lerp(end,t)
	var direction := (end-start) if forward else (start-end)
	body.position = target
	var heading := atan2(direction.x,direction.z)
	body.rotation.y = heading if delta == 0.0 else lerp_angle(body.rotation.y,heading,clampf(delta*7.0,0.0,1.0))

func _update_actors(delta: float) -> void:
	for actor in moving_actors:
		if bool(actor.get("signal_controlled",false)):
			actor["traffic_clock"]=signal_clock
		_place_actor(actor,delta)

func motion_snapshot() -> Dictionary:
	var moving: Array = []
	var fixed: Array = []
	if scene_kind == "corridor" and is_instance_valid(walker):
		moving.append({"kind":"person","position":[walker.position.x,walker.position.z]})
	for actor in moving_actors:
		var body := actor["body"] as Node3D
		moving.append({"kind":actor["kind"],"position":[body.position.x,body.position.z]})
	for body in stationary_actors:
		if is_instance_valid(body):
			fixed.append([body.position.x,body.position.z])
	return {"moving":moving,"stationary":fixed}

func dustbin(pos: Vector3) -> void:
	var unit := StaticBody3D.new()
	unit.set_meta("train_label","dustbin")
	add_child(unit)
	unit.position = pos
	cylinder(unit,Vector3(0,.38,0),.76,.28,.23,Color("#357a59"))
	cylinder(unit,Vector3(0,.77,0),.12,.30,.30,DARK)
	cylinder(unit,Vector3(0,.84,0),.02,.18,.18,Color("#171b1b"))
	for x in [-.15,.15]:
		box(unit,Vector3(x,.77,.26),Vector3(.10,.065,.05),Color("#9ea9a0"))
	var shape := CylinderShape3D.new()
	shape.radius=.30
	shape.height=.84
	collider(unit,Vector3(0,.42,0),shape)

func bench_at(pos: Vector3,yaw: float) -> void:
	var unit := StaticBody3D.new()
	unit.set_meta("train_label","bench")
	add_child(unit)
	unit.position=pos
	unit.rotation.y=yaw
	box(unit,Vector3(0,.47,0),Vector3(1.7,.10,.55),WOOD)
	for y in [.64,.76,.88]:
		box(unit,Vector3(0,y,-.25),Vector3(1.7,.09,.08),OAK_FINISH,false,false,OAK_TEXTURE)
	for dx in [-.65,.65]:
		box(unit,Vector3(dx,.23,0),Vector3(.09,.46,.46),DARK)
		box(unit,Vector3(dx,.68,-.25),Vector3(.055,.48,.06),DARK)
	var shape:=BoxShape3D.new()
	shape.size=Vector3(1.7,.95,.55)
	collider(unit,Vector3(0,.475,0),shape)

func street_pole(pos: Vector3) -> void:
	var unit:=StaticBody3D.new()
	unit.set_meta("train_label","pole")
	add_child(unit)
	unit.position=pos
	cylinder(unit,Vector3(0,1.8,0),3.6,.055,.09,DARK)
	box(unit,Vector3(.35,3.58,0),Vector3(.8,.12,.23),DARK)
	box(unit,Vector3(.58,3.49,0),Vector3(.3,.06,.18),Color("#fff4ce"),false,true)
	var shape:=CylinderShape3D.new()
	shape.radius=.1
	shape.height=3.6
	collider(unit,Vector3(0,1.8,0),shape)

func rail_segment(pos: Vector3) -> void:
	var unit:=StaticBody3D.new()
	unit.set_meta("train_label","railing")
	add_child(unit)
	unit.position=pos
	for x in [-1.5,-.75,0.0,.75,1.5]:
		box(unit,Vector3(x,.55,0),Vector3(.065,1.1,.065),DARK)
	for y in [.3,1.05]:
		box(unit,Vector3(0,y,0),Vector3(3.1,.065,.065),DARK)
	var shape:=BoxShape3D.new()
	shape.size=Vector3(3.1,1.1,.10)
	collider(unit,Vector3(0,.55,0),shape)

func large_vehicle(pos: Vector3,kind: String,paint: Color) -> void:
	var unit:=StaticBody3D.new()
	unit.set_meta("train_label",kind)
	add_child(unit)
	unit.position=pos
	stationary_actors.append(unit)
	var is_bus:=kind=="bus"
	var length:=8.2 if is_bus else 6.7
	box(unit,Vector3(0,1.2,0),Vector3(2.35,1.3,length),paint)
	if is_bus:
		box(unit,Vector3(0,2.25,0),Vector3(2.35,1.25,length),paint)
		for side in [-1.0,1.0]:
			for z in [-2.7,-1.4,0.0,1.4,2.7]:
				box(unit,Vector3(side*1.18,2.23,z),Vector3(.05,.82,1.1),Color("#506d7d"))
	else:
		box(unit,Vector3(0,2.0,-1.05),Vector3(2.35,2.1,4.25),Color("#d2d4d2"))
		box(unit,Vector3(0,2.05,2.15),Vector3(2.35,1.45,1.8),paint)
	box(unit,Vector3(0,2.2,length*.5),Vector3(2.05,.78,.06),Color("#526b7a"))
	box(unit,Vector3(0,.75,length*.5),Vector3(1.4,.35,.10),DARK)
	for side in [-1.0,1.0]:
		for z in [-length*.34,length*.31]:
			var tire:=cylinder(unit,Vector3(side*1.08,.48,z),.34,.48,.48,DARK)
			tire.rotation.z=PI/2
			var hub:=cylinder(unit,Vector3(side*1.27,.48,z),.06,.22,.22,Color("#bac4c9"))
			hub.rotation.z=PI/2
		box(unit,Vector3(side*.83,1.13,length*.5),Vector3(.36,.23,.06),Color("#fff4d1"),false,true)
	var shape:=BoxShape3D.new()
	shape.size=Vector3(2.6,3.0,length)
	collider(unit,Vector3(0,1.5,0),shape)

func two_wheeler(pos: Vector3,motorized: bool) -> void:
	var unit:=StaticBody3D.new()
	unit.set_meta("train_label","motorcycle" if motorized else "bicycle")
	add_child(unit)
	unit.position=pos
	var radius:=.30 if motorized else .35
	for z in [-.72,.72]:
		var tire:=cylinder(unit,Vector3(0,radius,z),.15 if motorized else .065,radius,radius,DARK)
		tire.rotation.z=PI/2
		var hub:=cylinder(unit,Vector3(0,radius,z),.16,.09,.09,Color("#c0c5c8"))
		hub.rotation.z=PI/2
		for i in range(8):
			var spoke:=box(unit,Vector3(0,radius,z),Vector3(.035,radius*1.7,.022),Color("#a4aeb3"))
			spoke.rotation.x=float(i)*PI/8
	for z in [-.45,.45]:
		var frame:=box(unit,Vector3(0,.62,z),Vector3(.08,.72,.08),Color("#b74432"))
		frame.rotation.x= .62 if z>0 else -.62
	box(unit,Vector3(0,.72,0),Vector3(.09,.09,.85),Color("#b74432"))
	box(unit,Vector3(0,.96,-.25),Vector3(.24,.10,.34),DARK)
	box(unit,Vector3(0,1.12,.62),Vector3(.58,.06,.06),DARK)
	if motorized:
		rounded(unit,Vector3(0,.74,.23),Vector3(.38,.40,.56),Color("#b74432"))
		box(unit,Vector3(0,.46,0),Vector3(.4,.4,.48),Color("#555e62"))
		rounded(unit,Vector3(0,.95,.77),Vector3(.24,.22,.20),Color("#f4efcf"))
	var shape:=BoxShape3D.new()
	shape.size=Vector3(.55,1.2,2.1)
	collider(unit,Vector3(0,.6,0),shape)

