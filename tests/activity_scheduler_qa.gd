extends SceneTree
## Isolated scheduler QA. No production Game/World wiring or user saves.
## Fixtures use actual Economy and Combat with test-owned canonical actors;
## the callback represents a deterministic, receipt-backed Game adapter.
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
class Fixture extends RefCounted:
	var time_min:float=0.0
	var time_scale:int=20
	var activity_data:Dictionary={}
	var rng=RandomNumberGenerator.new()
	var actors:Dictionary={}
	var ledger:Dictionary={}
	var order:Array=[]
	var reject_once:bool=false
	var reentry_blocked:bool=false
	func _init(seed:int,number:int=100):
		rng.seed=seed
		for i in range(number):
			var id="player" if i==0 else "npc_%03d"%i
			var a={"id":id,"nick":id,"class_id":["warrior","mage","assassin","berserker"][i%4],"level":5,"energy":100.0,"energy_time":0.0,"combat_formation":"auto","rating":1000,"wins":0,"losses":0,"progress":{},"inventory":[],"relations":{}}
			actors[id]=Economy.init_player(a,"f2p",rng)
	func get_actor(id:String)->Dictionary:return actors.get(id,{})
	func _energy_value(a:Dictionary)->float:return minf(100.0,float(a.get("energy",100))+maxf(0.0,time_min-float(a.get("energy_time",time_min)))*2.0)
	func energy_of(a:Dictionary)->int:return floori(_energy_value(a)+.00001)
	func stamp(ms:int)->void:time_min=Scheduler.to_minutes(ms)
	func ids()->Dictionary:
		var result:Dictionary={}
		for id in actors:result[id]=true
		return result
	func settle(packet:Dictionary)->Dictionary:
		var id:String=packet["job_id"]
		if reject_once:reject_once=false;return {"ok":false,"error":"Deliberate test validation rejection"}
		if ledger.has(id):return {"ok":false,"error":"Receipt replay"}
		if Scheduler.now_ms(self)!=packet["ended_ms"]:return {"ok":false,"error":"Wrong canonical timestamp"}
		# Nested completion must not run while the real main-thread handler is
		# mutating its receipt/actors. No production callbacks from a worker.
		var nested=Scheduler.complete(self,id,settle);reentry_blocked=not bool(nested.get("ok",false))
		var reward_rng=RandomNumberGenerator.new();reward_rng.seed=int(packet["reward_seed"])
		var awarded:Dictionary={};var result:Dictionary=packet["result"]
		if result.has("winner"):
			for actor_id in packet["real_ids"]:
				if int(packet["costs"].get(actor_id,0))<=0 or bool(result.get("forfeit",false)):continue
				var a=get_actor(actor_id);var won=bool(result["contributions"][actor_id].get("wins",0))
				var reward=Economy.grant_rewards(a,20 if won else 4,25 if won else 6,{},reward_rng)
				awarded[actor_id]={"gold":reward["gold"],"xp":reward["xp"]}
		ledger[id]={"time":packet["ended_ms"],"kind":packet["kind"],"digest":Worker.digest(result),"awarded":awarded,"costs":packet["costs"].duplicate(),"duration_ms":packet["duration_ms"],"wait_ms":packet["manual_wait_ms"],"restore_speed":packet["restore_speed"]}
		order.append(id)
		return {"ok":true,"reward":awarded}
var failures:int=0
var checks:int=0
func _check(condition:bool,message:String)->void:
	checks+=1
	if not condition:failures+=1;push_error(message)
func _side(g:Fixture,start:int,count:int)->Array:
	var out:Array=[]
	for i in range(start,start+count):out.append(g.get_actor("player" if i==0 else "npc_%03d"%i))
	return out
func _cost(sides:Array,cost:int)->Dictionary:
	var result:Dictionary={}
	for side in sides:
		for a in side:
			if not bool(a.get("is_enemy",false)):result[a["id"]]=cost
	return result
func _reserve(g:Fixture,kind:String,left:Array,right:Array,cost:int,manual:bool=false,detailed:bool=false)->Dictionary:
	return Scheduler.reserve_combat(g,kind,{"kind":kind,"test":"real engine fixture"},left,right,_cost([left,right],cost),{"controlled_ids":["player"] if manual else [],"detailed":detailed,"rule":"raid" if kind=="guild_raid" else "normal","previous_speed":g.time_scale})
