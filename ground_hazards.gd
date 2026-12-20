extends RefCounted
## Simulated downward range sensor. Semantic names come from the hit fixture,
## not YOLO; a measured depression and a clear probe are required.
const LABELS=["pothole","open drain","open manhole"]

static func on_road(player: Node3D) -> bool:
	return absf(player.global_position.x)<=4.5

static func scan(player: CollisionObject3D, recognized: Dictionary={}, detector_only:=false) -> Array:
	var world:=player.get_world_3d()
	if world==null:
		return []
	var space:=world.direct_space_state
	var query:=PhysicsRayQueryParameters3D.new()
	query.exclude=[player.get_rid()]
	var origin:=player.global_position
	var forward: Vector3=-player.global_transform.basis.z.normalized()
	var right: Vector3=player.global_transform.basis.x.normalized()
	var found: Dictionary={}
	for iz in range(1,14):
		var ahead:=float(iz)*.32
		for ix in range(-7,8):
			var lateral:=float(ix)*.32
			var distance:=Vector2(lateral,ahead).length()
			if distance>4.25:
				continue
			var point:=origin+forward*ahead+right*lateral
			query.from=point+Vector3.UP*.55
			query.to=point-Vector3.UP*.8
			var hit:=space.intersect_ray(query)
			if hit.is_empty():
				continue
			var depth:=origin.y-float(hit["position"].y)
			if depth<.14:
				continue
			var body: Object=hit["collider"]
			if not is_instance_valid(body):
				continue
			var id: int=hit["rid"].get_id()
			var label_name: String=""
			var evidence: Dictionary=recognized.get(id,{})
			if detector_only:
				label_name=str(evidence.get("label",""))
				if not label_name in LABELS:
					# Unclassified measured drop remains a generic warning.
					label_name="unidentified ground hazard"
			else:
				label_name=str(body.get_meta("ground_hazard",""))
				if not label_name in LABELS:
					continue
			var key: String="ground:"+str(id)
			if found.has(key) and float(found[key]["distance_m"])<=distance:
				continue
			# Do not announce a depression behind an intervening solid object.
			query.from=origin+Vector3.UP*.55
			query.to=point+Vector3.UP*.55
			if not space.intersect_ray(query).is_empty():
				continue
			var side: String="left" if lateral<-.35 and absf(lateral)>ahead*.27 else ("right" if lateral>.35 and absf(lateral)>ahead*.27 else "ahead")
			found[key]={"key":key,"collider_id":id,"label":label_name,"direction":side,
				"distance_m":maxf(.1,snappedf(distance,.1)),"depth_m":depth,"score":float(evidence.get("score",0.0)) if detector_only and label_name in LABELS else 0.0,
				"navigation_yolo":detector_only and label_name in LABELS,
				"distance_source":"simulator_ground_range","ground_hazard":true,"road_mode":true}
	return found.values()
