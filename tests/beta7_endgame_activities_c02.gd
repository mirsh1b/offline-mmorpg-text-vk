extends SceneTree
## Focused Beta.7 isolated actual Game/Combat/Guild acceptance. The level,
## presence and refusal/history preparations below are explicit disposable
## fixture inputs, never presented as natural progression. Actual membership,
## boss and war reservations, costs, fights, results and receipts are canonical.
const Combat=preload("res://scripts/combat.gd")
const Guild=preload("res://scripts/guilds.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const SLOT="user://beta7_endgame_c02_only.save"
var checks:int=0
var failures:Array[String]=[]
var qa:Variant
var source_sha:String=""

func _initialize()->void:_run.call_deferred()
func _check(ok:bool,message:String)->bool:
	checks+=1
	if not ok:
		failures.append(message);printerr("BETA7_ENDGAME_C02_FAIL ",message)
	return ok

func _receipt(game:Node,id:String)->Dictionary:
	var matched:Array=Scheduler.ensure_data(game).get("receipts",[]).filter(func(r):return str(r.get("id",""))==id)
	return matched[0].duplicate(true) if matched.size()==1 else {}

func _ids(team:Array)->Array:
	var ids:Array=[]
	for a in team:ids.append(str(a["id"]))
	return ids

func _cycles(game:Node)->bool:
	var levels:Array=[5,20,50,5,75,95];var minima:Array=[3,16,40,3,65,85]
	for cycle in 12:
		var tier:Dictionary=Combat.world_boss_tier(cycle)
		var boss:Dictionary=Combat.world_boss(int(tier.level))
		if not _check(tier.level==levels[cycle%6] and tier.min_level==minima[cycle%6] and boss.level==tier.level and boss.get("traits",[])==tier.traits,"fixed shared cycle "+str(cycle)):return false
	var active:Dictionary=game.boss_status()
	return _check(int(active.cycle)==0 and active.active and active.level==5 and active.min_level==3 and active.next_level==20 and active.next_min_level==16 and active.next_at==120.0,"actual live initial cycle and next legal encounter")

func _boss(game:Node)->bool:
	if not _cycles(game):return false
	var illegal:Dictionary=game.player_boss(false)
	if not _check(not illegal.get("ok",false) and int(game.player.get("level",0))==1 and int(game.player.get("boss_cycle_attempted",-1))==-1,"actual lvl1 attempt denied before reservation"):return false
	# Explicit high-level readiness fixture; no drop manipulation or combat
	# override. A strong hero may participate in a starter cycle, but may
	# not receive mythical endgame *level* loot from a starter encounter.
	game.player["level"]=95;game.player["xp"]=0
	var ticket:Dictionary=game.player_boss(false);var id:String=str(ticket.get("job_id",""))
	var job:Dictionary=Scheduler.job(game,id)
	var ctx:Dictionary=job.get("context",{})
	if not _check(ticket.get("ok",false) and not id.is_empty() and not job.is_empty() and ctx.get("kind")=="boss" and int(ctx.get("enemy",{}).get("level",-1))==5 and int(ctx.get("cycle",-1))==0,"actual boss reservation owns starter enemy/cycle instead of actor level"):return false
	# Old v4 context lacked these two new descriptive keys; use same
	# actual reserved enemy and pure production projection, never alter
	# the committed job or force a second settlement.
	var old_ctx:Dictionary=ctx.duplicate(true);old_ctx.erase("boss_level");old_ctx.erase("boss_tier")
	if not _check(Combat.world_boss_reward_level(ctx)==5 and Combat.world_boss_reward_level(old_ctx)==5,"old in-flight context keeps reserved boss loot tier"):return false
	var result:Dictionary=qa._qa_finish(ticket)
	var receipt:Dictionary=_receipt(game,id)
	var items:Array=result.get("reward",{}).get("items",[])
	var source_items:Array=items.filter(func(it):return str(it.get("source",""))=="Древний дракон")
	var enemy:Array=result.get("initial_units",[]).filter(func(row):return int(row.get("side",-1))==1)
	if not _check(result.get("ok",false) and result.get("won",false) and result.get("canonical_job_id")==id and receipt.get("kind")=="boss" and Scheduler.job(game,id).is_empty() and enemy.size()==1 and int(enemy[0].get("level",-1))==5 and source_items.size()==1 and int(source_items[0].get("level",-1))==5,"actual settled high-level hero starter boss yields exact tier5 item and one receipt"):return false
	var before:int=Scheduler.now_ms(game)
	var repeat:Dictionary=game.player_boss(false)
	if not _check(not repeat.get("ok",false) and int(game.player.get("boss_cycle_attempted",-1))==0 and Scheduler.now_ms(game)==before and _receipt(game,id)==receipt,"same actual cycle cannot be repeated or charged again"):return false
	print("BETA7_ENDGAME_BOSS reserved_level=",ctx.enemy.level," hero_fixture_level=95 item_level=",source_items[0].level," old_ctx_tier=",Combat.world_boss_reward_level(old_ctx)," receipt=",receipt.id," attempt_once=true")
	return true

func _stage(game:Node,a:Dictionary)->bool:
	if game.save_enabled or a.is_empty() or not qa._qa_mass_presence(a,true):return false
	# Explicit eligibility fixture only; real owned NPC and actual
	# presence transition. No fake guild member, energy charge or result.
	a["level"]=maxi(2,int(a.get("level",1)));a["energy"]=100.0;a["energy_time"]=game.time_min
	return Guild._available(game,a,1,15,false)

func _take_guilds(game:Node)->Array:
	var selected:Array=[]
	for guild in game.guilds:
		if guild.get("members",[]).size()!=1 or Guild.capacity(guild)<8:continue
		var chief:Dictionary=game.get_actor(str(guild.get("leader_id","")))
		if not _stage(game,chief) or not qa._qa_mass_drain(str(guild["id"])):continue
		var result:Dictionary=qa._qa_finish(Guild.set_recruit_policy(game,chief,8,"mass",true,1))
		if not result.get("ok",false) or not bool(guild.get("open",false)) or int(guild.get("recruit_target",0))!=8:continue
		selected.append({"guild":guild,"chief":chief})
		if selected.size()==2:break
	return selected

func _recruit_to(game:Node,guild:Dictionary,chief:Dictionary,target:int)->bool:
	var attempts:int=0
	for a in game.npcs:
		if Guild.members(game,str(guild["id"])).size()>=target:break
		if not Guild.guild_of(game,a).is_empty() or not _stage(game,a):continue
		if not qa._qa_mass_drain(str(guild["id"])):return false
		if not Guild.guild_of(game,a).is_empty() or not _stage(game,a):continue
		var result:Dictionary=qa._qa_finish(Guild.apply(game,a,str(guild["id"])))
		attempts+=1
		if attempts>=60:break
		if result.get("ok",false) and str(a.get("guild_id",""))==str(guild["id"]):continue
	if not qa._qa_mass_drain(str(guild["id"])):return false
	if not _stage(game,chief):return false
	for a in Guild.members(game,str(guild["id"])):
		if not _stage(game,a):return false
	var eligible:Array=Guild._team(game,guild,chief,[],target,target,1,15,false)
	return eligible.size()==target and Guild.members(game,str(guild["id"])).size()==target

func _guild(game:Node)->bool:
	# Bounded isolated test preparation as in the actual native QA setup.
	# Current canonical reservations still settle normally by due time.
	for a in game.npcs:a["next_action"]=maxf(float(a.get("next_action",0.0)),game.time_min+60.0)
	var pairs:Array=_take_guilds(game)
	if not _check(pairs.size()==2,"two actual NPC-led guilds accept real recruitment policy"):return false
	var own:Dictionary=pairs[0].guild;var foe:Dictionary=pairs[1].guild
	var chief:Dictionary=pairs[0].chief;var enemy_chief:Dictionary=pairs[1].chief
	if not _check(_recruit_to(game,own,chief,8) and _recruit_to(game,foe,enemy_chief,5),"actual canonical applications form distinct 8 and 5-member guilds"):return false
	var all:Array=Guild._team(game,own,chief,[],8,8,1,15,false)
	var baseline:Array=Guild._team(game,own,chief,[],5,5,1,15,false)
	var rival_team:Array=Guild._team(game,foe,enemy_chief,[],3,5,2,20,false)
	if not _check(all.size()==8 and baseline.size()==5 and rival_team.size()>=3,"actual eligible online real roster and rival raid lineup"):return false
	# Explicit prior-decision fixture: the top four nonmanager candidates
	# refused this exact plan. At least one lower actor RSVP's through the
	# actual one-second canonical attendance action. No fake participants.
	var at:float=game.time_min+.25
	var plan:Dictionary=Guild._plan_row(game,own,chief,"war",at,baseline,3,5,1,15,-1,str(foe["id"]))
	own["activity_plan"]=plan
	own["next_action"]=game.time_min+60.0;foe["next_action"]=game.time_min+60.0
	own["next_war_at"]=game.time_min;foe["next_war_at"]=game.time_min;foe["next_raid_at"]=game.time_min
	var refused:Array=[]
	for a in baseline.slice(1):
		a["last_guild_rsvp_decision"]=str(plan.id);refused.append(str(a.id))
	var standby:Dictionary={}
	for a in all:
		if str(a.id)!=str(chief.id) and not str(a.id) in refused:standby=a;break
	if not _check(not standby.is_empty(),"lower actual available roster replacement"):return false
	var rsvp:Dictionary=qa._qa_finish(Guild.set_attendance(game,standby,str(plan.id),true))
	if not _check(rsvp.get("ok",false) and str(standby.id) in own["activity_plan"].get("reserved_ids",[]),"actual lower-ranked member's canonical RSVP"):return false
	var chosen:Array=Guild._plan_team(game,own,chief,plan,5)
	var selected_ids:Array=_ids(chosen)
	if not _check(chosen.size()==4 and str(standby.id) in selected_ids and selected_ids.all(func(id):return not id in refused) and selected_ids.all(func(id):return id in own.members),"refusals excluded BEFORE top-five truncation; real replacements remain"):return false
	# Actual rival has an independently valid nearby raid window. These
	# are explicit calendar fixture rows with real eligible guild actors.
	foe["activity_plan"]=Guild._plan_row(game,foe,enemy_chief,"raid",at,rival_team,3,5,2,20,0)
	var until:int=Scheduler.to_ms(at)-Scheduler.now_ms(game)
	if until>0:game._advance_world(Scheduler.to_minutes(until),false)
	var before:int=Scheduler.now_ms(game)
	var before_energy:Dictionary={}
	for a in chosen:before_energy[str(a.id)]=game.energy_of(a)
	var before_jobs:int=Scheduler.ensure_data(game).get("jobs",{}).size()
	var blocked:Dictionary=Guild.prepare_scheduled(game,chief,"guild_war",{"target_guild_id":str(foe.id),"member_ids":selected_ids},false)
	var waited:bool=Guild._execute_plan(game,own,chief)
	if not _check(not blocked.get("ok",false) and waited and not own["activity_plan"].is_empty() and str(own.get("pending_activity","")).is_empty() and Scheduler.now_ms(game)==before and Scheduler.ensure_data(game).get("jobs",{}).size()==before_jobs and chosen.all(func(a):return game.energy_of(a)==before_energy[str(a.id)]),"new rival's actual raid window blocks war reservation/energy without discarding own plan"):return false
	# Fixture cancels rival plan before the own plan retries. This is a
	# calendar precondition, not a forced result. Actual war and its
	# complete roster are now committed by the production scheduler.
	foe["activity_plan"]={}
	var launched:bool=Guild._execute_plan(game,own,chief)
	var job_id:String=str(own.get("pending_activity",""))
	var job:Dictionary=Scheduler.job(game,job_id);var ctx:Dictionary=job.get("context",{})
	var right:Array=ctx.get("right_ids",[])
	var unique:Dictionary={}
	for id in selected_ids+right:unique[id]=true
	if not _check(launched and not job_id.is_empty() and ctx.get("left_ids",[])==selected_ids and right.size()==selected_ids.size() and unique.size()==selected_ids.size()*2 and right.all(func(id):return id in foe.members) and own["activity_plan"].is_empty(),"real canonical retry reserves exactly eligible opposing online actors"):return false
	var costs:Dictionary=job.get("costs",{})
	if not _check(costs.size()==unique.size() and costs.values().all(func(cost):return int(cost)==15),"only actual reserved roster charged the existing war energy"):return false
	var settled:Dictionary=qa._qa_finish({"ok":true,"job_id":job_id})
	var result:Dictionary=own.get("last_war",{})
	var receipt:Dictionary=_receipt(game,job_id)
	if not _check(settled.get("ok",false) and not receipt.is_empty() and receipt.get("kind")=="guild_war" and Scheduler.job(game,job_id).is_empty() and result.get("participants",[])==selected_ids and result.get("opponents",[])==right and result.get("scoreboard",[]).size()==unique.size(),"actual war completes once with canonical real participants and contribution scoreboard"):return false
	print("BETA7_ENDGAME_GUILD roster=",selected_ids.size(),"+",right.size()," refused=",refused.size()," unique=",unique.size()," actual_rsvp=true blocked_without_charge=true receipt=",receipt.id)
	return true

func _next_cycle(game:Node)->bool:
	# Canonical world time advances naturally to the next global spawn.
	var delta:int=Scheduler.to_ms(120.0)-Scheduler.now_ms(game)
	if delta>0:game._advance_world(Scheduler.to_minutes(delta),false)
	var next:Dictionary=game.boss_status()
	if not _check(next.cycle==1 and next.active and next.level==20 and next.min_level==16 and next.next_level==50,"actual canonical clock crosses to shared second encounter"):return false
	var high:Dictionary=game._boss_context(game.player)
	var low:Dictionary={}
	for a in game.npcs:
		if int(a.get("level",0))<16 and int(a.get("boss_cycle_attempted",-1))!=1:low=a;break
	if not _check(not low.is_empty() and not game._boss_context(low).get("ok",false) and high.get("ok",false) and int(high["enemy"]["level"])==20 and high["enemy"].get("traits",[])==next.traits,"same global lvl20 boss gate for actual player/NPC, exact canonical enemy traits"):return false
	print("BETA7_ENDGAME_CYCLE cycle=",next.cycle," level=",next.level," min_level=",next.min_level," next_level=",next.next_level," same_actor_rules=true")
	return true

func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--source-sha="):source_sha=arg.trim_prefix("--source-sha=")
	var game:Node=root.get_node("Game")
	# Require fresh explicit isolated XDG namespace; never load or touch a
	# real user path, journal, or existing world.
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var expected:String=OS.get_environment("RUBEZH_SOLO_QA_XDG").simplify_path()
	var user_root:String=ProjectSettings.globalize_path("user://").simplify_path()
	if not _check(source_sha.length()==40 and expected.is_absolute_path() and expected==xdg and user_root.begins_with(expected.trim_suffix("/")+"/") and game.player.is_empty(),"explicit isolated XDG, pinned source and fresh disposable world"):quit(1);return
	game.save_enabled=false;game.save_path=SLOT;game.activity_worker_count=1
	if not _check(game.player.is_empty() and not FileAccess.file_exists(SLOT) and not FileAccess.file_exists(SLOT+".manual") and root.get_node_or_null("CoopSession")==null,"fresh standalone exact isolated slot"):quit(1);return
	var created:Dictionary=game.create_character("QA Рубеж",0,"warrior","QA Endgame C02","f2p",5193781)
	game.set_speed(0)
	if not _check(created.get("ok",false) and game.npcs.size()==1000,"actual persistent 1000 NPC fixture"):quit(1);return
	qa=load("res://scripts/game_visual_qa.gd").new(game)
	var boss:bool=_boss(game);var guild:bool=_guild(game) if boss else false;var cycle:bool=_next_cycle(game) if guild else false
	_check(not game.save_enabled and game.save_path==SLOT and not FileAccess.file_exists(SLOT) and not FileAccess.file_exists(SLOT+".manual") and str(game.activity_status().get("clock_error","")).is_empty(),"no user save or journal and no canonical clock error")
	var passed:bool=boss and guild and cycle and failures.is_empty()
	print("BETA7_ENDGAME_C02 passed=",passed," checks=",checks," failures=",failures.size()," source=",source_sha)
	quit(0 if passed else 1)
