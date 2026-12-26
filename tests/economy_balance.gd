extends SceneTree
# Run: godot --headless --path . --script res://tests/economy_balance.gd
const Economy = preload("res://scripts/economy.gd")
const Combat = preload("res://scripts/combat.gd")
var failures: int = 0

func _check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", label)

func _new_actor(class_id: String = "warrior", mode: String = "f2p", random: RandomNumberGenerator = null) -> Dictionary:
	return Economy.init_player({"id": "test-%s" % class_id, "nick": class_id, "class_id":class_id}, mode, random)

func _validate_basic(random: RandomNumberGenerator) -> void:
	var p := _new_actor("warrior", "f2p", random)
	_check(p["equipment"].size() == 7, "seven starter slots")
	_check(int(p["budget"]) == 0 and int(p["vip"]) == 0, "F2P no starting donation")
	_check(int(p["gold"]) == 300 and int(p["crystals"]) == 30, "starter resources")
	var snapshot: String = JSON.stringify(p)
	var invalid: Dictionary = Economy.buy_crystals(p, "small")
	_check(not invalid["ok"] and snapshot == JSON.stringify(p), "failed virtual donation atomic")
	invalid = Economy.purchase_pack(p, "mythic", 1)
	_check(not invalid["ok"] and snapshot == JSON.stringify(p), "unaffordable pack atomic")
	invalid = Economy.open_pack(p, "normal", 1, 0.0, random)
	_check(not invalid["ok"] and snapshot == JSON.stringify(p), "no free paid pack opening")
	_check(Economy.open_pack(p, "free", 1, 0.0, random)["ok"], "day0 free chest")
	_check(not Economy.open_pack(p, "free", 1, 1439.99, random)["ok"], "day0 chest limit")
	_check(Economy.open_pack(p, "free", 1, 1440.0, random)["ok"], "day1 free chest")
	_check(Economy.claim_daily(p, 0.0)["ok"], "daily gift once")
	_check(not Economy.claim_daily(p, 1439.99)["ok"], "daily gift cooldown")
	_check(Economy.claim_daily(p, 1440.0)["ok"], "daily gift next day")
	_check(Economy.open_pack(p, "normal", -1, 1440.0, random)["count"] == 2, "open all accumulated keys")
	var best_item := Economy.generate_item(1, [0,0,0,0,0,100], random, "test", "weapon", "warrior")
	var wrong_level := Economy.generate_item(2, [0,0,0,0,0,100], random, "test", "weapon", "warrior")
	p["inventory"].append(best_item)
	p["inventory"].append(wrong_level)
	_check(not Economy.equip(p, str(wrong_level["id"]))["ok"], "item level requirement")
	var old: Dictionary = p["equipment"]["weapon"]
	_check(Economy.compare_items(p, best_item)["score_delta"] > 0.0, "gear comparison")
	_check(Economy.equip(p, str(best_item["id"]))["ok"], "equip real item")
	_check(p["equipment"]["weapon"]["id"] == best_item["id"], "equipped replacement")
	_check(not Economy.find_item(p, str(old["id"])).is_empty(), "old gear goes in inventory")
	var before_score: float = Economy.item_score(best_item)
	var cost: int = Economy.upgrade_cost(best_item)
	p["gold"] += cost
	var before_gold: int = int(p["gold"])
	_check(Economy.upgrade(p, str(best_item["id"]))["ok"], "upgrade")
	_check(int(p["gold"]) == before_gold - cost, "upgrade cost charged")
	_check(Economy.item_score(best_item) > before_score and int(best_item["upgrade"]) == 1, "upgrade improves combat stats")
	_check(not Economy.sell(p, str(best_item["id"]))["ok"], "equipped items cannot be sold")
	var before_sell: int = int(p["gold"])
	var sold := Economy.sell(p, str(old["id"]))
	_check(sold["ok"] and int(p["gold"]) == before_sell + int(sold["gold"]), "sell exact proceeds")
	var equip_before: String = str(p["equipment"]["weapon"]["id"])
	Economy.sell_rarity(p, 5)
	_check(str(p["equipment"]["weapon"]["id"]) == equip_before, "bulk sale preserves equipment")
	# Buy one targeted item (passes through ordinary loot roll).
	p["gold"] = 100000
	var target := Economy.buy_gear(p, "ring", random)
	_check(target["ok"] and target["item"]["slot"] == "ring" and int(target["item"]["rarity"]) >= 1, "targeted shop gear")
	var level_result := Economy.grant_rewards(p, 100, Economy.xp_needed(1), {"chance":1.0, "tier":2, "weights":[0,0,0,0,100,0], "source":"Лес гоблинов"}, random)
	_check(level_result["level_up"] == 1 and int(p["level"]) == 2 and int(p["xp"]) == 0, "experience/levelup")
	_check(level_result["items"].size() == 1 and level_result["items"][0]["rarity"] == 4, "dungeon loot table")
	_check("Леса" in str(level_result["items"][0]["name"]), "dungeon themed item")
	_check(Economy.grant_rewards(p, 0, 0, {"chance":0.0}, random)["items"].is_empty(), "zero chance loot")
	# Real unique boss drops preserve rarity odds and provide a special affix.
	var unique_count: int = 0
	for i in range(500):
		var boss_result := Economy.grant_rewards(p, 0, 0, {"chance":1.0, "tier":2, "weights":[0,0,100,0,0,0], "source":"Лес гоблинов", "unique_item":"Печать Кривоклыка"}, random)
		var drop: Dictionary = boss_result["items"][0]
		_check(drop["rarity"] == 2, "unique boss drop preserves rarity")
		if bool(drop.get("unique", false)):
			unique_count += 1
			_check(drop["slot"] == "ring" and drop["name"] == "Печать Кривоклыка", "named unique boss drop")
	_check(unique_count >= 1 and unique_count <= 15, "unique boss 1 percent sample")
	var force_actor := _new_actor("warrior", "f2p", random)
	force_actor["pity"]["mythic"] = 79
	var effective := Economy.effective_pack_weights(force_actor, "mythic")
	_check(effective[5] == 100.0 and effective[4] == 0.0, "display actual next-roll pity odds")
	var max_vip := _new_actor("warrior", "whale", random)
	_check(Economy.buy_crystals(max_vip, "whale", 25)["ok"] and max_vip["vip"] == 10 and max_vip["budget"] == 50025, "finite whale mode supports VIP10")
	# JSON roundtrip leaves object data compatible and does not duplicate starter gear.
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(p))
	_check(parsed["equipment"].size() == 7, "save roundtrip")
	var parsed_size: int = parsed["inventory"].size()
	Economy.init_player(parsed)
	_check(parsed_size == parsed["inventory"].size() and parsed["equipment"].size() == 7, "idempotent init after save")

