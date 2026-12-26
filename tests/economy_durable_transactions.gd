extends SceneTree
## Actual Game wrappers with real save failures. No global world ticks.
const Economy = preload("res://scripts/economy.gd")
const Guild = preload("res://scripts/guilds.gd")
const Auction = preload("res://scripts/auction.gd")

var game: Node
var checks := 0
var failures := 0
var pack_signals := 0
var pack_committed_before_signal := false
var notices: Array[String] = []
var path: String

func _initialize() -> void:
	_run.call_deferred()

func check(ok: bool, label: String) -> void:
	checks += 1
	print("CHECK ", "PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func _state(freeze: bool = false) -> Dictionary:
	var state: Dictionary = game._capture_save_state(0.0)
	return state.duplicate(true) if freeze else state

func _on_pack(items: Array) -> void:
	pack_signals += 1
	var disk: Variant = game._read_save_data(path)
	pack_committed_before_signal = disk is Dictionary and disk.get("player") == game.player and disk.get("rng_state") == game.rng.state and not items.is_empty()

func _fault_then_commit(label: String, action: Callable, is_pack: bool = false, fail_rename: bool = false) -> Dictionary:
	check(game.save_game(), label + ": durable baseline")
	var before := _state(true)
	var player_ref: Dictionary = game.player
	var npc_refs: Array = game.npcs.duplicate()
	var guild_refs: Array = game.guilds.duplicate()
	notices.clear()
	var disk_sha := FileAccess.get_sha256(path)
	var signal_count := pack_signals
	var missing := "user://economy-no-parent-%d/save.invalid" % OS.get_process_id()
	var blocked := "user://economy-blocked-dir-%d" % OS.get_process_id()
	if fail_rename:
		DirAccess.make_dir_absolute(ProjectSettings.globalize_path(blocked))
	game.save_path = blocked if fail_rename else missing
	var failed: Dictionary = action.call()
	check(not failed.get("ok", false), label + ": save failure rejects")
	var identical := _state() == before
	var canonical: bool = is_same(player_ref, game.player) and game.guilds.size() == guild_refs.size()
	for i in npc_refs.size():
		canonical = canonical and is_same(npc_refs[i], game.get_actor(str(npc_refs[i]["id"])))
	if canonical:
		for i in guild_refs.size():
			canonical = canonical and is_same(guild_refs[i], game.guilds[i])
	check(identical and canonical, label + ": exact live state/RNG and canonical identities restored")
	check(FileAccess.get_sha256(path) == disk_sha and pack_signals == signal_count and notices.size() == 1 and notices[0] == str(failed.get("error", "")), label + ": committed file, reveal and success notice unchanged")
	game.save_path = path
	if fail_rename:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(blocked + ".tmp"))
		DirAccess.remove_absolute(ProjectSettings.globalize_path(blocked))
	# Reload for critical pack/guild/auction scenarios and to isolate old
	# baseline failures. Other successful rollbacks need no redundant load.
	if not identical or not canonical or is_pack or label in ["guild_grant_treasury", "auction_buy"]:
		check(game.load_game(false) and _state() == before, label + ": disk reload unchanged")
	signal_count = pack_signals
	var committed: Dictionary = action.call()
	check(committed.get("ok", false), label + ": same actual operation commits")
	if is_pack:
		check(pack_signals == signal_count + 1 and pack_committed_before_signal, label + ": reveal happens only after successful commit")
	var saved: Variant = game._read_save_data(path)
	if saved is Dictionary:
		saved["saved_at_unix"] = 0.0
	check(saved is Dictionary and saved == _state(), label + ": successful state/RNG persisted exactly")
	if is_pack or label in ["guild_grant_treasury", "auction_buy"]:
		var after := _state(true)
		check(game.load_game(false) and _state() == after, label + ": successful reload exact")
	return committed

func _loot(actor: Dictionary, rarity: int) -> Dictionary:
	var weights: Array = [0,0,0,0,0,0]
	weights[rarity] = 100
	return Economy.grant_rewards(actor, 0, 0, {"chance":1.0, "tier":3, "weights":weights, "source":"QA fixture"}, game.rng)["items"][0]

func _detached(label: String, action: Callable) -> void:
	var state := _state(true)
	var shadow: Dictionary = game.player.duplicate(true)
	var old_shadow: Dictionary = shadow.duplicate(true)
	var result: Dictionary = action.call(shadow)
	var same := _state() == state
	check(not result.get("ok", false) and same and shadow == old_shadow, "detached " + label + ": rejected without mutation")
	# Reset only when deliberately running against the old broken revision.
	if not same:
		check(game.load_game(false), "detached " + label + ": restore baseline")

