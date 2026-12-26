extends SceneTree
## Pure canonical rest/defense QA. Explicit small real actor fixtures plus a
## separate real 1000-NPC schedule projection (no synthetic levels, no user
## saves). World/Game/UI sleep event integration is tested by their owners.
const Physiology=preload("res://scripts/rest_physiology.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Economy=preload("res://scripts/economy.gd")
const Combat=preload("res://scripts/combat.gd")
const GameScript=preload("res://scripts/game.gd")
const World=preload("res://scripts/world.gd")
const M=60000
const H=60*M
const ORIGIN=18*H
class Fixture extends RefCounted:
	var time_min:float=0.0
	var time_scale:int=20
	var offline_catchup_active:bool=false
	var rng=RandomNumberGenerator.new()
	var activity_data:Dictionary={}
	var actors:Dictionary={}
	var ledger:Dictionary={}
	func _init(seed:int):
		rng.seed=seed
		for i in range(8):
			var id="player" if i==0 else "npc_%03d"%i
			var a={"id":id,"nick":id,"class_id":["warrior","mage","assassin","berserker"][i%4],"level":3,"energy":30.0,"energy_time":0.0,"combat_formation":"auto","online":true,"rating":1000,"wins":0,"losses":0,"history":[]}
			actors[id]=Economy.init_player(a,"f2p",rng)
	func get_actor(id:String)->Dictionary:return actors.get(id,{})
	func calendar_minutes()->float:return time_min+1080.0
	func _energy_value(a:Dictionary)->float:return minf(100.0,float(a.get("energy",100))+maxf(0.0,time_min-float(a.get("energy_time",time_min)))*2.0)
	func energy_of(a:Dictionary)->int:return floori(_energy_value(a)+.00001)
	func activity_physiology_enabled()->bool:return true
	func stamp(ms:int)->void:time_min=Scheduler.to_minutes(ms)
	func ids()->Dictionary:
		var result:Dictionary={}
		for id in actors:result[id]=true
		return result
	func settle(packet:Dictionary)->Dictionary:
		# Test adapter: actual Combat outcome and actual Economy active reward,
		# passive defender only rating/history. World/Game solo integration
		# must use their real production Elo/receipt policy.
		var id:String=packet["job_id"]
		if ledger.has(id):return {"ok":false,"error":"replay"}
		var result:Dictionary=packet["result"];var awarded:Array=[]
		if packet["kind"]=="arena":
			var attacker:String=packet["context"]["attacker"];var defender:String=packet["context"]["defender"]
			var a=get_actor(attacker);var d=get_actor(defender);var won=bool(result["won"]);var delta=16 if won else -16
			a["rating"]+=delta;d["rating"]-=delta;a["wins" if won else "losses"]+=1;d["losses" if won else "wins"]+=1
			a["history"].append({"receipt":id,"won":won});d["history"].append({"receipt":id,"won":not won})
			var local_rng=RandomNumberGenerator.new();local_rng.seed=int(packet["reward_seed"])
			Economy.grant_rewards(a,20 if won else 4,25 if won else 6,{},local_rng);awarded.append(attacker)
		ledger[id]={"tick":packet["ended_ms"],"kind":packet["kind"],"awarded":awarded,"passive":packet.get("passive_ids",[]),"result":Worker.digest(result)}
		return {"ok":true}
var failures:int=0
var checks:int=0
func ck(condition:bool,message:String)->void:
	checks+=1
	if not condition:failures+=1;push_error(message)
func valid(g:Fixture)->bool:return Scheduler.validate_loaded(g.activity_data,g.ids(),{},Scheduler.now_ms(g))
func _logic()->void:
	var initial=Physiology.initial(0,ORIGIN,"awake")
	var awake=Physiology.project(initial,16*H,ORIGIN)
	ck(awake["load_half_ms"]==Physiology.MAX_LOAD_HALF and awake["day"]==1 and awake["awake_today_ms"]==10*H,"16h actual wake cap across midnight, no arbitrary reset")
	ck(Physiology.view(awake,16*H,ORIGIN)["can_active"]==false,"transparent high awake debt")
	var short=Physiology.transition(awake,16*H,ORIGIN,"rest")
	var after_short=Physiology.project(short,16*H+15*M,ORIGIN)
	ck(after_short["load_half_ms"]==Physiology.MAX_LOAD_HALF-15*M,"15 min actual short rest only 7.5 min recovery")
	var six_short=Physiology.project(short,22*H,ORIGIN)
	ck(six_short["load_half_ms"]==26*H and six_short["long_rest_count"]==0,"chained six hours short rests recover only three hours, not long-credit exploit")
	var off=Physiology.transition(awake,16*H,ORIGIN,"off_duty")
	var before_six=Physiology.project(off,22*H-1,ORIGIN)
	ck(before_six["load_half_ms"]==26*H+1 and before_six["long_rest_count"]==0,"no early long-rest credit at 5h59m59.999")
	var true_long=Physiology.project(off,22*H,ORIGIN)
	ck(true_long["load_half_ms"]==2*H and true_long["long_rest_count"]==1 and true_long["last_long_rest_ms"]==22*H,"genuine six-hour 2.5x rest resets fifteen hours debt")
	var seven=Physiology.project(off,23*H,ORIGIN)
	ck(seven["load_half_ms"]==0 and seven["long_rest_count"]==1,"seven hours rest fully recovers with no banked bonus")
	var slept=Physiology.transition(awake,16*H,ORIGIN,"sleep")
	var completed=Physiology.finish_sleep(slept,22*H,ORIGIN,true)
	ck(completed["load_half_ms"]==true_long["load_half_ms"] and completed["sleep_completions"]==1,"actual sleep same recovery as actual offline long rest")
	var fragmented=off
	for at in range(16*H+1700,23*H,1700):fragmented=Physiology.project(fragmented,at,ORIGIN)
	fragmented=Physiology.project(fragmented,23*H,ORIGIN)
	ck(fragmented==seven,"fine live / large offline equivalent exact integer debt, dates and long rest threshold")
	# Short sleep repeatedly interrupted by wake cannot earn long credit.
	var interrupted=awake;var at=16*H
	for i in 6:
		interrupted=Physiology.transition(interrupted,at,ORIGIN,"sleep");at+=5*M;interrupted=Physiology.finish_sleep(interrupted,at,ORIGIN,false)
		interrupted=Physiology.transition(interrupted,at,ORIGIN,"awake");at+=M;interrupted=Physiology.project(interrupted,at,ORIGIN)
	ck(interrupted["long_rest_count"]==0 and interrupted["sleep_completions"]==0 and interrupted["load_half_ms"]==Physiology.MAX_LOAD_HALF-18*M,"interrupted five-minute sleep spam can't obtain long bonus")
	ck(Scheduler.noncombat_duration_ms("pack_open",10000)==10000000 and Scheduler.noncombat_duration_ms("pack_open",10001)==-1 and Scheduler.noncombat_duration_ms("pack_open",0)==-1,"exact 10000 bulk count hard limit, no silent clamp")
	ck(Scheduler.noncombat_duration_ms("rest",5)==5*M and Scheduler.noncombat_duration_ms("rest",15)==15*M and Scheduler.noncombat_duration_ms("rest",4)==-1 and Scheduler.noncombat_duration_ms("rest",16)==-1,"exact short rest range")
	ck(Scheduler.noncombat_duration_ms("sleep",360)==360*M and Scheduler.noncombat_duration_ms("sleep",480)==480*M and Scheduler.noncombat_duration_ms("sleep",359)==-1 and Scheduler.noncombat_duration_ms("sleep",481)==-1,"exact sleep six to eight hours range")
func _arena(g:Fixture,attacker:String,defender:String)->Dictionary:
	return Scheduler.reserve_combat(g,"arena",{"kind":"arena","passive_defense":true,"attacker":attacker,"defender":defender},[g.get_actor(attacker)],[g.get_actor(defender)],{attacker:10},{"passive_ids":[defender],"detailed":true})
func _finish(g:Fixture,until:int,quantum:int)->void:
	while Scheduler.now_ms(g)<until:
		var boundary=mini(until,Scheduler.now_ms(g)+quantum)
		while Scheduler.next_due_ms(g)>=0 and Scheduler.next_due_ms(g)<=boundary:
			var due_ms=Scheduler.next_due_ms(g);g.stamp(due_ms)
			var due=Scheduler.due_jobs(g,due_ms)
			for event in due:
				if event["event"]!="complete":ck(false,"unexpected uncomputed job");return
				var r=Scheduler.complete(g,event["job_id"],g.settle);ck(r["ok"],"exact canonical completion: "+str(r.get("error","")))
				if not r["ok"]:return
				if r["released_defense_ids"].size()>0:
					for aid in r["released_defense_ids"]:ck(not aid in r["restored_actor_ids"],"passive completion never wakes active sleeping actor")
		g.stamp(boundary)
func _sleep_defense_run(quantum:int,workers:int)->String:
	var g=Fixture.new(557118)
	for id in g.actors:ck(Scheduler.transition_presence(g,id,true)["ok"],"actual fresh online actor presence")
	# Identical canonical online timeline for human and NPC, no timing cheats.
	g.stamp(16*H)
	var human=Scheduler.physiology_view(g,"player");var npc=Scheduler.physiology_view(g,"npc_001")
	ck(human==npc and not human["can_active"],"human/NPC identical transparent active wake gate")
	# Fresh actual other attackers spent same online time; give them real
	# independent off-duty hours (not stats edits), so they can fight.
	# Use two reserved rest jobs for the exhausted actors to prove shared rule.
	var denied=Scheduler.reserve_activity(g,"pack_open",{},["player"],{},1)
	ck(not denied["ok"],"exhausted player active action denied")
	ck(not Scheduler.reserve_activity(g,"pack_open",{},["npc_001"],{},1)["ok"],"same exhausted NPC active action denied")
	var b0=Worker.digest([g.activity_data,g.actors]);var s=Scheduler.reserve_activity(g,"sleep",{},["player"],{},420)
	ck(s["ok"] and Scheduler.rollback_start(g,s["job_id"]) and Worker.digest([g.activity_data,g.actors])==b0,"failed durable sleep start rollback exact physiology and locks")
	# Actual planned sleep starts for same duration, actor natural energy regen
	# remains Game's formula, no instant reward from scheduler.
	var sleep1=Scheduler.reserve_activity(g,"sleep",{},["player"],{},420)
	var sleep2=Scheduler.reserve_activity(g,"sleep",{},["npc_001"],{},420)
	ck(sleep1["ok"] and sleep2["ok"] and valid(g),"real independent seven-hour sleep reservations")
	# Two separate actors take real off-duty time starting now. Their initial
	# debt is the same; after 6h their remaining 1h debt permits active combat.
	g.actors["npc_002"]["online"]=false;g.actors["npc_003"]["online"]=false
	Scheduler.transition_presence(g,"npc_002",false);Scheduler.transition_presence(g,"npc_003",false)
	g.stamp(22*H);g.actors["npc_002"]["online"]=true;g.actors["npc_003"]["online"]=true
	Scheduler.transition_presence(g,"npc_002",true);Scheduler.transition_presence(g,"npc_003",true)
	ck(Scheduler.physiology_view(g,"npc_002")["can_active"],"actual six-hour off-duty restores enough debt")
	var unpaid=Scheduler.reserve_combat(g,"arena",{"passive_defense":true},[g.get_actor("npc_002")],[g.get_actor("player")],{},{"passive_ids":["player"]})
	ck(not unpaid.get("ok",false),"passive defense never permits free active attacker")
	var defense=_arena(g,"npc_002","player")
	ck(defense["ok"] and Scheduler.active_busy(g,"player") and Scheduler.is_defense_busy(g,"player") and Scheduler.busy_job(g,"player")==sleep1["job_id"],"sleeping real player passive defense independent lock; sleep end unchanged")
	ck(not _arena(g,"npc_003","player")["ok"],"second simultaneous defense rejected")
	ck(not _arena(g,"player","npc_003")["ok"],"sleeping/passively defending owner cannot simultaneously initiate attack")
	ck(not _arena(g,"npc_003","npc_002")["ok"],"passive defense target already actively fighting rejected")
	var start_def_energy=g.actors["player"]["energy"];var gold=g.actors["player"]["gold"];var xp=g.actors["player"]["xp_earned"]
	var j=Scheduler.job(g,defense["job_id"])
	ck(j["passive_ids"]==["player"] and j["costs"]["player"]==0 and not j["physiology_after"].has("player"),"passive real gear snapshot no cost or physiology mutation")
	ck(Scheduler.resolve_batch(g,[defense["job_id"]],workers)["ok"] and valid(g),"sleep plus actual passive battle pending save valid")
	var copied=bytes_to_var(var_to_bytes(g.activity_data));g.activity_data=copied;ck(valid(g),"sleep and independent passive defense roundtrip")
	var forged=copied.duplicate(true);forged["busy"]["player"]=defense["job_id"]
	ck(not Scheduler.validate_loaded(forged,g.ids(),{},Scheduler.now_ms(g)),"forged passive/active lock collision rejected")
	var due=Scheduler.job(g,defense["job_id"])["end_ms"]
	_finish(g,due,quantum)
	ck(Scheduler.active_busy(g,"player") and not Scheduler.is_defense_busy(g,"player") and Scheduler.busy_job(g,"player")==sleep1["job_id"],"passive completion leaves real sleep occupied")
	ck(Scheduler.physiology_view(g,"player")["mode"]=="sleep" and g.actors["player"]["energy"]==start_def_energy and g.actors["player"]["gold"]==gold and g.actors["player"]["xp_earned"]==xp,"defender no active energy charge/reward/sleep interruption")
	ck(g.actors["player"]["history"].size()==1 and int(g.actors["player"]["rating"])+int(g.actors["npc_002"]["rating"])==2000,"actual passive outcome Elo/history only, zero-sum")
	_finish(g,23*H,quantum)
	ck(not Scheduler.is_busy(g,"player") and not Scheduler.is_busy(g,"npc_001") and valid(g),"actual sleep jobs release exact seven-hour boundary")
	var h=Scheduler.physiology_view(g,"player");var n=Scheduler.physiology_view(g,"npc_001")
	ck(h==n and h["sleep_completions"]==1 and h["load_half_ms"]==0 and h["mode"]=="awake","equal player/NPC full actual sleep recovery")
	ck(g.energy_of(g.actors["player"])==100 and g.energy_of(g.actors["npc_001"])==100,"energy recovery only actual Game clock, no sleep reward")
	return Worker.digest([g.activity_data,g.actors,g.ledger,g.time_min])
func _other_order()->void:
	var g=Fixture.new(83211)
	var unpaid=Scheduler.reserve_combat(g,"arena",{"passive_defense":true},[g.get_actor("npc_002")],[g.get_actor("player")],{},{"passive_ids":["player"]})
	ck(not unpaid.get("ok",false),"passive defense never permits free active attacker")
	var defense=_arena(g,"npc_002","player")
	ck(defense["ok"] and not Scheduler.active_busy(g,"player") and Scheduler.is_defense_busy(g,"player"),"passive defense is not active actor action")
	var sleep=Scheduler.reserve_activity(g,"sleep",{},["player"],{},360)
	ck(sleep["ok"] and Scheduler.active_busy(g,"player") and Scheduler.is_defense_busy(g,"player"),"sleep can start during independent saved passive defense")
	ck(Scheduler.resolve_batch(g,[defense["job_id"]],1)["ok"],"canonical defense result actual")
	_finish(g,5*M,3000)
	ck(Scheduler.interrupt_sleep(g,sleep["job_id"])["ok"],"explicit early wake counts only actual five minutes, not six hours")
	_finish(g,5*M+1,3000)
	ck(valid(g) and Scheduler.physiology_view(g,"player")["sleep_completions"]==0 and not Scheduler.is_busy(g,"player"),"early wake no long-rest completion credit")
	ck(Scheduler.validate_loaded({},g.ids()) and Scheduler.validate_loaded({"version":1,"seq":0,"rng_seed":1,"rng_state":1,"jobs":{},"busy":{},"receipts":[],"last_completed_ms":-1},g.ids()),"old absent physiology and defense data accepted")
func _actual_schedules()->void:
	# Real Game construction and actual NPC chronotypes/windows, not a
	# fabricated population or a claim that World sleep adapters are wired.
	var g=GameScript.new();g.save_enabled=false
	ck(g.create_character("QA rest","0".to_int(),"warrior","QA real 1000 schedules","f2p",170321)["ok"],"real seeded 1000 actor world created")
	var eligible=0;var min_duration=480;var max_duration=0;var rich=0;var poor=0;var choices:Dictionary={};var checksum:Dictionary={}
	for actor in g.npcs:
		var earliest:float=maxf(0.0,float(actor.get("session_end",0))) if bool(actor.get("online",false)) else 0.0
		var found:Dictionary={}
		# Find an actual natural gap before a future actual login window.
		for j in range(24):
			var window=World._next_window(g,actor,earliest)
			var next:float=window["start"]
			if not is_finite(next):break
			if next-earliest>=360.0:
				var length=mini(480,floori(next-earliest));found={"start":earliest,"duration":length,"next_login":next};break
			earliest=maxf(earliest+0.1,float(window["end"])+0.01)
		if found.is_empty():continue
		eligible+=1;min_duration=mini(min_duration,int(found["duration"]));max_duration=maxi(max_duration,int(found["duration"]))
		ck(float(found["start"])+float(found["duration"])<=float(found["next_login"])+.0001,"actual actor natural sleep gap does not overlap scheduled login")
		var start=Scheduler.to_ms(float(found["start"]));var end=start+int(found["duration"])*M
		var projection=Physiology.initial(maxi(0,start-16*H),ORIGIN,"awake")
		projection=Physiology.transition(projection,start,ORIGIN,"sleep")
		var sleep=Physiology.finish_sleep(projection,end,ORIGIN,true)
		ck(Physiology.valid(sleep,end) and sleep["sleep_completions"]==1,"actual actor schedule projected via same canonical physiology")
		if int(actor.get("budget",0))>=10000:rich+=1
		else:poor+=1
		var id:String=actor["id"];choices[id]=found;checksum[id]=sleep["load_half_ms"]
	ck(g.npcs.size()==1000 and eligible==1000,"all real NPC schedules offer a legitimate long-rest gap within horizon")
	print("REAL NPC SCHEDULE PROJECTION eligible=",eligible," rich=",rich," others=",poor," natural_duration_min=",min_duration," max=",max_duration," digest=",Worker.digest([choices,checksum]))
	g.free()
func _initialize()->void:
	_logic();_other_order()
	var one=_sleep_defense_run(3000,1);var fast=_sleep_defense_run(300000,4);var offline=_sleep_defense_run(7*H,0)
	ck(not one.is_empty() and one==fast and one==offline,"same actual sleep/passive combat receipts, physiology, gear and RNG across fine/fast/offline chunks")
	_actual_schedules()
	print("REST PHYSIOLOGY QA ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures," digest=",one)
	quit(0 if failures==0 else 1)
