extends SceneTree
const GameScript=preload("res://scripts/game.gd")
const Arena=preload("res://scripts/team_arena.gd")
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
const World=preload("res://scripts/world.gd")
const Relations=preload("res://scripts/world_relations.gd")

# This adapter exercises the isolated production module before Game wiring;
# actor fixtures are actual Game-produced actors and Combat/Economy are real.
# No scene is loaded and saves are disabled from creation onward.
class Harness extends RefCounted:
	var real:Node
	var team_arena_data:Dictionary={}
	var receipts:Dictionary={}
	var fail_charge:String=""
	func _init(seed:int):
		real=GameScript.new();real.save_enabled=false
		real.create_character("Arena QA",0,"warrior","QA arena","f2p",seed)
	func _get(key:StringName)->Variant:return real.get(key)
	func _set(key:StringName,value:Variant)->bool:real.set(key,value);return true
	func get_actor(id:String)->Dictionary:return real.get_actor(id)
	func calendar_minutes()->float:return real.calendar_minutes()
	func energy_of(a:Dictionary)->int:return real.energy_of(a)
	func actor_in_manual_battle(id:String)->bool:return real.actor_in_manual_battle(id)
	func _consume_energy(a:Dictionary,kind:String)->bool:
		if str(a["id"])==fail_charge:return false
		return real._consume_energy(a,kind)
	func record_battle_stats(result:Dictionary,kind:String,receipt_id:String)->void:
		assert(not receipts.has(receipt_id))
		receipts[receipt_id]=result.duplicate(true);real.record_battle_stats(result,kind,receipt_id)
	func _new_activity_receipt(a:Dictionary,kind:String)->String:return real._new_activity_receipt(a,kind)
	func notify_reward(a:Dictionary,reward:Dictionary)->void:real.notify_reward(a,reward)
	func add_event(category:String,message:String)->void:real.add_event(category,message)
	func dispose()->void:real.free()

var failures:int=0
func _check(condition:bool,message:String)->void:
	if not condition:failures+=1;push_error(message)
func _fixture(g,a:Dictionary)->void:
	a["online"]=true;a["break_until"]=0.0;a["energy"]=100.0;a["energy_time"]=g.time_min
	a["session_end"]=g.time_min+1000;a["schedule"]={"windows":[{"start":0.0,"duration":1440.0}],"week_mask":127}
func _set_hour(g,h:int)->void:g.time_min=float(h*60)-float(g.real.clock_origin_min)+1440.0
func _team(g,size:int,leader:Dictionary,others:Array,name:String)->String:
	var made=Arena.create(g,leader,size,name)
	_check(made.get("ok",false),"create real team: "+str(made.get("error","")))
	if not made.get("ok",false):return ""
	for a in others:
		var add=Arena.recruit(g,leader,size,str(a["id"]))
		_check(add.get("ok",false),"recruit real member: "+str(add.get("error","")))
	return str(made["team_id"])
func _validate(g)->bool:
	var ids:Dictionary={"player":true}
	for a in g.npcs:ids[a["id"]]=true
	return Arena.validate_loaded(g.team_arena_data,ids,g.manual_pending)
func _pair(g,size:int)->Array:
	var left:Array=[];var right:Array=[]
	for i in range(size-1):left.append(g.npcs[i])
	for i in range(size-1,size*2-2):right.append(g.npcs[i])
	return [_team(g,size,g.player,left,"QA left"),_team(g,size,g.npcs[size*2-2],right,"QA right")]
func _setup(g)->void:
	_set_hour(g,18)
	_fixture(g,g.player)
	for i in range(10):_fixture(g,g.npcs[i])
func _rating(g,size:int,id:String)->int:return int(g.team_arena_data["teams"][str(size)][id]["rating"])
func _rows(g,size:int,id:String)->Dictionary:return g.team_arena_data["teams"][str(size)][id]
func _assert_results(g,r:Dictionary,size:int,ids:Array)->void:
	_check(r.get("ok",false),"actual combat result: "+str(r.get("error","")))
	if not r.get("ok",false):return
	_check(r["team_mode"] and r["left_size"]==size and r["right_size"]==size and r["contributions"].size()==size*2,"same actual Combat team engine")
	_check(_rating(g,size,ids[0])+_rating(g,size,ids[1])==2000,"zero-sum Elo")
	var a=_rows(g,size,ids[0]);var b=_rows(g,size,ids[1]);var x=a["history"][-1];var y=b["history"][-1]
	_check(x["receipt"]==y["receipt"] and x["won"]!=y["won"] and x["delta"]==-y["delta"],"mirrored honest history")
	_check(g.receipts.has(r["receipt"]) and r["kind"]==Arena.kind(size),"one actual independent stats receipt")
	_check(_validate(g),"settled state validates")
