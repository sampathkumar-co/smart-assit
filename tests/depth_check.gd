extends SceneTree
const Depth = preload("res://simulator_depth.gd")
func _initialize() -> void:
	var ranges := PackedFloat32Array()
	var ids := PackedInt64Array()
	ranges.resize(Depth.COLS*Depth.ROWS)
	ids.resize(Depth.COLS*Depth.ROWS)
	for y in range(Depth.ROWS):
		for x in range(Depth.COLS):
			var idx := y*Depth.COLS+x
			ranges[idx] = 8.0
			ids[idx] = 9
			if x >= 23 and x <= 40 and y >= 8 and y <= 26:
				ranges[idx] = 2.4
				ids[idx] = 7
	var grid := {"ranges":ranges,"ids":ids}
	var d := Depth.estimate([.35,.2,.65,.76],grid)
	if absf(d-2.4) > .01 or Depth.estimate([.02,.02,.2,.2],grid) >= 0.0:
		push_error("Depth association failed: "+str(d))
		quit(1)
		return
	var vertical := PackedByteArray()
	vertical.resize(ranges.size())
	vertical.fill(1)
	grid["vertical"]=vertical
	if absf(Depth.estimate([.02,.02,.2,.2],grid,true)-8.0)>.01:
		push_error("Wall range incorrectly rejected")
		quit(1)
		return
	for y in range(15,24):
		for x in range(7,16):
			var idx := y*Depth.COLS+x
			ranges[idx]=.7
			ids[idx]=55
	grid["ranges"]=ranges
	grid["ids"]=ids
	var obstacle := Depth.near_obstacle(grid,[])
	if obstacle.get("label")!="unidentified obstacle" or obstacle.get("direction")!="left" or absf(float(obstacle.get("distance_m",0))-.7)>.01:
		push_error("Nearby unclassified surface missed: "+str(obstacle))
		quit(1)
		return
	var ordered := Depth.rank([{"label":"person","direction":"ahead","distance_m":5.0},{"label":"chair","direction":"left","distance_m":.7},{"label":"car","direction":"ahead","distance_m":null}])
	if ordered[0]["label"]!="chair":
		push_error("Nearest-first ranking failed")
		quit(1)
		return
	vertical.fill(0)
	grid["vertical"]=vertical
	if not Depth.near_obstacle(grid,[]).is_empty():
		push_error("Horizontal floor produced an obstacle alert")
		quit(1)
		return
	print("Depth, wall, nearby obstacle, floor rejection and nearest-first checks passed")
	quit(0)
