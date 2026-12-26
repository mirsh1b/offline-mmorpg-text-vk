extends SceneTree
## Genuine 1000 NPC canonical world, no level/gear/budget grants or actors.
## Compare DOS-sized chunks and different worker counts from the exact same
## saved baseline. The receipts and RNG must be identical, not just totals.
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
var game:Node
var checks=0
var failures=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg)
func _digests()->Dictionary:
	var snapshot:Dictionary=game._capture_save_state(0.0)
	var digest:Dictionary={}
	for key in snapshot:
		if key in ["saved_at_unix","carry","time_scale"]:continue
		digest[key]=Worker.digest(snapshot[key])
	return digest
func _stats()->Dictionary:
	var data:Dictionary=game.activity_data;var categories:Dictionary={};var pending:Dictionary={}
	for row in data.get("receipts",[]):categories[row["kind"]]=int(categories.get(row["kind"],0))+1
	for row in data.get("jobs",{}).values():pending[row["kind"]]=int(pending.get(row["kind"],0))+1
	var online:int=game.online_count()
	return {"time":game.time_min,"npc":game.npcs.size(),"online":online,"jobs":data.get("jobs",{}).size(),"seq":data.get("seq"),"receipts":categories,"pending":pending,"physiology":data.get("physiology",{}).size(),"guilds":game.guilds.size(),"parties":game.parties.size(),"rng":game.rng.state}
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false;game.activity_worker_count=1
	game.save_path="user://activity_world_base_%d.save"%OS.get_process_id()
	check(game.create_character("Время",0,"archer","QA 1000","f2p",927431).get("ok",false),"actual 5-class 1000 NPC baseline")
	game.save_enabled=true;check(game.save_game(),"real baseline save")
	game.save_enabled=false
	var start:int=Time.get_ticks_msec()
	var minutes:int=30
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--minutes="):minutes=int(arg.trim_prefix("--minutes="))
	game.advance_minutes(minutes,false)
	var first:Dictionary=_digests();var metrics:Dictionary=_stats()
	print("CANONICAL COARSE elapsed_ms=",Time.get_ticks_msec()-start," ",JSON.stringify(metrics))
	check(game.time_min==float(minutes) and game.activity_data.get("seq",0)>0,"actual canonical world advances and settles")
	check(game.load_game(false),"same seed baseline recovered")
	game.activity_worker_count=4;start=Time.get_ticks_msec()
	for i in minutes*20:game._advance_world(0.05,false)
	var second:Dictionary=_digests();var fine_metrics:Dictionary=_stats()
	print("CANONICAL FINE elapsed_ms=",Time.get_ticks_msec()-start," ",JSON.stringify(fine_metrics))
	for key in first:
		check(first[key]==second.get(key),"exact canonical digest "+str(key)+" "+str(first[key]).left(12)+" vs "+str(second.get(key)).left(12))
	game.save_path="user://activity_world_final_%d.save"%OS.get_process_id();game.save_enabled=true
	check(game.save_game() and game.load_game(false),"actual canonical full-world pending jobs save reload")
	check(_digests()==second,"all receipts, jobs, RNG, NPC identity and modes exact after reload")
	game.save_enabled=false
	print("ACTIVITY GAME WORLD PARITY checks=",checks," failures=",failures)
	quit(failures)
