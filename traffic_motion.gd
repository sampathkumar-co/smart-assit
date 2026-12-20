extends RefCounted
const VEHICLES=["car","truck","bus","bicycle","motorcycle","train"]
static func vehicle(label_name: String) -> bool:
	return label_name in VEHICLES

# Simulated constant-velocity contact envelope, using measured body centers
# and collider dimensions. A 2D circle is conservative, not an exact collision.
static func contact_time(relative: Vector2, velocity: Vector2, radius: float) -> float:
	var c:=relative.length_squared()-radius*radius
	var a:=velocity.length_squared()
	var b:=2.0*relative.dot(velocity)
	if a<.04 or b>=0.0:
		return INF
	if c<=0.0:
		return 0.0
	var disc:=b*b-4.0*a*c
	if disc<0.0:
		return INF
	var t:=(-b-sqrt(disc))/(2.0*a)
	return t if t>=0.0 else INF

# Relative closing rate from repeated simulated range observations.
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
		var sample: Dictionary={"at":now,"distance":meters,"first_seen":first_seen}
		if enabled and d.has("relative_center") and d.has("world_center"):
			sample["relative_center"]=d["relative_center"]
			sample["world_center"]=d["world_center"]
		samples.append(sample)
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
		var forecast:=INF
		var world_speed:=0.0
		if enabled and sample.has("relative_center") and samples.size()>=2:
			for i in range(samples.size()-2,-1,-1):
				var prior: Dictionary=samples[i]
				var dt:=float(now-int(prior["at"]))/1000.0
				if dt<.08:
					continue
				if dt>1.0 or not prior.has("relative_center") or not prior.has("world_center"):
					break
				var rel: Vector2=sample["relative_center"]
				var before: Vector2=prior["relative_center"]
				var center: Vector2=sample["world_center"]
				var previous_center: Vector2=prior["world_center"]
				world_speed=(center-previous_center).length()/dt
				var velocity: Vector2=(rel-before)/dt
				if world_speed>=.6 and world_speed<=15.0 and velocity.length()<=18.0:
					forecast=contact_time(rel,velocity,float(d.get("collision_radius",0))+.52)
					if is_finite(forecast) and forecast<=6.0:
						closing=maxf(closing,maxf(0.0,-rel.normalized().dot(velocity)))
						motion_ready=true
						receding=false
				break
		d["predicted_contact_s"]=forecast if is_finite(forecast) and forecast<=6.0 else 999.0
		d["observed_world_speed_mps"]=world_speed
		var name:=str(d["label"])
		var is_vehicle:=vehicle(name)
		var min_closing:=1.8
		if enabled and (is_vehicle or name=="person"):
			min_closing=1.0
		var approaching: bool=(closing>=maxf(min_closing,walking_speed+.35 if enabled else walking_speed+.65) and closing<=15.0) or float(d["predicted_contact_s"])<999.0
		d["motion_ready"]=motion_ready
		d["motion_pending"]=enabled and not motion_ready and now-first_seen<1200
		d["receding"]=receding
		d["closing_mps"]=maxf(0,closing)
		d["approaching"]=approaching
		d["traffic_vehicle"]=is_vehicle
		d["time_to_near_s"]=maxf(0,(meters-1.0)/closing) if bool(d["approaching"]) and closing>.05 else 999.0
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


# Simulation-only safety channel: exact scripted actor route, independent of
# camera visibility and learned class. Never used for real camera claims.
# Shared traffic controller: the simulator and its predictor integrate
# the same signal schedule, acceleration and stop line constraints.
const SIGNAL_CYCLE:=32.0
const PEDESTRIAN_START:=16.0
const CAR_ACCEL:=2.5
const CAR_BRAKE:=4.5
const NORTH_STOP_Z:=-.15
const SOUTH_STOP_Z:=-7.85

static func signal_state(clock: float, offset: float) -> String:
	var cycle:=fposmod(clock,SIGNAL_CYCLE)
	if cycle>=PEDESTRIAN_START:
		return "red"
	var phase:=fposmod(cycle+offset,16.0)
	# Opposing phases are eight seconds apart. A one-second all-red
	# interval separates each amber from the next direction's green.
	return "green" if phase>=8.0 and phase<13.0 else ("yellow" if phase>=13.0 and phase<15.0 else "red")

# Dedicated pedestrian phase: both vehicle directions are held red.
# This is a simulator instruction, not real-world crossing authorization.
static func crossing_direction(player: Node3D, target: Vector3, precise:=false) -> String:
	var local:=player.global_basis.inverse()*(target-player.global_position)
	var angle:=atan2(local.x,-local.z)
	if absf(angle)>=deg_to_rad(150.0):
		return "behind"
	if not precise and absf(angle)<=deg_to_rad(30.0):
		return "ahead"
	return "right" if angle>0.0 else "left"

