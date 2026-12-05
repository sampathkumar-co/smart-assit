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
	var vertical := PackedByteArray()
	vertical.resize(COLS*ROWS)
	var world := camera.get_world_3d()
	if world == null:
		return {"ranges":ranges,"ids":ids,"vertical":vertical}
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
				var normal: Vector3 = hit["normal"]
				vertical[index] = 1 if absf(normal.y) < .65 else 0
	return {"ranges":ranges,"ids":ids,"vertical":vertical}

static func estimate(box: Array, grid: Dictionary, surface := false) -> float:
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
	var vertical: PackedByteArray = grid.get("vertical", PackedByteArray())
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
				if id > 0 and ranges[index] > 0.0 and (not surface or vertical.size() == ranges.size() and vertical[index] == 1):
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
		if not surface and spill > maxi(12, samples.size()*3):
			continue
		samples.sort()
		var median := float(samples[samples.size()/2])
		var consistent: Array = []
		for value in samples:
			if absf(float(value)-median) <= maxf(.35,median*.20):
				consistent.append(value)
		if consistent.size() < 2 or consistent.size() < samples.size()*.65:
			continue
		var score := float(consistent.size()) / (1.0 + (.0 if surface else .05)*spill)
		if score > best_score:
			best = consistent
			best_score = score
	if best.is_empty():
		return -1.0
	best.sort()
	# Use a robust near-side percentile rather than a far surface or a single noisy ray.
	return float(best[floori((best.size()-1)*.25)])

static func enrich(detections: Array, grid: Dictionary) -> Array:
	var output: Array = []
	for item in detections:
		var d: Dictionary = item.duplicate(true)
		var distance := estimate(d.get("box",[]),grid, str(d.get("label","")) in ["wall","door","window","railing"])
		d["distance_m"] = snappedf(distance,.1) if distance > 0.0 else null
		d["distance_source"] = "simulator_collision_range" if distance > 0.0 else "unavailable"
		output.append(d)
	return output

# Proximity is a separate simulated range observation, not a classifier.
# Only clusters of non-horizontal surfaces qualify; never assign a made-up class.
static func near_obstacle(grid: Dictionary, detections: Array) -> Dictionary:
	var ranges: PackedFloat32Array = grid.get("ranges",PackedFloat32Array())
	var ids: PackedInt64Array = grid.get("ids",PackedInt64Array())
	var vertical: PackedByteArray = grid.get("vertical",PackedByteArray())
	if ranges.size()!=COLS*ROWS or ids.size()!=ranges.size() or vertical.size()!=ranges.size():
		return {}
	var clusters: Dictionary = {}
	for y in range(floori(ROWS*.12),ceili(ROWS*.93)):
		for x in range(COLS):
			var i := y*COLS+x
			var distance := ranges[i]
			if ids[i]==0 or vertical[i]==0 or distance<=.05 or distance>1.6:
				continue
			var u := (x+.5)/COLS
			var v := (y+.5)/ROWS
			var matched := false
			for d in detections:
				var b: Array = d.get("box",[])
				var m: Variant = d.get("distance_m")
				if b.size()==4 and m!=null and absf(float(m)-distance)<.65 and u>=float(b[0]) and u<=float(b[2]) and v>=float(b[1]) and v<=float(b[3]):
					matched=true
					break
			if matched:
				continue
			var side := "left" if u<1.0/3.0 else ("right" if u>2.0/3.0 else "ahead")
			var key := str(ids[i])+":"+side
			if not clusters.has(key):
				clusters[key]={"direction":side,"samples":[]}
			clusters[key]["samples"].append(distance)
	var best: Dictionary = {}
	var nearest := INF
	for key in clusters:
		var samples: Array = clusters[key]["samples"]
		if samples.size()<6:
			continue
		samples.sort()
		var meters := float(samples[floori((samples.size()-1)*.25)])
		if meters<nearest:
			nearest=meters
			best={"label":"unidentified obstacle","direction":clusters[key]["direction"],"distance_m":maxf(.1,snappedf(meters,.1)),"distance_source":"simulator_proximity","score":0.0}
	return best

static func rank(detections: Array) -> Array:
	var ordered := detections.duplicate()
	ordered.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		var da: Variant = a.get("distance_m")
		var db: Variant = b.get("distance_m")
		if (da==null)!=(db==null):
			return da!=null
		if da!=null and db!=null and float(da)!=float(db):
			return float(da)<float(db)
		if (a.get("direction")=="ahead")!=(b.get("direction")=="ahead"):
			return a.get("direction")=="ahead"
		return float(a.get("score",0))>float(b.get("score",0)))
	return ordered
