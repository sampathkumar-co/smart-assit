extends SceneTree
# Training-only instance masks. The runtime inference worker never reads these.
const Campus=preload("res://campus.gd")
const PALETTE=[32,80,128,176,224]
var rng:=RandomNumberGenerator.new()
var world: Node3D
var camera: Camera3D
var viewport: SubViewport
var roots: Array[Node3D]=[]
var mesh_records: Array[Dictionary]=[]
var label_records: Array[Dictionary]=[]
var texts: Array[Label3D]=[]
var manifest: Array=[]
var out: String
var per_split:=120
var classes: Array
func _initialize() -> void:
	call_deferred("_run")

func color_for(i: int) -> Color:
	return Color8(PALETTE[i%5],PALETTE[(i/5)%5],PALETTE[(i/25)%5])

func tag_for(node: Node) -> Node3D:
	var current:=node
	while current!=null and current!=world:
		if current.has_meta("train_label"):
			return current as Node3D
		current=current.get_parent()
	return null

func _make_world(kind: String) -> void:
	if is_instance_valid(world):
		world.free()
	world=Campus.new()
	world.set("scene_kind",kind)
	world.set("training_mode",true)
	viewport.add_child(world)
	world.set_physics_process(false)
	roots.clear()
	mesh_records.clear()
	label_records.clear()
	texts.clear()
	for node in world.find_children("*","MeshInstance3D",true,false):
		var mesh:=node as MeshInstance3D
		var owner_node:=tag_for(mesh)
		var idx: int=-1
		if owner_node!=null and not mesh.has_meta("train_shadow"):
			idx=roots.find(owner_node)
			if idx<0:
				idx=roots.size()
				roots.append(owner_node)
				var col:=color_for(idx)
				label_records.append({"class":classes.find(str(owner_node.get_meta("train_label"))),"rgb":[roundi(col.r*255),roundi(col.g*255),roundi(col.b*255)]})
		var mask:=StandardMaterial3D.new()
		mask.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
		mask.albedo_color=Color.BLACK if idx<0 else color_for(idx)
		mesh_records.append({"mesh":mesh,"material":mesh.material_override,"mask":mask,"shadow":mesh.has_meta("train_shadow")})
	for node in world.find_children("*","Label3D",true,false):
		texts.append(node as Label3D)

func _mask_mode(enabled: bool) -> void:
	for rec in mesh_records:
		var mesh: MeshInstance3D=rec["mesh"]
		mesh.material_override=rec["mask"] if enabled else rec["material"]
		if rec["shadow"]:
			mesh.visible=not enabled
	for node in texts:
		node.visible=not enabled
	var env:=world.get_child(0) as WorldEnvironment
	env.environment.background_color=Color.BLACK if enabled else Color("#a8c9e4")

func _render() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return viewport.get_texture().get_image()

func _run() -> void:
	var args:=OS.get_cmdline_user_args()
	out=ProjectSettings.globalize_path(args[0] if args.size()>0 else "res://training-data")
	if args.size()>1:
		per_split=int(args[1])
	classes=JSON.parse_string(FileAccess.get_file_as_string("res://scripts/campus_classes.json"))
	DirAccess.make_dir_recursive_absolute(out)
	viewport=SubViewport.new()
	viewport.size=Vector2i(640,480)
	viewport.own_world_3d=true
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	root.add_child(viewport)
	camera=Camera3D.new()
	camera.fov=65.0
	camera.far=70
	viewport.add_child(camera)
	camera.current=true
	var kinds:=["corridor","classroom","road","park"]
	var splits:=["train","val","test"]
	for split_index in range(3):
		var split: String=splits[split_index]
		rng.seed=72311+split_index*100003
		var count:=per_split if split_index==0 else maxi(24,per_split/4)
		for kind in kinds:
			_make_world(kind)
			var env:=world.get_child(0) as WorldEnvironment
			var sun:=world.get_child(1) as DirectionalLight3D
			for i in range(ceili(float(count)/4)):
				var target:=roots[i%roots.size()]
				var label_name:=str(target.get_meta("train_label"))
				var center:=target.global_position
				var height:=1.0
				if label_name in ["car","truck","bus","wall","blackboard","window","tree","pole","traffic light"]:
					height=1.5
				if target is MeshInstance3D:
					center=target.global_position
				else:
					center.y+=height
				var angle:=rng.randf_range(-PI,PI)
				var distance:=rng.randf_range(2.2,9.0) if kind=="road" or kind=="park" else rng.randf_range(1.6,5.5)
				if label_name in ["truck","bus"]:
					distance=rng.randf_range(6.0,12.0)
				var pos:=Vector3(center.x+sin(angle)*distance,rng.randf_range(1.25,1.9),center.z+cos(angle)*distance)
				if kind=="corridor":
					pos.x=clampf(pos.x,-2.9,2.9)
					pos.z=clampf(pos.z,-14.0,6.0)
				elif kind=="classroom":
					pos.x=clampf(pos.x,-5.3,5.3)
					pos.z=clampf(pos.z,-11.0,5.0)
				elif kind=="road":
					pos.x=clampf(pos.x,-7.2,7.2)
					pos.z=clampf(pos.z,-34.0,10.0)
				else:
					pos.x=clampf(pos.x,-10.0,10.0)
					pos.z=clampf(pos.z,-20.0,10.0)
				if pos.distance_to(center)<.4:
					pos.z+=1.0
				camera.position=pos
				camera.look_at(center+Vector3(rng.randf_range(-.35,.35),rng.randf_range(-.25,.25),0))
				camera.fov=rng.randf_range(55.0,78.0)
				sun.rotation_degrees=Vector3(rng.randf_range(-68,-25),rng.randf_range(-90,90),0)
				sun.light_energy=rng.randf_range(.55,1.05)
				env.environment.ambient_light_energy=rng.randf_range(.55,.95)
				var stem:=split+"-"+kind+"-%04d"%i
				_mask_mode(false)
				var rgb:=await _render()
				rgb.save_png(out.path_join(stem+".png"))
				_mask_mode(true)
				var mask:=await _render()
				mask.save_png(out.path_join(stem+"-mask.png"))
				manifest.append({"stem":stem,"split":split,"scene":kind,"labels":label_records.duplicate(true)})
				_mask_mode(false)
				if i%20==0:
					print("Training render ",stem)
	var file:=FileAccess.open(out.path_join("manifest.json"),FileAccess.WRITE)
	file.store_string(JSON.stringify(manifest))
	file.close()
	print("Rendered ",manifest.size()," labeled RGB/mask pairs")
	quit()
