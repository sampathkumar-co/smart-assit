extends Node3D
## Procedural campus assets. All detector input is captured by the player camera.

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
		box(self, Vector3(x,1.65,-4), Vector3(.18,3.3,22), WALL, true)
		box(self, Vector3(x-signf(x)*.10,.47,-4), Vector3(.04,.92,22), Color("#77908b"))
		box(self, Vector3(x-signf(x)*.13,.09,-4), Vector3(.055,.18,22), TRIM)
	for z in [-15.0,7.0]:
		box(self, Vector3(0,1.65,z), Vector3(7.2,3.3,.18), WALL, true)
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
	batch_static_meshes()
	add_student()
	pedestrian(Vector3(-1.17,0,-8.7), Color("#a25742"), Color("#7b4b39"))

func batch_static_meshes() -> void:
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
	box(self, Vector3(2.73,.46,-3.6), Vector3(.51,.09,1.76), OAK_FINISH, true, false, OAK_TEXTURE)
	box(self, Vector3(2.94,.75,-3.6), Vector3(.07,.36,1.76), WOOD, true)
	for height in [.64,.76,.88]:
		box(self, Vector3(2.895,height,-3.6), Vector3(.034,.09,1.82), OAK_FINISH, false, false, OAK_TEXTURE)
	for z in [-4.26,-2.94]:
		box(self, Vector3(2.73,.22,z), Vector3(.42,.44,.095), DARK, true)
	var bin := StaticBody3D.new()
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
	mesh_at(parent, shadow, Vector3(0,.022,0), Color(.18,.14,.10,.46), true, contact_texture)

func add_student() -> void:
	walker = AnimatableBody3D.new()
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
	add_child(body)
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
	walk_time += delta
	var phase := walk_time * .68
	walker.position.x = 1.03 - cos(phase) * .50
	walker.position.z = -.50 + sin(phase) * .92
	var tangent := Vector2(sin(phase) * .50, cos(phase) * .92)
	walker.rotation.y = atan2(tangent.x, tangent.y)
	student_animation.speed_scale = .74 + .28 * tangent.length()