func _due(g:Fixture)->void:
	var time=Scheduler.next_due_ms(g)
	if time<0:return
	g.stamp(time)
	# There may be multiple completions at one timestamp. Obtain the updated
	# first event each time, never settle a future/worker-order result.
	for i in range(250):
		var due=Scheduler.due_jobs(g,time)
		if due.is_empty():return
		var event=due[0];var id:String=event["job_id"]
		match str(event["event"]):
			"complete":_check(Scheduler.complete(g,id,g.settle).get("ok",false),"exact due handler")
			"manual_ready":_check(Scheduler.activate_manual_turn(g,id).get("ok",false),"manual choice exact boundary")
			"manual_timeout":_check(Scheduler.manual_auto(g,id,true).get("ok",false),"timeout actual auto continuation")
			_:_check(false,"uncomputed due job advanced time");return
	_check(false,"due queue runaway")
func _advance(g:Fixture,until:int,quantum:int)->void:
	# Same internal due boundaries with radically different external chunks:
	# 50ms live x1, 1000ms x20, 60000ms offline. Game/World will adopt the
	# same event lattice; this test proves scheduler itself does not depend on frame/chunk size.
	while Scheduler.now_ms(g)<until:
		var boundary=mini(until,Scheduler.now_ms(g)+quantum)
		while Scheduler.next_due_ms(g)>=0 and Scheduler.next_due_ms(g)<=boundary:_due(g)
		g.stamp(boundary)
