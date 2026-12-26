extends SceneTree
# Headless adversarial and accounting test. Uses only its own isolated save.
# XDG_DATA_HOME=/tmp/rubezh-econ-qa godot --headless --path . --script res://tests/economy_adversarial.gd
const Economy = preload("res://scripts/economy.gd")
const Combat = preload("res://scripts/combat.gd")
const GameScript = preload("res://scripts/game.gd")
const INT64_MAXIMUM: int = 9223372036854775807
var failures: int = 0

func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ", label)

func _new_actor(cls: String, rng: RandomNumberGenerator, mode: String = "f2p") -> Dictionary:
	return Economy.init_player({"id":"qa-"+cls, "nick":"QA", "class_id":cls}, mode, rng)

func _actual_owned(p: Dictionary) -> Dictionary:
	var ids: Dictionary = {}
	for item in p["inventory"]:
		check(not ids.has(item["id"]), "duplicate inventory ID")
		ids[item["id"]] = true
	for item in p["equipment"].values():
		check(not ids.has(item["id"]), "duplicate equipped ID")
		ids[item["id"]] = true
	return ids

func _adversarial_values() -> void:
	var random := RandomNumberGenerator.new()
	random.seed = 73628
	var p := _new_actor("warrior", random, "sandbox")
	var snapshot: Dictionary = p.duplicate(true)
	for count in [0,-2,INT64_MAXIMUM,1001]:
		check(not Economy.purchase_pack(p, "normal", count)["ok"], "reject invalid purchase count")
		check(p == snapshot, "invalid purchase leaves actor unchanged")
		check(not Economy.open_pack(p, "normal", count, 0, random)["ok"], "reject invalid opening")
		check(p == snapshot, "invalid opening leaves actor unchanged")
		check(not Economy.buy_crystals(p, "whale", count)["ok"], "reject invalid currency bundle count")
		check(p == snapshot, "invalid currency purchase leaves actor unchanged")
	check(not Economy.sell(p, "unknown")["ok"] and not Economy.equip(p, "unknown")["ok"] and not Economy.upgrade(p, "unknown")["ok"], "unknown item rejected")
	check(p == snapshot, "bad item operations atomic")
	p["keys"]["normal"] = Economy.MAX_KEYS
	snapshot = p.duplicate(true)
	check(not Economy.purchase_pack(p, "normal", 1)["ok"] and p == snapshot, "key stack cannot overflow")
	p["crystals"] = Economy.MAX_BALANCE - 1
	snapshot = p.duplicate(true)
	check(not Economy.buy_crystals(p, "whale")["ok"] and p == snapshot, "crystal saturation rejects paid operation")
	p["gold"] = Economy.MAX_BALANCE - 1
	var sold_before: int = int(p["gold"])
	var drop := Economy.grant_rewards(p, INT64_MAXIMUM, INT64_MAXIMUM, {"chance":1.0}, random)
	check(int(p["gold"]) == Economy.MAX_BALANCE and drop["gold"] == 1, "huge reward saturated, actual credited amount reported")
	check(int(p["level"]) == Economy.MAX_LEVEL and int(p["xp"]) >= 0 and int(p["xp"]) <= Economy.xp_needed(Economy.MAX_LEVEL), "huge XP never wraps or exceeds level cap")
	check(int(p["gold_earned"]) >= 0 and int(p["xp_earned"]) <= Economy.MAX_BALANCE, "ledger saturates without wrapping")
	check(int(p["gold"]) > sold_before, "positive overflow never becomes negative")
	var item: Dictionary = drop["items"][0]
	var item_id: String = item["id"]
	snapshot = p.duplicate(true)
	check(not Economy.sell(p, item_id)["ok"] and p == snapshot, "sell at full wallet does not lose item")
	check(not Economy.sell_rarity(p, int(item["rarity"]))["ok"] and p == snapshot, "bulk sale at full wallet atomic")
	p["gold"] = 10000000
	var gold_before: int = int(p["gold"])
	var sale: Dictionary = Economy.sell(p, item_id)
	check(sale["ok"] and int(p["gold"]) == gold_before + int(sale["gold"]), "one sale paid")
	var paid: int = int(p["gold"])
	check(not Economy.sell(p, item_id)["ok"] and int(p["gold"]) == paid, "same item cannot sell twice")
	# Resetting the RNG deliberately must not create duplicate inventory IDs.
	random.seed = 123456
	var first := Economy.grant_rewards(p, 0, 0, {"chance":1.0,"tier":1}, random)
	random.seed = 123456
	var second := Economy.grant_rewards(p, 0, 0, {"chance":1.0,"tier":1}, random)
	check(first["items"][0]["id"] != second["items"][0]["id"], "serial prevents identical RNG drop ID collision")
	var equip_id: String = str(first["items"][0]["id"])
	var total_before: int = _actual_owned(p).size()
	check(Economy.equip(p, equip_id)["ok"], "equip once")
	check(not Economy.equip(p, equip_id)["ok"], "second equip cannot clone item")
	check(_actual_owned(p).size() == total_before, "equip conserved inventory/equipment count")
	check(not Economy.sell(p, equip_id)["ok"], "equipped item cannot sell")
	var attempts: int = 0
	var held: Dictionary = Economy.find_item(p,equip_id)
	while int(held["upgrade"])<Economy.MAX_UPGRADE and attempts<1000:
		attempts+=1
		var before_rank: int = int(held["upgrade"])
		var before_gold: int = int(p["gold"])
		var cost: int = Economy.upgrade_cost(held)
		var result: Dictionary = Economy.upgrade(p,equip_id,random)
		check(result["ok"] and int(p["gold"])==before_gold-cost,"valid consecutive paid enhancement")
		if not result["ok"]:break
		check(int(held["upgrade"])==before_rank+(1 if result["upgraded"] else 0),"paid success or unchanged attained rank")
	check(int(held["upgrade"])==Economy.MAX_UPGRADE,"cap reached solely via actual paid attempts")
	snapshot = p.duplicate(true)
	check(not Economy.upgrade(p,equip_id)["ok"] and p == snapshot, "upgrade cap prevents free extra enhancement")
	var fake := _new_actor("assassin", random)
	fake["budget"] = -2
	fake["vip"] = 10
	check(not Economy.buy_crystals(fake, "small")["ok"] and fake["budget"] == 0 and fake["vip"] == 0, "negative finite budget not unlimited; VIP derived from actual spend")
	check(Economy.open_pack(fake,"free",-1,1440.0,random)["ok"], "day1 free chest")
	check(not Economy.open_pack(fake,"free",-1,0.0,random)["ok"], "backdated time cannot duplicate free chest")

