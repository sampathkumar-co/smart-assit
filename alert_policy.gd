extends RefCounted
static func choose(candidates: Array, history: Dictionary, attempts: Dictionary, now: int) -> Dictionary:
	var eligible: Array = []
	for d in candidates:
		var key := str(d.get("key",""))
		var distance := float(d.get("distance_m",99.0))
		var last: Dictionary = history.get(key,{})
		var fresh := last.is_empty()
		var changed := not fresh and (str(last.get("label",""))!=str(d.get("label","")) or str(last.get("direction",""))!=str(d.get("direction","")) or float(last.get("distance_m",99.0))-distance>=.5)
		var interval := 2000 if distance<=1.2 else (3500 if distance<=3.2 else 8000)
		if now-int(attempts.get(key,-10000))<850:
			continue
		if not fresh and not changed and now-int(last.get("at",-10000))<interval:
			continue
		var candidate: Dictionary = d.duplicate()
		var urgent: bool = distance<=1.0 and str(d.get("direction",""))=="ahead"
		var new_near := (fresh or str(last.get("label",""))!=str(d.get("label",""))) and distance<=3.2
		candidate["priority"] = (0 if urgent else (1 if new_near else (2 if distance<=3.2 else 3)))
		eligible.append(candidate)
	eligible.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		if int(a["priority"])!=int(b["priority"]):
			return int(a["priority"])<int(b["priority"])
		return float(a["distance_m"])<float(b["distance_m"]))
	return {} if eligible.is_empty() else eligible[0]