func _job_ids(g:Fixture)->Array:return g.activity_data.get("jobs",{}).keys()
func _validate(g:Fixture)->bool:return Scheduler.validate_loaded(g.activity_data,g.ids(),{})
func _atomic()->void:
	var g=Fixture.new(18723,12);var p=g.get_actor("player");var n=g.get_actor("npc_001")
	Scheduler.ensure_data(g);var initial=Worker.digest([g.activity_data,p,n]);var rng_before=g.activity_data["rng_state"]
	var ghost={"id":"ghost","class_id":"warrior","level":1}
	_check(not _reserve(g,"arena",[p],[ghost],10)["ok"] and Worker.digest([g.activity_data,p,n])==initial,"ghost rejected without side effects")
	_check(not _reserve(g,"arena",[p],[p],10)["ok"] and Worker.digest([g.activity_data,p,n])==initial,"duplicate actor rejected without side effects")
	var altered=n.duplicate(true);altered["level"]=99
	_check(not _reserve(g,"arena",[p],[altered],10)["ok"] and Worker.digest([g.activity_data,p,n])==initial,"fake actual actor strength rejected without side effects")
	# Real actor's consented formation override is the only allowed difference.
	var approved=n.duplicate(true);approved["combat_formation"]="back"
	n["energy"]=5.0;var low=Worker.digest([g.activity_data,p,n])
	_check(not _reserve(g,"arena",[p],[n],10)["ok"] and Worker.digest([g.activity_data,p,n])==low,"insufficient energy rollback all actors and RNG")
	n["energy"]=100.0
	var started=Scheduler.reserve_combat(g,"arena",{"async":true},[p],[approved],{"player":10},{"detailed":true})
	_check(started["ok"] and g.energy_of(p)==90 and g.energy_of(n)==100,"charge only active attacker, reserve passive real defender")
	var id:String=started["job_id"]
	_check(Scheduler.is_busy(g,"player") and Scheduler.is_busy(g,"npc_001"),"both live attacker and passive defender occupied")
	_check(not Scheduler.reserve_activity(g,"pack_open",{},["npc_001"],{},1)["ok"],"defender cannot open packs during combat")
	_check(not _reserve(g,"arena",[g.get_actor("npc_002")],[n],10)["ok"],"no overlapping battle with defender")
	_check(_validate(g),"reserved state validates, elapsed zero")
	_check(Scheduler.rollback_start(g,id) and Worker.digest([g.activity_data,p,n])==initial and g.activity_data["rng_state"]==rng_before,"unpublished reservation rollback exact")
	started=Scheduler.reserve_combat(g,"arena",{"async":true},[p],[approved],{"player":10},{"detailed":true});id=started["job_id"]
	var pending=Scheduler.start_compute(g,[id],1)
	_check(pending["ok"] and _validate(g),"computing state is serializable")
	var stored=bytes_to_var(var_to_bytes(g.activity_data));g.activity_data=stored;pending["handle"].drain();Scheduler.recover_computations(g)
	_check(Scheduler.job(g,id)["status"]=="reserved" and g.energy_of(p)==90,"resume worker after crash, no second energy cost")
	_check(Scheduler.resolve_batch(g,[id],1)["ok"] and _validate(g),"deterministic recompute and canonical due")
	var j=Scheduler.job(g,id);var before_gold=p["gold"]
	_check(not Scheduler.complete(g,id,g.settle)["ok"] and p["gold"]==before_gold and Scheduler.is_busy(g,"player"),"no early reward")
	g.stamp(j["end_ms"]+1)
	_check(not Scheduler.complete(g,id,g.settle)["ok"],"no late simulation timestamp allowed")
	g.stamp(j["end_ms"]);g.reject_once=true
	_check(not Scheduler.complete(g,id,g.settle)["ok"] and p["gold"]==before_gold and Scheduler.is_busy(g,"player"),"mode validation rejection keeps transaction locked")
	_check(Scheduler.complete(g,id,g.settle)["ok"] and g.reentry_blocked and not Scheduler.is_busy(g,"player") and not Scheduler.is_busy(g,"npc_001"),"actual settlement releases both exactly once, blocks reentry")
	var settled=Worker.digest([g.activity_data,p,n,g.ledger]);_check(not Scheduler.complete(g,id,g.settle)["ok"] and Worker.digest([g.activity_data,p,n,g.ledger])==settled,"replay no additional reward")
	_check(g.ledger[id]["awarded"].has("player") and not g.ledger[id]["awarded"].has("npc_001"),"passive defender no fabricated reward")
	_check(_validate(g),"settled state validates")
	var malformed=g.activity_data.duplicate(true);malformed["seq"]={};_check(not Scheduler.validate_loaded(malformed,g.ids()),"malformed type rejected")
	_check(Scheduler.validate_loaded({},g.ids(),{"context":{"kind":"arena"}}),"old v4 save without scheduler valid")
	_check(not Scheduler.validate_loaded({},g.ids(),{"context":{"kind":"arena"},"session":null}),"old context-only preflight rejects malformed supplied session")
	_check(not Scheduler.validate_loaded({},g.ids(),{"context":{"kind":"arena"},"session":{"tactic_events":[]}}),"old unlinked supplied session rejects tactical field presence")
	_check(not Scheduler.validate_loaded({},g.ids(),{"context":{"kind":"arena","tournament":null}}),"old context-only preflight rejects tournament field presence")
	_check(not Scheduler.validate_loaded({},g.ids(),{"context":{"kind":"arena"},"tactic_plan":null}),"old context-only preflight rejects envelope tactic key presence")
	_check(not Scheduler.validate_loaded(g.activity_data,g.ids(),{"context":{"kind":"arena"}}),"context-only exception is limited to absent scheduler data")
	var rest=Scheduler.reserve_activity(g,"rest",{},["player"],{},15)
	_check(rest["ok"] and Scheduler.job(g,rest["job_id"])["duration_ms"]==900000,"rest exact 15 canonical minutes")
	_check(not Scheduler.reserve_activity(g,"equip",{},["player"],{},1)["ok"],"cannot equip while resting")
	_due(g)
	var packs=Scheduler.reserve_activity(g,"pack_open",{"escrow_id":"real test adapter"},["player"],{},4)
	_check(packs["ok"] and Scheduler.job(g,packs["job_id"])["duration_ms"]==4000,"bulk pack four interaction seconds")
	_check(not g.ledger.has(packs["job_id"]),"noncombat receipt only at end")
	_due(g);_check(g.ledger.has(packs["job_id"]) and _validate(g),"noncombat receipt once")
	print("SCHEDULER ATOMIC PASS checks=",checks," failures=",failures)
