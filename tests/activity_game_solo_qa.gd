extends SceneTree
## Staged real Game solo adapter test. The complete World/Group/noncombat event
## clock is not enabled by this test; we explicitly advance scheduler boundaries
## while its other adapters are being integrated on their own branches.
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Economy=preload("res://scripts/economy.gd")
var game:Node
var checks:=0
var failures:=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg)
func _advance(ms:int)->bool:
	var r:Dictionary=game.activity_process_due_until(ms)
	check(r.get("ok",false),"actual due boundary %d: %s"%[ms,r.get("error","")])
	return bool(r.get("ok",false))
func _receipt_count(actor:Dictionary,id:String)->int:
	var n:=0
	for row in actor.get("combat_stats_history",[]):
		if str(row.get("receipt","")).begins_with(id):n+=1
	return n
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false
	game.activity_worker_count=1
	game.save_path="user://activity_solo_qa_%d.save"%OS.get_process_id()
	check(game.create_character("QA timeline",0,"warrior","QA","f2p",5193781).get("ok",false),"actual persistent world 1000 NPC")
	game.set_speed(0)
	var inv_before:Dictionary=game.player.duplicate(true);var gold_before:int=game.player["gold"];var xp_before:int=game.player["xp"];var time_start:int=Scheduler.now_ms(game)
	game.save_enabled=true
	var started:Dictionary=game.activity_start_solo(game.player,"dungeon",{"dungeon_id":0,"stage":1},true,false)
	check(started.get("ok",false) and started.get("pending",false),"actual production dungeon context reserved")
	if not started.get("ok",false):game.save_enabled=false;quit(1);return
	var id:String=started["job_id"]
	check(game.activity_busy("player") and game.energy_of()==88 and int(game.player["gold"])==gold_before and int(game.player["xp"])==xp_before,"one energy reserve with NO early reward")
	check(not game.activity_start_solo(game.player,"dungeon",{"dungeon_id":0,"stage":1}).get("ok",false),"no overlapping actor job")
	check(_advance(time_start),"pure compute at exact reservation boundary")
	var job:Dictionary=Scheduler.job(game,id);check(job.get("status","")=="timed" and int(job["end_ms"])>time_start,"real canonical duration")
	var end_ms:int=job["end_ms"]
	check(_advance(end_ms-1) and game.activity_busy("player") and int(game.player["gold"])==gold_before and int(game.player["xp"])==xp_before,"no settlement one ms before actual end")
	var before:Dictionary=game.activity_data.duplicate(true);var actor:Dictionary=game.player.duplicate(true);var saved_rng:int=game.rng.state
	check(game.save_game(),"real timed job save")
	check(game.load_game(false) and game.activity_data==before and game.player==actor and game.rng.state==saved_rng,"exact pending job/RNG/actor roundtrip")
	check(_advance(end_ms),"actual end boundary commit")
	check(not game.activity_busy("player") and Scheduler.job(game,id).is_empty() and game.activity_data["receipts"].size()==1,"lock released ONLY after receipt")
	check(_receipt_count(game.player,id)==1,"one real Game stats receipt")
	var settled:Dictionary=game.player.duplicate(true)
	check(_advance(end_ms) and game.player==settled,"repeat time does not settle twice")
	check(game.save_game() and game.load_game(false) and game.player==settled and game.activity_data["receipts"].size()==1,"settled receipt saved/reloaded")
	# Actual next manual 1v1 fight, user authorized world pace x1, grace 60s.
	game.set_speed(20);var manual:Dictionary=game.activity_start_solo(game.player,"dungeon",{"dungeon_id":0,"stage":1},true,true)
	check(manual.get("ok",false) and game.time_scale==1,"manual reservation changes world pace to x1")
	if manual.get("ok",false):
		var mid:String=manual["job_id"]
		check(_advance(Scheduler.now_ms(game)),"manual actual compute")
		var m:Dictionary=Scheduler.job(game,mid)
		if m.get("status","")=="manual_turn":
			check(_advance(int(m["due_ms"])),"actual first manual turn available")
			m=Scheduler.job(game,mid);var snapshot:Dictionary=game.manual_state()
			check(m["status"]=="manual_wait" and int(m["deadline_ms"])-int(m["turn_ms"])==60000 and snapshot.get("choice",{}).get("waiting",false),"exact 60s real turn grace")
			game.set_speed(20);check(game.time_scale==1,"manual speed cannot bypass timeout")
			game.set_speed(0);check(game.time_scale==0,"explicit global pause permitted")
			game.set_speed(5);check(game.time_scale==1,"unpause returns manual x1")
			var choice:Dictionary=Scheduler.manual_choice(game,mid)
			var action:Dictionary=game.activity_manual_action(mid,"step",int(choice["recommended_target"]),str(choice["recommended_skill"]))
			check(action.get("ok",false),"real legal manual action")
			var post:Dictionary=game.activity_data.duplicate(true)
			check(game.load_game(false) and game.activity_data==post,"actual manual timed step saved with whole canonical state")
			m=Scheduler.job(game,mid)
			if m.get("status","")=="manual_turn":
				check(_advance(int(m["due_ms"])),"next actual manual choice")
				m=Scheduler.job(game,mid);check(_advance(int(m["deadline_ms"])),"exact automatic continuation at deadline")
				m=Scheduler.job(game,mid)
				var wait_ms: int = int(game.last_battle.get("manual_wait_ms", 0)) if m.is_empty() else int(m.get("manual_wait_ms",0))
				check(wait_ms>=60000,"actual thinking occupies canonical time even when timeout settles at same boundary")
		m=Scheduler.job(game,mid)
		if m.get("status","")=="timed":check(_advance(int(m["end_ms"])),"manual job committed at real final boundary")
		check(not game.activity_busy("player") and game.time_scale==20 and _receipt_count(game.player,mid)==1,"manual speed restored and actual one receipt")
	game.save_enabled=false
	print("ACTIVITY GAME SOLO QA checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
