extends SceneTree
const Combat = preload("res://scripts/combat.gd")
const Economy = preload("res://scripts/economy.gd")
var failures: int=0
func _check(condition: bool,label:String)->void:
	if not condition:
		failures+=1
		push_error(label)

func _test_catalog()->void:
	var actor:Dictionary={"id":"p","level":100,"progress":{}}
	_check(Combat.available_difficulties(actor)==["normal"],"level alone does not unlock endgame")
	for d in Combat.dungeons("normal"): actor["progress"][Combat.progress_key("normal",d["id"])]=4
	actor["level"]=29
	_check(not Combat.mode_unlocked(actor,"elite"),"normal clear but level29 cannot elite")
	actor["level"]=30
	_check(Combat.mode_unlocked(actor,"elite"),"normal clear + lv30 unlock elite")
	_check(not Combat.mode_unlocked(actor,"heroic"),"elite unlock not heroic")
	for d in Combat.dungeons("elite"):actor["progress"][Combat.progress_key("elite",d["id"])]=4
	actor["level"]=74
	_check(not Combat.mode_unlocked(actor,"heroic"),"lv74 cannot heroic")
	actor["level"]=75
	_check(Combat.available_difficulties(actor)==["normal","elite","heroic"],"heroic gate")
	var names:Dictionary={}
	for mode in ["normal","elite","heroic"]:
		var stages_total:int=0
		for d in Combat.dungeons(mode):
			_check(not names.has(d["name"]),"duplicate dungeon name")
			names[d["name"]]=true
			var prev:int=0
			for i in range(d["stages"].size()):
				stages_total+=1
				var st:Dictionary=Combat.stage_info(d["id"],i+1,mode)
				var enemy:Dictionary=Combat.enemy(d["id"],i+1,mode)
				_check(int(st["min_level"])>=prev,"stage progression")
				_check(int(enemy["level"])>=int(st["min_level"]) and int(enemy["level"])<=100,"fixed encounter level")
				prev=int(st["min_level"])
				var sum:float=0.0
				for w in st["loot_weights"]:sum+=float(w)
				_check(absf(sum-100.0)<0.001,"actual rarity table")
				if mode!="normal":
					_check(not st["trait_description"].is_empty() and not enemy["traits"].is_empty(),"real stage trait")
					_check(float(st["set_chance"])>0.0 and str(st["set_family"]) in ["vanguard","shadow","arcanum",mode],"eligible set drop metadata")
				_check(enemy==Combat.enemy(d["id"],i+1,mode),"fixed enemy not regenerated")
		_check(stages_total==20,"20 stages in "+mode)
	_check(Combat.dungeons("invalid").is_empty(),"invalid difficulty rejected")
	print("CATALOG normal+elite+heroic 60 stages, gates PASS")

func _fixture(id:String,cls:String,tags:Array=[],hp:float=10000.0,atk:float=30.0,dodge:float=0.0)->Dictionary:
	return {"id":id,"nick":id,"class_id":cls,"level":20,"traits":tags,
		"base_stats":{"hp":hp,"atk":atk,"matk":atk,"def":0.0,"speed":100.0,"crit":0.0,"crit_dmg":1.7,"dodge":dodge,"lifesteal":0.0}}

func _first_damage(r:Dictionary,source:int=0)->int:
	for e in r["events"]:
		if e["kind"]=="attack" and int(e["actor"])==source:return int(e["amount"])
	return 0