func _manual()->void:
	var auto=Fixture.new(81920,4);var human=Fixture.new(81920,4);var timeout=Fixture.new(81920,4)
	var a=_reserve(auto,"dungeon",_side(auto,0,1),[Combat.enemy(0,1)],12,false,true)
	var m=_reserve(human,"dungeon",_side(human,0,1),[Combat.enemy(0,1)],12,true,true)
	var t=_reserve(timeout,"dungeon",_side(timeout,0,1),[Combat.enemy(0,1)],12,true,true)
	_check(a["ok"] and m["ok"] and t["ok"],"actual same seeded auto/manual combat reserved")
	for pair in [[auto,a],[human,m],[timeout,t]]:_check(Scheduler.resolve_batch(pair[0],[pair[1]["job_id"]],1)["ok"],"compute actual session")
	var auto_job=Scheduler.job(auto,a["job_id"]);var original=Scheduler.job(human,m["job_id"])
	_check(auto_job["combat_seed"]==original["combat_seed"],"manual auto same assigned local seed")
	_check(not Scheduler.manual_step(human,m["job_id"],1,"basic")["ok"],"no input before actual turn")
	var steps=0
	while Scheduler.job(human,m["job_id"])["status"]!="timed" and steps<400:
		var j=Scheduler.job(human,m["job_id"]);human.stamp(j["due_ms"])
		_check(Scheduler.activate_manual_turn(human,m["job_id"])["ok"],"exact actual initiative choice due")
		var choice=Scheduler.manual_choice(human,m["job_id"])
		_check(choice.get("waiting",false),"actual legal options")
		var state_before=Worker.digest(human.activity_data)
		_check(not Scheduler.manual_step(human,m["job_id"],999,"fake_skill")["ok"] and Worker.digest(human.activity_data)==state_before,"illegal manual selection no RNG/timer mutation")
		_check(Scheduler.manual_step(human,m["job_id"],int(choice["recommended_target"]),str(choice["recommended_skill"]))["ok"],"actual recommended legal decision")
		steps+=1
	var manual_job=Scheduler.job(human,m["job_id"])
	_check(manual_job["status"]=="timed" and manual_job["end_ms"]==auto_job["end_ms"] and manual_job["duration_ms"]==auto_job["duration_ms"] and manual_job["result"]==auto_job["result"],"identical choices manual/auto exact canonical time and outcome")
	var tj=Scheduler.job(timeout,t["job_id"]);timeout.stamp(tj["due_ms"]);_check(Scheduler.activate_manual_turn(timeout,t["job_id"])["ok"],"manual grace begins at actual choice time")
	var waiting=Scheduler.job(timeout,t["job_id"])
	_check(waiting["deadline_ms"]-waiting["turn_ms"]==60000 and Scheduler.is_busy(timeout,"player"),"exact 60 simulated seconds, player occupied")
	_check(not Scheduler.manual_auto(timeout,t["job_id"],true)["ok"],"cannot time out early")
	var copy=bytes_to_var(var_to_bytes(timeout.activity_data));timeout.activity_data=copy
	_check(_validate(timeout),"manual wait persisted exact deadline")
	var changed=timeout.activity_data.duplicate(true);changed["jobs"][t["job_id"]]["deadline_ms"]+=1
	_check(not Scheduler.validate_loaded(changed,timeout.ids()),"forged manual deadline rejected")
	timeout.stamp(waiting["deadline_ms"]);_check(Scheduler.manual_auto(timeout,t["job_id"],true)["ok"],"actual auto fallback exactly at 60 sec")
	var timeout_job=Scheduler.job(timeout,t["job_id"])
	_check(timeout_job["end_ms"]==auto_job["end_ms"]+60000 and timeout_job["result"]==auto_job["result"] and timeout_job["manual_wait_ms"]==60000,"thinking extends occupied time but never changes same auto result")
	for pair in [[auto,a],[human,m],[timeout,t]]:
		_due(pair[0]);_check(pair[0].ledger.has(pair[1]["job_id"]) and _validate(pair[0]),"one actual completion after manual/auto")
		_check(pair[0].ledger[pair[1]["job_id"]]["restore_speed"]==20,"restore player's previous global speed supplied to Game")
	print("SCHEDULER MANUAL steps=",steps," combat_ms=",auto_job["duration_ms"]," timeout_end_ms=",timeout_job["end_ms"]," checks=",checks," failures=",failures)
func _legacy()->void:
	var g=Fixture.new(82021,4);g.get_actor("player")["energy"]=88.0 # test fixture: old manual journal already paid 12
	var rng=RandomNumberGenerator.new();rng.seed=70819
	var session=Combat.begin_battle(_side(g,0,1),[Combat.enemy(0,1)],rng,["player"],true,"normal",[],{},1)
	var copied=session.duplicate(true);var actual=Combat.battle_auto(copied)
	g.stamp(90000)
	var r=Scheduler.adopt_legacy_manual(g,"dungeon",{"kind":"dungeon","old_receipt":"old:1"},session,{"player":12})
	_check(r["ok"] and g.get_actor("player")["energy"]==88.0,"legacy manual preserves exact precharged energy and session")
	var id:String=r["job_id"];var j=Scheduler.job(g,id)
	_check(j["session"]==session and j["due_ms"]==150000 and j["combat_seed"]==session["rng_seed"] and _validate(g),"old logical progress migrated without retroactive delay or reroll")
	g.stamp(j["deadline_ms"]);_check(Scheduler.manual_auto(g,id,true)["ok"],"legacy deterministic auto continuation")
	var ended=Scheduler.job(g,id)
	_check(ended["result"]==actual and ended["end_ms"]==90000+60000+Scheduler.duration_ms(actual)-Scheduler.duration_ms(session),"legacy remaining canonical duration only")
	_due(g);_check(g.ledger.has(id) and _validate(g),"legacy settlement exactly once")