static func crossing_guidance(actors: Array, player: Node3D, clock: float, walk_speed: float) -> Dictionary:
	var pos:=player.global_position
	# Locate the closest entrance from the current footpath.
	if absf(pos.z+4.0)>12.0 or absf(pos.x)<4.55 or absf(pos.x)>7.85:
		return {}
	var side:="west" if pos.x<0.0 else "east"
	var entrance:=Vector3(signf(pos.x)*5.0,pos.y,-4.0)
	var distance:=Vector2(entrance.x-pos.x,entrance.z-pos.z).length()
	var base: Dictionary={"key":"crossing:"+side,"label":"pedestrian crossing","direction":"ahead","distance_m":maxf(.1,distance),"crossing_guidance":true,"nav_info":true,"road_mode":true,"on_road":false,"signal_state":"locate","valid_for_s":0.0,"remaining_s":0.0}
	if absf(pos.z+4.0)>.75 or absf(pos.x)>5.45:
		base["direction"]=crossing_direction(player,entrance)
		return base
	var opposite:=Vector3(-signf(pos.x)*4.65,pos.y,-4.0)
	var forward: Vector3=-player.global_basis.z
	forward.y=0.0
	forward=forward.normalized()
	var dx:=opposite.x-pos.x
	var across:=forward.x*signf(dx)
	var projected_exit_z:=pos.z+forward.z*dx/forward.x if across>.01 else INF
	# Move forward only if projected heading stays within the crossing.
	var aligned:=across>.97 and absf(projected_exit_z+4.0)<=.85
	if not aligned:
		base["signal_state"]="align"
		base["direction"]=crossing_direction(player,opposite,true)
		return base
	var cycle:=fposmod(clock,SIGNAL_CYCLE)
	var remaining:=SIGNAL_CYCLE-cycle if cycle>=PEDESTRIAN_START else 0.0
	# Cross to the opposite curb at the current configured walking speed.
	# Allow 3.5 extra seconds for the spoken instruction and reaction.
	var needed:=(absf(pos.x)+4.65)/maxf(.5,walk_speed)+3.5
	var may_cross:=remaining>=needed and signal_state(clock,0)=="red" and signal_state(clock,8)=="red"
	if may_cross:
		# Check the actual scripted vehicle envelopes throughout the
		# crossing interval, including any car clearing a previous green.
		for item in actors:
			var actor: Dictionary=item
			if actor.get("kind")!="car" or not is_instance_valid(actor.get("body")):
				continue
			var future:=actor.duplicate()
			for step in range(ceili(needed/.1)+1):
				if step>0:
					advance_road_actor(future,.1)
				var center:=position_at_phase(future,float(future["phase"]))
				if absf(center.z+4.0)<=3.45 and absf(center.x)<=5.5:
					may_cross=false
					break
			if not may_cross:
				break
	base["distance_m"]=maxf(.1,absf(pos.x)-4.5)
	base["signal_state"]="cross" if may_cross else "wait"
	base["valid_for_s"]=maxf(0.0,remaining-needed) if may_cross else 0.0
	base["remaining_s"]=remaining
	return base

static func position_at_phase(actor: Dictionary, phase: float) -> Vector3:
	var start: Vector3=actor["start"]
	var finish: Vector3=actor["end"]
	return start.lerp(finish,phase if phase<=1.0 else 2.0-phase)

static func advance_road_actor(actor: Dictionary, delta: float) -> void:
	var length: float=actor["start"].distance_to(actor["end"])
	var phase:=float(actor["phase"])
	var clock:=float(actor.get("traffic_clock",0.0))
	var cruise:=float(actor["speed"])
	var speed:=float(actor.get("actual_speed",cruise)) if bool(actor.get("signal_controlled",false)) else cruise
	var direction: Vector3=(actor["end"]-actor["start"]).normalized()*(1.0 if phase<1.0 else -1.0)
	var pos:=position_at_phase(actor,phase)
	var stop_distance:=INF
	if bool(actor.get("signal_controlled",false)):
		var north:=direction.z<0.0
		var offset:=0.0 if north else 8.0
		var stop_z:=NORTH_STOP_Z if north else SOUTH_STOP_Z
		var signed_distance:=(stop_z-pos.z)*signf(direction.z)
		# Already beyond the line: clear the crossing, never reverse or
		# stop a car inside it when the light changes.
		if signal_state(clock+delta,offset)!="green" and signed_distance>=-.001:
			stop_distance=maxf(0.0,signed_distance)
	var target:=cruise
	if is_finite(stop_distance):
		target=minf(cruise,sqrt(2.0*CAR_BRAKE*stop_distance))
	var next_speed:=move_toward(speed,target,(CAR_BRAKE if target<speed else CAR_ACCEL)*delta)
	var distance:=(speed+next_speed)*.5*delta
	if is_finite(stop_distance) and distance>=stop_distance:
		distance=stop_distance
		next_speed=0.0
	actor["phase"]=fposmod(phase+distance/maxf(length,.01),2.0)
	actor["actual_speed"]=next_speed
	actor["traffic_clock"]=fposmod(clock+delta,SIGNAL_CYCLE)

