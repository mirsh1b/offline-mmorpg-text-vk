extends SceneTree
## One disposable current Game journey. Actor circumstances (levels, convenient
## hours, funds and one pre-existing directional grievance) are controlled fixtures.
## Membership, requests, optional plan/RSVP, departure, manual forfeit and every
## receipt are produced by the real canonical paths, never synthesized.
const Guild=preload("res://scripts/guilds.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Relations=preload("res://scripts/world_relations.gd")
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
	print("BETA8_GUILD_SOCIAL_C01 ",checks-failures,"/",checks," failures=",failures)
	quit(0 if failures==0 else 1)
func raw()->Dictionary:
	var value:Variant=game._read_save_data(game._save_absolute())
	return value if value is Dictionary else {}
func in_receipts(data:Dictionary,id:String,kind:String)->bool:
	return data.get("receipts",[]).filter(func(row):return row.get("id")==id and row.get("kind")==kind).size()==1
func raw_actor(data:Dictionary,id:String)->Dictionary:
	if id=="player":return data.get("player",{})
	for a in data.get("npcs",[]):
		if a.get("id")==id:return a
	return {}
func raw_guild(data:Dictionary,id:String)->Dictionary:
	for g in data.get("guilds",[]):
		if g.get("id")==id:return g
	return {}
func advance_until_gone(id:String,kind:String)->bool:
	for i in range(16):
		if Scheduler.job(game,id).is_empty():break
		var due:int=Scheduler.next_due_ms(game)
		if due<0 or not game.activity_process_due_until(due).get("ok",false):return ck(false,"canonical settlement "+kind+" "+game._activity_clock_error)
	return ck(Scheduler.job(game,id).is_empty() and in_receipts(game.activity_data,id,kind),"one canonical receipt "+kind)
func finish(ticket:Dictionary,kind:String)->String:
	if not ck(ticket.get("ok",false) and not str(ticket.get("job_id","")).is_empty(),"actual queued "+kind+": "+str(ticket.get("error",""))):return ""
	var id:String=str(ticket["job_id"]);var job:Dictionary=Scheduler.job(game,id)
	if not ck(job.get("kind")==kind and job.get("duration_ms")==1000,"one-second canonical guild action "+kind):return ""
	return id if advance_until_gone(id,kind) else ""
func ready(a:Dictionary,start:float=1080.0,level:int=20)->void:
	a["level"]=level;a["online"]=true;a["break_until"]=0.0;a["energy"]=100.0;a["energy_time"]=float(game.time_min);a["session_end"]=float(game.time_min)+180.0
	a["time_profile"]={"version":1,"free_time":1.0,"flexibility":1.0,"work_kind":"none","work_start_min":0,"work_duration_min":0,"work_week_mask":0,"sleep_minutes":420}
	var schedule:Dictionary=a.get("schedule",{}).duplicate(true)
	schedule["week_mask"]=127;schedule["week_version"]=2;schedule["active_days"]=7;schedule["windows"]=[{"start":start,"duration":180.0}]
	a["schedule"]=schedule
func exact_plan(data:Dictionary,gid:String)->Dictionary:return raw_guild(data,gid).get("activity_plan",{})
func social_snapshot(ids:Array)->Dictionary:
	var out:Dictionary={}
	for id in ids:
		var actor:Dictionary=game.get_actor(str(id))
		out[str(id)]=[actor.get("relations",{}).duplicate(true),actor.get("social_reputation",{}).duplicate(true)]
	return out
func _run()->void:
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var expected:String=OS.get_environment("RUBEZH_SOLO_QA_XDG").simplify_path()
	if not ck(expected.is_absolute_path() and expected==xdg and ProjectSettings.globalize_path("user://").simplify_path().begins_with(expected.trim_suffix("/")+"/"),"explicit isolated QA data namespace"):stop();return
	game=root.get_node_or_null("Game")
	if not ck(game!=null and game.player.is_empty() and root.get_node_or_null("CoopSession")==null,"fresh actual solo autoload"):stop();return
	game.set_process(false);game.activity_worker_count=1;game.save_path="user://solo_beta8_guild_social_c01.save"
	if not ck(not FileAccess.file_exists(game.save_path) and game.create_character("QA Соц8",0,"warrior","QA Соц8 мир","f2p",928137).get("ok",false) and game.npcs.size()==1000,"new actual persistent solo world"):stop();return
	game.set_speed(0)
	var ids:Array=[]
	for npc in game.npcs:
		if Guild.guild_of(game,npc).is_empty():ids.append(str(npc["id"]))
		if ids.size()==7:break
	if not ck(ids.size()==7 and int(game.calendar_minutes())==1080,"seven actual independent fixture NPCs"):stop();return
	for id in ids:ready(game.get_actor(id))
	var chief:Dictionary=game.get_actor(str(ids[0]));chief["gold"]=maxi(250,int(chief["gold"]))
	var generation:int=game._save_committed_generation
	var founded:String=finish(Guild.create(game,chief,"QA Guild Social",true),"guild_create")
	if not ck(not founded.is_empty() and game._save_committed_generation==generation and not in_receipts(raw().get("activity_data",{}),founded,"guild_create"),"unrelated NPC foundation does not force a player save"):stop();return
	var own:Dictionary=Guild.guild_of(game,chief);var gid:String=str(own["id"])
	if finish(Guild.set_recruit_policy(game,chief,Guild.capacity(own),"mass",true,1),"guild_policy").is_empty():stop();return
	generation=game._save_committed_generation
	var invite:String=finish(Guild.invite(game,chief,"player"),"guild_invite")
	var saved:Dictionary=raw()
	if not ck(not invite.is_empty() and game._save_committed_generation>generation and in_receipts(saved.get("activity_data",{}),invite,"guild_invite") and Guild._find_request(raw_guild(saved,gid).get("invitations",[]),"player")>=0,"exact NPC invite and receipt are on disk before any explicit player action"):stop();return
	# The real invitation existed before a controlled maturity change; preview
	# must not claim acceptance while the same canonical gate now refuses it.
	own["level"]=4;own["strategy"]="elite"
	var status:Dictionary=Guild.career_snapshot(game,game.player,gid)
	if not ck(not status["can_accept_invite"] and not status["invite_reason"].is_empty() and not game.guild_accept_invite(gid).get("ok",false),"maturity changes current invitation truth and canonical admission equally"):stop();return
	own["level"]=1;own["strategy"]="mass"
	if finish(game.guild_accept_invite(gid),"guild_join").is_empty():stop();return
	generation=game._save_committed_generation
	var promoted:String=finish(Guild.set_rank(game,chief,"player","officer"),"guild_rank")
	saved=raw()
	if not ck(not promoted.is_empty() and game._save_committed_generation>generation and raw_actor(saved,"player").get("guild_rank")=="officer" and in_receipts(saved.get("activity_data",{}),promoted,"guild_rank"),"NPC rank mutation commits exact player state and receipt"):stop();return
	generation=game._save_committed_generation
	var noop:String=finish(Guild.set_rank(game,chief,"player","officer"),"guild_rank")
	if not ck(not noop.is_empty() and game._save_committed_generation==generation and not in_receipts(raw().get("activity_data",{}),noop,"guild_rank"),"same-rank no-op has real receipt but no needless forced save"):stop();return
	for id in ids.slice(1,4):
		if finish(Guild.apply(game,game.get_actor(str(id)),gid),"guild_apply").is_empty():stop();return
	var leaving_id:String=str(ids[1]);var keeping_id:String=str(ids[2]);var last_id:String=str(ids[3])
	var leaving:Dictionary=game.get_actor(leaving_id);var keeping:Dictionary=game.get_actor(keeping_id)
	# Two volunteers can move their actual near-future schedule a little; a
	# real NPC manager creates the optional raid with the existing planner.
	ready(leaving,1100.0);ready(keeping,1100.0)
	own["next_war_at"]=float(game.time_min)+180.0;own["next_raid_at"]=float(game.time_min)+5.0
	if not ck(Guild._schedule_plan(game,own,chief),"real current guild schedule generated from eligible NPCs"):stop();return
	var plan:Dictionary=own["activity_plan"];var key:String=str(plan["id"])
	if not ck(leaving_id in plan["expected_ids"] and keeping_id in plan["expected_ids"],"two actual members belong to the real scheduled forecast"):stop();return
	if finish(Guild.set_attendance(game,leaving,key,true),"guild_attendance").is_empty() or finish(Guild.set_attendance(game,keeping,key,true),"guild_attendance").is_empty():stop();return
	if not ck(leaving.get("attendance_override",{}).get("key")==key and keeping.get("attendance_override",{}).get("key")==key and Guild.reserved_energy(game,leaving)>0,"real accepted RSVP reserves exact energy and temporary windows"):stop();return
	var energy:int=game.energy_of(leaving);generation=game._save_committed_generation
	var voluntary:String=finish(Guild.leave(game,leaving),"guild_leave")
	saved=raw();var persisted:Dictionary=exact_plan(saved,gid)
	if not ck(not voluntary.is_empty() and game._save_committed_generation>generation and in_receipts(saved.get("activity_data",{}),voluntary,"guild_leave") and raw_actor(saved,leaving_id).get("guild_id","")=="" and not leaving_id in persisted.get("reserved_ids",[]) and not leaving_id in persisted.get("expected_ids",[]) and keeping_id in persisted.get("reserved_ids",[]) and raw_actor(saved,leaving_id).get("attendance_override",{}).get("key")!=key and raw_actor(saved,keeping_id).get("attendance_override",{}).get("key")==key and Guild.reserved_energy(game,leaving)==0 and game.energy_of(leaving)>=energy,"departing member frees exact reservation/override without charge; other promise remains durable"):stop();return
	if not ck(game.load_game(false),"reload immediately from actual NPC departure generation"):stop();return
	own=Guild.get_guild(game,gid);chief=game.get_actor(str(ids[0]));keeping=game.get_actor(keeping_id)
	if not ck(own["activity_plan"]==persisted and game.get_actor(leaving_id).get("guild_id","")=="" and keeping.get("attendance_override",{}).get("key")==key and in_receipts(game.activity_data,voluntary,"guild_leave"),"reload preserves exact remaining promise, roster and departure receipt"):stop();return
	var manager_left:String=finish(Guild.leave(game,chief),"guild_leave")
	saved=raw()
	if not ck(not manager_left.is_empty() and raw_guild(saved,gid).get("activity_plan",{}).is_empty() and raw_actor(saved,keeping_id).get("attendance_override",{}).get("key")!=key and raw_guild(saved,gid).get("leader_id") in [keeping_id,last_id] and raw_actor(saved,"player").get("guild_rank")=="officer" and in_receipts(saved.get("activity_data",{}),manager_left,"guild_leave"),"departing actual manager cancels plan without forced player leadership or dangling RSVP"):stop();return
	# A genuine rival guild with three real active members. No fake fighter,
	# forced bot/placeholder slot, combat result or social receipt.
	var rival_chief:Dictionary=game.get_actor(str(ids[4]));rival_chief["gold"]=maxi(250,int(rival_chief["gold"]))
	if finish(Guild.create(game,rival_chief,"QA Rival Social",true),"guild_create").is_empty():stop();return
	var rival:Dictionary=Guild.guild_of(game,rival_chief);var rival_id:String=str(rival["id"])
	if finish(Guild.set_recruit_policy(game,rival_chief,Guild.capacity(rival),"mass",true,1),"guild_policy").is_empty():stop();return
	for id in ids.slice(5,7):
		if finish(Guild.apply(game,game.get_actor(str(id)),rival_id),"guild_apply").is_empty():stop();return
	var left_ids:Array=["player",keeping_id,last_id];var right_ids:Array=ids.slice(4,7)
	for id in left_ids.slice(1)+right_ids:ready(game.get_actor(id),1080.0,5)
	game.player["level"]=5;game.player["energy"]=100.0;game.player["energy_time"]=float(game.time_min)
	own["next_war_at"]=float(game.time_min);rival["next_war_at"]=float(game.time_min)
	# A fixture for pre-existing real-directional meaning, not a manufactured
	# completed fight or reward: an actual forfeit may not reconcile this ledger.
	var relation:Dictionary=Relations._link(rival_chief,game.get_actor(str(ids[5])),float(game.time_min));relation["trust"]=0.65;relation["loot_grievance"]=0.8;relation["loot_unfair_count"]=3;relation["treasury_grievance"]=0.6;relation["treasury_unfair_count"]=3
	var social:Dictionary=social_snapshot(left_ids+right_ids)
	var ratings:int=int(own["rating"])+int(rival["rating"]);var losses:int=int(own["losses"]);var wins:int=int(rival["wins"])
	var war:Dictionary=game.guild_war(rival_id,left_ids,true)
	if not ck(war.get("ok",false) and war.get("pending",false),"actual native-rule 3v3 manual guild battle reserved: "+str(war.get("error",""))):stop();return
	var war_id:String=str(war["job_id"])
	if not ck(game.activity_process_due_until(Scheduler.now_ms(game)).get("ok",false),"actual guild combat starts at canonical boundary"):stop();return
	var job:Dictionary=Scheduler.job(game,war_id)
	if job.get("status")=="manual_turn":
		if not ck(game.activity_process_due_until(int(job["due_ms"])).get("ok",false),"actual guild hand-controlled turn reached"):stop();return
		job=Scheduler.job(game,war_id)
	if not ck(job.get("status")=="manual_wait" and not game.manual_pending.is_empty(),"real manual decision available; no fabricated result"):stop();return
	var conceded:Dictionary=game.manual_forfeit()
	if not ck(conceded.get("ok",false) and advance_until_gone(war_id,"guild_war"),"actual manual concession settles exactly once"):stop();return
	var ledger:Array=game.player.get("combat_stats_history",[])
	if not ck(social_snapshot(left_ids+right_ids)==social and int(own["losses"])==losses+1 and int(rival["wins"])==wins+1 and int(own["rating"])+int(rival["rating"])==ratings and ledger.any(func(row):return row.get("forfeit",false) and str(row.get("kind",""))=="guild_war"),"forfeit preserves actual social memory and lawful Elo/result accounting"):stop();return
	var successor:Dictionary=game.get_actor(str(own["leader_id"]))
	var kicked:String=finish(Guild.kick(game,successor,"player"),"guild_kick")
	saved=raw()
	if not ck(not kicked.is_empty() and in_receipts(saved.get("activity_data",{}),kicked,"guild_kick") and in_receipts(saved.get("activity_data",{}),war_id,"guild_war") and raw_actor(saved,"player").get("guild_id","")=="" and not "player" in raw_guild(saved,gid).get("members",[]),"actual NPC removal and earlier war receipt are immediately durable"):stop();return
	if not ck(game.load_game(false) and game.player.get("guild_id","")=="" and in_receipts(game.activity_data,kicked,"guild_kick") and in_receipts(game.activity_data,war_id,"guild_war") and social_snapshot(left_ids+right_ids)==social,"same exact guild outcome and unchanged social memory after final reload"):stop();return
	stop()
