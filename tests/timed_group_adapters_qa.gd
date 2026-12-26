extends SceneTree
## Short, isolated adapter QA: real Game actor creation, Combat, Economy,
## actual public party/arena APIs; no user saves and no 1000-actor soak. The
## Game scheduler bridge and seeded Game._reward will be integration-tested
## by the Game owner. This test proves the mode lock/receipt/seed contract.
const GameScript=preload("res://scripts/game.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Arena=preload("res://scripts/team_arena.gd")
const Party=preload("res://scripts/parties.gd")
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
class Fixture extends RefCounted:
	var real:Node
	var activity_data:Dictionary={}
	var receipts:Dictionary={}
	var dungeon_seeds:Dictionary={}
	var consume_calls:int=0
	var timed_enabled:bool=true
	var physiology_enabled:bool=false
	var activity_receipt_calls:Dictionary={}
	func _init(seed:int):
		real=GameScript.new();real.save_enabled=false;real.rng.seed=seed;real.clock_origin_min=1080.0;real.time_scale=20
		real.player=real.make_actor("QA player","warrior",0,"f2p","player")
		for i in range(24):real.npcs.append(real.make_actor("QA %d"%i,["warrior","mage","assassin","berserker"][i%4],i%5,"f2p","npc_%03d"%i))
		real._rebuild_actor_index()
		for a in [real.player]+real.npcs:
			# Fixture only: comparable starter actors and enabled real schedules.
			# No actual game play or saved world is modified.
			a["online"]=true;a["schedule"]={"windows":[{"start":0.0,"duration":1440.0}],"week_mask":127};a["break_until"]=0.0
	func _get(key:StringName)->Variant:return real.get(key)
	func _set(key:StringName,value:Variant)->bool:real.set(key,value);return true
	func get_actor(id:String)->Dictionary:return real.get_actor(id)
	func calendar_minutes()->float:return real.calendar_minutes()
	func energy_of(a:Dictionary)->int:return real.energy_of(a)
	func _energy_value(a:Dictionary)->float:return real._energy_value(a)
	func _consume_energy(a:Dictionary,kind:String)->bool:
		consume_calls+=1
		return real._consume_energy(a,kind) if not timed_enabled else false # timed adapters must never invoke this old path
	func actor_in_manual_battle(id:String)->bool:return real.actor_in_manual_battle(id)
	func activity_scheduler_enabled()->bool:return timed_enabled
	func activity_physiology_enabled()->bool:return physiology_enabled
	func activity_busy(id:String)->bool:return Scheduler.is_busy(self,id) or real.actor_in_manual_battle(id)
	func _dungeon_context(a:Dictionary,d:int,s:int,difficulty:String)->Dictionary:return real._dungeon_context(a,d,s,difficulty)
	func _complete_dungeon(a:Dictionary,ctx:Dictionary,result:Dictionary)->Dictionary:
		# Actual existing Game reward route, with the reserved seed passed in
		# the context. The integrator owns consumption of this local seed in
		# Game._reward; current base ignores it, so do not claim that part here.
		assert(ctx.has("reward_seed") and ctx["reward_seed"] is int)
		dungeon_seeds[str(a["id"])]=int(ctx["reward_seed"])
		return real._complete_dungeon(a,ctx,result)
	func _new_activity_receipt(a:Dictionary,kind:String)->String:
		var id:String=a["id"];activity_receipt_calls[id]=int(activity_receipt_calls.get(id,0))+1
		return real._new_activity_receipt(a,kind)
	func record_battle_stats(result:Dictionary,kind:String,receipt_id:String)->void:
		assert(not receipts.has(receipt_id));receipts[receipt_id]=result.duplicate(true);real.record_battle_stats(result,kind,receipt_id)
	func notify_reward(a:Dictionary,r:Dictionary)->void:real.notify_reward(a,r)
	func add_event(category:String,message:String,details:Dictionary={})->void:real.add_event(category,message,details)
	func stamp(ms:int)->void:real.time_min=Scheduler.to_minutes(ms)
	func ids()->Dictionary:
		var ids:Dictionary={"player":true}
		for a in real.npcs:ids[a["id"]]=true
		return ids
	func settle(packet:Dictionary)->Dictionary:
		if packet["kind"]=="party_dungeon":return Party.settle_scheduled(self,packet)
		if packet["kind"] in ["rest","sleep"]:return {"ok":true}
		if packet["kind"]=="team_attendance":
			var ctx:Dictionary=packet["context"]
			var r=Arena.set_attendance(self,get_actor(ctx["actor_id"]),ctx["window_key"],ctx["attend"],packet["job_id"])
			return {"ok":true,"action_ok":r.get("ok",false),"action":r}
		return Arena.settle_scheduled(self,packet)
	func dispose()->void:real.free()
var failures:int=0
var checks:int=0
func _check(condition:bool,message:String)->void:
	checks+=1
	if not condition:failures+=1;push_error(message)
func _validate(g:Fixture)->bool:
	var ids=g.ids()
	return Scheduler.validate_loaded(g.activity_data,ids,g.manual_pending) and Arena.validate_loaded(g.team_arena_data,ids,g.manual_pending,g.activity_data) and Party.validate_scheduled(g.parties,g.activity_data,ids,g.manual_pending)
func _team(g:Fixture,size:int,leader:Dictionary,others:Array,name:String)->String:
	var made=Arena.create(g,leader,size,name);_check(made.get("ok",false),"create real team: "+str(made.get("error","")))
	if not made.get("ok",false):return ""
	for other in others:
		var r=Arena.recruit(g,leader,size,str(other["id"]));_check(r.get("ok",false),"recruit real team actor: "+str(r.get("error","")))
	return str(made["team_id"])
func _party(g:Fixture,leader:Dictionary,mate:Dictionary)->String:
	var p=Party.create(g,leader,"QA actual pair",false,2);_check(p["ok"],"create real party")
	if not p["ok"]:return ""
	var target_id=str(mate["id"]);var invite=Party.invite(g,leader,target_id);_check(invite["ok"],"real explicit invite")
	var id=str(p["party"]["id"]);_check(Party.respond_invite(g,mate,id,true)["ok"],"actual consent")
	return id
func _finish_due(g:Fixture)->Array:
	var at=Scheduler.next_due_ms(g);g.stamp(at);var outputs:Array=[]
	for i in range(25):
		var due=Scheduler.due_jobs(g,at)
		if due.is_empty():return outputs
		var event=due[0];var id:String=event["job_id"]
		if event["event"]=="manual_ready":_check(Scheduler.activate_manual_turn(g,id)["ok"],"actual scheduled manual ready")
		elif event["event"]=="manual_timeout":_check(Scheduler.manual_auto(g,id,true)["ok"],"actual scheduled manual timeout")
		elif event["event"]=="complete":
			var done=Scheduler.complete(g,id,g.settle);_check(done.get("ok",false),"canonical mode completion: "+str(done.get("error","")));outputs.append(done)
			if not done.get("ok",false):return outputs
		else:_check(false,"uncomputed due boundary");return outputs
	return outputs
func _settlement(g:Fixture)->void:
	var player=g.player;var n=g.npcs
	var t1=_team(g,2,player,[n[0]],"Player pair");var t2=_team(g,2,n[1],[n[2]],"Other pair")
	var t3=_team(g,2,n[3],[n[4]],"Third pair");var t4=_team(g,2,n[5],[n[6]],"Fourth pair")
	var party_id=_party(g,n[7],n[8]);var party=Party.get_party(g,party_id)
	var before=Worker.digest([g.team_arena_data,g.activity_data,g.player,g.npcs])
	var planned=Arena.prepare_scheduled(g,player,2,t2,false,false)
	# ensure_data lazily initializes activity state on the first busy lookup;
	# compare after read-only state exists, not the initial empty placeholder.
	before=Worker.digest([g.team_arena_data,g.activity_data,g.player,g.npcs])
	_check(planned["ok"] and Arena.prepare_scheduled(g,player,2,t2,false,false)["ok"] and Worker.digest([g.team_arena_data,g.activity_data,g.player,g.npcs])==before,"pure arena preparation has no RNG/energy/roster effects")
	var a=Arena.start_scheduled(g,player,2,t2,false,false)
	_check(a["ok"] and Arena.rollback_scheduled_start(g,str(a["job_id"])) and Worker.digest([g.team_arena_data,g.activity_data,g.player,g.npcs])==before,"failed human durable start rollback restores exact arena lock/nonce/energy/seed")
	a=Arena.start_scheduled(g,player,2,t2,false,false);var b=Arena.start_scheduled(g,n[3],2,t4,false,false)
	var party_before=Worker.digest([g.parties,g.activity_data,g.player,g.npcs,g.activity_receipt_calls])
	var p=Party.start_scheduled(g,n[7],0,1,"normal",[n[8]["id"]],false)
	_check(p["ok"] and Party.rollback_scheduled_start(g,str(p["job_id"])) and Worker.digest([g.parties,g.activity_data,g.player,g.npcs,g.activity_receipt_calls])==party_before,"failed durable party reservation restores exact pending/last_active/energy and receipt")
	p=Party.start_scheduled(g,n[7],0,1,"normal",[n[8]["id"]],false)
	_check(a["ok"] and b["ok"] and p["ok"],"3 disjoint real simultaneous reserved jobs")
	if not a["ok"] or not b["ok"] or not p["ok"]:print("START_ERRORS ",[a,b,p]);return
	_check(g.consume_calls==0 and g.energy_of(player)==90 and g.energy_of(n[0])==90 and g.energy_of(n[7])==85 and g.energy_of(n[8])==85,"reserve exact energy once for both formats")
	_check(g.receipts.is_empty() and g.activity_receipt_calls.is_empty(),"no XP/loot/Elo/receipts at prep")
	_check(not Arena.leave(g,n[0],2)["ok"] and not Party.leave(g,n[8])["ok"],"mode roster locked during actual ongoing jobs")
	_check(not Scheduler.reserve_activity(g,"pack_open",{},[n[7]["id"]],{},1)["ok"],"party actor cannot do incompatible pack action")
	_check(_validate(g),"multiple simultaneous arena/party pending save cross-validates")
	var copy=bytes_to_var(var_to_bytes([g.team_arena_data,g.activity_data]));g.team_arena_data=copy[0];g.activity_data=copy[1]
	_check(_validate(g),"pending records survive save byte roundtrip")
	var bad=g.team_arena_data.duplicate(true);bad["pending"][bad["pending"].keys()[0]]["job_id"]="ghost"
	_check(not Arena.validate_loaded(bad,g.ids(),{},g.activity_data),"forged arena mode ownership rejected")
	var wrong_party=g.parties.duplicate(true);wrong_party.filter(func(row):return row["id"]==party_id)[0]["pending_activity"]="ghost"
	_check(not Party.validate_scheduled(wrong_party,g.activity_data,g.ids(),{}),"forged party mode ownership rejected")
	var result=Scheduler.resolve_batch(g,[b["job_id"],p["job_id"],a["job_id"]],4)
	_check(result["ok"] and _validate(g) and g.receipts.is_empty(),"actual Combat results computed but not settled before end")
	_check(not Arena.settle_scheduled(g,{"job_id":a["job_id"]})["ok"],"direct adapter payout rejected before canonical callback")
	while Scheduler.next_due_ms(g)>=0:_finish_due(g)
	_check(g.receipts.size()==3 and g.activity_data["busy"].is_empty() and _validate(g),"all 3 exact real completions, no locks leak")
	_check(party["fights"]==1 and str(party.get("pending_battle","" )).is_empty() and g.dungeon_seeds.size()==2,"party actually completed and per-member reward seeds passed once")
	_check(g.activity_receipt_calls.get(n[7]["id"],0)==1 and g.activity_receipt_calls.get(n[8]["id"],0)==1,"party activity receipt allocated only after actual combat end")
	var ta=g.team_arena_data["teams"]["2"];_check(ta[t1]["matches"]==1 and ta[t2]["matches"]==1 and ta[t3]["matches"]==1 and ta[t4]["matches"]==1,"independent mirrored real histories")
	_check(int(ta[t1]["rating"])+int(ta[t2]["rating"])==2000 and int(ta[t3]["rating"])+int(ta[t4]["rating"])==2000,"each duel mirrored zero-sum Elo")
	_check(g.consume_calls==0,"no legacy consume path used")
	# Next actual cooldown; asynchronous defense locks the real opponent but
	# does not deduct energy or fabricate an active reward receipt.
	g.stamp(Scheduler.now_ms(g)+240000)
	_check(Arena.approve_defense(g,n[1],2,ta[t2]["members"],[])["defense"]["approved"],"actual approved defense")
	for id in ta[t2]["members"]:g.get_actor(id)["online"]=false
	var defender=n[1];var gold=defender["gold"];var xp=defender["xp_earned"];var energy=defender["energy"];var energy_time=defender["energy_time"]
	var async=Arena.start_scheduled(g,player,2,t2,true,false)
	_check(async["ok"] and Scheduler.is_busy(g,str(defender["id"])) and defender["energy"]==energy and defender["energy_time"]==energy_time,"offline actual defender occupied but not charged")
	if async["ok"]:
		_check(Scheduler.resolve_batch(g,[async["job_id"]],1)["ok"],"compute async real team")
		while Scheduler.next_due_ms(g)>=0:_finish_due(g)
		_check(defender["gold"]==gold and defender["xp_earned"]==xp and defender["energy"]==energy,"no fabricated passive defense rewards")
	# Independent 5v5 and explicit approved schedule using same real people.
	g.stamp(15*60000)
	for i in 12:n[i]["online"]=true
	var f1=_team(g,5,player,[n[0],n[9],n[10],n[11]],"Five left");var f2=_team(g,5,n[12],[n[13],n[14],n[15],n[16]],"Five right")
	_check(Arena.schedule(g,player,5,18,20)["ok"] and Arena.schedule(g,n[12],5,18,20)["ok"],"actual 5v5 approved window")
	var five=Arena.start_scheduled(g,player,5,f2,false,true)
	_check(five.get("ok",false),"timed actual 5v5 manual accepted: "+str(five.get("error","")))
	if five.get("ok",false):
		_check(Scheduler.resolve_batch(g,[five["job_id"]],1)["ok"],"compute actual five manual")
		var j=Scheduler.job(g,five["job_id"])
		g.real.manual_pending={"activity_job_id":five["job_id"],"context":j["context"],"session":j["session"]}
		_check(_validate(g),"canonical scheduled 5v5 manual pending mirror validates")
		var manual_save=bytes_to_var(var_to_bytes([g.activity_data,g.team_arena_data,g.manual_pending]));g.activity_data=manual_save[0];g.team_arena_data=manual_save[1];g.real.manual_pending=manual_save[2]
		_check(_validate(g),"real manual pending roundtrip")
		g.stamp(j["due_ms"]);_check(Scheduler.activate_manual_turn(g,five["job_id"])["ok"],"actual choice at canonical time")
		var turn=Scheduler.job(g,five["job_id"]);g.stamp(turn["deadline_ms"])
		_check(Scheduler.manual_auto(g,five["job_id"],true)["ok"],"actual auto fallback 60 seconds")
		while Scheduler.next_due_ms(g)>=0:_finish_due(g)
		g.real.manual_pending={};_check(_validate(g),"actual 5v5 manual settlement releases save locks")
		var modes=g.team_arena_data["teams"]["5"]
		_check(int(modes[f1]["rating"])+int(modes[f2]["rating"])==2000 and modes[f1]["matches"]==1,"actual independent 5v5 Elo settlement")
	print("TIMED GROUP ADAPTER QA ","PASS" if failures==0 else "FAIL"," receipts=",g.receipts.size()," checks=",checks," failures=",failures)
	g.dispose()
func _legacy_groups()->void:
	# Explicit test fixtures of real old Game manual starts. They already
	# consumed energy and the original mode-specific nonce before migration.
	# Adopt their exact actual Combat sessions, never re-create or re-charge.
	for mode in ["arena","party"]:
		var g=Fixture.new(91822);g.timed_enabled=false
		var p=g.player;var n=g.npcs;var prepared:Dictionary={};var costs:Dictionary={}
		if mode=="arena":
			_team(g,2,p,[n[0]],"Old human duo");var rival=_team(g,2,n[1],[n[2]],"Old rival")
			prepared=Arena.begin_manual(g,p,2,rival,false)
			for a in [p,n[0],n[1],n[2]]:costs[a["id"]]=10
		else:
			_party(g,p,n[0]);prepared=Party.begin_manual(g,p,0,1,"normal",[n[0]["id"]])
			for a in [p,n[0]]:costs[a["id"]]=15
		_check(prepared.get("ok",false) and prepared.has("session"),"real old manual mode starts: "+mode)
		if not prepared.get("ok",false):g.dispose();continue
		var ctx:Dictionary=prepared["context"];var session:Dictionary=prepared["session"]
		g.real.manual_pending={"context":ctx,"session":session}
		_check(_validate(g),"old v4 mode journal validates before adoption")
		var before=g.consume_calls;var energies:Dictionary={}
		for id in costs:energies[id]=g.get_actor(id)["energy"]
		g.timed_enabled=true;var adopted=Scheduler.adopt_legacy_manual(g,str(ctx["kind"]),ctx,session,costs)
		_check(adopted.get("ok",false),"legacy actual group session adopted")
		if not adopted.get("ok",false):g.dispose();continue
		g.real.manual_pending["activity_job_id"]=adopted["job_id"]
		_check(_validate(g) and Scheduler.job(g,adopted["job_id"])["session"]==session,"legacy group nonce and session preserved with canonical lock")
		for id in costs:_check(g.get_actor(id)["energy"]==energies[id],"legacy energy not charged twice")
		var counts_before=g.activity_receipt_calls.duplicate()
		while Scheduler.next_due_ms(g)>=0:_finish_due(g)
		g.real.manual_pending={}
		_check(g.consume_calls==before and g.receipts.size()==1 and _validate(g),"legacy group real timeout completion exactly once")
		if mode=="party":_check(g.activity_receipt_calls==counts_before,"original party activity receipt reused, not duplicated")
		g.dispose()
	print("TIMED LEGACY GROUP QA checks=",checks," failures=",failures)
func _sleeping_team_defense()->void:
	var g=Fixture.new(27118);g.physiology_enabled=true
	var player=g.player;var n=g.npcs
	var human_team=_team(g,2,player,[n[0]],"Approved human sleeping defense")
	var rival=_team(g,2,n[1],[n[2]],"Actual active challengers")
	var another=_team(g,2,n[3],[n[4]],"Second challengers")
	var def=g.team_arena_data["teams"]["2"][human_team]
	_check(Arena.approve_defense(g,player,2,def["members"],[])["defense"]["approved"],"explicit actual saved roster consent before sleep")
	var sleep=Scheduler.reserve_activity(g,"sleep",{},["player"],{},360)
	_check(sleep["ok"] and Scheduler.active_busy(g,"player"),"real human actual sleep reservation")
	var slept_due:int=Scheduler.job(g,sleep["job_id"])["end_ms"]
	var energy=player["energy"];var gold=player["gold"];var xp=player["xp_earned"];var cohesion=def["cohesion"];var conflict=def["conflict"]
	var challenge=Arena.start_scheduled(g,n[1],2,human_team,true,false)
	_check(challenge.get("ok",false) and Scheduler.is_defense_busy(g,"player") and Scheduler.active_busy(g,"player"),"actual approved sleeping human team defense allowed")
	if not challenge["ok"]:g.dispose();return
	_check(not Arena.start_scheduled(g,n[3],2,human_team,true,false)["ok"],"no second same team defense")
	_check(not Arena.start_scheduled(g,player,2,rival,false,false)["ok"],"sleeping actual owner cannot attack")
	_check(Scheduler.resolve_batch(g,[challenge["job_id"]],1)["ok"] and _validate(g),"sleep+actual team defense job and mode lock validates")
	var snapshot=bytes_to_var(var_to_bytes([g.activity_data,g.team_arena_data]));g.activity_data=snapshot[0];g.team_arena_data=snapshot[1];def=g.team_arena_data["teams"]["2"][human_team]
	_check(_validate(g),"sleep and team defense pending save roundtrip")
	var due=Scheduler.next_due_ms(g);_check(due<slept_due,"actual team combat boundary precedes true sleep end")
	var outcomes=_finish_due(g)
	_check(outcomes.size()==1 and outcomes[0].get("released_defense_ids",[]).has("player") and not outcomes[0].get("restored_actor_ids",[]).has("player"),"passive result never wakes sleeping actor")
	_check(def["matches"]==1 and def["history"][-1]["asynchronous"] and not def["history"][-1]["attacking"] and player["gold"]==gold and player["xp_earned"]==xp and player["energy"]==energy,"passive actual Elo/history only, no active grant/charge")
	_check(def["cohesion"]==cohesion and def["conflict"]==conflict,"passive event not active co-play morale")
	_check(Scheduler.active_busy(g,"player") and not Scheduler.is_defense_busy(g,"player") and Scheduler.job(g,sleep["job_id"])["end_ms"]==slept_due and Scheduler.physiology_view(g,"player")["mode"]=="sleep","same actual sleep job remains unchanged")
	_finish_due(g);_check(_validate(g) and not Scheduler.is_busy(g,"player"),"normal wake after genuine six hours")
	print("TIMED SLEEPING TEAM DEFENSE QA checks=",checks," failures=",failures)
	g.dispose()
func _attendance_rsvp()->void:
	var g=Fixture.new(61482);g.physiology_enabled=true
	var player=g.player;var n=g.npcs;var mate=n[0];var mate_id:String=mate["id"]
	var duo=_team(g,2,player,[mate],"Voluntary pair");var five=_team(g,5,player,[mate,n[1],n[2],n[3]],"Voluntary five")
	var rival=_team(g,2,n[4],[n[5]],"Actual rival")
	var ds=Arena.schedule(g,player,2,18,20);var fs=Arena.schedule(g,player,5,18,20)
	_check(ds.get("schedule",{}).get("approved",false) and fs.get("schedule",{}).get("approved",false),"actual approved same-slot windows in two formats")
	var data=g.team_arena_data;var before=Worker.digest([data,g.activity_data,g.player,g.npcs]);var rows=Arena.attendance_windows(g,"player",180)
	_check(rows.size()==2 and Worker.digest([data,g.activity_data,g.player,g.npcs])==before,"read-only real approved RSVP lookup does not mutate or generate")
	if rows.size()!=2:g.dispose();return
	var dk:String=rows[0]["window_key"];var fk:String=rows[1]["window_key"]
	_check(rows[0]["size"]==2 and rows[1]["size"]==5 and is_equal_approx(float(rows[0]["window_start_min"]),0.0) and is_equal_approx(float(rows[0]["end_time_min"]),120.0),"true absolute window beginning/end, not a fictional appointment")
	_check(Arena.reserved_energy(g,player)==0 and not Arena.set_attendance(g,player,"ghost",true)["ok"],"approved window does not imply compulsory RSVP; forged plan rejected")
	var ctx={"actor_id":"player","window_key":dk,"attend":true};var j=Scheduler.reserve_activity(g,"team_attendance",ctx,["player"],{},1)
	_check(j["ok"] and Arena.reserved_energy(g,player)==0 and not Arena.set_attendance(g,player,dk,true,j["job_id"])["ok"],"actual one-second RSVP job cannot commit before beginning/due handler")
	var completed=_finish_due(g)
	_check(completed.size()==1 and Arena.reserved_energy(g,player)==10 and Arena.reserved_energy(g,player,duo)==0,"real canonical RSVP completion reserves exactly one near-term 10 energy")
	_check(Arena.set_attendance(g,player,dk,true)["ok"] and Arena.reserved_energy(g,player)==10,"same actual RSVP idempotent")
	_check(not Arena.set_attendance(g,player,fk,true)["ok"] and Arena.attendance_conflict(g,"player",0.0,120.0) and not Arena.attendance_conflict(g,"player",120.0,150.0),"overlapping format commitment rejected; adjacent interval allowed")
	_check(Arena.set_attendance(g,player,dk,false)["ok"] and Arena.reserved_energy(g,player)==0 and Arena.set_attendance(g,player,fk,true)["ok"],"voluntary withdrawal no punishment, alternative valid after withdrawal")
	var ck=bytes_to_var(var_to_bytes(data));_check(Arena.validate_loaded(ck,g.ids(),{},g.activity_data),"actual persisted RSVP roundtrip")
	var bad=ck.duplicate(true);bad["teams"]["5"][five]["rsvp"]["player"]["window_key"]="ghost"
	_check(not Arena.validate_loaded(bad,g.ids(),{},g.activity_data),"forged RSVP key rejected in save")
	bad=ck.duplicate(true);var bogus:Dictionary=bad["teams"]["5"][five]["rsvp"]["player"].duplicate();bogus["window_key"]=dk;bad["teams"]["2"][duo]["rsvp"]["player"]=bogus
	_check(not Arena.validate_loaded(bad,g.ids(),{},g.activity_data),"forged simultaneous overlapping format RSVP rejected in save")
	var legacy=ck.duplicate(true);legacy["teams"]["2"][duo].erase("rsvp");legacy["teams"]["5"][five].erase("rsvp")
	_check(Arena.validate_loaded(legacy,g.ids(),{},g.activity_data),"legacy saves without optional RSVP remain valid")
	_check(Arena.set_attendance(g,player,fk,false)["ok"] and Arena.set_attendance(g,player,dk,true)["ok"],"switch back actual pair window without fabricated conflict")
	mate["online"]=false;_check(not Arena.set_attendance(g,mate,dk,true)["ok"] and not mate["online"],"unavailable NPC not force-logged for RSVP")
	mate["online"]=true;_check(Arena.set_attendance(g,mate,dk,true)["ok"] and Arena.reserved_energy(g,mate)==10,"actual eligible NPC can opt in, same rule as player")
	var match_job=Arena.start_scheduled(g,player,2,rival,false,false)
	_check(match_job.get("ok",false),"own real team energy held for match remains available to that match")
	if match_job.get("ok",false):
		_check(Scheduler.resolve_batch(g,[match_job["job_id"]],1)["ok"],"actual Combat result computed")
		while Scheduler.next_due_ms(g)>=0:_finish_due(g)
		_check(Arena.reserved_energy(g,player)==0 and Arena.reserved_energy(g,mate)==0 and data["teams"]["2"][duo]["matches"]==1 and g.receipts.size()==1,"actual matching combat alone fulfills actual RSVP")
	_check(_validate(g),"actual mode state and canonical jobs validate after fulfillment")
	# Explicit bounded test fixture of actual approved windows and availability,
	# exercising only the existing attendance tick, not claiming natural
	# play or inventing a loss when a voluntary participant changes plans.
	var team:Dictionary=data["teams"]["5"][five];var npc=n[1];var nid:String=npc["id"]
	_check(Arena.set_attendance(g,npc,fk,true)["ok"],"actual participant opts into five window")
	npc["online"]=false
	for i in range(3):
		g.stamp(Scheduler.now_ms(g)+5*60000);Arena._attendance(g,data,team)
	_check(team["session"].get("possible_absences",{}).get(nid,0)>=3,"genuine qualifying observed absence in volunteered window")
	npc["online"]=true;_check(Arena.set_attendance(g,npc,fk,false)["ok"],"actual voluntary withdrawal clears observed absence evidence")
	g.stamp(120*60000);Arena._attendance(g,data,team);Arena._prune_rsvp(g,team)
	_check(team["member_stats"][nid]["missed"]==0 and team["missed_sessions"]==0,"withdrawal never earns conflict or missed session")
	g.stamp(1440*60000);var next=Arena.attendance_windows(g,nid,180)[0]
	_check(Arena.set_attendance(g,npc,next["window_key"],true)["ok"],"next actual calendar window is a separate voluntary decision")
	npc["online"]=false
	for i in range(3):
		g.stamp(Scheduler.now_ms(g)+5*60000);Arena._attendance(g,data,team)
	g.stamp(1560*60000);Arena._attendance(g,data,team);Arena._prune_rsvp(g,team)
	_check(team["member_stats"][nid]["missed"]==1 and team["missed_sessions"]==1 and is_zero_approx(float(team["conflict"])) and team["matches"]==0,"single genuine NPC absence after quorum, no relationship catastrophe or fake loss")
	print("TIMED TEAM RSVP QA checks=",checks," failures=",failures)
	g.dispose()
func _initialize()->void:
	_settlement(Fixture.new(73182));_legacy_groups();_sleeping_team_defense();_attendance_rsvp();quit(0 if failures==0 else 1)
