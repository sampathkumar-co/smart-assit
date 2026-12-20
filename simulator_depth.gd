extends RefCounted
## Simulation-only range sensor: no scene names, classes, or transforms are read.
## Capture range and opaque collider IDs at the same camera pose as the RGB frame.
const COLS := 64
const ROWS := 36
const MAX_RANGE := 30.0

static func capture(camera: Camera3D, player: CollisionObject3D, pixels: Vector2i, stride: int = 1) -> Dictionary:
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
	for y in range(0,ROWS,stride):
		for x in range(0,COLS,stride):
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

static func associate(box: Array, grid: Dictionary, surface := false, min_samples:=2) -> Dictionary:
	if box.size() != 4 or not grid.has("ranges") or not grid.has("ids"):
		return {}
	var ranges: PackedFloat32Array = grid["ranges"]
	var ids: PackedInt64Array = grid["ids"]
	if ranges.size() != COLS*ROWS or ids.size() != ranges.size():
		return {}
	var left := clampf(float(box[0]),0,1)
	var top := clampf(float(box[1]),0,1)
	var right := clampf(float(box[2]),0,1)
	var bottom := clampf(float(box[3]),0,1)
	var w := right-left
	var h := bottom-top
	if w <= 0.0 or h <= 0.0:
		return {}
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
				if id > 0 and ranges[index] > 0.0 and (not surface or vertical.size()==ranges.size() and vertical[index]==1):
					if not groups.has(id):
						groups[id] = []
					groups[id].append(float(ranges[index]))
			elif u < left-w*.12 or u > right+w*.12 or v < top-h*.12 or v > bottom+h*.12:
				if id > 0:
					outside[id] = int(outside.get(id,0))+1
	var best: Array = []
	var best_score := -1.0
	var best_id := 0
	for id in groups:
		var samples: Array = groups[id]
		if samples.size() < min_samples or samples.size() < total*(.18 if surface else .10):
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
		if consistent.size() < min_samples or consistent.size() < samples.size()*.65:
			continue
		var score := float(consistent.size()) / (1.0 + (.0 if surface else .05)*spill)
		if score > best_score:
			best = consistent
			best_score = score
			best_id = int(id)
	if best.is_empty():
		return {}
	best.sort()
	# Use a robust near-side percentile rather than a far surface or a single noisy ray.
	return {"distance_m":float(best[floori((best.size()-1)*.25)]),"collider_id":best_id}

static func estimate(box: Array, grid: Dictionary, surface := false) -> float:
	return float(associate(box,grid,surface).get("distance_m",-1.0))

# Localized range footprints are anonymous geometry, not scene class labels.
static func localized_regions(grid: Dictionary) -> Array:
	var ranges: PackedFloat32Array=grid.get("ranges",PackedFloat32Array())
	var ids: PackedInt64Array=grid.get("ids",PackedInt64Array())
	var vertical: PackedByteArray=grid.get("vertical",PackedByteArray())
	if ranges.size()!=COLS*ROWS or ids.size()!=ranges.size() or vertical.size()!=ranges.size():
		return []
	var groups: Dictionary={}
	for y in range(ROWS):
		for x in range(COLS):
			var i:=y*COLS+x
			if ids[i]==0 or ranges[i]<=.05:
				continue
			var id:=ids[i]
			if not groups.has(id):
				groups[id]={"left":x,"right":x,"top":y,"bottom":y,"distances":[],"vertical":0}
			var g: Dictionary=groups[id]
			g["left"]=mini(int(g["left"]),x)
			g["right"]=maxi(int(g["right"]),x)
			g["top"]=mini(int(g["top"]),y)
			g["bottom"]=maxi(int(g["bottom"]),y)
			g["distances"].append(float(ranges[i]))
			g["vertical"]=int(g["vertical"])+int(vertical[i])
	var regions: Array=[]
	for id in groups:
		var g: Dictionary=groups[id]
		var samples: Array=g["distances"]
		if samples.size()<3 or int(g["vertical"])<2:
			continue
		samples.sort()
		var meters:=float(samples[floori((samples.size()-1)*.25)])
		if meters>6.0:
			continue
		var b: Array=[float(g["left"])/COLS,float(g["top"])/ROWS,float(int(g["right"])+1)/COLS,float(int(g["bottom"])+1)/ROWS]
		var width:=float(b[2])-float(b[0])
		var height:=float(b[3])-float(b[1])
		if width*height>.55 or width>.95 or height<.025:
			continue
		regions.append({"box":b,"collider_id":id,"distance_m":meters})
	regions.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return float(a["distance_m"])<float(b["distance_m"]))
	return regions

