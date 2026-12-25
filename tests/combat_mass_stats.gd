extends SceneTree
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
var failures:int=0
var checks:int=0
func _check(condition:bool,label:String)->void:
	checks+=1
	if not condition:failures+=1;push_error(label)
func _actor(id:String,cls:String,level:int,rng:RandomNumberGenerator)->Dictionary:
	var a:Dictionary=Economy.init_player({"id":id,"nick":id,"class_id":cls,"level":level},"f2p",rng)
	for slot in Economy.SLOTS:a["equipment"][slot]=Economy.generate_item(level,[0,30,55,15,0,0],rng,"QA",slot,cls)
	return a
func _team(side:String,n:int,rng:RandomNumberGenerator)->Array:
	var result:Array=[]
	for i in range(n):result.append(_actor("%s%d"%[side,i],["warrior","assassin","mage"][i%3],30,rng))
	return result
func _invariants(r:Dictionary,n:int)->void:
	var rows:Array=r["scoreboard"]
	_check(rows.size()==n,"all actual unit scoreboard entries")
	var total_damage:int=0;var total_taken:int=0;var shield_damage:int=0;var shield_taken:int=0
	var kills:int=0;var deaths:int=0;var misses:int=0;var dodges:int=0;var cc_applied:int=0;var cc_turns:int=0
	var ids:Dictionary={}
	for row in rows:
		var index:int=int(row["index"])
		_check(not ids.has(row["id"]),"unique report actor")
		ids[row["id"]]=true
		total_damage+=int(row["damage"]);total_taken+=int(row["damage_taken"])
		shield_damage+=int(row["shield_damage"]);shield_taken+=int(row["shield_absorbed"])
		kills+=int(row["kills"]);deaths+=int(row["deaths"]);misses+=int(row["misses"]);dodges+=int(row["dodges"])
		cc_applied+=int(row["cc_applied"]);cc_turns+=int(row["cc_turns"])
		var initial:Dictionary=r["initial_units"][index]
		_check(int(initial["hp"])+int(row["healing"])-int(row["damage_taken"])==int(row["final_hp"]),"actual HP preservation")
		_check(int(row["shield_absorbed"])<=int(row["shield_granted"]),"shield absorb cannot exceed created")
		_check(int(row["attacks"])==int(row["hits"])+int(row["misses"]),"hit/miss accounting")
		_check(int(row["crits"])<=int(row["hits"]) and int(row["crit_damage"])<=int(row["damage"]),"crit accounting")
		_check(row["survived"]==(row["final_hp"]>0),"actual survival")
		_check(row["deaths"] in [0,1],"cannot repeatedly die")
		_check(row["turns_skipped"]<=row["turns"],"actual skipped turns")
	_check(total_damage==total_taken,"HP inflicted/received conserved")
	_check(shield_damage==shield_taken,"shield hits/absorb conserved")
	_check(kills==deaths,"only actual fallen units count kills")
	_check(misses==dodges,"miss/dodge symmetry")
	_check(cc_turns<=cc_applied,"actual CC not overcounted")
	for side in [0,1]:
		var key:String="left" if side==0 else "right"
		for metric in ["damage","tank","heal","cc"]:
			var stat:String={"damage":"damage","tank":"tanking","heal":"healing","cc":"cc_turns"}[metric]
			var max_value:int=0
			for row in rows:
				if row["side"]==side:max_value=maxi(max_value,int(row[stat]))
			_check(int(r["mvp"][key][metric]["value"])==max_value,"real MVP metric")

func _init()->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=123891
	for size in [1,3,5,30]:
		var left:Array=_team("left",size,rng);var right:Array=_team("right",size,rng)
		var before:int=Time.get_ticks_msec()
		rng.seed=666+size
		var full:Dictionary=Combat.team_fight(left,right,rng,true)
		var state:int=rng.state
		var detailed_ms:int=Time.get_ticks_msec()-before
		rng.seed=666+size
		before=Time.get_ticks_msec()
		var silent:Dictionary=Combat.team_fight(left,right,rng,false)
		var silent_ms:int=Time.get_ticks_msec()-before
		_invariants(full,size*2);_invariants(silent,size*2)
		_check(full["scoreboard"]==silent["scoreboard"] and full["mvp"]==silent["mvp"] and state==rng.state,"silent detailed stats parity")
		var bytes:int=var_to_bytes(full).size()
		if size==30:
			_check(full["mass_mode"] and full["initial_units"].size()==60,"true 60-unit engine")
			var reconstructed:Array=full["initial_units"].duplicate(true)
			var deltas:int=0
			var fulls:int=0
			for event in full["events"]:
				if event["full_snapshot"]:
					_check(event["units"].size()==60,"periodic full snapshot")
					fulls+=1
				else:
					_check(event["units"].size()<=2,"mass true compact delta")
					deltas+=1
				for u in event["units"]:reconstructed[int(u["index"])]=u
			for i in range(60):
				_check(reconstructed[i]["hp"]==full["units"][i]["hp"],"delta reconstruct final hp")
				_check(int(full["units"][i]["formation_row"]) in [0,1,2],"actual formation row")
			_check(deltas>0 and fulls>0,"mass compact deltas/checkpoints")
			# Actual manual choice timing and legal front line filtering.
			rng.seed=666+size
			var session:Dictionary=Combat.begin_battle(left,right,rng,["left0"],true)
			var invalid_checked:bool=false
			while not session["finished"]:
				var choice:Dictionary=Combat.battle_choice(session)
				var target:int=choice["recommended_target"]
				var skill:String=choice["recommended_skill"]
				if not invalid_checked:
					for s in choice["skills"]:
						if s["id"]=="basic":
							for t in choice["targets"]:
								if not int(t["index"]) in s["target_indices"]:
									var snapshot:PackedByteArray=var_to_bytes(session)
									_check(not Combat.battle_step(session,int(t["index"]),"basic")["ok"] and snapshot==var_to_bytes(session),"illegal protected row rejected atomically")
									invalid_checked=true
									break
				var progressed:Dictionary=Combat.battle_step(session,target,skill)
				_check(progressed["ok"],"legal mass manual choice")
				session=bytes_to_var(var_to_bytes(session))
			var manual:Dictionary=Combat.battle_result(session)
			_check(manual==full and session["rng_state"]==state,"mass auto/manual parity including every stat and compact replay")
			print("MASS DELTAS ",deltas," full checkpoints=",fulls," formation tested=",invalid_checked)
		print("COMBAT ",size,"x",size," events=",full["events"].size()," bytes=",bytes," detailed_ms=",detailed_ms," silent_ms=",silent_ms," total_damage=",full["a_damage"]+full["b_damage"])
	print("MASS/STATS QA ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
