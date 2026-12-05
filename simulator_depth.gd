extends RefCounted
## Simulation-only range sensor: no scene names, classes, or transforms are read.
## Capture range and opaque collider IDs at the same camera pose as the RGB frame.
const COLS := 64
const ROWS := 36
const MAX_RANGE := 30.0

static func capture(camera: Camera3D, player: CollisionObject3D, pixels: Vector2i) -> Dictionary:
	var ranges := PackedFloat32Array()
	var ids := PackedInt64Array()
	ranges.resize(COLS*ROWS)
	ids.resize(COLS*ROWS)
	var world := camera.get_world_3d()
	if world == null:
		return {"ranges":ranges,"ids":ids}
	var space := world.direct_space_state
	var excluded: Array[RID] = [player.get_rid()]
	var query := PhysicsRayQueryParameters3D.new()
	query.exclude = excluded
	query.collide_with_areas = false
	for y in range(ROWS):
		for x in range(COLS):
			var p := Vector2((x+.5)*pixels.x/COLS,(y+.5)*pixels.y/ROWS)
			var origin := camera.project_ray_origin(p)
			query.from = origin
			query.to = origin + camera.project_ray_normal(p)*MAX_RANGE
			var hit := space.intersect_ray(query)
			if not hit.is_empty():
				var point: Vector3 = hit["position"]
				var rid: RID = hit["rid"]
				var index := y*COLS+x
				ranges[index] = origin.distance_to(point)
				ids[index] = rid.get_id()
	return {"ranges":ranges,"ids":ids}

static func estimate(box: Array, grid: Dictionary) -> float:
	if box.size() != 4 or not grid.has("ranges") or not grid.has("ids"):
		return -1.0
	var ranges: PackedFloat32Array = grid["ranges"]
	var ids: PackedInt64Array = grid["ids"]
	if ranges.size() != COLS*ROWS or ids.size() != ranges.size():
		return -1.0
	var left := clampf(float(box[0]),0,1)
	var top := clampf(float(box[1]),0,1)
	var right := clampf(float(box[2]),0,1)
	var bottom := clampf(float(box[3]),0,1)
	var w := right-left
	var h := bottom-top
	if w <= 0.0 or h <= 0.0:
		return -1.0
	var groups: Dictionary = {}
	var outside: Dictionary = {}
	var total := 0
	for y in range(ROWS):
		var v := (y+.5)/ROWS
		for x in range(COLS):
			var u := (x+.5)/COLS
			var index := y*COLS+x
			var id := ids[index]
			if u >= left+w*.16 and u <= right-w*.16 and v >= top+h*.12 and v <= bottom-h*.12:
				total += 1
				if id > 0 and ranges[index] > 0.0:
					if not groups.has(id):
						groups[id] = []
					groups[id].append(float(ranges[index]))
			elif u < left-w*.12 or u > right+w*.12 or v < top-h*.12 or v > bottom+h*.12:
				if id > 0:
					outside[id] = int(outside.get(id,0))+1
	var best: Array = []
	var best_score := -1.0
	for id in groups:
		var samples: Array = groups[id]
		if samples.size() < 2 or samples.size() < total*.18:
			continue
		# Reject surfaces spread across the background, not a localized object.
		var spill := int(outside.get(id,0))
		if spill > maxi(12, samples.size()*3):
			continue
		samples.sort()
		var median := float(samples[samples.size()/2])
		var consistent: Array = []
		for value in samples:
			if absf(float(value)-median) <= maxf(.35,median*.20):
				consistent.append(value)
		if consistent.size() < 2 or consistent.size() < samples.size()*.65:
			continue
		var score := float(consistent.size()) / (1.0 + .05*spill)
		if score > best_score:
			best = consistent
			best_score = score
	if best.is_empty():
		return -1.0
	best.sort()
	return float(best[best.size()/2])

static func enrich(detections: Array, grid: Dictionary) -> Array:
	var output: Array = []
	for item in detections:
		var d: Dictionary = item.duplicate(true)
		var distance := estimate(d.get("box",[]),grid)
		d["distance_m"] = snappedf(distance,.1) if distance > 0.0 else null
		d["distance_source"] = "simulator_collision_range" if distance > 0.0 else "unavailable"
		output.append(d)
	return output