func _save_roundtrip() -> void:
	var game = GameScript.new()
	game.save_path = "user://economy_adversarial_%d.save" % OS.get_process_id()
	game.save_enabled = false
	check(game.create_character("EconomyQA", 0, "warrior", "QA", "sandbox", 730991)["ok"], "create isolated actual server")
	var actor_count: int = game.npcs.size()
	check(actor_count == 1000, "persistent actual server count")
	var p: Dictionary = game.player
	check(Economy.buy_crystals(p,"mega",100)["ok"], "actual sandbox virtual purchase setup")
	check(Economy.purchase_pack(p,"mythic",800)["ok"], "actual mythic keys setup")
	var found_pity: bool = false
	for i in range(799):
		check(Economy.open_pack(p,"mythic",1,game.time_min,game.rng)["ok"], "real pre-save mythic roll")
		if int(p["pity"]["mythic"]) == 79:
			found_pity = true
			break
	check(found_pity, "real RNG establishes 79 dry mythic openings")
	check(Economy.claim_daily(p,game.calendar_minutes())["ok"], "daily claim before save")
	check(Economy.open_pack(p,"free",-1,game.calendar_minutes(),game.rng)["ok"], "all free chests before save")
	var pre_save: Dictionary = p.duplicate(true)
	var pre_rng: int = game.rng.state
	var pre_world_time: float = game.time_min
	game.save_enabled = true
	check(game.save_game(), "actual FileAccess save at pity=79")
	# Simulate expected outcome without overwriting on-disk save, then restore.
	var expected := Economy.open_pack(p,"mythic",1,game.time_min,game.rng)
	check(expected["ok"] and expected["items"][0]["rarity"] == 5 and expected["items"][0]["pity_guaranteed"], "actual next roll is guaranteed")
	var expected_item: Dictionary = expected["items"][0].duplicate(true)
	check(game.load_game(false), "restore actual saved state before roll")
	check(game.player == pre_save and game.rng.state == pre_rng and game.time_min == pre_world_time and game.npcs.size() == actor_count, "exact player/pity/keys/serial/RNG/time save state")
	check(not game.claim_daily()["ok"], "daily claim not duplicated after reload")
	check(not game.open_pack("free",-1)["ok"], "free chests not duplicated after reload")
	var replay: Dictionary = game.open_pack("mythic",1)
	check(replay["ok"] and replay["items"][0] == expected_item, "saved RNG+serial reproduce exact guaranteed item, not randomized reload")
	var remaining: int = game.player["keys"]["mythic"]
	check(game.load_game(false), "load latest post-pack save")
	check(game.player["keys"]["mythic"] == remaining and game.player["pity"]["mythic"] == 0, "key consumed and guarantee reset persisted")
	var sold_id: String = str(replay["items"][0]["id"])
	check(game.sell(sold_id)["ok"], "actual Game sell wrapper")
	var sold_gold: int = int(game.player["gold"])
	check(game.load_game(false), "load post-sale save")
	check(not game.sell(sold_id)["ok"] and int(game.player["gold"]) == sold_gold, "actual sell cannot be duplicated after reload")
	# A strong test actor has genuinely entered and defeated/attempted the boss;
	# per-cycle entitlement must remain used after save and reload whether win or loss.
	game.player["level"] = 60
	game.player["xp"] = 0
	game.player["gold"] = 100000
	for slot in Economy.SLOTS:
		check(Economy.buy_gear(game.player,slot,game.rng)["ok"], "strong boss test gear")
	Economy.quick_equip(game.player)
	var boss: Dictionary = game.player_boss()
	check(boss["ok"] and int(boss.get("winner", 1)) == 0 and not boss.get("reward", {}).is_empty(), "real world boss victory with actual reward")
	print("Boss receipt winner=", boss.get("winner"), " reward_gold=", boss.get("reward",{}).get("gold",0), " reward_items=", boss.get("reward",{}).get("items",[]).size())
	var boss_won: bool = int(boss.get("winner",1)) == 0
	var boss_before: Dictionary = game.player.duplicate(true)
	check(game.save_game(), "save consumed boss entitlement")
	check(game.load_game(false), "load consumed boss entitlement")
	check(not game.player_boss()["ok"] and game.player == boss_before, "same world boss cycle cannot repeat or duplicate rewards")
	check(_actual_owned(game.player).size() == game.player["inventory"].size() + game.player["equipment"].size(), "loaded all distinct item IDs")
	print("SAVE QA actors=", actor_count, " pity_replay=", expected_item["name"], " id=", expected_item["id"], " boss_won=", boss_won)
	# Offline simulation across midnight: world advances from real saved state,
	# not free arbitrary currency/gear grants to the absent player.
	var offline_start_time: float = game.time_min
	var frozen_player: Dictionary = game.player.duplicate(true)
	var pre_totals: Dictionary = game._world_metrics()
	var offline_duration: int = 400
	check(game.save_game(Time.get_unix_time_from_system() - offline_duration * 60.0), "backdate isolated test save")
	check(game.load_game(true, false), "actual synchronous offline catch-up")
	var summary: Dictionary = game.offline_summary.duplicate(true)
	check(game.time_min == offline_start_time + offline_duration and summary.get("done", false), "offline catchup exact duration")
	check(game.npcs.size() == 1000 and game.player == frozen_player, "offline retains 1000 NPC identities and does not award absent player")
	var totals_after: Dictionary = game._world_metrics()
	check(totals_after["fights"] > pre_totals["fights"] and totals_after["packs"] > pre_totals["packs"], "offline actual activity and packs")
	check(totals_after["donated"] - pre_totals["donated"] == summary["npc_spent"], "offline spending summary reconciles")
	check(totals_after["packs"] - pre_totals["packs"] == summary["npc_packs"], "offline pack summary reconciles")
	for actor in game.npcs:
		check(int(actor["budget"]) >= 0 and int(actor["gold"]) >= 0 and int(actor["crystals"]) >= 0, "offline nonnegative economy")
		check(int(actor["donated"]) + int(actor["budget"]) == int(actor["initial_budget"]), "offline virtual budget conserved")
		check(int(actor["vip"]) == Economy.vip_for_spending(int(actor["donated"])), "offline VIP follows purchases")
		var actual_ids: Dictionary = _actual_owned(actor)
		check(actual_ids.size() == actor["inventory"].size() + actor["equipment"].size(), "offline unique actor items")
	var resumed_player: Dictionary = game.player.duplicate(true)
	var resumed_npcs: Array = game.npcs.duplicate(true)
	var resumed_time: float = game.time_min
	var resumed_rng: int = game.rng.state
	check(game.load_game(true,false), "immediate reload after offline saved")
	check(game.player == resumed_player and game.npcs == resumed_npcs and game.time_min == resumed_time and game.rng.state == resumed_rng, "offline rewards not replayed on consecutive load")
	check(game.claim_daily()["ok"], "new calendar day gift becomes available")
	check(game.open_pack("free",-1)["ok"], "new calendar day free chests available")
	check(game.load_game(false), "new-day rewards save")
	check(not game.claim_daily()["ok"] and not game.open_pack("free",-1)["ok"], "new-day rewards also non-duplicable")
	# Asynchronous catch-up must block user spending until the world reaches now.
	check(game.save_game(Time.get_unix_time_from_system() - 300.0), "backdate async test 5 minutes")
	check(game.load_game(true,true) and game.offline_catchup_active, "asynchronous offline begins")
	var pending_player: Dictionary = game.player.duplicate(true)
	check(not game.buy_pack("normal",1)["ok"] and game.player == pending_player, "no transactions during incomplete offline state")
	var iterations: int = 0
	while game.offline_catchup_active and iterations < 20:
		game._process_offline()
		iterations += 1
	check(not game.offline_catchup_active and game.offline_summary.get("done",false) and game.time_min == resumed_time + 5.0, "asynchronous offline completes and advances exactly")
	print("OFFLINE QA ", summary, " second async=", game.offline_summary)
	game.reset_game() # only unique test-generated save_path, never the default player save.
	game.free()

