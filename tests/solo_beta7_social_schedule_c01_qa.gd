extends SceneTree
# One isolated actual Game/GroupTiming journey. Work/identity, legacy
# relationship and older proposed-window fixtures are explicitly controlled
# here; every membership, schedule approval, RSVP and guild action itself is
# a real canonical transaction. No fixture is a natural world observation.
const A=preload("res://scripts/team_arena.gd")
const G=preload("res://scripts/guilds.gd")
const R=preload("res://scripts/world_relations.gd")
const S=preload("res://scripts/activity_scheduler.gd")
var game:Node
var checks:int=0
var failures:int=0
func _initialize()->void:_run.call_deferred()
func ck(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+label)
	else:print("PASS ",label)
	return ok
func stop()->void:
	if game!=null:game.save_enabled=false
	print("BETA7_SOCIAL_SCHEDULE_C01 ",checks-failures,"/",checks," failures=",failures)
	quit(0 if failures==0 else 1)
func receipt(id:String,kind:String)->bool:
	return game.activity_data.get("receipts",[]).filter(func(row):return row.get("id")==id and row.get("kind")==kind).size()==1
func finish(ticket:Dictionary,kind:String)->bool:
	if not ck(ticket.get("ok",false) and not str(ticket.get("job_id","")).is_empty(),"real queued "+kind+": "+str(ticket.get("error",""))):return false
	var jid:String=str(ticket["job_id"]);var job:Dictionary=S.job(game,jid)
	if not ck(job.get("kind")==kind and job.get("duration_ms")==1000,"one canonical second "+kind):return false
	for i in range(12):
		if S.job(game,jid).is_empty():break
		var due:int=S.next_due_ms(game)
		if due<0 or not game.activity_process_due_until(due).get("ok",false):return ck(false,"canonical settlement "+kind)
	return ck(S.job(game,jid).is_empty() and receipt(jid,kind),"one actual receipt "+kind)
func profile(kind:String="none",start:int=0,duration:int=0,mask:int=0)->Dictionary:
	return {"version":1,"free_time":1.0,"flexibility":1.0,"work_kind":kind,"work_start_min":start,"work_duration_min":duration,"work_week_mask":mask,"sleep_minutes":420}
func ready(a:Dictionary)->void:
	# Explicit feasible online and play-window fixture; no real actor is cloned.
	a["online"]=true;a["break_until"]=0.0;a["energy"]=100.0;a["energy_time"]=float(game.time_min);a["session_end"]=float(game.time_min)+180.0
	a["time_profile"]=profile()
	var schedule:Dictionary=a.get("schedule",{}).duplicate(true)
	schedule["week_mask"]=127;schedule["week_version"]=2;schedule["active_days"]=7
	schedule["windows"]=[{"start":1080.0,"duration":30.0},{"start":1140.0,"duration":30.0}]
	a["schedule"]=schedule
func bond(a:Dictionary,b:Dictionary)->void:
	# A controlled pre-existing mutual connection, without fake wins/loot/Elo.
	for pair in [[a,b],[b,a]]:
		var e:Dictionary=R._link(pair[0],pair[1],float(game.time_min))
		e["trust"]=0.82;e["kind"]="Друг";e["legacy_confirmed"]=true;e["friend_since"]=float(game.time_min)
