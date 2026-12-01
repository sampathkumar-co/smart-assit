extends Node3D
## Procedural campus assets. All detector input is captured by the player camera.

const WALL := Color("#e5ddce")
const TRIM := Color("#344c54")
const WOOD := Color("#956446")
const DARK := Color("#26343a")
const TILE := Color("#a3aaa4")
var materials: Dictionary = {}
var walker: AnimatableBody3D
var limbs: Array[Node3D] = []
var walk_time := 0.0

func _ready() -> void:
	var environment := WorldEnvironment.new()
	environment.environment = Environment.new()
	environment.environment.background_mode = Environment.BG_COLOR
	environment.environment.background_color = Color("#859caf")
	environment.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.environment.ambient_light_color = Color("#e2effa")
	environment.environment.ambient_light_energy = .64
	add_child(environment)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -38, 0)
	sun.light_color = Color("#fff2dd")
	sun.light_energy = .83
	add_child(sun)

	box(self, Vector3(0,-.12,-4), Vector3(7.2,.24,22), TILE, true)
	box(self, Vector3(0,3.34,-4), Vector3(7.2,.2,22), Color("#d6dacf"))
	for x in [-3.6,3.6]:
		box(self, Vector3(x,1.65,-4), Vector3(.18,3.3,22), WALL, true)
		box(self, Vector3(x-signf(x)*.10,.47,-4), Vector3(.04,.92,22), Color("#77908b"))
		box(self, Vector3(x-signf(x)*.13,.09,-4), Vector3(.055,.18,22), TRIM)
	for z in [-15.0,7.0]:
		box(self, Vector3(0,1.65,z), Vector3(7.2,3.3,.18), WALL, true)
	for i in range(-14, 8):
		box(self, Vector3(0,.007,i), Vector3(7.0,.012,.017), Color("#7e8884"))
	for i in range(-3,4):
		box(self, Vector3(i,.008,-4), Vector3(.014,.013,21.9), Color("#7e8884"))
	for x in [-3.15,3.15]:
		box(self, Vector3(x,.010,-4), Vector3(.28,.014,21.8), Color("#657974"))
	for i in range(4):
		var z := 2.3-float(i)*4.4
		door(z, "A%02d" % (101+i), ["DESIGN STUDIO", "COMPUTER LAB", "LECTURE ROOM", "PROJECT LAB"][i])
		window_unit(z)
		box(self, Vector3(0,3.20,z), Vector3(7.02,.18,.20), TRIM)
		box(self, Vector3(0,3.12,z+.55), Vector3(.28,.06,1.05), Color("#f9f5df"), false, true)
	for z in [1.4,-7.4]:
		box(self, Vector3(3.29,1.65,z), Vector3(.55,3.3,.42), Color("#c8c4b5"), true)
		box(self, Vector3(3.25,.16,z), Vector3(.63,.32,.49), TRIM)
	box(self, Vector3(0,2.61,-14.86), Vector3(4.7,.59,.08), TRIM)
	signboard(self, Vector3(0,2.61,-14.80), "SCHOOL OF ENGINEERING", Color("#f5f1df"), .005)
	signboard(self, Vector3(0,2.13,-14.86), "NORTH WING   /   LEVEL 01", DARK, .004)
	furniture()
	batch_static_meshes()
	pedestrian(Vector3(.72,0,-1.15), Color("#315c86"), Color("#ad7659"), true)
	pedestrian(Vector3(-1.17,0,-8.7), Color("#a25742"), Color("#7b4b39"), false)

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

func material(color: Color, glow: bool) -> StandardMaterial3D:
	var key := Vector2i(color.to_rgba32(), int(glow))
	if not materials.has(key):
		var surface := StandardMaterial3D.new()
		surface.albedo_color = color
		surface.roughness = .8
		if glow:
			surface.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		materials[key] = surface
	return materials[key]

func mesh_at(parent: Node3D, mesh: PrimitiveMesh, pos: Vector3, color: Color, glow := false) -> MeshInstance3D:
	mesh.material = material(color, glow)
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

