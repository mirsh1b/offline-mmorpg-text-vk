extends SceneTree
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Guild=preload("res://scripts/guilds.gd")
var game:Node
var checks=0
var failures=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg)
func _advance(ms:int)->bool:
	var r:Dictionary=game.activity_process_due_until(ms)
	check(r.get("ok",false),"actual due boundary %d: %s"%[ms,r.get("error","")])
	return bool(r.get("ok",false))
func _action(ticket:Dictionary,msg:String)->bool:
	check(ticket.get("ok",false) and ticket.get("pending",false) and ticket.has("job_id"),msg+" pending")
	if not ticket.get("ok",false) or not ticket.has("job_id"):return false
	var id:String=ticket["job_id"];var job:Dictionary=Scheduler.job(game,id)
	check(job.get("status")=="timed" and int(job.get("duration_ms",0))==1000,msg+" exact one-second duration")
	if not _advance(int(job["end_ms"])):return false
	check(Scheduler.job(game,id).is_empty(),msg+" receipt release")
	return true
func _actual_level(actor:Dictionary)->bool:
	for i in 12:
		if int(actor["level"])>=2:return true
		if game.energy_of(actor)<12:
			var rest:Dictionary=game.activity_start_rest(actor,"rest",15)
			if not rest.get("ok",false) or not _advance(int(Scheduler.job(game,rest["job_id"])["end_ms"])):return false
		var state:Dictionary=game.activity_start_solo(actor,"dungeon",{"dungeon_id":0,"stage":1})
		if not state.get("ok",false) or not _advance(Scheduler.now_ms(game)):return false
		if not _advance(int(Scheduler.job(game,state["job_id"])["end_ms"])):return false
	return int(actor["level"])>=2
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false;game.activity_worker_count=1
	game.save_path="user://activity_guild_qa_%d.save"%OS.get_process_id()
	check(game.create_character("Гильдия",0,"warrior","QA","f2p",5193781).get("ok",false),"real 1000 NPC world")
	var save_path:String=game.save_path;var before_actor:Dictionary=game.player.duplicate(true);var before_jobs:Dictionary=game.activity_data.duplicate(true)
	game.save_enabled=true;game.save_path="user://missing-guild-%d/fail.save"%OS.get_process_id()
	check(not game.guild_create("Canonical Guild",true).get("ok",false) and game.player==before_actor and game.activity_data==before_jobs,"unwritable durable guild start rollback exact")
	game.save_path=save_path
	var start:Dictionary=game.guild_create("Canonical Guild",true)
	check(start.get("ok",false) and start.get("pending",false) and str(game.player.get("guild_id",""))=="","guild creation does not precede due")
	if not start.get("ok",false):quit(1);return
	var state:Dictionary=game.activity_data.duplicate(true)
	check(game.save_game() and game.load_game(false) and game.activity_data==state,"real guild founding hold and exact pending state reload")
	_action(start,"actual guild founding")
	var gid:String=str(game.player.get("guild_id",""));check(not gid.is_empty(),"actual guild membership after due")
	var left:Array=["player"]
	for a in game.npcs:
		if left.size()>=3:break
		if not str(a.get("guild_id","")).is_empty():continue
		a["online"]=true;a["energy"]=100.0;a["energy_time"]=game.time_min
		Scheduler.transition_presence(game,str(a["id"]),true)
		if _action(Guild.apply(game,a,gid),"actual NPC guild application") and str(a.get("guild_id",""))==gid:left.append(str(a["id"]))
	check(left.size()==3,"actual three canonical members")
	game.save_enabled=false
	for actor_id in left:
		var actor:Dictionary=game.get_actor(str(actor_id));check(_actual_level(actor),"true minimum raid level earned by real bouts")
		# Fixture readiness via real rest, not free energy injection.
		while game.energy_of(actor)<30:
			var r:Dictionary=game.activity_start_rest(actor,"rest",15)
			if not r.get("ok",false):break
			if not _advance(int(Scheduler.job(game,r["job_id"])["end_ms"])):break
	# The real guild cooldown is 10 mins; advance exact scheduler boundary.
	var g:Dictionary=Guild.get_guild(game,gid)
	_advance(maxi(Scheduler.now_ms(game),Scheduler.to_ms(float(g["next_raid_at"]))))
	var gold:int=game.player["gold"];var xp:int=game.player["xp"];var energy:int=game.energy_of()
	game.save_enabled=true;game.set_speed(20)
	var raid:Dictionary=game.guild_raid(0,left,true)
	check(raid.get("ok",false) and raid.get("pending",false) and game.time_scale==1 and game.energy_of()==energy-20 and int(game.player["gold"])==gold and int(game.player["xp"])==xp,"actual manual guild raid reserve, x1, no early rewards")
	if raid.get("ok",false):
		var id:String=raid["job_id"];check(_advance(Scheduler.now_ms(game)),"real raid compute")
		var j:Dictionary=Scheduler.job(game,id)
		if j.get("status")=="manual_turn":
			check(_advance(int(j["due_ms"])),"actual guild manual choice")
			var saved:Dictionary=game.activity_data.duplicate(true)
			check(game.save_game() and game.load_game(false) and game.activity_data==saved,"actual guild manual journal pending reload")
			check(game.manual_auto().get("ok",false),"actual manual to auto")
			j=Scheduler.job(game,id)
		if j.get("status")=="timed":check(_advance(int(j["end_ms"])),"actual guild end")
		check(game.last_battle.get("kind","")=="guild_raid" and game.last_battle.get("canonical_job_id","")==id and Guild.get_guild(game,gid).get("raid_count",0)==1 and not game.activity_busy("player") and game.time_scale==20,"actual guild result once, lock cleared, pace restored")
	game.save_enabled=false
	print("ACTIVITY GAME GUILD QA checks=",checks," failures=",failures)
	quit(failures)
