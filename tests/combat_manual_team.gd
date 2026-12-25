extends SceneTree
const Combat = preload("res://scripts/combat.gd")
const Economy = preload("res://scripts/economy.gd")
const Guild = preload("res://scripts/guilds.gd")
var failures: int=0
var checks: int=0
func _check(condition: bool, message: String) -> void:
	checks+=1
	if not condition:
		failures+=1
		push_error(message)

func _actor(id: String, cls: String, level: int, rng: RandomNumberGenerator) -> Dictionary:
	return Economy.init_player({"id":id,"nick":id,"class_id":cls,"level":level},"f2p",rng)

func _team(side: String, count: int, level: int, rng: RandomNumberGenerator) -> Array:
	var result: Array=[]
	for i in range(count):
		result.append(_actor("%s%d"%[side,i],["warrior","assassin","mage"][i%3],level,rng))
	return result

func _replay(left: Array,right: Array,seed_value: int,controlled: Array,perform_invalid: bool=false) -> Dictionary:
	var rng:=RandomNumberGenerator.new()
	rng.seed=seed_value
	var session: Dictionary=Combat.begin_battle(left,right,rng,controlled,true)
	var steps: int=0
	while not bool(session["finished"]) and steps<300:
		var choice: Dictionary=Combat.battle_choice(session)
		_check(choice["waiting"],"session must pause at controlled actor")
		_check(str(choice["actor_id"]) in controlled,"uncontrolled unit paused")
		_check(not choice["targets"].is_empty() and not choice["skills"].is_empty(),"legal choices")
		if perform_invalid and steps==0:
			var before: PackedByteArray=var_to_bytes(session)
			var bad_target: Dictionary=Combat.battle_step(session,int(choice["actor_index"]),"basic")
			_check(not bad_target["ok"] and var_to_bytes(session)==before,"invalid friendly target mutated session")
			var bad_skill: Dictionary=Combat.battle_step(session,int(choice["recommended_target"]),"unavailable")
			_check(not bad_skill["ok"] and var_to_bytes(session)==before,"invalid skill consumed state")
		# FileAccess.store_var(false) uses the same primitive serialization. No Object.
		var serialized: PackedByteArray=var_to_bytes(session)
		var loaded: Variant=bytes_to_var(serialized)
		_check(loaded is Dictionary,"serializable manual turn")
		session=loaded
		var stepped: Dictionary=Combat.battle_step(session,int(choice["recommended_target"]),str(choice["recommended_skill"]))
		_check(bool(stepped["ok"]),"legal manual step")
		steps+=1
	_check(bool(session.get("finished",false)),"manual battle terminated")
	var result: Dictionary=Combat.battle_result(session)
	result["final_rng_state"]=session["rng_state"]
	return result

func _test_solo_parity() -> void:
	var gear_rng:=RandomNumberGenerator.new()
	gear_rng.seed=5123
	var test_n: int=0
	var different: int=0
	for cls in ["warrior","assassin","mage"]:
		var left: Array=[_actor("hero",cls,8,gear_rng)]
		for enemy_cls in ["warrior","assassin","mage"]:
			var right: Array=[_actor("foe",enemy_cls,8,gear_rng)]
			for seed_value in range(24):
				var rng:=RandomNumberGenerator.new()
				rng.seed=200+seed_value
				var auto: Dictionary=Combat.fight(left[0],right[0],rng,true)
				var manual: Dictionary=_replay(left,right,200+seed_value,["hero"],seed_value==0)
				var final_rng: int=int(manual["final_rng_state"])
				manual.erase("final_rng_state")
				_check(auto==manual and rng.state==final_rng,"solo auto/manual replay differs %s %s seed %d" % [cls,enemy_cls,seed_value])
				var alternate_rng:=RandomNumberGenerator.new()
				alternate_rng.seed=200+seed_value
				var alternate: Dictionary=Combat.begin_battle(left,right,alternate_rng,["hero"],true)
				while not bool(alternate["finished"]):
					var choice: Dictionary=Combat.battle_choice(alternate)
					Combat.battle_step(alternate,int(choice["recommended_target"]),"basic")
				var other: Dictionary=Combat.battle_result(alternate)
				if auto["winner"]!=other["winner"] or auto["a_hp"]!=other["a_hp"] or auto["b_hp"]!=other["b_hp"]:
					different+=1
				test_n+=1
	_check(different>test_n/5,"manual ability choices never influence outcome/HP")
	print("SOLO parity=",test_n," alternative decisions differing HP/result=",different)

