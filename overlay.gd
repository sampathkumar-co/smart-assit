extends Control
var detections: Array = []
func set_detections(value: Array) -> void:
	detections = value
	queue_redraw()
func _draw() -> void:
	for d in detections:
		var b: Array = d["box"]
		var r := Rect2(Vector2(b[0],b[1])*size,Vector2(b[2]-b[0],b[3]-b[1])*size)
		var color := Color("#55e4cb")
		draw_rect(r,color,false,2.0)
		var label := "%s %.0f%%" % [d["label"],float(d["score"])*100.0]
		var font := ThemeDB.fallback_font
		var width := font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,14).x + 10
		var origin := Vector2(r.position.x,maxf(0,r.position.y-20))
		draw_rect(Rect2(origin,Vector2(width,20)),Color("#133d3b"))
		draw_string(font,origin+Vector2(5,15),label,HORIZONTAL_ALIGNMENT_LEFT,-1,14,Color.WHITE)
