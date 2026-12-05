extends RefCounted
static func choose(candidates: Array, history: Dictionary, attempts: Dictionary, now: int) -> Dictionary:
	var eligible: Array = []
	for d in candidates:
		var key := str(d.get("key",""))
		var distance := float(d.get("distance_m",99.0))
		var last: Dictionary = history.get(key,{})
		var fresh := last.is_empty()
		var label_changed := not fresh and str(last.get("label",""))!=str(d.get("label",""))
		var closer := not fresh and float(last.get("distance_m",99.0))-distance>=.65
		var changed_side := not fresh and str(last.get("direction",""))!=str(d.get("direction",""))
		var interval := 2600 if distance<=1.2 else (4500 if distance<=3.2 else 10000)
		if now-int(attempts.get(key,-10000))<550:
			continue
		if not fresh and not label_changed and not closer and not changed_side and now-int(last.get("at",-10000))<interval:
			continue
		var candidate: Dictionary = d.duplicate()
		var ahead: bool = str(d.get("direction",""))=="ahead"
		# Anything very close can interrupt a farther alert, including side obstacles.
		var critical := distance<=1.25
		var new_near := (fresh or label_changed) and distance<=3.2
		var approach := ahead and distance<=4.6
		candidate["priority"] = (0 if critical else (1 if new_near else (2 if approach or distance<=3.2 else 3)))
		# A repeated close surface does not indefinitely starve another close object.
		candidate["rank_distance"] = distance + (0.45 if not fresh and not label_changed else 0.0) - (0.2 if ahead else 0.0)
		eligible.append(candidate)
	eligible.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		if int(a["priority"])!=int(b["priority"]):
			return int(a["priority"])<int(b["priority"])
		return float(a["rank_distance"])<float(b["rank_distance"]))
	return {} if eligible.is_empty() else eligible[0]
