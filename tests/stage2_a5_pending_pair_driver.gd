extends SceneTree
## Exact existing 8bb1285 / 8b44223 durable fixture prefix through one
## historically genuine autonomous NPC-only raid booking; one independently
## predeclared ordinary NPC-only war added after first computation.
## Actual two-positive prerequisite unverified. No retry, seed hunt, user save,
## fabricated actor/consent/XP/result, or production run.
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Guild=preload("res://scripts/guilds.gd")
const Experience=preload("res://scripts/tactics_experience.gd")
const Role=preload("res://scripts/guild_tactics.gd")
const Combat=preload("res://scripts/combat.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Edge=preload("res://tests/stage2_a5_cross_domain_qa.gd")
const KNOWN_FIRST_JOB="activity_job:12"
const KNOWN_FIRST_SEAL="a3a032aa34a311ac63bd2f634f60e66ef5475188218293761b6d83b03d726f30"
var game:Node
var failures:int=0
var checks:int=0
var positive_npc_count:int=0
var positive_human_count:int=0
var pair_complete:bool=false
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL "+msg)
func stop()->void:
	game.save_enabled=false
	print("A5 STAGE2 PENDING PAIR QA checks=",checks," failures=",failures," two_positive_pending_complete=",pair_complete," final_success=",pair_complete and failures==0)
	quit(0 if pair_complete and failures==0 else 1)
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
func finish_and_reload(job_id:String,issuer_id:String,positive:bool=false)->bool:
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
	if not advance(int(resolved["end_ms"])):return false
	check(Scheduler.job(game,job_id).is_empty(),"canonical settlement releases once")
	var actor:Dictionary=game.get_actor(issuer_id)
	var portfolio:Dictionary=Experience.view(actor)
	var delta:int=int(portfolio["xp"])-int(before["xp"])
	check(delta==expected and delta>=0 and delta<=18,"actual qualification equals settled XP for "+issuer_id)
	if positive:check(delta>0 and delta<=18,"actual positive commander XP for "+issuer_id)
	if delta>0:
		if issuer_id=="player":positive_human_count+=1
		else:positive_npc_count+=1
	check(Experience.valid_state(actor) and Experience.valid_receipt_links([game.player]+game.npcs,game.activity_data),"canonical portfolio custody")
	if delta>0:
		var row:Dictionary=portfolio["recent"].back()
		check(row["id"]==job_id and row["issuer_id"]==issuer_id and row["result_digest"]==resolved["digest"] and row["seal"]==pending["context"]["tactic_plan"]["seal"],"actual durable issuer receipt links exact job/engine digest")
		var guild:Dictionary=Guild.guild_of(game,actor)
		var key:String="last_raid" if pending["kind"]=="guild_raid" else ("last_mass_war" if pending["kind"]=="guild_mass_war" else "last_war")
		check(guild.get(key,{}).get("tactics_receipt",{})==row,"visible guild portfolio receipt matches actor")
	var g:Dictionary=Guild.guild_of(game,actor)
	var record_key:String="last_raid" if pending["kind"]=="guild_raid" else ("last_mass_war" if pending["kind"]=="guild_mass_war" else "last_war")
	var summary:Dictionary=g.get(record_key,{}).get("tactic_command",{})
	check(summary.get("issuer_id")==issuer_id and summary.get("result_digest")==resolved["digest"] and summary.get("xp")==delta and summary.get("diagnostic")==diagnostic,"actual positive or zero-XP summary exactly matches engine evidence")
	if not reload():return false
	check(Experience.view(game.get_actor(issuer_id))==portfolio and Scheduler.job(game,job_id).is_empty(),"durable experience exact after reload")
	var saved_guild:Dictionary=Guild.guild_of(game,game.get_actor(issuer_id))
	check(saved_guild.get(record_key,{}).get("tactic_command")==summary,"actual role summary survives durable save even at zero XP")
	check(not Scheduler.complete(game,job_id,func(_packet):return {"ok":false}).get("ok",false),"cannot replay completed job")
	check(Experience.view(game.get_actor(issuer_id))==portfolio,"no replay XP credit")
	print("Durable issuer ",issuer_id," delta=",delta," events=",resolved["result"].get("tactic_events",[]).size()," receipt=",job_id)
	return true
func _require(ok:bool,msg:String)->bool:
	check(ok,msg);return ok

func _declare_second_war(human_gid:String,excluded:Array)->Dictionary:
	# Pure deterministic declaration BEFORE the original fixture's first
	# combat/XP outcome. Real pre-existing open NPC founder guilds (one
	# member each), real unused willing recruits, no declared outcome/seed draw.
	var before:String=Worker.digest(game._capture_save_state(0.0))
	var guild_ids:Array=[]
	for g in game.guilds:
		var gid:String=str(g["id"]);var leader:Dictionary=game.get_actor(str(g["leader_id"]))
		if gid==human_gid or g["members"].size()!=1 or not bool(g.get("open",false)) or int(g.get("recruit_target",0))<3 or Guild.capacity(g)<3 or int(g.get("min_level",1))>10 or leader.is_empty() or leader["id"] in excluded or leader["id"]=="player" or Guild.guild_of(game,leader)!=g or Scheduler.is_busy(game,str(leader["id"])):continue
		if not str(g.get("pending_war", "")).is_empty() or not str(g.get("pending_raid", "")).is_empty() or not str(g.get("pending_activity", "")).is_empty() or not str(g.get("pending_action", "")).is_empty() or not Role.status(game,g)["offer"].is_empty() or not Role.active(game,g).is_empty():continue
		guild_ids.append(gid)
	guild_ids.sort()
	var available:Array=[]
	for a in game.npcs:
		if a["id"] in excluded or not str(a.get("guild_id", "")).is_empty() or Scheduler.is_busy(game,str(a["id"])) or not willing(a):continue
		available.append(a)
	available.sort_custom(func(a,b):
		var x:float=float(Combat.tactical_profile(a)["skill"]);var y:float=float(Combat.tactical_profile(b)["skill"])
		return x>y if x!=y else str(a["id"])<str(b["id"]))
	if not _require(guild_ids.size()>=2 and available.size()>=4 and Worker.digest(game._capture_save_state(0.0))==before,"read-only fixed second war declaration before any combat, two actual open original guilds and four actual unused willing recruits"):return {}
	# Fixed lexicographic guild order; complementary highest/lower actual
	# profiles balance both independent rosters. No later reselection.
	var left:Dictionary=Guild.get_guild(game,str(guild_ids[0]));var right:Dictionary=Guild.get_guild(game,str(guild_ids[1]))
	var declared:Dictionary={"left_guild":left["id"],"right_guild":right["id"],"left_leader":left["leader_id"],"right_leader":right["leader_id"],"left_recruits":[available[0]["id"],available[-1]["id"]],"right_recruits":[available[1]["id"],available[-2]["id"]]}
	print("A5 PREDECLARED SECOND WAR digest=",Worker.digest(declared)," rule=two sorted actual open founder guilds; fixed top/lower willing unused recruits, no seed draw")
	return declared

func _book_second_before_first_end(declared:Dictionary,first:Dictionary)->String:
	var first_id:String=first["id"];var now:int=Scheduler.now_ms(game)
	var join_ms:int=Scheduler.noncombat_duration_ms("guild_apply",1)
	if not _require(join_ms==1000 and int(first["end_ms"])>now+2*join_ms,"known first actual timed duration has room for exactly two real concurrent join waves, otherwise blocked"):return ""
	var left:Dictionary=Guild.get_guild(game,declared["left_guild"]);var right:Dictionary=Guild.get_guild(game,declared["right_guild"])
	if not _require(not left.is_empty() and not right.is_empty() and left["members"]==[declared["left_leader"]] and right["members"]==[declared["right_leader"]] and bool(left.get("open",false)) and bool(right.get("open",false)) and left.get("leader_id")==declared["left_leader"] and right.get("leader_id")==declared["right_leader"],"same predeclared actual open generated leaders/rosters, no substitute"):return ""
	var all_ids:Array=[declared["left_leader"],declared["right_leader"]]+declared["left_recruits"]+declared["right_recruits"]
	for aid in all_ids:
		if not _require(not aid in first["real_ids"] and aid!="player" and not Scheduler.is_busy(game,str(aid)) and not game.get_actor(str(aid)).is_empty(),"declared actual second-war actor independent, available, not first raid or player"):return ""
	for aid in declared["left_recruits"]+declared["right_recruits"]:
		if not _require(str(game.get_actor(str(aid)).get("guild_id", "")).is_empty(),"declared recruit still guildless; no membership overwrite"):return ""
	# Same explicit synthetic level/equipment/readiness normalization as the
	# owner fixture, applied only to these disjoint actual NPCs. Do not edit
	# their profiles, willingness, tactical quality, treasury, guild level,
	# cooldown, RNG or original first actors. Ordinary war needs guild level1.
	ready(declared["left_leader"],"warrior","front");ready(declared["right_leader"],"warrior","front")
	ready(declared["left_recruits"][0],"mage","back");ready(declared["left_recruits"][1],"berserker","auto")
	ready(declared["right_recruits"][0],"mage","back");ready(declared["right_recruits"][1],"archer","auto")
	for i in 2:
		var a:Dictionary=Guild.apply(game,game.get_actor(str(declared["left_recruits"][i])),declared["left_guild"])
		if not _require(a.get("ok",false) and a.has("job_id"),"actual scheduled left open-guild join, wave "+str(i+1)):return ""
		var b:Dictionary=Guild.apply(game,game.get_actor(str(declared["right_recruits"][i])),declared["right_guild"])
		if not _require(b.get("ok",false) and b.has("job_id"),"actual independent scheduled right open-guild join, wave "+str(i+1)):return ""
		var end_a:int=int(Scheduler.job(game,a["job_id"]).get("end_ms",-1));var end_b:int=int(Scheduler.job(game,b["job_id"]).get("end_ms",-1))
		if not _require(end_a==end_b and end_a==Scheduler.now_ms(game)+join_ms and end_a<int(first["end_ms"]),"two real independent joins share exact lawful one-second boundary before first settlement"):return ""
		if not advance(end_a):return ""
		if not _require(Scheduler.job(game,first_id)==first and Scheduler.job(game,a["job_id"]).is_empty() and Scheduler.job(game,b["job_id"]).is_empty() and game.get_actor(str(declared["left_recruits"][i])).get("guild_id")==declared["left_guild"] and game.get_actor(str(declared["right_recruits"][i])).get("guild_id")==declared["right_guild"],"actual membership jobs settled at real boundaries; first timed raid exact and still uncredited"):return ""
	if not _require(left["members"]==[declared["left_leader"]]+declared["left_recruits"] and right["members"]==[declared["right_leader"]]+declared["right_recruits"] and float(left.get("next_war_at",INF))<=float(game.time_min) and float(right.get("next_war_at",INF))<=float(game.time_min),"actual 3+3 distinct guild rosters and observed war cooldown; no rewrites"):return ""
	var leader:Dictionary=game.get_actor(str(declared["left_leader"]))
	if not _require(Guild.actor_action(game,leader) and not Role.status(game,left)["offer"].is_empty(),"actual autonomous leader offers role through its own policy"):return ""
	var offered:String=str(Role.status(game,left)["offer"].get("npc_id",""))
	if not _require(offered in declared["left_recruits"] and Guild.actor_action(game,game.get_actor(offered)) and Role.active(game,left).get("npc_id")==offered,"real offered member autonomously accepts current membership authority"):return ""
	if not _require(Scheduler.job(game,first_id)==first and game.activity_data["jobs"].size()==1,"autonomous role action introduced no unrelated reservation, first raid immutable"):return ""
	# Fixed ordinary 3v3 calendar fixture: actual decision/seal/ready/consent
	# and reserve path same as owner NPC raid proof; no target/seed switch.
	left["activity_plan"]=Guild._plan_row(game,left,leader,"war",float(game.time_min),[leader,game.get_actor(offered)],3,3,1,15,-1,str(right["id"]))
	if not _require(Guild._execute_plan(game,left,leader),"actual second NPC guild executes predeclared ordinary war calendar"):return ""
	var second_id:String=str(left.get("pending_activity",""));var frozen:Dictionary=Scheduler.job(game,second_id)
	if not _require(not second_id.is_empty() and second_id!=first_id and not frozen.is_empty(),"actual second canonical reservation exists, no ordinary fallback claim"):return ""
	var ctx:Dictionary=frozen["context"];var plan:Dictionary=ctx.get("tactic_plan",{})
	var expected_left:Array=[declared["left_leader"]]+declared["left_recruits"];var expected_right:Array=[declared["right_leader"]]+declared["right_recruits"]
	if not _require(frozen["kind"]=="guild_war" and not bool(frozen["manual"]) and not bool(frozen["legacy"]) and not "player" in frozen["real_ids"] and not Experience.has_tournament_metadata(ctx) and ctx.get("guild_id")==declared["left_guild"] and ctx.get("enemy_guild_id")==declared["right_guild"] and ctx["left_ids"].size()==3 and ctx["right_ids"].size()==3 and ctx["left_ids"].all(func(aid):return aid in expected_left) and ctx["right_ids"].all(func(aid):return aid in expected_right) and plan.get("issuer_id")==offered and plan.get("mode")=="npc" and plan.get("authorization",{}).get("source")=="npc_leader","actual exact 3v3 distinct NPC-only rosters, ordinary sealed command/real issuer (no extrapolation)"):return ""
	if not _require(Scheduler.now_ms(game)<int(first["end_ms"]) and Scheduler.job(game,first_id)==first,"both disjoint reservations coexist before first completion"):return ""
	if not advance(Scheduler.now_ms(game)):return ""
	if not _require(Scheduler.job(game,second_id).get("status")=="timed" and Scheduler.job(game,first_id)==first and game.activity_data["jobs"].size()==2,"both actual immutable timed jobs coexist, no early settlement or fabricated receipt"):return ""
	return second_id

func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	game.save_path="user://stage2_a5_pending_pair_%d.save"%OS.get_process_id()
	if not Edge._private_fixture(game) or not game.player.is_empty() or not game.npcs.is_empty() or FileAccess.file_exists(game._save_absolute()):
		print("A5 STAGE2 PENDING PAIR BLOCKED: fresh isolated synthetic fixture and explicit clearance required");quit(2);return
	check(game.create_character("QA command",0,"warrior","QA","f2p",5193781).get("ok",false),"1000 NPC world")
	if game.player.is_empty():stop();return
	check(game.npcs.size()==1000,"real full actor population")
	game.player["gold"]=500;ready("player","warrior","front")
	game.save_enabled=true
	if not action(game.guild_create("QA durable command",true)):stop();return
	var human_gid:String=str(game.player["guild_id"])
	var pool:Array=eligible_pool()
	check(pool.size()>=9,"real guildless willing diverse candidates")
	if pool.size()<9:stop();return
	var human_commander:String=pool[0]
	var human_members:Array=[human_commander,pool[-1],pool[-2],pool[-3]]
	var chief_id:String=pool[-4];var npc_candidates:Array=[str(pool[1]),str(pool[-5]),str(pool[-6]),str(pool[-7])]
	# Predeclare the independent second war before any combat/XP outcome of
	# the original fixture. Exact first booking prefix remains unchanged.
	var second_declared:Dictionary=_declare_second_war(human_gid,human_members+npc_candidates+[chief_id,"player"])
	if second_declared.is_empty():stop();return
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
	rival["next_raid_at"]=game.time_min;rival["level"]=maxi(2,int(rival["level"]))
	set_rosters(human_members,chief_id,npc_candidates,false,npc_commander)
	# Real stronger raid from the existing catalog. Five real fighters, not
	# a weak low-HP opponent or changed XP threshold.
	rival["activity_plan"]=Guild._plan_row(game,rival,chief,"raid",game.time_min,[chief,game.get_actor(npc_commander)],3,5,8,20,1)
	check(Guild._execute_plan(game,rival,chief),"NPC leader executes real calendar raid")
	var npc_job:String=str(rival.get("pending_activity",""))
	var npc_frozen:Dictionary=Scheduler.job(game,npc_job)
	check(npc_frozen.get("context",{}).get("tactic_plan",{}).get("authorization",{}).get("source")=="npc_leader","exact autonomous booked authority")
	if npc_job.is_empty() or npc_frozen.is_empty():stop();return
	# Do not settle the historical first NPC-only job yet. Its genuine immutable
	# combat is computed once; second roster was already predeclared above.
	if not _require(npc_job==KNOWN_FIRST_JOB and npc_frozen["context"].get("tactic_plan",{}).get("seal")==KNOWN_FIRST_SEAL,"historical autonomous raid exact previously observed reservation ID/seal; otherwise blocked"):stop();return
	if not advance(Scheduler.now_ms(game)):stop();return
	var first_timed:Dictionary=Scheduler.job(game,npc_job).duplicate(true)
	if not _require(first_timed.get("status")=="timed" and game.activity_data["jobs"].size()==1 and npc_frozen["context"]==first_timed["context"] and npc_frozen["combat_seed"]==first_timed["combat_seed"] and npc_frozen["reward_seed"]==first_timed["reward_seed"],"first exact immutable NPC-only job computed once, not settled"):stop();return
	var first_plan:Dictionary=first_timed["context"]["tactic_plan"]
	var first_diag:Dictionary=Experience.diagnostics(first_plan,first_timed["result"])
	var first_xp:Dictionary=Experience.qualified(first_plan,first_timed["result"])
	print("A5 FIRST ACTUAL CANDIDATE ",JSON.stringify({"job":npc_job,"duration_ms":first_timed["duration_ms"],"end_ms":first_timed["end_ms"],"result_digest":first_timed["digest"],"seal":first_plan["seal"],"diagnostic":first_diag,"qualified_xp":int(first_xp.get("xp",0))}))
	if not _require(int(first_xp.get("xp",0))==1 and first_diag.get("executed_count")==27 and first_diag.get("eligible_count")==1 and not "player" in first_timed["real_ids"],"historical known +1 NPC-only raw qualification reproduced on current exact source; never force outcome"):stop();return
	var second_job:String=_book_second_before_first_end(second_declared,first_timed)
	if second_job.is_empty():stop();return
	var second_timed:Dictionary=Scheduler.job(game,second_job).duplicate(true)
	var second_plan:Dictionary=second_timed["context"]["tactic_plan"]
	var second_diag:Dictionary=Experience.diagnostics(second_plan,second_timed["result"])
	var second_xp:Dictionary=Experience.qualified(second_plan,second_timed["result"])
	print("A5 SECOND ACTUAL CANDIDATE ",JSON.stringify({"job":second_job,"duration_ms":second_timed["duration_ms"],"end_ms":second_timed["end_ms"],"result_digest":second_timed["digest"],"seal":second_plan["seal"],"diagnostic":second_diag,"qualified_xp":int(second_xp.get("xp",0))}))
	if not _require(int(second_xp.get("xp",0))>0 and int(first_timed["end_ms"])!=int(second_timed["end_ms"]),"second predeclared NPC-only war genuinely positive and distinct end; zero/tie unavailable, no retry"):
		# Preserve actual timed jobs on the private QA slot only, with NO
		# positive settlement, fabricated points or failed-test repair.
		check(game.save_game(),"explicit private incomplete candidate checkpoint; no settlement")
		stop();return
	var earlier:String=npc_job if int(first_timed["end_ms"])<int(second_timed["end_ms"]) else second_job
	var later:String=second_job if earlier==npc_job else npc_job
	pair_complete=Edge.pending_two_positive(game,earlier,later,check)
	stop()
