extends SceneTree
## Exactly the established 1000-NPC, same-seed, 3-second-clock workload.
## Copy this exact script into unchanged beta.4 main and run once with
## --create-baseline, then once against the identical isolated save on the
## successor. STATE, MASS, MANUAL_TEAM and MANUAL lines must match; benchmark is WORLD
## only. The extra genuine replay and manual timeout follow the timed slice.
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Combat=preload("res://scripts/combat.gd")
var game:Node

func _initialize()->void:_run.call_deferred()

func _nearest_matches()->bool:
	# Read the exact authoritative queue independent of any derived index.
	var minimum:int=-1
	for j in game.activity_data["jobs"].values():
		var due:int=int(j["due_ms"])
		if minimum<0 or due<minimum:minimum=due
	return Scheduler.next_due_ms(game)==minimum

func _advance_to(at:int)->bool:
	var now:int=Scheduler.now_ms(game)
	if at<now:return false
	if at>now:game._advance_world(Scheduler.to_minutes(at-now),false)
	else:
		if not game.activity_process_due_until(at).get("ok",false):return false
	return game._activity_clock_error.is_empty() and Scheduler.now_ms(game)==at and _nearest_matches()

func _mass()->bool:
	# Actual persistent actors from this world, no synthetic filler, no
	# reward/occupation mutation. Worker uses the same canonical Combat.
	var sides:Array=[[],[]]
	for i in 60:
		var projected:Dictionary=Worker.project_actor(game.npcs[i])
		if projected.is_empty():return false
		sides[0 if i<30 else 1].append(projected)
	var request:Dictionary={"id":"beta5_parity_mass","seed":711223,"left":sides[0],"right":sides[1],"controlled_ids":[],"detailed":true,"rule":"normal","starting_hp":[],"tactic_plan":{}}
	var solved:Dictionary=Worker.solve(request)
	if not solved.get("ok",false):return false
	var result:Dictionary=solved["result"]
	var session:Dictionary=solved["session"]
	if not session.get("finished",false) or result.get("initial_units",[]).size()!=60 or result.get("events",[]).is_empty() or result.get("contributions",{}).size()!=60:return false
	print("MASS ",JSON.stringify({"session":Worker.digest(session),"result":Worker.digest(result),"events":result["events"].size(),"winner":result["winner"],"rounds":result["rounds"],"duration":result["canonical_duration"]}))
	# One real player-led 2v2 session: execute a recommended legal choice,
	# then auto-resolve. The world job below separately proves the actual
	# clock deadline and receipt. No new progression is granted by this.
	var manual_left:Array=[Worker.project_actor(game.player),sides[0][0]]
	var manual_right:Array=[sides[1][0],sides[1][1]]
	var manual_request:Dictionary={"id":"beta5_parity_manual","seed":392768,"left":manual_left,"right":manual_right,"controlled_ids":["player"],"detailed":true,"rule":"normal","starting_hp":[],"tactic_plan":{}}
	var manual:Dictionary=Worker.solve(manual_request)
	if not manual.get("ok",false):return false
	var manual_session:Dictionary=manual["session"]
	var choice:Dictionary=Combat.battle_choice(manual_session)
	if not choice.get("waiting",false):return false
	var legal:bool=false
	for skill in choice["skills"]:
		if skill["id"]==choice["recommended_skill"] and choice["recommended_target"] in skill["target_indices"]:legal=true;break
	if not legal:return false
	var step:Dictionary=Combat.battle_step(manual_session,int(choice["recommended_target"]),str(choice["recommended_skill"]))
	if not step.get("ok",false):return false
	var manual_result:Dictionary=Combat.battle_result(manual_session) if manual_session.get("finished",false) else Combat.battle_auto(manual_session)
	if not manual_result.get("ok",false):return false
	print("MANUAL_TEAM ",JSON.stringify({"choice":Worker.digest(choice),"step":Worker.digest(step),"session":Worker.digest(manual_session),"result":Worker.digest(manual_result)}))
	return true