static func route_position(actor: Dictionary, future: float) -> Vector3:
	if not bool(actor.get("signal_controlled",false)):
		var length: float=actor["start"].distance_to(actor["end"])
		var phase:=fposmod(float(actor["phase"])+future*float(actor["speed"])/maxf(length,.01),2.0)
		return position_at_phase(actor,phase)
	var state:=actor.duplicate()
	var remaining:=maxf(0.0,future)
	while remaining>.00001:
		var dt:=minf(remaining,.05)
		advance_road_actor(state,dt)
		remaining-=dt
	return position_at_phase(state,float(state["phase"]))

static func car_surface_range(relative: Vector3, axis: Vector3, cross: Vector3) -> float:
	return maxf(.05,Vector2(maxf(0,absf(relative.dot(axis))-2.0),maxf(0,absf(relative.dot(cross))-.93)).length())

static func forecast_road_actors(actors: Array, player: CharacterBody3D, include_approaches:=false) -> Array:
	var risks: Array=[]
	var origin:=player.global_position
	var velocity:=player.velocity
	for actor in actors:
		if actor.get("kind")!="car" or not is_instance_valid(actor.get("body")):
			continue
		var car: PhysicsBody3D=actor["body"]
		var actual_speed:=float(actor.get("actual_speed",actor["speed"])) if bool(actor.get("signal_controlled",false)) else float(actor["speed"])
		# Red-light stopped vehicles are static obstacles, not approaching
		# traffic. Resume moving-traffic alerts when their speed increases.
		if bool(actor.get("signal_controlled",false)) and actual_speed<=.05:
			continue
		var now_pos:=route_position(actor,0.0)
		var relative:=now_pos-origin
		var axis: Vector3=(actor["end"]-actor["start"]).normalized()
		var cross:=Vector3(-axis.z,0,axis.x)
		# Road car collider is 1.86 by 4.0 m, player radius .27 m.
		# Extra .25 m margin forecasts before actual contact.
		var contact:=INF
		var forecast_actor: Dictionary=actor.duplicate()
		for step in range(121):
			var t:=float(step)*.05
			if step>0:
				advance_road_actor(forecast_actor,.05)
			var offset:=position_at_phase(forecast_actor,float(forecast_actor["phase"]))-(origin+velocity*t)
			if absf(offset.dot(axis))<=2.52 and absf(offset.dot(cross))<=1.45:
				contact=t
				break
		var range_m:=car_surface_range(relative,axis,cross)
		var next_relative:=route_position(actor,.20)-(origin+velocity*.20)
		var closing:=(range_m-car_surface_range(next_relative,axis,cross))/.20
		# A car in the adjacent lane may be approaching quickly without
		# intersecting the predicted path. Rank it by range / closing speed.
		var time_to_near:=maxf(0,(range_m-1.0)/maxf(closing,.01))
		if not is_finite(contact) and not (include_approaches and closing>=.6 and range_m<=30.0 and (time_to_near<=6.0 or range_m<=8.0)):
			continue
		# A car already inside the envelope can still be a fresh immediate
		# danger; don't warn a car moving away from an existing overlap.
		if contact==0.0:
			var next:=route_position(actor,.15)-(origin+velocity*.15)
			if absf(next.dot(axis))>absf(relative.dot(axis))+.05 and absf(next.dot(cross))>=absf(relative.dot(cross))-.05:
				continue
		var local:=player.global_basis.inverse()*relative
		var side: String="ahead" if local.z<=-absf(local.x) else ("behind" if local.z>=absf(local.x) else ("left" if local.x<0 else "right"))
		var id:=car.get_rid().get_id()
		risks.append({"key":str(id),"collider_id":id,"label":"car","direction":side,"distance_m":range_m,"closing_mps":maxf(0,closing),"vehicle_speed_mps":actual_speed,"approaching":true,"road_mode":true,"on_road":true,"predicted_contact_s":contact,"simulation_forecast":is_finite(contact),"simulation_vehicle":true})
	return risks

