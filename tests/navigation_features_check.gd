extends SceneTree
const Campus=preload("res://campus.gd")
const Nav=preload("res://navigation_features.gd")
const Policy=preload("res://alert_policy.gd")
const Traffic=preload("res://traffic_motion.gd")
func _initialize() -> void:
	call_deferred("_run")
func check(ok: bool,message: String) -> bool:
	if not ok:
		push_error(message)
		quit(1)
	return ok
func get_kind(items: Array,kind: String) -> Dictionary:
	for item in items:
		if item["label"]==kind:
			return item
	return {}
func _run() -> void:
	var world:=Node3D.new()
	root.add_child(world)
	var campus:=Campus.new()
	# Use the exact production fixture builders without unrelated scenes.
	campus.zebra_crossing(Vector3(0,0,-4))
	campus.traffic_signal(Vector3(2.0,0,-5),0.0)
	campus.raised_feature(Vector3(-2,0,-2),1)
	campus.raised_feature(Vector3(0,0,-10),4)
	for child in campus.get_children():
		campus.remove_child(child)
		world.add_child(child)
	var player:=CharacterBody3D.new()
	world.add_child(player)
	await physics_frame
	await physics_frame
	var road:=Nav.scan(player,true)
	var zebra:=get_kind(road,"zebra crossing")
	var light:=get_kind(road,"traffic signal")
	var step:=get_kind(road,"step")
	if not check(not zebra.is_empty() and not light.is_empty() and not step.is_empty(),"Missing road fixture: "+str(road)):
		return
	if not check(light["signal_state"]=="red","Expected initial red state"):
		return
	campus.scene_kind="road"
	campus._physics_process(8.0)
	var green:=get_kind(Nav.scan(player,true),"traffic signal")
	if not check(green.get("signal_state")=="green","Signal color did not update"):
		return
	# In trained mode no fixture label/state is allowed as semantic output.
	if not check(Nav.scan(player,true,{},true).is_empty(),"Model-only mode leaked fixture metadata"):
		return
	var predictions: Dictionary={int(zebra["collider_id"]):{"label":"zebra crossing","score":.8},int(green["collider_id"]):{"label":"traffic signal red","score":.9},int(step["collider_id"]):{"label":"step","score":.85}}
	var model_only:=Nav.scan(player,true,predictions,true)
	var model_light:=get_kind(model_only,"traffic signal")
	if not check(model_light.get("signal_state")=="red" and bool(model_light.get("navigation_yolo",false)),"Model-only signal state did not use supplied detector label"):
		return
	if not check(not get_kind(model_only,"zebra crossing").is_empty() and not get_kind(model_only,"step").is_empty(),"Model-only fixture association failed"):
		return
	var last: Dictionary=light.duplicate()
	last["at"]=1000
	if not check(Policy.due(green,{str(light["key"]):last},{},1800),"Changed light state not eligible"):
		return
	if not check(not Policy.due(light,{str(light["key"]):last},{},1800),"Signal repeated without state or interval change"):
		return
	# State must stay informational; green does not grant crossing permission.
	campus._physics_process(6.0)
	var yellow:=get_kind(Nav.scan(player,true),"traffic signal")
	if not check(yellow.get("signal_state")=="yellow","Signal cycle did not reach yellow"):
		return
	var car: Dictionary={"key":"moving","label":"car","direction":"ahead","distance_m":10.0,"closing_mps":5.0,"approaching":true,"road_mode":true,"on_road":true}
	green["on_road"]=true
	zebra["on_road"]=true
	if not check(Policy.choose([green,zebra,car],{},{},2000).get("key")=="moving","Navigation information overrode moving vehicle"):
		return
	player.position=Vector3(0,.015,-7.5)
	await physics_frame
	await physics_frame
	var staircase:=get_kind(Nav.scan(player,false),"staircase")
	if not check(not staircase.is_empty() and bool(staircase["ground_hazard"]),"Staircase was not detected outside road mode"):
		return
	for d in [zebra,light,green,yellow,step,staircase]:
		for lang in ["en","te","hi"]:
			if not check(not Policy.phrase_for(d,lang,{}).is_empty(),"Missing navigation phrase "+lang):
				return
	# A solid object blocks the actual ray, not just the label.
	player.position=Vector3.ZERO
	var wall:=StaticBody3D.new()
	world.add_child(wall)
	wall.position=Vector3(2,1.5,-2.5)
	var collision:=CollisionShape3D.new()
	var shape:=BoxShape3D.new()
	shape.size=Vector3(3.5,3.5,.2)
	collision.shape=shape
	wall.add_child(collision)
	await physics_frame
	await physics_frame
	if not check(get_kind(Nav.scan(player,true),"traffic signal").is_empty(),"Signal was announced through a wall"):
		return
	campus.free()
	world.queue_free()
	await process_frame
	var full_road:=Campus.new()
	full_road.scene_kind="road"
	root.add_child(full_road)
	await process_frame
	await physics_frame
	if not check(full_road.signal_units.size()==2 and is_instance_valid(full_road.signal_units[0]["lamps"][0]),"Stateful lamps lost during static batching"):
		return
	var full_player:=CharacterBody3D.new()
	full_road.add_child(full_player)
	full_player.position=Vector3(-4.0,.015,-.9)
	await physics_frame
	await physics_frame
	if not check(not get_kind(Nav.scan(full_player,true),"zebra crossing").is_empty(),"Full road crossing not visible from near approach"):
		return
	# Use both production vehicles and both actual signal fixtures.
	full_road.set_physics_process(false)
	var cars: Array=[]
	for actor in full_road.moving_actors:
		if actor["kind"]=="car":
			cars.append(actor)
	for direction in range(2):
		var actor: Dictionary=cars[direction]
		var body: Node3D=actor["body"]
		var start_clock:=0.0 if direction==0 else 8.0
		var stop_z:=Traffic.NORTH_STOP_Z if direction==0 else Traffic.SOUTH_STOP_Z
		full_road.signal_clock=start_clock
		actor["traffic_clock"]=start_clock
		actor["phase"]=.10 if direction==0 else .45
		actor["actual_speed"]=actor["speed"]
		full_road._place_actor(actor,0)
		full_player.position=Vector3(body.position.x,.015,-9.0 if direction==0 else 1.0)
		if not check(Traffic.forecast_road_actors([actor],full_player).is_empty(),"Red light forecast predicted a collision beyond the crossing"):
			return
		var future:=Traffic.route_position(actor,3.0)
		for i in range(60):
			full_road._physics_process(.05)
		if not check(absf(body.position.z-stop_z)<.04 and float(actor["actual_speed"])<.05,"Car did not stop at its red signal: "+str(body.position)+" / "+str(actor["actual_speed"])):
			return
		if not check(absf(future.z-body.position.z)<.05,"Forecast disagreed with actual red-light motion"):
			return
		var stopped:=body.position
		for i in range(60):
			full_road._physics_process(.05)
		if not check(body.position.distance_to(stopped)<.01 and full_road.signal_units[direction]["state"]=="red","Vehicle moved while signal stayed red"):
			return
		if not check(Traffic.forecast_road_actors([actor],full_player,true).is_empty(),"Stopped vehicle reported as approaching"):
			return
		for i in range(50 if direction==0 else 370):
			full_road._physics_process(.05)
		if not check(full_road.signal_units[direction]["state"]=="green" and body.position.distance_to(stopped)>.1 and float(actor["actual_speed"])>0.5,"Car did not resume after green"):
			return
		print("Direction ",direction,": red stop line ",stop_z,", hold and green restart passed")
	# No conflicting green/amber release across opposing approaches.
	for phase_step in range(320):
		var clock:=float(phase_step)*.1
		if not check(Traffic.signal_state(clock,0)=="red" or Traffic.signal_state(clock,8)=="red","Both approaches released simultaneously"):
			return
	# An amber approach stops at the line; a vehicle already inside
	# the crossing continues to clear it rather than reversing.
	var north: Dictionary=cars[0]
	full_road.signal_clock=13.2
	north["phase"]=.10
	north["traffic_clock"]=13.2
	north["actual_speed"]=north["speed"]
	full_road._place_actor(north,0)
	for i in range(60):
		full_road._physics_process(.05)
	if not check(absf(north["body"].position.z-Traffic.NORTH_STOP_Z)<.04 and float(north["actual_speed"])<.05,"Amber approach failed to stop"):
		return
	north["phase"]=.30
	north["actual_speed"]=north["speed"]
	full_road.signal_clock=0.0
	north["traffic_clock"]=0.0
	full_road._place_actor(north,0)
	var before: float=north["body"].position.z
	full_road._physics_process(.4)
	if not check(north["body"].position.z<before-.5,"Vehicle already in the crossing failed to clear on red"):
		return
	print("Amber stop, all-red transition and crossing clearance passed")
	# Dedicated pedestrian phase: stop both production cars safely at
	# their bars; verify approach guidance on both sides of the zebra.
	var south: Dictionary=cars[1]
	north["phase"]=(8.0-Traffic.NORTH_STOP_Z)/40.0
	south["phase"]=(Traffic.SOUTH_STOP_Z+30.0)/38.0
	for actor in cars:
		actor["traffic_clock"]=16.0
		actor["actual_speed"]=0.0
		full_road._place_actor(actor,0)
	for curb_x in [-5.1,5.1]:
		full_player.position=Vector3(curb_x,.015,-4)
		full_player.rotation.y=0.0
		var align:=Traffic.crossing_guidance(cars,full_player,16.2,1.35)
		if not check(align.get("signal_state")=="align" and align.get("direction")==("right" if curb_x<0 else "left"),"Incorrect curb direction or premature forward cue: "+str(align)):
			return
		full_player.rotation.y=PI*.5 if curb_x<0 else -PI*.5
		var reverse:=Traffic.crossing_guidance(cars,full_player,16.2,1.35)
		if not check(reverse.get("signal_state")=="align" and reverse.get("direction")=="behind","Facing away should require turning around"):
			return
		full_player.rotation.y=(-PI*.5 if curb_x<0 else PI*.5)+.15
		if not check(Traffic.crossing_guidance(cars,full_player,16.2,1.35).get("signal_state")=="align","Misaligned path must not produce forward instruction"):
			return
		full_player.rotation.y=-PI*.5 if curb_x<0 else PI*.5
		var wait:=Traffic.crossing_guidance(cars,full_player,8.0,1.35)
		var clearance_wait:=Traffic.crossing_guidance(cars,full_player,15.5,1.35)
		var go:=Traffic.crossing_guidance(cars,full_player,16.2,1.35)
		var late:=Traffic.crossing_guidance(cars,full_player,30.0,1.35)
		if not check(wait.get("signal_state")=="wait" and clearance_wait.get("signal_state")=="wait" and go.get("signal_state")=="cross" and late.get("signal_state")=="wait","Incorrect crossing phase: "+str([wait,clearance_wait,go,late])):
			return
		for lang in ["en","te","hi"]:
			if not check(not Policy.phrase_for(go,lang,{}).is_empty() and not Policy.phrase_for(wait,lang,{}).is_empty(),"Missing pedestrian voice phrase"):
				return
		var prior:=wait.duplicate()
		prior["at"]=1000
		if not check(Policy.choose([wait,go],{str(wait["key"]):prior},{},3000).get("signal_state")=="cross","New crossing phase did not replace previous wait"):
			return
	# An actual car clearing the previous phase blocks a crossing cue.
	north["phase"]=.30
	north["actual_speed"]=north["speed"]
	north["traffic_clock"]=16.2
	full_road._place_actor(north,0)
	if not check(Traffic.crossing_guidance(cars,full_player,16.2,1.35).get("signal_state")=="wait","Crossing cue allowed while vehicle occupies zebra"):
		return
	full_player.position.z=-8.0
	full_player.rotation.y=0.0
	var locate:=Traffic.crossing_guidance(cars,full_player,16.2,1.35)
	if not check(locate.get("signal_state")=="locate" and locate.get("direction")=="behind","Wrong footpath crossing direction: "+str(locate)):
		return
	full_player.position.z=0.0
	locate=Traffic.crossing_guidance(cars,full_player,16.2,1.35)
	if not check(locate.get("signal_state")=="locate" and locate.get("direction")=="ahead","Wrong ahead crossing direction"):
		return
	full_player.rotation.y=PI*.5
	locate=Traffic.crossing_guidance(cars,full_player,16.2,1.35)
	if not check(locate.get("direction")=="right","Wrong right crossing direction: "+str(locate)):
		return
	full_player.rotation.y=-PI*.5
	locate=Traffic.crossing_guidance(cars,full_player,16.2,1.35)
	if not check(locate.get("direction")=="left","Wrong left crossing direction: "+str(locate)):
		return
	full_player.position.z=-20.0
	if not check(Traffic.crossing_guidance(cars,full_player,16.2,1.35).is_empty(),"Crossing cue outside guidance range"):
		return
	print("Directional zebra: ahead, left, right, behind and alignment passed")
	print("Pedestrian phase: both curbs, wait/cross, blocked crossing and late phase passed")
	print("Zebra crossing, red/green/yellow cycle, step, stairs, occlusion, language, full road and priority checks passed")
	quit(0)


