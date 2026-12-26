extends SceneTree
## Actual natural 1000 NPC day, real canonical receipt/custody/sleep progression,
## immutable identities and exact full save plus real aged offline catch-up.
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Economy=preload("res://scripts/economy.gd")
const Combat=preload("res://scripts/combat.gd")
var game:Node
var checks=0
var failures=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg)
func _ids()->Array:
	var ids:Array=[]
	for a in game.npcs:ids.append([a["id"],a["nick"],a["class_id"]])
	return ids
func _assets()->Dictionary:
	var a:Dictionary={}
	for key in ["gold","xp","level","inventory","equipment","crystals","budget","keys","donated"]:a[key]=game.player.get(key)
	return a.duplicate(true)
func _digests(include_events:bool=true)->Dictionary:
	var data:Dictionary=game._capture_save_state(0.0);var out:Dictionary={}
	for key in data:
		if key in ["saved_at_unix","carry","time_scale"] or (not include_events and key=="events"):continue
		out[key]=Worker.digest(data[key])
	return out
func _stats()->Dictionary:
	var real:Dictionary=game._world_metrics();var act:Dictionary=game.activity_data;var cls:Dictionary={};var slept:int=0;var rest_count:int=0;var online:int=game.online_count();var sleep_hist:Dictionary={};var max_sleep_ms:int=0;var over_eight:int=0
	for a in game.npcs:
		var key:String=str(a["class_id"]);var row:Dictionary=cls.get(key,{"count":0,"level_sum":0,"max_level":0,"rating_sum":0,"gs_sum":0,"power_sum":0,"wins":0,"losses":0,"donated":0})
		row["count"]+=1;row["level_sum"]+=int(a["level"]);row["max_level"]=maxi(row["max_level"],int(a["level"]));row["rating_sum"]+=int(a.get("rating",1000));row["gs_sum"]+=Economy.gear_score(a);row["power_sum"]+=Combat.power(a);row["wins"]+=int(a.get("wins",0));row["losses"]+=int(a.get("losses",0));row["donated"]+=int(a.get("donated",0));cls[key]=row
		var phys:Dictionary=Scheduler.physiology_view(game,str(a["id"]))
		var count:int=int(phys.get("sleep_completions",0));slept+=count;rest_count+=int(phys.get("rest_today_ms",0))
		sleep_hist[str(count)]=int(sleep_hist.get(str(count),0))+1
		var duration:int=int(phys.get("total_sleep_ms",0));max_sleep_ms=maxi(max_sleep_ms,duration)
		if duration>480*60000:over_eight+=1
	return {"time":game.time_min,"online":online,"actor_count":game.npcs.size(),"metrics":real,"classes":cls,"seq":act.get("seq"),"pending":act.get("jobs",{}).size(),"sleep_completions":slept,"sleep_histogram":sleep_hist,"max_actual_sleep_ms":max_sleep_ms,"over_8h_actual_sleep":over_eight,"rest_today_ms":rest_count,"guilds":game.guilds.size(),"parties":game.parties.size(),"rng":game.rng.state}
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false;game.activity_worker_count=0
	game.save_path="user://activity_day_%d.save"%OS.get_process_id()
	check(game.create_character("Рубеж QA",0,"archer","1000 NPC","f2p",927431).get("ok",false),"actual natural 5-class world")
	var ids:Array=_ids();var initial_assets:Dictionary=_assets();var start_ms:int=Time.get_ticks_msec()
	var minutes:int=1440
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--minutes="):minutes=int(arg.trim_prefix("--minutes="))
	var milestones:Array=[mini(60,minutes),mini(360,minutes),mini(720,minutes),minutes];var simulated:int=0
	for raw in milestones:
		var target:int=int(raw)
		if target<=simulated:continue
		game.advance_minutes(target-simulated,false);simulated=target
		check(int(game.time_min)==target and game.activity_status().get("clock_error","").is_empty(),"true chronological world reached "+str(target))
		check(_ids()==ids,"all 1000 identities and classes unchanged")
		var progress:=_stats()
		print("CANONICAL SOAK elapsed_ms=",Time.get_ticks_msec()-start_ms," ",JSON.stringify(progress))
		if target==1440:
			check(int(progress["sleep_completions"])<=1000 and not progress["sleep_histogram"].has("2") and int(progress["over_8h_actual_sleep"])==0,"fresh 24h actual NPC sleep no repeated voluntary completions or >8h sleep")
		if failures>0:quit(failures);return
	check(_assets()==initial_assets,"idle player received no passive free assets")
	var before:Dictionary=_digests();var old_stats:Dictionary=game._world_metrics();var initial_time:float=game.time_min
	game.save_enabled=true
	check(game.save_game(Time.get_unix_time_from_system()-1801.0),"real day save aged 30 minutes")
	var baseline_path:String="user://activity_day_baseline_%d.save"%OS.get_process_id()
	check(DirAccess.copy_absolute(ProjectSettings.globalize_path(game.save_path),ProjectSettings.globalize_path(baseline_path))==OK,"retain exact aged baseline for equal off-duty replay")
	check(game.load_game(false) and _digests()==before,"exact full pending jobs/RNG/actor save reload")
	check(game.load_game(true,false),"actual aged offline catch-up loads")
	var after:Dictionary=_digests(false);var summary:Dictionary=game.offline_summary.duplicate(true);var actual_delta:int=int(game._world_metrics()["fights"])-int(old_stats["fights"])
	print("CANONICAL OFFLINE ",JSON.stringify(summary))
	check(game.time_min==initial_time+30.0 and summary.get("done",false) and int(summary.get("npc_fights",-1))==actual_delta,"actual offline elapsed and authoritative participation summary")
	check(_ids()==ids and _assets()==initial_assets,"offline identities and player non-reward assets preserved")
	# _finish_offline saves to original; retain its actual result, replay the
	# same initial state with explicit off-duty presence and identical clock.
	var final_path:String="user://activity_day_final_%d.save"%OS.get_process_id()
	game.save_path=final_path;check(game.save_game(),"retain actual full natural world for independent class audit")
	check(game.load_game(false) and _digests(false)==after,"exact final save and all pending activity custody")
	game.save_enabled=false;game.save_path=baseline_path
	check(game.load_game(false),"restore exact pre-offline snapshot")
	game.activity_worker_count=1;game.offline_catchup_active=true;Scheduler.transition_presence(game,"player",false)
	for i in 600:game._advance_world(0.05,false)
	game.offline_catchup_active=false;Scheduler.transition_presence(game,"player",true)
	var replay:Dictionary=_digests(false)
	for key in after:check(after[key]==replay.get(key),"offline equal explicit off-duty digest "+str(key))
	game.save_path=final_path;check(game.load_game(false),"restore actual long soak result after comparison")
	game.save_enabled=false
	print("ACTIVITY GAME WORLD SOAK checks=",checks," failures=",failures," result=",final_path)
	quit(failures)
