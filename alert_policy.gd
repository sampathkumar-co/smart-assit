extends RefCounted
# Schedule fresh near obstacles before repeated background surfaces.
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
		var approaching: bool = bool(d.get("approaching",false))
		var arrival := float(d.get("time_to_near_s",999))
		var motion_changed := approaching and not bool(last.get("approaching",false))
		var traffic_urgent := approaching and arrival<=4.5
		var ahead: bool = str(d.get("direction",""))=="ahead"
		var surface: bool = str(d.get("label","")) in ["wall","window","railing"]
		var interval := 2600 if distance<=1.2 else (4500 if distance<=3.5 else 10000)
		if surface and not ahead:
			interval=10000
		if now-int(attempts.get(key,-10000))<550:
			continue
		if traffic_urgent:
			interval=2200
		if not fresh and not label_changed and not closer and not changed_side and not motion_changed and now-int(last.get("at",-10000))<interval:
			continue
		var candidate: Dictionary = d.duplicate()
		var critical := distance<=1.25 and (ahead or fresh or closer) and not (surface and not ahead and not fresh)
		var new_near := (fresh or label_changed) and distance<=3.5
		var approach := ahead and distance<=4.6
		candidate["priority"] = (-1 if traffic_urgent else (0 if critical else (1 if new_near else (2 if approach or distance<=3.5 else 3))))
		candidate["rank_distance"] = arrival if traffic_urgent else distance + (0.6 if not fresh and not label_changed else 0.0) - (0.2 if ahead else 0.0)
		candidate["new_near"]=new_near
		eligible.append(candidate)
	eligible.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		if int(a["priority"])!=int(b["priority"]):
			return int(a["priority"])<int(b["priority"])
		return float(a["rank_distance"])<float(b["rank_distance"]))
	return {} if eligible.is_empty() else eligible[0]

# A 2–3 m obstacle must not wait behind a longer, less relevant announcement.
static func should_interrupt(next: Dictionary, old: Dictionary, old_distance: float, elapsed: int, history: Dictionary) -> bool:
	if next.is_empty() or elapsed<400:
		return false
	if next["key"]==old["key"]:
		return (str(old.get("label",""))=="unidentified obstacle" and str(next.get("label",""))!="unidentified obstacle" and old_distance>.8) or (bool(next.get("approaching",false)) and not bool(old.get("approaching",false)))
	var distance := float(next["distance_m"])
	if bool(next.get("approaching",false)) and float(next.get("time_to_near_s",999))<=4.5:
		if bool(old.get("approaching",false)):
			return float(next.get("time_to_near_s",999))+.9<float(old.get("time_to_near_s",999))
		return not (str(old.get("direction",""))=="ahead" and old_distance<=.8)
	var old_ahead: bool = str(old.get("direction",""))=="ahead"
	# Preserve a warning about an immediate hazard straight ahead.
	if old_ahead and old_distance<=1.25 and distance>=old_distance-.25:
		return false
	if distance<=1.4 and distance+.45<old_distance:
		return true
	var new_near: bool = next.get("new_near",false)
	var old_key := str(old["key"])
	var old_surface: bool = str(old.get("label","")) in ["wall","window","railing"]
	return new_near and distance<=3.5 and (distance+.55<old_distance or (history.has(old_key) and old_distance>1.4) or (old_surface and not old_ahead and elapsed>=750))

static func phrase_for(d: Dictionary, lang: String, templates: Dictionary) -> String:
	var name := str(d.get("label",""))
	var direction := str(d.get("direction","ahead"))
	var meters := float(d.get("distance_m",0))
	var distance := "%.1f" % meters
	var label_phrases: Dictionary = templates.get(name,{})
	var phrase := str(label_phrases.get(direction,""))
	if phrase.is_empty():
		return ""
	if bool(d.get("approaching",false)):
		match lang:
			"te":
				return phrase.trim_suffix(" గుర్తించబడింది.")+" దగ్గరకు వస్తోంది, "+distance+" మీటర్లు."
			"hi":
				return phrase.trim_suffix(" का पता चला है।")+" पास आ रहा है, "+distance+" मीटर।"
			_:
				var spoken_name := "Obstacle" if name=="unidentified obstacle" else name.capitalize()
				return spoken_name+(" approaching ahead" if direction=="ahead" else " approaching from your "+direction)+", "+distance+" meters."
	match lang:
		"te":
			return phrase.trim_suffix(" గుర్తించబడింది.")+", "+distance+" మీటర్ల దూరంలో."
		"hi":
			return phrase.trim_suffix(" का पता चला है।")+", "+distance+" मीटर दूर।"
		_:
			var spoken_name := "Obstacle" if name=="unidentified obstacle" else name.capitalize()
			return spoken_name+(" ahead" if direction=="ahead" else " on your "+direction)+", "+distance+" meters away."
