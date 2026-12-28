extends SceneTree
## Focused isolated real Game/Guild acceptance. NPC availability, levels and
## cooldowns are explicit controlled QA preconditions. All guild memberships,
## appointment, RSVP, calendar plans, combat reservation/result and receipts
## are actual production actions. No artificial battle result or reward.
const G=preload("res://scripts/guilds.gd")
const S=preload("res://scripts/activity_scheduler.gd")
const W=preload("res://scripts/world.gd")
var game:Node
var checks:int=0
var failures:int=0
var gid:String=""
var ids:Array=[]
func _initialize()->void:_run.call_deferred()
func ck(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",label)
	else:print("PASS ",label)
	return ok
func stop()->void:
	if game!=null:game.save_enabled=false
	print("BETA10_FROZEN_ORGANIZER ",checks-failures,"/",checks," checks failures=",failures)
	quit(failures)
func own()->Dictionary:return G.get_guild(game,gid)
func actor(id:String)->Dictionary:return game.get_actor(id)
func raw()->Dictionary:
	var value:Variant=game._read_save_data(game._save_absolute())
	return value if value is Dictionary else {}
func raw_guild(saved:Dictionary)->Dictionary:
	for g in saved.get("guilds",[]):
		if g.get("id")==gid:return g
	return {}
func receipt(data:Dictionary,id:String,kind:String)->bool:
	return data.get("receipts",[]).filter(func(r):return r.get("id")==id and r.get("kind")==kind).size()==1
func advance(ms:int)->bool:
	var result:Dictionary=game.activity_process_due_until(ms)
	return ck(result.get("ok",false),"actual canonical due boundary "+str(ms)+" "+str(result.get("error","")))
func finish(ticket:Dictionary,kind:String)->String:
	if not ck(ticket.get("ok",false) and ticket.get("pending",false),"actual queued "+kind+" "+str(ticket.get("error",""))):return ""
	var id:String=str(ticket.get("job_id",""));var job:Dictionary=S.job(game,id)
	if not ck(job.get("kind")==kind,"exact real job "+kind) or not advance(int(job["end_ms"])):return ""
	return id if ck(S.job(game,id).is_empty() and receipt(game.activity_data,id,kind),"one canonical receipt "+kind) else ""
func ready(a:Dictionary,shift:float=0.0)->bool:
	a["level"]=20;a["energy"]=100.0;a["energy_time"]=float(game.time_min);a["session_end"]=float(game.time_min)+180.0
	a["break_until"]=0.0;a["next_action"]=float(game.time_min)+180.0;a["online"]=true
	a["time_profile"]={"version":1,"free_time":1.0,"flexibility":1.0,"work_kind":"none","work_start_min":0,"work_duration_min":0,"work_week_mask":0,"sleep_minutes":420}
	var schedule:Dictionary=a.get("schedule",{}).duplicate(true)
	schedule["week_mask"]=127;schedule["week_version"]=2;schedule["active_days"]=7
	schedule["windows"]=[{"start":fposmod(float(game.calendar_minutes())+shift,1440.0),"duration":180.0}]
	a["schedule"]=schedule
	return bool(S.transition_presence(game,str(a["id"]),true).get("ok",false))
func offline(a:Dictionary)->bool:
	a["online"]=false
	return bool(S.transition_presence(game,str(a["id"]),false).get("ok",false))
func freeze_other_guilds()->void:
	for g in game.guilds:
		if g.get("id")!=gid:g["next_action"]=float(game.time_min)+180.0
func plan_for(manager_id:String,shift:float=0.0)->Dictionary:
	# Set the earliest availability for this specific fixture, never alter a
	# real user save. The engine still creates the real window/ID/roster.
	var g:Dictionary=own()
	g["next_plan_at"]=float(game.time_min);g["next_raid_at"]=float(game.time_min)+5.0
	g["next_war_at"]=float(game.time_min)+180.0;g["next_mass_war_at"]=float(game.time_min)+180.0
	g["next_action"]=float(game.time_min)+180.0
	for id in ids:
		if not ready(actor(str(id)),shift):return {}
	if manager_id!=str(ids[0]) and not offline(actor(str(ids[0]))):return {}
	if not ck(str(G._npc_manager(game,g).get("id",""))==manager_id,"actual eligible current organizer "+manager_id):return {}
	if not ck(G._schedule_plan(game,g,actor(manager_id)),"actual planner produced a legal window"):return {}
	var plan:Dictionary=g.get("activity_plan",{}).duplicate(true)
	if not ck(plan.get("manager_id")==manager_id and plan.get("kind")=="raid" and not plan.get("id","").is_empty(),"real frozen NPC organizer in planned raid"):return {}
	return plan
func energy_snapshot()->Dictionary:
	var out:Dictionary={"player":game.energy_of(game.player)}
	for id in ids:out[str(id)]=game.energy_of(actor(str(id)))
	return out
func _no_combat_delta(plan:Dictionary,seq:int,energies:Dictionary,raid_count:int,treasury:int)->bool:
	return own().get("activity_plan",{})==plan and str(own().get("pending_activity","")).is_empty() and int(game.activity_data.get("seq",-1))==seq and energy_snapshot()==energies and int(own()["raid_count"])==raid_count and int(own()["treasury"])==treasury
func _run()->void:
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var expected:String=OS.get_environment("RUBEZH_SOLO_QA_XDG").simplify_path()
	game=root.get_node_or_null("Game")
	if not ck(game!=null and root.get_node_or_null("CoopSession")==null and expected.is_absolute_path() and expected==xdg and ProjectSettings.globalize_path("user://").simplify_path().begins_with(expected.trim_suffix("/")+"/") and game.player.is_empty(),"fresh actual isolated solo namespace"):stop();return
	game.set_process(false);game.activity_worker_count=1;game.save_path="user://solo_beta10_frozen_organizer_%d.save"%OS.get_process_id()
	if not ck(not FileAccess.file_exists(game.save_path) and game.create_character("QA Окно",0,"warrior","QA Frontier","f2p",928137).get("ok",false) and game.npcs.size()==1000 and FileAccess.file_exists(game.save_path),"actual 1000 NPC world and initial save"):stop();return
	game.set_speed(0);game.player["level"]=20;game.player["energy"]=100.0;game.player["energy_time"]=float(game.time_min)
	for npc in game.npcs:
		if not G.guild_of(game,npc).is_empty() or S.is_busy(game,str(npc["id"])):continue
		if not ready(npc):continue
		ids.append(str(npc["id"]))
		if ids.size()==4:break
	if not ck(ids.size()==4,"four actual independent available NPCs"):stop();return
	var chief_id:String=str(ids[0]);var deputy_id:String=str(ids[1]);var helper_id:String=str(ids[2])
	actor(chief_id)["gold"]=maxi(500,int(actor(chief_id)["gold"]))
	if finish(G.create(game,actor(chief_id),"QA Фиксированный организатор",true),"guild_create").is_empty():stop();return
	gid=str(G.guild_of(game,actor(chief_id)).get("id",""))
	if not ck(not gid.is_empty(),"actual NPC-owned guild") or finish(G.set_recruit_policy(game,actor(chief_id),G.capacity(own()),"mass",true,1),"guild_policy").is_empty():stop();return
	if finish(G.invite(game,actor(chief_id),"player"),"guild_invite").is_empty() or finish(game.guild_accept_invite(gid),"guild_join").is_empty():stop();return
	for id in ids.slice(1):
		if finish(G.apply(game,actor(str(id)),gid),"guild_apply").is_empty():stop();return
	var appointment:String=finish(G.set_deputy(game,actor(chief_id),deputy_id,true),"guild_deputy")
	if not ck(not appointment.is_empty() and G.member_role(own(),actor(deputy_id))=="deputy" and not actor(deputy_id)["guild_rank"] in ["officer","leader"],"actual canonical deputy office, separate career rank"):stop();return
	freeze_other_guilds()
	var plan:Dictionary=plan_for(deputy_id)
	if plan.is_empty():stop();return
	var key:String=str(plan["id"])
	if finish(game.guild_set_attendance(key,true),"guild_attendance").is_empty() or finish(G.set_attendance(game,actor(helper_id),key,true),"guild_attendance").is_empty():stop();return
	if not ck(ready(actor(chief_id)) and str(G._npc_manager(game,own()).get("id",""))==chief_id,"chief returns and is preferred current manager"):stop();return
	# The chief's actual one-time decision is evaluated by the existing NPC
	# path. If he accepted, cancel by a real canonical RSVP, never a fake marker.
	var decided:bool=G.consider_attendance(game,actor(chief_id))
	if decided:
		var job_id:String=S.busy_job(game,chief_id)
		if not ck(not job_id.is_empty() and S.job(game,job_id).get("kind")=="guild_attendance","chief actually accepted RSVP") or not advance(int(S.job(game,job_id)["end_ms"])):stop();return
		if finish(G.set_attendance(game,actor(chief_id),key,false),"guild_attendance").is_empty():stop();return
	if not ck(actor(chief_id).get("last_guild_rsvp_decision","")==key and not chief_id in own()["activity_plan"]["reserved_ids"],"actual chief declined or canonically cancelled once"):stop();return
	plan=own()["activity_plan"].duplicate(true)
	if not ck(game.save_game() and raw_guild(raw()).get("activity_plan")==plan and game.load_game(false) and own()["activity_plan"]==plan and G.member_role(own(),actor(deputy_id))=="deputy" and actor(chief_id).get("last_guild_rsvp_decision","")==key,"original exact organizer, opt-ins and chief decision durable before due"):stop();return
	# A brief actual absence. Only the exact dispatcher advances the clock;
	# Guild.tick below is the actual production service entry under test.
	if not ck(offline(actor(deputy_id)),"original organizer genuinely temporarily offline") or not advance(S.to_ms(float(plan["at"]))+1):stop();return
	freeze_other_guilds()
	var energies:Dictionary=energy_snapshot();var seq:int=int(game.activity_data["seq"])
	var raids:int=int(own()["raid_count"]);var treasury:int=int(own()["treasury"])
	G.tick(game,1.0)
	if not ck(_no_combat_delta(plan,seq,energies,raids,treasury) and not S.is_busy(game,chief_id),"due tick waits with exact original manager/ROSTER, no replacement reservation, energy, result or treasury change"):stop();return
	var retry:float=float(own()["next_action"])
	if not ck(retry>float(game.time_min) and retry<float(plan["expires"]) and ready(actor(deputy_id)),"original organizer returns during exact still-valid window") or not advance(S.to_ms(retry)+1):stop();return
	freeze_other_guilds();energies=energy_snapshot()
	G.tick(game,1.0)
	var job_id:String=str(own().get("pending_activity",""));var job:Dictionary=S.job(game,job_id);var ctx:Dictionary=job.get("context",{})
	var lineup:Array=ctx.get("left_ids",[])
	if not ck(not job_id.is_empty() and job.get("kind")=="guild_raid" and ctx.get("actor_id")==deputy_id and not lineup.is_empty() and lineup[0]==deputy_id and "player" in lineup and helper_id in lineup and not chief_id in lineup and own()["activity_plan"].is_empty(),"one actual exact original organizer combat and explicit RSVP roster; chief not substituted"):stop();return
	var exact_energy:bool=true
	for id in energies:
		exact_energy=exact_energy and game.energy_of(actor(str(id)))==int(energies[id])-(20 if id in lineup else 0)
	if not ck(exact_energy,"only actual booked combat participants charged canonical energy"):stop();return
	if not ck(game.save_game() and S.job(game,job_id)==job and game.load_game(false) and S.job(game,job_id).get("context")==ctx,"exact pending real organizer and roster persist across reload"):stop();return
	for i in range(32):
		job=S.job(game,job_id)
		if job.is_empty():break
		if not advance(int(job["due_ms"])):stop();return
	var completed:Dictionary=own().get("last_raid",{});var persisted:Dictionary=raw()
	if not ck(S.job(game,job_id).is_empty() and receipt(game.activity_data,job_id,"guild_raid") and receipt(persisted.get("activity_data",{}),job_id,"guild_raid") and int(own()["raid_count"])==raids+1 and completed.get("participants")==lineup and raw_guild(persisted).get("last_raid")==completed,"actual single combat completion, exact roster/receipt durably saved (win not forced)"):stop();return
	if not ck(game.load_game(false) and receipt(game.activity_data,job_id,"guild_raid") and own().get("last_raid")==completed,"real battle unchanged after durable reload"):stop();return
	# Role-loss scenario uses a second real plan, actual override, then the
	# canonical revocation of that same deputy's independent authority.
	var role_plan:Dictionary=plan_for(deputy_id,15.0)
	if role_plan.is_empty():stop();return
	var role_key:String=str(role_plan["id"])
	if finish(G.set_attendance(game,actor(helper_id),role_key,true),"guild_attendance").is_empty():stop();return
	if not ck(actor(deputy_id).get("attendance_override",{}).get("key")==role_key and actor(helper_id).get("attendance_override",{}).get("key")==role_key,"actual adjustable organizer/volunteer attendance overrides exist") or not ck(ready(actor(chief_id)),"chief can revoke actual appointment"):stop();return
	var revoked:String=finish(G.set_deputy(game,actor(chief_id),deputy_id,false),"guild_deputy")
	if not ck(not revoked.is_empty() and not G._can_manage(own(),actor(deputy_id)),"actual original organizer lost management authority") or not ck(offline(actor(chief_id)) and G._npc_manager(game,own()).is_empty(),"no online manager remains"):stop();return
	own()["next_action"]=float(game.time_min)+180.0;freeze_other_guilds();energies=energy_snapshot();seq=int(game.activity_data["seq"])
	G.tick(game,1.0)
	if not ck(own()["activity_plan"].is_empty() and actor(deputy_id).get("attendance_override",{}).get("key")!=role_key and actor(helper_id).get("attendance_override",{}).get("key")!=role_key and seq==int(game.activity_data["seq"]) and energies==energy_snapshot() and str(own().get("pending_activity","")).is_empty(),"role loss cancels old plan and matching overrides despite no manager/cadence, no combat cost"):stop();return
	# A third genuine plan expires with its organizer and all NPC managers
	# offline. Cleanup must not wait for the next management cadence.
	var expiry_plan:Dictionary=plan_for(chief_id,15.0)
	if expiry_plan.is_empty():stop();return
	var expiry_key:String=str(expiry_plan["id"])
	if finish(G.set_attendance(game,actor(helper_id),expiry_key,true),"guild_attendance").is_empty() or finish(game.guild_set_attendance(expiry_key,true),"guild_attendance").is_empty():stop();return
	if not ck(actor(chief_id).get("attendance_override",{}).get("key")==expiry_key and actor(helper_id).get("attendance_override",{}).get("key")==expiry_key,"real third organizer/volunteer overrides and human opt-in"):stop();return
	for id in ids:
		if not offline(actor(str(id))):ck(false,"actual offline presence fixture");stop();return
	if not ck(G._npc_manager(game,own()).is_empty(),"all actual managers offline before expiration") or not advance(S.to_ms(float(expiry_plan["expires"]))+1000):stop();return
	own()["next_action"]=float(game.time_min)+180.0;freeze_other_guilds();energies=energy_snapshot();seq=int(game.activity_data["seq"])
	G.tick(game,1.0)
	if not ck(own()["activity_plan"].is_empty() and actor(chief_id).get("attendance_override",{}).get("key")!=expiry_key and actor(helper_id).get("attendance_override",{}).get("key")!=expiry_key and G.reserved_energy(game,game.player)==0 and energies==energy_snapshot() and seq==int(game.activity_data["seq"]) and int(own()["raid_count"])==raids+1,"expired exact plan and RSVP cleared with no online manager/no additional battle, charges or receipt"):stop();return
	ck(game.save_game() and game.load_game(false) and own()["activity_plan"].is_empty() and receipt(game.activity_data,job_id,"guild_raid") and raw_guild(raw())["activity_plan"].is_empty(),"cleanup and previous actual battle remain durable after reload")
	stop()
