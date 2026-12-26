extends SceneTree
# Independent deterministic QA; synthetic stat overrides exist ONLY in this test.
# Combat.fight itself remains identical for real NPCs, player and QA fixtures.
const Combat = preload("res://scripts/combat.gd")
const Economy = preload("res://scripts/economy.gd")
var failures: int = 0

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _make_base(cls: String, rng: RandomNumberGenerator, level: int = 15) -> Dictionary:
	var p: Dictionary = Economy.init_player({"id":"qa_" + cls,"nick":cls,"class_id":cls,"level":level}, "f2p", rng)
	for slot in Economy.SLOTS:
		p["equipment"][slot] = Economy.generate_item(level, [40,35,25,0,0,0], rng, "QA baseline", slot, cls)
	return p

func _bonus(p: Dictionary, additions: Dictionary) -> Dictionary:
	var result: Dictionary = p.duplicate(true)
	var item_stats: Dictionary = result["equipment"]["ring"]["stats"]
	for k in additions:
		item_stats[k] = float(item_stats.get(k, 0.0)) + float(additions[k])
	return result

func _wins(a: Dictionary, b: Dictionary, n: int, seed_origin: int) -> float:
	var rng := RandomNumberGenerator.new()
	var wins: int = 0
	for i in range(n):
		rng.seed = seed_origin + i
		if Combat.fight(a, b, rng, false)["winner"] == 0:
			wins += 1
	return float(wins) / n

# Controlled mirrored decision fixture. Distinct real combat IDs remain;
# only these isolated paused test sessions have equal decision profiles so
# the original equal-stats/skill fairness assertion remains meaningful.
# No combat production override, stat change, or outcome/RNG manipulation.
func _wins_equal_tactics(a:Dictionary,b:Dictionary,n:int,seed_origin:int)->float:
	var rng:=RandomNumberGenerator.new()
	var wins:int=0
	var profile:Dictionary=Combat.tactical_profile(a)
	for i in n:
		rng.seed=seed_origin+i
		var session:Dictionary=Combat.begin_battle([a],[b],rng,[str(a["id"]),str(b["id"])],false)
		# Both controllers pause before the first actual attack. Combat's
		# existing session stores only the independent decision tendency.
		if int(session.get("pending_actor",-1))<0:return -1.0
		for f in session["fighters"]:f["tactics"]=profile.duplicate(true)
		if Combat.battle_auto(session)["winner"]==0:wins+=1
	return float(wins)/float(n)

func _test_synergies() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 923018
	var n: int = 500
	for cls in ["warrior", "assassin", "mage"]:
		var a: Dictionary = _make_base(cls, rng)
		var b: Dictionary = a.duplicate(true)
		b["id"] = "qa_opponent"
		b["nick"] = "Зеркальный соперник"
		var baseline: float = _wins(a, b, n, 84151)
		var crit: Dictionary = _bonus(a, {"crit":0.18})
		var crit_damage: Dictionary = _bonus(a, {"crit_dmg":0.7})
		var crit_both: Dictionary = _bonus(a, {"crit":0.18,"crit_dmg":0.7})
		var mods: Dictionary = {
			"crit":crit, "crit_damage":crit_damage, "critical_synergy":crit_both,
			"speed":_bonus(a,{"speed":28.0}), "dodge":_bonus(a,{"dodge":0.18}),
			"lifesteal":_bonus(a,{"lifesteal":0.18}), "defense":_bonus(a,{"def":45.0}),
			"class_attack":_bonus(a,{"matk" if cls == "mage" else "atk":40.0})
		}
		var rates: Dictionary = {}
		# Identity now legitimately changes decision quality. Keep the actual
		# named-pair baseline for all gear-effect comparisons, but evaluate
		# equal-tactics fairness and actual side bias separately on equal seeds.
		var same_tactics:float=_wins_equal_tactics(a,b,n,84151)
		var reversed:float=_wins(b,a,n,84151)
		var side_balance:float=(baseline+reversed)*0.5
		_check(same_tactics>=0.43 and same_tactics<=0.57,"mirrored class plus same tactics fairness %s %.3f"%[cls,same_tactics])
		_check(side_balance>=0.43 and side_balance<=0.57,"paired named-profile side fairness %s %.3f"%[cls,side_balance])
		print("MIRROR ",cls," actual named baseline=",baseline," reverse=",reversed," same tactics=",same_tactics," side balance=",side_balance)
		for name in mods:
			var modified: Dictionary = mods[name]
			var rate: float = _wins(modified,b,n,84151)
			rates[name] = rate
			_check(Combat.power(modified) > Combat.power(a), "%s %s power should rise" % [cls,name])
			# Crit damage alone is intentionally less valuable with a small base crit
			# chance: an extra +0.7 at 6% chance only adds about 4% expected damage.
			var expected_gain: float = 0.015 if name == "crit_damage" else 0.045
			_check(rate >= baseline + expected_gain, "%s %s insufficient improvement %.3f vs %.3f" % [cls,name,rate,baseline])
		_check(float(rates["critical_synergy"]) > maxf(float(rates["crit"]),float(rates["crit_damage"]))+0.05, "critical build synergy %s" % cls)
		print("BUILD ", cls, " baseline=",baseline," win_rates=",rates)
		# VIP/virtual spending biases rewards and decisions, not the fight itself.
		var vip: Dictionary = a.duplicate(true)
		vip["vip"] = 10
		vip["donated"] = 250000
		var rng1 := RandomNumberGenerator.new()
		var rng2 := RandomNumberGenerator.new()
		for s in range(25):
			rng1.seed = s+11
			rng2.seed = s+11
			var x: Dictionary = Combat.fight(a,b,rng1,true)
			var y: Dictionary = Combat.fight(vip,b,rng2,true)
			_check(x == y and rng1.state == rng2.state, "unearned combat VIP modifier")
	# Low budgets can compete by earning gear; an actual 50k virtual purchase
	# improves level-1 gear, not a secretly biased random outcome.
	var paid_rng := RandomNumberGenerator.new()
	paid_rng.seed = 55100
	var pair_wins: int = 0
	var total: int = 0
	var ratio: float = 0.0
	for i in range(30):
		var cls: String = ["warrior","assassin","mage"][i%3]
		var free: Dictionary = Economy.init_player({"id":"free_%d"%i,"nick":"Free","class_id":cls},"f2p",paid_rng)
		var whale: Dictionary = Economy.init_player({"id":"whale_%d"%i,"nick":"Whale","class_id":cls},"whale",paid_rng)
		var recharge: Dictionary = Economy.buy_crystals(whale,"whale",5)
		_check(bool(recharge["ok"]) and int(whale["vip"]) == 8 and int(whale["donated"]) == 49995, "real virtual recharge")
		var n_packs: int = mini(41, int(whale["crystals"])/1800)
		var packs: Dictionary = Economy.purchase_pack(whale,"mythic",n_packs)
		_check(bool(packs["ok"]), "real paid pack transaction")
		var drop: Dictionary = Economy.open_pack(whale,"mythic",n_packs,0.0,paid_rng)
		_check(bool(drop["ok"]) and drop["items"].size()==n_packs, "honest real pack loot")
		Economy.quick_equip(whale)
		ratio += float(Combat.power(whale))/Combat.power(free)
		for j in range(20):
			if Combat.fight(whale,free,paid_rng,false)["winner"] == 0:
				pair_wins += 1
			total += 1
	_check(float(pair_wins)/total>0.95,"actual whale early advantage")
	print("EARLY DONORS n=30 spending 49,995 -> power ratio=",ratio/30.0," win=",pair_wins,"/",total)

