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
	# Real geometry at >18 metres must be observed by the road fan.
	var distant:=make_box(Vector3(0,.7,-27.0))
	await physics_frame
	await physics_frame
	var far_id:=distant.get_rid().get_id()
	var far_tracks: Dictionary={far_id:{"label":"car","score":.9,"seen":2400,"last_live":2400}}
	var far_readings:=Depth.current_candidates({},Depth.body_hits(player,true,true),far_tracks,2400,{},true)
	var far_found:=false
	for d in far_readings:
		if d["key"]==str(far_id) and float(d["distance_m"])>18.0:
			far_found=true
	if not far_found:
		push_error("Long-range road sensor missed vehicle beyond 18 metres")
		quit(1)
		return
	distant.queue_free()
	# Strong motion from a separated pair must warn before the vehicle
	# reaches the previous 18 m envelope, even if RGB is not yet named.
	var early_memory: Dictionary={}
	var early: Array=[]
	for i in range(2):
		early=Traffic.update([{"key":"early","label":"unidentified obstacle","direction":"ahead","distance_m":27.0-float(i)*1.8}],early_memory,2600+i*300,0.0,true)
	var early_pick:=Policy.choose(early,{},{},2900)
	if early_pick.get("key")!="early" or float(early_pick["distance_m"])<=18.0 or Policy.approach_time(early_pick)<3.0:
		push_error("Fast approach not warned early: "+str(early_pick))
		quit(1)
		return
	var earlier: Dictionary={"key":"hazard","label":"car","direction":"ahead","distance_m":19.0,"closing_mps":5.0,"approaching":true,"road_mode":true,"on_road":true}
	var ordinary_speech: Dictionary={"key":"bin","label":"dustbin","direction":"left","distance_m":3.0,"road_mode":true}
	if not Policy.should_interrupt(earlier,ordinary_speech,3.0,300,{}):
		push_error("Approaching vehicle could not replace ordinary speech early")
		quit(1)
		return
	if Policy.should_interrupt(earlier,early_pick,25.2,300,{}):
		push_error("Committed moving-vehicle phrase interrupted")
		quit(1)
		return
	# Road-only rear sensing and constant-velocity envelope: an actual
	# moving box comes from behind, still metres away at warning time.
	var rear_box:=make_box(Vector3(0,.7,14.0))
	await physics_frame
	await physics_frame
	var rear_id:=rear_box.get_rid().get_id()
	var rear_tracks: Dictionary={rear_id:{"label":"car","score":.9,"seen":3100,"last_live":3100}}
	var rear_memory: Dictionary={}
	var rear_pick: Dictionary={}
	for i in range(3):
		rear_box.position.z=14.0-float(i)*.8
		await physics_frame
		await physics_frame
		var stamp:=3100+i*100
		rear_tracks[rear_id]["last_live"]=stamp
		var readings:=Traffic.update(Depth.current_candidates({},Depth.body_hits(player,true,true),rear_tracks,stamp,{},true),rear_memory,stamp,0.0,true)
		for d in readings:
			if d["key"]==str(rear_id) and Policy.critical_trajectory(d):
				rear_pick=d
				break
		if not rear_pick.is_empty():
			break
	if rear_pick.is_empty() or rear_pick["direction"]!="behind" or float(rear_pick["distance_m"])<8.0 or Policy.predicted_time(rear_pick)<=.5:
		push_error("Rear approaching car was not forecast before contact: "+str(rear_pick))
		quit(1)
		return
	for hit in Depth.body_hits(player,true,true,false):
		if int(hit["collider_id"])==rear_id:
			push_error("Footpath-only forward sensor included rear car")
			quit(1)
			return
	if is_finite(Traffic.contact_time(Vector2(8,12),Vector2(0,-5),2.5)) or not is_finite(Traffic.contact_time(Vector2(8,1),Vector2(-5,0),2.5)):
		push_error("Contact envelope failed passing-versus-crossing trajectory test")
		quit(1)
		return
	for lang in ["en","te","hi"]:
		if Policy.phrase_for(rear_pick,lang,{}).is_empty():
			push_error("Missing rear emergency phrase "+lang)
			quit(1)
			return
	rear_box.queue_free()
	# Irregular/slow rendering cadence should still recover radial speed.
	var slow_memory: Dictionary={}
	var slow: Array=[]
	for i in range(5):
		slow=Traffic.update([{"key":"slow_car","label":"car","direction":"ahead","distance_m":12.0-float(i)*1.8}],slow_memory,3000+i*450,0.0,true)
	if slow.is_empty() or not bool(slow[0]["approaching"]) or absf(float(slow[0]["closing_mps"])-4.0)>.35:
		push_error("Closing velocity was lost at 450 ms sampling cadence: "+str(slow))
		quit(1)
		return
	# First warning must not be a stationary/ordinary fallback while both
	# vehicles are still collecting motion samples.
	var first_memory: Dictionary={}
	var first: Array=[]
	for i in range(3):
		first=Traffic.update([{"key":"near","label":"car","direction":"ahead","distance_m":5.0-float(i)*.9},{"key":"far","label":"truck","direction":"right","distance_m":12.0-float(i)*2.7}],first_memory,8000+i*450,0.0,true)
		var ordinary: Dictionary={"key":"bin","label":"dustbin","direction":"ahead","distance_m":1.8,"road_mode":true}
		first.append(ordinary)
		var pick:=Policy.choose(first,{},{},8000+i*450)
		if i<1 and not pick.is_empty():
			push_error("Premature first vehicle/ordinary warning before speed estimate")
			quit(1)
			return
		if i>=1 and pick.get("key")!="far":
			push_error("Wrong first vehicle after both speed estimates: "+str(pick))
			quit(1)
			return
	# Severely delayed sampling must not suppress every warning forever.
	var sparse_memory: Dictionary={}
	var sparse: Array=[]
	for i in range(3):
		sparse=Traffic.update([{"key":"sparse","label":"car","direction":"ahead","distance_m":3.0}],sparse_memory,12000+i*1100,0.0,true)
	if bool(sparse[0]["motion_pending"]) or Policy.choose(sparse,{},{},14200).get("key")!="sparse":
		push_error("Motion warmup suppressed distance fallback indefinitely")
		quit(1)
		return
	# A currently measured collider keeps its RGB name across the slower cadence.
	var slow_tracks: Dictionary={71:{"label":"car","score":.8,"seen":4500,"last_live":4500}}
	var live_hits: Array=[{"collider_id":71,"distance_m":2.5,"direction":"ahead"},{"collider_id":71,"distance_m":2.6,"direction":"ahead"}]
	var named:=Depth.current_candidates({},live_hits,slow_tracks,5100,{},true)
	if named.is_empty() or named[0]["label"]!="car":
		push_error("Road classification was lost at slow sampling cadence")
		quit(1)
		return
	var expired:=Depth.current_candidates({},live_hits,slow_tracks,5600,{},true)
	if expired.is_empty() or expired[0]["label"]!="unidentified obstacle":
		push_error("Road classification survived a stale measurement")
		quit(1)
		return
	if not Depth.current_candidates({},[],slow_tracks,5100,{},true).is_empty():
		push_error("Absent vehicle received a stale alert")
		quit(1)
		return
	# A gap beyond the supported sensor interval must not use stale velocity.
	var stale:=Traffic.update([{"key":"slow_car","label":"car","direction":"ahead","distance_m":3.0}],slow_memory,7000,0.0,true)
	if stale.is_empty() or bool(stale[0]["approaching"]):
		push_error("Stale closing velocity was reused after a sensor gap")
		quit(1)
		return
	print("240-degree side views, lateral traffic, concise warnings and receding motion checks passed")
	quit(0)
