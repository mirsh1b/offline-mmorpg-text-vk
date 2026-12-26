extends SceneTree
# Real Godot 4.8 engine validation for the fourth class, including seeded
# auto/manual/silent execution, resource/formation rules, replay and ledgers.
const Combat = preload("res://scripts/combat.gd")
const CLASSES=["warrior","assassin","mage","berserker"]
const BERSERKER="berserker"
const SWEEP="Рассекающий удар"
const BURST="Кровавый натиск"
var failures:int=0
var checks:int=0

func _check(condition:bool, message:String)->void:
	checks+=1
	if not condition:
		failures+=1
		push_error(message)

func _rng(seed_value:int)->RandomNumberGenerator:
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_value
	return rng

func _actor(cls:String,id:String,level:int=20,overrides:Dictionary={})->Dictionary:
	return {"id":id,"nick":id,"class_id":cls,"level":level,"equipment":{},"base_stats":overrides,"vip":0,"budget":0,"donated":0}

func _skills(choice:Dictionary)->Array:
	return choice.get("skills",[]).map(func(a):return str(a["id"]))

func _step(s:Dictionary,target:int,skill:String)->void:
	var result:Dictionary=Combat.battle_step(s,target,skill)
	_check(bool(result.get("ok",false)),"legal step refused: "+str(result.get("error","")))

func _catalog()->void:
	_check(Combat.class_name_ru(BERSERKER)=="Берсерк","class display fallback")
	_check(Combat.skills(BERSERKER).size()==3,"class skill count")
	_check(Combat.skills(BERSERKER)[0]["name"]==SWEEP and Combat.skills(BERSERKER)[1]["name"]==BURST,"abilities contract")
	for cls in CLASSES:
		_check(Combat.base_stats(cls,100)["atk"]>Combat.base_stats(cls,1)["atk"],"positive attack growth")
		_check(Combat.power(_actor(cls,"high",100))>Combat.power(_actor(cls,"low",1)),"positive power growth")
	for mode in ["elite","heroic"]:
		for d in Combat.dungeons(mode):
			var stage:Dictionary=Combat.stage_info(int(d["id"]),3,mode)
			_check(stage["set_family"]=="arcanum" and stage["set_families"]==["arcanum",BERSERKER,"archer"],"class-aware targeted set metadata")
			_check("пяти" in str(Combat.stage_info(int(d["id"]),4,mode)["set_description"]),"boss set description")
	var a:Dictionary=_actor(BERSERKER,"a")
	var vip:Dictionary=a.duplicate(true)
	vip.merge({"vip":10,"budget":999999,"donated":999999,"wallet":1000000},true)
	_check(Combat.stats(a)==Combat.stats(vip) and Combat.power(a)==Combat.power(vip),"hidden VIP stat/power bonus")
	var b:Dictionary=_actor("mage","b")
	var plain:Dictionary=Combat.fight(a,b,_rng(313),true)
	var rich:Dictionary=Combat.fight(vip,b,_rng(313),true)
	_check(plain["scoreboard"]==rich["scoreboard"] and plain["events"]==rich["events"],"hidden VIP combat bonus")

