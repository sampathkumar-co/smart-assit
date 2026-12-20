extends SceneTree
const Depth = preload("res://simulator_depth.gd")
func _initialize() -> void:
	var ranges := PackedFloat32Array()
	var ids := PackedInt64Array()
	ranges.resize(Depth.COLS*Depth.ROWS)
	ids.resize(Depth.COLS*Depth.ROWS)
	for y in range(Depth.ROWS):
		for x in range(Depth.COLS):
			var idx := y*Depth.COLS+x
			ranges[idx] = 8.0
			ids[idx] = 9
			if x >= 23 and x <= 40 and y >= 8 and y <= 26:
				ranges[idx] = 2.4
				ids[idx] = 7
	var grid := {"ranges":ranges,"ids":ids}
	var d := Depth.estimate([.35,.2,.65,.76],grid)
	if absf(d-2.4) > .01 or Depth.estimate([.02,.02,.2,.2],grid) >= 0.0:
		push_error("Depth association failed: "+str(d))
		quit(1)
		return
	var vertical := PackedByteArray()
	vertical.resize(ranges.size())
	vertical.fill(1)
	grid["vertical"]=vertical
	if absf(Depth.estimate([.02,.02,.2,.2],grid,true)-8.0)>.01:
		push_error("Wall range incorrectly rejected")
		quit(1)
		return
	for y in range(15,24):
		for x in range(7,16):
			var idx := y*Depth.COLS+x
			ranges[idx]=.7
			ids[idx]=55
	grid["ranges"]=ranges
	grid["ids"]=ids
	var obstacle := Depth.near_obstacle(grid,[])
	if obstacle.get("label")!="unidentified obstacle" or obstacle.get("direction")!="left" or absf(float(obstacle.get("distance_m",0))-.7)>.01:
		push_error("Nearby unclassified surface missed: "+str(obstacle))
		quit(1)
		return
	var ordered := Depth.rank([{"label":"person","direction":"ahead","distance_m":5.0},{"label":"chair","direction":"left","distance_m":.7},{"label":"car","direction":"ahead","distance_m":null}])
	if ordered[0]["label"]!="chair":
		push_error("Nearest-first ranking failed")
		quit(1)
		return
	vertical.fill(0)
	grid["vertical"]=vertical
	if not Depth.near_obstacle(grid,[]).is_empty():
		push_error("Horizontal floor produced an obstacle alert")
		quit(1)
		return
	var tracks := {55:{"label":"dustbin","score":.8,"seen":1000},77:{"label":"person","score":.9,"seen":1000}}
	var hits := [{"collider_id":55,"distance_m":.8,"direction":"left"},{"collider_id":55,"distance_m":.9,"direction":"left"},{"collider_id":55,"distance_m":1.0,"direction":"left"},{"collider_id":77,"distance_m":3.5,"direction":"ahead"},{"collider_id":77,"distance_m":3.6,"direction":"ahead"},{"collider_id":77,"distance_m":3.7,"direction":"ahead"}]
	var live := Depth.current_candidates({},hits,tracks,1200)
	if live.size()!=2 or live[0]["label"]!="dustbin":
		push_error("Live range object ranking failed")
		quit(1)
		return
	if not Depth.current_candidates({},[],tracks,1200).is_empty():
		push_error("Passed object retained without current rays")
		quit(1)
		return
	var Policy = preload("res://alert_policy.gd")
	var person := {"key":"77","label":"person","direction":"ahead","distance_m":1.6}
	var dustbin := {"key":"55","label":"dustbin","direction":"left","distance_m":2.0}
	var history := {"77":{"label":"person","direction":"ahead","distance_m":2.2,"at":1000}}
	if not Policy.choose([person,dustbin],history,{},4000).is_empty():
		push_error("Farther dustbin spoke during closest person cooldown")
		quit(1)
		return
	var unknown := Depth.current_candidates({},hits,tracks,17000)
	if unknown.is_empty() or unknown[0]["label"]!="unidentified obstacle":
		push_error("Expired classification reused")
		quit(1)
		return
	var thin := Depth.current_candidates({},[{"collider_id":98,"distance_m":.5,"direction":"right"}],{},1200)
	if thin.size()!=1 or thin[0]["direction"]!="right":
		push_error("Single close body-ray obstacle was dropped")
		quit(1)
		return
	var critical := {"key":"98","label":"pole","direction":"right","distance_m":.5}
	if Policy.choose([person,critical],{}, {},4000).get("label")!="pole":
		push_error("Critical side obstacle was neglected")
		quit(1)
		return
	var nearby := {"key":"55","label":"dustbin","direction":"right","distance_m":2.3}
	var distant := {"key":"77","label":"person","direction":"ahead","distance_m":4.5}
	var selected := Policy.choose([nearby,distant],{}, {},4000)
	if selected.get("label")!="dustbin" or Policy.should_interrupt(selected,distant,4.5,850,{}):
		push_error("2.3 m dustbin failed to interrupt distant person")
		quit(1)
		return
	var templates: Dictionary = {"dustbin":{"right":"dustbin detected on your right."}}
	if Policy.phrase_for(nearby,"en",templates)!="Dustbin on your right, 2.3 meters away.":
		push_error("Exact distance or direction phrasing failed")
		quit(1)
		return
	var near_single := Depth.current_candidates({},[{"collider_id":98,"distance_m":2.3,"direction":"left"}],{},1200)
	if near_single.size()!=1:
		push_error("Single low-body hit at 2.3 m was neglected")
		quit(1)
		return
	var chair_tracks := {55:{"label":"chair","score":.8,"seen":1000,"last_live":5900}}
	var chair_live := Depth.current_candidates({},hits,chair_tracks,6000)
	if chair_live.is_empty() or chair_live[0]["label"]!="chair":
		push_error("Continuous range track lost previously recognized chair")
		quit(1)
		return
	var chair_stale := Depth.current_candidates({},hits,chair_tracks,7000)
	if chair_stale.is_empty() or chair_stale[0]["label"]!="unidentified obstacle":
		push_error("Discontinuous track retained stale chair label")
		quit(1)
		return
	var region_match := Depth.fallback_association([.25,.4,.45,.8],[{"box":[.24,.39,.46,.81],"collider_id":55,"distance_m":2.3}])
	if region_match.get("collider_id")!=55:
		push_error("Localized collider association lost valid partial object")
		quit(1)
		return
	if Policy.should_interrupt({"key":"55","label":"chair","distance_m":2.3},{"key":"55","label":"unidentified obstacle","direction":"ahead"},2.3,600,{}):
		push_error("Generic alert did not upgrade to recognized chair")
		quit(1)
		return
	var far_traffic := {"key":"traffic","label":"car","direction":"right","distance_m":5.0,"approaching":true,"time_to_near_s":.9}
	var nearest_chair := {"key":"chair","label":"chair","direction":"left","distance_m":.8}
	if Policy.choose([far_traffic,nearest_chair],{}, {},4000).get("key")!="traffic":
		push_error("Approaching traffic did not override closest chair")
		quit(1)
		return
	var warned: Dictionary=far_traffic.duplicate()
	warned["at"]=3900
	warned["hazard_tier"]=Policy.hazard_tier(far_traffic)
	if Policy.choose([far_traffic,nearest_chair],{"traffic":warned}, {},4000).get("key")!="chair":
		push_error("Completed traffic warning starved nearest ordinary object")
		quit(1)
		return
	if Policy.choose([far_traffic],{}, {},4100).get("key")!="traffic":
		push_error("Next closest failed after previous object left")
		quit(1)
		return
	if Policy.should_interrupt(nearest_chair,far_traffic,5.0,100,{}) or not Policy.should_interrupt(far_traffic,nearest_chair,.8,100,{}):
		push_error("Hazard interruption policy incorrect")
		quit(1)
		return
	if not Policy.nearest([{"key":"invalid","distance_m":null},{"key":"nan","distance_m":NAN}]).is_empty():
		push_error("Invalid distances accepted")
		quit(1)
		return
	var truck := {"key":"truck","label":"truck","direction":"right","distance_m":3.9}
	if Policy.choose([truck,nearest_chair],{}, {},5000).get("key")!="truck":
		push_error("Nearby heavy vehicle not prioritized")
		quit(1)
		return
	var near_ahead := {"key":"wall","label":"wall","direction":"ahead","distance_m":.6}
	if Policy.choose([near_ahead,nearest_chair],{}, {},5000).get("key")!="wall":
		push_error("Immediate ahead obstacle not prioritized")
		quit(1)
		return
	var farther_chair := {"key":"other","label":"chair","direction":"right","distance_m":2.1}
	var recent_chair: Dictionary=nearest_chair.duplicate()
	recent_chair["at"]=3900
	if not Policy.choose([far_traffic,nearest_chair,farther_chair],{"traffic":warned,"chair":recent_chair}, {},4000).is_empty():
		push_error("Cooldown allowed irrelevant farther object")
		quit(1)
		return
	var road_car: Dictionary={"key":"car","label":"car","direction":"right","distance_m":7.2,"approaching":true,"time_to_near_s":2.0,"road_mode":true}
	var road_templates: Dictionary={"car":{"right":"car detected on your right."}}
	if Policy.phrase_for(road_car,"en",road_templates)!="Car on your right, getting closer, about 7 meters.":
		push_error("Clear road wording failed")
		quit(1)
		return
	road_car["approaching"]=false
	if Policy.phrase_for(road_car,"en",road_templates)!="Car on your right, about 7 meters.":
		push_error("Stationary road wording failed")
		quit(1)
		return
	road_car["direction"]="ahead"
	road_car["distance_m"]=.6
	road_templates["car"]["ahead"]="car detected ahead."
	if Policy.phrase_for(road_car,"en",road_templates)!="Caution. Car ahead, very close.":
		push_error("Immediate danger wording failed")
		quit(1)
		return
	var last_road: Dictionary={"key":"pole","label":"pole","direction":"left","distance_m":2.9,"at":3900}
	var pole_now: Dictionary={"key":"pole","label":"pole","direction":"left","distance_m":2.1,"road_mode":true}
	if Policy.due(pole_now,{"pole":last_road},{},4000):
		push_error("Minor road distance change repeated speech")
		quit(1)
		return
	if not Policy.opposite_sides("left","right") or Policy.opposite_sides("left","ahead"):
		push_error("Road side correction failed")
		quit(1)
		return
	if Policy.should_interrupt({"key":"new","label":"chair","direction":"left","distance_m":2.0},{"key":"old","label":"chair","direction":"right","distance_m":2.2},2.2,1000,{}):
		push_error("Minor nearest change interrupted speech")
		quit(1)
		return
	var moving_near: Dictionary={"key":"car_near","label":"car","direction":"left","distance_m":3.5,"approaching":true,"closing_mps":2.0,"road_mode":true}
	var moving_far: Dictionary={"key":"truck_far","label":"truck","direction":"right","distance_m":8.0,"approaching":true,"closing_mps":9.0,"road_mode":true}
	var choice:=Policy.choose([moving_far,moving_near,nearest_chair],{}, {},5000)
	if choice.get("key")!="truck_far":
		push_error("Faster farther vehicle did not receive earlier warning")
		quit(1)
		return
	if Policy.should_interrupt(moving_far,moving_near,3.5,1500,{}):
		push_error("Moving vehicle sentence was interrupted")
		quit(1)
		return
	var completed: Dictionary=moving_far.duplicate()
	completed["at"]=5000
	completed["moving_traffic"]=true
	completed["hazard_tier"]=Policy.hazard_tier(completed)
	if Policy.choose([moving_near,moving_far,nearest_chair],{"truck_far":completed},{},5600).get("key")!="car_near":
		push_error("Next moving vehicle not selected after completion")
		quit(1)
		return
	# Equal closing speed: nearer first. Equal distance: faster first.
	var equal_speed: Dictionary=moving_far.duplicate()
	equal_speed["closing_mps"]=2.0
	if Policy.choose([equal_speed,moving_near],{},{},5000).get("key")!="car_near":
		push_error("Equal speed did not prioritize nearer vehicle")
		quit(1)
		return
	var equal_distance: Dictionary=moving_far.duplicate()
	equal_distance["distance_m"]=3.5
	if Policy.choose([moving_near,equal_distance],{},{},5000).get("key")!="truck_far":
		push_error("Equal distance did not prioritize faster vehicle")
		quit(1)
		return
	var receding: Dictionary=moving_near.duplicate()
	receding["approaching"]=false
	receding["receding"]=true
	if Policy.choose([receding,moving_far],{},{},5000).get("key")!="truck_far":
		push_error("Receding vehicle outranked approaching vehicle")
		quit(1)
		return
	var footpath_car: Dictionary=moving_far.duplicate()
	var footpath_near: Dictionary=moving_near.duplicate()
	footpath_car["on_road"]=false
	footpath_near["on_road"]=false
	if Policy.choose([footpath_car,footpath_near],{},{},5000).get("key")!="car_near":
		push_error("Footpath nearest priority changed")
		quit(1)
		return
	print("Hazard priority, speed/range approach-time ordering, cooldown and serialized road phrases passed")
	quit(0)