func _run_focus()->void:
	var g=Harness.new(549813);_setup(g)
	var ids2=_pair(g,2);var left2=_rows(g,2,ids2[0]);var right2=_rows(g,2,ids2[1])
	_check(not Arena.create(g,g.player,3,"bad")["ok"] and not Arena.create(g,g.player,2,"duplicate")["ok"],"only exact modes, one membership per format")
	_check(not Arena.recruit(g,g.player,2,"ghost")["ok"] and not Arena.recruit(g,g.player,2,g.npcs[0]["id"])["ok"],"no ghost or duplicate participant")
	_check(not Arena.approve_defense(g,g.player,2,["player","player"])["ok"],"duplicate defense blocked")
	_check(not Arena.approve_defense(g,g.player,2,["player","ghost"])["ok"],"nonmember defense blocked")
	_check(not Arena.schedule(g,g.player,2,24,1)["ok"] and not Arena.schedule(g,g.player,2,18,18)["ok"],"illegal schedule rejected")
	_check(Arena.approve_defense(g,g.npcs[2],2,right2["members"],["front","back"])["ok"],"real approved defense")
	for id in right2["members"]:g.get_actor(id)["online"]=false
	_check(not Arena.run_match(g,g.player,2,ids2[1],false)["ok"],"active match requires real online opponents")
	var before=g.real.energy_of(g.player);var solo=[g.player["rating"],g.player["wins"],g.player["losses"]]
	var defender=g.get_actor(right2["members"][0]);var defender_gold=defender["gold"];var defender_energy=g.energy_of(defender)
	var snapshot=var_to_bytes(g.team_arena_data)
	g.fail_charge=str(g.npcs[0]["id"])
	_check(not Arena.run_match(g,g.player,2,ids2[1],true)["ok"] and snapshot==var_to_bytes(g.team_arena_data) and g.energy_of(g.player)==before,"atomic failed energy reservation")
	g.fail_charge=""
	var r=Arena.run_match(g,g.player,2,ids2[1],true);_assert_results(g,r,2,ids2)
	_check(g.energy_of(g.player)==before-10 and defender["gold"]==defender_gold and g.energy_of(defender)==defender_energy,"only actual attacking roster energy/rewards, offline defense untouched")
	_check([g.player["rating"],g.player["wins"],g.player["losses"]]==solo,"solo Elo and history untouched")
	_check(not Arena.run_match(g,g.player,2,ids2[1],true)["ok"],"repeat cooldown and no duplicate gains")
	# Separate size uses same actors without mixing rating or memberships.
	g.time_min+=60.0;_setup(g);g.time_min+=60.0
	var ids5=_pair(g,5);var left5=_rows(g,5,ids5[0]);var right5=_rows(g,5,ids5[1])
	_check(_rating(g,5,ids5[0])==1000 and _rating(g,2,ids2[0])!=1000,"independent mode ranking")
	_check(not Arena.run_match(g,g.player,5,ids5[1],false)["ok"],"5v5 waits for common approved window")
	_check(not Arena.schedule(g,g.npcs[0],5,18,20)["ok"],"only captain proposes schedule")
	_check(Arena.schedule(g,g.player,5,18,20)["ok"] and left5["schedule"]["approved"],"real schedule mutual approval")
	_check(Arena.schedule(g,g.npcs[8],5,18,20)["ok"] and right5["schedule"]["approved"],"rival agreed schedule")
	var reserved=[{"reserved":true,"time_min":g.time_min,"calendar_min":g.calendar_minutes(),"state":"planned"}]
	var alternatives=Arena._calendar_rows(g,left5,reserved)
	_check(not alternatives.is_empty() and not alternatives[0]["conflict"] and float(alternatives[0]["time_min"])>=g.time_min+15.0,"choose alternate agreed half-hour around real reserved guild plan")
	var d=Arena.approve_defense(g,g.player,5,left5["members"],["auto","front","back","auto","front"])
	_check(d["ok"] and d["defense"]["approved"],"all actual members approve")
	var prepared=Arena.begin_manual(g,g.player,5,ids5[1],false)
	_check(prepared.get("ok",false),"real manual 5v5 begins: "+str(prepared.get("error","")))
	if prepared.get("ok",false):
		g.manual_pending={"context":prepared["context"],"session":prepared["session"]}
		_check(_validate(g),"pending journal valid")
		var journal=bytes_to_var(var_to_bytes(g.team_arena_data));var pending=bytes_to_var(var_to_bytes(g.manual_pending))
		g.team_arena_data=journal;g.manual_pending=pending
		_check(_validate(g),"pending roundtrip byte serialization")
		# A forged charge roster cannot later reward a nonparticipant; even an
		# otherwise identical amended manual context must be rejected before load.
		var altered=g.team_arena_data.duplicate(true);var altered_pending=g.manual_pending.duplicate(true)
		altered_pending["context"]["charged_ids"].append(g.npcs[9]["id"])
		altered["pending"][altered_pending["context"]["nonce"]]=altered_pending["context"].duplicate(true)
		var all_ids:Dictionary={"player":true}
		for a in g.npcs:all_ids[a["id"]]=true
		_check(not Arena.validate_loaded(altered,all_ids,altered_pending),"forged charge/reward journal rejected")
		var actual_seq:int=g.team_arena_data["match_seq"]
		g.team_arena_data["match_seq"]=actual_seq+2
		_check(_validate(g),"other NPC matches may advance sequence while manual session persists")
		g.team_arena_data["match_seq"]=actual_seq
		_check(not Arena.leave(g,g.npcs[0],5)["ok"] and not Arena.approve_defense(g,g.player,5,left5["members"])["ok"],"locked roster cannot mutate")
		var actual=Combat.battle_auto(g.manual_pending["session"])
		var fake=actual.duplicate(true);fake["winner"]=1-int(fake["winner"])
		var before_fake=var_to_bytes(g.team_arena_data)
		_check(not Arena.finish_manual(g,g.manual_pending["context"],fake)["ok"] and before_fake==var_to_bytes(g.team_arena_data),"fabricated result rejected atomically")
		var result=Arena.finish_manual(g,g.manual_pending["context"],actual)
		var replay=Arena.finish_manual(g,g.manual_pending["context"],actual)
		_check(not replay["ok"],"duplicate manual receipt rejected")
		g.manual_pending={};_assert_results(g,result,5,ids5)
		_check(Combat.power(g.player)>0,"canonical real player after match")
	g.time_min+=35.0
	var view_before=var_to_bytes(g.team_arena_data);var view=Arena.view(g,g.player,5)
	_check(view["ok"] and var_to_bytes(g.team_arena_data)==view_before,"view is read-only")
	var ghost=g.team_arena_data.duplicate(true);ghost["teams"]["5"][ids5[0]]["members"][0]="ghost"
	var actor_ids:Dictionary={"player":true}
	for a in g.npcs:actor_ids[a["id"]]=true
	_check(not Arena.validate_loaded(ghost,actor_ids,{}),"invalid ghost save rejected")
	var malformed=g.team_arena_data.duplicate(true);malformed["next_tick"]={"bad":true}
	_check(not Arena.validate_loaded(malformed,actor_ids,{}),"malformed type rejected without exception")
	_check(Arena.validate_loaded({},actor_ids,{}),"old additive v4 default")
	_check(Arena.leave(g,g.player,5)["ok"] and not Arena.create(g,g.player,5,"spam")["ok"],"departure cooldown and persistent history")
	_check(_rating(g,2,ids2[0])!=1000 and _validate(g),"5v5 leave does not alter duo")
	print("TEAM FOCUS receipts=",g.receipts.size()," duel_rating=",g.player["rating"]," failures=",failures)
	g.dispose()
