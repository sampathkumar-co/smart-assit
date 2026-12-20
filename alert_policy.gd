extends RefCounted
const VEHICLES=["car","truck","bus","motorcycle","bicycle","train"]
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


static func predicted_time(d: Dictionary) -> float:
	var t:=float(d.get("predicted_contact_s",999.0))
	return t if is_finite(t) and t>=0.0 and t<=6.0 else INF

static func critical_trajectory(d: Dictionary) -> bool:
	return bool(d.get("road_mode",false)) and bool(d.get("on_road",true)) and predicted_time(d)<=(6.0 if bool(d.get("simulation_forecast",false)) else 4.0)

# Time until the observed surface would be one metre away if the current
# radial closing rate continued. This is NOT a predicted collision.
static func approach_time(d: Dictionary) -> float:
	if is_finite(predicted_time(d)):
		return predicted_time(d)
	if not bool(d.get("approaching",false)) or bool(d.get("receding",false)):
		return INF
	var distance:=float(d.get("distance_m",INF))
	if not is_finite(distance) or distance<=0.0:
		return INF
	if d.has("closing_mps"):
		var speed:=float(d["closing_mps"])
		if not is_finite(speed) or speed<=0.0:
			return INF
		return maxf(0.0,(distance-1.0)/speed)
	# Compatibility for older recorded observations with a precomputed time.
	var time:=float(d.get("time_to_near_s",INF))
	return time if is_finite(time) and time>=0.0 and time<999.0 else INF

# Risk comes from observed proximity and relative closing, not a guarantee of collision.
# Lower tiers are more urgent; 99 means ordinary.
static func hazard_tier(d: Dictionary) -> int:
	var distance:=float(d.get("distance_m",INF))
	if not is_finite(distance) or distance<=0.0:
		return 99
	var name:=str(d.get("label",""))
	var ahead:=str(d.get("direction",""))=="ahead"
	if critical_trajectory(d):
		return 0
	if bool(d.get("ground_hazard",false)):
		return 0 if ahead and distance<=1.4 else (1 if distance<=3.5 else 99)
	if bool(d.get("nav_info",false)):
		return 99
	var approaching:=bool(d.get("approaching",false))
	var time:=approach_time(d)
	if (ahead and distance<=.8) or (approaching and time<=1.5):
		return 0
	if approaching and (time<=5.0 or distance<=8.0):
		return 1
	if name in VEHICLES and distance<=4.5:
		return 2
	return 99

static func hazard_score(d: Dictionary) -> float:
	if bool(d.get("approaching",false)):
		return approach_time(d)
	return float(d.get("distance_m",INF))

# Road warnings use measured relative closing speed and range.
# Crosswise motion is not inferred.
static func moving_traffic(d: Dictionary) -> bool:
	if not bool(d.get("road_mode",false)) or not bool(d.get("on_road",true)) or bool(d.get("ground_hazard",false)):
		return false
	var distance:=float(d.get("distance_m",INF))
	if not is_finite(distance) or distance<=0.0:
		return false
	var name:=str(d.get("label",""))
	if is_finite(predicted_time(d)):
		return true
	if name in VEHICLES:
		return (bool(d.get("approaching",false)) and distance<=30.0) or (bool(d.get("receding",false)) and distance<=4.5)
	return name=="unidentified obstacle" and bool(d.get("approaching",false)) and distance<=30.0

static func traffic_priority(candidates: Array) -> Dictionary:
	var best: Dictionary={}
	for item in candidates:
		var d: Dictionary=item
		if best.is_empty():
			best=d
			continue
		if critical_trajectory(d)!=critical_trajectory(best):
			if critical_trajectory(d):
				best=d
			continue
		var t:=approach_time(d)
		var best_t:=approach_time(best)
		# Finite closing times outrank receding/unknown motion. When times
		# tie (including two receding returns), the closer surface wins.
		var equal_time: bool=t==best_t or (is_finite(t) and is_finite(best_t) and absf(t-best_t)<.001)
		if t<best_t and not equal_time:
			best=d
		elif equal_time:
			var distance:=float(d["distance_m"])
			var best_distance:=float(best["distance_m"])
			if distance<best_distance or (distance==best_distance and str(d["key"])<str(best["key"])):
				best=d
	return best

static func ordinary_target(candidates: Array) -> Dictionary:
	var ordinary: Array=[]
	for d in candidates:
		if hazard_tier(d)==99 and not moving_traffic(d):
			ordinary.append(d)
	return nearest(ordinary)