static func overlap(a: Array,b: Array) -> float:
	if a.size()!=4 or b.size()!=4:
		return 0.0
	var inter:=maxf(0,minf(float(a[2]),float(b[2]))-maxf(float(a[0]),float(b[0])))*maxf(0,minf(float(a[3]),float(b[3]))-maxf(float(a[1]),float(b[1])))
	var aa:=(float(a[2])-float(a[0]))*(float(a[3])-float(a[1]))
	var bb:=(float(b[2])-float(b[0]))*(float(b[3])-float(b[1]))
	return inter/maxf(.000001,aa+bb-inter)

static func fallback_association(box: Array,regions: Array) -> Dictionary:
	var best: Dictionary={}
	var best_score:=0.0
	var second:=0.0
	for r in regions:
		var score:=overlap(box,r["box"])
		if score>best_score:
			second=best_score
			best_score=score
			best=r
		else:
			second=maxf(second,score)
	if best.is_empty() or best_score<.40 or best_score-second<.06:
		return {}
	return best

static func enrich(detections: Array, grid: Dictionary) -> Array:
	var output: Array = []
	var regions := localized_regions(grid)
	for item in detections:
		var d: Dictionary = item.duplicate(true)
		var surface: bool = str(d.get("label","")) in ["wall","door","window","railing"]
		# Tiny signal heads can span a single grid cell. A subsequent live
		# fixture ray must confirm the same anonymous collider before speech.
		var match_result := associate(d.get("box",[]),grid,surface,1 if bool(d.get("navigation_yolo",false)) else 2)
		if match_result.is_empty() and not surface:
			match_result=fallback_association(d.get("box",[]),regions)
		var distance := float(match_result.get("distance_m",-1.0))
		d["collider_id"] = int(match_result.get("collider_id",0))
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

# Forward low-height range fan, independent of image inference.
# On roads the simulator also covers rear approach; collision geometry is
# recorded only for bodies actually hit by a ray, never from scene labels.
static func observed_geometry(hit: Dictionary, player: CollisionObject3D) -> Dictionary:
	var body:=hit.get("collider") as CollisionObject3D
	if body==null:
		return {}
	var shape_index:=int(hit.get("shape",-1))
	if shape_index<0:
		return {}
	var owner:=body.shape_find_owner(shape_index)
	if owner==0 and not body.get_shape_owners().has(owner):
		return {}
	var radius:=0.0
	var origin: Vector3=body.shape_owner_get_transform(owner).origin
	for j in range(body.shape_owner_get_shape_count(owner)):
		var shape:=body.shape_owner_get_shape(owner,j)
		if shape is BoxShape3D:
			radius=maxf(radius,Vector2(shape.size.x,shape.size.z).length()*.5)
		elif shape is CapsuleShape3D or shape is CylinderShape3D or shape is SphereShape3D:
			radius=maxf(radius,float(shape.get("radius")))
	radius+=Vector2(origin.x,origin.z).length()
	# Broad walls/floors do not qualify as compact moving-body envelopes.
	if radius<=.05 or radius>3.5:
		return {}
	var center:=Vector2(body.global_position.x,body.global_position.z)
	var user:=Vector2(player.global_position.x,player.global_position.z)
	return {"world_center":center,"relative_center":center-user,"collision_radius":radius}

static func body_hits(player: CollisionObject3D, wide := false, road := false, rear:=true) -> Array:
	var hits: Array = []
	var world := player.get_world_3d()
	if world==null:
		return hits
	var query := PhysicsRayQueryParameters3D.new()
	var excluded: Array[RID] = [player.get_rid()]
	query.exclude=excluded
	var space := world.direct_space_state
	var steps:=72 if road and rear else (48 if wide else 35)
	var reach:=30.0 if road else 5.5
	var geometry: Dictionary={}
	for height in [.13,.30,.55,.85,1.25,1.60]:
		for i in range(-steps,steps+1):
			var angle := float(i)*PI/72.0
			var direction := -player.global_transform.basis.z.rotated(Vector3.UP,angle)
			query.from=player.global_position+Vector3.UP*float(height)
			query.to=query.from+direction*reach
			var hit := space.intersect_ray(query)
			if hit.is_empty():
				continue
			var normal: Vector3 = hit["normal"]
			if absf(normal.y)>.65:
				continue
			var point: Vector3 = hit["position"]
			var rid: RID = hit["rid"]
			var side := "behind" if road and absf(angle)>2.35 else ("left" if angle>.26 else ("right" if angle<-.26 else "ahead"))
			var entry: Dictionary={"collider_id":rid.get_id(),"distance_m":query.from.distance_to(point),"direction":side,"angle":angle,"body":true}
			if road:
				var id:=rid.get_id()
				if not geometry.has(id):
					geometry[id]=observed_geometry(hit,player)
				entry.merge(geometry[id])
			hits.append(entry)
	return hits

