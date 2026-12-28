extends SceneTree
## Focused before/after probe. Copy this exact script into the unchanged
## baseline checkout, run --create-baseline once in an isolated QA data
## directory; then run the successor against the same unchanged QA save.
## Compare STATE lines exactly; elapsed/p95 are measurements, not outcomes.
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
var game:Node

func _initialize()->void:_run.call_deferred()

func _run()->void:
	var create:bool=false;var minutes:int=30
	var path:String="user://solo_world_clock_probe_baseline.save"
	for arg in OS.get_cmdline_user_args():
		if arg=="--create-baseline":create=true
		elif arg.begins_with("--minutes="):minutes=clampi(int(arg.trim_prefix("--minutes=")),1,30)
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false
	game.save_path=path;game.activity_worker_count=0
	if create:
		if FileAccess.file_exists(path):push_error("QA baseline already exists; preserve it.");quit(1);return
		game.save_enabled=true
		var generated:Dictionary=game.create_character("QA часы",0,"warrior","QA 1000","f2p",927431)
		if not generated.get("ok",false) or not FileAccess.file_exists(path):push_error("Could not save actual QA baseline.");quit(1);return
	game.save_enabled=false
	if not FileAccess.file_exists(path) or not game.load_game(false) or game.npcs.size()!=1000:push_error("Actual QA baseline unavailable.");quit(1);return
	var begin:int=Scheduler.now_ms(game);var sequence:int=int(game.activity_data.get("seq",0))
	var samples:Array[float]=[];var started:int=Time.get_ticks_usec()
	for i in minutes*20:
		var at:int=Time.get_ticks_usec()
		game._advance_world(0.05,false)
		samples.append(float(Time.get_ticks_usec()-at)/1000.0)
		if not game._activity_clock_error.is_empty():push_error(game._activity_clock_error);quit(1);return
	var elapsed:float=float(Time.get_ticks_usec()-started)/1000.0
	samples.sort()
	var snapshot:Dictionary=game._capture_save_state(0.0);var state:Dictionary={}
	for key in snapshot:
		if key in ["saved_at_unix","carry","time_scale"]:continue
		state[key]=Worker.digest(snapshot[key])
	print("STATE ",JSON.stringify(state))
	print("WORLD_CLOCK_PROBE ",JSON.stringify({"npc":game.npcs.size(),"online":game.online_count(),"start_ms":begin,"end_ms":Scheduler.now_ms(game),"seq_before":sequence,"seq_after":game.activity_data.get("seq",0),"receipts":game.activity_data.get("receipts",[]).size(),"elapsed_ms":elapsed,"p95_slice_ms":samples[mini(samples.size()-1,floori(samples.size()*0.95))],"max_slice_ms":samples[-1]}))
	var valid:bool=Scheduler.now_ms(game)==begin+minutes*Scheduler.MS_PER_MINUTE and int(game.activity_data.get("seq",0))>sequence
	quit(0 if valid else 1)
