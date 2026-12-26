extends SceneTree
## The actual default, not an injected test gate, must produce a timed result.
const Scheduler=preload("res://scripts/activity_scheduler.gd")
var failures=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	if not ok:failures+=1;push_error("FAIL "+msg)
func _run()->void:
	var game:Node=root.get_node("Game");game.set_process(false);game.save_enabled=false
	check(not game.activity_timing_test_enabled and game.activity_scheduler_enabled(),"default production canonical gate active")
	game.save_path="user://production_gate_qa_%d.save"%OS.get_process_id()
	check(game.create_character("Время",0,"archer","QA","f2p",927431).get("ok",false),"actual production 1000 NPC")
	var xp:int=game.player["xp"];var start:Dictionary=game.player_dungeon(0,1,false)
	check(start.get("ok",false) and start.get("pending",false) and game.player["xp"]==xp and game.activity_busy("player"),"real public battle only reserves, no early rewards")
	if start.get("ok",false) and start.has("job_id"):
		var id:String=start["job_id"];check(game.activity_process_due_until(Scheduler.now_ms(game)).get("ok",false),"actual compute")
		var job:Dictionary=Scheduler.job(game,id)
		check(game.activity_process_due_until(int(job["end_ms"])).get("ok",false) and not game.activity_busy("player") and game.last_battle.get("canonical_job_id")==id,"actual combat end and release")
	game.save_enabled=false
	print("PRODUCTION CANONICAL GATE failures=",failures)
	quit(failures)
