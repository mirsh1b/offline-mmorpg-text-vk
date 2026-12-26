extends SceneTree

# Regression: the offline summary reports NPC combat participations, across
# every settled battle kind, from the cumulative canonical stats ledger.
const GameScript = preload("res://scripts/game.gd")
var failures := 0

func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1

func _initialize() -> void:
	call_deferred("_run")

func npc_cumulative(game) -> int:
	var total := 0
	for actor in game.npcs:
		total += int(actor.get("combat_stats_totals", {}).get("battles", 0))
	return total

func offline_team_match() -> void:
	var game = GameScript.new()
	game.save_enabled = false
	game.create_character("Slot3 parity", 0, "warrior", "QA", "f2p", 929883)
	game.save_path = "user://offline_battle_participation_%d.save" % OS.get_process_id()
	game.save_enabled = true
	var before := npc_cumulative(game)
	check(game.save_game(Time.get_unix_time_from_system() - 125.0), "backdated isolated v4 save")
	check(game.load_game(true, false) and game.time_min == 2.0 and game.offline_summary.get("done", false), "actual two-minute offline catch-up")
	var team_participants := 0
	for actor in game.npcs:
		for row in actor.get("combat_stats_history", []):
			if row.get("kind", "") == "team_arena_2v2":
				team_participants += 1
	var actual := npc_cumulative(game) - before
	var reported := int(game.offline_summary.get("npc_fights", -1))
	print("OFFLINE actual=", actual, " summary=", reported, " team_2v2=", team_participants, " rng_state=", game.rng.state)
	check(team_participants >= 4, "real NPC 2v2 match occurred during catch-up")
	check(reported == actual and actual >= team_participants, "all actual NPC combat participations reported")
	# Compare immutable simulation state with the same seed before and after the
	# code change (exclude the wall-clock nonce and fractional saved-time carry).
	var snapshot: Dictionary = game._capture_save_state(0.0)
	snapshot.erase("world_nonce")
	snapshot.erase("carry")
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(var_to_bytes(snapshot))
	print("OFFLINE state_sha256=", digest.finish().hex_encode())
	game.free()

func cumulative_not_history() -> void:
	var game = GameScript.new()
	game.save_enabled = false
	game.create_character("Ledger QA", 0, "warrior", "QA", "f2p", 577801)
	var actor: Dictionary = game.npcs[0]
	# A legacy actor may already have domain counters but no canonical stats.
	# Only the delta of new canonical stats counts during this offline interval.
	actor["wins"] = 11
	actor["losses"] = 7
	actor["metrics"]["pve_attempts"] = 30
	check(not actor.has("combat_stats_totals") and game._world_metrics()["fights"] == 0, "legacy counters do not fabricate new canonical participations")
	var before := npc_cumulative(game)
	var all_settled := true
	for i in 26:
		game.time_min = float(i * 6)
		var result: Dictionary = game.do_dungeon(actor, 0, 1, false)
		all_settled = all_settled and bool(result.get("ok", false))
	check(all_settled and int(actor.combat_stats_totals.battles) == 26 and actor.combat_stats_history.size() == 24, "26 actual dungeon fights retain 24 history rows and 26 cumulative participations")
	check(game._world_metrics()["fights"] - before == 26, "world metric uses complete cumulative stats, not clipped history or domain counters")
	var prior: int = game._world_metrics()["fights"]
	var arena: Dictionary = game.do_arena(actor, game.npcs[1], false)
	check(bool(arena.get("ok", false)) and int(game._world_metrics()["fights"]) - prior == 2, "real solo arena counts each of its two NPC participations")
	prior = int(game._world_metrics()["fights"])
	var player_fight: Dictionary = game.player_dungeon(0, 1, false)
	check(bool(player_fight.get("ok", false)) and int(game._world_metrics()["fights"]) == prior, "player combat is not counted as an NPC participation")
	var rng_before: int = game.rng.state
	game._world_metrics()
	check(game.rng.state == rng_before, "reporting does not consume simulation RNG")
	game.free()

func _run() -> void:
	offline_team_match()
	cumulative_not_history()
	print("OFFLINE_BATTLE_PARTICIPATION ", "PASS" if failures == 0 else "FAIL", " failures=", failures)
	quit(0 if failures == 0 else 1)