func _validate_odds(random: RandomNumberGenerator) -> void:
	var ids: Dictionary = {}
	for pack in Economy.pack_catalog():
		var weights: Array = pack["weights"]
		var sum := 0.0
		for weight in weights:
			sum += float(weight)
		_check(absf(sum - 100.0) < 0.0001, str(pack["id"]) + " probabilities sum to 100")
		var raw_counts: Array = [0,0,0,0,0,0]
		var runs: int = 100000
		for i in range(runs):
			raw_counts[Economy._rarity_roll(weights, random)] += 1
		for rarity in range(6):
			var expected: float = float(weights[rarity]) * float(runs) / 100.0
			var deviation: float = absf(float(raw_counts[rarity]) - expected)
			var tolerance: float = maxf(8.0, 6.0 * sqrt(expected * (1.0 - float(weights[rarity]) / 100.0)))
			_check(deviation <= tolerance, "%s raw probability rarity %d" % [pack["id"], rarity])
		var actor := _new_actor("mage", "sandbox", random)
		var pack_id: String = str(pack["id"])
		var test_n: int = 1500
		var results: Array = []
		if pack_id == "free":
			for i in range(test_n):
				results.append_array(Economy.open_pack(actor, pack_id, 1, float(i)*1440.0, random)["items"])
		else:
			actor["keys"][pack_id] = test_n
			results = Economy.open_pack(actor, pack_id, -1, 0.0, random)["items"]
		_check(results.size() == test_n, "all keys consumed real loot %s" % pack_id)
		var max_dry: int = 0
		var dry: int = 0
		var counts: Array = [0,0,0,0,0,0]
		var forced: int = 0
		var target: int = int(pack["pity_rarity"])
		for item in results:
			var id: String = str(item["id"])
			_check(not ids.has(id), "unique loot id")
			ids[id] = true
			var rarity: int = int(item["rarity"])
			counts[rarity] += 1
			if bool(item["pity_guaranteed"]):
				forced += 1
				_check(rarity >= target, "pity guarantees advertised rarity")
			if rarity >= target:
				dry = 0
			else:
				dry += 1
				max_dry = maxi(max_dry, dry)
		_check(max_dry < int(pack["pity_threshold"]), "max dry streak %s" % pack_id)
		print("ODDS ", pack_id, " raw=", raw_counts, " effective=", counts, " pity=", forced, " max_dry=", max_dry)

