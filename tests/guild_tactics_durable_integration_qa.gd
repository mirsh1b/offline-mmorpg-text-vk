extends SceneTree
## Full 1000-NPC integration gate, isolate user:// and run only when the
## release QA worker and resource coordinator allow a full world/save test.
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Guild=preload("res://scripts/guilds.gd")
const Experience=preload("res://scripts/tactics_experience.gd")
const Role=preload("res://scripts/guild_tactics.gd")
var game:Node
var failures:int=0
var checks:int=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL "+msg)
func stop()->void:
	game.save_enabled=false
	print("TACTICS DURABLE QA checks=",checks," failures=",failures)
	quit(failures)
func advance(ms:int)->bool:
	var r:Dictionary=game.activity_process_due_until(ms)
	check(r.get("ok",false),"canonical exact boundary "+str(r.get("error","")))
	return bool(r.get("ok",false))
func action(ticket:Dictionary)->bool:
	if not ticket.get("ok",false) or not ticket.has("job_id"):check(false,"action reserve "+str(ticket.get("error","")));return false
	return advance(int(Scheduler.job(game,ticket["job_id"])["end_ms"]))
func reload()->bool:
	var ok:bool=game.save_game() and game.load_game(false)
	check(ok,"durable full Game save/reload")
	return ok
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	game.save_path="user://tactics_durable_qa_%d.save"%OS.get_process_id()
	check(game.create_character("QA command",0,"warrior","QA","f2p",5193781).get("ok",false),"real 1000 NPC world")
	if game.player.is_empty():stop();return
	game.save_enabled=true
	if not action(game.guild_create("QA durable command",true)):stop();return
	var gid:String=str(game.player["guild_id"])
	var ids:Array=[]
	for a in game.npcs:
		if ids.size()>=2:break
		if not str(a.get("guild_id","")).is_empty():continue
		a["online"]=true;a["energy"]=100.0;a["energy_time"]=game.time_min
		Scheduler.transition_presence(game,str(a["id"]),true)
		if action(Guild.apply(game,a,gid)) and a["guild_id"]==gid:
			ids.append(a["id"])
	check(ids.size()==2,"created real canonical roster")
	if ids.size()!=2:stop();return
	var commander_id:String=str(ids[0])
	game.save_enabled=true
	check(game.guild_tactics_offer(commander_id).get("ok",false),"durably offer real NPC role")
	if not reload():stop();return
	var g:Dictionary=Guild.get_guild(game,gid)
	check(Role.status(game,g)["offer"].get("npc_id")==commander_id and Role.active(game,g).is_empty(),"pending offer persists and does not grant role")
	var commander:Dictionary=game.get_actor(commander_id)
	commander["online"]=true
	check(Guild.tactics_respond(game,commander,true).get("ok",false),"canonical recipient explicitly accepts")
	if not reload():stop();return
	g=Guild.get_guild(game,gid);commander=game.get_actor(commander_id)
	check(Role.active(game,g).get("npc_id")==commander_id,"accepted appointment survives durable reload")
	# Fixture-only readiness. Keep actual actor identities/gear and use real
	# Combat/Scheduler settlement. No invented tactical XP or battle results.
	for id in ["player"]+ids:
		var a:Dictionary=game.get_actor(str(id));a["level"]=maxi(2,int(a["level"]));a["energy"]=100.0;a["energy_time"]=game.time_min;a["online"]=true;a["break_until"]=0.0
		Scheduler.transition_presence(game,str(a["id"]),true)
	g["next_raid_at"]=game.time_min
	var preview:Dictionary=game.guild_tactics_preview("guild_raid",0,ids,false)
	check(preview.get("ok",false),"prepare exact durable command "+str(preview.get("error","")))
	if not preview.get("ok",false):stop();return
	var booked:Dictionary=game.guild_tactics_book("guild_raid",0,ids,false,preview["plan"]["seal"])
	check(booked.get("ok",false),"book real sealed guild raid "+str(booked.get("error","")))
	if not booked.get("ok",false):stop();return
	var job_id:String=booked["job_id"];var frozen:Dictionary=Scheduler.job(game,job_id).duplicate(true)
	check(frozen["context"].get("tactic_plan")==preview["plan"],"canonical job binds exact prepared plan")
	if not reload():stop();return
	check(Scheduler.job(game,job_id)==frozen,"sealed pending reservation durable and byte-consistent")
	check(Experience.view(game.get_actor(commander_id))["xp"]==0,"no XP before actual execution")
	if not advance(Scheduler.now_ms(game)):stop();return
	var resolved:Dictionary=Scheduler.job(game,job_id).duplicate(true)
	check(resolved.get("status")=="timed" and resolved.get("result",{}).get("tactic_seal")==preview["plan"]["seal"],"actual engine command result sealed")
	if resolved.get("status")!="timed":stop();return
	if not reload():stop();return
	check(Scheduler.job(game,job_id)==resolved,"computed result survives reload before settlement")
	if not advance(int(resolved["end_ms"])):stop();return
	check(Scheduler.job(game,job_id).is_empty(),"canonical settlement releases once")
	var portfolio:Dictionary=Experience.view(game.get_actor(commander_id))
	check(portfolio["xp"]>0 and portfolio["xp"]<=18 and not portfolio["recent"].is_empty(),"positive genuine commander experience; do not lower qualification just to pass")
	if not reload():stop();return
	check(Experience.view(game.get_actor(commander_id))==portfolio and Scheduler.job(game,job_id).is_empty(),"durable experience exact after reload")
	check(Experience.valid_receipt_links([game.player]+game.npcs,game.activity_data),"canonical portfolio receipt link")
	if not reload():stop();return
	check(Experience.view(game.get_actor(commander_id))==portfolio,"repeat reload never duplicates XP")
	stop()