func _resource_gate()->void:
	# Explicit test fixture: very slow, durable dummy lets us observe the
	# complete first two cooldown cycles without an early knockout.
	var a:Dictionary=_actor(BERSERKER,"tested",20,{"hp":1000,"atk":1,"crit":0.0,"lifesteal":0.0,"speed":320.0})
	var b:Dictionary=_actor("mage","dummy",20,{"hp":10000,"matk":1.0,"speed":30.0,"dodge":0.0,"crit":0.0})
	var session:Dictionary=Combat.begin_battle([a],[b],_rng(2701),["tested"],true)
	var c:Dictionary=Combat.battle_choice(session)
	_check(c["rage"]==0 and c["rage_max"]==3 and not c["exposed"],"initial resource")
	_check(_skills(c)==["basic"],"initial skills locked")
	var old:Dictionary=session.duplicate(true)
	_check(not Combat.battle_step(session,1,"utility")["ok"] and session==old,"early burst must not change state/RNG")
	_step(session,1,"basic")
	_check(Combat.battle_choice(session)["rage"]==1,"first normal action gains 1 rage")
	_step(session,1,"basic")
	c=Combat.battle_choice(session)
	_check(c["rage"]==2 and _skills(c)==["basic","primary"],"primary unlocked on third action")
	_step(session,1,"primary")
	_check(Combat.battle_choice(session)["rage"]==2,"primary must not generate rage")
	_step(session,1,"basic")
	c=Combat.battle_choice(session)
	_check(c["rage"]==3 and _skills(c).has("utility"),"rage and first burst ready at fifth action")
	# Real journal payload round trip before selecting the resource spender.
	session=bytes_to_var(var_to_bytes(session))
	_step(session,1,"utility")
	c=Combat.battle_choice(session)
	_check(c["rage"]==0 and c["exposed"] and not _skills(c).has("utility"),"burst spends all rage, exposure starts, cooldown active")
	var after_burst:Dictionary=Combat.battle_snapshot(session)["units"][0]
	_check(after_burst["shield"]==0 and after_burst["report"]["rage_spent"]==3 and after_burst["report"]["shield_granted"]==0,"burst not a shield")
	_step(session,1,"primary")
	_check(not Combat.battle_choice(session)["exposed"],"exposure expires only after following attack")
	_step(session,1,"basic")
	_step(session,1,"basic")
	_step(session,1,"primary")
	c=Combat.battle_choice(session)
	_check(int(session["fighters"][0]["actions"])+1==10 and c["rage"]==2 and not _skills(c).has("utility"),"cooldown alone does not grant burst")
	old=session.duplicate(true)
	_check(not Combat.battle_step(session,1,"utility")["ok"] and session==old,"insufficient rage must not mutate battle")
	_step(session,1,"basic")
	c=Combat.battle_choice(session)
	_check(c["rage"]==3 and _skills(c).has("utility"),"burst unlocks once missing rage earned")
	var v:Dictionary=Combat.battle_auto(session)["scoreboard"][0]
	_check(v["rage_gained"]-v["rage_spent"]==v["rage"],"rage ledger conserves resource")
	_check(v["shield_granted"]==0 and v["shield_absorbed"]==0 and v["cc_applied"]==0,"no hidden shield/stun")

func _damage_fixture()->void:
	# Two equivalent seeded strikes, using live manual battle_step, isolate
	# exact mitigation/exposure math from the rest of the full duel.
	var stats:Dictionary={"hp":10000,"atk":100.0,"speed":320.0,"crit":0.0,"lifesteal":0.0}
	var defender:Dictionary=_actor("mage","def",20,{"hp":10000,"matk":1.0,"def":150.0,"speed":30.0,"dodge":0.0,"crit":0.0})
	var w:Dictionary=Combat.begin_battle([_actor("warrior","a",20,stats)],[defender],_rng(771),["a"],false)
	var z:Dictionary=Combat.begin_battle([_actor(BERSERKER,"a",20,stats)],[defender],_rng(771),["a"],false)
	_step(w,1,"basic")
	_step(z,1,"basic")
	var normal:int=int(w["fighters"][1]["damage_taken"])
	var penetration:int=int(z["fighters"][1]["damage_taken"])
	_check(penetration>normal,"physical armor penetration real, not tooltip-only")
	var expected:float=(250.0+1.7*150.0)/(250.0+1.7*150.0*(1.0-Combat.BERSERKER_PEN))
	_check(absf(float(penetration)/float(normal)-expected)<0.04,"penetration actual ratio outside integer rounding")
	var defended:Dictionary=_actor(BERSERKER,"def",20,defender["base_stats"])
	var safe:Dictionary=Combat.begin_battle([_actor("warrior","a",20,stats)],[defended],_rng(772),["a"],false)
	var exposed:Dictionary=safe.duplicate(true)
	exposed["fighters"][1]["exposed_turns"]=1 # fixture represents prior real burst, gate tested above
	_step(safe,1,"basic")
	_step(exposed,1,"basic")
	var a:int=int(safe["fighters"][1]["damage_taken"])
	var b:int=int(exposed["fighters"][1]["damage_taken"])
	_check(b>a and absf(float(b)/float(a)-(1.0+Combat.BERSERKER_EXPOSURE))<0.04,"exposure raises true incoming HP damage")
	_check(safe["fighters"][1]["armor_prevented"]==exposed["fighters"][1]["armor_prevented"],"exposure should not change armor ledger")
	_check(safe["fighters"][1]["rage"]==1 and exposed["fighters"][1]["rage"]==1,"direct HP damage charges rage equally")
	var pack:Dictionary=defender.duplicate(true)
	pack["group_size"]=3
	var one:Dictionary=Combat.begin_battle([_actor(BERSERKER,"a",20,stats)],[defender],_rng(773),["a"],true)
	var many:Dictionary=Combat.begin_battle([_actor(BERSERKER,"a",20,stats)],[pack],_rng(773),["a"],true)
	for i in range(2):
		_step(one,1,"basic")
		_step(many,1,"basic")
	var one_before:int=int(one["fighters"][1]["hp"])
	var many_before:int=int(many["fighters"][1]["hp"])
	_step(one,1,"primary")
	_step(many,1,"primary")
	var lone_hit:int=one_before-int(one["fighters"][1]["hp"])
	var pack_hit:int=many_before-int(many["fighters"][1]["hp"])
	_check(absf(float(pack_hit)/float(lone_hit)-1.50)<0.04,"true sweep multiplier for live pack members")