static func due(d: Dictionary, history: Dictionary, attempts: Dictionary, now: int) -> bool:
	var key:=str(d.get("key",""))
	var distance:=float(d["distance_m"])
	var last: Dictionary=history.get(key,{})
	if now-int(attempts.get(key,-10000))<550:
		return false
	if last.is_empty():
		return true
	if bool(d.get("simulation_vehicle",false)) and bool(last.get("simulation_vehicle",false)):
		return critical_trajectory(d) and not critical_trajectory(last)
	if critical_trajectory(d) and not critical_trajectory(last):
		return true
	if bool(d.get("crossing_guidance",false)):
		return str(d.get("signal_state",""))!=str(last.get("signal_state","")) or str(d.get("direction",""))!=str(last.get("direction",""))
	if bool(d.get("nav_info",false)):
		return str(d.get("signal_state",""))!=str(last.get("signal_state","")) or now-int(last.get("at",-10000))>=15000
	var tier:=hazard_tier(d)
	var label_changed:=str(last.get("label",""))!=str(d.get("label",""))
	var changed_side:=str(last.get("direction",""))!=str(d.get("direction",""))
	var motion_changed:=bool(d.get("approaching",false)) and not bool(last.get("approaching",false))
	if tier!=99:
		var escalated:=tier<int(last.get("hazard_tier",99))
		var repeat_interval:=3000 if tier==0 else (8500 if bool(d.get("road_mode",false)) else 6000)
		return escalated or motion_changed or label_changed or (bool(d.get("road_mode",false)) and opposite_sides(str(last.get("direction","")),str(d.get("direction","")))) or now-int(last.get("at",-10000))>=repeat_interval
	var closer:=float(last.get("distance_m",99.0))-distance>=.65
	var interval:=2600 if distance<=1.2 else (4500 if distance<=3.5 else 10000)
	if bool(d.get("road_mode",false)):
		interval=4000 if distance<=1.2 else 8000
		closer=float(last.get("distance_m",99.0))-distance>=1.5
		changed_side=opposite_sides(str(last.get("direction","")),str(d.get("direction","")))
	return label_changed or changed_side or closer or motion_changed or now-int(last.get("at",-10000))>=interval

static func choose(candidates: Array, history: Dictionary, attempts: Dictionary, now: int) -> Dictionary:
	# Footpath: nearest eligible obstacle, not moving-vehicle priority.
	if not candidates.is_empty() and bool(candidates[0].get("road_mode",false)) and not bool(candidates[0].get("on_road",true)):
		var eligible: Array=[]
		# At a marked crossing, the dedicated wait/cross phase is more
		# useful than a generic lamp colour or nearby ordinary object.
		for d in candidates:
			if bool(d.get("crossing_guidance",false)) and due(d,history,attempts,now):
				return d.duplicate()
		for d in candidates:
			if due(d,history,attempts,now):
				eligible.append(d)
		return nearest(eligible).duplicate()
	var moving: Array=[]
	var immediate: Array=[]
	var unresolved_vehicle:=false
	for item in candidates:
		var d: Dictionary=item
		# Do not start a low-priority phrase merely because the first few
		# samples have not established a visible vehicle's motion.
		if bool(d.get("road_mode",false)) and bool(d.get("on_road",true)) and str(d.get("label","")) in VEHICLES and bool(d.get("motion_pending",false)):
			unresolved_vehicle=true
		if moving_traffic(d) and due(d,history,attempts,now):
			moving.append(d)
		elif bool(d.get("road_mode",false)) and hazard_tier(d)==0 and due(d,history,attempts,now):
			immediate.append(d)
	# A predicted moving-body contact is more urgent than a generic
	# proximity observation.
	var critical: Array=[]
	for d in moving:
		if critical_trajectory(d):
			critical.append(d)
	if not critical.is_empty():
		return traffic_priority(critical).duplicate()
	# Keep an imminent non-traffic hazard first if no phrase is playing.
	if not immediate.is_empty():
		return nearest(immediate).duplicate()
	# Rank every eligible moving vehicle by time to proximity, not just
	# by range or whether a warning has previously completed. The due()
	# cooldown still prevents unnecessary repeats.
	if not moving.is_empty():
		var ranked:=traffic_priority(moving)
		if is_finite(approach_time(ranked)) or not unresolved_vehicle:
			return ranked.duplicate()
	if unresolved_vehicle:
		return {}
	var hazards: Array=[]
	for item in candidates:
		var d: Dictionary=item
		if not moving_traffic(d) and hazard_tier(d)!=99 and due(d,history,attempts,now):
			hazards.append(d)
	hazards.sort_custom(func(a: Dictionary,b: Dictionary) -> bool:
		var ta:=hazard_tier(a)
		var tb:=hazard_tier(b)
		if ta!=tb:
			return ta<tb
		return hazard_score(a)<hazard_score(b))
	if not hazards.is_empty():
		return hazards[0].duplicate()
	# Contextual crossing/signal messages are informational and only run
	# after currently eligible movement warnings and hazards.
	var information: Array=[]
	for d in candidates:
		if bool(d.get("nav_info",false)) and due(d,history,attempts,now):
			information.append(d)
	if not information.is_empty():
		return nearest(information).duplicate()
	# Already-warned hazards must not starve the nearest ordinary object.
	# Never fall through to a second ordinary object on cooldown.
	var closest:=ordinary_target(candidates)
	if not closest.is_empty() and due(closest,history,attempts,now):
		return closest.duplicate()
	return {}

