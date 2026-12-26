extends SceneTree
## Actual full 1000-NPC world and durable v4 save/reload; bounded one run.
## Requires isolated XDG/user://, no production user saves. Fixture-only
## class/level/empty equipment/readiness, never fabricated XP, event or result.
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Guild=preload("res://scripts/guilds.gd")
const Experience=preload("res://scripts/tactics_experience.gd")
const Role=preload("res://scripts/guild_tactics.gd")
const Combat=preload("res://scripts/combat.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
var game:Node
var failures:int=0
var checks:int=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL "+msg)
func stop()->void:
	game.save_enabled=false
	print("TACTICS DURABLE QA checks=",checks," failures=",failures)
	quit(failures)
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
func finish_and_reload(job_id:String,issuer_id:String,positive:bool=true)->bool:
	var pending:Dictionary=Scheduler.job(game,job_id).duplicate(true)
	var reward_seed:int=pending["reward_seed"]
	var before:Dictionary=Experience.view(game.get_actor(issuer_id))
	if not reload():return false
	check(Scheduler.job(game,job_id)==pending,"sealed reserved job exact after save/reload")
	if not advance(Scheduler.now_ms(game)):return false
	var resolved:Dictionary=Scheduler.job(game,job_id).duplicate(true)
	check(resolved.get("status")=="timed" and resolved["reward_seed"]==reward_seed and resolved.get("result",{}).get("tactic_seal")==pending["context"]["tactic_plan"]["seal"],"engine result and reserved reward seed canonical")
	if resolved.get("status")!="timed":return false
	check(Experience.view(game.get_actor(issuer_id))==before,"no experience before canonical settlement")
	if not reload():return false
	check(Scheduler.job(game,job_id)==resolved,"exact calculated battle after reload")
	if not advance(int(resolved["end_ms"])):return false
	check(Scheduler.job(game,job_id).is_empty(),"canonical settlement releases once")
	var actor:Dictionary=game.get_actor(issuer_id)
	var portfolio:Dictionary=Experience.view(actor)
	var delta:int=int(portfolio["xp"])-int(before["xp"])
	if positive:check(delta>0 and delta<=18,"actual positive commander XP for "+issuer_id)
	check(Experience.valid_state(actor) and Experience.valid_receipt_links([game.player]+game.npcs,game.activity_data),"canonical portfolio custody")
	if delta>0:
		var row:Dictionary=portfolio["recent"].back()
		check(row["id"]==job_id and row["issuer_id"]==issuer_id and row["result_digest"]==resolved["digest"] and row["seal"]==pending["context"]["tactic_plan"]["seal"],"actual durable issuer receipt links exact job/engine digest")
		var guild:Dictionary=Guild.guild_of(game,actor)
		var key:String="last_raid" if pending["kind"]=="guild_raid" else ("last_mass_war" if pending["kind"]=="guild_mass_war" else "last_war")
		check(guild.get(key,{}).get("tactics_receipt",{})==row,"visible guild portfolio receipt matches actor")
	if not reload():return false
	check(Experience.view(game.get_actor(issuer_id))==portfolio and Scheduler.job(game,job_id).is_empty(),"durable experience exact after reload")
	check(not Scheduler.complete(game,job_id,func(_packet):return {"ok":false}).get("ok",false),"cannot replay completed job")
	check(Experience.view(game.get_actor(issuer_id))==portfolio,"no replay XP credit")
	print("Durable issuer ",issuer_id," delta=",delta," events=",resolved["result"].get("tactic_events",[]).size()," receipt=",job_id)
	return true
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	game.save_path="user://tactics_durable_qa_%d.save"%OS.get_process_id()
	check(game.create_character("QA command",0,"warrior","QA","f2p",5193781).get("ok",false),"1000 NPC world")
	if game.player.is_empty():stop();return
	check(game.npcs.size()==1000,"real full actor population")
	game.player["gold"]=500;ready("player","warrior","front")
	game.save_enabled=true
	if not action(game.guild_create("QA durable command",true)):stop();return
	var human_gid:String=str(game.player["guild_id"])
	var pool:Array=eligible_pool()
	check(pool.size()>=5,"real guildless willing candidates")
	if pool.size()<5:stop();return
	var human_commander:String=pool[0];var human_mate:String=pool[1]
	var chief_id:String=pool[2];var npc_candidates:Array=[str(pool[3]),str(pool[4])]
	if not join(human_gid,human_commander) or not join(human_gid,human_mate):stop();return
	var chief:Dictionary=game.get_actor(chief_id);chief["gold"]=500;ready(chief_id,"warrior","front")
	if not action(Guild.create(game,chief,"QA rival commander",true)):stop();return
	var npc_gid:String=str(game.get_actor(chief_id)["guild_id"])
	if not join(npc_gid,npc_candidates[0]) or not join(npc_gid,npc_candidates[1]):stop();return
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
	for row in [["player","warrior","front"],[human_commander,"mage","back"],[human_mate,"berserker","auto"],[chief_id,"warrior","front"],[npc_candidates[0],"mage","back"],[npc_candidates[1],"berserker","auto"]]:ready(row[0],row[1],row[2])
	home["next_war_at"]=game.time_min;rival["next_war_at"]=game.time_min
	var preview:Dictionary=game.guild_tactics_preview("guild_war",npc_gid,[human_commander,human_mate],false)
	check(preview.get("ok",false),"prepare exact human-led delegation "+str(preview.get("error","")))
	if not preview.get("ok",false):stop();return
	var booked:Dictionary=game.guild_tactics_book("guild_war",npc_gid,[human_commander,human_mate],false,preview["plan"]["seal"])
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
	for row in [["player","warrior","front"],[human_commander,"mage","back"],[human_mate,"berserker","auto"],[chief_id,"warrior","front"],[npc_candidates[0],"mage","back"],[npc_candidates[1],"berserker","auto"]]:ready(row[0],row[1],row[2])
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
	for row in [["player","warrior","front"],[human_commander,"mage","back"],[human_mate,"berserker","auto"],[chief_id,"warrior","front"],[npc_candidates[0],"mage","back"],[npc_candidates[1],"berserker","auto"]]:ready(row[0],row[1],row[2])
	home["next_war_at"]=game.time_min;rival["next_war_at"]=game.time_min
	# NPC world scheduling cannot force a human defender into an ordinary
	# guild war; existing defender builder excludes player, so use raid.
	rival["next_raid_at"]=game.time_min
	rival["activity_plan"]=Guild._plan_row(game,rival,chief,"raid",game.time_min,[chief,game.get_actor(npc_commander)],3,3,2,20,0)
	check(Guild._execute_plan(game,rival,chief),"NPC leader executes real calendar raid")
	var npc_job:String=str(rival.get("pending_activity",""))
	var npc_frozen:Dictionary=Scheduler.job(game,npc_job)
	check(npc_frozen.get("context",{}).get("tactic_plan",{}).get("authorization",{}).get("source")=="npc_leader","exact autonomous booked authority")
	if npc_job.is_empty() or npc_frozen.is_empty():stop();return
	if not finish_and_reload(npc_job,npc_commander):stop();return
	stop()
