extends SceneTree
const Combat = preload("res://scripts/combat.gd")
const Economy = preload("res://scripts/economy.gd")
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if ok:
		print("PASS ", message)
	else:
		push_error("FAIL " + message)
		failures += 1

func _equip_fixture(game: Node, level: int, rarity: int) -> void:
	# Controlled QA fixture only: create real individually owned gear to test
	# set bonuses, discovery, and the gated high-level encounter. Production
	# has no entry point that awards these levels/items without gameplay.
	game.player["level"] = level
	game.player["xp"] = 0
	var weights: Array = [0,0,0,0,0,0]
	weights[rarity] = 100
	for slot in Economy.SLOTS:
		var item := Economy.generate_item(level,weights,game.rng,"Тестовый комплект",slot,"warrior","vanguard",1.0)
		var acquired := Economy.assign_reward_item(game.player,item,"fixture_%d_%s" % [level,slot])
		check(bool(acquired.get("ok",false)), "actual unique item assigned at fixture level %d" % level)
		Economy.equip(game.player,str(item["id"]))
	game.player["energy"] = 100.0
	game.player["energy_time"] = game.time_min

func _run() -> void:
	var game: Node = root.get_node("Game")
	game.set_process(false)
	game.save_path = "user://endgame_integration.save"
	if FileAccess.file_exists(game.save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	game.reset_game()
	check(bool(game.create_character("Дозорный",0,"warrior","Тест эндгейма","f2p",748921).get("ok",false)), "create isolated 1000 NPC world")
	var initial_energy: int = game.energy_of()
	check(not bool(game.player_dungeon(0,1,false,"elite").get("ok",false)) and game.energy_of()==initial_energy, "elite gate rejects level one without spending energy")
	_equip_fixture(game,30,3)
	check(not bool(game.player_dungeon(0,1,false,"elite").get("ok",false)), "level alone does not unlock elite")
	for id in range(5):
		game.player["progress"][Combat.progress_key("normal",id)] = Combat.dungeons("normal")[id]["stages"].size()
	check(Combat.mode_unlocked(game.player,"elite"), "normal clears + level unlock elite")
	var sets: Array = Economy.set_status(game.player)
	var vanguard: Dictionary = sets[0]
	check(int(vanguard.get("count",0)) == 7 and vanguard.get("active_tiers",[]) == [2,4,6], "seven real set pieces activate 2/4/6 tiers")
	var naked_bonus: Dictionary = game.player.duplicate(true)
	for it: Dictionary in naked_bonus.get("equipment",{}).values():
		it.erase("set_id")
	check(Combat.power(game.player) > Combat.power(naked_bonus), "set bonuses affect actual combat power")
	var catalog: Array = game.collection_catalog()
	var claim: Dictionary = game.claim_collection("vanguard_collection")
	check(bool(claim.get("ok",false)), "actual item discovery unlocks collection")
	var balance: Dictionary = game.player.duplicate(true)
	check(not bool(game.claim_collection("vanguard_collection").get("ok",false)) and game.player == balance, "collection cannot be claimed twice")
	var result: Dictionary = game.player_dungeon(0,1,true,"elite")
	check(bool(result.get("ok",false)), "actual manual elite battle starts")
	if not game.manual_pending.is_empty():
		result = game.manual_auto()
	check(bool(result.get("ok",false)) and str(result.get("difficulty","")) == "elite", "actual elite encounter result, correct difficulty context")
	check(Combat.enemy(0,1,"elite")["id"] != Combat.enemy(0,1,"normal")["id"] and not Combat.stage_info(0,1,"elite").get("traits",[]).is_empty(), "elite fixed distinct enemy and real traits")
	check(int(game.player["progress"]["0"]) == 4, "normal progress not overwritten")
	if int(result.get("winner",1)) == 0:
		check(int(game.player["progress"].get("elite_0",0)) == 1, "elite progress independent")
		check(game.last_action.get("difficulty") == "elite", "repeat action retains mode")
		game.set_auto_farm(true)
		check(game.farm_enabled, "auto-farm of cleared elite stage")
		game.set_auto_farm(false)
	check(not Combat.mode_unlocked(game.player,"heroic"), "heroic requires actual elite clears and level")
	_equip_fixture(game,75,4)
	for id in range(5):
		game.player["progress"][Combat.progress_key("elite",id)] = Combat.dungeons("elite")[id]["stages"].size()
	check(Combat.mode_unlocked(game.player,"heroic"), "heroic gate accepts level + all elite clears")
	result = game.player_dungeon(0,1,false,"heroic")
	check(bool(result.get("ok",false)) and str(result.get("difficulty","")) == "heroic", "actual heroic encounter")
	check(Combat.enemy(0,1,"heroic")["id"] != Combat.enemy(0,1,"elite")["id"], "heroic distinct persistent mode")
	var snapshot: Dictionary = game.player.duplicate(true)
	check(game.save_game() and game.load_game(false) and game.player == snapshot, "set gear, collections and mode progress persisted")
	game.save_enabled = false
	print("ENDGAME INTEGRATION FAILURES=", failures)
	quit(0 if failures == 0 else 1)
