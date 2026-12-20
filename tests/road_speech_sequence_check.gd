extends SceneTree
const Simulator=preload("res://simulator.gd")
const Policy=preload("res://alert_policy.gd")
const Campus=preload("res://campus.gd")
const Traffic=preload("res://traffic_motion.gd")
var sim: Control
var folder: String
var road_world: Node3D
var voice_button: CheckButton
func _initialize() -> void:
	call_deferred("_run")
func fail(message: String) -> void:
	push_error(message)
	_cleanup()
	quit(1)
func _cleanup() -> void:
	if is_instance_valid(road_world):
		road_world.free()
	if is_instance_valid(voice_button):
		voice_button.free()
	if is_instance_valid(sim):
		sim.set("native_folder","")
		var result: Label=sim.get("result")
		result.free()
		sim.free()
	if not folder.is_empty():
		for file in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(folder.path_join(file))
		DirAccess.remove_absolute(folder)
func request() -> Dictionary:
	var data: Variant=JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("speech.json")))
	return data if data is Dictionary else {}
func _run() -> void:
	folder=ProjectSettings.globalize_path("user://speech-test-%s"%Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	sim=Simulator.new()
	sim.set("native_folder",folder)
	sim.set("current_scene","road")
	sim.set("result",Label.new())
	sim.set("native_phrases",JSON.parse_string(FileAccess.get_file_as_string("res://scripts/native_phrases.json")))
	var near: Dictionary={"key":"near","label":"car","direction":"left","distance_m":3.5,"approaching":true,"closing_mps":2.0,"road_mode":true}
	var far: Dictionary={"key":"far","label":"truck","direction":"right","distance_m":8.0,"approaching":true,"closing_mps":9.0,"road_mode":true}
	var bin: Dictionary={"key":"bin","label":"dustbin","direction":"ahead","distance_m":1.5,"road_mode":true}
	sim.call("_native_announce",[far,near,bin])
	var first:=request()
	if first.get("key")!="far":
		fail("Scheduler did not submit vehicle with shortest approach time: "+str(first))
		return
	var first_id:=int(first["id"])
	sim.call("_native_write","speech-state.json",{"id":first_id,"busy":true,"result":"playing"})
	# Near car becomes more urgent; first truck even leaves the current scan.
	near["distance_m"]=2.0
	near["closing_mps"]=10.0
	for i in range(8):
		sim.call("_native_announce",[near,bin])
		await create_timer(.1).timeout
		if int(request().get("id",-1))!=first_id:
			fail("A moving vehicle phrase was replaced before playback acknowledgment")
			return
	sim.call("_native_write","speech-state.json",{"id":first_id,"busy":false,"result":"done"})
	sim.call("_native_announce",[far,near,bin])
	if int(request().get("id",-1))!=first_id:
		fail("Next phrase started without quiet interval")
		return
	await create_timer(.65).timeout
	sim.call("_native_announce",[near,far,bin])
	var second:=request()
	if second.get("key")!="near":
		fail("Next moving vehicle was not selected from fresh ranges: "+str(second))
		return
	sim.call("_native_write","speech-state.json",{"id":second["id"],"busy":false,"result":"done"})
	sim.call("_native_announce",[near,far,bin])
	await create_timer(.65).timeout
	sim.call("_native_announce",[near,far,bin])
	var third:=request()
	if third.get("key")!="bin":
		fail("Nearest ordinary follow-up missing: "+str(third))
		return
	# A new approaching vehicle can replace ordinary speech well before
	# imminent proximity, but must wait for cancellation acknowledgement.
	var early: Dictionary={"key":"early","label":"car","direction":"left","distance_m":19.0,"closing_mps":5.0,"approaching":true,"road_mode":true,"on_road":true}
	sim.call("_native_write","speech-state.json",{"id":third["id"],"busy":true,"result":"playing"})
	sim.call("_native_announce",[bin,early])
	var cancel:=request()
	if cancel.get("text","not-empty")!="" or int(cancel.get("id",-1))==int(third["id"]):
		fail("Earlier approaching alert did not request serialized cancellation")
		return
	sim.call("_native_announce",[bin,early])
	if int(request().get("id",-1))!=int(cancel["id"]):
		fail("Replacement started before cancellation acknowledgment")
		return
	sim.call("_native_write","speech-state.json",{"id":cancel["id"],"busy":false,"result":"cancelled"})
	sim.call("_native_announce",[bin,early])
	if int(request().get("id",-1))!=int(cancel["id"]):
		fail("Replacement skipped quiet interval")
		return
	await create_timer(.65).timeout
	sim.call("_native_announce",[bin,early])
	if request().get("key")!="early":
		fail("Earlier warning was not submitted after cancellation")
		return
	# Only a predicted contact can replace an already playing moving
	# vehicle sentence; the emergency cue must wait for a stopped ack.
	var active_early:=request()
	var emergency: Dictionary={"key":"rear","label":"car","direction":"behind","distance_m":9.0,"closing_mps":6.0,"approaching":true,"road_mode":true,"on_road":true,"predicted_contact_s":1.2}
	sim.call("_native_write","speech-state.json",{"id":active_early["id"],"busy":true,"result":"playing"})
	var non_imminent:=emergency.duplicate()
	non_imminent["predicted_contact_s"]=3.0
	sim.call("_native_announce",[early,non_imminent])
	if request().get("id")!=active_early["id"]:
		fail("Non-imminent approaching car interrupted an active vehicle sentence")
		return
	sim.call("_native_announce",[early,emergency])
	var stop_ack:=request()
	if stop_ack.get("text","not-empty")!="" or not bool(stop_ack.get("urgent",false)):
		fail("Prediction did not request emergency cancellation")
		return
	sim.call("_native_announce",[early,emergency])
	if request().get("id")!=stop_ack.get("id"):
		fail("Emergency alert overlapped unacknowledged speech")
		return
	sim.call("_native_write","speech-state.json",{"id":stop_ack["id"],"busy":false,"result":"cancelled"})
	sim.call("_native_announce",[early,emergency])
	if request().get("id")!=stop_ack.get("id"):
		fail("Emergency skipped quiet interval")
		return
	await create_timer(.18).timeout
	sim.call("_native_announce",[early,emergency])
	if request().get("key")!="rear" or not bool(request().get("urgent",false)):
		fail("Urgent rear warning failed to start after cancellation")
		return
	# Pedestrian instructions use the same acknowledged speech owner.
	sim.set("native_current",{})
	sim.set("native_history",{})
	sim.set("native_attempts",{})
	sim.set("native_cancel_id",-1)
	sim.set("native_quiet_until",0)
	var go: Dictionary={"key":"crossing:west","label":"pedestrian crossing","direction":"ahead","distance_m":.6,"crossing_guidance":true,"signal_state":"cross","nav_info":true,"road_mode":true,"on_road":false,"valid_for_s":3.0}
	var wait:=go.duplicate()
	wait["signal_state"]="wait"
	sim.call("_native_announce",[go])
	var go_request:=request()
	if go_request.get("cache_direction")!="cross_forward" or float(go_request.get("expires_at",0))<=Time.get_unix_time_from_system():
		fail("Missing pedestrian cross voice deadline")
		return
	sim.call("_native_write","speech-state.json",{"id":go_request["id"],"busy":true,"result":"playing"})
	sim.call("_native_announce",[wait])
	var crossing_cancel:=request()
	if crossing_cancel.get("text","not-empty")!="":
		fail("Obsolete crossing permission was not cancelled")
		return
	sim.call("_native_announce",[wait])
	if request().get("id")!=crossing_cancel.get("id"):
		fail("Wait warning overlapped old crossing instruction")
		return
	sim.call("_native_write","speech-state.json",{"id":crossing_cancel["id"],"busy":false,"result":"cancelled"})
	sim.call("_native_announce",[wait])
	await create_timer(.65).timeout
	sim.call("_native_announce",[wait])
	if request().get("cache_direction")!="cross_wait":
		fail("Wait warning did not follow cancelled crossing instruction")
		return
	# Exercise actual production moving cars, not hand-crafted risk dictionaries.
	var campus:=Campus.new()
	campus.scene_kind="road"
	root.add_child(campus)
	road_world=campus
	campus.set_physics_process(false)
	var cars: Array=[]
	for actor in campus.moving_actors:
		if actor["kind"]=="car":
			# Run the original collision/priority scenario with the signal
			# controller disabled; its production behavior is tested in
			# navigation_features_check.gd with both actual lights.
			actor["signal_controlled"]=false
			cars.append(actor)
	var actual:=CharacterBody3D.new()
	campus.add_child(actual)
	var capsule:=CapsuleShape3D.new()
	capsule.radius=.27
	capsule.height=1.6
	var shape:=CollisionShape3D.new()
	shape.shape=capsule
	shape.position.y=.8
	actual.add_child(shape)
	var cam:=Camera3D.new()
	actual.add_child(cam)
	voice_button=CheckButton.new()
	voice_button.button_pressed=true
	sim.set("campus",campus)
	sim.set("player",actual)
	sim.set("camera",cam)
	sim.set("voice",voice_button)
	for index in range(cars.size()):
		var actor: Dictionary=cars[index]
		actor["phase"]=.1
		campus._place_actor(actor,0)
		# Start 22 m along the actual car's route, facing away from it.
		var direction: Vector3=(actor["end"]-actor["start"]).normalized()
		actual.position=Traffic.route_position(actor,0)+direction*22+Vector3.UP*.015
		actual.rotation.y=atan2(-direction.x,-direction.z)
		actual.velocity=Vector3.ZERO
		sim.set("native_current",{})
		sim.set("native_history",{})
		sim.set("native_attempts",{})
		sim.set("native_cancel_id",-1)
		sim.set("native_quiet_until",0)
		sim.set("selected_language","te")
		await physics_frame
		await physics_frame
		sim.call("_native_live_update")
		var submitted:=request()
		var car: PhysicsBody3D=actor["body"]
		if submitted.get("key")!=str(car.get_rid().get_id()) or not bool(submitted.get("urgent",false)) or submitted.get("cache_direction")!="behind":
			fail("Actual road car did not produce an early Telugu alert: "+str(submitted))
			return
		var predicted: Dictionary=sim.get("native_current")["detection"]
		var contact:=-1.0
		var query:=PhysicsShapeQueryParameters3D.new()
		query.shape=capsule
		query.transform=Transform3D(Basis.IDENTITY,actual.global_position+Vector3.UP*.8)
		query.exclude=[actual.get_rid()]
		for tick in range(1,121):
			campus._place_actor(actor,.05)
			await physics_frame
			for hit in actual.get_world_3d().direct_space_state.intersect_shape(query,32):
				if hit["rid"]==car.get_rid():
					contact=float(tick)*.05
					break
			if contact>=0:
				break
		if contact<3.0 or float(predicted["predicted_contact_s"])>=contact:
			fail("Actual collision did not follow an advance alert: predicted="+str(predicted)+" contact="+str(contact))
			return
		print("Production car ",index," alert requested ",contact," simulated seconds before physical contact, forecast ",predicted["predicted_contact_s"])
	# Both actual cars approach a stationary user between the lanes.
	# Red is farther but faster (5.5 vs 4.6 m/s), and reaches proximity
	# sooner. Neither car's immediate path intersects the player.
	cars[0]["phase"]=.15
	cars[1]["phase"]=9.0/38.0
	campus._place_actor(cars[0],0)
	campus._place_actor(cars[1],0)
	actual.position=Vector3(-.525,.015,-10)
	actual.rotation=Vector3.ZERO
	actual.velocity=Vector3.ZERO
	await physics_frame
	var approaches:=Traffic.forecast_road_actors(campus.moving_actors,actual,true)
	if approaches.size()!=2:
		fail("Expected two production cars approaching: "+str(approaches))
		return
	var fast: Dictionary=approaches[0]
	var slow: Dictionary=approaches[1]
	if float(fast["distance_m"])<=float(slow["distance_m"]) or float(fast["closing_mps"])<=float(slow["closing_mps"]) or Policy.approach_time(fast)>=Policy.approach_time(slow):
		fail("Test did not establish farther but faster approaching car: "+str(approaches))
		return
	if Policy.choose(approaches,{},{},Time.get_ticks_msec()).get("key")!=fast["key"]:
		fail("Speed and range priority selected the wrong production car")
		return
	print("Two production cars: farther faster car selected, approach %.2f vs %.2f seconds"%[Policy.approach_time(fast),Policy.approach_time(slow)])
	# A stationary pedestrian safely on the footpath should not get a car forecast.
	actual.position=Vector3(-5.5,.015,-6)
	actual.velocity=Vector3.ZERO
	if not Traffic.forecast_road_actors(campus.moving_actors,actual).is_empty():
		fail("Footpath incorrectly triggered a car collision forecast")
		return
	print("Actual simulator scheduler: forecast emergency cue, serialized cancellation and normal vehicle sequencing passed")
	_cleanup()
	quit(0)