func _test_traits()->void:
	var rng:=RandomNumberGenerator.new()
	var a:Dictionary=_fixture("a","mage")
	var b:Dictionary=_fixture("b","mage",["bulwark"])
	rng.seed=1234
	var first:Dictionary=Combat.fight(a,b,rng,true)
	_check(first["initial_units"][1]["shield"]==2200,"bulwark real initial barrier")
	var normal:Dictionary=_fixture("a","mage",[],1000,30)
	var fury:Dictionary=_fixture("a","mage",["fury"],1000,30)
	b=_fixture("b","mage")
	rng.seed=654
	var without:Dictionary=Combat.fight(normal,b,rng,true,400)
	rng.seed=654
	var raging:Dictionary=Combat.fight(fury,b,rng,true,400)
	var ratio:float=float(_first_damage(raging))/maxf(1.0,float(_first_damage(without)))
	_check(ratio>1.17 and ratio<1.33,"fury actual 25% damage, observed "+str(ratio))
	a=_fixture("a","mage",[],10000,500)
	b=_fixture("b","mage",["phase","thorns"],1000,20)
	rng.seed=12
	var phases:Dictionary=Combat.fight(a,b,rng,true)
	var count_phase:int=0
	var count_reflect:int=0
	for e in phases["events"]:
		if e["skill"]=="Вторая фаза" and e["kind"]=="shield":count_phase+=1
		if e["kind"]=="reflect" and e["skill"]=="Шипы" and int(e["amount"])>0:count_reflect+=1
	_check(count_phase==1 and count_reflect>0,"real phase barrier only once and thorn reflect")
	rng.seed=425
	var unarmored:Dictionary=Combat.fight(a,_fixture("b","mage",[],1000,20),rng,true)
	rng.seed=425
	var stone:Dictionary=Combat.fight(a,_fixture("b","mage",["stone_skin"],1000,20),rng,true)
	_check(_first_damage(stone)<_first_damage(unarmored),"stone skin actually reduces oversized hit")
	a=_fixture("a","warrior",["withering","cinder","precision"],100000,55)
	b=_fixture("b","mage",["tenacity"],100000,45,0.40)
	b["base_stats"]["lifesteal"]=0.40
	var hits:int=0;var misses:int=0;var shield_hits:int=0;var stuns:int=0
	var curses:int=0;var cinders:int=0;var burned:int=0;var weakened_heal:int=0
	for seed_value in range(160):
		rng.seed=8500+seed_value
		var r:Dictionary=Combat.fight(a,b,rng,true)
		var prev_b_damage:int=0
		for e in r["events"]:
			if e["actor"]==0:
				if e["kind"]=="miss":misses+=1
				if e["kind"]=="attack":
					hits+=1
					if e["skill"]=="Щитовой удар":shield_hits+=1
				if e["skill"]=="Оглушение" and e["kind"]=="status":stuns+=1
				if e["skill"]=="Ослабление" and e["kind"]=="status":curses+=1
				if e["skill"]=="Угли" and e["kind"]=="status":cinders+=1
				if e["kind"]=="dot" and e["skill"]=="Горение":burned+=1
			elif e["actor"]==1:
				if e["kind"]=="attack":prev_b_damage=int(e["amount"])
				if e["kind"]=="heal" and "Ослабление" in e["b_effects"] and prev_b_damage>5 and int(e["amount"])<=roundi(float(prev_b_damage)*0.20):
					weakened_heal+=1
	var evade:float=float(misses)/maxi(1,hits+misses)
	var stun:float=float(stuns)/maxi(1,shield_hits)
	_check(absf(evade-0.20)<0.025,"precision halves displayed dodge")
	_check(absf(stun-0.35)<0.04,"tenacity halves stun chance")
	_check(curses>0 and cinders>0 and burned>0 and weakened_heal>0,"withering/cinder actually affect actions")
	print("TRAITS phase=",count_phase," thorns hits=",count_reflect," fury ratio=",ratio,
		" stone hit=",_first_damage(stone)," vs ",_first_damage(unarmored)," effective dodge=",evade," stun=",stun,
		" curses=",curses," cinder=",cinders," burn ticks=",burned," weakened heals=",weakened_heal)

func _actor(cls:String,level:int,rng:RandomNumberGenerator,weights:Array,sets:bool=false)->Dictionary:
	var actor:Dictionary={"id":"qa","nick":cls,"class_id":cls,"level":level,"equipment":{}}
	for slot in Economy.SLOTS:
		actor["equipment"][slot]=Economy.generate_item(level,weights,rng,"QA",slot,cls,("vanguard" if cls=="warrior" else ("shadow" if cls=="assassin" else "arcanum")) if sets else "",1.0 if sets else 0.0)
	return actor

func _test_sets()->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=191909
	for cls in ["warrior","assassin","mage"]:
		var complete:Dictionary=_actor(cls,50,rng,[0,0,100,0,0,0],true)
		var naked_set:Dictionary=complete.duplicate(true)
		for item in naked_set["equipment"].values():
			item["set_id"]=""
		var bonus:Dictionary=Economy.set_bonuses(complete)
		_check(not bonus.is_empty(),"set bonus exists")
		var one:Dictionary=Combat.stats(complete)
		var two:Dictionary=Combat.stats(naked_set)
		for key in bonus:
			if key in ["crit","dodge","lifesteal","crit_dmg","speed","hp"]:continue
			_check(absf((float(one[key])-float(two[key]))-float(bonus[key]))<0.01,"actual set stat applied "+str(key))
		_check(Combat.power(complete)>Combat.power(naked_set),"set raises actual power")
	print("SETS actual combat bonus PASS")

func _test_endgame_bench()->void:
	var rng:=RandomNumberGenerator.new()
	rng.seed=772172
	var n:int=80
	for mode in ["elite","heroic"]:
		for d in Combat.dungeons(mode):
			var boss:Dictionary=d["stages"].back()
			var lv:int=int(boss["min_level"])
			var rates:Array=[]
			for cls in ["warrior","assassin","mage"]:
				var wins:int=0
				for i in range(n):
					var actor:Dictionary=_actor(cls,lv,rng,[0,20,60,20,0,0])
					if Combat.fight(actor,Combat.enemy(d["id"],4,mode),rng,false)["won"]:wins+=1
				rates.append("%s=%d%%"%[cls,roundi(float(wins)*100.0/n)])
			print("ENDGAME ",mode," dungeon ",d["id"]," minLv",lv," full uncommon/rare/epic: "," ".join(rates))
func _init()->void:
	_test_catalog()
	_test_traits()
	_test_sets()
	_test_endgame_bench()
	print("ENDGAME QA ","PASS" if failures==0 else "FAIL"," failures=",failures)
	quit(0 if failures==0 else 1)