func _long_f2p(seed_value: int, cls: String) -> void:
	var random := RandomNumberGenerator.new()
	random.seed = seed_value
	var p := _new_actor(cls, random)
	var clock = GameScript.new()
	var rest_count: int = 0
	var progress: Dictionary = {}
	var dungeons: Array = Combat.dungeons()
	var expected_gold: int = int(p["gold"])
	var expected_crystals: int = int(p["crystals"])
	var expected_key_counts: Dictionary = p["keys"].duplicate(true)
	var sold_items: int = 0
	var total_xp: int = 0
	var wins: int = 0
	var losses: int = 0
	var now: float = 0.0
	for step in range(500):
		# A paced actor plays intermittently, with varied decisions. No grants
		# based merely on elapsed time: each non-daily unit follows a real action.
		now += random.randf_range(3.0, 12.0)
		clock.time_min = now
		if clock.energy_of(p) < int(GameScript.ENERGY_COST["dungeon"]):
			# Use the actual game's energy-regeneration formula. Time spent
			# resting cannot directly grant combat rewards or levels.
			now += 5.0
			clock.time_min = now
			rest_count += 1
		check(clock._consume_energy(p,"dungeon"), "paced fight consumes real stamina")
		if Economy.daily_available(p, now):
			var daily := Economy.claim_daily(p, now)
			expected_gold += int(daily["gold"])
			expected_crystals += int(daily["crystals"])
			for key in daily["keys"]:
				expected_key_counts[key] += int(daily["keys"][key])
		if Economy.available_pack_count(p,"free",now) > 0:
			Economy.open_pack(p,"free",-1,now,random)
		for pack_id in ["normal","elite","legendary","mythic"]:
			if Economy.available_pack_count(p,pack_id,now) > 0:
				var paid := Economy.open_pack(p,pack_id,-1,now,random)
				expected_key_counts[pack_id] -= int(paid["count"])
		Economy.quick_equip(p)
		var d: int = 0
		var stage: int = 1
		for i in range(dungeons.size()):
			var next_stage: int = mini(int(progress.get(i,0))+1,dungeons[i]["stages"].size())
			if int(dungeons[i]["min_level"]) <= int(p["level"]) and int(dungeons[i]["stages"][next_stage-1]["min_level"]) <= int(p["level"]):
				d = i
				stage = next_stage
		if random.randf() < 0.34 and not progress.is_empty():
			for i in range(d,-1,-1):
				if int(progress.get(i,0)) > 0:
					d = i
					stage = int(progress[i])
					break
		var combat := Combat.fight(p,Combat.enemy(d,stage),random,false)
		if combat["won"]:
			wins += 1
			var entry := Combat.stage_info(d,stage)
			entry["source"] = dungeons[d]["name"]
			var result := Economy.grant_rewards(p,int(entry["gold"]),int(entry["xp"]),entry,random)
			expected_gold += int(result["gold"])
			expected_crystals += int(result["crystals"])
			total_xp += int(result["xp"])
			for key in result["keys"]:
				expected_key_counts[key] += int(result["keys"][key])
			progress[d] = maxi(stage,int(progress.get(d,0)))
		else:
			losses += 1
		Economy.quick_equip(p)
		# Routine liquidation; never sell equipped items. Actual ledger is
		# independently reconciled against every transaction.
		if step % 4 == 0:
			for rarity in [0,1,2]:
				var sold := Economy.sell_rarity(p,rarity)
				expected_gold += int(sold["gold"])
				sold_items += int(sold["count"])
		var action: float = random.randf()
		if action < 0.13 and expected_gold >= 700:
			var n: int = random.randi_range(1,4)
			var bought := Economy.purchase_pack(p,"normal",n)
			if bought["ok"]:
				expected_gold -= int(bought["cost"])
				expected_key_counts["normal"] += n
		elif action < 0.19 and expected_crystals >= 650:
			var bought := Economy.purchase_pack(p,"legendary",1)
			if bought["ok"]:
				expected_crystals -= int(bought["cost"])
				expected_key_counts["legendary"] += 1
		elif action < 0.27 and expected_gold >= 1000:
			var slot: String = Economy.SLOTS[random.randi_range(0,6)]
			var bought := Economy.buy_gear(p,slot,random)
			if bought["ok"]:
				expected_gold -= int(bought["cost"])
		elif action < 0.42:
			var slot: String = Economy.SLOTS[random.randi_range(0,6)]
			var item: Dictionary = p["equipment"].get(slot,{})
			if not item.is_empty() and int(Economy.upgrade_cost(item)) < expected_gold/2:
				var improved := Economy.upgrade(p,str(item["id"]),random)
				if improved["ok"]:
					expected_gold -= int(improved["cost"])
		check(expected_gold == int(p["gold"]) and expected_gold >= 0, "long F2P gold conservation")
		check(expected_crystals == int(p["crystals"]) and expected_crystals >= 0, "long F2P crystals conservation")
		check(expected_key_counts == p["keys"], "long F2P key conservation")
		check(int(p["donated"]) == 0 and int(p["vip"]) == 0 and int(p["budget"]) == 0, "non-donor remains non-donor")
		check(_actual_owned(p).size() == 7 + int(p["total_items"]) - sold_items, "long F2P item count conserved")
		var actual_level: int = 1
		var xp_left: int = total_xp
		while actual_level < Economy.MAX_LEVEL and xp_left >= Economy.xp_needed(actual_level):
			xp_left -= Economy.xp_needed(actual_level)
			actual_level += 1
		check(actual_level == int(p["level"]), "level derives solely from earned XP")
	check(int(p["level"]) >= 23 and progress.get(4,0) == 4, "long F2P all five dungeons reachable")
	print("LONG F2P seed=",seed_value," class=",cls," game_minutes=",roundi(now)," wins=",wins," losses=",losses,
		" level=",p["level"]," gold=",p["gold"]," crystals=",p["crystals"]," total_items=",p["total_items"]," sold=",sold_items," power=",Combat.power(p)," rests=",rest_count)
	clock.free()

func _initialize() -> void:
	_adversarial_values()
	_save_roundtrip()
	var seeds: Array[int] = [731, 9698, 118232, 933221, 78219, 9281]
	for i in range(seeds.size()):
		var cls: String = ["warrior","assassin","mage"][i % 3]
		_long_f2p(seeds[i],cls)
	print("ADVERSARIAL ECONOMY ", "PASS" if failures == 0 else "FAIL", " failures=",failures)
	quit(failures)
