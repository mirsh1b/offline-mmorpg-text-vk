extends SceneTree
# Actual Game + Combat manual state, durable transaction/resume, no duplicate rewards.
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if ok:
		print("PASS ", message)
	else:
		push_error("FAIL " + message)
		failures += 1

func _run() -> void:
	var game: Node = root.get_node("Game")
	game.set_process(false)
	game.save_path = "user://manual_transaction.save"
	if FileAccess.file_exists(game.save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	game.reset_game()
	check(bool(game.create_character("Дозорный", 1, "warrior", "Тест ручных боёв", "f2p", 5193781).get("ok", false)), "create isolated 1000 NPC server")
	var gold_before := int(game.player["gold"])
	var xp_before := int(game.player["xp"])
	var energy_before: int = game.energy_of()
	var start: Dictionary = game.player_dungeon(0, 1, true)
	check(bool(start.get("ok", false)) and not game.manual_pending.is_empty(), "start actual manual dungeon")
	check(game.energy_of() == energy_before - 12, "one energy charge at start")
	check(int(game.player["gold"]) == gold_before and int(game.player["xp"]) == xp_before, "no reward before decision completion")
	var pending_before: Dictionary = game.manual_pending.duplicate(true)
	var invalid: Dictionary = game.manual_step(99999, "fake_skill")
	check(not bool(invalid.get("ok", false)) and game.manual_pending == pending_before, "invalid target/skill does not mutate live session")
	check(not bool(game.player_dungeon(0, 1, true).get("ok", false)), "second manual battle denied while pending")
	check(not bool(game.claim_daily().get("ok", false)), "economy blocked while pending")
	var choice: Dictionary = game.manual_state().get("choice", {})
	if bool(choice.get("waiting", false)):
		var step: Dictionary = game.manual_step(int(choice.get("recommended_target", -1)), str(choice.get("recommended_skill", "basic")))
		check(bool(step.get("ok", false)), "actual turn executed")
	check(not game.manual_pending.is_empty(), "session still pending after early step")
	var saved_pending: Dictionary = game.manual_pending.duplicate(true)
	var saved_actor: Dictionary = game.player.duplicate(true)
	check(game.save_game(), "save mid-manual")
	game.manual_pending.clear()
	check(game.load_game(false), "reload mid-manual")
	check(game.manual_pending == saved_pending and game.player == saved_actor, "pending choice, battle RNG & actor exact match")
	check(game.save_game(Time.get_unix_time_from_system() - 300.0), "age pending save")
	check(game.load_game(true, false), "offline catchup while pending")
	check(game.manual_pending == saved_pending and game.player == saved_actor, "offline world leaves pending and player rewards intact")
	var completed: Dictionary = game.manual_auto()
	check(bool(completed.get("ok", false)) and completed.has("winner") and bool(completed.get("manual_completed", false)), "manual-to-auto true completion")
	check(game.manual_pending.is_empty(), "pending cleared after settlement")
	var finished_actor: Dictionary = game.player.duplicate(true)
	check(not bool(game.manual_auto().get("ok", false)) and game.player == finished_actor, "no duplicate settlement/reward")
	check(game.load_game(false) and game.manual_pending.is_empty() and game.player == finished_actor, "finished result durable without replaying reward")
	if game.energy_of() < 30:
		game.rest_player(15)
	gold_before = int(game.player["gold"])
	xp_before = int(game.player["xp"])
	start = game.player_dungeon(0, 1, true)
	check(bool(start.get("ok", false)), "second independent encounter")
	var forfeited: Dictionary = game.manual_forfeit()
	check(bool(forfeited.get("ok", false)) and int(forfeited.get("winner", 0)) == 1 and bool(forfeited.get("forfeit", false)), "actual surrender, no extra simulated hits")
	check(int(game.player["gold"]) == gold_before and int(game.player["xp"]) == xp_before, "PvE surrender no loot or XP")
	check(game.manual_pending.is_empty(), "surrender persists completion")
	var opponents: Array = game.arena_opponents()
	if not opponents.is_empty():
		var rival: Dictionary = opponents[0]
		var rival_id := str(rival["id"])
		var rating_sum := int(game.player["rating"]) + int(rival["rating"])
		var own_rating := int(game.player["rating"])
		gold_before = int(game.player["gold"])
		xp_before = int(game.player["xp"])
		if game.energy_of() < 10:
			game.rest_player(15)
		var arena: Dictionary = game.player_arena(rival_id, true)
		check(bool(arena.get("ok", false)), "actual manual arena start")
		var loss: Dictionary = game.manual_forfeit()
		check(bool(loss.get("ok", false)) and int(game.player["rating"]) < own_rating, "surrender counts real Elo defeat")
		check(int(game.player["rating"]) + int(rival["rating"]) == rating_sum, "zero-sum Elo applied once")
		check(int(game.player["gold"]) == gold_before and int(game.player["xp"]) == xp_before, "arena surrender no spam reward")
	game.save_enabled = false
	print("MANUAL TRANSACTIONS FAILURES=", failures)
	quit(0 if failures == 0 else 1)