func box(parent: Node3D, pos: Vector3, size: Vector3, color: Color, solid := false, glow := false) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	if solid:
		var body := StaticBody3D.new()
		parent.add_child(body)
		body.position = pos
		var bounds := BoxShape3D.new()
		bounds.size = size
		collider(body, Vector3.ZERO, bounds)
		return mesh_at(body, mesh, Vector3.ZERO, color, glow)
	return mesh_at(parent, mesh, pos, color, glow)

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
	box(unit, Vector3(0,1.08,.09), Vector3(1.26,2.15,.065), WOOD)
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
	box(unit, Vector3(0,0,.06), Vector3(2.77,1.3,.035), Color("#9bc4d1"), false, true)
	box(unit, Vector3(0,-.36,.08), Vector3(2.77,.58,.015), Color("#729d8b"), false, true)
	box(unit, Vector3(0,-.08,.09), Vector3(2.77,.07,.035), TRIM)
	for x in [-.9,0.0,.9]:
		box(unit, Vector3(x,0,.09), Vector3(.055,1.31,.039), TRIM)
	box(unit, Vector3(0,-.76,.09), Vector3(3.07,.09,.28), Color("#d5ccb9"))

func furniture() -> void:
	chair(Vector3(-1.32,0,.79), -.21)
	chair(Vector3(-2.45,0,-5.5), .6)
	box(self, Vector3(-2.55,.76,-6.75), Vector3(1.47,.085,.75), WOOD, true)
	for x in [-3.19,-1.91]:
		for z in [-7.02,-6.48]:
			box(self, Vector3(x,.36,z), Vector3(.075,.72,.075), DARK, true)
	box(self, Vector3(2.73,.46,-3.6), Vector3(.51,.09,1.76), WOOD, true)
	box(self, Vector3(2.94,.75,-3.6), Vector3(.07,.36,1.76), WOOD, true)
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
	box(unit, Vector3(0,.46,0), Vector3(.54,.075,.55), Color("#a86a43"))
	var back := box(unit, Vector3(0,.77,-.24), Vector3(.53,.36,.065), Color("#b57950"))
	back.rotation.x = -.11
	for x in [-.21,.21]:
		for z in [-.20,.20]:
			cylinder(unit, Vector3(x,.23,z), .46, .027, .029, DARK)
		box(unit, Vector3(x,.61,-.23), Vector3(.042,.33,.05), DARK)
	var bounds := BoxShape3D.new()
	bounds.size = Vector3(.53,.9,.56)
	collider(unit, Vector3(0,.45,0), bounds)

func pedestrian(pos: Vector3, shirt: Color, skin: Color, moves: bool) -> void:
	var body := AnimatableBody3D.new()
	body.sync_to_physics = false
	add_child(body)
	body.position = pos
	body.rotation.y = -.12 if moves else .65
	var bounds := CapsuleShape3D.new()
	bounds.radius = .24
	bounds.height = 1.75
	collider(body, Vector3(0,.88,0), bounds)
	var trousers := Color("#35414b")
	rounded(body, Vector3(0,1.22,0), Vector3(.45,.58,.27), shirt)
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
		cylinder(leg, Vector3(0,-.64,0), .41,.071,.052,trousers)
		rounded(leg, Vector3(0,-.875,.044), Vector3(.15,.132,.26), Color("#f3eee2"))
		var arm := Node3D.new()
		body.add_child(arm)
		arm.position = Vector3(side*.22,1.40,0)
		arm.rotation.z = side*.16
		rounded(arm, Vector3(0,-.095,0), Vector3(.16,.27,.169), shirt)
		rounded(arm, Vector3(0,-.325,.013), Vector3(.105,.33,.115), skin)
		rounded(arm, Vector3(0,-.478,.025), Vector3(.105,.14,.11), skin)
		if moves:
			limbs.append(leg)
			limbs.append(arm)
	if moves:
		walker = body

func _physics_process(delta: float) -> void:
	walk_time += delta
	walker.position.x = .73 + sin(walk_time*.67)*.43
	walker.position.z = -.95 + sin(walk_time*.52)*.29
	walker.rotation.y = cos(walk_time*.85)*.42
	var stride := sin(walk_time*5.5)*.27
	for i in range(limbs.size()):
		limbs[i].rotation.x = stride * (1 if i == 0 or i == 3 else -1)