func _run_parity()->void:
	var a=Harness.new(238112);var b=Harness.new(238112);_setup(a);_setup(b)
	var aa=_pair(a,2);var bb=_pair(b,2)
	var auto_r=Arena.run_match(a,a.player,2,aa[1],false)
	var p=Arena.begin_manual(b,b.player,2,bb[1],false)
	_check(auto_r["ok"] and p["ok"],"auto/manual prepared")
	if auto_r["ok"] and p["ok"]:
		b.manual_pending={"context":p["context"],"session":p["session"]}
		var engine=Combat.battle_auto(p["session"]);var manual=Arena.finish_manual(b,p["context"],engine)
		_check(manual["ok"] and auto_r["winner"]==manual["winner"] and auto_r["contributions"]==manual["contributions"] and auto_r["team_arena"]==manual["team_arena"],"manual-auto exact Combat parity")
	a.dispose();b.dispose()
func _run_consent()->void:
	var g=Harness.new(119833);_setup(g)
	var captain=g.npcs[0];var rival=g.npcs[1];var partner=g.npcs[2]
	var made=Arena.create(g,captain,2,"Friend captain")
	_check(made["ok"] and Arena.apply(g,g.player,2,made["team_id"])["ok"],"real player applies to NPC captain")
	var team=_rows(g,2,made["team_id"]);var target=_team(g,2,rival,[partner],"Defense challenger")
	var proposal=Arena.approve_defense(g,captain,2,team["members"],["front","back"])
	_check(proposal["ok"] and not proposal["defense"]["approved"] and proposal["defense"]["approved_by"]==[captain["id"]],"NPC must not consent for player")
	_check(not Arena.run_match(g,rival,2,made["team_id"],true)["ok"],"unapproved human defense cannot be attacked")
	_check(not Arena.approve_defense(g,g.player,2,team["members"],["auto","front"])["ok"],"member cannot silently replace proposed formation")
	_check(Arena.approve_defense(g,g.player,2,team["members"],["front","back"])["defense"]["approved"],"actual human defense consent")
	# Consumer contract from the shared directional guilt record. This is a
	# test-only ledger fixture; production reads actual proven Guild receipts.
	captain["relations"]={"player":{"loot_unfair_count":1,"loot_grievance":1.0,"trust":0.0}}
	Arena._relationship_willingness(g,team)
	_check(float(team["conflict"])==0.0,"one loot dispute does not create team conflict")
	captain["relations"]["player"]["loot_unfair_count"]=3
	Arena._relationship_willingness(g,team)
	_check(float(team["conflict"])>0.0 and "спора" in Arena._attack_reason(g,g.team_arena_data,team),"repeated actual shared dispute affects temporary willingness")
	captain["relations"]["player"]["loot_grievance"]=.15
	Arena._relationship_willingness(g,team)
	_check(Arena._attack_reason(g,g.team_arena_data,team).is_empty(),"shared reconciliation removes unwillingness")
	var rng=RandomNumberGenerator.new();rng.seed=200
	Arena._rare_exit(g,g.team_arena_data,team,rng)
	_check(team["members"].size()==2,"stable same pair after limited conflict")
	g.real.offline_catchup_active=true
	var gold=g.player["gold"];var energy=g.energy_of(g.player)
	var r=Arena.run_match(g,rival,2,made["team_id"],true)
	_assert_results(g,r,2,[target,made["team_id"]])
	_check(g.player["gold"]==gold and g.energy_of(g.player)==energy,"explicit offline hero defense, no fabricated active reward")
	g.dispose()