func _formations()->void:
	var a:Dictionary=_actor(BERSERKER,"tested",20,{"hp":10000,"atk":12,"crit":0.0,"speed":320.0,"lifesteal":0.0})
	var roster:Array=[]
	for i in range(10):
		roster.append(_actor("warrior","foe_%d"%i,20,{"hp":10000,"atk":1,"speed":30.0,"crit":0.0,"dodge":0.0}))
	var s:Dictionary=Combat.begin_battle([a],roster,_rng(191),["tested"],true)
	var c:Dictionary=Combat.battle_choice(s)
	var legal:Array=c["skills"][0]["target_indices"]
	_check(legal.size()==4 and legal==[1,2,3,4],"front row targeting is accurate")
	_check(not Combat.battle_step(s,8,"basic")["ok"],"basic cannot bypass front row")
	_step(s,2,"basic")
	_step(s,2,"basic")
	c=Combat.battle_choice(s)
	_check(c["skills"][1]["target_indices"]==legal,"sweep respects front row")
	var rejected:Dictionary=s.duplicate(true)
	_check(not Combat.battle_step(s,8,"primary")["ok"] and s==rejected,"cannot sweep protected rear")
	_step(s,2,"primary")
	var hits:Array=[]
	for e in s["events"]:
		if e["kind"]=="attack" and e["skill"]==SWEEP:hits.append(int(e["target"]))
	_check(hits==[2,1,3],"sweep hits chosen target + nearest two, deterministic tie break")
	var v:Dictionary=Combat.battle_snapshot(s)["units"][0]["report"]
	_check(v["cleave_hits"]==2 and v["cleave_damage"]>0,"cleave actual hit/HP ledger")
	_check(v["attacks"]==v["hits"]+v["misses"],"actual attacks counted, not actions")
	var left:Array=[_actor(BERSERKER,"z"),_actor("mage","m"),_actor("assassin","s"),_actor("warrior","w")]
	var right:Array=[_actor("warrior","x"),_actor("mage","y")]
	var f:Dictionary=Combat.begin_battle(left,right,_rng(1396),["z","m","s","w"],false)
	var rows:Array=f["initial_units"]
	_check(rows[3]["formation_row"]==0 and rows[0]["formation_row"]==0 and rows[1]["formation_row"]==2,"auto places warrior then berserker frontline")
	left[0]["combat_formation"]="back"
	left[1]["combat_formation"]="front"
	f=Combat.begin_battle(left,right,_rng(1396),["z","m","s","w"],false)
	rows=f["initial_units"]
	_check(rows[0]["formation_row"]==2 and rows[1]["formation_row"]==0,"explicit preference works")