func _run() -> void:
	game = root.get_node("Game")
	game.set_process(false)
	game.save_enabled = false
	path = "user://economy_transaction_qa_%d.save" % OS.get_process_id()
	game.save_path = path
	check(game.create_character("Economy Durable QA",0,"berserker","QA","whale",20261226).get("ok",false), "actual seeded world")
	game.set_speed(0)
	game.player["gold"] = 1000000
	game.player["crystals"] = 100000
	game.player["pity"]["mythic"] = 79
	game.pack_opened.connect(_on_pack)
	game.notice.connect(func(message: String): notices.append(message))
	game.save_enabled = true
	_fault_then_commit("buy_pack", func(): return game.buy_pack("mythic", 2))
	# Probe exact deterministic item/RNG on a detached fixture, never a real extra draw.
	var test_player: Dictionary = game.player.duplicate(true)
	var probe := RandomNumberGenerator.new()
	probe.seed = game.rng.seed
	probe.state = game.rng.state
	var expected := Economy.open_pack(test_player, "mythic", 1, game.calendar_minutes(), probe)
	var opened := _fault_then_commit("mythic pack temp-open failure", func(): return game.open_pack("mythic", 1), true)
	check(opened.get("items", []) == expected["items"] and game.rng.state == probe.state and int(opened["items"][0]["rarity"]) == 5, "exact pity and item identity/RNG vs unchanged Economy")
	_fault_then_commit("mythic pack rename failure", func(): return game.open_pack("mythic", 1), true, true)
	var gear := _fault_then_commit("buy_gear", func(): return game.buy_gear("weapon"))
	var gear_id: String = str(gear["item"]["id"])
	_fault_then_commit("sell", func(): return game.sell(gear_id))
	var rarity: int = int(game.player["inventory"][0]["rarity"])
	_fault_then_commit("sell_rarity", func(): return game.sell_rarity(rarity))
	_fault_then_commit("virtual buy_crystals", func(): return game.buy_crystals("medium", 2))
	_fault_then_commit("claim_daily", func(): return game.claim_daily())
	game.player["tower"] = 10
	_fault_then_commit("claim_tower_milestone", func(): return game.claim_tower_milestone(10))
	# Explicit eligibility fixture only, no claim of naturally completed collection.
	for slot in Economy.SLOTS:
		game.player["collections"]["legendary"][slot] = true
	_fault_then_commit("claim_collection", func(): return game.claim_collection("legendary_wardrobe"))
	# Guild founding affects multiple guild request lists. Detached actor is invalid.
	check(game.save_game(), "before guild founding")
	_detached("create guild", func(shadow): return Guild.create(game, shadow, "Detached guild"))
	_fault_then_commit("guild_create", func(): return game.guild_create("Economy Durable Guild", true))
	check(game.save_game(), "canonical guild exists")
	_detached("contribute", func(shadow): return Guild.contribute(game, shadow, 100))
	_detached("invest", func(shadow): return Guild.invest(game, shadow, 100))
	_detached("grant_treasury", func(shadow): return Guild.grant_treasury(game, shadow, "player", 50))
	_detached("leave", func(shadow): return Guild.leave(game, shadow))
	_fault_then_commit("guild_contribute", func(): return game.guild_contribute(1000))
	_fault_then_commit("guild_invest", func(): return game.guild_invest(100))
	var recruit_id: String
	for npc in game.npcs:
		if Guild.guild_of(game, npc).is_empty():
			recruit_id = str(npc["id"])
			break
	check(not recruit_id.is_empty() and Guild.apply(game, game.get_actor(recruit_id), str(game.player["guild_id"])).get("ok", false), "real NPC guild member")
	_fault_then_commit("guild_grant_treasury", func(): return game.guild_grant_treasury(recruit_id, 200))
	# Transfer a generated real item into bank custody; exercise the real allocator.
	var guild: Dictionary = Guild.guild_of(game, game.player)
	var bank_owner: Dictionary = Guild._bank_owner(guild)
	var loot_id := str(_loot(game.player, 4)["id"])
	check(Economy.transfer_owned_item(game.player, bank_owner, loot_id).get("ok",false), "valid owned loot fixture")
	guild["bank"] = bank_owner["inventory"]
	check(game.save_game(), "before allocation")
	_detached("allocate_loot", func(shadow): return Guild.allocate_loot(game, shadow, loot_id, recruit_id))
	_fault_then_commit("guild_allocate_loot", func(): return game.guild_allocate_loot(loot_id, recruit_id))
	_fault_then_commit("guild_leave", func(): return game.guild_leave())
	# Real auction cross-actor settlement with a prior NPC bidder.
	var seller_id := str(game.npcs[0]["id"])
	var bidder_id := str(game.npcs[1]["id"])
	game.get_actor(seller_id)["gold"] = 100000
	game.get_actor(bidder_id)["gold"] = 100000
	var item_id := str(_loot(game.get_actor(seller_id), 4)["id"])
	var listing := Auction.list_item(game, game.get_actor(seller_id), item_id, 100, 500, 60)
	var list_id := str(listing["id"])
	check(listing.get("ok",false) and Auction.bid(game, game.get_actor(bidder_id), list_id, 100).get("ok",false), "real listing and prior NPC bid")
	_fault_then_commit("auction_bid", func(): return game.auction_bid(list_id, 130))
	# New genuine outbid ensures the buy-now test must refund a *different*
	# NPC bidder and credit the seller, not simply debit the player's balance.
	check(Auction.bid(game, game.get_actor(bidder_id), list_id, 160).get("ok",false), "real NPC outbids player before buy-now")
	_fault_then_commit("auction_buy", func(): return game.auction_buy(list_id))
	var sell_id := str(_loot(game.player, 3)["id"])
	var own_listing := _fault_then_commit("auction_list", func(): return game.auction_list(sell_id, 100, 500, 60))
	var own_list_id := str(own_listing["id"])
	_fault_then_commit("auction_cancel", func(): return game.auction_cancel(own_list_id))
	game.auction_state["pending_gold"]["player"] = 77 # explicit pending refund fixture
	_fault_then_commit("auction_claim_pending", func(): return game.auction_claim_pending())
	game.save_enabled = false
	var signals_before := pack_signals
	check(game.open_pack("free",1).get("ok",false) and pack_signals == signals_before+1, "explicit no-save QA mode still works")
	print("ECONOMY DURABLE checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
