extends SceneTree
# One deterministic combat-only integration fixture. Isolated actor dictionaries,
# real public legal battle choices, real damage/status events; no game save or RNG spoof.
const Combat=preload("res://scripts/combat.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
var checked:int=0
var failures:int=0

func _initialize()->void:_run.call_deferred()

func _ck(ok:bool,msg:String)->bool:
	checked+=1
	if not ok:
		failures+=1;printerr("FAIL BETA8_COMBAT ",msg)
	else:print("OK BETA8_COMBAT ",msg)
	return ok

func _rng(seed_value:int)->RandomNumberGenerator:
	var rng=RandomNumberGenerator.new();rng.seed=seed_value
	return rng

func _actor(id:String,cls:String,speed:float,attack:float,hp:float=5000.0,traits:Array=[])->Dictionary:
	return {"id":id,"nick":id,"class_id":cls,"level":1,"equipment":{},"traits":traits,
		"base_stats":{"hp":hp,"atk":attack,"matk":attack,"def":0.0,"speed":speed,"crit":0.0,"crit_dmg":1.5,"dodge":0.0,"lifesteal":0.0}}

func _controlled(team:Array)->Array:
	var ids:Array=[]
	for a in team:ids.append(a["id"])
	return ids

func _mixed(rule_version:int)->bool:
	# Faster weak caster gets a first application, stronger ally replaces it,
	# then the weak ally really hits again before the slow enemy's first turn.
	var team:Array=[_actor("weak_assassin","assassin",320.0,40.0),_actor("strong_assassin","assassin",300.0,200.0),
		_actor("weak_mage","mage",310.0,40.0,5000.0,["cinder"]),_actor("strong_mage","mage",290.0,200.0),
		_actor("fighter","warrior",250.0,80.0),_actor("berserker","berserker",230.0,90.0),_actor("archer","archer",270.0,70.0)]
	var target:int=team.size()
	var ctx:Dictionary=Combat.begin_battle(team,[_actor("slow_target","warrior",30.0,5.0,100000.0)],_rng(68281),_controlled(team),true,"normal",[],{},rule_version)
	if not _ck(bool(ctx.get("ok",false)),"real mixed fixture opens v%d"%rule_version):return false
	var seen:Dictionary={}
	for i in range(160):
		if bool(ctx.get("finished",false)):break
		var choice:Dictionary=Combat.battle_choice(ctx)
		if not bool(choice.get("waiting",false)):return _ck(false,"real waiting choice")
		var actor:int=int(choice["actor_index"])
		var step_no:int=int(ctx["fighters"][actor]["actions"])+1
		var skill:String="basic"
		for option in choice["skills"]:
			if str(option["id"])=="primary":skill="primary"
			elif str(option["id"])=="utility":skill="utility"
		var step:Dictionary=Combat.battle_step(ctx,target,skill)
		if not bool(step.get("ok",false)):return _ck(false,"legal mixed skill "+str(step))
		var foe:Dictionary=ctx["fighters"][target]
		if skill=="primary":
			if actor==0 and step_no==3:seen["weak_bleed_first"]=int(foe["bleed_source"])==0 and int(foe["bleed_damage"])==10
			if actor==1 and step_no==3:seen["strong_bleed"]=int(foe["bleed_source"])==1 and int(foe["bleed_damage"])==52
			if actor==0 and step_no==6:seen["weak_bleed_again"]=int(foe["bleed_source"])==(1 if rule_version==2 else 0) and int(foe["bleed_damage"])==(52 if rule_version==2 else 10)
			if actor==2 and step_no==3:seen["weak_burn_first"]=int(foe["burn_source"])==2 and int(foe["burn_damage"])==7
			if actor==3 and step_no==3:seen["strong_burn"]=int(foe["burn_source"])==3 and int(foe["burn_damage"])==36
			if actor==2 and step_no==6:seen["weak_burn_again"]=int(foe["burn_source"])==(3 if rule_version==2 else 2) and int(foe["burn_damage"])==(36 if rule_version==2 else 7)
		if int(foe["turns_taken"])>0:break
	var statuses_ok:bool=true
	for tag in ["weak_bleed_first","strong_bleed","weak_bleed_again","weak_burn_first","strong_burn","weak_burn_again"]:
		statuses_ok=_ck(bool(seen.get(tag,false)),"v%d actual %s"%[rule_version,tag]) and statuses_ok
	if rule_version==1:
		return _ck(not ctx.has("combat_ruleset") and not ctx["initial_units"][0].has("worn_slot_appearance"),"legacy live session has old shape") and statuses_ok
	var actual_ticks:Dictionary={}
	var kit:Dictionary={}
	for event in ctx["events"]:
		if event["kind"]=="dot" and int(event["target"])==target:actual_ticks[str(event["skill"])]=[int(event["actor"]),int(event["amount"])]
		if event["kind"]=="attack" and int(event["actor"])<target:
			var cls:String=team[int(event["actor"])]["class_id"]
			kit[cls+":"+str(event["skill"])]=true
	statuses_ok=_ck(actual_ticks.get("Кровотечение")==[1,52] and actual_ticks.get("Горение")==[3,36],"real first enemy turn credits exact strongest bleed and burn sources") and statuses_ok
	for cls in ["warrior","assassin","mage","berserker","archer"]:
		var names:Array=Combat.skills(cls)
		statuses_ok=_ck(kit.has(cls+":"+str(names[0]["name"])) and kit.has(cls+":"+str(names[1]["name"])),"real legal primary and utility: "+cls) and statuses_ok
	var target_state:Dictionary=ctx["fighters"][target]
	statuses_ok=_ck(not Combat._dot_refresh_allowed(target_state,"bleed",0,52,2) and Combat._dot_refresh_allowed(target_state,"bleed",1,52,2),"equal different-source cannot steal remaining effect; same-source can extend") and statuses_ok
	var copy:Dictionary=target_state.duplicate(true);copy["bleed_turns"]=2;copy["bleed_damage"]=52;copy["bleed_source"]=1
	statuses_ok=_ck(not Combat._dot_refresh_allowed(copy,"bleed",1,52,2) and not Combat._dot_refresh_allowed(copy,"bleed",1,51,2) and Combat._dot_refresh_allowed(copy,"bleed",2,53,2),"no equal duration refresh or weaker hit; strictly stronger replaces") and statuses_ok
	print("BETA8_COMBAT_MIXED actual_tick_sources=",actual_ticks," legal_kits=",kit.size()," version=",rule_version)
	return statuses_ok

func _shield_only()->bool:
	var team:Array=[_actor("shield_mage","mage",320.0,20.0)]
	var ctx:Dictionary=Combat.begin_battle(team,[_actor("bulwark","warrior",30.0,1.0,100000.0,["bulwark"])],_rng(7019),_controlled(team),true,"normal",[],{},2)
	if not bool(ctx.get("ok",false)):return _ck(false,"shield fixture opens")
	for i in range(2):
		if not Combat.battle_step(ctx,1,"basic").get("ok",false):return _ck(false,"shield fixture basic")
	var foe:Dictionary=ctx["fighters"][1]
	var before_hp:int=int(foe["hp"])
	var before_state:String=Worker.digest(ctx)
	var plain:Dictionary=Combat._action_value(ctx,0,1,"primary",1,1,Vector2.ZERO)
	var held:Dictionary=ctx.duplicate(true)
	held["fighters"][1]["burn_turns"]=2;held["fighters"][1]["burn_damage"]=100;held["fighters"][1]["burn_source"]=0
	var no_refresh:Dictionary=Combat._action_value(held,0,1,"primary",1,1,Vector2.ZERO)
	if not _ck(plain["score"]==no_refresh["score"] and Worker.digest(ctx)==before_state,"shield-only forecast has no periodic gain; no mutation"):return false
	if not Combat.battle_step(ctx,1,"primary").get("ok",false):return _ck(false,"real shielded primary legal")
	return _ck(int(foe["hp"])==before_hp and int(foe["burn_turns"])==0 and int(ctx["fighters"][0]["burns"])==0 and int(ctx["fighters"][0]["shield_damage"])>0,"real shield-only primary absorbs but never applies burn")

func _compact_aim()->bool:
	# Minimum mass threshold for compact event rows, one genuine kill only.
	# Every fixture identity is unique; no scene or fake replay rows injected.
	var team:Array=[_actor("aim_archer","archer",320.0,15.0),_actor("killing_ally","warrior",130.0,360.0)]
	for i in range(11):team.append(_actor("slow_support_%d"%i,"mage",30.0,2.0))
	var marked:Dictionary=_actor("marked","mage",30.0,2.0,180.0);marked["combat_formation"]="front"
	var spare:Dictionary=_actor("spare","mage",30.0,2.0,2000.0);spare["combat_formation"]="back"
	var ctx:Dictionary=Combat.begin_battle(team,[marked,spare],_rng(98081),_controlled(team),true,"normal",[],{},2)
	if not _ck(bool(ctx.get("mass_mode",false)) and int(ctx.get("pending_actor",-1))==0,"compact fixture first genuine shooter"):return false
	if not Combat.battle_step(ctx,13,"basic").get("ok",false) or not Combat.battle_step(ctx,13,"primary").get("ok",false):return _ck(false,"real archer attacks")
	var shooter:Dictionary=ctx["fighters"][0]
	if not _ck(str(shooter["aim_target_id"])=="marked" and int(ctx["pending_actor"])==1,"actual mark set; later ally now has turn"):return false
	if not Combat.battle_step(ctx,13,"basic").get("ok",false):return _ck(false,"actual ally strike")
	var found:Dictionary={}
	for event in ctx["events"]:
		if int(event["actor"])==1 and int(event["target"])==13 and event["kind"]=="attack":found=event
	if not _ck(int(ctx["fighters"][13]["hp"])==0 and str(shooter["aim_target_id"]).is_empty() and int(shooter["marks_consumed"])==0,"ally killed marked enemy; mark expired without false consumption"):return false
	var row:Dictionary={}
	for unit in found.get("units",[]):
		if int(unit["index"])==0:row=unit
	return _ck(bool(found.get("compact",false)) and not bool(found.get("full_snapshot",true)) and found["units"].size()==3 and not row.is_empty() and not bool(row.get("aim_active",true)) and str(row.get("aim_target_id","?")).is_empty() and not row.has("worn_slot_appearance"),"same compact kill event carries exactly changed shooter/attacker/victim rows")

func _parity()->bool:
	var left:Array=[_actor("player","assassin",140.0,45.0,300.0),_actor("team_mage","mage",90.0,42.0,300.0)]
	var right:Array=[_actor("foe","warrior",100.0,60.0,500.0),_actor("enemy_archer","archer",110.0,38.0,280.0)]
	var request:Dictionary={"id":"fixture","seed":120019,"left":left,"right":right,"controlled_ids":[],"detailed":true,"rule":"normal","starting_hp":[],"tactic_plan":{},"combat_ruleset":2}
	var automatic:Dictionary=Worker.solve(request)
	if not _ck(bool(automatic.get("ok",false)) and automatic["result"].get("combat_ruleset")==2,"versioned worker real automatic result"):return false
	var manual:Dictionary=Combat.begin_battle(left,right,_rng(120019),["player"],true,"normal",[],{},2)
	for i in range(220):
		if bool(manual.get("finished",false)):break
		var choice:Dictionary=Combat.battle_choice(manual)
		if not bool(choice.get("waiting",false)) or not Combat.battle_step(manual,int(choice["recommended_target"]),str(choice["recommended_skill"])).get("ok",false):return _ck(false,"manual recommended actual decision")
	var result:Dictionary=Combat.battle_result(manual)
	if not _ck(not result.is_empty() and Worker.digest(result)==Worker.digest(automatic["result"]) and manual["rng_state"]==automatic["session"]["rng_state"],"same seed + same recommended manual decisions == automatic exact result and RNG"):return false
	var old:Dictionary=request.duplicate(true);old.erase("combat_ruleset")
	var legacy:Dictionary=Worker.solve(old)
	var reference:Dictionary=Combat.begin_battle(left,right,_rng(120019),[],true,"normal",[],{},1)
	if not _ck(bool(legacy.get("ok",false)) and not legacy["session"].has("combat_ruleset") and not legacy["result"].has("combat_ruleset") and Worker.digest(legacy["session"])==Worker.digest(reference) and Worker.digest(legacy["result"])==Worker.digest(Combat.battle_result(reference)),"old absent worker request resolves exact explicit legacy rule1 shape"):return false
	var invalid:Dictionary=request.duplicate(true);invalid["combat_ruleset"]=3
	return _ck(not Worker.valid_request(invalid) and Scheduler._rules_match({"combat_ruleset":2},automatic["result"]) and Scheduler._rules_match({},legacy["result"]) and not Scheduler._rules_match({},automatic["result"]) and not Scheduler._rules_match({"combat_ruleset":2},legacy["result"]),"unsupported/mismatched version rejected; no migration of result digest")

func _run()->void:
	var ok:bool=_mixed(2)
	ok=_mixed(1) and ok
	ok=_shield_only() and ok
	ok=_compact_aim() and ok
	ok=_parity() and ok
	print("BETA8_COMBAT checks=",checked," failures=",failures)
	quit(0 if ok and failures==0 else 1)
