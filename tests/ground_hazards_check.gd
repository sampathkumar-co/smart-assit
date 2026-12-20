extends SceneTree
const Ground=preload("res://ground_hazards.gd")
const Campus=preload("res://campus.gd")
const Policy=preload("res://alert_policy.gd")
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool, message: String) -> bool:
	if not ok:
		push_error(message)
		quit(1)
	return ok
func _run() -> void:
	var world:=Node3D.new()
	root.add_child(world)
	var campus:=Campus.new()
	# Build the real road surface without the rest of the scene.
	campus.road_ground()
	# The detached node is deliberately not readied; transfer its fixtures.
	for child in campus.get_children():
		campus.remove_child(child)
		world.add_child(child)
	campus.free()
	var player:=CharacterBody3D.new()
	world.add_child(player)
	var positions: Array[Vector3]=[Vector3(-3.5,.015,3.4),Vector3(-5.9,.015,1.4),Vector3(1.45,.015,-9.0)]
	var labels: Array[String]=["pothole","open drain","open manhole"]
	for i in range(positions.size()):
		player.position=positions[i]
		await physics_frame
		await physics_frame
		var hits:=Ground.scan(player)
		var detected:=false
		for d in hits:
			if d["label"]==labels[i]:
				detected=float(d["depth_m"])>.14 and float(d["distance_m"])<=4.25
				var generic:=Ground.scan(player,{},true)
				var has_named_without_model:=false
				for item in generic:
					if item["label"]==labels[i]:
						has_named_without_model=true
				if not check(not has_named_without_model,"Model-only mode leaked ground fixture class"):
					return
				var recognized: Dictionary={int(d["collider_id"]):{"label":labels[i],"score":.8}}
				var confirmed:=Ground.scan(player,recognized,true)
				var found_model:=false
				for item in confirmed:
					if item["label"]==labels[i] and bool(item.get("navigation_yolo",false)):
						found_model=true
				if not check(found_model,"Model-confirmed ground class was not returned"):
					return
				for lang in ["en","te","hi"]:
					if not check(not Policy.phrase_for(d,lang,{}).is_empty(),"Missing ground warning for "+lang):
						return
		if not check(detected,"No measured depression for "+labels[i]+": "+str(hits)):
			return
	player.position=Vector3(8.0,.015,8.0)
	await physics_frame
	await physics_frame
	if not check(Ground.scan(player).is_empty(),"Flat ground generated a hazard"):
		return
	var car: Dictionary={"key":"car","label":"car","distance_m":8.0,"direction":"ahead","approaching":true,"time_to_near_s":2.0,"road_mode":true,"on_road":true}
	var bin: Dictionary={"key":"bin","label":"dustbin","distance_m":1.5,"direction":"ahead","road_mode":true,"on_road":true}
	if not check(Policy.choose([bin,car],{},{},1000).get("key")=="car","Road did not prioritize moving vehicle"):
		return
	car["on_road"]=false
	bin["on_road"]=false
	if not check(Policy.choose([bin,car],{},{},1000).get("key")=="bin","Footpath did not prioritize near obstacle"):
		return
	if not check(not Ground.on_road(player),"Footpath zone not recognized"):
		return
	player.position=Vector3.ZERO
	if not check(Ground.on_road(player),"Road zone not recognized"):
		return
	print("Ground hazard range, three languages, flat ground and road/footpath priorities passed")
	quit(0)