func _validate_resale(random: RandomNumberGenerator) -> void:
	for level in [1, 30, 60, 100]:
		var actor := _new_actor("warrior", "f2p", random)
		actor["level"] = level
		actor["gold"] = 1100000
		# Purchase and liquidate all 10,000 normal packs. No positive-EV gold loop.
		var sold_total: int = 0
		for i in range(10):
			_check(Economy.purchase_pack(actor, "normal", 1000)["ok"], "buy 1000 normal keys for resale audit")
			var opened := Economy.open_pack(actor, "normal", -1, 0.0, random)
			_check(opened["ok"] and opened["count"] == 1000, "resale audit real opening")
			for rarity in range(6):
				sold_total += int(Economy.sell_rarity(actor, rarity)["gold"])
		_check(sold_total < 1100000, "resale no arbitrage lvl%d" % level)
		print("RESALE lv", level, " gold paid=1100000 returned=", sold_total, " ratio=", float(sold_total)/1100000.0)

func _whale(random: RandomNumberGenerator, cls: String) -> Dictionary:
	var p := _new_actor(cls, "whale", random)
	var before: int = Combat.power(p)
	_check(Economy.buy_crystals(p, "whale", 5)["ok"], "virtual 50k purchase")
	_check(int(p["donated"]) == 49995 and int(p["vip"]) == 8 and int(p["budget"]) == 250005, "VIP8 exact spending")
	var count: int = floori(float(p["crystals"]) / 1800.0)
	_check(count == 34, "~50k gives 34 mythic packs")
	_check(Economy.purchase_pack(p, "mythic", count)["ok"], "buy mythic keys")
	var loot := Economy.open_pack(p, "mythic", -1, 30.0, random)
	_check(loot["ok"], "open mythic keys")
	Economy.quick_equip(p)
	var mythic: int = 0
	var mythical_weapon: bool = false
	for item in loot["items"]:
		if item["rarity"] == 5:
			mythic += 1
			if item["slot"] == "weapon":
				mythical_weapon = true
	var equipped_mythic: int = 0
	for item in p["equipment"].values():
		if item["rarity"] == 5:
			equipped_mythic += 1
	_check(int(p["level"]) == 1, "donation grants no direct XP")
	return {"actor":p, "mythics":mythic, "equipped_mythic":equipped_mythic, "mythical_weapon":mythical_weapon, "power":Combat.power(p), "base_power":before}

func _f2p_farm(random: RandomNumberGenerator, cls: String, battles: int = 180) -> Dictionary:
	var p := _new_actor(cls, "f2p", random)
	var before: int = Combat.power(p)
	var progress: Dictionary = {}
	var dungeons: Array = Combat.dungeons()
	var wins: int = 0
	var purchases: int = 0
	var min_first_power: int = before
	for step in range(battles):
		# When a higher unlocked dungeon is available, attempt it. A loss makes
		# the next attempt a farm of the last beaten stage until ready again.
		var now: float = float(step) * 7.0
		if Economy.daily_available(p, now):
			Economy.claim_daily(p, now)
		var free: int = Economy.available_pack_count(p, "free", now)
		if free > 0:
			Economy.open_pack(p, "free", -1, now, random)
		for pack_id in ["normal", "elite", "legendary"]:
			if Economy.available_pack_count(p, pack_id, now) > 0:
				Economy.open_pack(p, pack_id, -1, now, random)
		Economy.quick_equip(p)
		var selected_dungeon: int = 0
		var selected_stage: int = 1
		for i in range(dungeons.size()):
			var dungeon: Dictionary = dungeons[i]
			if int(dungeon["min_level"]) <= int(p["level"]):
				var stage: int = mini(int(progress.get(i, 0)) + 1, dungeon["stages"].size())
				if int(dungeon["stages"][stage-1]["min_level"]) <= int(p["level"]):
					selected_dungeon = i
					selected_stage = stage
		if step % 3 == 2:
			# guaranteed fallback to previously beaten stage, not synthetic rewards.
			selected_stage = maxi(1, int(progress.get(selected_dungeon, 0)))
			if int(progress.get(selected_dungeon, 0)) == 0:
				for i in range(selected_dungeon - 1, -1, -1):
					if int(progress.get(i, 0)) > 0:
						selected_dungeon = i
						selected_stage = int(progress[i])
						break
		var foe := Combat.enemy(selected_dungeon, selected_stage)
		var result := Combat.fight(p, foe, random, false)
		if result["won"]:
			wins += 1
			var stage := Combat.stage_info(selected_dungeon, selected_stage)
			progress[selected_dungeon] = maxi(selected_stage, int(progress.get(selected_dungeon, 0)))
			Economy.grant_rewards(p, int(stage["gold"]), int(stage["xp"]), stage, random)
		Economy.quick_equip(p)
		for rarity in [0,1,2]:
			Economy.sell_rarity(p, rarity)
		if step % 4 == 0 and int(p["gold"]) >= 350:
			Economy.purchase_pack(p, "normal", 2)
			Economy.open_pack(p, "normal", 2, now, random)
			purchases += 2
			Economy.quick_equip(p)
		elif step % 5 == 0:
			var best_slot: String = ""
			var lowest_score: float = INF
			for slot in p["equipment"]:
				var gear: Dictionary = p["equipment"][slot]
				var price: int = Economy.upgrade_cost(gear)
				if price > 0 and price < int(p["gold"]) / 2:
					var item_score: float = Economy.item_score(gear, cls)
					if item_score < lowest_score:
						best_slot = slot
						lowest_score = item_score
			if not best_slot.is_empty():
				Economy.upgrade(p, str(p["equipment"][best_slot]["id"]),random)
		if step < 15:
			min_first_power = maxi(min_first_power, Combat.power(p))
	_check(int(p["donated"]) == 0 and int(p["vip"]) == 0, "F2P remains F2P")
	_check(wins > 0 and (battles < 80 or int(p["level"]) >= 10), "F2P progression possible " + cls)
	return {"actor":p, "wins":wins, "battles":battles,"progress":progress,"level":p["level"],
		"base_power":before, "power_15":min_first_power, "power":Combat.power(p),
		"gold":p["gold"], "crystals":p["crystals"], "normal_packs":purchases}