func _manual_timeout()->bool:
	# Do not steal a real passive defense lock from the player. Wait only
	# through ordinary exact world slices if a prior NPC challenge is held.
	for _i in 60:
		if not game.activity_busy("player"):break
		if not _advance_to(Scheduler.now_ms(game)+3000):return false
	if game.activity_busy("player"):return false
	var started:Dictionary=game.activity_start_solo(game.player,"dungeon",{"dungeon_id":0,"stage":1,"difficulty":"normal"},true,true)
	if not started.get("ok",false):return false
	var id:String=str(started["job_id"])
	if not _advance_to(Scheduler.now_ms(game)):return false
	var job:Dictionary=Scheduler.job(game,id)
	if job.get("status")!="manual_turn" or not _advance_to(int(job["due_ms"])):return false
	job=Scheduler.job(game,id)
	if job.get("status")!="manual_wait" or job.get("options",{}).get("controlled_ids")!=["player"]:return false
	var turn:int=int(job["turn_ms"]);var deadline:int=int(job["deadline_ms"])
	if deadline-turn!=60000:return false
	var choice:Dictionary=Scheduler.manual_choice(game,id)
	if not choice.get("waiting",false) or int(choice.get("remaining_ms",0))!=60000:return false
	var before:String=Worker.digest(job)
	# A genuine illegal manual selection is rejected without changing job,
	# and legal auto takeover comes from the actual canonical deadline.
	if game.activity_manual_action(id,"step",-1,"invalid").get("ok",false) or Worker.digest(Scheduler.job(game,id))!=before:return false
	if not _advance_to(deadline-1):return false
	if Scheduler.job(game,id).get("status")!="manual_wait" or int(Scheduler.manual_choice(game,id).get("remaining_ms",0))!=1:return false
	if not _advance_to(deadline):return false
	job=Scheduler.job(game,id)
	if not job.is_empty():
		if job.get("status")!="timed" or int(job.get("manual_wait_ms",0))!=60000:return false
		if not _advance_to(int(job["due_ms"])):return false
	var receipt:Dictionary={}
	for row in game.activity_data.get("receipts",[]):
		if row.get("id")==id:receipt=row;break
	var result:Dictionary=game.last_battle
	if receipt.is_empty() or not Scheduler.job(game,id).is_empty() or result.get("canonical_job_id")!=id or int(result.get("manual_wait_ms",0))!=60000 or not game.manual_pending.is_empty():return false
	print("MANUAL ",JSON.stringify({"job_id":id,"turn_ms":turn,"deadline_ms":deadline,"wait_ms":result["manual_wait_ms"],"receipt":Worker.digest(receipt),"result":Worker.digest(result),"before":before,"choice":Worker.digest(choice),"end_ms":receipt["end_ms"],"state":Worker.digest(game._capture_save_state(0.0))}))
	return true

func _run()->void:
	var create:bool=false;var minutes:int=30
	var path:String="user://beta5_combat_clock_parity_baseline.save"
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
	var samples:Array[float]=[];var indexed_slices:int=0;var peak_jobs:int=0;var started:int=Time.get_ticks_usec()
	for i in minutes*20:
		var at:int=Time.get_ticks_usec()
		game._advance_world(0.05,false)
		samples.append(float(Time.get_ticks_usec()-at)/1000.0)
		peak_jobs=maxi(peak_jobs,game.activity_data["jobs"].size())
		if game.has_meta(&"_rubezh_activity_due_index"):indexed_slices+=1
		if not game._activity_clock_error.is_empty():push_error(game._activity_clock_error);quit(1);return
	var elapsed:float=float(Time.get_ticks_usec()-started)/1000.0
	samples.sort()
	var snapshot:Dictionary=game._capture_save_state(0.0);var state:Dictionary={}
	for key in snapshot:
		if key in ["saved_at_unix","carry","time_scale"]:continue
		state[key]=Worker.digest(snapshot[key])
	print("STATE ",JSON.stringify(state))
	print("WORLD_CLOCK_PROBE ",JSON.stringify({"npc":game.npcs.size(),"online":game.online_count(),"start_ms":begin,"end_ms":Scheduler.now_ms(game),"seq_before":sequence,"seq_after":game.activity_data.get("seq",0),"receipts":game.activity_data.get("receipts",[]).size(),"peak_jobs":peak_jobs,"indexed_slices":indexed_slices,"elapsed_ms":elapsed,"p95_slice_ms":samples[mini(samples.size()-1,floori(samples.size()*0.95))],"max_slice_ms":samples[-1]}))
	var valid:bool=Scheduler.now_ms(game)==begin+minutes*Scheduler.MS_PER_MINUTE and int(game.activity_data.get("seq",0))>sequence
	if not valid or not _nearest_matches():push_error("Canonical benchmark state invalid.");quit(1);return
	if not _mass():push_error("Actual mass replay parity probe failed.");quit(1);return
	if not _manual_timeout():push_error("Actual manual deadline parity probe failed.");quit(1);return
	quit(0)
