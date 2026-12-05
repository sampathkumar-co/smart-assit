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
	print("Depth association passed: localized 2.4 m object; background rejected")
	quit(0)
