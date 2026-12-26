extends SceneTree
## Narrow deterministic real-engine and canonical settlement fixture.
## Reconstructed after cloud scratch loss. Exact current fixture must be run.
const Combat=preload("res://scripts/combat.gd")
const Guild=preload("res://scripts/guilds.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Tactics=preload("res://scripts/tactics_experience.gd")
const Roles=preload("res://scripts/guild_tactics.gd")
const GameScript=preload("res://scripts/game.gd")
const GuildUI=preload("res://scripts/ui_guild.gd")
const ProfileUI=preload("res://scripts/ui_profile.gd")
const HeroUI=preload("res://scripts/ui_workshop.gd")
var failures:int=0
var checks:int=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,message:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL "+message)
func rng(seed_value:int)->RandomNumberGenerator:
	var r:=RandomNumberGenerator.new();r.seed=seed_value;return r
func actor(id:String,cls:String)->Dictionary:
	return {"id":id,"nick":id,"class_id":cls,"level":10,"equipment":{},"online":true,"profile":{"sociability":0.9,"builds":0.9},"identity":{"ambition":0.9}}
func _run()->void:
	var left:Array=[actor("player","warrior"),actor("npc_cmd","mage"),actor("npc_mate","archer")]
	var right:Array=[actor("foe_1","warrior"),actor("foe_2","mage"),actor("foe_3","assassin")]
	var context:Dictionary={"kind":"guild_war","nonce":"g:guild_war:1","guild_id":"g","actor_id":"player","enemy_guild_id":"enemy","left_ids":["player","npc_cmd","npc_mate"],"right_ids":["foe_1","foe_2","foe_3"],"reserved_energy":15}
	var auth:Dictionary={"source":"player_confirmation","guild_id":"g","authorized_by":"player","appointment":{"npc_id":"npc_cmd","leader_id":"player","revision":1,"joined_at":0.0,"time":0.0,"accepted_at":0.0}}
	var plan:Dictionary=Tactics.seal(context,left,right,false,"npc_cmd","npc",1,{"player":true,"npc_cmd":true,"npc_mate":false},Combat.tactical_profile(left[1]),auth)
	check(Tactics.valid_bound(plan,context,left,right,false),"exact sealed prepared plan")
	var changed:Dictionary=context.duplicate(true);changed["enemy_guild_id"]="other"
	check(not Tactics.valid_bound(plan,changed,left,right,false),"changed target rejected")
	changed=context.duplicate(true);changed["nonce"]="g:guild_war:2"
	check(not Tactics.valid_bound(plan,changed,left,right,false),"same-target prior encounter cannot reuse consent")
	var arithmetic_fixture:Array=[{"round":1,"xp":3},{"round":2,"xp":2}]
	check(Tactics.trim_awards(arithmetic_fixture,1)==[{"round":1,"xp":1}] and arithmetic_fixture[0]["xp"]==3,"cap trimming exact without modifying fixture or assigning experience")
	var altered:Dictionary=plan.duplicate(true);altered["consents"]["npc_mate"]=true
	check(not Tactics.valid(altered,left,right),"consent mutation rejected")
	var one_consent:Dictionary=Tactics.seal(context,left,right,true,"npc_cmd","npc",1,{"player":false,"npc_cmd":true,"npc_mate":false},Combat.tactical_profile(left[1]),auth)
	check(not Tactics.valid(one_consent,left,right),"immutable plan requires at least two consents")
	var fake_profile:Dictionary=Combat.tactical_profile(left[1]);fake_profile["skill"]=1.0-float(fake_profile["skill"])
	var fake_plan:Dictionary=Tactics.seal(context,left,right,false,"npc_cmd","npc",1,{"player":true,"npc_cmd":true,"npc_mate":false},fake_profile,auth)
	check(not Tactics.valid(fake_plan,left,right),"self-sealing arbitrary commander skill rejected")
	var no_plan:Dictionary=Combat.battle_result(Combat.begin_battle(left,right,rng(312),[],false))
	var cmd:Dictionary=Combat.battle_result(Combat.begin_battle(left,right,rng(312),[],false,"normal",[],plan))
	check(cmd.get("ok",false) and cmd.get("tactic_seal","")==plan["seal"] and not cmd["tactic_events"].is_empty(),"real NPC issuer events")
	check(no_plan.get("tactic_events",[]).is_empty(),"ordinary auto no command events")
	check(cmd.get("initial_units")==no_plan.get("initial_units"),"no numerical combat stat/initiative boost")
	check(Tactics.valid_evidence(plan,cmd["tactic_events"]),"recorded real command provenance validates")
	for event in cmd["tactic_events"]:
		check(event["issuer_id"]=="npc_cmd" and event["source"]=="npc" and event["fighter"]!="npc_mate","NPC attribution and dissent exclusion")
	var manual_plan:Dictionary=Tactics.seal(context,left,right,true,"player","human",0,{"player":true},{})
	var session:Dictionary=Combat.begin_battle(left,right,rng(456),["player"],false,"normal",[],manual_plan)
	var choice:Dictionary=Combat.battle_choice(session)
	check(choice.get("waiting",false),"actual pending manual turn")
	if choice.get("waiting",false):
		var invalid:Dictionary=session.duplicate(true)
		check(not Combat.battle_step(session,-1,"basic").get("ok",false) and session==invalid,"invalid click byte-exact")
		check(Combat.battle_step(session,choice["recommended_target"],choice["recommended_skill"]).get("ok",false),"explicit choice matching normal auto")
		check(session["tactic_events"].size()==1 and session["tactic_events"][0]["issuer_id"]=="player","matching human choice provenance")
		var n:int=session["tactic_events"].size()
		var result:Dictionary=Combat.battle_auto(session,"timeout")
		check(result.get("tactic_ended_by")=="timeout" and result["tactic_events"].size()==n,"timeout is not attributed as human or NPC")
		check(Tactics.qualified(manual_plan,result).is_empty(),"matching auto no XP")
		var diagnostics:Dictionary=Tactics.diagnostics(manual_plan,result)
		check(diagnostics["executed_count"]==n and diagnostics["eligible_count"]==0 and diagnostics["ended_by"]=="timeout","actual zero-XP diagnostic retains human/timeout provenance")
	check(Tactics.threshold(1)==0 and Tactics.threshold(2)==20 and Tactics.threshold(3)==57,"moderate progression curve")
	var g:Node=GameScript.new();g.save_enabled=false;g.activity_worker_count=1;g.rng.seed=1234
	g.clock_origin_min=1080.0;g.time_min=100.0
	g.player=g.make_actor("QA leader","warrior",0,"f2p","player")
	for i in 5:g.npcs.append(g.make_actor("QA member %d"%i,["mage","archer","warrior","mage","assassin"][i],i%5,"f2p","npc_%d"%i))
	g._rebuild_actor_index()
	for a in [g.player]+g.npcs:
		a["online"]=true;a["level"]=10;a["energy"]=100.0;a["energy_time"]=g.time_min;a["schedule"]={"windows":[{"start":0.0,"duration":1440.0}],"week_mask":127};a["break_until"]=0.0;a["profile"]={"sociability":0.9,"builds":0.9};a["identity"]={"ambition":0.9}
	g.player["gold"]=500
	var guild:Dictionary=Guild._new_guild(g,g.player,"QA command",true);g.guilds.append(guild)
	for i in 2:Guild._membership(g.npcs[i],guild["id"],"member",g.time_min);guild["members"].append(g.npcs[i]["id"])
	guild["next_raid_at"]=g.time_min
	var npc:Dictionary=g.npcs[0]
	check(not Guild.tactics_offer(g,g.npcs[1],npc["id"]).get("ok",false),"nonleader may not offer title")
	check(Guild.tactics_offer(g,g.player,npc["id"]).get("ok",false),"canonical leader offer")
	check(Roles.active(g,guild).is_empty(),"offer is not appointment")
	check(not Guild.tactics_respond(g,g.npcs[1],true).get("ok",false),"different NPC cannot accept")
	check(Guild.tactics_respond(g,npc,false).get("ok",false) and Roles.active(g,guild).is_empty(),"explicit decline")
	check(Guild.tactics_offer(g,g.player,npc["id"]).get("ok",false) and Guild.tactics_respond(g,npc,true).get("ok",false),"explicit acceptance")
	check(Guild.rank_rights(npc["guild_rank"])["can_schedule"]==false and Guild.rank_rights(npc["guild_rank"])["can_treasury"]==false,"command title not rank authority")
	var members:Array=[npc["id"],g.npcs[1]["id"]]
	var params:Dictionary={"raid_id":0,"member_ids":members,"attend_human":true}
	var preview:Dictionary=Guild.tactics_preview(g,g.player,"guild_raid",params,false)
	check(preview.get("ok",false),"actual raid command preview "+str(preview.get("error","")))
	if preview.get("ok",false):
		# Deliberately injected clock failure in test fixture. Real otherwise
		# valid Game role endpoints must reject without changing authority,
		# consent, energy or any canonical reservation.
		var role_before:Dictionary=guild.duplicate(true);var jobs_before:Dictionary=g.activity_data.duplicate(true)
		var hero_before:Dictionary=g.player.duplicate(true)
		g._activity_clock_error="QA forced clock failure"
		check(not g.guild_tactics_offer(str(g.npcs[1]["id"])).get("ok",false),"clock error blocks valid new role offer")
		check(not g.guild_tactics_revoke().get("ok",false),"clock error blocks valid role revoke")
		check(not g.guild_tactics_preview("guild_raid",0,members,false).get("ok",false),"clock error blocks valid plan preview")
		check(not g.guild_tactics_book("guild_raid",0,members,false,preview["plan"]["seal"]).get("ok",false),"clock error blocks valid quote booking")
		check(guild==role_before and g.activity_data==jobs_before and g.player==hero_before,"clock-error role endpoints exact no mutation")
		g._activity_clock_error=""
		params["tactic_seal"]=preview["plan"]["seal"]
		var job:Dictionary=Guild.start_scheduled(g,g.player,"guild_raid",params,false)
		check(job.get("ok",false),"canonical reservation "+str(job.get("error","")))
		if job.get("ok",false):
			var id:String=job["job_id"];var frozen:Dictionary=Scheduler.job(g,id).duplicate(true)
			check(frozen["context"].get("tactic_plan")==preview["plan"],"exact booked plan")
			var actors_by_id:Dictionary={};var actor_ids:Dictionary={}
			for a in [g.player]+g.npcs:actors_by_id[a["id"]]=a;actor_ids[a["id"]]=true
			check(Roles.valid_state(guild,actors_by_id),"actual appointment membership validates")
			var stale:Dictionary=guild.duplicate(true);stale["tactics_appointment"]["active"]["joined_at"]+=1.0
			check(not Roles.valid_state(stale,actors_by_id),"wrong actual member tenure rejected")
			stale=guild.duplicate(true);stale["tactics_appointment"].erase("active")
			var guild_map:Dictionary={};guild_map[guild["id"]]=guild
			check(Guild._valid_combat_context(guild_map,frozen["context"],actor_ids,frozen,false),"actual loaded booked authority")
			guild_map[guild["id"]]=stale
			check(not Guild._valid_combat_context(guild_map,frozen["context"],actor_ids,frozen,false),"same appointment revision without active snapshot rejected")
			check(Guild.tactics_revoke(g,g.player).get("ok",false) and Scheduler.job(g,id)==frozen,"revoke only future, booked plan immutable")
			var resolved:Dictionary=Scheduler.resolve_batch(g,[id],1)
			check(resolved.get("ok",false),"actual detached combat worker "+str(resolved.get("error","")))
			if resolved.get("ok",false):
				var booked:Dictionary=Scheduler.job(g,id)
				check(booked["result"].get("tactic_seal")==preview["plan"]["seal"],"actual engine sealed result")
				check(Tactics.view(npc)["xp"]==0,"no XP before settlement")
				g.time_min=Scheduler.to_minutes(int(booked["end_ms"]))
				var finished:Dictionary=Scheduler.complete(g,id,func(packet):return Guild.settle_scheduled(g,packet))
				check(finished.get("ok",false),"canonical receipt settlement "+str(finished.get("error","")))
				check(not Scheduler.complete(g,id,func(packet):return Guild.settle_scheduled(g,packet)).get("ok",false),"cannot settle same job twice")
				check(Tactics.valid_state(npc) and Roles.valid_state(guild),"persistable tactics state")
				check(Tactics.view(npc)["xp"]>0 and Tactics.view(npc)["xp"]<=18,"positive actual canonical NPC XP")
				check(Tactics.valid_receipt_links([g.player]+g.npcs,g.activity_data),"portfolio links canonical receipt")
				var summary:Dictionary=finished.get("outcome",{}).get("tactic_command",{})
				check(summary.get("issuer_id")==npc["id"] and summary.get("result_digest")==booked["digest"] and summary.get("executed_count")==booked["result"]["tactic_events"].size(),"actual durable issuer summary")
				var corrupted_actors:Array=[g.player.duplicate(true)]
				for a in g.npcs:corrupted_actors.append(a.duplicate(true))
				for a in corrupted_actors:
					if a["id"]==npc["id"]:a.erase("tactics_experience")
				check(not Tactics.valid_receipt_links(corrupted_actors,g.activity_data),"positive canonical receipt cannot lose portfolio holder")
				for a in corrupted_actors:
					if a["id"]==npc["id"]:a["tactics_experience"]=npc["tactics_experience"].duplicate(true);a["tactics_experience"]["receipts"][0]["target_key"]="guild_raid:999"
				check(not Tactics.valid_receipt_links(corrupted_actors,g.activity_data),"same-kind wrong target receipt rejected")
				var inflated:Dictionary=npc.duplicate(true);inflated["tactics_experience"]["battles"]+=1
				check(not Tactics.valid_state(inflated),"impossible historical XP/battle arithmetic rejected")
				# Intentionally malformed serialization (not an awarded fixture):
				# 81 battles cannot produce 20k XP even with an evicted row.
				var fake_rows:Array=[]
				for i in 80:
					var row:Dictionary=npc["tactics_experience"]["receipts"][0].duplicate(true)
					row["id"]="bad-fixture:%d"%i;row["time"]=float(i)
					fake_rows.append(row)
				inflated["tactics_experience"]={"battles":81,"xp":20000,"receipts":fake_rows}
				check(not Tactics.valid_state(inflated),"evicted receipt arithmetic bounds historical XP")
				var corrupt:Dictionary=npc.duplicate(true);corrupt["tactics_experience"]["receipts"][0]["result_digest"]="x".repeat(64)
				check(not Tactics.valid_receipt_links([corrupt],g.activity_data),"corrupt recent receipt rejected")
				var saved:Dictionary=bytes_to_var(var_to_bytes(npc))
				check(saved["tactics_experience"]==npc["tactics_experience"] and Tactics.valid_state(saved),"serialized portfolio round-trip")
				var before_xp:int=Tactics.view(npc)["xp"]
				check(Tactics.award(npc,preview["plan"],booked["result"],id,"guild_raid:0",g.time_min).is_empty() and Tactics.view(npc)["xp"]==before_xp,"duplicate XP blocked")
				check(Tactics.award(npc,preview["plan"],booked["result"],"another-receipt","guild_raid:0",g.time_min+10).is_empty() and Tactics.view(npc)["xp"]==before_xp,"repeat farm blocked")
	# Comparable isolated fixture (not production actors or saves). The earlier
	# unequal-geared manual fixture had zero XP and must not be called a pass.
	g.time_min+=200.0
	for a in [g.player]+g.npcs:
		a["energy"]=100.0;a["energy_time"]=g.time_min;a["online"]=true;a["equipment"]={};a["level"]=10
	# Explicit comparable class/formation fixture, not a boosted combat stat:
	# the mage may legally select any living enemy even at first basic action,
	# protected by actual frontline and middle allies. Warrior-only two forced
	# basic turns in the previous fixture correctly brought zero XP.
	g.player["class_id"]="mage";g.player["combat_formation"]="back"
	g.npcs[0]["class_id"]="warrior";g.npcs[0]["combat_formation"]="front"
	g.npcs[1]["class_id"]="berserker";g.npcs[1]["combat_formation"]="auto"
	for a in [g.player]+g.npcs:a.erase("base_stats")
	var chief:Dictionary=g.npcs[2];chief["gold"]=500
	var rival:Dictionary=Guild._new_guild(g,chief,"QA rival",true);g.guilds.append(rival)
	for i in [3,4]:Guild._membership(g.npcs[i],rival["id"],"member",g.time_min);rival["members"].append(g.npcs[i]["id"])
	guild["next_war_at"]=g.time_min;rival["next_war_at"]=g.time_min
	var war:Dictionary=Guild.start_scheduled(g,g.player,"guild_war",{"target_guild_id":rival["id"],"member_ids":members},true)
	check(war.get("ok",false),"actual human manual booking "+str(war.get("error","")))
	if war.get("ok",false):
		var id:String=war["job_id"]
		check(Scheduler.resolve_batch(g,[id],1).get("ok",false),"manual worker")
		var actions:int=0;var actual_alternatives:int=0
		while Scheduler.job(g,id).get("status")=="manual_turn" and actions<100:
			var j:Dictionary=Scheduler.job(g,id);g.time_min=Scheduler.to_minutes(int(j["due_ms"]))
			check(Scheduler.activate_manual_turn(g,id).get("ok",false),"true manual boundary")
			var c:Dictionary=Scheduler.manual_choice(g,id)
			var skill:String=c["recommended_skill"];var target:int=c["recommended_target"]
			for sk in c["skills"]:
				for t in sk["target_indices"]:
					if str(sk["id"])!=c["recommended_skill"] or int(t)!=c["recommended_target"]:
						skill=str(sk["id"]);target=int(t);break
				if skill!=c["recommended_skill"] or target!=c["recommended_target"]:break
			if skill!=c["recommended_skill"] or target!=c["recommended_target"]:actual_alternatives+=1
			check(Scheduler.manual_step(g,id,target,skill).get("ok",false),"actual explicit legal selection")
			actions+=1
		var booked:Dictionary=Scheduler.job(g,id)
		check(actual_alternatives>0,"actual legal alternative exposed and explicitly selected")
		check(booked.get("status")=="timed" and booked.get("result",{}).get("tactic_events",[]).size()>0,"human execution evidence")
		if booked.get("status")=="timed":
			g.time_min=Scheduler.to_minutes(int(booked["end_ms"]))
			var result:Dictionary=Scheduler.complete(g,id,func(packet):return Guild.settle_scheduled(g,packet))
			check(result.get("ok",false),"real manual canonical settlement")
			check(Tactics.view(g.player)["xp"]>0 and Tactics.view(g.player)["xp"]<=18,"positive human earned XP")
			print("canonical human XP=",Tactics.view(g.player)["xp"]," events=",booked["result"]["tactic_events"])
	# NPC-led guild autonomously offers role and books existing calendar.
	g.time_min+=200.0
	for a in [g.player]+g.npcs:
		a["online"]=true;a["energy"]=100.0;a["energy_time"]=g.time_min
	check(Guild.actor_action(g,chief) and not Roles.status(g,rival)["offer"].is_empty(),"autonomous actual NPC leader offer")
	var offer:Dictionary=Roles.status(g,rival)["offer"]
	if not offer.is_empty():
		var second:Dictionary=g.get_actor(str(offer["npc_id"]))
		check(Guild.actor_action(g,second) and Roles.active(g,rival).get("npc_id")==second["id"],"NPC recipient accepts during actual decision opportunity")
		rival["next_raid_at"]=g.time_min
		rival["activity_plan"]=Guild._plan_row(g,rival,chief,"raid",g.time_min,[chief,second],3,3,2,20,0)
		check(Guild._execute_plan(g,rival,chief),"real NPC calendar activity path")
		var id:String=str(rival.get("pending_activity",""))
		var j:Dictionary=Scheduler.job(g,id)
		check(j.get("context",{}).get("tactic_plan",{}).get("authorization",{}).get("source")=="npc_leader","exact NPC-led booking authority")
		if not id.is_empty() and not j.is_empty():
			check(Scheduler.resolve_batch(g,[id],1).get("ok",false),"NPC-led actual worker")
			j=Scheduler.job(g,id)
			check(not j.get("result",{}).get("tactic_events",[]).is_empty(),"NPC-led actual provenance")
			g.time_min=Scheduler.to_minutes(int(j["end_ms"]))
			check(Scheduler.complete(g,id,func(packet):return Guild.settle_scheduled(g,packet)).get("ok",false),"NPC-led canonical settlement")
			print("NPC-led commander XP=",Tactics.view(second)["xp"])
	# Real canonical timeout — no explicit orders, no XP, yet durable
	# issuer/auto reason summary must remain attached to the scheduler receipt.
	g.time_min+=200.0
	for a in [g.player]+g.npcs:
		a["online"]=true;a["energy"]=100.0;a["energy_time"]=g.time_min
	guild["next_war_at"]=g.time_min;rival["next_war_at"]=g.time_min
	var timeout_job:Dictionary=Guild.start_scheduled(g,g.player,"guild_war",{"target_guild_id":rival["id"],"member_ids":members},true)
	check(timeout_job.get("ok",false),"book real timeout fixture")
	if timeout_job.get("ok",false):
		var id:String=timeout_job["job_id"];var xp_before:int=Tactics.view(g.player)["xp"]
		check(Scheduler.resolve_batch(g,[id],1).get("ok",false),"timeout compute")
		var j:Dictionary=Scheduler.job(g,id)
		if j.get("status")=="manual_turn":
			g.time_min=Scheduler.to_minutes(int(j["due_ms"]))
			check(Scheduler.activate_manual_turn(g,id).get("ok",false),"true timeout boundary")
			j=Scheduler.job(g,id);g.time_min=Scheduler.to_minutes(int(j["deadline_ms"]))
			check(Scheduler.manual_auto(g,id,true).get("ok",false),"actual 60-second timeout auto continuation")
		j=Scheduler.job(g,id)
		if j.get("status")=="timed":
			g.time_min=Scheduler.to_minutes(int(j["end_ms"]))
			var complete:Dictionary=Scheduler.complete(g,id,func(packet):return Guild.settle_scheduled(g,packet))
			check(complete.get("ok",false) and Tactics.view(g.player)["xp"]==xp_before,"timeout earns no human XP")
			var ring:Dictionary=g.activity_data["receipts"].back()
			check(ring.get("id")==id and ring.get("tactics",{}).get("xp")==0 and ring.get("tactics",{}).get("executed_count")==0 and ring.get("tactics",{}).get("ended_by")=="timeout","canonical zero-XP timeout summary custody")
			check(Tactics.valid_receipt_links([g.player]+g.npcs,g.activity_data),"zero-XP summary doesn't invent portfolio holder")
	g.free()
	print("GUILD TACTICS QA checks=",checks," failures=",failures)
	quit(failures)
