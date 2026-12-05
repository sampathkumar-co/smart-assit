extends Control

const BOX_COLOR := Color("#55e4cb")
const LABEL_COLOR := Color("#133d3b")
var detections: Array = []

func set_detections(value: Array) -> void:
	detections = value
	queue_redraw()

func _draw() -> void:
	var boxes: Array[Rect2] = []
	for detection in detections:
		var box: Array = detection["box"]
		var rect := Rect2(Vector2(box[0], box[1]) * size, Vector2(box[2] - box[0], box[3] - box[1]) * size)
		boxes.append(rect)
		draw_rect(rect, BOX_COLOR, false, 2.0)

	var font := ThemeDB.fallback_font
	var placed: Array[Rect2] = []
	for i in range(boxes.size()):
		var detection: Dictionary = detections[i]
		var meters: Variant = detection.get("distance_m")
		var caption := "%s  %.1f m" % [detection["label"],float(meters)] if meters != null else "%s  range N/A" % detection["label"]
		var width := font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 10
		var anchor := Vector2(clampf(boxes[i].position.x, 0, maxf(0, size.x - width)), boxes[i].position.y - 20)
		for offset in [0, -22, -44, 22, 44]:
			var position_px := Vector2(anchor.x, clampf(anchor.y + offset, 0, maxf(0, size.y - 20)))
			var tag := Rect2(position_px, Vector2(width, 20))
			if placed.any(func(other: Rect2) -> bool: return other.intersects(tag)):
				continue
			placed.append(tag)
			draw_rect(tag, LABEL_COLOR)
			draw_string(font, position_px + Vector2(5, 15), caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
			break