func _run_world()->void:
	var g=Harness.new(927181);var start=Time.get_ticks_msec()
	_check(g.npcs.size()==1000,"actual 1000 NPC population")
	var existing:Dictionary={};var arena_ms:int=0;var arena_peak:int=0
	for a in g.npcs:existing[a["id"]]=true
	# Actual World ticking supplies real actor availability and progression.
	# This isolated module harness calls Arena once per five world minutes.
	for i in range(72):
		g.time_min+=5.0;World.tick(g.real,5.0)
		var tick_start=Time.get_ticks_msec();Arena.tick(g,5.0)
		var elapsed=Time.get_ticks_msec()-tick_start;arena_ms+=elapsed;arena_peak=maxi(arena_peak,elapsed)
		if i%12==0:_check(_validate(g),"periodic actual world state validation")
	var counts:Array=[]
	for size in [2,5]:
		var teams=g.team_arena_data["teams"][str(size)];var played=0;var total=0
		for t in teams.values():
			played+=int(t["matches"]);total+=int(t["rating"])
			_check(not "player" in t["members"],"no automatic human enrollment")
			for id in t["members"]:_check(existing.has(id),"actual persistent NPC identity")
		_check(total==teams.size()*1000,"all team Elo conserved across actual world population")
		for book in g.team_arena_data["career"][str(size)].values():_check(book["departures"]==0,"short healthy sessions cause no random churn")
		counts.append({"size":size,"teams":teams.size(),"games":played/2})
	_check(_validate(g),"world final validation")
	_check(counts[0]["teams"]>0 and counts[1]["teams"]>0 and counts[0]["games"]>0 and counts[1]["games"]>0,"autonomous real teams and battles in both sizes")
	print("TEAM WORLD ",counts," receipts=",g.receipts.size()," ms=",Time.get_ticks_msec()-start," arena_ms=",arena_ms," peak_tick_ms=",arena_peak," failures=",failures)
	g.dispose()
func _initialize()->void:
	_run_focus();_run_parity();_run_consent();_run_world()
	print("TEAM ARENA QA ","PASS" if failures==0 else "FAIL", " failures=",failures)
	quit(0 if failures==0 else 1)
