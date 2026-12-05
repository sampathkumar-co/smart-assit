extends SceneTree
const Depth=preload("res://simulator_depth.gd")
const Surround=preload("res://surround_vision.gd")
const Traffic=preload("res://traffic_motion.gd")
const Policy=preload("res://alert_policy.gd")
func _initialize() -> void:
	call_deferred("_run")
func make_box(at: Vector3) -> StaticBody3D:
	var body:=StaticBody3D.new()
	root.add_child(body)
	body.position=at
	var collision:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=Vector3(1.5,1.4,2.5)
	collision.shape=shape
	body.add_child(collision)
	return body
func _run() -> void:
	var player:=CharacterBody3D.new()
	root.add_child(player)
	var left:=make_box(Vector3(-9,.7,0))
	var right:=make_box(Vector3(9,.7,0))
	var left_view:=Surround.make_side(root,root.find_world_3d(),1)
	var right_view:=Surround.make_side(root,root.find_world_3d(),-1)
	var head:=Transform3D(Basis.IDENTITY,Vector3(0,1.62,0))
	Surround.sync_side(left_view,head)
	Surround.sync_side(right_view,head)
	var left_cam: Camera3D=left_view["camera"]
	var right_cam: Camera3D=right_view["camera"]
	if left_cam.get_world_3d()!=root.find_world_3d() or right_cam.get_world_3d()!=root.find_world_3d():
		push_error("Side cameras not sharing world")
		quit(1)
		return
	if (-left_cam.global_transform.basis.z).x>-.9 or (-right_cam.global_transform.basis.z).x<.9:
		push_error("Side camera orientation incorrect")
		quit(1)
		return
	if [Surround.sector(0),Surround.sector(1),Surround.sector(2)]!=[0,1,-1]:
		push_error("Missing sector")
		quit(1)
		return
	await physics_frame
	await physics_frame
	var lid:=left.get_rid().get_id()
	var rid:=right.get_rid().get_id()
	var tracks: Dictionary={lid:{"label":"car","score":.9,"seen":1000},rid:{"label":"car","score":.9,"seen":1000}}
	var memory: Dictionary={}
	var live: Array=[]
	for i in range(5):
		right.position.x=9.0-float(i)*.5
		await physics_frame
		await physics_frame
		var now:=1000+i*100
		for key in tracks:
			tracks[key]["last_live"]=now
		live=Traffic.update(Depth.current_candidates({},Depth.body_hits(player,true,true),tracks,now,{},true),memory,now,0.0,true)
	var left_found:=false
	var right_found:=false
	for d in live:
		if d["key"]==str(lid):
			left_found=d["direction"]=="left" and not bool(d["approaching"])
		if d["key"]==str(rid):
			right_found=d["direction"]=="right" and bool(d["approaching"])
	if not left_found or not right_found:
		push_error("Lateral cars or relative motion missed: "+str(live))
		quit(1)
		return
	var chosen:=Policy.choose(live,{}, {},1500)
	if chosen.get("key")!=str(rid) or not Policy.should_interrupt(chosen,{"key":"stationary","label":"bench","direction":"left"},10.0,600,{}):
		push_error("Approaching right car priority failed")
		quit(1)
		return
	if not Policy.should_interrupt(chosen,{"key":"near","label":"bench","direction":"left","distance_m":3.0},3.0,600,{}):
		push_error("Farther approaching car failed to interrupt ordinary obstacle")
		quit(1)
		return
	var phrase:=Policy.phrase_for(chosen,"en",{"car":{"right":"car detected on your right."}})
	if not phrase.contains("Car on your right, getting closer"):
		push_error("Traffic wording failed: "+phrase)
		quit(1)
		return
	# Receding returns must not generate a new "getting closer" warning.
	var opening: Array=[]
	for i in range(5):
		right.position.x=7.0+float(i)*.6
		await physics_frame
		await physics_frame
		var now:=1600+i*100
		for key in tracks:
			tracks[key]["last_live"]=now
		opening=Traffic.update(Depth.current_candidates({},Depth.body_hits(player,true,true),tracks,now,{},true),memory,now,0.0,true)
	for d in opening:
		if d["key"]==str(rid) and bool(d["approaching"]):
			push_error("Receding car incorrectly described as approaching")
			quit(1)
			return
	print("240-degree side views, lateral traffic, concise warnings and receding motion checks passed")
	quit(0)