func _run_all(workers:int,quantum:int)->String:
	var g=Fixture.new(978188,100)
	var starts=[]
	starts.append(_reserve(g,"dungeon",_side(g,0,1),[Combat.enemy(0,1)],12))
	starts.append(_reserve(g,"tower",_side(g,1,1),[Combat.tower_enemy(1)],15))
	starts.append(_reserve(g,"boss",_side(g,2,1),[Combat.world_boss(5)],20))
	starts.append(_reserve(g,"arena",_side(g,3,1),_side(g,4,1),10))
	starts.append(_reserve(g,"party_dungeon",_side(g,5,3),Combat.party_encounter(0,1),15))
	starts.append(_reserve(g,"team_arena_2v2",_side(g,8,2),_side(g,10,2),10))
	starts.append(_reserve(g,"team_arena_5v5",_side(g,12,5),_side(g,17,5),10))
	starts.append(_reserve(g,"guild_raid",_side(g,22,5),[Combat.raid_boss({"id":0,"name":"QA raid","boss_name":"QA raid","level":5,"hp_scale":2.0,"attack_scale":1.0,"class_id":"warrior"})],20))
	starts.append(_reserve(g,"guild_war",_side(g,27,3),_side(g,30,3),15))
	starts.append(_reserve(g,"guild_mass_war",_side(g,33,30),_side(g,63,30),25))
	starts.append(_reserve(g,"party_dungeon",_side(g,93,2),Combat.party_encounter(0,2),15))
	starts.append(_reserve(g,"arena",_side(g,95,1),_side(g,96,1),10))
	_check(starts.all(func(r):return r.get("ok",false)),"all combat types actual snapshots accepted")
	if not starts.all(func(r):return r.get("ok",false)):
		print("START ERRORS ",starts.filter(func(r):return not r.get("ok",false)));return ""
	var ids:Array=starts.map(func(r):return r["job_id"]);ids.reverse()
	var started=Time.get_ticks_msec();var computed=Scheduler.resolve_batch(g,ids,workers)
	_check(computed["ok"],"actual combat worker batch "+str(computed.get("error","")))
	if not computed["ok"]:return ""
	_check(_validate(g),"all reserved jobs validate after computed")
	var all=Worker.digest(g.activity_data)
	var saved=bytes_to_var(var_to_bytes(g.activity_data));g.activity_data=saved
	_check(Worker.digest(g.activity_data)==all and _validate(g),"all pending timers/seeds persist exact")
	var bad=g.activity_data.duplicate(true);bad["jobs"][starts[0]["job_id"]]["result"]["winner"]=9
	_check(not Scheduler.validate_loaded(bad,g.ids()),"forged battle result rejected")
	bad=g.activity_data.duplicate(true);bad["busy"]["player"]=starts[1]["job_id"]
	_check(not Scheduler.validate_loaded(bad,g.ids()),"forged occupation rejected")
	# Same exact horizon; large enough for all real engine durations.
	_advance(g,300000,quantum)
	_check(g.activity_data["jobs"].is_empty() and g.activity_data["busy"].is_empty() and g.ledger.size()==12 and _validate(g),"all activity completion receipts exactly once, no busy leak")
	var digest=Worker.digest([g.activity_data,g.actors,g.ledger,g.order,g.rng.state,g.time_min])
	print("SCHEDULER MODES workers=",workers," actual=",computed.get("workers")," quantum_ms=",quantum," logical=",OS.get_processor_count()," jobs=",g.ledger.size()," elapsed_ms=",Time.get_ticks_msec()-started," digest=",digest," order=",g.order)
	return digest
func _initialize()->void:
	_atomic();_manual();_legacy()
	var serial=_run_all(1,3000)
	var four=_run_all(4,60000)
	var six=_run_all(6,10000)
	var twelve=_run_all(12,300000)
	var automatic=_run_all(0,60000)
	_check(not serial.is_empty() and serial==four and serial==six and serial==twelve and serial==automatic,"serial/4/6/12/auto exact receipts/RNG/actor save/time digest, fine/coarse/offline chunks")
	print("ACTIVITY SCHEDULER QA ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
