extends SceneTree
# Genuine recovered beta.2 7-day save -> 30-day epoch, then real 30x30.
# Explicit QA-only readiness fixture (levels/online/energy), no fake outcomes.
const B=preload("res://scripts/season_tournament.gd")
const T=preload("res://scripts/season_tournament_adapter.gd")
const Guild=preload("res://scripts/guilds.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
var game:Node
var failures:=0
var checks:=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg)
func step(at:int)->bool:
	var r:Dictionary=game.activity_process_due_until(at)
	check(r.get("ok",false),"canonical exact boundary "+str(at)+" "+str(r.get("error","")))
	return bool(r.get("ok",false))
func ready(a:Dictionary)->void:
	a["level"]=maxi(20,int(a["level"]));a["online"]=true;a["energy"]=100.0;a["energy_time"]=game.time_min
	game.activity_data["physiology"].erase(a["id"])
	Scheduler.transition_presence(game,str(a["id"]),true)
func actor_ids()->Dictionary:
	var out:Dictionary={"player":true}
	for a in game.npcs:out[a["id"]]=true
	return out
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1
	var old_path:String=""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fixture-path="):old_path=arg.trim_prefix("--fixture-path=")
	if old_path.is_empty():quit(1);return
	var old:Variant=game._read_save_data(old_path)
	check(old is Dictionary and old.get("season_days")==7 and not old.has("season_tournaments") and not old["season_state"].has("calendar_epoch"),"genuine old source save without new epoch or bracket")
	if not old is Dictionary:quit(1);return
	game.save_enabled=false
	game.save_path="user://tournament_mass_legacy_qa_%d.save"%OS.get_process_id()
	var target_path:String=ProjectSettings.globalize_path(game.save_path)
	check(DirAccess.copy_absolute(old_path,target_path)==OK,"isolated old save copy")
	game.save_enabled=true
	if not game.load_game(false):check(false,"load old actual file");quit(1);return
	check(game.season_days==30 and game.season_state["calendar_epoch"]=="legacy7" and int(game.season_state["end"])==7*1440,"old period closes at original day 7; next length 30")
	check(game.player==old["player"] and game.npcs==old["npcs"] and game.guilds==old["guilds"] and game.rng.state==int(old["rng_state"]), "exact old actor/guild/equipment/RNG domains preserved on load")
	check(game.season_tournaments==B.fresh(),"no fake historic tournaments")
	if not step(7*B.DAY_MS):quit(1);return
	check(game.season_state["index"]==1 and game.season_state["calendar_epoch"]=="season30" and int(game.season_state["start"])==7*1440 and int(game.season_state["end"])==37*1440,"new 30-day epoch starts at actual old boundary")
	check(game.season_state["history"].size()==1 and game.season_state["history"][0]["calendar_epoch"]=="legacy7","old 7-day season history labeled separately")
	check(game.player["equipment"]==old["player"]["equipment"] and game.player["rating"]==old["player"]["rating"],"no equipment or career Elo reset")
	check(game.save_game() and game.load_game(false) and game.season_state["calendar_epoch"]=="season30","migrated epoch durable roundtrip")
	if game.guilds.size()<2:quit(1);return
	var gids:Array=[str(game.guilds[0]["id"]),str(game.guilds[1]["id"])]
	for gid in gids:
		var g:Dictionary=Guild.get_guild(game,gid)
		g["level"]=9;g["recruit_target"]=32;g["next_mass_war_at"]=0.0
		for a in game.npcs:
			if g["members"].size()>=30:break
			if str(a.get("guild_id","")).is_empty():ready(a);Guild._join(game,a,g)
		check(g["members"].size()==30,"fixture 30 actual persistent IDs per guild")
		for a in Guild.members(game,gid):ready(a)
	var c:=T._cycle(game)
	check(c["index"]==1 and c["start_ms"]==7*B.DAY_MS,"new bracket uses distinct post-legacy epoch")
	for gid in gids:
		var g:Dictionary=Guild.get_guild(game,gid)
		check(T._register(game,c,game.get_actor(str(g["leader_id"])),"guild_mass_war"),"actual mass manager registration")
	var board:Dictionary=c["modes"]["guild_mass_war"]
	if not step(B.registration_end(c)):quit(1);return
	B.advance(c,Scheduler.now_ms(game))
	check(board["seeded"].size()==2 and board["rounds"].size()==1,"deterministic mass bracket")
	if board["rounds"].is_empty():quit(1);return
	var row:Dictionary=board["rounds"][0][0]
	if not step(int(row["open_ms"])):quit(1);return
	for gid in gids:
		for a in Guild.members(game,gid):ready(a);T.rsvp_actor(game,row,"guild_mass_war",gid,a,true)
	var gl:=Guild.get_guild(game,str(row["guild_ids"][0]))
	var gr:=Guild.get_guild(game,str(row["guild_ids"][1]))
	var left:=T._ready(game,row,gl,"guild_mass_war")
	var right:=T._ready(game,row,gr,"guild_mass_war")
	check(left.size()==30 and right.size()==30,"two exact mass consent and readiness rosters")
	if left.size()!=30 or right.size()!=30:quit(1);return
	T.rsvp_actor(game,row,"guild_mass_war",str(gr["id"]),game.get_actor(right[-1]),false)
	check(T._ready(game,row,gr,"guild_mass_war").is_empty() and not T._start(game,c,"guild_mass_war",row,left,right),"29/30 consent cannot produce winner or charge combat")
	T.rsvp_actor(game,row,"guild_mass_war",str(gr["id"]),game.get_actor(right[-1]),true)
	var before:Dictionary=game.season_tournaments.duplicate(true)
	var guild_before:Array=game.guilds.duplicate(true)
	var actor_before:Array=game.npcs.duplicate(true)
	var activity_before:Dictionary=game.activity_data.duplicate(true)
	var path:String=game.save_path
	game.save_path="user://missing_tournament_mass_%d/fail.save"%OS.get_process_id()
	check(not T._start(game,c,"guild_mass_war",row,left,right),"fault injected save rejects mass start")
	check(game.season_tournaments==before and game.guilds==guild_before and game.npcs==actor_before and game.activity_data==activity_before,"mass reservation, cooldown, energy and bracket rollback exact")
	game.save_path=path
	c=T._cycle(game);board=c["modes"]["guild_mass_war"];row=board["rounds"][0][0]
	var normal:Array=[Guild.get_guild(game,str(row["guild_ids"][0]))["rating"],Guild.get_guild(game,str(row["guild_ids"][1]))["rating"]]
	check(T._start(game,c,"guild_mass_war",row,left,right),"real exact reserved 30x30")
	if row["status"]!="running":quit(1);return
	var id:String=row["job_id"]
	var reserved:=Scheduler.job(game,id)
	var all_ids:Dictionary={}
	for aid in left+right:
		all_ids[aid]=true
		check(reserved["costs"][aid]==25 and game.energy_of(game.get_actor(aid))==75,"each of sixty actual actors reserves 25 energy")
	check(all_ids.size()==60 and reserved["context"]["left_ids"]==left and reserved["context"]["right_ids"]==right and row["winner"]=="","60 unique immutable roster, no early winner")
	var pending:Dictionary=game.season_tournaments.duplicate(true)
	check(game.load_game(false) and game.season_tournaments==pending,"pending mass bracket durable reload")
	if not step(Scheduler.now_ms(game)):quit(1);return
	var job:=Scheduler.job(game,id)
	check(job.get("status")=="timed" and job["result"]["scoreboard"].size()==60,"actual Combat scoreboard 60")
	if job.get("status")!="timed":quit(1);return
	if not step(int(job["end_ms"])):quit(1);return
	c=T._cycle(game);board=c["modes"]["guild_mass_war"];row=board["rounds"][0][0]
	gl=Guild.get_guild(game,str(row["guild_ids"][0]));gr=Guild.get_guild(game,str(row["guild_ids"][1]))
	check(row["status"]=="settled" and row["result"]["digest"]==job["digest"] and row["result"]["summary"]==B.combat_summary(job["result"]) and (not row["result"].has("combat_result") or row["result"]["combat_result"]==job["result"]) and row["result"]["proof_digest"]==B.proof_digest(row["result"]) and board["champion"]==row["guild_ids"][job["result"]["winner"]],"real 30x30 receipt and actual final winner")
	check(int(gl["mass_wins"])+int(gr["mass_wins"])==1 and int(gl["mass_losses"])+int(gr["mass_losses"])==1 and [gl["rating"],gr["rating"]]==normal,"separate mass Elo and exactly one normal Guild win/loss")
	check(B.validate_loaded(game.season_tournaments,actor_ids(),game.activity_data,Scheduler.now_ms(game)),"whole mass bracket receipt validates")
	var after:Dictionary=game.season_tournaments.duplicate(true)
	check(not row["result"].has("combat_result") or var_to_bytes(row["result"]["combat_result"]).size()<=B.MAX_RAW_BYTES,"bounded optional raw combat evidence")
	check(game.save_game() and game.load_game(false) and game.season_tournaments==after,"completed mass and 30-day cycle persisted")
	check(step(Scheduler.now_ms(game)) and game.season_tournaments==after,"duplicate same boundary no extra receipt")
	print("SEASON MASS LEGACY QA checks=",checks," failures=",failures)
	quit(failures)
