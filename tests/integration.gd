extends SceneTree
# Run: XDG_DATA_HOME=/tmp/rubezh-test godot --headless --path . --script tests/integration.gd
const Economy = preload("res://scripts/economy.gd")
const Combat = preload("res://scripts/combat.gd")
const Auction = preload("res://scripts/auction.gd")
const Guild = preload("res://scripts/guilds.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	if condition:
		print("PASS ", message)
	else:
		push_error("FAIL " + message)
		failures += 1

func _metrics(game: Node, minute: int) -> Dictionary:
	var max_level := 0
	var max_vip := 0
	var total_spent := 0
	var total_packs := 0
	var total_pvp := 0
	var total_xp := 0
	var total_nonstarter := 0
	var unique := {}
	var whale: Dictionary = {}
	for npc: Dictionary in game.npcs:
		unique[npc["id"]] = true
		max_level = maxi(max_level, int(npc.get("level", 1)))
		max_vip = maxi(max_vip, int(npc.get("vip", 0)))
		total_spent += int(npc.get("donated", 0))
		total_packs += int(npc.get("total_packs", 0))
		total_pvp += int(npc.get("wins", 0)) + int(npc.get("losses", 0))
		total_xp += int(npc.get("xp_earned", 0))
		total_nonstarter += int(npc.get("total_items", 0))
		if str(npc.get("budget_mode", npc.get("mode", ""))) == "whale" and (whale.is_empty() or int(npc.get("donated", 0)) > int(whale.get("donated", 0))):
			whale = npc
		if int(npc.get("gold", 0)) < 0 or int(npc.get("crystals", 0)) < 0:
			failures += 1
			push_error("Negative balances: " + str(npc.get("nick", "")))
		if int(npc.get("vip", 0)) != Economy.vip_for_spending(int(npc.get("donated", 0))):
			failures += 1
			push_error("VIP != verified purchases: " + str(npc.get("nick", "")))
	check(unique.size() == 1000, "persistent IDs at minute %d" % minute)
	var best: Array = game.leaderboard("rating", 3)
	var top: Array = []
	for actor: Dictionary in best:
		top.append({"nick": actor.get("nick"), "rating": actor.get("rating"), "level": actor.get("level"), "vip": actor.get("vip")})
	var whale_gear: Array = []
	for item: Dictionary in whale.get("equipment", {}).values():
		whale_gear.append("%s (%s)" % [item.get("name"), item.get("rarity")])
	var snapshot := {"minute": minute, "npc": game.npcs.size(), "online": game.online_count(), "max_level": max_level, "max_vip": max_vip, "donated": total_spent, "packs": total_packs, "pvp_participations": total_pvp, "earned_xp": total_xp, "items": total_nonstarter, "top": top,
		"whale": {"nick": whale.get("nick"), "spent": whale.get("donated"), "vip": whale.get("vip"), "level": whale.get("level"), "rating": whale.get("rating"), "gear": whale_gear}}
	print("METRICS ", JSON.stringify(snapshot))
	return snapshot

func _run() -> void:
	var game: Node = root.get_node("Game")
	game.set_process(false)
	game.save_path = "user://integration_test.save"
	if FileAccess.file_exists(game.save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	game.reset_game()
	check(bool(game.create_character("Тест_герой", 2, "warrior", "Тестовый мир", "f2p", 5193781).get("ok", false)), "character creation")
	check(game.npcs.size() == 1000, "1000 NPC generated")
	var all_equal := true
	for npc: Dictionary in game.npcs:
		if int(npc["level"]) != 1 or int(npc["vip"]) != 0 or int(npc["donated"]) != 0:
			all_equal = false
	check(all_equal, "all NPC start level 1, VIP 0, no spending")
	_metrics(game, 0)
	check(not bool(game.buy_crystals("small").get("ok", false)), "F2P disallows virtual purchase without budget")
	check(bool(game.claim_daily().get("ok", false)), "daily gift")
	check(not bool(game.claim_daily().get("ok", false)), "daily gift cannot duplicate")
	check(bool(game.open_pack("free", 1).get("ok", false)), "free chest")
	check(not bool(game.open_pack("free", 1).get("ok", false)), "free chest cannot duplicate at VIP0")
	var won := false
	for i in range(8):
		var battle: Dictionary = game.player_dungeon(0, 1)
		check(bool(battle.get("ok", false)), "real combat %d" % i)
		if int(battle.get("winner", 1)) == 0:
			won = true
			check(not battle.get("reward", {}).is_empty(), "victory pays real loot/XP")
		if won:
			break
	check(won, "starter can win first dungeon stage")
	if won:
		check(int(game.player.get("progress", {}).get("0", 0)) >= 1, "cleared stage persisted in character")
		game.set_auto_farm(true)
		check(game.farm_enabled, "auto-farm on cleared stage")
	if int(game.player.get("gold", 0)) >= 110:
		check(bool(game.buy_pack("normal", 1).get("ok", false)), "purchase normal key")
		check(bool(game.open_pack("normal", 1).get("ok", false)), "open paid normal key")
	check(bool(game.quick_equip().get("ok", false)), "quick equip")
	var contenders: Array = game.arena_opponents()
	check(not contenders.is_empty(), "matched real NPC")
	if not contenders.is_empty():
		var rival: Dictionary = contenders[0]
		var sum_before := int(game.player["rating"]) + int(rival["rating"])
		var result: Dictionary = game.player_arena(str(rival["id"]))
		check(bool(result.get("ok", result.has("winner"))), "arena resolved")
		check(int(game.player["rating"]) + int(rival["rating"]) == sum_before, "Elo conserved")
		check(int(game.player.get("wins", 0)) + int(game.player.get("losses", 0)) >= 1, "arena history incremented")
	game.set_auto_farm(false)
	var test_whale: Dictionary = game.make_actor("Test virtual whale", "mage", 0, "whale", "testwhale")
	check(bool(Economy.buy_crystals(test_whale, "whale", 5).get("ok", false)), "purchase 49,995 virtual rubles")
	check(int(test_whale["vip"]) == 8 and int(test_whale["donated"]) == 49995, "VIP8 only after real 49,995 virtual budget deduction")
	check(int(test_whale["budget"]) == 250005, "budget debited by virtual purchase")
	var purchase := Economy.purchase_pack(test_whale, "mythic", 10)
	check(bool(purchase.get("ok", false)), "paid key bundle debits crystals")
	var opens := Economy.open_pack(test_whale, "mythic", 10, 0.0, game.rng)
	check(bool(opens.get("ok", false)) and opens.get("items", []).size() == 10, "ten-item pack")
	# Mythic gear is exceptionally rare: the advertised 80-opening guarantee,
	# not a forced ten-pack jackpot.
	var pity_actor: Dictionary = game.make_actor("Test guarantee", "mage", 0, "sandbox", "testpity")
	var threshold: int = int(Economy.pack_info("mythic").get("pity_threshold", 80))
	check(threshold == 80, "rare mythic guarantee threshold 80")
	check(bool(Economy.buy_crystals(pity_actor, "whale", 12).get("ok", false)), "virtual sandbox funds actual test packs")
	check(bool(Economy.purchase_pack(pity_actor, "mythic", threshold).get("ok", false)), "buy guarantee-series keys with real crystals")
	var series := Economy.open_pack(pity_actor, "mythic", threshold, 0.0, game.rng)
	var mythic := false
	for item: Dictionary in series.get("items", []):
		mythic = mythic or int(item.get("rarity", 0)) == 5
	check(bool(series.get("ok", false)) and mythic, "advertised actual mythic guarantee")
	# Real human→NPC auction transfer with canonical custody and no duplicate.
	var inventory: Array = game.player.get("inventory", [])
	if not inventory.is_empty():
		var item_id := str(inventory[0]["id"])
		var lot: Dictionary = game.auction_list(item_id, 10, 20, 60)
		check(bool(lot.get("ok", false)) and Economy.find_item(game.player, item_id).is_empty(), "listed item moved into escrow")
		if bool(lot.get("ok", false)):
			var buyer: Dictionary = {}
			for actor in game.npcs:
				if int(actor.get("gold", 0)) >= 20:
					buyer = actor
					break
			var sale: Dictionary = Auction.buy_now(game, buyer, str(lot["id"]))
			check(bool(sale.get("ok", false)) and not Economy.find_item(buyer, item_id).is_empty(), "real NPC buys player item")
			check(Economy.find_item(game.player, item_id).is_empty() and not bool(Auction.buy_now(game, buyer, str(lot["id"])).get("ok", false)), "settled lot cannot duplicate item")
	if int(game.player.get("gold", 0)) >= 220:
		var creation: Dictionary = game.guild_create("Интеграционный орден", true)
		check(bool(creation.get("ok", false)) and str(game.player.get("guild_rank", "")) == "leader", "real player founded a guild from gold")
		if bool(creation.get("ok", false)):
			check(bool(game.guild_contribute(20).get("ok", false)), "player actual treasury contribution")
	var start_ms := Time.get_ticks_msec()
	var prior_energy: int = game.energy_of()
	var prior_gold: int = game.player["gold"]
	var prior_xp: int = game.player["xp"]
	var rested: Dictionary = game.rest_player(15)
	check(bool(rested.get("ok", false)) and game.energy_of() >= prior_energy, "real rest restores energy")
	check(int(game.player["gold"]) == prior_gold and int(game.player["xp"]) == prior_xp, "rest gives no fake rewards")
	check(game.time_min >= 15.0, "rest advances the world")
	game.advance_minutes(maxi(0, 30-int(game.time_min)))
	var m30 := _metrics(game, 30)
	check(int(m30["earned_xp"]) > 0 and int(m30["items"]) > 0, "NPC progressed via activities by 30 min")
	check(int(m30["donated"]) > 0 and int(m30["max_vip"]) > 0 and int(m30["packs"]) > 0, "real autonomous economy by 30 min")
	game.advance_minutes(90)
	var m120 := _metrics(game, 120)
	game.advance_minutes(1320)
	var m1440 := _metrics(game, 1440)
	check(int(m1440["earned_xp"]) > int(m120["earned_xp"]), "long-running world progression")
	check(int(m1440["pvp_participations"]) > int(m30["pvp_participations"]), "long-running PvP")
	var guild_wars := 0
	var guild_raids := 0
	var guild_members := 0
	for guild: Dictionary in game.guilds:
		guild_wars += int(guild.get("war_count", 0))
		guild_raids += int(guild.get("raid_count", 0))
		guild_members += guild.get("members", []).size()
	print("GUILDS count=", game.guilds.size(), " members=", guild_members, " war_participations=", guild_wars, " raids=", guild_raids)
	print("AUCTIONS listings=", game.auction_state.get("listings", []).size(), " history=", game.auction_state.get("history", []).size(), " fees=", game.auction_state.get("fees_collected", 0))
	print("SIMULATION elapsed_ms=", Time.get_ticks_msec() - start_ms)
	var save_before: Dictionary = game.player.duplicate(true)
	var npc_before: Array = game.npcs.duplicate(true)
	var guild_before: Array = game.guilds.duplicate(true)
	var auction_before: Dictionary = game.auction_state.duplicate(true)
	var season_before: Dictionary = game.season_state.duplicate(true)
	var ranked_before: Dictionary = game.team_arena_data.duplicate(true)
	var rng_before: int = game.rng.state
	var time_before: float = game.time_min
	check(game.save_game(), "atomic save")
	game.player = {}
	game.npcs.clear()
	check(game.load_game(false), "load without offline catch-up")
	check(game.player == save_before and game.npcs == npc_before, "save identity and progression exactly preserved")
	check(game.rng.state == rng_before and game.time_min == time_before, "RNG and time restored")
	check(game.guilds == guild_before and game.auction_state == auction_before and game.season_state == season_before, "guilds, auction and season stores restored")
	check(game.team_arena_data == ranked_before, "ranked team roster, receipts, ratings and RNG restored")
	# These deep copies are only required for the equality assertions above.
	# Release stale 1000-actor graphs before the next atomic deserialization;
	# do not weaken the exact save comparison or any offline check.
	save_before.clear();npc_before.clear();guild_before.clear();auction_before.clear();season_before.clear();ranked_before.clear()
	# Deliberately age only this isolated test save; real offline x1 catch-up.
	var offline_player: Dictionary = game.player.duplicate(true)
	var offline_npcs: Array = game.npcs.duplicate(true)
	var off_start: float = game.time_min
	game.time_scale = 20
	check(game.save_game(Time.get_unix_time_from_system() - 1800.0), "age save by 30 real minutes")
	game.player = {}
	game.npcs.clear()
	check(game.load_game(true, false), "offline catch-up load")
	check(game.time_min >= off_start + 30.0 and game.time_min < off_start + 32.0, "offline real minutes at x1, no x20 multiplier")
	check(game.npcs != offline_npcs and game.npcs.size() == 1000, "offline NPCs actually acted")
	check(game.player == offline_player, "offline does not grant player new items, XP, gold or arena rating")
	offline_player.clear();offline_npcs.clear()
	check(bool(game.offline_summary.get("done", false)) and int(game.offline_summary.get("simulated_minutes", 0)) >= 30, "offline summary is completed")
	print("OFFLINE ", JSON.stringify(game.offline_summary))
	# Test cap metadata without replaying another twelve hours in this suite.
	check(game.save_game(Time.get_unix_time_from_system() - 60.0 * 2000.0), "age save beyond catch-up cap")
	check(game.load_game(true, true), "asynchronous offline initialization")
	check(game.offline_catchup_active and int(game.offline_summary.get("simulated_minutes", 0)) == 720 and bool(game.offline_summary.get("capped", false)), "offline cap is 12 real hours")
	# Reset to original file state without replay; this is a test-only branch.
	check(game.load_game(false), "restore durable baseline without catchup")
	game.save_enabled = false
	game.time_scale = 1
	var tick_before: float = game.display_time_minutes()
	game._last_tick_ms = Time.get_ticks_msec() - 60000
	game._process(0.0)
	check(absf(game.display_time_minutes() - tick_before - 1.0) < 0.1, "x1: 60 real seconds = 1 world minute")
	game.time_scale = 20
	tick_before = game.display_time_minutes()
	game._last_tick_ms = Time.get_ticks_msec() - 3000
	game._process(0.0)
	check(absf(game.display_time_minutes() - tick_before - 1.0) < 0.1, "x20: 3 real seconds = 1 world minute")
	print("INTEGRATION FAILURES=", failures)
	quit(0 if failures == 0 else 1)
