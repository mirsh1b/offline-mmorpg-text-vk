extends SceneTree
# Controlled legal availability/levels to exercise two real independent
# fixtures in a new 1000-NPC world, not a population/progression forecast.
const B=preload("res://scripts/season_tournament.gd")
const T=preload("res://scripts/season_tournament_adapter.gd")
const G=preload("res://scripts/guilds.gd")
const S=preload("res://scripts/activity_scheduler.gd")
const W=preload("res://scripts/activity_combat_worker.gd")
var game:Node
var failures:=0
var checks:=0
var mode:="guild_war"
func _initialize()->void:_run.call_deferred()
func ck(ok:bool,msg:String,detail:Variant="")->bool:
	checks+=1
	if not ok:failures+=1
	print("CHECK ","PASS" if ok else "FAIL"," ",msg," | ",detail)
	return ok
func stop()->void:
	if game!=null:game.save_enabled=false
	print("BETA12_TOURNAMENT_C01 ",mode," ",checks-failures,"/",checks," failures=",failures)
	quit(0 if failures==0 else 1)
func step(at:int)->bool:
	var r:Dictionary=game.activity_process_due_until(at)
	return ck(r.get("ok",false),"canonical exact boundary "+str(at),r.get("error",""))
func ready(a:Dictionary,fresh_energy:bool=true)->void:
	var now:float=float(game.time_min)
	var energy:int=100 if fresh_energy else game.energy_of(a)
	a["online"]=true;a["energy"]=float(energy);a["energy_time"]=now
	game.activity_data["physiology"].erase(a["id"])
	S.transition_presence(game,str(a["id"]),true)
	if a["id"]=="player":return
	a["break_until"]=0.0;a["fatigue"]=0.0;a["session_start"]=now;a["session_end"]=now+180.0;a["last_online_update"]=now
	a["time_profile"]={"version":1,"free_time":1.0,"flexibility":1.0,"work_kind":"none","work_start_min":0,"work_duration_min":0,"work_week_mask":0,"sleep_minutes":420}
	a["schedule"]["windows"]=[{"start":fposmod(float(game.calendar_minutes()),1440.0),"duration":180.0}]
	a["schedule"]["week_mask"]=127;a["schedule"]["active_days"]=7
	a["base_schedule"]=a["schedule"].duplicate(true)
func get_row(id:String)->Dictionary:return B.match_by_id(T._cycle(game),mode,id)
func guild(id:String)->Dictionary:return G.get_guild(game,id)
func roster(row:Dictionary,side:int)->Array:return T._ready(game,row,guild(str(row["guild_ids"][side])),mode)
func receipt_count(id:String)->int:
	return game.activity_data["receipts"].filter(func(r):return r["id"]==id and r["kind"]==mode).size()
func state()->String:
	return W.digest([game.guilds,game.npcs,game.player,game.activity_data,game.season_tournaments,game.rng.state])
func guild_state(row:Dictionary)->String:
	var actors:Array=[];var groups:Array=[]
	for gid in row["guild_ids"]:
		groups.append(guild(gid))
		for a in G.members(game,gid):actors.append(a)
	return W.digest([groups,actors,row])
func settle(id:String)->Dictionary:
	if not step(S.now_ms(game)):return {}
	var job:Dictionary=S.job(game,id)
	if not ck(job.get("status")=="timed","real engine computed "+id):return {}
	if not step(int(job["end_ms"])):return {}
	if not ck(S.job(game,id).is_empty() and receipt_count(id)==1,"one canonical result receipt",id):return {}
	return job
func actor_ids()->Dictionary:
	var out:Dictionary={"player":true}
	for a in game.npcs:out[a["id"]]=true
	return out