func _fixture(cls: String, crit: float, dodge: float, group: int = 1) -> Dictionary:
	return {
		"id":cls, "nick":cls, "class_id":cls,"level":10,"group_size":group,
		"base_stats":{"hp":100000,"atk":20.0,"matk":20.0,"def":45.0,"speed":100.0,
			"crit":crit,"crit_dmg":1.90,"dodge":dodge,"lifesteal":0.0},
	}
func _test_real_probabilities() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 54880
	var a: Dictionary = _fixture("mage",0.37,0.0)
	var b: Dictionary = _fixture("warrior",0.0,0.25)
	var hits: int = 0
	var misses: int = 0
	var crits: int = 0
	var base_sum: float = 0.0
	var critical_sum: float = 0.0
	var base_count: int = 0
	var crit_count: int = 0
	var stuns: int = 0
	var shield_hits: int = 0
	for i in range(800):
		var result: Dictionary = Combat.fight(a,b,rng,true)
		for ev in result["events"]:
			if ev["actor"] == 0:
				if ev["kind"] == "miss": misses += 1
				elif ev["kind"] == "attack":
					hits += 1
					if bool(ev["crit"]): crits += 1
					if ev["skill"]=="Магический снаряд" and not ev["b_effects"].has("Стальная стойка"):
						if ev["crit"]:
							critical_sum += float(ev["amount"])
							crit_count += 1
						else:
							base_sum += float(ev["amount"])
							base_count += 1
			elif ev["actor"]==1:
				if ev["kind"]=="attack" and ev["skill"]=="Щитовой удар": shield_hits+=1
				elif ev["kind"]=="status" and ev["skill"]=="Оглушение": stuns+=1
	var crit_rate: float = float(crits)/maxi(1,hits)
	var dodge_rate: float = float(misses)/maxi(1,hits+misses)
	var crit_ratio: float = (critical_sum/maxi(1,crit_count))/(base_sum/maxi(1,base_count))
	var stun_rate: float = float(stuns)/maxi(1,shield_hits)
	_check(absf(crit_rate-0.37)<0.015,"real displayed critical chance")
	_check(absf(dodge_rate-0.25)<0.015,"real displayed dodge chance")
	_check(absf(crit_ratio-1.90)<0.10,"real critical multiplier")
	_check(absf(stun_rate-0.70)<0.03,"real shield bash stun chance")
	print("MEASURED odds hits=",hits," misses=",misses," crit=",crit_rate," dodge=",dodge_rate,
		" crit_multiplier=",crit_ratio," stun=",stun_rate," shield_hits=",shield_hits)
	# With no deaths before the first wave, a 3-member pack has exactly the same
	# armor and RNG roll as a single enemy. The intentional +34% per extra member applies.
	var waves: Array = []
	for group_size in [1,3]:
		var foe: Dictionary = _fixture("warrior",0.0,0.0,group_size)
		rng.seed = 1738401
		var battle: Dictionary = Combat.fight(a,foe,rng,true)
		var wave: int = 0
		for e in battle["events"]:
			if e["kind"]=="attack" and e["skill"]=="Огненная волна":
				wave=e["amount"]
				break
		_check(wave>0,"mage wave actual damage")
		waves.append(wave)
		print("MAGE AOE group=",group_size," first wave=",wave)
	_check(float(waves[1]) / maxf(1.0,float(waves[0])) > 1.5,"AoE improves against pack")
		
func _init() -> void:
	var begin := Time.get_ticks_msec()
	_test_synergies()
	_test_real_probabilities()
	print("COMBAT STAT STRESS ", "PASS" if failures==0 else "FAIL", " failures=",failures," ms=",Time.get_ticks_msec()-begin)
	quit(0 if failures==0 else 1)
