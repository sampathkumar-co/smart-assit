extends SceneTree
const Simulator=preload("res://simulator.gd")
const Policy=preload("res://alert_policy.gd")
var sim: Control
var folder: String
func _initialize() -> void:
	call_deferred("_run")
func fail(message: String) -> void:
	push_error(message)
	_cleanup()
	quit(1)
func _cleanup() -> void:
	if is_instance_valid(sim):
		sim.set("native_folder","")
		var result: Label=sim.get("result")
		result.free()
		sim.free()
	if not folder.is_empty():
		for file in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(folder.path_join(file))
		DirAccess.remove_absolute(folder)
func request() -> Dictionary:
	var data: Variant=JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("speech.json")))
	return data if data is Dictionary else {}
func _run() -> void:
	folder=ProjectSettings.globalize_path("user://speech-test-%s"%Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	sim=Simulator.new()
	sim.set("native_folder",folder)
	sim.set("current_scene","road")
	sim.set("result",Label.new())
	sim.set("native_phrases",JSON.parse_string(FileAccess.get_file_as_string("res://scripts/native_phrases.json")))
	var near: Dictionary={"key":"near","label":"car","direction":"left","distance_m":3.5,"approaching":true,"closing_mps":2.0,"road_mode":true}
	var far: Dictionary={"key":"far","label":"truck","direction":"right","distance_m":8.0,"approaching":true,"closing_mps":9.0,"road_mode":true}
	var bin: Dictionary={"key":"bin","label":"dustbin","direction":"ahead","distance_m":1.5,"road_mode":true}
	sim.call("_native_announce",[far,near,bin])
	var first:=request()
	if first.get("key")!="far":
		fail("Scheduler did not submit vehicle with shortest approach time: "+str(first))
		return
	var first_id:=int(first["id"])
	sim.call("_native_write","speech-state.json",{"id":first_id,"busy":true,"result":"playing"})
	# Near car becomes more urgent; first truck even leaves the current scan.
	near["distance_m"]=2.0
	near["closing_mps"]=10.0
	for i in range(8):
		sim.call("_native_announce",[near,bin])
		await create_timer(.1).timeout
		if int(request().get("id",-1))!=first_id:
			fail("A moving vehicle phrase was replaced before playback acknowledgment")
			return
	sim.call("_native_write","speech-state.json",{"id":first_id,"busy":false,"result":"done"})
	sim.call("_native_announce",[far,near,bin])
	if int(request().get("id",-1))!=first_id:
		fail("Next phrase started without quiet interval")
		return
	await create_timer(.65).timeout
	sim.call("_native_announce",[near,far,bin])
	var second:=request()
	if second.get("key")!="near":
		fail("Next moving vehicle was not selected from fresh ranges: "+str(second))
		return
	sim.call("_native_write","speech-state.json",{"id":second["id"],"busy":false,"result":"done"})
	sim.call("_native_announce",[near,far,bin])
	await create_timer(.65).timeout
	sim.call("_native_announce",[near,far,bin])
	var third:=request()
	if third.get("key")!="bin":
		fail("Nearest ordinary follow-up missing: "+str(third))
		return
	# A new approaching vehicle can replace ordinary speech well before
	# imminent proximity, but must wait for cancellation acknowledgement.
	var early: Dictionary={"key":"early","label":"car","direction":"left","distance_m":19.0,"closing_mps":5.0,"approaching":true,"road_mode":true,"on_road":true}
	sim.call("_native_write","speech-state.json",{"id":third["id"],"busy":true,"result":"playing"})
	sim.call("_native_announce",[bin,early])
	var cancel:=request()
	if cancel.get("text","not-empty")!="" or int(cancel.get("id",-1))==int(third["id"]):
		fail("Earlier approaching alert did not request serialized cancellation")
		return
	sim.call("_native_announce",[bin,early])
	if int(request().get("id",-1))!=int(cancel["id"]):
		fail("Replacement started before cancellation acknowledgment")
		return
	sim.call("_native_write","speech-state.json",{"id":cancel["id"],"busy":false,"result":"cancelled"})
	sim.call("_native_announce",[bin,early])
	if int(request().get("id",-1))!=int(cancel["id"]):
		fail("Replacement skipped quiet interval")
		return
	await create_timer(.65).timeout
	sim.call("_native_announce",[bin,early])
	if request().get("key")!="early":
		fail("Earlier warning was not submitted after cancellation")
		return
	# Only a predicted contact can replace an already playing moving
	# vehicle sentence; the emergency cue must wait for a stopped ack.
	var active_early:=request()
	var emergency: Dictionary={"key":"rear","label":"car","direction":"behind","distance_m":9.0,"closing_mps":6.0,"approaching":true,"road_mode":true,"on_road":true,"predicted_contact_s":1.2}
	sim.call("_native_write","speech-state.json",{"id":active_early["id"],"busy":true,"result":"playing"})
	sim.call("_native_announce",[early,emergency])
	var stop_ack:=request()
	if stop_ack.get("text","not-empty")!="" or not bool(stop_ack.get("urgent",false)):
		fail("Prediction did not request emergency cancellation")
		return
	sim.call("_native_announce",[early,emergency])
	if request().get("id")!=stop_ack.get("id"):
		fail("Emergency alert overlapped unacknowledged speech")
		return
	sim.call("_native_write","speech-state.json",{"id":stop_ack["id"],"busy":false,"result":"cancelled"})
	sim.call("_native_announce",[early,emergency])
	if request().get("id")!=stop_ack.get("id"):
		fail("Emergency skipped quiet interval")
		return
	await create_timer(.18).timeout
	sim.call("_native_announce",[early,emergency])
	if request().get("key")!="rear" or not bool(request().get("urgent",false)):
		fail("Urgent rear warning failed to start after cancellation")
		return
	print("Actual simulator scheduler: forecast emergency cue, serialized cancellation and normal vehicle sequencing passed")
	_cleanup()
	quit(0)
