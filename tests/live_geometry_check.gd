extends SceneTree
const Depth=preload("res://simulator_depth.gd")
const Policy=preload("res://alert_policy.gd")
var player: CharacterBody3D
var bin_body: StaticBody3D
var person_body: StaticBody3D
func _initialize() -> void:
	call_deferred("_run")
func _box(pos: Vector3,size: Vector3) -> StaticBody3D:
	var body:=StaticBody3D.new()
	root.add_child(body)
	body.position=pos
	var node:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=size
	node.shape=shape
	body.add_child(node)
	return body
func _run() -> void:
	player=CharacterBody3D.new()
	root.add_child(player)
	bin_body=_box(Vector3(1.35,.35,-2.25),Vector3(.5,.7,.5))
	person_body=_box(Vector3(0,.9,-4.8),Vector3(.5,1.8,.5))
	await physics_frame
	await physics_frame
	var tracks: Dictionary={bin_body.get_rid().get_id():{"label":"dustbin","score":.7,"seen":1000},person_body.get_rid().get_id():{"label":"person","score":.95,"seen":1000}}
	var live:=Depth.current_candidates({},Depth.body_hits(player),tracks,1000)
	var chosen:=Policy.choose(live,{}, {},1000)
	if chosen.get("label")!="dustbin" or chosen.get("direction")!="right":
		push_error("Actual geometry did not prioritize nearby right dustbin: "+str(live))
		quit(1)
		return
	if absf(float(chosen.get("distance_m",0))-2.3)>.2 or not Policy.should_interrupt(chosen,{"key":str(person_body.get_rid().get_id()),"label":"person","direction":"ahead"},4.5,650,{}):
		push_error("2.3 m geometry or interruption regression: "+str(chosen))
		quit(1)
		return
	player.position.z=-3.3
	await physics_frame
	await physics_frame
	live=Depth.current_candidates({},Depth.body_hits(player),tracks,1200)
	for d in live:
		if d["label"]=="dustbin":
			push_error("Passed dustbin remained in forward range")
			quit(1)
			return
	print("Actual physics geometry: nearby right dustbin prioritized; passed dustbin removed")
	quit(0)