func _initialize() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 934804
	_validate_basic(random)
	_validate_odds(random)
	_validate_resale(random)
	var whale_weapon: int = 0
	var whale_mythic: int = 0
	var whale_ratio := 0.0
	for i in range(60):
		var cls: String = ["warrior","assassin","mage"][i % 3]
		var result := _whale(random, cls)
		whale_weapon += int(result["mythical_weapon"])
		whale_mythic += int(result["mythics"])
		whale_ratio += float(result["power"]) / float(result["base_power"])
	print("WHALES n=60, spent=49995 each, mythic weapon=", whale_weapon,
		"/60 avg myths=", float(whale_mythic)/60.0, " avg combat power multiplier=", whale_ratio/60.0)
	_check(whale_mythic >= 15 and whale_mythic <= 65, "34 expensive packs average <1 mythic, meaningful but no certainty")
	_check(whale_ratio/60.0 >= 1.8, "donation remains meaningfully stronger through epic/legendary gear")
	var exceptionally_named: int = 0
	for i in range(5000):
		var special_item := Economy.generate_item(30,[0,0,0,0,0,100],random,"QA mythic")
		var special: Dictionary = special_item["special_affix"]
		if not special.is_empty():
			exceptionally_named += 1
			_check(float(special_item["bonus_stats"][special["stat"]]) >= float(special["bonus"]), "named exceptional affix provides real stats")
	_check(exceptionally_named >= 55 and exceptionally_named <= 150, "conditional 2 percent mythic exceptional affix")
	print("ULTRA_AFFIX ", exceptionally_named, "/5000 forced mythic items")
	# Explicit early arena experiment: compare the same class and game time.
	for cls in ["warrior","assassin","mage"]:
		var wins_f2p: int = 0
		var ratios: float = 0.0
		var early_level: float = 0.0
		for i in range(12):
			var early := _f2p_farm(random, cls, 5)
			var rich := _whale(random, cls)
			early_level += float(early["level"])
			ratios += float(rich["power"]) / float(early["power"])
			for j in range(10):
				if Combat.fight(early["actor"], rich["actor"], random, false)["won"]:
					wins_f2p += 1
		print("EARLY 30 min ~5 farming actions ", cls, ": f2p level=", early_level/12.0, " whale/f2p power=", ratios/12.0, " F2P arena wins=", wins_f2p, "/120")
		_check(wins_f2p < 42, "early whale clear advantage for class " + cls)
	for cls in ["warrior","assassin","mage"]:
		for replay in range(4):
			var f2p := _f2p_farm(random, cls)
			var p: Dictionary = f2p["actor"]
			f2p.erase("actor")
			print("FREE ", cls, " seed# ", replay, " ", f2p)
			var rival := _whale(random, cls)
			var wins: int = 0
			for j in range(20):
				if Combat.fight(p, rival["actor"], random, false)["won"]:
					wins += 1
			_check(wins > 0, "F2P eventual competitive against early whale " + cls)
			print("F2P evolved vs lvl1 VIP8: ", wins, "/20")
	print("ECONOMY TESTS ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(failures)