static func opposite_sides(a: String,b: String) -> bool:
	return (a=="left" and b=="right") or (a=="right" and b=="left")

static func should_interrupt(next: Dictionary, old: Dictionary, _old_distance: float, elapsed: int, _history: Dictionary) -> bool:
	if next.is_empty():
		return false
	# Emergency exception to committed traffic sentences: stop and reap
	# a different warning if measured motion forecasts a much earlier contact.
	if critical_trajectory(next) and next.get("key")!=old.get("key"):
		if not critical_trajectory(old) or predicted_time(next)+.6<predicted_time(old):
			return true
	if moving_traffic(old):
		return false
	var next_tier:=hazard_tier(next)
	var old_tier:=hazard_tier(old)
	# On the road, allow a measured approaching hazard with <=4 seconds
	# to proximity to replace an ordinary phrase EARLY. Audio termination
	# and the quiet gap still happen before the new phrase starts.
	if bool(next.get("road_mode",false)) and bool(next.get("on_road",true)) and approach_time(next)<=4.0 and old_tier>0:
		if not is_finite(approach_time(old)) or approach_time(next)+.5<approach_time(old):
			return true
	# Only imminent danger may cut off other non-traffic sentences.
	if next_tier!=0:
		return false
	if next["key"]==old["key"]:
		return old_tier>0
	if old_tier>0:
		return true
	# Avoid two equally urgent hazards endlessly interrupting each other.
	return elapsed>=1000 and hazard_score(next)+1.0<hazard_score(old)

# Emergency sentences are short and do not include stale distance numbers.
static func urgent_road_phrase(d: Dictionary, lang: String) -> String:
	var side:=str(d.get("direction","ahead"))
	var vehicle:=str(d.get("label","")) in VEHICLES
	var moving:=bool(d.get("approaching",false)) or is_finite(predicted_time(d))
	var caution:=critical_trajectory(d) or hazard_tier(d)==0
	match lang:
		"te":
			var where: String={"ahead":"ముందు","behind":"వెనుక","left":"ఎడమవైపు","right":"కుడివైపు"}.get(side,"ముందు")
			return ("జాగ్రత్త! " if caution else "")+where+" "+("వాహనం" if vehicle else "అడ్డంకి")+(" దగ్గరవుతోంది." if moving else ".")
		"hi":
			var where: String={"ahead":"आगे","behind":"पीछे","left":"बाईं ओर","right":"दाईं ओर"}.get(side,"आगे")
			return ("सावधान! " if caution else "")+where+" "+("वाहन" if vehicle else "बाधा")+(" पास आ रही है।" if moving else "।")
		_:
			var name: String=str(d.get("label","")).capitalize() if vehicle else "Obstacle"
			var where: String=" behind you" if side=="behind" else (" ahead" if side=="ahead" else " on your "+side)
			return ("Caution. " if caution else "")+name+where+(", getting closer." if moving else ".")