func _verify_ledger(result:Dictionary)->void:
	var dealt:int=0
	var taken:int=0
	var hits:int=0
	var cleave:int=0
	var cleave_events:int=0
	for row in result["scoreboard"]:
		dealt+=int(row["damage"])
		taken+=int(row["damage_taken"])
		hits+=int(row["hits"])
		_check(int(row["hits"])+int(row["misses"])==int(row["attacks"]),"ledger attack/hits mismatch")
		if row["class_id"]==BERSERKER:
			_check(int(row["rage"])>=0 and int(row["rage"])<=3,"rage bounds")
			_check(int(row["rage_gained"])-int(row["rage_spent"])==int(row["rage"]),"rage accounting")
			_check(int(row["rage_spent"])%3==0,"rage spender cost")
			_check(int(row["cleave_damage"])<=int(row["damage"]),"cleave non-overcount")
			_check(int(row["shield_granted"])==0 and int(row["shield_absorbed"])==0,"class has no shield")
			cleave+=int(row["cleave_hits"])
		else:
			_check(not row.has("rage") and not row.has("cleave_hits"),"legacy class report shape unchanged")
	var event_damage:int=0
	var attack_events:int=0
	for e in result["events"]:
		if str(e["kind"]) in ["attack","reflect","dot"]:event_damage+=int(e["damage"])
		if e["kind"]=="attack":
			attack_events+=1
			if e["skill"]==SWEEP:cleave_events+=1
			var actor:int=int(e["actor"])
			var target:int=int(e["target"])
			_check(result["initial_units"][actor]["side"]!=result["initial_units"][target]["side"],"friendly fire not permitted")
		for row in e["units"]:
			var original:Dictionary=result["initial_units"][int(row["index"])]
			if original["class_id"]==BERSERKER:
				_check(row.has("rage") and row.has("rage_max") and row.has("exposed"),"resource missing from replay snapshots")
	_check(dealt==taken and event_damage==dealt,"HP damage conserved across all real participants")
	_check(hits==attack_events,"real attack event counts reconcile")
	_check(cleave<=cleave_events,"cleave counts limited to actual hit events")

func _team(n:int,side:int)->Array:
	var roster:Array=[]
	for i in range(n):
		var cls:String=CLASSES[(i+side)%4]
		roster.append(_actor(cls,"%d_%d"%[side,i],32+(i%3)))
	return roster

func _parity(left:Array,right:Array,rule:String,seed_value:int)->void:
	var auto:Dictionary=Combat.begin_battle(left,right,_rng(seed_value),[],true,rule)
	var detailed:Dictionary=Combat.battle_result(auto)
	var silent:Dictionary=Combat.begin_battle(left,right,_rng(seed_value),[],false,rule)
	var quiet:Dictionary=Combat.battle_result(silent)
	var manual_ids:Array=[]
	for a in left:
		if a["class_id"]==BERSERKER:manual_ids.append(a["id"])
	for a in right:
		if a["class_id"]==BERSERKER:manual_ids.append(a["id"])
	var interactive:Dictionary=Combat.begin_battle(left,right,_rng(seed_value),manual_ids,true,rule)
	var count:int=0
	while not bool(interactive["finished"]):
		var c:Dictionary=Combat.battle_choice(interactive)
		_check(bool(c["waiting"]),"manual battle stuck")
		if not bool(c["waiting"]):break
		if count==0 or bool(c.get("exposed",false)) and count<5:
			interactive=bytes_to_var(var_to_bytes(interactive))
		_check(_skills(c).has(c["recommended_skill"]),"auto recommendation must be available manually")
		_step(interactive,int(c["recommended_target"]),str(c["recommended_skill"]))
		count+=1
	var real:Dictionary=Combat.battle_result(interactive)
	_check(count>0,"berserker manual path exercised")
	_check(real["scoreboard"]==detailed["scoreboard"] and quiet["scoreboard"]==detailed["scoreboard"],"manual/auto/silent scoreboards differ")
	_check(real["events"]==detailed["events"] and quiet["events"].is_empty(),"manual/auto event parity and silent absence")
	_check(auto["rng_state"]==interactive["rng_state"] and auto["rng_state"]==silent["rng_state"],"recording/manual consumed RNG")
	for key in ["winner","rounds","duration","a_hp","b_hp","a_damage","b_damage"]:
		_check(real[key]==detailed[key] and quiet[key]==detailed[key],"outcome mismatch "+key)
	_verify_ledger(detailed)
	print("BERSERKER PARITY ",left.size(),"v",right.size()," rule=",rule," seed=",seed_value," rounds=",detailed["rounds"]," events=",detailed["events"].size()," manual choices=",count)

func _init()->void:
	_catalog()
	_resource_gate()
	_damage_fixture()
	_formations()
	for seed_value in [116,217,318]:
		for cls in CLASSES:
			_parity([_actor(BERSERKER,"a")],[_actor(cls,"b")],"normal",seed_value)
		_parity(_team(5,0),_team(5,1),"normal",seed_value)
		_parity(_team(3,1),Combat.party_encounter(3,3),"normal",seed_value)
		_parity(_team(5,0),[Combat.raid_boss({"id":"fixture","boss_level":30,"boss_hp_scale":9.0})],"raid",seed_value)
	_parity(_team(30,0),_team(30,1),"normal",601)
	print("BERSERKER COMBAT ", "PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