func _run()->void:
	if "--mass" in OS.get_cmdline_user_args():mode="guild_mass_war"
	var size:int=B.MODES[mode]
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not ck(xdg.is_absolute_path() and xdg==OS.get_environment("RUBEZH_SOLO_QA_XDG").simplify_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/"),"isolated test data"):stop();return
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false;game.activity_worker_count=1
	game.save_path="user://beta12_tournament_c01_"+mode+".save"
	if not ck(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and game.create_character("QA F2P",0,"warrior","QA C01","f2p",5193781).get("ok",false) and game.npcs.size()==1000,"actual new solo 1000 NPC world"):stop();return
	game.set_speed(0)
	var gids:Array=[]
	for g in game.guilds.slice(0,4):
		gids.append(str(g["id"]))
		g["level"]=9 if size==30 else 3;g["recruit_target"]=size+1;g["open"]=true;g["min_level"]=1;g["strategy"]="balanced"
		for a in game.npcs:
			if g["members"].size()>=size:break
			if str(a.get("guild_id","")).is_empty():G._join(game,a,g)
		if not ck(g["members"].size()==size,"actual distinct guild members",g["id"]):stop();return
		for a in G.members(game,str(g["id"])):
			if size==30:a["level"]=20
			ready(a)
	var c:=T._cycle(game)
	for gid in gids:
		var g:Dictionary=guild(gid)
		if not ck(T._register(game,c,game.get_actor(str(g["leader_id"])),mode),"actual authoritative registration",gid):stop();return
	if not step(B.registration_end(c)):stop();return
	B.advance(c,S.now_ms(game))
	var rows:Array=c["modes"][mode]["rounds"][0]
	if not ck(rows.size()==2 and rows[0]["guild_ids"].size()==2 and rows[1]["guild_ids"].size()==2 and not rows[0]["guild_ids"][0] in rows[1]["guild_ids"] and not rows[0]["guild_ids"][1] in rows[1]["guild_ids"],"two independent fixtures from four registrations"):stop();return
	var first:String=rows[0]["id"];var second:String=rows[1]["id"]
	if not step(int(rows[0]["open_ms"])):stop();return
	for gid in gids:
		for a in G.members(game,gid):ready(a)
	# Exact real player entry into independent fixture, not privileged officer.
	var own_id:String=rows[1]["guild_ids"][0]
	if size==30:game.player["level"]=20
	ready(game.player)
	var join:Dictionary=game.guild_apply(own_id)
	if not ck(join.get("ok",false),"actual ordinary human join reservation",join.get("error","")) or not step(int(S.job(game,join["job_id"])["end_ms"])):stop();return
	if not ck(game.player["guild_id"]==own_id and not G._can_manage(guild(own_id),game.player),"ordinary F2P member enrolled"):stop();return
	for row in rows:
		for gid in row["guild_ids"]:
			var veto:=""
			if gid==own_id:
				for a in G.members(game,gid):
					if a["id"]!="player" and a["id"]!=guild(gid)["leader_id"]:veto=a["id"];break
			for a in G.members(game,gid):
				if a["id"]=="player":
					if not ck(game.tournament_rsvp(mode,row["id"],true).get("ok",false),"explicit player yes"):stop();return
				elif not ck(T.rsvp_actor(game,row,mode,gid,a,a["id"]!=veto),"independent individual consent"):stop();return
	var ra:=get_row(first);var rb:=get_row(second)
	if not ck(roster(ra,0).size()==size and roster(ra,1).size()==size and roster(rb,0).size()==size and roster(rb,1).size()==size and "player" in roster(rb,0),"two full real ready fixtures; regular F2P selected"):stop();return
	# On a genuine save failure, the normal stop/rollback behavior must survive.
	var path:String=game.save_path
	var saved_state:String=state()
	game.save_enabled=true;game.save_path="user://missing_c01_"+mode+"/fail.save"
	T.tick(game)
	if not ck(state()==saved_state and get_row(first)["status"]=="waiting" and get_row(second)["status"]=="waiting","failed durable reservation leaves both fixtures and all custody unchanged"):stop();return
	game.save_path=path
	ra=get_row(first);rb=get_row(second)
	# Real ordinary guild war creates actual post-settlement cooldown.
	var prior:Dictionary=G.start_scheduled(game,game.get_actor(roster(ra,0)[0]),mode,{"target_guild_id":ra["guild_ids"][1],"member_ids":roster(ra,0)})
	if not ck(prior.get("ok",false),"actual prior ordinary battle",prior.get("error","")):stop();return
	if settle(str(prior["job_id"])).is_empty():stop();return
	ra=get_row(first);rb=get_row(second)
	var cooldown_key:String=G._combat_cooldown_key(mode)
	var cooldown:float=float(guild(ra["guild_ids"][0])[cooldown_key])
	var first_l:=roster(ra,0);var first_r:=roster(ra,1)
	if not ck(first_l.size()==size and first_r.size()==size,"first still has two complete online consented lineups"):stop();return
	var denied:=G.prepare_scheduled(game,game.get_actor(first_l[0]),mode,{"target_guild_id":ra["guild_ids"][1],"member_ids":first_l,"tournament_enemy_ids":first_r,"tournament":{"epoch":T._cycle(game)["id"],"match_id":first},"attend_human":false})
	if not ck(not denied.get("ok",true) and cooldown>float(game.time_min) and "отдыхает после войны" in str(denied.get("error","")),"actual normal rejection, genuine ordinary cooldown",denied):stop();return
	var before_first:String=guild_state(ra)
	var second_left:Array=roster(rb,0);var second_right:Array=roster(rb,1)
	T.tick(game)
	ra=get_row(first);rb=get_row(second)
	if not ck(rb["status"]=="running" and ra["status"]=="waiting" and guild_state(ra)==before_first,"independent second fixture reserves despite first cooldown; first untouched",[ra["status"],rb["status"]]):stop();return
	var id:String=rb["job_id"]
	var reserved:=S.job(game,id)
	if not ck(reserved["real_ids"]==second_left+second_right and reserved["costs"].size()==size*2 and reserved["costs"].values().all(func(v):return v==(25 if size==30 else 15)) and rb["winner"]=="","exact fully charged legitimate participants, no prewinner"):stop();return
	var bracket_before:Dictionary=game.season_tournaments.duplicate(true)
	if not ck(game.load_game(false) and game.season_tournaments==bracket_before and S.job(game,id)==reserved,"pending real fixture survives durable reload exactly"):stop();return
	var settled:=settle(id)
	if settled.is_empty():stop();return
	ra=get_row(first);rb=get_row(second)
	if not ck(rb["status"]=="settled" and rb["result"]["id"]==id and rb["result"]["digest"]==settled["digest"] and rb["result"]["summary"]==B.combat_summary(settled["result"]) and rb["winner"]==rb["guild_ids"][settled["result"]["winner"]] and ra["status"]=="waiting","actual engine outcome only; first has no invented winner",rb["winner"]):stop();return
	var after_second:String=guild_state(rb)
	# Actual time elapses then a fresh legal leisure session gives the
	# original guilds a new opportunity without altering their consent.
	if not step(S.to_ms(cooldown)):stop();return
	ra=get_row(first)
	for gid in ra["guild_ids"]:
		for a in G.members(game,gid):ready(a,false)
	if not ck(roster(ra,0).size()==size and roster(ra,1).size()==size and ra["winner"]=="","original fixture retains exact consent after cooldown"):stop();return
	T.tick(game)
	ra=get_row(first);rb=get_row(second)
	if not ck(ra["status"]=="running" and rb["status"]=="settled" and guild_state(rb)==after_second,"first fixture retries; unrelated winner/custody not rewritten"):stop();return
	var retry_id:String=ra["job_id"];var retry:=settle(retry_id)
	if retry.is_empty():stop();return
	ra=get_row(first);rb=get_row(second)
	if not ck(ra["status"]=="settled" and ra["result"]["digest"]==retry["digest"] and ra["winner"]==ra["guild_ids"][retry["result"]["winner"]] and receipt_count(id)==1 and receipt_count(retry_id)==1,"both real fixtures settle once"):stop();return
	var save:Dictionary=game.season_tournaments.duplicate(true)
	ck(B.validate_loaded(save,actor_ids(),game.activity_data,S.now_ms(game)) and game.save_game() and game.load_game(false) and game.season_tournaments==save,"final exact bracket and receipt-bound reload")
	stop()