# Clear, compact road speech. Side indicates measured location, not trajectory.
static func road_phrase(d: Dictionary, lang: String, templates: Dictionary) -> String:
	var name:=str(d.get("label",""))
	var side:=str(d.get("direction","ahead"))
	var distance:=float(d.get("distance_m",0))
	if bool(d.get("ground_hazard",false)):
		var amount: String="%.1f"%distance
		var names: Dictionary={"pothole":["Pothole","రోడ్డు గుంత","गड्ढा"],"open drain":["Open drain","తెరిచిన కాలువ","खुली नाली"],"open manhole":["Open manhole","తెరిచిన మ్యాన్‌హోల్","खुला मैनहोल"]}
		var words: Array=names.get(name,["Ground hazard","నేలపై ప్రమాదం","ज़मीन पर खतरा"])
		match lang:
			"te":
				return "జాగ్రత్త! "+str(words[1]) + (" ముందు" if side=="ahead" else (" ఎడమవైపు" if side=="left" else " కుడివైపు"))+", "+amount+" మీటర్లు."
			"hi":
				return "सावधान! "+str(words[2]) + (" आगे" if side=="ahead" else (" बाईं ओर" if side=="left" else " दाईं ओर"))+", "+amount+" मीटर।"
			_:
				return "Caution. "+str(words[0])+(" ahead" if side=="ahead" else " on your "+side)+", "+amount+" meters."
	if bool(d.get("simulation_vehicle",false)):
		match lang:
			"te":
				return {"ahead":"జాగ్రత్త! ముందు కారు వస్తోంది.","behind":"జాగ్రత్త! వెనుక కారు వస్తోంది.","left":"జాగ్రత్త! ఎడమవైపు కారు వస్తోంది.","right":"జాగ్రత్త! కుడివైపు కారు వస్తోంది."}.get(side,"జాగ్రత్త! కారు.")
			"hi":
				return {"ahead":"सावधान! आगे कार आ रही है।","behind":"सावधान! पीछे कार आ रही है।","left":"सावधान! बाईं ओर कार आ रही है।","right":"सावधान! दाईं ओर कार आ रही है।"}.get(side,"सावधान! कार।")
			_:
				return {"ahead":"Caution! Car approaching ahead.","behind":"Caution! Car approaching from behind.","left":"Caution! Car approaching from the left.","right":"Caution! Car approaching from the right."}.get(side,"Caution! Car.")
	if critical_trajectory(d) or side=="behind":
		return urgent_road_phrase(d,lang)
	var urgent:=hazard_tier(d)==0
	var approaching:=bool(d.get("approaching",false))
	var digits:=str(roundi(distance)) if distance>=3.0 else "%.1f"%distance
	var label_phrases: Dictionary=templates.get(name,{})
	var phrase:=str(label_phrases.get(side,""))
	if phrase.is_empty():
		label_phrases=templates.get("unidentified obstacle",{})
		phrase=str(label_phrases.get(side,""))
		name="unidentified obstacle"
	if phrase.is_empty():
		return ""
	match lang:
		"te":
			var lead: String="జాగ్రత్త! " if urgent else ""
			var detail: String=phrase.trim_suffix(" గుర్తించబడింది.")
			if approaching:
				detail+=" దగ్గరవుతోంది"
			return lead+detail+(" చాలా దగ్గరలో." if distance<=.8 else ", "+digits+" మీటర్లు.")
		"hi":
			var lead: String="सावधान! " if urgent else ""
			var detail: String=phrase.trim_suffix(" का पता चला है।")
			if approaching:
				detail+=" नज़दीक आ रहा है"
			return lead+detail+(" बहुत पास।" if distance<=.8 else ", "+digits+" मीटर।")
		_:
			var lead: String="Caution. " if urgent else ""
			var spoken: String="Obstacle" if name=="unidentified obstacle" else name.capitalize()
			var where: String=" ahead" if side=="ahead" else " on your "+side
			var moving: String=", getting closer" if approaching else ""
			var range_text: String=", very close." if distance<=.8 else (", about "+digits+" meters." if distance>=3.0 else ", "+digits+" meters.")
			return lead+spoken+where+moving+range_text

static func navigation_phrase(d: Dictionary, lang: String) -> String:
	var name:=str(d.get("label",""))
	var side:=str(d.get("direction","ahead"))
	var meters: String="%.1f"%float(d.get("distance_m",0))
	var names: Dictionary={"zebra crossing":["Zebra crossing","జీబ్రా క్రాసింగ్","ज़ेब्रा क्रॉसिंग"],"traffic signal":["Traffic signal","ట్రాఫిక్ సిగ్నల్","ट्रैफिक सिग्नल"],"staircase":["Staircase","మెట్లు","सीढ़ियाँ"],"step":["Step","ఒక మెట్టు","एक सीढ़ी"]}
	var words: Array=names.get(name,[])
	if words.is_empty():
		return ""
	var states: Dictionary={"red":["red","ఎరుపు","लाल"],"yellow":["yellow","పసుపు","पीली"],"green":["green","ఆకుపచ్చ","हरी"]}
	var color: Array=states.get(str(d.get("signal_state","")),["","",""])
	var caution:=bool(d.get("ground_hazard",false))
	match lang:
		"te":
			return ("జాగ్రత్త! " if caution else "")+str(words[1])+(" ముందు" if side=="ahead" else (" ఎడమవైపు" if side=="left" else " కుడివైపు"))+(", "+str(color[1]) if not str(color[1]).is_empty() else "")+", "+meters+" మీటర్లు."
		"hi":
			return ("सावधान! " if caution else "")+str(words[2])+(" आगे" if side=="ahead" else (" बाईं ओर" if side=="left" else " दाईं ओर"))+(", "+str(color[2]) if not str(color[2]).is_empty() else "")+", "+meters+" मीटर।"
		_:
			return ("Caution. " if caution else "")+str(words[0])+(" ahead" if side=="ahead" else " on your "+side)+(", "+str(color[0]) if not str(color[0]).is_empty() else "")+", "+meters+" meters."

