extends SceneTree
## Dedicated synthetic fixture, genuine canonical 5v5 combat/receipt.
## No user save accessed; NPC identities come from a newly created QA world.
const B=preload("res://scripts/season_tournament.gd")
const T=preload("res://scripts/season_tournament_adapter.gd")
const Guild=preload("res://scripts/guilds.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Seasons=preload("res://scripts/world_seasons.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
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
	a["online"]=true;a["energy"]=100.0;a["energy_time"]=game.time_min
	game.activity_data["physiology"].erase(a["id"])
	Scheduler.transition_presence(game,str(a["id"]),true)
	# Controlled real current leisure interval after the exact day-eight jump.
	# Do not leave an online fixture with its impossible day-zero session end.
	if str(a["id"])!="player":
		var now:float=float(game.time_min)
		a["break_until"]=0.0;a["session_start"]=now;a["session_end"]=now+180.0;a["last_online_update"]=now
		a["time_profile"]={"version":1,"free_time":1.0,"flexibility":1.0,"work_kind":"none","work_start_min":0,"work_duration_min":0,"work_week_mask":0,"sleep_minutes":420}
		a["schedule"]["windows"]=[{"start":fposmod(float(game.calendar_minutes()),1440.0),"duration":180.0}]
		a["schedule"]["week_mask"]=127;a["schedule"]["active_days"]=7
		a["base_schedule"]=a["schedule"].duplicate(true)
func actor_ids()->Dictionary:
	var out:Dictionary={"player":true}
	for a in game.npcs:out[a["id"]]=true
	return out
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false;game.activity_worker_count=1
	game.save_path="user://tournament_qa_%d.save"%OS.get_process_id()
	check(game.create_character("Тест",0,"warrior","QA tournament","f2p",5193781).get("ok",false),"real world and 1000 NPCs")
	check(game.season_days==30 and int(game.season_state["end"])==30*1440,"new 30-day calendar")
	if game.guilds.size()<2:quit(1);return
	var gids:Array=[str(game.guilds[0]["id"]),str(game.guilds[1]["id"])]
	for gid in gids:
		var g:Dictionary=Guild.get_guild(game,gid)
		# Fixture permits five members (some generated guilds start with cap 3).
		g["recruit_target"]=5
		for a in game.npcs:
			if g["members"].size()>=5:break
			if str(a.get("guild_id","")).is_empty():Guild._join(game,a,g)
		check(g["members"].size()==5,"five distinct eligible actual actors")
		for a in Guild.members(game,gid):ready(a)
	var c:=T._cycle(game)
	for gid in gids:
		var g:Dictionary=Guild.get_guild(game,gid)
		check(T._register(game,c,game.get_actor(str(g["leader_id"])),"guild_war"),"actual independent manager registration")
	var board:Dictionary=c["modes"]["guild_war"]
	check(board["rounds"].is_empty() and board["champion"]=="","no early winner")
	if not step(B.registration_end(c)):quit(1);return
	B.advance(c,Scheduler.now_ms(game))
	check(board["closed"] and board["seeded"].size()==2 and board["rounds"].size()==1,"deterministic actual-guild final")
	if board["rounds"].is_empty():quit(1);return
	var row:Dictionary=board["rounds"][0][0]
	if not step(int(row["open_ms"])):quit(1);return
	for gid in gids:
		for a in Guild.members(game,gid):ready(a)
		var manager:Dictionary=game.get_actor(str(Guild.get_guild(game,gid)["leader_id"]))
		check(T.rsvp_actor(game,row,"guild_war",gid,manager,true),"manager consents")
		for a in Guild.members(game,gid):
			if a["id"]!=manager["id"]:check(T.rsvp_actor(game,row,"guild_war",gid,a,true),"per-actor consensual fixture")
	var left_g:=Guild.get_guild(game,str(row["guild_ids"][0]))
	var right_g:=Guild.get_guild(game,str(row["guild_ids"][1]))
	var left:=T._ready(game,row,left_g,"guild_war")
	var right:=T._ready(game,row,right_g,"guild_war")
	check(left.size()==5 and right.size()==5,"both actual ready rosters")
	if left.size()!=5 or right.size()!=5:quit(1);return
	check(T.rsvp_actor(game,row,"guild_war",str(right_g["id"]),game.get_actor(right[-1]),false),"explicit withdrawal")
	check(not T._start(game,c,"guild_war",row,left,right),"no automatic replacement after consent withdrawn")
	check(T.rsvp_actor(game,row,"guild_war",str(right_g["id"]),game.get_actor(right[-1]),true),"explicit accepted response")
	# Direct Guild call with a forged typed tag must be read-only on failure.
	var params:Dictionary={"target_guild_id":right_g["id"],"member_ids":left,"tournament_enemy_ids":right,"tournament":{"epoch":c["id"],"match_id":"bogus"},"attend_human":false}
	var snapshot:=Worker.digest([game.guilds,game.npcs,game.activity_data,game.season_tournaments,game.rng.state])
	check(not Guild.start_scheduled(game,game.get_actor(left[0]),"guild_war",params).get("ok",false) and Worker.digest([game.guilds,game.npcs,game.activity_data,game.season_tournaments,game.rng.state])==snapshot,"forged typed tag rejected without charging or orphan")
	params["tournament"]["match_id"]=row["id"]
	# Actual canonical leave/reapply after consent; same actor and guild IDs,
	# new membership timestamp, prior yes must no longer authorize this roster.
	var member:Dictionary=game.get_actor(right[-1])
	right_g["open"]=true
	var old_join:int=T._joined_ms(member)
	var leave:=Guild.leave(game,member)
	check(leave.get("ok",false),"actual canonical leave accepted")
	if not leave.get("ok",false):quit(1);return
	if not step(int(Scheduler.job(game,leave["job_id"])["end_ms"])):quit(1);return
	var join:=Guild.apply(game,member,str(right_g["id"]))
	check(join.get("ok",false),"actual canonical rejoin accepted")
	if not join.get("ok",false):quit(1);return
	if not step(int(Scheduler.job(game,join["job_id"])["end_ms"])):quit(1);return
	check(T._joined_ms(member)>old_join and member.get("guild_id")==right_g["id"],"actual new membership epoch")
	ready(member)
	snapshot=Worker.digest([game.guilds,game.npcs,game.activity_data,game.season_tournaments,game.rng.state])
	check(T._ready(game,row,right_g,"guild_war").is_empty() and not Guild.start_scheduled(game,game.get_actor(left[0]),"guild_war",params).get("ok",false) and Worker.digest([game.guilds,game.npcs,game.activity_data,game.season_tournaments,game.rng.state])==snapshot,"stale prior membership consent cannot authorize direct Guild start")
	check(T.rsvp_actor(game,row,"guild_war",str(right_g["id"]),member,true),"new explicit consent at new membership epoch")
	# Even direct legal Guild invocation binds the actual row atomically.
	var direct_before:String=Worker.digest([game.guilds,game.npcs,game.activity_data,game.season_tournaments,game.rng.state])
	var direct:=Guild.start_scheduled(game,game.get_actor(left[0]),"guild_war",params)
	check(direct.get("ok",false) and row["status"]=="running" and row["job_id"]==direct.get("job_id"),"direct valid reservation bound before return")
	if not direct.get("ok",false):quit(1);return
	check(Guild.rollback_scheduled_start(game,direct["job_id"]) and row["status"]=="waiting" and row["job_id"]=="" and Worker.digest([game.guilds,game.npcs,game.activity_data,game.season_tournaments,game.rng.state])==direct_before,"direct rollback unbinds exact bracket, restores full state")
	# Reservation must roll back currency/energy/locks/cooldown and bracket if durable write fails.
	var pending_before:Dictionary=game.season_tournaments.duplicate(true)
	var guild_before:Array=game.guilds.duplicate(true)
	var actors_before:Array=game.npcs.duplicate(true)
	var activity_before:Dictionary=game.activity_data.duplicate(true)
	var intended_path:String=game.save_path
	game.save_enabled=true;game.save_path="user://missing_tournament_%d/fail.save"%OS.get_process_id()
	check(not T._start(game,c,"guild_war",row,left,right),"start rejected when durable write impossible")
	check(game.season_tournaments==pending_before and game.guilds==guild_before and game.npcs==actors_before and game.activity_data==activity_before,"reservation rollback exact")
	game.save_path=intended_path
	c=T._cycle(game);board=c["modes"]["guild_war"];row=board["rounds"][0][0]
	check(T._start(game,c,"guild_war",row,left,right),"real exact reserved 5x5")
	if row["status"]!="running":quit(1);return
	var id:String=row["job_id"]
	var reserved:=Scheduler.job(game,id)
	check(reserved["context"]["left_ids"]==left and reserved["context"]["right_ids"]==right and row["winner"]=="","immutable full roster, no pre-completion winner")
	var durable:Dictionary=game.season_tournaments.duplicate(true)
	check(game.load_game(false) and game.season_tournaments==durable,"pending tournament durable reload")
	if not step(Scheduler.now_ms(game)):quit(1);return
	var job:=Scheduler.job(game,id)
	check(job.get("status")=="timed","genuine engine computed result")
	if job.get("status")!="timed":quit(1);return
	check(step(int(job["end_ms"])),"actual normal Guild settlement")
	c=T._cycle(game);board=c["modes"]["guild_war"];row=board["rounds"][0][0]
	check(row["status"]=="settled" and row["result"]["id"]==id and row["result"]["digest"]==job["digest"] and row["result"]["summary"]==B.combat_summary(job["result"]) and (not row["result"].has("combat_result") or row["result"]["combat_result"]==job["result"]),"stored evidence exact canonical result and receipt")
	check(row["winner"]==row["guild_ids"][job["result"]["winner"]] and board["champion"]==row["winner"],"only actual final winner is champion")
	check(B.validate_loaded(game.season_tournaments,actor_ids(),game.activity_data,Scheduler.now_ms(game)),"entire receipt-bound bracket validates")
	var damaged:Dictionary=game.season_tournaments.duplicate(true)
	var fake:Dictionary=damaged["cycles"][0]["modes"]["guild_war"]["rounds"][0][0]
	fake["result"]["summary"]["winner"]=1-int(fake["result"]["winner"])
	check(not B.validate_loaded(damaged,actor_ids(),game.activity_data,Scheduler.now_ms(game)),"altered canonical result rejected")
	var missing:Dictionary=game.activity_data.duplicate(true)
	for i in range(missing["receipts"].size()-1,-1,-1):
		if missing["receipts"][i]["id"]==id:missing["receipts"].remove_at(i)
	check(not B.validate_loaded(game.season_tournaments,actor_ids(),missing,Scheduler.now_ms(game)),"missing receipt in non-full ring rejected")
	# Synthetic retention shape only: same-ms eviction after a FULL ring,
	# with the existing actual tournament proof. No simulated payouts.
	var evicted:Dictionary=missing.duplicate(true)
	evicted["receipts"]=[]
	for i in Scheduler.RECEIPT_LIMIT:
		var seq:int=int(game.activity_data["seq"])+i+1
		evicted["receipts"].append({"id":"activity_job:%d"%seq,"seq":seq,"kind":"rest","end_ms":row["result"]["end_ms"],"digest":"a".repeat(64)})
	evicted["seq"]=int(game.activity_data["seq"])+Scheduler.RECEIPT_LIMIT
	check(B.validate_loaded(game.season_tournaments,actor_ids(),evicted,Scheduler.now_ms(game)),"full receipt ring permits same-ms actual proof eviction")
	evicted["receipts"][0]["end_ms"]=int(row["result"]["end_ms"])-1
	check(not B.validate_loaded(game.season_tournaments,actor_ids(),evicted,Scheduler.now_ms(game)),"missing receipt inside retained chronology rejected")
	var compacted:Dictionary=game.season_tournaments.duplicate(true)
	B.compact(compacted,int(c["end_ms"]))
	check(not compacted["cycles"][0]["modes"]["guild_war"]["rounds"][0][0]["result"].has("combat_result") and B.validate_loaded(compacted,actor_ids(),game.activity_data,Scheduler.now_ms(game)),"historical raw replay dropped, existing receipt and compact proof still valid")
	var settled:Dictionary=game.season_tournaments.duplicate(true)
	check(game.save_game() and game.load_game(false) and game.season_tournaments==settled,"settled bracket durable reload")
	check(step(Scheduler.now_ms(game)) and game.season_tournaments==settled,"same boundary cannot award again")
	var start_ms:int=Scheduler.to_ms(float(game.season_state["start"]))
	var equipment:Dictionary=game.player["equipment"].duplicate(true)
	var career:int=int(game.player["rating"])
	check(step(start_ms+30*B.DAY_MS) and game.season_state["index"]==1 and game.player["equipment"]==equipment and int(game.player["rating"])==career,"30-day calendar rollover preserves equipment and career rating")
	check(game.season_state["history"].size()==1 and game.season_state["history"][0]["calendar_epoch"]=="season30","previous season historical epoch")
	# A void fixture has no winner and gives no championship, even at expiry.
	var empty:=B.cycle(4,120*B.DAY_MS)
	for gid in gids:
		B.register(empty,"guild_war",{"guild_id":gid,"name":"QA","manager_id":Guild.get_guild(game,gid)["leader_id"],"rating":1000,"registered_ms":empty["start_ms"]},empty["start_ms"])
	B.advance(empty,int(empty["end_ms"]))
	check(empty["modes"]["guild_war"]["rounds"][0][0]["status"]=="void" and empty["modes"]["guild_war"]["champion"]=="","unplayed final has no champion")
	game.save_enabled=false
	print("SEASON TOURNAMENT QA checks=",checks," failures=",failures)
	quit(failures)
