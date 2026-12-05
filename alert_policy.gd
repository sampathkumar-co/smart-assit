extends RefCounted
# Strict closest-only mode: pick the nearest valid range BEFORE applying speech
# cooldowns. A farther object must never fill a gap in the nearest one's cooldown.
static func nearest(candidates: Array) -> Dictionary:
	var best: Dictionary={}
	var best_distance:=INF
	for item in candidates:
		var d: Dictionary=item
		var measured: Variant=d.get("distance_m")
		if measured==null or not (measured is float or measured is int):
			continue
		var distance:=float(measured)
		if not is_finite(distance) or distance<=0.0:
			continue
		if distance<best_distance or (distance==best_distance and str(d.get("key",""))<str(best.get("key",""))):
			best=d
			best_distance=distance
	return best

static func choose(candidates: Array, history: Dictionary, attempts: Dictionary, now: int) -> Dictionary:
	var d:=nearest(candidates)
	if d.is_empty():
		return {}
	var key:=str(d.get("key",""))
	var distance:=float(d["distance_m"])
	var last: Dictionary=history.get(key,{})
	var fresh:=last.is_empty()
	var label_changed:=not fresh and str(last.get("label",""))!=str(d.get("label",""))
	var closer:=not fresh and float(last.get("distance_m",99.0))-distance>=.65
	var changed_side:=not fresh and str(last.get("direction",""))!=str(d.get("direction",""))
	var approaching:=bool(d.get("approaching",false))
	var motion_changed:=approaching and not bool(last.get("approaching",false))
	var interval:=2600 if distance<=1.2 else (4500 if distance<=3.5 else 10000)
	if approaching:
		interval=2200
	if now-int(attempts.get(key,-10000))<550:
		return {}
	if not fresh and not label_changed and not closer and not changed_side and not motion_changed and now-int(last.get("at",-10000))<interval:
		return {}
	return d.duplicate()

# Switch away from a farther object immediately when the nearest one changes.
# Same-object updates may interrupt after a short phrase has started.
static func should_interrupt(next: Dictionary, old: Dictionary, old_distance: float, elapsed: int, _history: Dictionary) -> bool:
	if next.is_empty():
		return false
	if next["key"]!=old["key"]:
		return float(next["distance_m"])<old_distance
	if elapsed<400:
		return false
	return (str(old.get("label",""))=="unidentified obstacle" and str(next.get("label",""))!="unidentified obstacle" and old_distance>.8) or (bool(next.get("approaching",false)) and not bool(old.get("approaching",false)))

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