static func phrase_for(d: Dictionary, lang: String, templates: Dictionary) -> String:
	if bool(d.get("crossing_guidance",false)):
		var state:=str(d.get("signal_state","wait"))
		var side:=str(d.get("direction","ahead"))
		var key:="cross_"+state+"_"+side if state in ["locate","align"] else ("cross_forward" if state=="cross" else "cross_wait")
		var phrases: Dictionary = {"en": {"cross_locate_ahead": "Zebra crossing ahead. Stay on the footpath.", "cross_locate_left": "Zebra crossing on your left. Stay on the footpath.", "cross_locate_right": "Zebra crossing on your right. Stay on the footpath.", "cross_locate_behind": "Zebra crossing behind you. Stay on the footpath.", "cross_align_left": "Turn left toward the zebra crossing and wait.", "cross_align_right": "Turn right toward the zebra crossing and wait.", "cross_align_behind": "Turn around toward the zebra crossing and wait.", "cross_forward": "Pedestrian phase. Move forward across the zebra crossing.", "cross_wait": "Wait. Do not cross the road."}, "te": {"cross_locate_ahead": "జీబ్రా క్రాసింగ్ ముందుంది. ఫుట్‌పాత్ మీద ఉండండి.", "cross_locate_left": "జీబ్రా క్రాసింగ్ ఎడమవైపు ఉంది. ఫుట్‌పాత్ మీద ఉండండి.", "cross_locate_right": "జీబ్రా క్రాసింగ్ కుడివైపు ఉంది. ఫుట్‌పాత్ మీద ఉండండి.", "cross_locate_behind": "జీబ్రా క్రాసింగ్ వెనుక ఉంది. ఫుట్‌పాత్ మీద ఉండండి.", "cross_align_left": "జీబ్రా క్రాసింగ్ వైపు ఎడమకు తిరిగి ఆగండి.", "cross_align_right": "జీబ్రా క్రాసింగ్ వైపు కుడికి తిరిగి ఆగండి.", "cross_align_behind": "జీబ్రా క్రాసింగ్ వైపు వెనక్కి తిరిగి ఆగండి.", "cross_forward": "పాదచారుల సమయం. జీబ్రా క్రాసింగ్ మీద ముందుకు నడవండి.", "cross_wait": "ఆగండి. రోడ్డు దాటవద్దు."}, "hi": {"cross_locate_ahead": "ज़ेब्रा क्रॉसिंग आगे है। फुटपाथ पर रहें।", "cross_locate_left": "ज़ेब्रा क्रॉसिंग बाईं ओर है। फुटपाथ पर रहें।", "cross_locate_right": "ज़ेब्रा क्रॉसिंग दाईं ओर है। फुटपाथ पर रहें।", "cross_locate_behind": "ज़ेब्रा क्रॉसिंग पीछे है। फुटपाथ पर रहें।", "cross_align_left": "ज़ेब्रा क्रॉसिंग की ओर बाईं तरफ मुड़ें और रुकें।", "cross_align_right": "ज़ेब्रा क्रॉसिंग की ओर दाईं तरफ मुड़ें और रुकें।", "cross_align_behind": "ज़ेब्रा क्रॉसिंग की ओर पीछे मुड़ें और रुकें।", "cross_forward": "पैदल यात्री का समय। ज़ेब्रा क्रॉसिंग पर आगे बढ़ें।", "cross_wait": "रुकिए। सड़क पार न करें।"}}
		var language: Dictionary=phrases.get(lang,phrases["en"])
		return str(language.get(key,language["cross_wait"]))
	if bool(d.get("nav_feature",false)):
		return navigation_phrase(d,lang)
	if bool(d.get("road_mode",false)):
		return road_phrase(d,lang,templates)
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