func _run()->void:
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var expected:String=OS.get_environment("RUBEZH_SOLO_QA_XDG").simplify_path()
	if not ck(expected.is_absolute_path() and expected==xdg and ProjectSettings.globalize_path("user://").simplify_path().begins_with(expected.trim_suffix("/")+"/"),"explicit isolated QA data namespace"):stop();return
	game=root.get_node_or_null("Game")
	if not ck(game!=null and game.player.is_empty() and root.get_node_or_null("CoopSession")==null,"fresh actual solo autoload"):stop();return
	game.set_process(false);game.activity_worker_count=1;game.save_path="user://solo_beta7_social_schedule_c01.save"
	if not ck(not FileAccess.file_exists(game.save_path) and game.create_character("QA Соц7",0,"warrior","QA Соц7 мир","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual new 1000 NPC world"):stop();return
	game.set_speed(0)
	var ids:Array=[]
	for npc in game.npcs:
		if G.guild_of(game,npc).is_empty():ids.append(str(npc["id"]))
		if ids.size()==6:break
	if not ck(ids.size()==6 and int(game.calendar_minutes())==1080,"six actual independent fixture NPCs at seeded 18:00"):stop();return
	for id in ids:ready(game.get_actor(id))
	for id in ids.slice(0,4):bond(game.player,game.get_actor(id))
	var first:Dictionary=game.get_actor(str(ids[0]));var first_id:String=str(first["id"])
	var historical:Dictionary=first["relations"]["player"]
	historical["treasury_unfair_count"]=3;historical["treasury_grievance"]=0.35
	if not finish(game.team_arena_create(5,"QA постоянная"),"team_create"):stop();return
	var team:Dictionary=A._team_of(game.team_arena_data,5,"player");var team_id:String=str(team["id"])
	if not finish(game.team_arena_recruit(5,first_id),"team_recruit"):stop();return
	A._relationship_willingness(game,team)
	var high:float=float(team["member_stats"][first_id]["last_trust"])
	if not ck(high>0.60 and int(team["member_stats"][first_id]["trust_drops"])==0,"controlled prior real roster average"):stop();return
	for id in ids.slice(1,4):
		if not finish(game.team_arena_recruit(5,str(id)),"team_recruit"):stop();return
		A._relationship_willingness(game,team)
	if not ck(team["members"].size()==5 and float(team["member_stats"][first_id]["last_trust"])<high-0.12 and int(team["member_stats"][first_id]["trust_drops"])==0 and float(team["member_stats"][first_id]["frustration"])==0.0 and float(team["conflict"])==0.0 and R.repeated_grievance(first,game.player).get("count")==3,"actual roster changes rebase average without fake conflict or lost directional evidence"):stop();return
	# Explicit same-pair historical trust change, not a roster denominator:
	# the actual observer must still recognize a genuinely lower current bond.
	first["relations"]["player"]["trust"]=0.03
	A._relationship_willingness(game,team)
	if not ck(int(team["member_stats"][first_id]["trust_drops"])==1,"same roster real-direction trust change still observed"):stop();return
	var preview:Dictionary=A.schedule_preview(game,game.player,5,18,20)
	if not ck(preview.get("ok",false) and preview["proposal"]["slots"].size()==14,"two separated work-free actual slots per day"):stop();return
	if not finish(game.team_arena_schedule(5,18,20),"team_schedule"):stop();return
	for id in ids.slice(0,4):
		if not finish(A.schedule(game,game.get_actor(id),5,18,20),"team_schedule"):stop();return
	if not ck(team["schedule"]["approved"] and team["schedule"]["approved_by"].size()==5,"five real actor schedule approvals"):stop();return
	var helper:Variant=load("res://tests/beta7_rsvp_decision_c06_helper.gd")
	if not ck(helper!=null,"combined 06 decision-ledger helper available"):stop();return
	# 06 checks exact RNG/job transitions without writing intermediate files.
	# Restore normal isolated save after its actual cancellation/receipt.
	game.save_enabled=false
	var ledger_ok:bool=helper.run(game,game.get_actor(str(ids[2])),ck)
	game.save_enabled=true
	if not ledger_ok:stop();return
	var rows:Array=A.attendance_windows(game,first_id,90.0)
	if not ck(rows.size()==2 and rows[0]["start_slot"]==36 and rows[1]["start_slot"]==38,"actual two distinct current absolute windows"):stop();return
	var impossible:String=str(rows[0]["window_key"]);var valid:String=str(rows[1]["window_key"])
	if not finish(game.group_start_scheduled(first,"team_attendance",{"window_key":impossible,"attend":true}),"team_attendance"):stop();return
	if not finish(game.team_arena_set_attendance(valid,true),"team_attendance"):stop();return
	var approval:Array=team["schedule"]["approved_by"].duplicate()
	var miss_before:int=int(team["missed_sessions"]);var member_miss:int=int(team["member_stats"][first_id]["missed"])
	# Historical proposal fixture: the old version ignored this actual stored
	# working shift. The old exact promise/override now overlaps hard work.
	first["attendance_override"]={"key":impossible,"start":float(game.time_min),"end":float(game.time_min)+5.0,"expires":float(game.time_min)+20.0}
	if not ck(A.reserved_energy(game,first)==A.ENERGY and team["rsvp"].size()==2,"actual pre-correction RSVP holds real energy"):stop();return
	first["time_profile"]=profile("evening",1080,30,1)
	if not ck(A._availability(first)[36]==0 and A._availability(first)[38]==1 and A.reserved_energy(game,first)==0 and not A.attendance_conflict(game,first_id,float(game.time_min),20.0),"stored work invalidates cached slot and false commitment before mutation"):stop();return
	var clean:Dictionary=A.view(game,game.player,5)
	if not ck(not 36 in clean["team"]["schedule"]["slots"] and 38 in clean["team"]["schedule"]["slots"] and clean["attendance_windows"].all(func(row):return row["window_key"]!=impossible),"read-only team/calendar projection uses exact effective slots"):stop();return
	A._refresh_schedule(game,team)
	if not ck(team["schedule"]["approved_by"]==approval and team["schedule"]["approved"] and team["schedule"]["slots"].size()==13 and not team["rsvp"].has(first_id) and team["rsvp"]["player"]["window_key"]==valid and not first.has("attendance_override") and int(team["missed_sessions"])==miss_before and int(team["member_stats"][first_id]["missed"])==member_miss,"invalid historical RSVP removed without loss of valid consent, override, absence or penalty"):stop();return
	var wrapped:Dictionary=game.get_actor(str(ids[5]))
	var schedule:Dictionary=wrapped["schedule"].duplicate(true);schedule["windows"]=[{"start":1380.0,"duration":180.0}];schedule["week_mask"]=64;wrapped["schedule"]=schedule
	wrapped["time_profile"]=profile("night",1410,90,64)
	var slots:PackedByteArray=A._availability(wrapped)
	if not ck(slots[334]==1 and slots[335]==0 and slots[0]==0 and slots[1]==0 and slots[2]==1,"canonical overnight work blocks wrapped week slots only during the shift"):stop();return
	ready(wrapped)
	var chief:Dictionary=game.get_actor(str(ids[4]))
	chief["gold"]=maxi(250,int(chief["gold"])) # controlled founding funds; no loot receipt fabricated.
	if not finish(G.create(game,chief,"QA зрелый набор",true),"guild_create"):stop();return
	var guild:Dictionary=G.guild_of(game,chief);var gid:String=str(guild["id"])
	if not finish(G.set_recruit_policy(game,chief,G.capacity(guild),"mass",true,1),"guild_policy"):stop();return
	var young:Dictionary=G.admission_status(game,game.player,guild)
	if not ck(young["eligible"] and not young["requires_career"] and finish(game.guild_apply(gid),"guild_apply") and game.player["guild_id"]==gid,"actual young NPC open policy still admits via canonical Game"):stop();return
	if not finish(game.guild_leave(),"guild_leave"):stop();return
	# Controlled maturity fixture; real chief, policy and current empty career.
	guild["level"]=4;guild["xp"]=0
	if not finish(G.set_recruit_policy(game,chief,G.capacity(guild),"elite",true,1),"guild_policy"):stop();return
	var mature:Dictionary=G.admission_status(game,game.player,guild)
	var rejected:Dictionary=game.guild_apply(gid)
	var invite:Dictionary=G.invite(game,chief,"player")
	if not ck(mature["requires_career"] and not mature["eligible"] and not mature["reason"].is_empty() and not rejected.get("ok",false) and rejected["error"]==mature["reason"] and not invite.get("ok",false) and game.player["guild_id"]=="","mature NPC open gate consistently rejects actual insufficient career before reservation, including invite"):stop();return
	game.player["gold"]=maxi(250,int(game.player["gold"]))
	if not finish(game.guild_create("QA открытая игрока",true),"guild_create"):stop();return
	var own:Dictionary=G.guild_of(game,game.player)
	if not finish(G.set_recruit_policy(game,game.player,G.capacity(own),"elite",true,1),"guild_policy"):stop();return
	if not ck(not G.admission_status(game,wrapped,own)["requires_career"] and G.admission_status(game,wrapped,own)["eligible"] and finish(G.apply(game,wrapped,str(own["id"])),"guild_apply") and wrapped["guild_id"]==own["id"],"explicit player-controlled open policy preserved through actual NPC apply"):stop();return
	if not ck(game.save_game(),"save actual corrected roster, accepted RSVP and guild changes"):stop();return
	var raw:Variant=game._read_save_data(game._save_absolute())
	if not ck(raw is Dictionary and raw["team_arena_data"]["teams"]["5"][team_id]["rsvp"]["player"]["window_key"]==valid and not raw["team_arena_data"]["teams"]["5"][team_id]["rsvp"].has(first_id),"exact raw committed v4 RSVP state"):stop();return
	if not ck(game.load_game(false),"actual corrected v4 reload"):stop();return
	var loaded:Dictionary=A._team_of(game.team_arena_data,5,"player")
	if not ck(loaded["id"]==team_id and loaded["members"]==team["members"] and loaded["schedule"]["slots"].size()==13 and loaded["rsvp"]["player"]["window_key"]==valid and game.player["guild_id"]==own["id"],"same persistent roster/valid RSVP and explicit guild on reload"):stop();return
	# Separate focused endgame and negative clock checks in this same isolated
	# process. No additional save change; fatal sleep test is strictly last.
	game.save_enabled=false
	var endgame:Variant=load("res://tests/beta7_endgame_set_intent.gd")
	if not ck(endgame!=null,"combined 03 endgame helper available"):stop();return
	if not ck(await endgame.verify(game),"actual held-vs-discovered target-set and canonical NPC farm receipt"):stop();return
	if not helper.verify_sleep_fault(game,ck):stop();return
	stop()
