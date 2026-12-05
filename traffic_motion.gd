extends RefCounted
const VEHICLES=["car","truck","bus","bicycle","motorcycle","train"]
static func vehicle(label_name: String) -> bool:
	return label_name in VEHICLES

# Relative closing rate from repeated simulated range observations; not a collision prediction.
static func update(candidates: Array, memory: Dictionary, now: int, walking_speed: float, enabled: bool) -> Array:
	if not enabled:
		memory.clear()
		return candidates
	var result: Array=[]
	var present: Dictionary={}
	for item in candidates:
		var d: Dictionary=item.duplicate()
		var key:=str(d["key"])
		var meters:=float(d["distance_m"])
		present[key]=true
		var samples: Array=memory.get(key,[])
		while not samples.is_empty() and now-int(samples[0]["at"])>900:
			samples.pop_front()
		if not samples.is_empty() and now-int(samples[-1]["at"])>350:
			samples.clear()
		samples.append({"at":now,"distance":meters})
		memory[key]=samples
		var closing:=0.0
		if samples.size()>=4:
			var first: Dictionary=samples[0]
			var seconds:=float(now-int(first["at"]))/1000.0
			if seconds>=.3:
				closing=(float(first["distance"])-meters)/seconds
		var name:=str(d["label"])
		var is_vehicle:=vehicle(name)
		var approaching:=closing>=maxf(1.8,walking_speed+.65) and closing<=15.0
		d["closing_mps"]=maxf(0,closing)
		d["approaching"]=approaching and (is_vehicle or name=="unidentified obstacle")
		d["traffic_vehicle"]=is_vehicle
		d["time_to_near_s"]=maxf(0,(meters-1.0)/closing) if bool(d["approaching"]) else 999.0
		# Avoid distant stationary clutter; a recognized side vehicle has a larger
		# observation envelope, and an unclassified fast-closing return is a warning.
		var normal_limit:=4.6 if d["direction"]=="ahead" else 3.5
		if is_vehicle and meters<=18.0:
			result.append(d)
		elif bool(d["approaching"]) and meters<=12.0:
			result.append(d)
		elif meters<=normal_limit or (name!="unidentified obstacle" and meters<=6.0):
			result.append(d)
	for key in memory.keys():
		if not present.has(key):
			memory.erase(key)
	return result