func _test_team() -> void:
	var gear_rng:=RandomNumberGenerator.new()
	gear_rng.seed=6612
	var aoe: int=0
	var interleaved: int=0
	var alternatives: int=0
	for count in [3,5]:
		var left: Array=_team("left",count,12,gear_rng)
		var right: Array=_team("right",count,12,gear_rng)
		for seed_value in range(24):
			var rng:=RandomNumberGenerator.new()
			rng.seed=840+seed_value
			var auto: Dictionary=Combat.team_fight(left,right,rng,true)
			var replay: Dictionary=_replay(left,right,840+seed_value,["left0"],seed_value==0)
			var state: int=int(replay["final_rng_state"])
			replay.erase("final_rng_state")
			_check(auto==replay and rng.state==state,"team parity %d seed %d" % [count,seed_value])
			_check(auto["team_mode"] and auto["units"].size()==count*2 and auto["initial_units"].size()==count*2,"actual team roster")
			var observed_actor: Dictionary={}
			var previous_hp: Array=[]
			for row in auto["initial_units"]:
				previous_hp.append(row["hp"])
			var wave_targets: Dictionary={}
			var first_death: bool=false
			for event in auto["events"]:
				var actor_id: int=int(event["actor"])
				var target_id: int=int(event["target"])
				_check(actor_id>=0 and actor_id<count*2 and target_id>=0 and target_id<count*2,"stable actor index")
				_check(event["units"].size()==count*2,"full actual snapshot")
				if event["kind"]=="attack" or event["kind"]=="miss":
					_check(event["actor_side"]!=event["target_side"],"friendly fire not legal")
					_check(previous_hp[actor_id]>0 and previous_hp[target_id]>0,"dead unit made a direct attack")
					if not first_death:observed_actor[actor_id]=true
				if event["kind"]=="attack" and event["skill"]=="Огненная волна":
					var key: String="%d:%d" % [event["round"],actor_id]
					if not wave_targets.has(key):wave_targets[key]=[]
					wave_targets[key].append(target_id)
				for row in event["units"]:
					_check(row["hp"]>=0 and row["hp"]<=row["max_hp"],"per-unit HP bounds")
					var idx: int=int(row["index"])
					if row["hp"]==0:first_death=true
					_check(not (previous_hp[idx]==0 and row["hp"]>0),"dead team member resurrected")
					previous_hp[idx]=row["hp"]
			if observed_actor.size()>=3:interleaved+=1
			for targets in wave_targets.values():
				if targets.size()>1:aoe+=1
			var alt_rng:=RandomNumberGenerator.new()
			alt_rng.seed=840+seed_value
			var alt: Dictionary=Combat.begin_battle(left,right,alt_rng,["left2"],true)
			while not bool(alt["finished"]):
				var choice: Dictionary=Combat.battle_choice(alt)
				# Deliberately target a different living opponent if possible.
				var skill_id:String=str(choice["recommended_skill"])
				var legal:Array=[]
				for skill in choice["skills"]:
					if str(skill["id"])==skill_id:legal=skill["target_indices"]
				_check(not legal.is_empty(),"manual alternative has legal target")
				if legal.is_empty():break
				_check(bool(Combat.battle_step(alt,int(legal.back()),skill_id)["ok"]),"valid alternative target")
			var alt_result: Dictionary=Combat.battle_result(alt)
			if alt_result["winner"]!=auto["winner"] or alt_result["a_hp"]!=auto["a_hp"] or alt_result["b_hp"]!=auto["b_hp"]:
				alternatives+=1
	_check(aoe>0,"mage did not actually affect multiple separately modeled targets")
	_check(interleaved>30,"not a real interleaved team fight")
	_check(alternatives>10,"manual target selection had no effect")
	print("TEAM parity=48, multi-target wave events=",aoe," interleaved fights=",interleaved," differing target decisions=",alternatives)

func _test_auto_forfeit_and_raid() -> void:
	var gear_rng := RandomNumberGenerator.new()
	gear_rng.seed=1823
	var left: Array=_team("squad",5,8,gear_rng)
	var right: Array=_team("enemy",5,8,gear_rng)
	var r1:=RandomNumberGenerator.new()
	var r2:=RandomNumberGenerator.new()
	r1.seed=78312
	r2.seed=78312
	var auto: Dictionary=Combat.team_fight(left,right,r1,true)
	var session: Dictionary=Combat.begin_battle(left,right,r2,["squad0"],true)
	var chosen: Dictionary=Combat.battle_choice(session)
	if chosen["waiting"]:
		Combat.battle_step(session,int(chosen["recommended_target"]),str(chosen["recommended_skill"]))
	var resumed: Dictionary=Combat.battle_auto(session)
	_check(auto==resumed and r1.state==session["rng_state"],"manual then auto must match equivalent decisions")
	r2.seed=78312
	var surrender: Dictionary=Combat.begin_battle(left,right,r2,["squad0"],true)
	var before_rng: int=int(surrender["rng_state"])
	var snap: Dictionary=Combat.battle_snapshot(surrender)
	var forfeited: Dictionary=Combat.battle_forfeit(surrender)
	_check(forfeited["forfeit"] and forfeited["winner"]==1 and forfeited["reason"]=="forfeit","real surrender result")
	# Only adjudication fields may change on surrender; the new live/final
	# reports also include win/loss labels, so compare actual combat counters.
	var frozen_rows:Array=forfeited["units"].duplicate(true)
	for i in range(frozen_rows.size()):
		var report:Dictionary=frozen_rows[i]["report"]
		for key in ["wins","losses","result"]:report[key]=snap["units"][i]["report"][key]
	_check(before_rng==surrender["rng_state"] and frozen_rows==snap["units"],"surrender rolled fake attacks or healed")
	for row in forfeited["scoreboard"]:
		_check(int(row["wins"])==(1 if int(row["side"])==1 else 0),"forfeit outcome recorded only by side")
	_check(forfeited["events"].back()["kind"]=="forfeit","surrender event missing")
	var raid_config: Dictionary=Guild.raid_catalog()[0]
	var boss: Dictionary=Combat.raid_boss(raid_config)
	var victories: int=0
	for i in range(20):
		gear_rng.seed=2400+i
		var result: Dictionary=Combat.raid_fight(left,boss,gear_rng,true)
		_check(result["team_mode"] and result["left"].size()==5 and result["right"].size()==1,"real group vs boss")
		_check(result["won"]==(int(result["boss_hp"])==0),"raid cannot win decision with boss alive")
		if result["won"]:victories+=1
	_check(victories>0,"strong real group can beat raid boss")
	print("RAID wins=",victories,"/20; resume/forfeit PASS")

func _init() -> void:
	_test_solo_parity()
	_test_team()
	_test_auto_forfeit_and_raid()
	print("MANUAL TEAM QA ", "PASS" if failures==0 else "FAIL", " failures=",failures," checks=",checks)
	quit(0 if failures==0 else 1)
