extends RefCounted
const VEHICLES=["car","truck","bus","bicycle","motorcycle","train"]
static func vehicle(label_name: String) -> bool:
	return label_name in VEHICLES

# Relative closing rate from repeated simulated range observations; not a collision prediction.
static func update(candidates: Array, memory: Dictionary, now: int, walking_speed: float, enabled: bool) -> Array:
	var result: Array=[]
	var present: Dictionary={}
	# Road rendering and on-device inference can occasionally stall physics
	# sampling. Retain enough history for an actual slope at slower cadences,
	# but never extrapolate from a stale scan.
	var max_gap:=1000 if enabled else 350
	var window:=2000 if enabled else 900
	for item in candidates:
		var d: Dictionary=item.duplicate()
		d["road_mode"]=enabled
		var key:=str(d["key"])
		var meters:=float(d["distance_m"])
		present[key]=true
		var samples: Array=memory.get(key,[])
		var first_seen:=now
		if not samples.is_empty() and now-int(samples[-1]["at"])<=window:
			first_seen=int(samples[-1].get("first_seen",now))
		while not samples.is_empty() and now-int(samples[0]["at"])>window:
			samples.pop_front()
		if not samples.is_empty() and now-int(samples[-1]["at"])>max_gap:
			samples.clear()
		samples.append({"at":now,"distance":meters,"first_seen":first_seen})
		if enabled:
			while samples.size()>7:
				samples.pop_front()
		memory[key]=samples
		var closing:=0.0
		var motion_ready:=false
		var receding:=false
		if samples.size()>=(3 if enabled else 4):
			var slopes: Array[float]=[]
			for i in range(samples.size()-1):
				for j in range(i+1,samples.size()):
					var seconds:=float(int(samples[j]["at"])-int(samples[i]["at"]))/1000.0
					if seconds>=.25:
						slopes.append((float(samples[i]["distance"])-float(samples[j]["distance"]))/seconds)
			if not slopes.is_empty():
				motion_ready=true
				slopes.sort()
				closing=slopes[floori(float(slopes.size()-1)*.5)]
			var latest: Dictionary=samples[-1]
			var recent: Dictionary=samples[maxi(0,samples.size()-4)]
			receding=float(latest["distance"])>float(recent["distance"])+.2
			if enabled:
				var previous: Dictionary=samples[-2]
				# A clear recent increase invalidates an older closing estimate.
				receding=receding or float(latest["distance"])>float(previous["distance"])+.25
			if receding:
				closing=0.0
		# A strong closing movement over a separated pair can give a
		# provisional early warning before the robust median is available.
		if enabled and not motion_ready and samples.size()>=2:
			var oldest: Dictionary=samples[0]
			var newest: Dictionary=samples[-1]
			var seconds:=float(int(newest["at"])-int(oldest["at"]))/1000.0
			var change:=float(oldest["distance"])-float(newest["distance"])
			if seconds>=.15 and change>=.65:
				var early_speed:=change/seconds
				if early_speed>=maxf(3.0,walking_speed+.9) and early_speed<=15.0:
					motion_ready=true
					closing=early_speed
		var name:=str(d["label"])
		var is_vehicle:=vehicle(name)
		var min_closing:=1.8
		if enabled and (is_vehicle or name=="person"):
			min_closing=1.0
		var approaching:=closing>=maxf(min_closing,walking_speed+.35 if enabled else walking_speed+.65) and closing<=15.0
		d["motion_ready"]=motion_ready
		d["motion_pending"]=enabled and not motion_ready and now-first_seen<1200
		d["receding"]=receding
		d["closing_mps"]=maxf(0,closing)
		d["approaching"]=approaching
		d["traffic_vehicle"]=is_vehicle
		d["time_to_near_s"]=maxf(0,(meters-1.0)/closing) if bool(d["approaching"]) else 999.0
		# Avoid distant stationary clutter; a recognized side vehicle has a larger
		# observation envelope, and an unclassified fast-closing return is a warning.
		var normal_limit:=4.6 if d["direction"]=="ahead" else 3.5
		if not enabled:
			result.append(d)
		elif is_vehicle and meters<=30.0:
			result.append(d)
		elif bool(d["approaching"]) and meters<=30.0:
			result.append(d)
		elif meters<=normal_limit or (name!="unidentified obstacle" and meters<=6.0):
			result.append(d)
	for key in memory.keys():
		if not present.has(key):
			var samples: Array=memory[key]
			if not enabled or samples.is_empty() or now-int(samples[-1]["at"])>max_gap:
				memory.erase(key)
	return result