static func current_candidates(grid: Dictionary, body: Array, tracks: Dictionary, now: int, previous: Dictionary = {}, road := false) -> Array:
	var groups: Dictionary = {}
	var geometry: Dictionary={}
	var ranges: PackedFloat32Array = grid.get("ranges",PackedFloat32Array())
	var ids: PackedInt64Array = grid.get("ids",PackedInt64Array())
	var vertical: PackedByteArray = grid.get("vertical",PackedByteArray())
	if ranges.size()==COLS*ROWS and ids.size()==ranges.size() and vertical.size()==ranges.size():
		for y in range(2,ROWS):
			for x in range(COLS):
				var i := y*COLS+x
				if ids[i]==0 or vertical[i]==0 or ranges[i]<=.05 or ranges[i]>8.0:
					continue
				var u := (x+.5)/COLS
				var side := "left" if u<1.0/3.0 else ("right" if u>2.0/3.0 else "ahead")
				_add_range(groups,ids[i],ranges[i],side,false)
	for hit in body:
		var id:=int(hit["collider_id"])
		_add_range(groups,id,float(hit["distance_m"]),str(hit["direction"]),true)
		if hit.has("relative_center"):
			geometry[id]={"world_center":hit["world_center"],"relative_center":hit["relative_center"],"collision_radius":hit["collision_radius"]}
	var result: Array = []
	for id in groups:
		var all_entries: Array = groups[id]
		var body_entries: Array = []
		for entry in all_entries:
			if entry["body"]:
				body_entries.append(entry)
		var entries: Array = body_entries if not body_entries.is_empty() else all_entries
		entries.sort_custom(func(a: Dictionary,b: Dictionary) -> bool: return float(a["distance_m"])<float(b["distance_m"]))
		# A short, low body ray can be the only hit on a thin pole or cropped bin.
		# Retain even a single close body hit; require two camera samples.
		if entries.size()<2 and (body_entries.is_empty() or float(entries[0]["distance_m"])>3.5):
			continue
		var closest: Dictionary = entries[floori((entries.size()-1)*.10)]
		var distance := float(closest["distance_m"])
		var track: Dictionary = tracks.get(id,{})
		var named := not track.is_empty() and now-int(track.get("seen",-10000))<=15000 and now-int(track.get("last_live",track.get("seen",-10000)))<=(1000 if road else 400)
		var side_limit := 3.5 if closest["direction"]!="ahead" else 4.6
		if road:
			if distance>30.0:
				continue
		else:
			if not named and distance>side_limit:
				continue
			if named and distance>6.0:
				continue
		var votes := {"left":0,"ahead":0,"right":0,"behind":0}
		for entry in entries:
			if float(entry["distance_m"])<=distance+.35:
				votes[entry["direction"]]=int(votes[entry["direction"]])+1
		var direction := str(closest["direction"])
		for side in votes:
			if int(votes[side])>int(votes[direction]):
				direction=side
		var old := str(previous.get(str(id),""))
		if votes.has(old) and int(votes[old])>0 and int(votes[old])+1>=int(votes[direction]):
			direction=old
		var label_name := str(track["label"]) if named else "unidentified obstacle"
		var item: Dictionary={"key":str(id),"collider_id":id,"label":label_name,"direction":direction,
			"distance_m":maxf(.1,snappedf(distance,.1)),"score":float(track.get("score",0.0)) if named else 0.0,
			"distance_source":"simulator_live_range","body_hit":not body_entries.is_empty()}
		item.merge(geometry.get(id,{}))
		result.append(item)
	return rank(result)

static func _add_range(groups: Dictionary,id: int,distance: float,side: String,body: bool) -> void:
	if id==0 or distance<=.05:
		return
	if not groups.has(id):
		groups[id]=[]
	groups[id].append({"distance_m":distance,"direction":side,"body":body})
