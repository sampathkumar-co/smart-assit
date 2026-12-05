extends RefCounted
const SIDE_YAW:=75.0
const SIDE_FOV:=90.0
const SIZE:=Vector2i(512,288)
# Each side viewport shares the real simulated world, not a duplicate scene.
static func make_side(parent: Node, world: World3D, side: int) -> Dictionary:
	var viewport:=SubViewport.new()
	viewport.size=SIZE
	viewport.own_world_3d=false
	viewport.world_3d=world
	viewport.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	parent.add_child(viewport)
	var cam:=Camera3D.new()
	cam.keep_aspect=Camera3D.KEEP_WIDTH
	cam.fov=SIDE_FOV
	cam.near=.12
	cam.far=65
	viewport.add_child(cam)
	cam.current=true
	return {"view":viewport,"camera":cam,"side":side}

static func sync_side(entry: Dictionary, head: Transform3D) -> void:
	var cam: Camera3D=entry["camera"]
	var side:=int(entry["side"])
	# Positive yaw looks left; negative yaw looks right.
	cam.global_transform=Transform3D(head.basis*Basis(Vector3.UP,deg_to_rad(SIDE_YAW*side)),head.origin)

static func sector(sequence: int) -> int:
	# Alternating three real RGB captures, not one distorted fisheye image.
	return [0,1,-1][posmod(sequence,3)]
