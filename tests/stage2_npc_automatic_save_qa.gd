extends SceneTree
## QA-only derivative of exact Stage2 corrected 8bb1285; durable fixture unchanged.
## Tests new positive NPC-only same-completion persistence BEFORE explicit save.
## Two predeclared modes: positive+unsealed, or historical zero candidate. No
## result/XP fabrication, seed retry, production user save or automatic run.
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Guild=preload("res://scripts/guilds.gd")
const Experience=preload("res://scripts/tactics_experience.gd")
const Role=preload("res://scripts/guild_tactics.gd")
const Combat=preload("res://scripts/combat.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const TimedEconomy=preload("res://scripts/economy_timing.gd")
var game:Node
var failures:int=0
var checks:int=0
var positive_npc_count:int=0
var positive_human_count:int=0
var case_mode:String=""
var positive_npc_only_count:int=0
var zero_npc_only_count:int=0
var unsealed_npc_only_count:int=0
var case_started_us:int=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL "+msg)
func stop()->void:
	game.save_enabled=false
	print("STAGE2 NPC SAVE QA case=",case_mode," checks=",checks," failures=",failures," actual_positive_npc_only=",positive_npc_only_count," actual_zero_npc_only=",zero_npc_only_count," actual_unsealed_npc_only=",unsealed_npc_only_count," wall_ms=",float(Time.get_ticks_usec()-case_started_us)/1000.0," total_save_generation=",game._save_generation," committed_generation=",game._save_committed_generation)
	quit(0 if failures==0 else 1)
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
func ready(id:String,cls:String="",formation:String="")->void:
	var a:Dictionary=game.get_actor(id)
	a["online"]=true;a["energy"]=100.0;a["energy_time"]=game.time_min;a["break_until"]=0.0
	a["schedule"]={"windows":[{"start":0.0,"duration":1440.0}],"week_mask":127}
	if not cls.is_empty():a["class_id"]=cls
	if not formation.is_empty():a["combat_formation"]=formation
	a["level"]=10;a["equipment"]={};a.erase("base_stats")
	Scheduler.transition_presence(game,id,true)
# Predeclared varied actual classes, equal fixture level and no gear.
# Strong commanders are chosen from the real high-quality end; their allies
# have mixed real styles, without modifying randomized skills or seeds.
func set_rosters(human_members:Array,chief:String,npc_members:Array,human_manual:bool=false,npc_commander:String="")->void:
	# Historical zero case uses the exact predeclared three-fighter setup
	# observed in 8bb0ee32 (not a promise that current Combat still gives zero).
	if case_mode=="zero":
		for row in [["player","warrior","front"],[human_members[0],"mage","back"],[human_members[1],"berserker","auto"],[chief,"warrior","front"],[npc_members[0],"mage","back"],[npc_members[1],"berserker","auto"]]:ready(row[0],row[1],row[2])
		return
	ready("player","mage" if human_manual else "warrior","back" if human_manual else "front")
	var allied_classes:Array=["warrior" if human_manual else "mage","berserker","archer","warrior"]
	for i in human_members.size():
		ready(str(human_members[i]),allied_classes[i],"front" if i==3 or (i==0 and human_manual) else ("back" if i==0 else "auto"))
	ready(chief,"warrior","front")
	for i in npc_members.size():
		var id:String=str(npc_members[i])
		var cls:String="mage" if id==npc_commander or (npc_commander.is_empty() and i==0) else ["warrior","berserker","archer","warrior"][i]
		ready(id,cls,"back" if cls=="mage" else ("front" if cls=="warrior" else "auto"))

func willing(a:Dictionary)->bool:
	var p:Dictionary=a.get("profile",{});var identity:Dictionary=a.get("identity",{})
	return float(p.get("sociability",0.5))*0.40+float(p.get("builds",0.5))*0.20+float(identity.get("ambition",0.5))*0.40>=0.43 and float(p.get("sociability",0.5))*0.60+float(p.get("builds",0.5))*0.20>=0.32
func eligible_pool()->Array:
	var candidates:Array=[]
	for a in game.npcs:
		if not str(a.get("guild_id","")).is_empty() or Scheduler.is_busy(game,str(a["id"])) or not willing(a):continue
		candidates.append(a)
	candidates.sort_custom(func(a,b):return float(Combat.tactical_profile(a)["skill"])>float(Combat.tactical_profile(b)["skill"]))
	return candidates.map(func(a):return str(a["id"]))
func join(gid:String,id:String)->bool:
	var a:Dictionary=game.get_actor(id)
	ready(id)
	if not action(Guild.apply(game,a,gid)):return false
	if game.get_actor(id).get("guild_id")!=gid:
		# An elite NPC founder may keep recruitment closed. Resolve the real
		# pending application through the actual leader's scheduled action.
		var guild:Dictionary=Guild.get_guild(game,gid)
		var leader:Dictionary=game.get_actor(str(guild.get("leader_id","")))
		if not action(Guild.decide_application(game,leader,id,true)):return false
	return game.get_actor(id).get("guild_id")==gid
func same_order_parity(job:Dictionary)->void:
	# Same real projected roster, same canonical seed, linked/manual provenance
	# only. Deliberately select the exact ordinary legal recommendation every
	# turn; compare complete actual outcome and RNG/time, excluding new metadata.
	var left:Array=job["left"];var right:Array=job["right"];var ctx:Dictionary=job["context"]
	var r1:=RandomNumberGenerator.new();r1.seed=int(job["combat_seed"])
	var r2:=RandomNumberGenerator.new();r2.seed=int(job["combat_seed"])
	var plain:Dictionary=Combat.begin_battle(left,right,r1,[],false)
	var plan:Dictionary=Experience.seal(ctx,left,right,true,"player","human",0,{"player":true},{})
	var human:Dictionary=Combat.begin_battle(left,right,r2,["player"],false,"normal",[],plan)
	var count:int=0
	while not human.get("finished",true) and count<100:
		var c:Dictionary=Combat.battle_choice(human)
		if not c.get("waiting",false) or not Combat.battle_step(human,int(c["recommended_target"]),str(c["recommended_skill"])).get("ok",false):break
		count+=1
	var baseline:Dictionary=Combat.battle_result(plain);var chosen:Dictionary=Combat.battle_result(human)
	var metadata:Array=chosen.get("tactic_events",[])
	var q:Dictionary=Experience.qualified(plan,chosen)
	for key in ["tactic_events","tactic_seal","tactic_ended_by"]:chosen.erase(key)
	check(count>0 and not metadata.is_empty() and q.is_empty() and baseline==chosen and plain.get("rng_state")==human.get("rng_state"),"identical ordinary orders: exact actual Combat result, timing, RNG; matching provenance no XP")
	var actor:Dictionary=game.player.duplicate(true);actor["tactics_experience"]={"xp":20}
	check(Worker.project_actor(actor)==Worker.project_actor(game.player),"role XP not in numeric/reward worker inputs")
func isolated_fixture()->bool:
	var declared:String=OS.get_environment("C06_STAGE2_SAVE_QA_XDG").simplify_path()
	var actual:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var user_root:String=ProjectSettings.globalize_path("user://").simplify_path()
	return OS.get_environment("C06_STAGE2_SAVE_QA_CLEARANCE")=="confirmed" and declared.is_absolute_path() and not declared.is_empty() and declared==actual and user_root.begins_with(declared.trim_suffix("/")+"/")

func bytes_on_disk(path:String)->int:
	var f:=FileAccess.open(path,FileAccess.READ)
	if f==null:return -1
	return f.get_length()

func boundary_before(job:Dictionary,label:String)->Dictionary:
	# A fresh successful explicit baseline save already contains this exact timed
	# job. Count only the following real canonical completion, not preparation,
	# worker compute or checkpoint IO. No unrelated passive event can intrude.
	var end_ms:int=int(job["end_ms"])
	var before_probe:String=Worker.digest(game._capture_save_state(0.0))
	var market:int=TimedEconomy.next_passive_ms(game)
	if not check_return(Worker.digest(game._capture_save_state(0.0))==before_probe,label+" actual passive boundary lookup leaves canonical state unchanged"):return {}
	var dest:String=game._save_absolute()
	var disk:Variant=game._read_save_data(dest)
	var sha:String=FileAccess.get_sha256(dest)
	var size:int=bytes_on_disk(dest)
	var gen:int=int(game._save_generation);var committed:int=int(game._save_committed_generation)
	var isolated:bool=isolated_fixture() and not game.is_processing() and game.save_enabled and not game.offline_catchup_active and game._activity_unsaved.is_empty() and game._activity_clock_error.is_empty() and game._autosave_thread==null and not game._autosave_queued and game.activity_worker_count==1 and game.activity_data["jobs"].size()==1 and game.manual_pending.is_empty() and Scheduler.now_ms(game)<end_ms and (market<0 or market>end_ms) and not "player" in job["real_ids"] and job["context"].get("actor_id")!="player" and not job["manual"] and not job["legacy"] and not Experience.has_tournament_metadata(job["context"])
	if not check_return(isolated,label+" isolated NPC-only single job, fixed exact completion, no unrelated passive market or wall autosave"):return {}
	if not check_return(disk is Dictionary and disk.get("activity_data",{}).get("jobs",{}).get(job["id"])==job and not sha.is_empty() and size>0 and gen==committed and game._save_lease.held(dest),label+" exact timed durable baseline and held fixture lease"):return {}
	return {"generation":gen,"committed":committed,"sha":sha,"bytes":size,"path":dest,"now_ms":Scheduler.now_ms(game),"end_ms":end_ms,"market_ms":market}

func check_return(ok:bool,msg:String)->bool:
	check(ok,msg);return ok

func observe_completion(job:Dictionary,before:Dictionary,expected:int,label:String)->bool:
	# Genuine scheduled completion; no manual state/clock edits or fabricated
	# result. The only possible sync write here is Game's real completion path.
	var counts:Array=[0,0]
	var on_activity:=func(_outcome):counts[0]+=1
	var on_battle:=func(_result):counts[1]+=1
	game.activity_completed.connect(on_activity);game.battle_started.connect(on_battle)
	var started:int=Time.get_ticks_usec()
	var ok:bool=advance(int(job["end_ms"]))
	var elapsed:float=float(Time.get_ticks_usec()-started)/1000.0
	game.activity_completed.disconnect(on_activity);game.battle_started.disconnect(on_battle)
	var after_hash:String=FileAccess.get_sha256(before["path"])
	var after_bytes:int=bytes_on_disk(before["path"])
	var dg:int=int(game._save_generation)-int(before["generation"])
	var dc:int=int(game._save_committed_generation)-int(before["committed"])
	var want:int=1 if expected>0 else 0
	print("NPC_SAVE_BOUNDARY ",{"case":case_mode,"label":label,"job":job["id"],"expected_actual_xp":expected,"start_ms":before["now_ms"],"end_ms":job["end_ms"],"duration_ms":job["duration_ms"],"passive_next_ms":before["market_ms"],"wall_ms":elapsed,"generation_before":before["generation"],"generation_after":game._save_generation,"committed_before":before["committed"],"committed_after":game._save_committed_generation,"delta_sync":dg,"delta_commit":dc,"bytes_before":before["bytes"],"bytes_after":after_bytes,"hash_changed":after_hash!=before["sha"],"signals":counts})
	ok=check_return(ok and Scheduler.now_ms(game)==int(job["end_ms"]) and Scheduler.job(game,job["id"]).is_empty() and game._activity_unsaved.is_empty() and game._activity_clock_error.is_empty() and counts==[0,0],label+" actual exact completion, no human signal or pending/clock error") and ok
	ok=check_return(dg==want and dc==want and after_bytes>0 and not after_hash.is_empty() and ((after_hash!=before["sha"])==(want==1)),label+" exactly expected sync attempts/commits and durable hash change before explicit save") and ok
	return ok

func disk_positive_award(job:Dictionary,issuer_id:String,award:Dictionary,summary:Dictionary)->bool:
	var disk:Variant=game._read_save_data(game._save_absolute())
	if not check_return(disk is Dictionary,"automatic positive commit contains actual readable saved world"):return false
	var id:String=job["id"];var data:Dictionary=disk["activity_data"]
	var actual_actor:Dictionary={}
	for a in [disk["player"]]+disk["npcs"]:
		if a["id"]==issuer_id:actual_actor=a;break
	var actual_guild:Dictionary={}
	for g in disk["guilds"]:
		if g["id"]==job["context"]["guild_id"]:actual_guild=g;break
	var found:Array=data["receipts"].filter(func(r):return r.get("id")==id)
	var live:Array=game.activity_data["receipts"].filter(func(r):return r.get("id")==id)
	var record_key:String="last_raid" if job["kind"]=="guild_raid" else ("last_mass_war" if job["kind"]=="guild_mass_war" else "last_war")
	var record:Dictionary=actual_guild.get(record_key,{})
	var actor_rows:Array=actual_actor.get("tactics_experience",{}).get("receipts",[])
	var holder_rows:Array=game.get_actor(issuer_id).get("tactics_experience",{}).get("receipts",[])
	return check_return(not data["jobs"].has(id) and Scheduler.to_ms(float(disk["time_min"]))==int(job["end_ms"]) and found.size()==1 and live.size()==1 and found[0]==live[0] and found[0].get("digest")==job["digest"] and actor_rows.filter(func(r):return r.get("id")==id)==[award] and actor_rows==holder_rows and actual_actor.get("tactics_experience",{})==game.get_actor(issuer_id).get("tactics_experience",{}) and record.get("tactic_command")==summary and record.get("tactics_receipt")==award,"actual positive NPC automatic durable job/ring/portfolio/guild record exact BEFORE any manual save")

func finish_and_reload(job_id:String,issuer_id:String,control:String="")->bool:
	var pending:Dictionary=Scheduler.job(game,job_id).duplicate(true)
	var reward_seed:int=pending["reward_seed"]
	var before:Dictionary=Experience.view(game.get_actor(issuer_id))
	if not reload():return false
	check(Scheduler.job(game,job_id)==pending,"sealed reserved job exact after save/reload")
	if pending["status"]!="timed" and not advance(Scheduler.now_ms(game)):return false
	var resolved:Dictionary=Scheduler.job(game,job_id).duplicate(true)
	check(resolved.get("status")=="timed" and resolved["reward_seed"]==reward_seed and resolved.get("result",{}).get("tactic_seal")==pending["context"]["tactic_plan"]["seal"],"engine result and reserved reward seed canonical")
	if resolved.get("status")!="timed":return false
	check(Experience.view(game.get_actor(issuer_id))==before,"no experience before canonical settlement")
	var qualified:Dictionary=Experience.qualified(pending["context"]["tactic_plan"],resolved["result"])
	var diagnostic:Dictionary=Experience.diagnostics(pending["context"]["tactic_plan"],resolved["result"])
	var expected:int=mini(int(qualified.get("xp",0)),Experience.MAX_XP-int(before["xp"]))
	print("PRE-SETTLE issuer=",issuer_id," gates=",diagnostic," expected XP=",expected," actual events=",resolved["result"]["tactic_events"])
	if not reload():return false
	check(Scheduler.job(game,job_id)==resolved,"exact calculated battle after reload")
	var npc_only:bool=not control.is_empty()
	var prerequisite_ok:bool=true
	if npc_only:
		if not check_return(resolved["context"]["tactic_plan"].get("authorization",{}).get("source")=="npc_leader" and not "player" in resolved["real_ids"],"actual NPC-only autonomous command provenance"):return false
		# A different result from the predeclared historical zero or positive
		# is real, not grounds to hunt another seed or modify eligibility.
		prerequisite_ok=check_return((expected>0)==(control=="positive"),"predeclared "+control+" control prerequisite; unavailable if actual qualification differs")
		var measured:Dictionary=boundary_before(resolved,"sealed_"+control)
		if measured.is_empty() or not observe_completion(resolved,measured,expected,"sealed_"+control):return false
	elif not advance(int(resolved["end_ms"])):return false
	check(Scheduler.job(game,job_id).is_empty(),"canonical settlement releases once")
	var actor:Dictionary=game.get_actor(issuer_id)
	var portfolio:Dictionary=Experience.view(actor)
	var delta:int=int(portfolio["xp"])-int(before["xp"])
	if not check_return(delta==expected and delta>=0 and delta<=18,"actual qualification equals settled XP for "+issuer_id):return false
	if npc_only:
		if delta>0:positive_npc_only_count+=1
		else:zero_npc_only_count+=1
	check(Experience.valid_state(actor) and Experience.valid_receipt_links([game.player]+game.npcs,game.activity_data),"canonical portfolio custody")
	var g:Dictionary=Guild.guild_of(game,actor)
	var record_key:String="last_raid" if pending["kind"]=="guild_raid" else ("last_mass_war" if pending["kind"]=="guild_mass_war" else "last_war")
	var summary:Dictionary=g.get(record_key,{}).get("tactic_command",{})
	var plan:Dictionary=pending["context"]["tactic_plan"]
	var target_key:String=str(pending["kind"])+":"+str(pending["context"].get("raid_id",pending["context"].get("enemy_guild_id","")))
	var reason:Variant=summary.get("reason")
	if not check_return(summary.size()==11 and summary.get("issuer_id")==issuer_id and summary.get("source")==plan["mode"] and summary.get("seal")==plan["seal"] and summary.get("target_key")==target_key and summary.get("receipt_id")==job_id and summary.get("result_digest")==resolved["digest"] and summary.get("xp")==delta and summary.get("diagnostic")==diagnostic and summary.get("executed_count")==diagnostic["executed_count"] and summary.get("ended_by")==diagnostic["ended_by"] and reason in ["earned","forfeit","inactive_issuer","weak_or_passive","no_effective_distinct_choice","cap","repeat","no_credit"] and (reason=="earned")== (delta>0),"actual positive or zero-XP summary exactly matches engine evidence"):return false
	var ring:Array=game.activity_data["receipts"].filter(func(r):return r.get("id")==job_id)
	var expected_t:Dictionary={"issuer_id":issuer_id,"seal":plan["seal"],"source":plan["mode"],"xp":delta,"target_key":target_key,"executed_count":diagnostic["executed_count"],"reason":reason,"ended_by":diagnostic["ended_by"]}
	if not check_return(ring==[{"id":job_id,"seq":resolved["seq"],"kind":resolved["kind"],"end_ms":resolved["end_ms"],"digest":resolved["digest"],"tactics":expected_t}],"actual sealed canonical six-field ring and exact eight-field summary, even zero XP"):return false
	var row:Dictionary={}
	if delta>0:
		row=portfolio["recent"].back()
		if not check_return(row["id"]==job_id and row["issuer_id"]==issuer_id and row["result_digest"]==resolved["digest"] and row["seal"]==plan["seal"] and row["awards"]==Experience.trim_awards(qualified["awards"],delta) and g.get(record_key,{}).get("tactics_receipt",{})==row,"actual visible guild and actor canonical award match"):return false
	else:
		if not check_return(not g.get(record_key,{}).has("tactics_receipt"),"zero command has no positive award"):return false
	if npc_only and delta>0:
		# Critical: no explicit save before reading and loading the automatic
		# positive NPC-only durable completion. Never repair failed assertion.
		if not disk_positive_award(resolved,issuer_id,row,summary):return false
		if not check_return(game.load_game(false),"load directly after automatic NPC-only positive sync commit, no explicit save"):return false
	else:
		# Zero and ordinary controls deliberately do not force a completion
		# save; the explicit later QA checkpoint is outside measurement.
		if not reload():return false
	check(Experience.view(game.get_actor(issuer_id))==portfolio and Scheduler.job(game,job_id).is_empty(),"durable experience exact after reload")
	var saved_guild:Dictionary=Guild.guild_of(game,game.get_actor(issuer_id))
	check(saved_guild.get(record_key,{}).get("tactic_command")==summary,"actual role summary survives durable save even at zero XP")
	check(not Scheduler.complete(game,job_id,func(_packet):return {"ok":false}).get("ok",false),"cannot replay completed job")
	check(Experience.view(game.get_actor(issuer_id))==portfolio,"no replay XP credit")
	print("Durable issuer ",issuer_id," delta=",delta," events=",resolved["result"].get("tactic_events",[]).size()," receipt=",job_id)
	return prerequisite_ok

func plain_npc_control(chief_id:String,guild_id:String,raid_id:int,ordered_ids:Array)->bool:
	# Actual unsealed NPC raid using the same ordered real roster and raid
	# catalogue (new legal booking and its own genuine seed, never re-rolled).
	var g:Dictionary=Guild.get_guild(game,guild_id);var chief:Dictionary=game.get_actor(chief_id)
	var active:Dictionary=Role.active(game,g)
	if not check_return(not active.is_empty() and active.get("npc_id") in ordered_ids,"accepted commander still exists; ordinary auto path must not silently delegate"):return false
	var started:Dictionary=Guild.raid(game,chief,raid_id,ordered_ids,false)
	if not check_return(started.get("ok",false),"actual unsealed NPC-only ordinary raid reserves"):return false
	var id:String=started["job_id"];var pending:Dictionary=Scheduler.job(game,id).duplicate(true)
	if not check_return(pending["context"]["left_ids"]==ordered_ids and not Experience.has_mode_metadata(pending["context"]) and not "player" in pending["real_ids"] and not pending["manual"],"ordinary NPC control exact real roster without any tactic plan"):return false
	if not reload():return false
	if not advance(Scheduler.now_ms(game)):return false
	var job:Dictionary=Scheduler.job(game,id).duplicate(true)
	if not check_return(job.get("status")=="timed" and not Experience.has_mode_metadata(job["result"]) and Worker.digest(job["result"])==job["digest"],"actual ongoing ordinary NPC raw result no command provenance"):return false
	if not reload():return false
	var roles:Dictionary={}
	for aid in job["real_ids"]:roles[aid]=game.get_actor(str(aid)).get("tactics_experience",{}).duplicate(true)
	var before:Dictionary=boundary_before(job,"unsealed_ordinary")
	if before.is_empty() or not observe_completion(job,before,0,"unsealed_ordinary"):return false
	var ring:Array=game.activity_data["receipts"].filter(func(r):return r.get("id")==id)
	g=Guild.get_guild(game,guild_id)
	if not check_return(ring==[{"id":id,"seq":job["seq"],"kind":job["kind"],"end_ms":job["end_ms"],"digest":job["digest"]}] and not g.get("last_raid",{}).has("tactic_command") and not g.get("last_raid",{}).has("tactics_receipt"),"ordinary exact five-key receipt and no tactical guild summary/award"):return false
	for aid in roles:
		if not check_return(game.get_actor(str(aid)).get("tactics_experience",{})==roles[aid],"ordinary participant has no extra XP "+str(aid)):return false
	check(Role.active(game,g)==active,"ordinary battle leaves appointment unchanged, no implicit command")
	unsealed_npc_only_count+=1
	# This explicit checkpoint is AFTER no-write boundary measurement.
	return reload() and check_return(game.activity_data["receipts"].filter(func(r):return r.get("id")==id)==ring,"ordinary subsequent explicit QA reload exact canonical receipt")

func _run()->void:
	var cases:Array=[]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("case="):cases.append(arg.trim_prefix("case="))
	if cases.size()!=1 or not cases[0] in ["positive","zero"] or not isolated_fixture():
		print("BLOCKED: separate exact QA lane with fresh isolated XDG clearance and exactly one explicit positive/zero case required");quit(1);return
	case_mode=cases[0]
	game=root.get_node("Game")
	if not game.player.is_empty() or not game.npcs.is_empty():
		print("BLOCKED: QA requires fresh empty Game");quit(1);return
	game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	game.save_path="user://stage2_c06_npc_save_%s_%d.save"%[case_mode,OS.get_process_id()]
	if FileAccess.file_exists(game._save_absolute()):
		print("BLOCKED: unique fresh synthetic save required");quit(1);return
	case_started_us=Time.get_ticks_usec()
	check(game.create_character("QA command",0,"warrior","QA","f2p",5193781).get("ok",false),"1000 NPC world")
	if game.player.is_empty():stop();return
	check(game.npcs.size()==1000,"real full actor population")
	game.player["gold"]=500;ready("player","warrior","front")
	game.save_enabled=true
	if not action(game.guild_create("QA durable command",true)):stop();return
	var human_gid:String=str(game.player["guild_id"])
	var pool:Array=eligible_pool()
	var need:int=5 if case_mode=="zero" else 9
	check(pool.size()>=need,"real guildless willing predeclared candidates")
	if pool.size()<need:stop();return
	var human_commander:String=pool[0]
	var human_members:Array=[human_commander,pool[1]] if case_mode=="zero" else [human_commander,pool[-1],pool[-2],pool[-3]]
	var chief_id:String=pool[2] if case_mode=="zero" else pool[-4]
	var npc_candidates:Array=[str(pool[3]),str(pool[4])] if case_mode=="zero" else [str(pool[1]),str(pool[-5]),str(pool[-6]),str(pool[-7])]
	for id in human_members:
		if not join(human_gid,str(id)):stop();return
	var chief:Dictionary=game.get_actor(chief_id);chief["gold"]=500;ready(chief_id,"warrior","front")
	if not action(Guild.create(game,chief,"QA rival commander",true)):stop();return
	var npc_gid:String=str(game.get_actor(chief_id)["guild_id"])
	for id in npc_candidates:
		if not join(npc_gid,str(id)):stop();return
	# Genuine player-leader offer; pending and accepted state survive full save.
	check(game.guild_tactics_offer(human_commander).get("ok",false),"durably offer real NPC command")
	if not reload():stop();return
	var home:Dictionary=Guild.get_guild(game,human_gid);var rival:Dictionary=Guild.get_guild(game,npc_gid)
	check(Role.status(game,home)["offer"].get("npc_id")==human_commander and Role.active(game,home).is_empty(),"pending offer persisted, no premature authority")
	ready(human_commander,"mage","back")
	check(Guild.actor_action(game,game.get_actor(human_commander)) and Role.active(game,home).get("npc_id")==human_commander,"real NPC actor accepts leader offer")
	if not reload():stop();return
	home=Guild.get_guild(game,human_gid);rival=Guild.get_guild(game,npc_gid)
	check(Role.active(game,home).get("npc_id")==human_commander,"accepted appointment persisted")
	# Comparable controlled roster on both sides; no gear-based or XP buff.
	set_rosters(human_members,chief_id,npc_candidates)
	home["next_war_at"]=game.time_min;rival["next_war_at"]=game.time_min
	var preview:Dictionary=game.guild_tactics_preview("guild_war",npc_gid,human_members,false)
	check(preview.get("ok",false),"prepare exact human-led delegation "+str(preview.get("error","")))
	if not preview.get("ok",false):stop();return
	var booked:Dictionary=game.guild_tactics_book("guild_war",npc_gid,human_members,false,preview["plan"]["seal"])
	check(booked.get("ok",false),"book real sealed guild war "+str(booked.get("error","")))
	if not booked.get("ok",false):stop();return
	var id:String=booked["job_id"];var frozen:Dictionary=Scheduler.job(game,id).duplicate(true)
	check(frozen["context"].get("tactic_plan")==preview["plan"],"exact booked plan")
	same_order_parity(frozen)
	# Future-only revocation must not change booked consent or issuer.
	check(game.guild_tactics_revoke().get("ok",false) and Scheduler.job(game,id)==frozen,"revocation preserves exact already-booked job")
	if not finish_and_reload(id,human_commander):stop();return
	# NPC founder's autonomous invitation and actual calendar battle, on real
	# world clock; the human is an opponent, not under NPC delegation.
	if not advance(Scheduler.now_ms(game)+Scheduler.to_ms(200.0)):stop();return
	home=Guild.get_guild(game,human_gid);rival=Guild.get_guild(game,npc_gid)
	set_rosters(human_members,chief_id,npc_candidates)
	chief=game.get_actor(chief_id)
	check(Guild.actor_action(game,chief) and not Role.status(game,rival)["offer"].is_empty(),"actual NPC leader autonomously offers role")
	var offer:Dictionary=Role.status(game,rival)["offer"]
	if offer.is_empty():stop();return
	var npc_commander:String=str(offer["npc_id"])
	if not reload():stop();return
	rival=Guild.get_guild(game,npc_gid);home=Guild.get_guild(game,human_gid)
	check(Role.status(game,rival)["offer"].get("npc_id")==npc_commander,"NPC-leader pending offer durable")
	ready(npc_commander,"mage","back")
	check(Guild.actor_action(game,game.get_actor(npc_commander)) and Role.active(game,rival).get("npc_id")==npc_commander,"real recipient autonomously accepts role")
	if not reload():stop();return
	rival=Guild.get_guild(game,npc_gid);home=Guild.get_guild(game,human_gid)
	chief=game.get_actor(chief_id)
	check(Role.active(game,rival).get("npc_id")==npc_commander,"NPC leader appointment durable")
	set_rosters(human_members,chief_id,npc_candidates)
	home["next_war_at"]=game.time_min;rival["next_war_at"]=game.time_min
	# NPC world scheduling cannot force a human defender into an ordinary
	# guild war; existing defender builder excludes player, so use raid.
	rival["next_raid_at"]=game.time_min
	if case_mode=="positive":
		rival["level"]=maxi(2,int(rival["level"]))
		set_rosters(human_members,chief_id,npc_candidates,false,npc_commander)
	# Fixed positive fixture from 8b44223 and fixed historical zero candidate
	# from 8bb0ee32. Both real catalogue encounters; never search for an award.
	var raid_id:int=0 if case_mode=="zero" else 1
	var max_roster:int=3 if case_mode=="zero" else 5
	var min_level:int=2 if case_mode=="zero" else 8
	rival["activity_plan"]=Guild._plan_row(game,rival,chief,"raid",game.time_min,[chief,game.get_actor(npc_commander)],3,max_roster,min_level,20,raid_id)
	check(Guild._execute_plan(game,rival,chief),"NPC leader executes real calendar raid")
	var npc_job:String=str(rival.get("pending_activity",""))
	var npc_frozen:Dictionary=Scheduler.job(game,npc_job)
	check(npc_frozen.get("context",{}).get("tactic_plan",{}).get("authorization",{}).get("source")=="npc_leader","exact autonomous booked authority")
	if npc_job.is_empty() or npc_frozen.is_empty():stop();return
	var same_ordered_ids:Array=npc_frozen["context"]["left_ids"].duplicate()
	if not finish_and_reload(npc_job,npc_commander,case_mode):stop();return
	if case_mode=="zero":
		check(zero_npc_only_count==1,"predeclared historical zero control must be a genuine zero in current source; otherwise explicit incomplete")
		stop();return
	check(positive_npc_only_count==1,"actual NPC-only positive automatic save required, not player-led or human-involved award")
	if not advance(Scheduler.now_ms(game)+Scheduler.to_ms(200.0)):stop();return
	rival=Guild.get_guild(game,npc_gid)
	set_rosters(human_members,chief_id,npc_candidates,false,npc_commander)
	if not check_return(float(rival["next_raid_at"])<=float(game.time_min),"ordinary same-raid control cooldown expired through actual +200 canonical minutes"):stop();return
	if not plain_npc_control(chief_id,npc_gid,raid_id,same_ordered_ids):stop();return
	check(unsealed_npc_only_count==1,"actual ordinary NPC-only no extra forced sync control")
	stop()
