extends RefCounted
## Simulated fixture-assisted perception: require a real line-of-sight
## ray hit on geometry. Semantic fixture labels and signal state are not AI.
static func scan(player: CollisionObject3D, road: bool, recognized: Dictionary={}, detector_only:=false) -> Array:
	var world:=player.get_world_3d()
	if world==null or not player.is_inside_tree():
		return []
	var space:=world.direct_space_state
	var query:=PhysicsRayQueryParameters3D.new()
	query.exclude=[player.get_rid()]
	query.collision_mask=9 # physical geometry plus non-solid painted stripes
	var eye:=player.global_position+Vector3.UP*1.62
	var found: Array=[]
	for candidate in player.get_tree().get_nodes_in_group("navigation_fixtures"):
		var fixture:=candidate as StaticBody3D
		if fixture==null or fixture.get_world_3d()!=world:
			continue
		var id:=fixture.get_rid().get_id()
		var label:=str(recognized.get(id,{}).get("label",""))
		var kind: String=""
		var state: String=""
		var confidence:=0.0
		if detector_only:
			if label in ["zebra crossing","staircase","step"]:
				kind=label
			elif label in ["traffic signal red","traffic signal yellow","traffic signal green"]:
				kind="traffic signal"
				state=label.trim_prefix("traffic signal ")
			else:
				continue
			confidence=float(recognized[id].get("score",0.0))
		else:
			kind=str(fixture.get_meta("nav_feature",""))
			state=str(fixture.get_meta("signal_state",""))
		var informational:=kind in ["zebra crossing","traffic signal"]
		if informational and not road:
			continue
		var reach:=12.0 if kind=="traffic signal" else (8.0 if informational else 5.0)
		var nearest:=INF
		var direction: String="ahead"
		var hit_count:=0
		for sample in fixture.get_meta("nav_samples",[]):
			var point: Vector3=fixture.to_global(sample)
			var local:=player.to_local(point)
			var forward: float=-local.z
			var distance:=Vector2(local.x,forward).length()
			if distance>reach or distance<.05 or forward<-.2*distance:
				continue
			query.from=eye
			query.to=point
			var hit:=space.intersect_ray(query)
			if hit.is_empty() or hit["collider"]!=fixture:
				continue
			hit_count+=1
			var hit_local:=player.to_local(hit["position"])
			var range_m:=Vector2(hit_local.x,hit_local.z).length()
			if range_m>=nearest:
				continue
			nearest=range_m
			direction="left" if hit_local.x<-.35 and absf(hit_local.x)>-hit_local.z*.27 else ("right" if hit_local.x>.35 and absf(hit_local.x)>-hit_local.z*.27 else "ahead")
		if hit_count<(2 if kind=="zebra crossing" else 1):
			continue
		found.append({"key":"nav:"+str(id),"collider_id":id,"label":kind,"direction":direction,
			"distance_m":maxf(.1,snappedf(nearest,.1)),"score":confidence,"navigation_yolo":detector_only,"nav_feature":true,"nav_info":informational,
			"ground_hazard":not informational,"signal_state":state,
			"distance_source":"simulator_fixture_rays","road_mode":road})
	return found
