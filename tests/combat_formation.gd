extends SceneTree
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
var checks:int=0
var failures:int=0
func _check(value:bool,message:String)->void:
	checks+=1
	if not value:failures+=1;push_error(message)
func _actor(id:String,cls:String,rng:RandomNumberGenerator)->Dictionary:
	return Economy.init_player({"id":id,"nick":id,"class_id":cls,"level":18},"f2p",rng)
func _team(side:String,classes:Array,rng:RandomNumberGenerator)->Array:
	var result:Array=[]
	for i in range(classes.size()):result.append(_actor(side+str(i),str(classes[i]),rng))
	return result
func _row(units:Array,id:String)->Dictionary:
	for u in units:
		if str(u["id"])==id:return u
	return {}
func _rng(value:int)->RandomNumberGenerator:
	var result:=RandomNumberGenerator.new();result.seed=value;return result
func _init()->void:
	var gear= _rng(7778)
	for count in range(2,6):
		var classes:Array=["warrior","mage","assassin","warrior","mage"].slice(0,count)
		var left:Array=_team("l",classes,gear);var right:Array=_team("r",classes,gear)
		left[1]["combat_formation"]="front";right[0]["combat_formation"]="back"
		var session:Dictionary=Combat.begin_battle(left,right,_rng(155),["l1"],false)
		var units:Array=session["initial_units"]
		_check(session["formation_enabled"] and _row(units,"l1")["formation_row"]==0 and _row(units,"r0")["formation_row"]==2,"actual chosen front/back for size %d"%count)
		var seen:Dictionary={};var fronts:Array=[0,0]
		for u in units:
			var key:String="%d:%d:%d"%[u["side"],u["formation_row"],u["formation_col"]]
			_check(not seen.has(key),"unique real formation slot");seen[key]=true
			if int(u["formation_row"])==0:fronts[int(u["side"])]+=1
		_check(fronts[0]>0 and fronts[1]>0,"no synthetic missing front")
	var own:Array=_team("l",["warrior","assassin","mage"],gear)
	var enemy:Array=_team("r",["warrior","assassin","mage"],gear)
	var invalid_rng:RandomNumberGenerator=_rng(100)
	var before_rng:int=invalid_rng.state
	var duplicate:Array=own.duplicate();duplicate.append(enemy[0])
	var invalid_roster:Dictionary=Combat.begin_battle(duplicate,enemy,invalid_rng,[],false)
	_check(not bool(invalid_roster["ok"]) and invalid_rng.state==before_rng,"duplicate membership rejected before RNG")
	var melee_checks:int=0;var ranged_checks:int=0;var bypass_checks:int=0;var unlocked_rear:int=0
	for seed_value in range(18):
		var session:Dictionary=Combat.begin_battle(own,enemy,_rng(100+seed_value),["l0","l1","l2"],false)
		while not bool(session["finished"]):
			var choice:Dictionary=Combat.battle_choice(session)
			var actor:Dictionary=session["fighters"][int(choice["actor_index"])]
			var cls:String=actor["summary"]["class_id"]
			var living:Array=[];var front:int=99
			for row in choice["targets"]:living.append(int(row["index"]));front=mini(front,int(row["formation_row"]))
			var front_only:Array=[]
			for row in choice["targets"]:
				if int(row["formation_row"])==front:front_only.append(int(row["index"]))
			var selected:String=str(choice["recommended_skill"]);var target:int=int(choice["recommended_target"])
			for skill in choice["skills"]:
				var skill_id:String=str(skill["id"]);var legal:Array=skill["target_indices"]
				if cls=="mage":ranged_checks+=1;_check(legal==living,"mage ranged all living")
				elif cls=="assassin" and skill_id=="primary":
					bypass_checks+=1;_check(legal==living,"assassin primary bypasses front")
					if living.size()>front_only.size():selected=skill_id;target=int(living.back())
				else:
					melee_checks+=1;_check(legal==front_only,"melee targets actual frontmost living row")
					if front>0:unlocked_rear+=1
					if living.size()>front_only.size() and skill_id=="basic":
						var protected_target:int=-1
						for id in living:
							if id not in front_only:protected_target=id;break
						var prior:PackedByteArray=var_to_bytes(session)
						var invalid:Dictionary=Combat.battle_step(session,protected_target,skill_id)
						_check(not bool(invalid["ok"]) and prior==var_to_bytes(session),"protected target denied with no RNG/state mutation")
			_check(bool(Combat.battle_step(session,target,selected)["ok"]),"all chosen legal attacks resolved")
	_check(melee_checks>30 and ranged_checks>20 and bypass_checks>2 and unlocked_rear>2,"all formation branches actually used")
	# Same real equipped party/same seeds, only the player's chosen row differs.
	var formation_left:Array=_team("f",["warrior","mage","assassin"],gear)
	var attackers:Array=_team("a",["warrior","warrior","warrior"],gear)
	var front_form:Array=formation_left.duplicate(true);var back_form:Array=formation_left.duplicate(true)
	front_form[1]["combat_formation"]="front";back_form[1]["combat_formation"]="back"
	var front_taken:int=0;var back_taken:int=0;var different:int=0;var front_wins:int=0;var back_wins:int=0
	for seed_value in range(80):
		var f:Dictionary=Combat.team_fight(front_form,attackers,_rng(800+seed_value),false)
		var b:Dictionary=Combat.team_fight(back_form,attackers,_rng(800+seed_value),false)
		front_taken+=int(f["contributions"]["f1"]["damage_taken"]);back_taken+=int(b["contributions"]["f1"]["damage_taken"])
		if f["winner"]!=b["winner"] or int(f["a_hp"])!=int(b["a_hp"]):different+=1
		front_wins+=int(f["won"]);back_wins+=int(b["won"])
	_check(front_taken>back_taken*1.25 and different>35,"choosing real rear protection affects damage and outcomes")
	var solo_a:Dictionary=formation_left[1].duplicate(true);var solo_b:Dictionary=formation_left[1].duplicate(true)
	solo_a["combat_formation"]="front";solo_b["combat_formation"]="back"
	var solo1:Dictionary=Combat.fight(solo_a,attackers[0],_rng(99),false)
	var solo2:Dictionary=Combat.fight(solo_b,attackers[0],_rng(99),false)
	_check(not solo1["formation_enabled"] and not solo2["formation_enabled"] and solo1["scoreboard"]==solo2["scoreboard"],"solo unchanged by group preference")
	print("FORMATION checks=",checks," failures=",failures," melee=",melee_checks," ranged=",ranged_checks," bypass=",bypass_checks," front-unlocks=",unlocked_rear," mage damage front/back=",front_taken,"/",back_taken," altered battles=",different,"/80 wins front/back=",front_wins,"/",back_wins)
	quit(0 if failures==0 else 1)
