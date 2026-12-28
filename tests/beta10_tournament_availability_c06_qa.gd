extends SceneTree
# Controlled actual actor schedule/level fixture; actual membership/RSVP,
# canonical jobs, combat, receipt and save reload, not a population forecast.
const B=preload("res://scripts/season_tournament.gd")
const T=preload("res://scripts/season_tournament_adapter.gd")
const Guild=preload("res://scripts/guilds.gd")
const S=preload("res://scripts/activity_scheduler.gd")
const World=preload("res://scripts/world.gd")
const Arena=preload("res://scripts/team_arena.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Combat=preload("res://scripts/combat.gd")
var game:Node
var checks:int=0
var failures:int=0
func _initialize()->void:_run.call_deferred()
func ck(ok:bool,msg:String,detail:Variant="")->bool:
	checks+=1
	if not ok:failures+=1
	print("CHECK ","PASS" if ok else "FAIL"," ",msg," | ",detail)
	return ok
func stop()->void:
	if game!=null:game.save_enabled=false
	print("BETA10_TOURNAMENT_C06 ",checks-failures,"/",checks," failures=",failures)
	quit(0 if failures==0 else 1)
func step(at:int)->bool:
	var r:Dictionary=game.activity_process_due_until(at)
	return ck(r.get("ok",false),"canonical exact boundary "+str(at),r.get("error",""))
func finish(ticket:Dictionary,kind:String)->bool:
	if not ck(ticket.get("ok",false) and ticket.get("pending",false) and ticket.has("job_id"),"real queued "+kind,ticket.get("error","")):return false
	var id:String=str(ticket["job_id"])
	for i in 12:
		if S.job(game,id).is_empty():break
		if not game.activity_process_due_until(S.next_due_ms(game)).get("ok",false):return ck(false,"canonical settlement "+kind)
	return ck(S.job(game,id).is_empty() and game.activity_data["receipts"].filter(func(r):return r["id"]==id and r["kind"]==kind).size()==1,"one actual receipt "+kind,id)
func ready(a:Dictionary)->void:
	var now:float=float(game.time_min)
	a["online"]=true;a["energy"]=100.0;a["energy_time"]=now
	game.activity_data["physiology"].erase(a["id"])
	S.transition_presence(game,str(a["id"]),true)
	if a["id"]=="player":return
	a["break_until"]=0.0;a["fatigue"]=0.0;a["session_start"]=now;a["session_end"]=now+180.0;a["last_online_update"]=now
	a["time_profile"]={"version":1,"free_time":1.0,"flexibility":1.0,"work_kind":"none","work_start_min":0,"work_duration_min":0,"work_week_mask":0,"sleep_minutes":420}
	a["schedule"]["windows"]=[{"start":1080.0,"duration":180.0}]
	a["schedule"]["week_mask"]=127;a["schedule"]["active_days"]=7
	a["base_schedule"]=a["schedule"].duplicate(true)
func choose_members(g:Dictionary,n:int)->bool:
	g["level"]=3;g["recruit_target"]=n;g["open"]=true;g["min_level"]=1;g["strategy"]="balanced"
	for a in game.npcs:
		if g["members"].size()>=n:break
		if str(a.get("guild_id","")).is_empty():Guild._join(game,a,g)
	return ck(g["members"].size()==n,"real distinct fixture roster",g["members"])
func _run()->void:
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not ck(xdg.is_absolute_path() and xdg==OS.get_environment("RUBEZH_SOLO_QA_XDG").simplify_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/"),"isolated test data"):stop();return
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false;game.activity_worker_count=1;game.save_path="user://beta10_tournament_c06.save"
	if not ck(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and game.create_character("QA F2P",0,"warrior","QA Турнир","f2p",5193781).get("ok",false) and game.npcs.size()==1000,"actual new solo 1000 NPC world"):stop();return
	game.set_speed(0)
	var own:Dictionary=game.guilds[0];var rival:Dictionary=game.guilds[1]
	# Actual canonical human membership, ordinary recruit, no special leader priority.
	own["level"]=3;own["recruit_target"]=13;own["open"]=true;own["min_level"]=1;own["strategy"]="balanced"
	if not finish(game.guild_apply(str(own["id"])),"guild_apply"):stop();return
	if not ck(game.player["guild_id"]==own["id"] and not Guild._can_manage(own,game.player),"regular F2P member, not manager"):stop();return
	if not choose_members(own,13) or not choose_members(rival,6):stop();return
	for g in [own,rival]:
		for a in Guild.members(game,str(g["id"])):ready(a)
	var c:=T._cycle(game)
	for g in [own,rival]:
		if not ck(T._register(game,c,game.get_actor(str(g["leader_id"])),"guild_war"),"actual independent manager registration"):stop();return
	if not step(B.registration_end(c)):stop();return
	B.advance(c,S.now_ms(game))
	var row:Dictionary=c["modes"]["guild_war"]["rounds"][0][0]
	if not step(int(row["open_ms"])):stop();return
	for g in [own,rival]:
		for a in Guild.members(game,str(g["id"])):ready(a)
	# Real two-member team and actual NPC RSVP. Human teammate has NOT marked it.
	if not finish(game.team_arena_create(2,"QA прежняя команда"),"team_create"):stop();return
	var team_npc:Dictionary={}
	for candidate in game.team_arena_state(2).get("candidates",[]):
		var a:Dictionary=game.get_actor(str(candidate["id"]))
		if candidate.get("eligible",false) and a.get("guild_id")==own["id"] and a["id"]!=own["leader_id"]:team_npc=a;break
	# Fixture guild members are real online actors; search exact recruit reason
	# among all own members if top25 public suggestions omit this roster.
	if team_npc.is_empty():
		var team:Dictionary=Arena._team_of(game.team_arena_data,2,"player")
		for a in Guild.members(game,str(own["id"])):
			if a["id"] in ["player",own["leader_id"]]:continue
			if Arena._recruit_reason(game,game.team_arena_data,team,a).is_empty():team_npc=a;break
	if not ck(not team_npc.is_empty(),"actual eligible own NPC teammate"):stop();return
	if not finish(game.team_arena_recruit(2,str(team_npc["id"])),"team_recruit"):stop();return
	if not finish(game.team_arena_schedule(2,18,20),"team_schedule") or not finish(Arena.schedule(game,team_npc,2,18,20),"team_schedule"):stop();return
	var windows:Array=Arena.attendance_windows(game,str(team_npc["id"]),180.0)
	if not ck(not windows.is_empty(),"actual common approved window"):stop();return
	if not finish(game.group_start_scheduled(team_npc,"team_attendance",{"window_key":windows[0]["window_key"],"attend":true}),"team_attendance"):stop();return
	ck(Guild._team_conflict(game,team_npc,float(game.time_min)) and not Guild._team_conflict(game,game.player,float(game.time_min)),"only actual NPC's prior team RSVP conflicts")
	var rest:Array=[]
	for a in Guild.members(game,str(own["id"])):
		if not a["id"] in ["player",own["leader_id"],team_npc["id"]]:rest.append(a)
	if not ck(rest.size()>=8,"separate real candidates",rest.size()):stop();return
	var manager:Dictionary=game.get_actor(str(own["leader_id"]))
	var work:Dictionary=rest[0];var breaking:Dictionary=rest[1];var sleeper:Dictionary=rest[2]
	var organizer:Dictionary=rest[3];var reserved:Dictionary=rest[4];var strong_npc:Dictionary=rest[-1]
	# Set actual officer authority through canonical action.
	if not finish(Guild.set_rank(game,manager,str(organizer["id"]),"officer"),"guild_rank"):stop();return
	var plan:Dictionary=Guild._plan_row(game,own,organizer,"war",float(game.time_min)+2.0,[organizer,reserved,strong_npc],3,5,1,15,-1,str(rival["id"]))
	own["activity_plan"]=plan
	if not finish(Guild.set_attendance(game,reserved,str(plan["id"]),true),"guild_attendance"):stop();return
	ck(str(reserved["id"]) in plan["reserved_ids"],"genuine earlier guild RSVP saved")
	# Explicit prior tournament consent identity, before availability changes.
	for g in [own,rival]:
		for a in Guild.members(game,str(g["id"])):
			if a["id"]=="player" or a==work:continue # actual NPC decision below
			if not ck(T.rsvp_actor(game,row,"guild_war",str(g["id"]),a,true),"prior actual consent "+str(a["id"])):stop();return
	if not ck(game.tournament_rsvp("guild_war",str(row["id"]),true).get("ok",false),"real explicit human consent"):stop();return
	# Current hard work and a genuine pending short rest before newly assigned long break.
	work["time_profile"]["work_kind"]="day";work["time_profile"]["work_start_min"]=1080;work["time_profile"]["work_duration_min"]=20;work["time_profile"]["work_week_mask"]=127
	var pre_rest:Dictionary=game.activity_start_rest(breaking,"rest",5)
	if not ck(pre_rest.get("ok",false),"actual existing reserved NPC rest"):stop();return
	breaking["break_until"]=float(game.time_min)+120.0
	sleeper["online"]=false;sleeper["next_action"]=float(game.time_min)+480.0
	S.transition_presence(game,str(sleeper["id"]),false)
	if not ck(World._try_sleep(game,sleeper,float(game.time_min)+480.0),"actual pending NPC sleep"):stop();return
	var refused_before:Dictionary=row["rsvp"].get(str(own["id"]),{}).duplicate(true)
	T._npc_rsvp(game,row,own,"guild_war")
	ck(not row["rsvp"].get(str(own["id"]),{}).has(str(work["id"])) and row["rsvp"].get(str(own["id"]),{})==refused_before,"no impossible work response or prior consent rewrite")
	var rng_before:int=game.rng.state
	World._process_actor(game,breaking)
	ck(game.activity_busy(str(breaking["id"])) and breaking["online"] and game.rng.state==rng_before,"existing canonical reservation not interrupted")
	if not step(int(pre_rest["due_ms"])):stop();return
	var break_metrics:int=int(breaking.get("burnout_breaks",0));rng_before=game.rng.state
	World._process_actor(game,breaking)
	ck(not breaking["online"] and float(breaking["next_action"])>=float(breaking["break_until"]) and game.rng.state==rng_before and int(breaking.get("burnout_breaks",0))==break_metrics,"after settlement real long-break logout no reroll/reset/new metric")
	rng_before=game.rng.state;World._process_actor(game,work)
	ck(not work["online"] and float(work["next_action"])>=20.0+float(row["open_ms"])/60000.0 and game.rng.state==rng_before,"real hard work due actor logs out without new action/roll",work["next_action"])
	# Higher power ordinary F2P player and independent high-index NPC earn
	# actual selection by existing quality/role policy, never special ID.
	game.player["level"]=18;strong_npc["level"]=17
	var eligible:Array=T._ready_candidates(game,row,own,"guild_war")
	var ineligible:Array=[team_npc["id"],work["id"],breaking["id"],sleeper["id"],organizer["id"],reserved["id"]]
	var ids:Array=Guild._ids(eligible)
	for id in ineligible:ck(not id in ids,"actual unavailable/earlier commitment excluded",id)
	ck("player" in ids and strong_npc["id"] in ids and ids.size()>5,"true alternatives and ordinary high-quality human/NPC available",ids)
	var count:Dictionary=T._ready_count(game,row,str(own["id"]),"guild_war")
	ck(count["count"]==ids.size() and count["manager"],"reported current readiness matches exact candidates",count)
	var left_g:Dictionary=Guild.get_guild(game,str(row["guild_ids"][0]));var right_g:Dictionary=Guild.get_guild(game,str(row["guild_ids"][1]))
	var left:Array=T._ready(game,row,left_g,"guild_war");var right:Array=T._ready(game,row,right_g,"guild_war")
	var chosen:Array=left if left_g["id"]==own["id"] else right
	if not ck(left.size()==5 and right.size()==5 and chosen[0]==own["leader_id"] and "player" in chosen and strong_npc["id"] in chosen,"actual full ranked rosters, rightful chief, ordinary F2P and strong NPC",chosen):stop();return
	for id in ineligible:ck(not id in chosen,"not in actual sealed roster",id)
	var digest:=Worker.digest([game.guilds,game.npcs,game.player,game.activity_data,game.season_tournaments,game.rng.state])
	ck(T._ready(game,row,left_g,"guild_war")==left and T._ready(game,row,right_g,"guild_war")==right and Worker.digest([game.guilds,game.npcs,game.player,game.activity_data,game.season_tournaments,game.rng.state])==digest,"deterministic pure eligibility and roster ranking")
	# Exact current game save with canonical reservation and immutable
	# participant lists. Existing previous team and guild promises remain.
	game.save_enabled=true
	if not ck(game.save_game(),"fixture initial durable save"):stop();return
	if not ck(T._start(game,c,"guild_war",row,left,right),"actual tournament match reserved with alternate eligible members"):stop();return
	var jid:String=str(row["job_id"]);var job:Dictionary=S.job(game,jid)
	ck(job["context"]["left_ids"]==left and job["context"]["right_ids"]==right and row["winner"]=="","actual exact immutable lineups, no premature winner")
	ck(game.load_game(false),"pending tournament and sleep durable reload")
	if not step(S.now_ms(game)):stop();return
	job=S.job(game,jid)
	if not ck(job.get("status")=="timed","actual Combat worker result computed"):stop();return
	if not step(int(job["end_ms"])):stop();return
	c=T._cycle(game);row=c["modes"]["guild_war"]["rounds"][0][0]
	ck(row["status"]=="settled" and row["result"]["id"]==jid and row["result"]["digest"]==job["digest"] and row["result"]["summary"]==B.combat_summary(job["result"]),"actual bracket evidence bound to genuine Combat result")
	ck(game.activity_data["receipts"].filter(func(r):return r["id"]==jid).size()==1,"one actual tournament receipt")
	ck(row["winner"]==row["guild_ids"][int(job["result"]["winner"])],"real result winner only")
	var settled:Dictionary=game.season_tournaments.duplicate(true)
	ck(game.save_game() and game.load_game(false) and game.season_tournaments==settled,"exact settled tournament survives reload")
	ck(step(S.now_ms(game)) and game.season_tournaments==settled,"no duplicate reward or fabricated result at same time")
	stop()
