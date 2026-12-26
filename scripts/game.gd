extends Node
## Authoritative local session, persistence and shared player/NPC activity API.

const Combat = preload("res://scripts/combat.gd")
const Economy = preload("res://scripts/economy.gd")
const World = preload("res://scripts/world.gd")
const Guild = preload("res://scripts/guilds.gd")
const SaveWorker = preload("res://scripts/save_worker.gd")
const SaveIntegrity = preload("res://scripts/save_integrity.gd")
const SaveLease = preload("res://scripts/save_lease.gd")
const TeamArena = preload("res://scripts/team_arena.gd")

signal changed
signal battle_started(result: Dictionary)
signal pack_opened(items: Array)
signal notice(message: String)
signal session_created
signal manual_updated(snapshot: Dictionary)

const SAVE_VERSION := 4
const DEFAULT_SAVE := "user://rubezh_v4.save"
const NPC_COUNT := 1000
const OFFLINE_CAP_MINUTES := 720
const ENERGY_MAX := 100.0
const ENERGY_REGEN := 2.0
const ENERGY_COST := {"dungeon": 12, "tower": 15, "arena": 10, "boss": 20, "guild_raid": 20, "guild_war": 15, "guild_mass_war": 25, "party_dungeon": 15}
const SPEEDS := [0, 1, 5, 20]
const CLASSES := ["warrior", "assassin", "mage", "berserker", "archer"]
const MODES := ["f2p", "small", "medium", "whale", "sandbox"]
const RARITY_NAMES := ["Обычный", "Необычный", "Редкий", "Эпический", "Легендарный", "Мифический"]
const BOSS_INTERVAL := 120
const BOSS_OPEN := 25
const MAX_EVENTS := 600
const MAX_CHAT := 500

var player: Dictionary = {}
var npcs: Array[Dictionary] = []
var _actor_index: Dictionary = {}
var guilds: Array[Dictionary] = []
var parties: Array[Dictionary] = []
var _party_module: Variant = null
var manual_pending: Dictionary = {}
var manual_sequence := 0
var world_nonce := ""
var season_state: Dictionary = {}
var season_days := 7
var auction_state: Dictionary = {}
var team_arena_data: Dictionary = {}
var _auction_module: Variant = null
var save_load_error := ""
var rng := RandomNumberGenerator.new()
var server_name := "Рубеж"
var time_min := 0.0
var clock_origin_min := 0.0
var time_scale := 1
var offline_catchup_active := false
var player_resting := false
var offline_summary: Dictionary = {}
var _offline_before: Dictionary = {}
var _offline_refresh := 0
var _offline_started_at := 0.0
var _offline_player_gold := 0
var _last_tick_ms := 0
var events: Array[Dictionary] = []
var chat: Array[Dictionary] = []
var rare_drops: Array[Dictionary] = []
var last_battle: Dictionary = {}
var last_action: Dictionary = {}
var farm_enabled := false
var save_path := DEFAULT_SAVE
var save_enabled := true
var _carry := 0.0
var _save_elapsed := 0.0
var _save_generation := 0
var _save_committed_generation := 0
var _autosave_thread: Thread
var _autosave_generation := 0
var _autosave_temp := ""
var _autosave_destination := ""
var _autosave_queued := false
var _save_lease = SaveLease.new()
# A missing file has a different identity from an unreadable one. These are
# transient guards, not save format fields or gameplay RNG.
var _save_expected_path := ""
var _save_expected_hash := ""
var _journal_expected_hash := ""
var _save_expected_stamp: Array = []
var _save_conflict_path := ""
var _next_farm := 0.0
var _last_boss_announced := -1
var _last_boss_warning := -1

func _ready() -> void:
	rng.randomize()
	_last_tick_ms = Time.get_ticks_msec()
	# The separately exported QA/beta executable defaults to its own save
	# slot. A player may explicitly copy a closed v4 save into that slot;
	# normal beta play never opens or replaces the production save.
	if OS.has_feature("rubezh_qa"):
		save_path = "user://rubezh_beta_v4.save"
		get_window().title = "Рубеж — Бета (незавершённая графика)"
	for arg in OS.get_cmdline_user_args():
		if OS.has_feature("rubezh_qa") and arg.begins_with("--rubezh-visual="):
			# QA export only. Never open or overwrite a player's production save.
			call_deferred("_visual_qa", arg.trim_prefix("--rubezh-visual="))
			return
	# UI stays responsive while the offline elapsed period is actually simulated.
	if FileAccess.file_exists(save_path) and not load_game(true, true) and save_load_error.is_empty():
		save_load_error = "Не удалось открыть сохранение. Игра не будет перезаписывать его автоматически."

# Dynamically loaded only by the Visual QA feature. Production exports omit
# the QA fixture script; normal game and user saves never enter this path.
func _visual_qa(mode: String) -> void:
	if not OS.has_feature("rubezh_qa"): return
	var qa: Variant = load("res://scripts/game_visual_qa.gd").new(self)
	await qa.run(mode)

# Existing source-only test hook; preserve public QA behavior.
func _qa_find_team_match(manual: bool) -> Dictionary:
	var qa: Variant = load("res://scripts/game_visual_qa.gd").new(self)
	return qa._qa_find_team_match(manual)

func _process(_delta: float) -> void:
	_poll_autosave()
	var now_ms := Time.get_ticks_msec()
	var real_seconds := maxf(0.0, float(now_ms - _last_tick_ms) / 1000.0)
	_last_tick_ms = now_ms
	if player.is_empty():
		return
	if offline_catchup_active:
		_process_offline()
		return
	_save_elapsed += real_seconds
	if _save_elapsed >= 25.0:
		_save_elapsed = 0.0
		request_save()
	if time_scale == 0:
		return
	# x1: one real hour equals one game hour, not one minute per second.
	# Monotonic time avoids FPS-dependent sim progress, and chunks avoid UI stalls.
	_carry += real_seconds * float(time_scale) / 60.0
	if _carry >= 0.05:
		var step := minf(1.0, floorf(_carry / 0.05) * 0.05)
		_carry -= step
		_advance_world(step, true)
		changed.emit()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		# A mid-catch-up close deliberately keeps the previous durable save.
		# The real elapsed time will be replayed deterministically on next load.
		save_game()
		_drain_autosave(false)
	elif what == NOTIFICATION_PREDELETE:
		# Fresh Game objects used by headless tests need cleanup even when
		# they were never added to a SceneTree.
		_drain_autosave(true)
		if _save_lease!=null:_save_lease.release()

func _exit_tree() -> void:
	# A Thread must always be joined; no writer survives this autoload.
	_drain_autosave(true)
	_save_lease.release()

func _advance_world(minutes: float, allow_farm: bool) -> void:
	time_min += minutes
	World.tick(self, minutes)
	if not guilds.is_empty():
		Guild.tick(self, minutes)
	var party: Variant = _party_script()
	if party != null:
		party.tick(self, minutes)
	var auction: Variant = _auction_script()
	if auction != null:
		auction.tick(self, minutes)
	TeamArena.tick(self, minutes)
	_boss_clock()
	if allow_farm and farm_enabled and manual_pending.is_empty() and time_min >= _next_farm:
		_run_farm()

func advance_minutes(minutes: int, allow_farm: bool = true) -> void:
	# Same API used by offline catch-up and deterministic headless integration.
	if player.is_empty() or minutes <= 0:
		return
	for _i in range(minutes):
		_advance_world(1.0, allow_farm)

func calendar_minutes() -> float:
	return clock_origin_min + time_min

func display_time_minutes() -> float:
	return calendar_minutes() + _carry

func _energy_value(actor: Dictionary) -> float:
	var start := clampf(float(actor.get("energy", ENERGY_MAX)), 0.0, ENERGY_MAX)
	var last := float(actor.get("energy_time", time_min))
	return minf(ENERGY_MAX, start + maxf(0.0, time_min - last) * ENERGY_REGEN)

func energy_of(actor: Dictionary = {}) -> int:
	var target := player if actor.is_empty() else actor
	return 0 if target.is_empty() else floori(_energy_value(target) + 0.00001)

func _consume_energy(actor: Dictionary, kind: String) -> bool:
	var cost := float(ENERGY_COST.get(kind, 0))
	var energy := _energy_value(actor)
	if energy + 0.00001 < cost:
		return false
	actor["energy"] = maxf(0.0, energy - cost)
	actor["energy_time"] = time_min
	return true

func rest_player(minutes: int = 15) -> Dictionary:
	if offline_catchup_active:
		return _reject("Подождите, мир догоняет реальное время.")
	if not manual_pending.is_empty():
		return _reject("Сначала завершите текущий ручной бой.")
	if player.is_empty():
		return _reject("Сначала создайте героя.")
	var before := energy_of()
	if before >= int(ENERGY_MAX):
		return _reject("Герой уже отдохнул.")
	var duration := clampi(minutes, 5, 15)
	farm_enabled = false
	player_resting = true
	advance_minutes(duration, false)
	player_resting = false
	var restored := energy_of() - before
	add_event("Отдых", "%s отдыхал %d мин. Мир продолжал жить. Энергия +%d." % [player.get("nick", ""), duration, restored])
	notice.emit("Отдых завершён: +%d энергии, мир продвинулся на %d мин." % [restored, duration])
	changed.emit()
	save_game()
	return {"ok": true, "minutes": duration, "restored": restored, "energy": energy_of()}

func set_speed(mult: int) -> void:
	if mult in SPEEDS and not offline_catchup_active:
		time_scale = mult
		changed.emit()

func make_actor(nick: String, class_id: String, avatar: int, mode: String, id: String) -> Dictionary:
	var actor: Dictionary = {
		"id": id, "nick": nick, "name": nick,
		"class_id": class_id if class_id in CLASSES else "warrior",
		"avatar": avatar, "level": 1, "xp": 0, "rating": 1000,
		"wins": 0, "losses": 0, "history": [], "progress": {}, "tower": 0,
		"memory": [], "boss_cycle_attempted": -1,
		"energy": ENERGY_MAX, "energy_time": time_min,
		"guild_id": "", "guild_rank": "", "guild_contrib": 0, "guild_joined_at": -1.0,
		"party_id": "", "party_next_at": -1.0, "activity_receipt_seq": 0, "combat_formation": "auto"
	}
	Economy.init_player(actor, mode, rng)
	return actor

func create_character(nick: String, avatar: int, class_id: String, server: String, mode: String = "f2p", requested_seed: int = 0) -> Dictionary:
	if not player.is_empty():
		return _reject("Сервер уже создан.")
	if save_enabled and FileAccess.file_exists(save_path):
		return _reject("Сохранение уже существует. Создавать новый мир поверх него нельзя.")
	var clean_nick := nick.strip_edges().left(24)
	var clean_server := server.strip_edges().left(32)
	if clean_nick.is_empty() or clean_server.is_empty():
		return _reject("Введите никнейм и название сервера.")
	if not class_id in CLASSES:
		return _reject("Выберите класс.")
	if not mode in MODES:
		return _reject("Выберите режим виртуального бюджета.")
	if save_enabled:
		if not _prepare_save_write():return _reject(save_load_error)
		if FileAccess.file_exists(save_path):return _reject("Сохранение уже существует. Создавать новый мир поверх него нельзя.")
	time_min = 0.0
	time_scale = 1
	var local_clock := Time.get_datetime_dict_from_system(false)
	clock_origin_min = 1080.0 if requested_seed != 0 else float(int(local_clock.get("hour", 0)) * 60 + int(local_clock.get("minute", 0)))
	offline_catchup_active = false
	player_resting = false
	manual_pending.clear()
	manual_sequence = 0
	world_nonce = "world_%d_%d" % [int(Time.get_unix_time_from_system() * 1000.0), Time.get_ticks_usec()]
	offline_summary.clear()
	_last_tick_ms = Time.get_ticks_msec()
	_carry = 0.0
	_save_elapsed = 0.0
	_next_farm = 0.0
	_last_boss_announced = -1
	_last_boss_warning = -1
	farm_enabled = false
	events.clear()
	chat.clear()
	rare_drops.clear()
	last_action.clear()
	last_battle.clear()
	if requested_seed == 0:
		rng.randomize()
	else:
		rng.seed = requested_seed
	server_name = clean_server
	player = make_actor(clean_nick, class_id, avatar, mode, "player")
	npcs.assign(World.make_npcs(self, NPC_COUNT))
	_rebuild_actor_index()
	guilds.clear()
	parties.clear()
	guilds.assign(Guild.make_guilds(self))
	season_state.clear()
	_ensure_season()
	auction_state.clear()
	_ensure_auction()
	team_arena_data = TeamArena.new_state(int(rng.seed))
	save_load_error = ""
	add_event("Сервер", "Сервер «%s» открыт! В мир вступили %s и %d виртуальных игроков." % [server_name, clean_nick, npcs.size()])
	add_chat("Система", "Добро пожаловать в Рубеж! Все игроки начинают с первого уровня.", "Система", {"context": "welcome"})
	_boss_clock()
	var saved := save_game() if save_enabled else false
	if save_enabled and not saved:
		notice.emit("Мир создан, но не удалось записать сохранение. Проверьте доступ к диску.")
	session_created.emit()
	changed.emit()
	return {"ok": true, "saved": saved}

func add_event(category: String, message: String, details: Dictionary = {}) -> void:
	var record: Dictionary = {"time": time_min, "category": category, "text": message}
	for key in ["important", "count", "items", "batch_id", "actor_id", "context"]:
		if details.has(key):
			var value: Variant = details[key]
			record[key] = value.duplicate(true) if value is Array or value is Dictionary else value
	events.append(record)
	if events.size() > MAX_EVENTS:
		events.pop_front()
	# System chat carries only meaningful schedule/milestone information, not
	# every pack opening or ordinary fight. Chronicle is the complete feed.
	var context_key := str(details.get("context", ""))
	if context_key in ["season", "heroic_completion"] or (context_key == "arena" and message.contains("вызвал вас")) or (category == "Босс" and message.begins_with("Древний дракон пробудился!")) or (category == "Война" and message.contains("30×30")):
		var system_details := {"context": context_key if not context_key.is_empty() else category}
		if details.has("actor_id"):
			system_details["actor_id"] = details["actor_id"]
		add_chat("Система", message, "Система", system_details)

func add_chat(nick: String, message: String, channel: String = "Мир", details: Dictionary = {}) -> void:
	if message.strip_edges().is_empty():
		return
	var record: Dictionary = {"time": time_min, "nick": nick, "text": message.left(250), "channel": channel}
	for key in ["actor_id", "context", "thread_id", "guild_id"]:
		if details.has(key):
			var value: Variant = details[key]
			record[key] = value.duplicate(true) if value is Array or value is Dictionary else value
	chat.append(record)
	if chat.size() > MAX_CHAT:
		# Protect the newest 20 system messages from busy public chatter.
		# Old system messages beyond the limit are eligible for eviction.
		var system_count := 0
		for old in chat:
			if str(old.get("channel", "Мир")) == "Система":
				system_count += 1
		var removed := false
		for i in range(chat.size()):
			if str(chat[i].get("channel", "Мир")) != "Система" or system_count > 20:
				chat.remove_at(i)
				removed = true
				break
		if not removed:
			chat.pop_front()

func chat_replies(channel: String = "Мир", target_id: String = "", context: Dictionary = {}) -> Array:
	var module: Variant = World
	if player.is_empty() or not module.has_method("chat_replies"):
		return []
	return module.chat_replies(self, channel, target_id, context)

func chat_reply(reply_id: String, target_id: String = "", channel: String = "Мир", context: Dictionary = {}) -> Dictionary:
	if offline_catchup_active or player.is_empty():
		return _reject("Чат пока недоступен.")
	var module: Variant = World
	if not module.has_method("chat_reply"):
		return _reject("Реплики пока недоступны.")
	var result: Dictionary = module.chat_reply(self, reply_id, target_id, channel, context)
	if bool(result.get("ok", false)):
		request_save()
		changed.emit()
	else:
		notice.emit(str(result.get("error", "Реплика недоступна.")))
	return result

func chat_send(_message: String, _channel: String = "Мир") -> void:
	# User messages are deliberately limited to contextual local quick replies.
	notice.emit("Выберите готовую реплику.")

func notify_reward(actor: Dictionary, reward: Dictionary) -> void:
	var nick := str(actor.get("nick", "Герой"))
	var items: Array = reward.get("items", [])
	var rare_items: Array[Dictionary] = []
	for entry in items:
		if entry is Dictionary and int(entry.get("rarity", 0)) >= 4:
			rare_items.append(entry)
	if not rare_items.is_empty():
		rare_items.sort_custom(func(a, b): return int(a.get("rarity", 0)) > int(b.get("rarity", 0)))
		var best: Dictionary = rare_items[0]
		var rarity := int(best.get("rarity", 4))
		var item_name := str(best.get("name", "предмет"))
		var suffix := " и ещё %d редких трофеев" % (rare_items.size() - 1) if rare_items.size() > 1 else ""
		add_event("Мир", "%s получил %s предмет «%s»%s!" % [nick, "МИФИЧЕСКИЙ" if rarity == 5 else "легендарный", item_name, suffix], {"important": true, "count": rare_items.size(), "items": rare_items.slice(0, mini(40, rare_items.size())).duplicate(true), "actor_id": actor.get("id", ""), "context": "loot"})
		# One record per actual opening/reward transaction prevents bulk spam.
		rare_drops.append({"time": time_min, "nick": nick, "actor_id": str(actor.get("id", "")), "item": best.duplicate(true), "items": rare_items.slice(0, mini(40, rare_items.size())).duplicate(true), "rarity": rarity, "count": rare_items.size()})
		if rare_drops.size() > 80:
			rare_drops.pop_front()
		_remember(actor, "Получен редкий предмет «%s»%s." % [item_name, suffix])
	if bool(reward.get("level_up", false)) or int(reward.get("levels_gained", 0)) > 0:
		var level := int(actor.get("level", 1))
		if actor.get("id") == "player" or level % 5 == 0:
			add_event("Мир", "%s достиг %d уровня!" % [nick, level])
			_remember(actor, "Достигнут %d уровень." % level)

func _remember(actor: Dictionary, message: String) -> void:
	var memory: Array = actor.get("memory", [])
	memory.append({"time": time_min, "text": message})
	while memory.size() > 60:
		memory.pop_front()
	actor["memory"] = memory

func _reject(message: String, visible: bool = true) -> Dictionary:
	if visible:
		notice.emit(message)
	return {"ok": false, "error": message}

func _actor_error(actor: Dictionary, message: String) -> Dictionary:
	return _reject(message, actor.get("id") == "player")

func _record_pve(actor: Dictionary, kind: String, rival: String, won: bool) -> void:
	var history: Array = actor.get("history", [])
	history.append({"time": time_min, "kind": kind, "opponent": rival, "won": won, "result": "Победа" if won else "Поражение"})
	while history.size() > 120:
		history.pop_front()
	actor["history"] = history

func _reward(actor: Dictionary, gold: int, xp: int, loot: Dictionary) -> Dictionary:
	var before := int(actor.get("level", 1))
	var result: Dictionary = Economy.grant_rewards(actor, gold, xp, loot, rng)
	# Make the level-up flag canonical even if economy reports another key.
	result["level_up"] = maxi(0, int(actor.get("level", 1)) - before)
	notify_reward(actor, result)
	return result

const COMBAT_STAT_FIELDS := ["damage", "damage_taken", "shield_absorbed", "shield_damage", "shield_granted", "armor_prevented", "overkill", "healing", "lifesteal_healed", "heals", "attacks", "hits", "misses", "dodges", "crits", "crit_damage", "cc_applied", "cc_turns", "cc_received", "bleeds", "burns", "withers", "turns", "turns_skipped", "kills", "deaths", "rage_gained", "rage_spent", "cleave_hits", "cleave_damage", "marks_applied", "marks_consumed", "volley_hits", "volley_damage"]

func record_battle_stats(result: Dictionary, kind: String, receipt_id: String = "") -> void:
	# True resolution counters are present even on silent NPC combats. History
	# is bounded; all-career totals remain exact. No counter is inferred from
	# animation or event text, and settlement already validates the receipt.
	if bool(result.get("stats_recorded", false)) or not bool(result.get("ok", false)) or not int(result.get("winner", -1)) in [0, 1]:
		return
	var contributions: Dictionary = result.get("contributions", {})
	if contributions.is_empty():
		return
	var rows: Array[Dictionary] = []
	for unit in result.get("initial_units", []):
		var id := str(unit.get("id", ""))
		var report: Dictionary = contributions.get(id, {})
		if report.is_empty() or not report.has("damage_taken") or not report.has("shield_absorbed") or not report.has("turns"):
			continue
		var row := report.duplicate(true)
		row["id"] = id
		row["index"] = int(unit.get("index", rows.size()))
		row["side"] = int(unit.get("side", 0))
		row["nick"] = str(unit.get("nick", report.get("nick", id)))
		row["won"] = int(row["side"]) == int(result["winner"])
		row["result"] = "Победа" if bool(row["won"]) else "Поражение"
		row["damage_received"] = int(row["damage_taken"])
		row["absorbed"] = int(row["shield_absorbed"])
		row["crit_hits"] = int(row.get("crits", 0))
		rows.append(row)
	if rows.is_empty():
		return
	var receipt := receipt_id if not receipt_id.is_empty() else str(result.get("receipt", ""))
	var title := str(result.get("title", result.get("summary", kind)))
	var player_recorded := false
	for row in rows:
		var actor := get_actor(str(row["id"]))
		if actor.is_empty():
			continue
		var history: Array = actor.get("combat_stats_history", [])
		var duplicate := false
		if not receipt.is_empty():
			for old in history:
				if str(old.get("receipt", "")) == receipt:
					duplicate = true
					break
		if duplicate:
			continue
		var opponents: Array[String] = []
		var opposite_count := 0
		for other in rows:
			if int(other["side"]) != int(row["side"]):
				opposite_count += 1
				if opponents.size() < 3:
					opponents.append(str(other["nick"]))
		var opponent_label := ", ".join(opponents)
		if opposite_count > opponents.size():
			opponent_label += " +%d" % (opposite_count - opponents.size())
		var entry := {"receipt": receipt, "time": time_min, "kind": kind, "won": bool(row["won"]), "opponent": opponent_label, "title": title, "forfeit": bool(result.get("forfeit", false))}
		var totals: Dictionary = actor.get("combat_stats_totals", {})
		totals["battles"] = int(totals.get("battles", 0)) + 1
		var outcome := "wins" if bool(row["won"]) else "losses"
		totals[outcome] = int(totals.get(outcome, 0)) + 1
		for field in COMBAT_STAT_FIELDS:
			if row.has(field):
				entry[field] = int(row[field])
				totals[field] = int(totals.get(field, 0)) + int(row[field])
		# Max HP is a property of the battle, not a cumulative amount.
		entry["final_hp"] = int(row.get("final_hp", 0))
		entry["max_hp"] = int(row.get("max_hp", 0))
		history.append(entry)
		var player_row := str(row["id"]) == "player"
		var limit := 100 if player_row else 24
		while history.size() > limit:
			history.pop_front()
		actor["combat_stats_history"] = history
		actor["combat_stats_totals"] = totals
		player_recorded = player_recorded or player_row
	result["scoreboard"] = rows
	result["stats_recorded"] = true
	if player_recorded:
		var boards: Array = player.get("combat_scoreboards", [])
		boards.append({"receipt": receipt, "time": time_min, "kind": kind, "title": title, "winner": int(result["winner"]), "rows": rows.duplicate(true), "mvp": result.get("mvp", {}).duplicate(true)})
		while boards.size() > 8:
			boards.pop_front()
		player["combat_scoreboards"] = boards
	if kind in ["guild_raid", "guild_war", "guild_mass_war", "party_dungeon"]:
		var module: Variant = World
		if module.has_method("discuss_battle"):
			module.discuss_battle(self, result, kind, receipt)

func _new_activity_receipt(actor: Dictionary, kind: String) -> String:
	var sequence := int(actor.get("activity_receipt_seq", 0)) + 1
	actor["activity_receipt_seq"] = sequence
	return "activity:%s:%d:%s" % [str(actor.get("id", "")), sequence, kind]

func _grant_activity_bonus(actor: Dictionary, kind: String, ctx: Dictionary, reward: Dictionary) -> void:
	var module: Variant = Economy
	if not module.has_method("grant_activity_crystals"):
		return
	var receipt := str(ctx.get("activity_receipt_id", ""))
	if receipt.is_empty():
		receipt = _new_activity_receipt(actor, kind)
		ctx["activity_receipt_id"] = receipt
	var grant: Dictionary = module.grant_activity_crystals(actor, calendar_minutes(), kind, receipt)
	if bool(grant.get("ok", false)):
		var amount := int(grant.get("crystals", 0))
		reward["crystals"] = int(reward.get("crystals", 0)) + amount
		reward["activity_crystals"] = amount
		reward["activity_crystal_receipt"] = receipt

func _dungeon_context(actor: Dictionary, dungeon_id: int, stage: int, difficulty: String = "normal", progress_field: String = "progress") -> Dictionary:
	var combat_module: Variant = Combat
	if not difficulty in ["normal", "elite", "heroic"]:
		return _actor_error(actor, "Неизвестная сложность.")
	var mode_api: bool = combat_module.has_method("mode_unlocked")
	if difficulty != "normal" and not mode_api:
		return _actor_error(actor, "Сложность пока недоступна.")
	if mode_api and not bool(combat_module.mode_unlocked(actor, difficulty)):
		return _actor_error(actor, str(combat_module.mode_restriction(actor, difficulty)))
	var data: Array = combat_module.dungeons(difficulty) if mode_api else Combat.dungeons()
	if dungeon_id < 0 or dungeon_id >= data.size():
		return _actor_error(actor, "Неизвестное подземелье.")
	var dungeon: Dictionary = data[dungeon_id]
	var stages: Array = dungeon.get("stages", [])
	if stage < 1 or stage > stages.size():
		return _actor_error(actor, "Неизвестный этап.")
	var entry: Dictionary = stages[stage - 1]
	var progress_key := str(combat_module.progress_key(difficulty, dungeon_id)) if mode_api else str(dungeon_id)
	var cleared := int(actor.get(progress_field, {}).get(progress_key, 0))
	if stage > cleared + 1:
		return _actor_error(actor, "Сначала пройдите предыдущий этап.")
	var min_level := maxi(int(dungeon.get("min_level", 1)), int(entry.get("min_level", 1)))
	if int(actor.get("level", 1)) < min_level:
		return _actor_error(actor, "Требуется %d уровень." % min_level)
	var set_family := str(entry.get("set_family", ""))
	# New class can deliberately farm its set; existing classes keep their
	# original fixed Arcanum target. Group context is built per actual member.
	var member_class := str(actor.get("class_id", ""))
	if member_class in ["berserker", "archer"] and member_class in entry.get("set_families", []):
		set_family = member_class
	return {
		"ok": true, "kind": "dungeon", "dungeon_id": dungeon_id, "stage": stage, "difficulty": difficulty, "progress_key": progress_key, "progress_field": progress_field,
		"title": "%s · %sэтап %d" % [dungeon.get("name", ""), "Элитный · " if difficulty == "elite" else ("Героический · " if difficulty == "heroic" else ""), stage],
		"dungeon_name": str(dungeon.get("name", "")), "max_stage": stages.size(),
		"enemy": combat_module.enemy(dungeon_id, stage, difficulty) if mode_api else Combat.enemy(dungeon_id, stage), "gold": int(entry.get("gold", 20)), "xp": int(entry.get("xp", 12)),
		"loot": {"chance": float(entry.get("loot_chance", 0.6)), "tier": int(entry.get("loot_tier", int(actor.get("level", 1)))),
			"weights": entry.get("loot_weights", []), "source": str(entry.get("source", dungeon.get("name", "Подземелье"))),
			"unique_item": str(entry.get("unique_item", "")), "set_chance": float(entry.get("set_chance", 0.0)), "set_family": set_family, "set_id": str(entry.get("set_id", ""))}
	}

func _complete_dungeon(actor: Dictionary, ctx: Dictionary, result: Dictionary) -> Dictionary:
	var won := int(result.get("winner", 1)) == 0
	var stage := int(ctx["stage"])
	var dungeon_id := int(ctx["dungeon_id"])
	var progress_field := str(ctx.get("progress_field", "progress"))
	var progress: Dictionary = actor.get(progress_field, {})
	var key := str(ctx.get("progress_key", str(dungeon_id)))
	var cleared := int(progress.get(key, 0))
	result["ok"] = true
	result["kind"] = "dungeon"
	result["dungeon_id"] = dungeon_id
	result["stage"] = stage
	result["difficulty"] = str(ctx.get("difficulty", "normal"))
	result["progress_key"] = key
	result["title"] = ctx["title"]
	var reward: Dictionary = {}
	if won:
		reward = _reward(actor, int(ctx["gold"]), int(ctx["xp"]), ctx["loot"])
		_grant_activity_bonus(actor, "party_dungeon" if str(ctx.get("activity_receipt_id", "")).ends_with(":party_dungeon") else "dungeon", ctx, reward)
		if stage > cleared:
			progress[key] = stage
			actor[progress_field] = progress
			if stage == int(ctx["max_stage"]):
				add_event("Подземелья", "%s полностью прошёл «%s» (%s)!" % [actor.get("nick", ""), ctx["dungeon_name"], {"normal": "обычный", "elite": "элитный", "heroic": "героический"}.get(ctx.get("difficulty", "normal"), "обычный")])
				_remember(actor, "Покорено «%s»." % ctx["dungeon_name"])
		if progress_field == "progress" and str(ctx.get("difficulty", "normal")) == "heroic" and not bool(actor.get("heroic_completion_announced", false)):
			var all_heroic := true
			for i in range(5):
				if int(progress.get("heroic_%d" % i, 0)) < 4:
					all_heroic = false
					break
			if all_heroic:
				actor["heroic_completion_announced"] = true
				add_event("Мир", "%s покорил все пять героических подземелий!" % actor.get("nick", ""), {"important": true, "actor_id": actor.get("id", ""), "context": "heroic_completion"})
				_remember(actor, "Покорены все героические подземелья.")
	_record_pve(actor, "dungeon", str(ctx["enemy"].get("nick", "")), won)
	result["reward"] = reward
	if not bool(ctx.get("skip_battle_stats", false)) and not str(ctx.get("activity_receipt_id", "")).ends_with(":party_dungeon"):
		record_battle_stats(result, "dungeon", str(ctx.get("activity_receipt_id", "")))
	return result

func do_dungeon(actor: Dictionary, dungeon_id: int, stage: int, detailed: bool = false, difficulty: String = "normal") -> Dictionary:
	if actor_in_manual_battle(str(actor.get("id", ""))):
		return _actor_error(actor, "Герой уже участвует в незавершённом бою.")
	var ctx := _dungeon_context(actor, dungeon_id, stage, difficulty)
	if not bool(ctx.get("ok", false)):
		return ctx
	if not _consume_energy(actor, "dungeon"):
		return _actor_error(actor, "Усталость: нужно 12 энергии. Отдохните или ускорьте время.")
	ctx["activity_receipt_id"] = _new_activity_receipt(actor, "dungeon")
	return _complete_dungeon(actor, ctx, Combat.fight(actor, ctx["enemy"], rng, detailed))

func _tower_context(actor: Dictionary, floor: int) -> Dictionary:
	if floor < 1 or floor > 100 or floor > int(actor.get("tower", 0)) + 1:
		return _actor_error(actor, "Сначала пройдите предыдущий этаж.")
	return {"ok": true, "kind": "tower", "floor": floor, "title": "Башня испытаний · этаж %d" % floor, "enemy": Combat.tower_enemy(floor)}

func _complete_tower(actor: Dictionary, ctx: Dictionary, battle: Dictionary) -> Dictionary:
	var floor := int(ctx["floor"])
	var won := int(battle.get("winner", 1)) == 0
	battle["ok"] = true
	battle["kind"] = "tower"
	battle["floor"] = floor
	battle["title"] = ctx["title"]
	var reward: Dictionary = {}
	if won:
		var new_floor := floor > int(actor.get("tower", 0))
		var rules: Dictionary = Combat.tower_reward(floor)
		var gold := int(rules.get("gold", 30))
		var xp := int(rules.get("xp", 15))
		reward = _reward(actor, gold if new_floor else roundi(gold * 0.5), xp if new_floor else roundi(xp * 0.5), {"chance": float(rules.get("loot_chance", 0.7)) if new_floor else 0.35, "tier": int(rules.get("loot_tier", maxi(1, floor))), "source": "Башня испытаний", "weights": rules.get("loot_weights", [65, 27, 7.5, 0.45, 0.049, 0.001])})
		_grant_activity_bonus(actor, "tower", ctx, reward)
		actor["tower"] = maxi(int(actor.get("tower", 0)), floor)
		if new_floor and floor % 10 == 0:
			var economy_module: Variant = Economy
			if economy_module.has_method("award_tower_milestone"):
				var milestone: Dictionary = economy_module.award_tower_milestone(actor, floor)
				if bool(milestone.get("ok", false)):
					reward["milestone"] = milestone
					reward["gold"] = int(reward.get("gold", 0)) + int(milestone.get("gold", 0))
					reward["crystals"] = int(reward.get("crystals", 0)) + int(milestone.get("crystals", 0))
					var keys: Dictionary = reward.get("keys", {})
					for key in milestone.get("keys", {}):
						keys[key] = int(keys.get(key, 0)) + int(milestone["keys"][key])
					reward["keys"] = keys
					add_event("Башня", "%s получил награду за %d этаж!" % [actor.get("nick", ""), floor], {"important": true, "actor_id": actor.get("id", ""), "context": "tower"})
		elif new_floor and floor % 5 == 0:
			add_event("Башня", "%s покорил %d этаж Башни!" % [actor.get("nick", ""), floor])
	_record_pve(actor, "tower", str(ctx["enemy"].get("nick", "")), won)
	battle["reward"] = reward
	record_battle_stats(battle, "tower", str(ctx.get("activity_receipt_id", "")))
	return battle

func do_tower(actor: Dictionary, floor: int, detailed: bool = false) -> Dictionary:
	if actor_in_manual_battle(str(actor.get("id", ""))):
		return _actor_error(actor, "Герой уже участвует в незавершённом бою.")
	var ctx := _tower_context(actor, floor)
	if not bool(ctx.get("ok", false)):
		return ctx
	if not _consume_energy(actor, "tower"):
		return _actor_error(actor, "Усталость: нужно 15 энергии. Отдохните или ускорьте время.")
	ctx["activity_receipt_id"] = _new_activity_receipt(actor, "tower")
	return _complete_tower(actor, ctx, Combat.fight(actor, ctx["enemy"], rng, detailed))

func boss_status() -> Dictionary:
	# Boss available for 25 minutes in each two-hour world cycle.
	var cycle := floori(time_min / float(BOSS_INTERVAL))
	var phase := int(time_min) % BOSS_INTERVAL
	return {"cycle": cycle, "active": phase < BOSS_OPEN, "remaining": BOSS_OPEN - phase if phase < BOSS_OPEN else BOSS_INTERVAL - phase, "level": 5}

func _boss_clock() -> void:
	var status := boss_status()
	var cycle := int(status["cycle"])
	if bool(status["active"]) and cycle != _last_boss_announced:
		_last_boss_announced = cycle
		add_event("Босс", "Древний дракон пробудился! До конца охоты 25 минут.")
	elif not bool(status["active"]) and int(status["remaining"]) == 5 and cycle != _last_boss_warning:
		_last_boss_warning = cycle
		add_event("Босс", "Древний дракон пробудится через 5 минут.")

func _boss_context(actor: Dictionary) -> Dictionary:
	var status := boss_status()
	if not bool(status["active"]):
		return _actor_error(actor, "Мировой босс спит. Следующее пробуждение через %d мин." % int(status["remaining"]))
	if int(actor.get("boss_cycle_attempted", -1)) == int(status["cycle"]):
		return _actor_error(actor, "Охота уже завершена для вас в этом цикле.")
	if int(actor.get("level", 1)) < 3:
		return _actor_error(actor, "Для охоты на босса нужен 3 уровень.")
	return {"ok": true, "kind": "boss", "cycle": int(status["cycle"]), "title": "Мировой босс · Древний дракон", "enemy": Combat.world_boss(int(status["level"]))}

func _complete_boss(actor: Dictionary, ctx: Dictionary, result: Dictionary) -> Dictionary:
	var won := int(result.get("winner", 1)) == 0
	result["ok"] = true
	result["kind"] = "boss"
	result["title"] = ctx["title"]
	var reward: Dictionary = {}
	if won:
		reward = _reward(actor, 500, 140, {"chance": 1.0, "tier": maxi(5, int(actor.get("level", 1))), "weights": [10, 35, 42, 11.5, 1.45, 0.05], "source": "Древний дракон"})
		_grant_activity_bonus(actor, "boss", ctx, reward)
		add_event("Босс", "%s одолел Древнего дракона!" % actor.get("nick", ""))
	_record_pve(actor, "boss", str(ctx["enemy"].get("nick", "Дракон")), won)
	result["reward"] = reward
	record_battle_stats(result, "boss", str(ctx.get("activity_receipt_id", "")))
	return result

func do_boss(actor: Dictionary, detailed: bool = false) -> Dictionary:
	if actor_in_manual_battle(str(actor.get("id", ""))):
		return _actor_error(actor, "Герой уже участвует в незавершённом бою.")
	var ctx := _boss_context(actor)
	if not bool(ctx.get("ok", false)):
		return ctx
	if not _consume_energy(actor, "boss"):
		return _actor_error(actor, "Усталость: нужно 20 энергии. Отдохните или ускорьте время.")
	actor["boss_cycle_attempted"] = int(ctx["cycle"])
	ctx["activity_receipt_id"] = _new_activity_receipt(actor, "boss")
	return _complete_boss(actor, ctx, Combat.fight(actor, ctx["enemy"], rng, detailed))

func do_arena(a: Dictionary, b: Dictionary, detailed: bool = false) -> Dictionary:
	if actor_in_manual_battle(str(a.get("id", ""))) or actor_in_manual_battle(str(b.get("id", ""))):
		return _actor_error(a, "Герой уже участвует в незавершённом бою.")
	if a.is_empty() or b.is_empty() or a.get("id") == b.get("id"):
		return _actor_error(a, "Нет такого соперника.")
	if (offline_catchup_active or player_resting or not manual_pending.is_empty()) and (a.get("id") == "player" or b.get("id") == "player"):
		return _actor_error(a, "Игрок сейчас не в сети.")
	if not _consume_energy(a, "arena"):
		return _actor_error(a, "Усталость: нужно 10 энергии. Отдохните или ускорьте время.")
	return World.arena_fight(self, a, b, detailed)

func actor_in_manual_battle(id: String) -> bool:
	if id.is_empty() or manual_pending.is_empty():
		return false
	var ctx: Dictionary = manual_pending.get("context", {})
	return id == "player" or id == str(ctx.get("npc_id", "")) or id in ctx.get("left_ids", []) or id in ctx.get("right_ids", [])

func _rebuild_actor_index() -> void:
	_actor_index.clear()
	for npc in npcs:
		var id := str(npc.get("id", ""))
		if not id.is_empty():
			_actor_index[id] = npc

func get_actor(id: String) -> Dictionary:
	if id == str(player.get("id", "")):
		return player
	if id.is_empty():
		return {}
	# Index references canonical actor dictionaries; it is derived, never saved.
	if _actor_index.size() != npcs.size():
		_rebuild_actor_index()
	return _actor_index.get(id, {})

func _show_battle(result: Dictionary, action: Dictionary) -> Dictionary:
	if not bool(result.get("ok", result.has("winner"))):
		return result
	last_action = action
	last_battle = result
	if save_enabled and not save_game():
		notice.emit("Бой завершён, но не удалось сохранить прогресс.")
	changed.emit()
	battle_started.emit(result)
	return result

func _guard_battle() -> Dictionary:
	if offline_catchup_active:
		return _reject("Подождите, мир догоняет реальное время.")
	if player.is_empty():
		return _reject("Сначала создайте героя.")
	if not manual_pending.is_empty():
		return _reject("Сначала завершите текущий ручной бой.")
	return {"ok": true}

func player_dungeon(id: int, stage: int, manual: bool = false, difficulty: String = "normal") -> Dictionary:
	var guard := _guard_battle()
	if not guard["ok"]: return guard
	if manual:
		return _start_manual(_dungeon_context(player, id, stage, difficulty))
	var result := do_dungeon(player, id, stage, true, difficulty)
	return _show_battle(result, {"kind": "dungeon", "dungeon_id": id, "stage": stage, "difficulty": difficulty, "progress_key": result.get("progress_key", str(id))})

func player_tower(floor: int, manual: bool = false) -> Dictionary:
	var guard := _guard_battle()
	if not guard["ok"]: return guard
	if manual:
		return _start_manual(_tower_context(player, floor))
	return _show_battle(do_tower(player, floor, true), {"kind": "tower", "floor": floor})

func player_boss(manual: bool = false) -> Dictionary:
	var guard := _guard_battle()
	if not guard["ok"]: return guard
	if manual:
		return _start_manual(_boss_context(player))
	return _show_battle(do_boss(player, true), {"kind": "boss"})

func player_arena(npc_id: String, manual: bool = false) -> Dictionary:
	var guard := _guard_battle()
	if not guard["ok"]: return guard
	var opponent := get_actor(npc_id)
	if opponent.is_empty() or npc_id == str(player.get("id", "")):
		return _reject("Соперник не найден.")
	if manual:
		return _start_manual({"ok": true, "kind": "arena", "npc_id": npc_id, "title": "Арена · %s" % opponent.get("nick", ""), "enemy": opponent.duplicate(true), "a_power_before": Combat.power(player), "b_power_before": Combat.power(opponent)})
	var result := do_arena(player, opponent, true)
	result["kind"] = "arena"
	result["title"] = "Арена · %s" % opponent.get("nick", "")
	return _show_battle(result, {"kind": "arena", "npc_id": npc_id})

# Ranked team arena has its own persistent ladder, rosters and receipts. Both
# auto and manual paths use the same validated Combat session/settlement.
func team_arena_state(size: int) -> Dictionary:
	if player.is_empty(): return {"ok": false, "error": "Сначала создайте героя."}
	return TeamArena.view(self, player, size)

func _team_arena_action(method: String, args: Array, success: String = "") -> Dictionary:
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	var module: Variant = TeamArena
	var full_args: Array = [self, player]
	full_args.append_array(args)
	return _finish_economy(module.callv(method, full_args), success)

func team_arena_create(size: int, name: String) -> Dictionary:
	return _team_arena_action("create", [size, name], "Рейтинговая команда создана.")

func team_arena_recruit(size: int, actor_id: String) -> Dictionary:
	return _team_arena_action("recruit", [size, actor_id], "Приглашение обработано.")

func team_arena_apply(size: int, target_team_id: String) -> Dictionary:
	return _team_arena_action("apply", [size, target_team_id], "Заявка на вступление отправлена.")

func team_arena_decide_application(size: int, actor_id: String, accept: bool) -> Dictionary:
	return _team_arena_action("decide_application", [size, actor_id, accept], "Решение принято.")

func team_arena_leave(size: int) -> Dictionary:
	return _team_arena_action("leave", [size], "Вы покинули команду.")

func team_arena_disband(size: int) -> Dictionary:
	return _team_arena_action("disband", [size], "Команда распущена.")

func team_arena_schedule(size: int, start_hour: int, end_hour: int) -> Dictionary:
	return _team_arena_action("schedule", [size, start_hour, end_hour], "Предложение времени записано.")

func team_arena_approve_defense(size: int, member_ids: Array, formation: Array = []) -> Dictionary:
	return _team_arena_action("approve_defense", [size, member_ids, formation], "Предложение состава защиты записано.")

func team_arena_match(size: int, target_team_id: String = "", manual: bool = false, asynchronous: bool = false) -> Dictionary:
	var guard := _guard_battle()
	if not guard["ok"]: return guard
	var kind := TeamArena.kind(size)
	if kind.is_empty(): return _reject("Доступны только арены 2×2 и 5×5.")
	if manual:
		return _start_group_manual(TeamArena.begin_manual(self, player, size, target_team_id, asynchronous), kind)
	var result := TeamArena.run_match(self, player, size, target_team_id, asynchronous)
	if not bool(result.get("ok", false)):
		return _reject(str(result.get("error", "Матч недоступен.")))
	farm_enabled = false
	return _show_battle(result, {"kind": kind, "size": size, "target_team_id": str(result.get("team_arena", {}).get("right_id", "")), "asynchronous": asynchronous})

func _set_manual_pending(ctx: Dictionary, session: Dictionary) -> void:
	manual_sequence += 1
	manual_pending = {
		"context": ctx, "session": session, "started_at": time_min,
		"nonce": "manual_%d" % manual_sequence, "revision": 0
	}

func _start_manual(ctx: Dictionary) -> Dictionary:
	if not bool(ctx.get("ok", false)):
		return ctx
	var engine: Variant = Combat
	if not engine.has_method("begin_battle"):
		return _reject("Ручной режим пока недоступен.")
	var kind := str(ctx["kind"])
	var old_energy := _energy_value(player)
	var old_boss_cycle := int(player.get("boss_cycle_attempted", -1))
	if not _consume_energy(player, kind):
		return _reject("Не хватает энергии. Отдохните или ускорьте время.")
	if kind == "boss":
		player["boss_cycle_attempted"] = int(ctx["cycle"])
	if kind in ["dungeon", "tower", "boss"]:
		ctx["activity_receipt_id"] = _new_activity_receipt(player, kind)
	farm_enabled = false
	# Combat owns a serializable RNG state; independent world events cannot reroll
	# a waiting player's tactical decision.
	var old_rng_state := rng.state
	var battle_rng := RandomNumberGenerator.new()
	battle_rng.seed = rng.randi()
	var session: Dictionary = engine.begin_battle([player], [ctx["enemy"]], battle_rng, [str(player["id"])], true)
	if session.is_empty() or not bool(session.get("ok", false)):
		rng.state = old_rng_state
		player["energy"] = old_energy
		player["energy_time"] = time_min
		player["boss_cycle_attempted"] = old_boss_cycle
		return _reject("Не удалось начать бой.")
	_set_manual_pending(ctx, session)
	var snapshot := manual_state()
	if bool(snapshot.get("finished", false)):
		return _finish_manual(engine.battle_result(session))
	if save_enabled and not save_game():
		notice.emit("Бой начат, но не удалось записать его состояние.")
	changed.emit()
	manual_updated.emit(snapshot)
	return {"ok": true, "manual": true, "snapshot": snapshot}

func manual_state() -> Dictionary:
	if manual_pending.is_empty():
		return {}
	var engine: Variant = Combat
	var session: Dictionary = manual_pending.get("session", {})
	var snapshot: Dictionary = engine.battle_snapshot(session)
	snapshot["context"] = manual_pending.get("context", {}).duplicate(true)
	snapshot["choice"] = engine.battle_choice(session)
	return snapshot

func manual_step(target_index: int, skill_id: String) -> Dictionary:
	if offline_catchup_active:
		return _reject("Подождите, мир догоняет реальное время.")
	if manual_pending.is_empty():
		return _reject("Нет активного ручного боя.")
	var engine: Variant = Combat
	var session: Dictionary = manual_pending["session"]
	var step: Dictionary = engine.battle_step(session, target_index, skill_id)
	if not bool(step.get("ok", false)):
		return _reject(str(step.get("error", "Неверное действие.")))
	if bool(step.get("finished", false)):
		return _finish_manual(engine.battle_result(session))
	manual_pending["revision"] = int(manual_pending.get("revision", 0)) + 1
	var snapshot := manual_state()
	if save_enabled and not _save_manual_journal() and not save_game():
		notice.emit("Ход выполнен, но сохранение решения не удалось.")
	changed.emit()
	manual_updated.emit(snapshot)
	return {"ok": true, "manual": true, "snapshot": snapshot}

func manual_auto() -> Dictionary:
	if offline_catchup_active or manual_pending.is_empty():
		return _reject("Нет доступного ручного боя.")
	var engine: Variant = Combat
	var result: Dictionary = engine.battle_auto(manual_pending["session"])
	return _finish_manual(result)

func manual_forfeit() -> Dictionary:
	if offline_catchup_active or manual_pending.is_empty():
		return _reject("Нет доступного ручного боя.")
	var engine: Variant = Combat
	if not engine.has_method("battle_forfeit"):
		return _reject("Завершите бой вручную или включите авто.")
	var result: Dictionary = engine.battle_forfeit(manual_pending["session"])
	return _finish_manual(result)

func _finish_manual(result: Dictionary) -> Dictionary:
	if manual_pending.is_empty() or not result.has("winner"):
		return _reject("Бой ещё не завершён.")
	var ctx: Dictionary = manual_pending["context"]
	var kind := str(ctx["kind"])
	var action := {"kind": kind}
	match kind:
		"dungeon":
			result = _complete_dungeon(player, ctx, result)
			action["dungeon_id"] = int(ctx["dungeon_id"])
			action["stage"] = int(ctx["stage"])
			action["difficulty"] = str(ctx.get("difficulty", "normal"))
			action["progress_key"] = str(ctx.get("progress_key", str(ctx["dungeon_id"])))
		"tower":
			result = _complete_tower(player, ctx, result)
			action["floor"] = int(ctx["floor"])
		"boss":
			result = _complete_boss(player, ctx, result)
		"arena":
			var opponent := get_actor(str(ctx["npc_id"]))
			if opponent.is_empty():
				return _reject("Соперник не найден.")
			result["a_power_before"] = ctx["a_power_before"]
			result["b_power_before"] = ctx["b_power_before"]
			var world_module: Variant = World
			result = world_module.apply_arena_result(self, player, opponent, result)
			result["kind"] = "arena"
			result["title"] = ctx["title"]
			action["npc_id"] = str(ctx["npc_id"])
		"team_arena_2v2", "team_arena_5v5":
			result = TeamArena.finish_manual(self, ctx, result)
			action["size"] = int(ctx.get("size", 0))
			action["target_team_id"] = str(ctx.get("right_team_id", ""))
			action["asynchronous"] = bool(ctx.get("asynchronous", false))
		"party_dungeon":
			var module: Variant = _party_script()
			if module == null:
				return _reject("Отряд не найден.")
			result = module.finish_manual(self, ctx, result)
			result["kind"] = "party_dungeon"
			action["dungeon_id"] = int(ctx.get("dungeon_id", 0))
			action["stage"] = int(ctx.get("stage", 1))
			action["difficulty"] = str(ctx.get("difficulty", "normal"))
			action["member_ids"] = ctx.get("left_ids", []).duplicate()
		"guild_raid", "guild_war", "guild_mass_war":
			var module: Variant = Guild
			result = module.finish_manual(self, ctx, result)
			result["kind"] = kind
			action["member_ids"] = ctx.get("left_ids", []).duplicate()
			if kind == "guild_raid":
				action["raid_id"] = int(ctx.get("raid_id", 0))
			else:
				action["target_guild_id"] = str(ctx.get("enemy_guild_id", ""))
		_:
			return _reject("Неизвестный тип боя.")
	if not bool(result.get("ok", true)):
		return result
	manual_pending.clear()
	result["manual_completed"] = true
	return _show_battle(result, action)

func repeat_battle() -> Dictionary:
	match str(last_action.get("kind", "")):
		"dungeon":
			return player_dungeon(int(last_action.get("dungeon_id", 0)), int(last_action.get("stage", 1)), false, str(last_action.get("difficulty", "normal")))
		"tower":
			return player_tower(int(last_action.get("floor", 1)))
		"arena":
			return player_arena(str(last_action.get("npc_id", "")))
		"boss":
			return player_boss()
		"team_arena_2v2", "team_arena_5v5":
			return team_arena_match(int(last_action.get("size", 0)), str(last_action.get("target_team_id", "")), false, bool(last_action.get("asynchronous", false)))
		"guild_raid":
			return guild_raid(int(last_action.get("raid_id", 0)), last_action.get("member_ids", []))
		"guild_war":
			return guild_war(str(last_action.get("target_guild_id", "")), last_action.get("member_ids", []))
		"guild_mass_war":
			return guild_mass_war(str(last_action.get("target_guild_id", "")), last_action.get("member_ids", []))
		"party_dungeon":
			return party_dungeon(int(last_action.get("dungeon_id", 0)), int(last_action.get("stage", 1)), false, str(last_action.get("difficulty", "normal")), last_action.get("member_ids", []))
	return _reject("Сначала проведите бой.")

func set_auto_farm(on: bool) -> void:
	if offline_catchup_active or not manual_pending.is_empty():
		return
	if not on:
		farm_enabled = false
		changed.emit()
		return
	if str(last_action.get("kind", "")) != "dungeon":
		_reject("Автофарм доступен только для пройденных этапов подземелий.")
		return
	var cleared := int(player.get("progress", {}).get(str(last_action.get("progress_key", str(last_action.get("dungeon_id", 0)))), 0))
	if int(last_action.get("stage", 1)) > cleared:
		_reject("Сначала пройдите этап вручную.")
		return
	farm_enabled = true
	_next_farm = time_min + _farm_interval()
	changed.emit()

func _farm_interval() -> float:
	return maxf(2.0, 6.0 - float(player.get("vip", 0)) * 0.35)

func _run_farm() -> void:
	_next_farm = time_min + _farm_interval()
	if last_action.get("kind") != "dungeon":
		farm_enabled = false
		return
	if energy_of() < int(ENERGY_COST["dungeon"]):
		# Auto farm automatically waits for genuine energy recovery. No free loot.
		return
	var result := do_dungeon(player, int(last_action.get("dungeon_id", 0)), int(last_action.get("stage", 1)), false, str(last_action.get("difficulty", "normal")))
	if not bool(result.get("ok", false)):
		farm_enabled = false
		return
	var reward: Dictionary = result.get("reward", {})
	add_event("Автофарм", "%s: %s%s" % [result.get("title", "Подземелье"), "победа" if int(result.get("winner", 1)) == 0 else "поражение", " · +%s золота, +%s опыта" % [reward.get("gold", 0), reward.get("xp", 0)] if int(result.get("winner", 1)) == 0 else ""])

func arena_opponents() -> Array:
	return [] if player.is_empty() else World.arena_opponents(self, player, 5)

func leaderboard(by: String = "rating", limit: int = 20) -> Array:
	return [] if player.is_empty() else World.leaderboard(self, by, limit)

func online_count() -> int:
	return 0 if player.is_empty() else World.online_count(self)

func league(rating: int) -> String:
	return World.league(rating)

func _finish_economy(result: Dictionary, success_text: String = "", durable: bool = true) -> Dictionary:
	if not bool(result.get("ok", false)):
		notice.emit(str(result.get("error", "Действие недоступно.")))
	else:
		if save_enabled and not (save_game() if durable else request_save()):
			notice.emit("Действие выполнено, но сохранение не удалось.")
		elif not success_text.is_empty():
			notice.emit(success_text)
		changed.emit()
	return result

# Durable player economy actions are synchronous. Capture only the state the
# operation can mutate, not the whole NPC world. Keep canonical actor/guild
# Dictionary identities (the actor index and live UI refer to those objects).
func _economy_checkpoint(actor_ids: Array = [], affected_guilds: Array = [], include_guilds: bool = false, include_auction: bool = false) -> Dictionary:
	if not save_enabled:
		return {}
	var actors: Array = []
	var seen := {}
	for id in ["player"] + actor_ids:
		if seen.has(id):
			continue
		seen[id] = true
		var actor := get_actor(str(id))
		if not actor.is_empty():
			actors.append({"target": actor, "state": actor.duplicate(true)})
	var before := {"actors": actors, "rng_state": rng.state, "events": events.duplicate(), "chat": chat.duplicate(), "rare_drops": rare_drops.duplicate()}
	if include_guilds:
		before["guild_refs"] = guilds.duplicate()
		var records: Array = []
		for guild in affected_guilds:
			if not guild.is_empty():
				records.append({"target": guild, "state": guild.duplicate(true)})
		before["guild_records"] = records
	if include_auction:
		before["auction"] = auction_state.duplicate(true)
	return before

func _rollback_economy(before: Dictionary) -> void:
	for record in before["actors"]:
		var actor: Dictionary = record["target"]
		actor.clear()
		actor.merge(record["state"], true)
	if before.has("guild_refs"):
		for record in before["guild_records"]:
			var guild: Dictionary = record["target"]
			guild.clear()
			guild.merge(record["state"], true)
		guilds.assign(before["guild_refs"])
	if before.has("auction"):
		auction_state.clear()
		auction_state.merge(before["auction"], true)
	# Log/reward helpers append/remove records, rather than editing old entries.
	events.assign(before["events"])
	chat.assign(before["chat"])
	rare_drops.assign(before["rare_drops"])
	rng.state = int(before["rng_state"])

func _finish_durable_economy(result: Dictionary, before: Dictionary, success_text: String = "", reveal_pack: bool = false) -> Dictionary:
	if not bool(result.get("ok", false)):
		return _finish_economy(result)
	if save_enabled and not save_game():
		_rollback_economy(before)
		changed.emit()
		return _reject("Не удалось сохранить действие. Изменения отменены.")
	# Publish the successful result only after the actual atomic commit. QA
	# sessions with persistence explicitly disabled keep their previous behavior.
	if reveal_pack:
		pack_opened.emit(result.get("items", []))
	if not success_text.is_empty():
		notice.emit(success_text)
	changed.emit()
	return result

func set_combat_formation(value: String) -> Dictionary:
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Расстановку нельзя изменить в незавершённом бою или во время загрузки.")
	if not value in ["auto", "front", "back"]:
		return _reject("Неизвестная позиция в строю.")
	player["combat_formation"] = value
	return _finish_economy({"ok": true, "formation": value}, "Личное предпочтение строя сохранено. На командной арене согласованная расстановка имеет приоритет; фактический ряд зависит от состава.", false)

func equip(item_id: String) -> Dictionary:
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	return _finish_economy(Economy.equip(player, item_id), "Экипировка изменена.", false)

func quick_equip() -> Dictionary:
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	return _finish_economy(Economy.quick_equip(player), "Подобрана лучшая экипировка.", false)

func sell(item_id: String) -> Dictionary:
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	var before := _economy_checkpoint()
	return _finish_durable_economy(Economy.sell(player, item_id), before, "Предмет продан.")

func sell_rarity(rarity: int) -> Dictionary:
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	var before := _economy_checkpoint()
	return _finish_durable_economy(Economy.sell_rarity(player, rarity), before, "Продажа завершена.")

func upgrade(item_id: String) -> Dictionary:
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	# A failed paid attempt is also a real completed transaction. Persist both
	# the actual world RNG and debit, or roll back the in-memory actor and RNG
	# if the atomic save cannot be committed. No free reroll after reload.
	var before: Dictionary = player.duplicate(true)
	var rng_before: int = rng.state
	var result: Dictionary = Economy.upgrade(player, item_id, rng)
	if not bool(result.get("ok", false)):
		return _finish_economy(result)
	if save_enabled and not save_game():
		player.clear(); player.merge(before, true)
		rng.state = rng_before
		changed.emit()
		return _reject("Не удалось записать заточку. Золото, предмет и результат попытки не изменены.")
	if bool(result.get("upgraded", false)):
		notice.emit("Заточка успешна: +%d. Потрачено %d зол." % [int(result["rank_after"]), int(result["cost"])])
	else:
		notice.emit("Заточка не удалась: +%d сохранён. Потрачено %d зол." % [int(result["rank_after"]), int(result["cost"])])
	changed.emit()
	return result

func open_pack(pack_id: String, count: int = 1) -> Dictionary:
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	var before := _economy_checkpoint()
	var result: Dictionary = Economy.open_pack(player, pack_id, count, calendar_minutes(), rng)
	if bool(result.get("ok", false)):
		notify_reward(player, result)
	return _finish_durable_economy(result, before, "", true)

func buy_pack(pack_id: String, count: int = 1) -> Dictionary:
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	var before := _economy_checkpoint()
	return _finish_durable_economy(Economy.purchase_pack(player, pack_id, count), before, "Ключи приобретены.")

func buy_gear(slot: String) -> Dictionary:
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	var before := _economy_checkpoint()
	return _finish_durable_economy(Economy.buy_gear(player, slot, rng), before, "Предмет куплен.")

func unequip(slot: String) -> Dictionary:
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	return _finish_economy(Economy.unequip(player, slot), "Предмет снят.", false)

func buy_crystals(offer_id: String, count: int = 1) -> Dictionary:
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	var before := _economy_checkpoint()
	var old_vip := int(player.get("vip", 0))
	var result: Dictionary = Economy.buy_crystals(player, offer_id, count)
	if bool(result.get("ok", false)) and int(player.get("vip", 0)) > old_vip:
		add_event("VIP", "%s повысил VIP до %d!" % [player.get("nick", ""), player.get("vip", 0)])
	return _finish_durable_economy(result, before, "Виртуальная покупка завершена. Реальных платежей нет.")

func claim_daily() -> Dictionary:
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	var before := _economy_checkpoint()
	var reward: Dictionary = Economy.claim_daily(player, calendar_minutes())
	if bool(reward.get("ok", false)):
		notify_reward(player, reward)
	return _finish_durable_economy(reward, before, "Ежедневный подарок получен.")

func cosmetics_catalog() -> Array:
	var module: Variant = Economy
	if player.is_empty() or not module.has_method("cosmetics_catalog"):
		return []
	return module.cosmetics_catalog(player)

func equip_cosmetic(slot: String, cosmetic_id: String) -> Dictionary:
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	var module: Variant = Economy
	if not module.has_method("equip_cosmetic"):
		return _reject("Облики пока недоступны.")
	return _finish_economy(module.equip_cosmetic(player, slot, cosmetic_id), "Облик изменён.", false)

func select_title(title: String) -> Dictionary:
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	if not title.is_empty() and not title in player.get("titles", []):
		return _reject("Это звание ещё не получено.")
	player["active_title"] = title
	return _finish_economy({"ok": true}, "Звание изменено.", false)

func tower_milestone_catalog() -> Array:
	var module: Variant = Economy
	if player.is_empty() or not module.has_method("tower_milestone_catalog"):
		return []
	return module.tower_milestone_catalog(player)

func claim_tower_milestone(floor: int) -> Dictionary:
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	var module: Variant = Economy
	if not module.has_method("award_tower_milestone"):
		return _reject("Награды башни пока недоступны.")
	var before := _economy_checkpoint()
	return _finish_durable_economy(module.award_tower_milestone(player, floor), before, "Награда этапа башни получена.")

func collection_catalog() -> Array:
	var module: Variant = Economy
	if player.is_empty() or not module.has_method("collection_catalog"):
		return []
	return module.collection_catalog(player)

func claim_collection(collection_id: String) -> Dictionary:
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	var module: Variant = Economy
	if not module.has_method("claim_collection"):
		return _reject("Коллекции пока недоступны.")
	var before := _economy_checkpoint()
	var result: Dictionary = module.claim_collection(player, collection_id)
	if bool(result.get("ok", false)):
		notify_reward(player, result)
	return _finish_durable_economy(result, before, "Награда коллекции получена.")

func _ensure_season() -> void:
	var module: Variant = World
	if module.has_method("ensure_season"):
		module.ensure_season(self)

func _guild_script() -> Variant:
	return Guild

func _guild_action(method: String, args: Array, success: String = "") -> Dictionary:
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	var module: Variant = _guild_script()
	if module == null:
		return _reject("Гильдии пока недоступны.")
	var full_args: Array = [self, player]
	full_args.append_array(args)
	# Founding/dissolution, treasury and physical loot have immediate
	# economic consequences. Founding also removes pending requests across
	# guilds; grants/allocation/leave may change other members and relations.
	if method in ["create", "leave", "contribute", "invest", "grant_treasury", "allocate_loot"]:
		var own: Dictionary = Guild.guild_of(self, player)
		var affected: Array = guilds if method == "create" else [own]
		var actor_ids: Array = own.get("members", []) if method in ["leave", "grant_treasury", "allocate_loot"] else []
		var before := _economy_checkpoint(actor_ids, affected, true)
		return _finish_durable_economy(module.callv(method, full_args), before, success)
	var result: Dictionary = module.callv(method, full_args)
	return _finish_economy(result, success)

func guild_create(guild_name: String, open: bool = true) -> Dictionary:
	return _guild_action("create", [guild_name, open], "Гильдия основана.")

func guild_apply(guild_id: String) -> Dictionary:
	return _guild_action("apply", [guild_id], "Заявка отправлена.")

func guild_leave() -> Dictionary:
	return _guild_action("leave", [], "Вы покинули гильдию.")

func guild_invite(target_id: String) -> Dictionary:
	return _guild_action("invite", [target_id], "Приглашение отправлено.")

func guild_accept_invite(guild_id: String) -> Dictionary:
	return _guild_action("accept_invite", [guild_id], "Приглашение принято.")

func guild_decide_application(applicant_id: String, accept: bool) -> Dictionary:
	return _guild_action("decide_application", [applicant_id, accept], "Решение принято.")

func guild_kick(target_id: String) -> Dictionary:
	return _guild_action("kick", [target_id], "Участник исключён из состава.")

func guild_set_rank(target_id: String, rank: String) -> Dictionary:
	return _guild_action("set_rank", [target_id, rank], "Ранг обновлён.")

func guild_contribute(gold: int) -> Dictionary:
	return _guild_action("contribute", [gold], "Золото внесено в казну.")

func guild_invest(amount: int) -> Dictionary:
	return _guild_action("invest", [amount], "Казна вложена в развитие гильдии.")

func guild_grant_treasury(target_id: String, amount: int) -> Dictionary:
	return _guild_action("grant_treasury", [target_id, amount], "Золото выдано из казны.")

func guild_allocate_loot(item_id: String, target_id: String) -> Dictionary:
	return _guild_action("allocate_loot", [item_id, target_id], "Трофей выдан участнику.")

func guild_set_recruit_policy(target: int, strategy: String, open_guild: Variant = null, min_level: int = -1) -> Dictionary:
	return _guild_action("set_recruit_policy", [target, strategy, open_guild, min_level], "Политика набора обновлена.")

func guild_set_attendance(plan_id: String, attend: bool) -> Dictionary:
	return _guild_action("set_attendance", [plan_id, attend], "Участие в календаре обновлено.")

func guild_set_loot_policy(policy: String) -> Dictionary:
	return _guild_action("set_loot_policy", [policy], "Правила распределения трофеев обновлены.")

func _start_group_manual(prepared: Dictionary, kind: String) -> Dictionary:
	if not bool(prepared.get("ok", false)):
		return _reject(str(prepared.get("error", "Групповой бой недоступен.")))
	var ctx: Dictionary = prepared.get("context", {})
	var session: Dictionary = prepared.get("session", {})
	if ctx.is_empty() or session.is_empty() or not bool(session.get("ok", false)):
		return _reject("Не удалось собрать отряд.")
	ctx["kind"] = kind
	if not ctx.has("title"):
		if kind == "guild_raid":
			var catalog: Array = Guild.raid_catalog()
			var raid_id := int(ctx.get("raid_id", 0))
			ctx["title"] = "Рейд · %s" % catalog[raid_id].get("name", "") if raid_id >= 0 and raid_id < catalog.size() else "Рейд гильдии"
		elif kind == "party_dungeon":
			ctx["title"] = "Совместное подземелье"
		else:
			ctx["title"] = "Война гильдий"
	farm_enabled = false
	_set_manual_pending(ctx, session)
	var snapshot := manual_state()
	if bool(snapshot.get("finished", false)):
		var engine: Variant = Combat
		return _finish_manual(engine.battle_result(session))
	if save_enabled and not save_game():
		notice.emit("Отряд собран, но не удалось записать его состояние.")
	changed.emit()
	manual_updated.emit(snapshot)
	return {"ok": true, "manual": true, "snapshot": snapshot}

func guild_raid(raid_id: int, member_ids: Array = [], manual: bool = false) -> Dictionary:
	var guard := _guard_battle()
	if not guard["ok"]: return guard
	if manual:
		var module: Variant = Guild
		if not module.has_method("begin_manual_raid"):
			return _reject("Ручной рейд пока недоступен.")
		return _start_group_manual(module.begin_manual_raid(self, player, raid_id, member_ids), "guild_raid")
	var result: Dictionary = Guild.raid(self, player, raid_id, member_ids)
	if not bool(result.get("ok", false)):
		return _reject(str(result.get("error", "Рейд недоступен.")))
	result["kind"] = "guild_raid"
	return _show_battle(result, {"kind": "guild_raid", "raid_id": raid_id, "member_ids": member_ids.duplicate()})

func guild_war(target_guild_id: String, member_ids: Array = [], manual: bool = false) -> Dictionary:
	var guard := _guard_battle()
	if not guard["ok"]: return guard
	if manual:
		var module: Variant = Guild
		if not module.has_method("begin_manual_war"):
			return _reject("Ручная война пока недоступна.")
		return _start_group_manual(module.begin_manual_war(self, player, target_guild_id, member_ids), "guild_war")
	var result: Dictionary = Guild.war(self, player, target_guild_id, member_ids)
	if not bool(result.get("ok", false)):
		return _reject(str(result.get("error", "Война недоступна.")))
	result["kind"] = "guild_war"
	return _show_battle(result, {"kind": "guild_war", "target_guild_id": target_guild_id, "member_ids": member_ids.duplicate()})

func guild_mass_war(target_guild_id: String, member_ids: Array = [], manual: bool = false) -> Dictionary:
	var guard := _guard_battle()
	if not guard["ok"]: return guard
	var module: Variant = Guild
	if not module.has_method("mass_war") or not module.has_method("begin_manual_mass_war"):
		return _reject("Массовая война пока недоступна.")
	if manual:
		return _start_group_manual(module.begin_manual_mass_war(self, player, target_guild_id, member_ids), "guild_mass_war")
	var result: Dictionary = module.mass_war(self, player, target_guild_id, member_ids)
	if not bool(result.get("ok", false)):
		return _reject(str(result.get("error", "Массовая война недоступна.")))
	result["kind"] = "guild_mass_war"
	return _show_battle(result, {"kind": "guild_mass_war", "target_guild_id": target_guild_id, "member_ids": member_ids.duplicate()})

func _party_script() -> Variant:
	if _party_module == null and ResourceLoader.exists("res://scripts/parties.gd"):
		_party_module = load("res://scripts/parties.gd")
	return _party_module

func _party_action(method: String, args: Array, success: String = "") -> Dictionary:
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	var module: Variant = _party_script()
	if module == null:
		return _reject("Отряды пока недоступны.")
	var full_args: Array = [self, player]
	full_args.append_array(args)
	var result: Dictionary = module.callv(method, full_args)
	return _finish_economy(result, success)

func party_lfg_candidates(difficulty: String = "normal", dungeon_id: int = 0, stage: int = 1, count: int = 10) -> Array:
	var module: Variant = _party_script()
	return [] if module == null or player.is_empty() else module.lfg_candidates(self, player, difficulty, dungeon_id, stage, count)

func party_create(party_name: String, open_party: bool = true, target_size: int = 3) -> Dictionary:
	return _party_action("create", [party_name, open_party, target_size], "Отряд создан.")

func party_set_goal(dungeon_id: int, stage: int, difficulty: String = "normal", target_size: int = 3, open_party: bool = true) -> Dictionary:
	return _party_action("set_goal", [dungeon_id, stage, difficulty, target_size, open_party], "Цель отряда обновлена.")

func party_join(party_id: String) -> Dictionary:
	return _party_action("join", [party_id], "Заявка на вступление обработана.")

func party_invite(target_id: String) -> Dictionary:
	return _party_action("invite", [target_id], "Приглашение в отряд отправлено.")

func party_respond_invite(party_id: String, accept: bool) -> Dictionary:
	return _party_action("respond_invite", [party_id, accept], "Решение принято.")

func party_decide_application(applicant_id: String, accept: bool) -> Dictionary:
	return _party_action("decide_application", [applicant_id, accept], "Решение принято.")

func party_leave() -> Dictionary:
	return _party_action("leave", [], "Вы покинули отряд.")

func party_kick(target_id: String) -> Dictionary:
	return _party_action("kick", [target_id], "Участник исключён из отряда.")

func party_disband() -> Dictionary:
	return _party_action("disband", [], "Отряд распущен.")

func party_dungeon(id: int, stage: int, manual: bool = false, difficulty: String = "normal", member_ids: Array = []) -> Dictionary:
	var guard := _guard_battle()
	if not guard["ok"]: return guard
	var module: Variant = _party_script()
	if module == null:
		return _reject("Отряды пока недоступны.")
	if manual:
		return _start_group_manual(module.begin_manual(self, player, id, stage, difficulty, member_ids), "party_dungeon")
	var result: Dictionary = module.run_dungeon(self, player, id, stage, difficulty, member_ids)
	if not bool(result.get("ok", false)):
		return _reject(str(result.get("error", "Совместное подземелье недоступно.")))
	result["kind"] = "party_dungeon"
	return _show_battle(result, {"kind": "party_dungeon", "dungeon_id": id, "stage": stage, "difficulty": difficulty, "member_ids": member_ids.duplicate()})

func _auction_script() -> Variant:
	if _auction_module == null and ResourceLoader.exists("res://scripts/auction.gd"):
		_auction_module = load("res://scripts/auction.gd")
	return _auction_module

func _ensure_auction() -> void:
	var module: Variant = _auction_script()
	if module != null:
		module.ensure_state(self)

func _auction_action(method: String, args: Array, success: String = "") -> Dictionary:
	if offline_catchup_active or player.is_empty() or not manual_pending.is_empty():
		return _reject("Действие недоступно во время загрузки или ручного боя.")
	var module: Variant = _auction_script()
	if module == null:
		return _reject("Аукцион пока недоступен.")
	var full_args: Array = [self, player]
	full_args.append_array(args)
	# A bid/settlement may refund the old bidder and credit the seller;
	# save their canonical wallets too, not just the initiating player.
	var actor_ids: Array = []
	if method in ["bid", "buy_now", "cancel"] and not args.is_empty():
		var listings: Variant = auction_state.get("listings", [])
		if listings is Array:
			for listing in listings:
				if listing is Dictionary and str(listing.get("id", "")) == str(args[0]):
					actor_ids = [str(listing.get("seller_id", "")), str(listing.get("bidder_id", ""))]
					break
	var before := _economy_checkpoint(actor_ids, [], false, true)
	var result: Dictionary = module.callv(method, full_args)
	return _finish_durable_economy(result, before, success)

func auction_list(item_id: String, start_price: int, buy_now: int = 0, duration: int = 180) -> Dictionary:
	return _auction_action("list_item", [item_id, start_price, buy_now, duration], "Лот выставлен.")

func auction_buy(listing_id: String) -> Dictionary:
	return _auction_action("buy_now", [listing_id], "Лот приобретён.")

func auction_bid(listing_id: String, amount: int) -> Dictionary:
	return _auction_action("bid", [listing_id, amount], "Ставка размещена.")

func auction_cancel(listing_id: String) -> Dictionary:
	return _auction_action("cancel", [listing_id], "Лот снят.")

func auction_claim_pending() -> Dictionary:
	return _auction_action("claim_pending", [], "Возвраты получены.")

func auction_catalog() -> Array:
	var module: Variant = _auction_script()
	return [] if module == null else module.catalog(self)

func auction_history(actor_id: String = "", limit: int = 100) -> Array:
	var module: Variant = _auction_script()
	return [] if module == null else module.history(self, actor_id, limit)

func _save_absolute() -> String:
	return SaveLease.canonical(save_path)

func _file_identity(path: String) -> String:
	return FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "missing"

func _file_stamp(path:String)->Array:
	if not FileAccess.file_exists(path):return [-1,0]
	var file:=FileAccess.open(path,FileAccess.READ)
	if file==null:return []
	return [file.get_length(),FileAccess.get_modified_time(path)]

func _save_problem(message: String) -> bool:
	save_load_error = message
	push_warning(message)
	return false

func _prepare_save_write() -> bool:
	var destination := _save_absolute()
	if _save_conflict_path==destination:return _save_problem("Сохранение изменено вне этого сеанса. Запись запрещена; перезапустите игру.")
	# A live world may be exported to a new (unused) test slot, but may never
	# overwrite an existing slot it has not successfully loaded.
	if _save_expected_path!=destination and FileAccess.file_exists(destination):
		return _save_problem("Сохранение не было успешно открыто. Запись запрещена.")
	if not _save_lease.acquire(destination):return _save_problem(_save_lease.last_error)
	if _save_expected_path!=destination:
		_save_expected_path=destination
		_save_expected_hash="missing"
		_save_expected_stamp=[-1,0]
		_journal_expected_hash=_file_identity(destination+".manual")
	return _save_identity_matches(destination,false)

func _save_identity_matches(destination: String, full_world_hash: bool = true) -> bool:
	# The exclusive lease serializes cooperating clients. Exact on-disk
	# identity additionally prevents stale overwrite after an external edit.
	if destination!=_save_expected_path or not _save_lease.held(destination):
		_save_conflict_path=destination
		return _save_problem("Право записи сохранения утрачено. Файл защищён.")
	# The manual journal is small, and a cooperating writer cannot change
	# the full checkpoint during our lease. Avoid rereading the entire
	# compressed world on every tactical click. If its file metadata has
	# changed, use the same exact hash guard as a full world commit.
	var stamp:=_file_stamp(destination)
	var check_base:=full_world_hash or stamp.is_empty() or stamp!=_save_expected_stamp
	if _save_expected_hash.is_empty() or _journal_expected_hash.is_empty() or (check_base and _file_identity(destination)!=_save_expected_hash) or _file_identity(destination+".manual")!=_journal_expected_hash:
		_save_conflict_path=destination
		return _save_problem("Сохранение изменено вне этого сеанса. Запись запрещена; перезапустите игру.")
	if check_base:_save_expected_stamp=stamp
	return true

func _capture_save_state(timestamp_override: float = -1.0) -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"server_name": server_name, "player": player, "npcs": npcs, "guilds": guilds, "parties": parties,
		"manual_pending": manual_pending, "manual_sequence": manual_sequence, "world_nonce": world_nonce,
		"season_state": season_state, "season_days": season_days,
		"auction_state": auction_state, "team_arena_data": team_arena_data,
		"time_min": time_min, "time_scale": time_scale, "clock_origin_min": clock_origin_min,
		"carry": _carry, "saved_at_unix": Time.get_unix_time_from_system() if timestamp_override < 0.0 else timestamp_override,
		"events": events, "chat": chat, "rare_drops": rare_drops,
		"rng_state": rng.state, "rng_seed": rng.seed,
		"last_action": last_action,
		"last_boss_announced": _last_boss_announced, "last_boss_warning": _last_boss_warning
	}

func _commit_save_blob(temp_absolute: String, destination_absolute: String, generation: int, clear_journal: bool = false, verified_hash: String = "") -> bool:
	# Old background snapshots can never overwrite a newer synchronous save.
	if generation <= _save_committed_generation or destination_absolute != _save_absolute():
		if FileAccess.file_exists(temp_absolute):DirAccess.remove_absolute(temp_absolute)
		return false
	if not _save_identity_matches(destination_absolute):
		if FileAccess.file_exists(temp_absolute):DirAccess.remove_absolute(temp_absolute)
		return false
	var written_hash:=verified_hash if not verified_hash.is_empty() else _file_identity(temp_absolute)
	if written_hash.is_empty() or written_hash=="missing":
		if FileAccess.file_exists(temp_absolute):DirAccess.remove_absolute(temp_absolute)
		return _save_problem("Не удалось подтвердить временное сохранение.")
	var result := DirAccess.rename_absolute(temp_absolute, destination_absolute)
	if result != OK:
		push_warning("Не удалось заменить сохранение: %s" % result)
		if FileAccess.file_exists(temp_absolute):DirAccess.remove_absolute(temp_absolute)
		return false
	_save_expected_hash=written_hash
	_save_expected_stamp=_file_stamp(destination_absolute)
	_save_committed_generation = generation
	if clear_journal:_clear_manual_journal()
	return true

func save_game(timestamp_override: float = -1.0) -> bool:
	# Explicit saves, combat decisions/settlement, escrow and all irreversible
	# economy operations are synchronous transactions. Background autosave
	# cannot supersede their generations.
	if not save_enabled or player.is_empty() or offline_catchup_active:
		return false
	if not _prepare_save_write():return false
	_save_generation += 1
	var generation := _save_generation
	var destination := _save_absolute()
	var temp := destination + ".sync_%s_%d.tmp" % [_save_lease.token,generation]
	var result := SaveWorker.write_blob(_capture_save_state(timestamp_override), temp)
	if not bool(result.get("ok", false)):
		push_warning(str(result.get("error", "Не удалось сохранить игру.")))
		if FileAccess.file_exists(temp):DirAccess.remove_absolute(temp)
		return false
	_autosave_queued = false
	return _commit_save_blob(temp, destination, generation, manual_pending.is_empty(), str(result.get("sha256","")))

func request_save() -> bool:
	# Coalesced, non-critical autosave: one immutable snapshot per worker;
	# all file compression/IO occurs off the UI/render thread.
	if not save_enabled or player.is_empty() or offline_catchup_active:
		return false
	if not _prepare_save_write():return false
	_save_generation += 1
	if _autosave_thread != null:
		_autosave_queued = true
		return true
	return _start_autosave()

func _start_autosave() -> bool:
	if not save_enabled or player.is_empty() or offline_catchup_active or not _prepare_save_write():
		_autosave_queued = false
		return false
	_autosave_generation = _save_generation
	_autosave_destination = _save_absolute()
	_autosave_temp = _autosave_destination + ".async_%s_%d.tmp" % [_save_lease.token,_autosave_generation]
	# Duplicate on the game thread: no background read of a changing actor,
	# auction escrow, manual combat, or guild roster.
	var frozen := _capture_save_state().duplicate(true)
	var target := _autosave_temp
	_autosave_queued = false
	_autosave_thread = Thread.new()
	var error := _autosave_thread.start(func(): return SaveWorker.write_blob(frozen, target))
	if error != OK:
		_autosave_thread = null
		push_warning("Не удалось запустить фоновое сохранение: %s" % error)
		return false
	return true

func _poll_autosave() -> void:
	if _autosave_thread == null or _autosave_thread.is_alive():
		return
	var result: Variant = _autosave_thread.wait_to_finish()
	_autosave_thread = null
	if result is Dictionary and bool(result.get("ok", false)):
		_commit_save_blob(_autosave_temp, _autosave_destination, _autosave_generation,false,str(result.get("sha256","")))
	else:
		push_warning("Фоновое сохранение не удалось.")
		if FileAccess.file_exists(_autosave_temp):
			DirAccess.remove_absolute(_autosave_temp)
	if _autosave_queued:
		_start_autosave()

func _drain_autosave(commit_latest: bool) -> void:
	# Never leave a worker holding old world data after a load or explicit reset.
	_autosave_queued = false
	if _autosave_thread == null:
		return
	var result: Variant = _autosave_thread.wait_to_finish()
	_autosave_thread = null
	if commit_latest and result is Dictionary and bool(result.get("ok", false)):
		_commit_save_blob(_autosave_temp, _autosave_destination, _autosave_generation,false,str(result.get("sha256","")))
	elif FileAccess.file_exists(_autosave_temp):
		DirAccess.remove_absolute(_autosave_temp)

func _manual_journal_path() -> String:
	return save_path + ".manual"

func _clear_manual_journal() -> void:
	var destination:=_save_absolute()
	var path := destination+".manual"
	if not _save_lease.held(destination) or _save_expected_path!=destination or _file_identity(path)!=_journal_expected_hash:return
	if FileAccess.file_exists(path):DirAccess.remove_absolute(path)
	_journal_expected_hash=_file_identity(path)

func _save_manual_journal() -> bool:
	# The full world/energy reservation was committed at encounter start.
	# During a waiting turn, only the genuine combat session changes. Persist
	# that tiny session atomically without serializing the entire 1000-NPC world.
	if not save_enabled or manual_pending.is_empty() or str(manual_pending.get("nonce", "")).is_empty():
		return false
	var revision := int(manual_pending.get("revision", 0))
	if revision <= 0 or not _prepare_save_write():
		return false
	var payload := {
		"version": SAVE_VERSION, "world_nonce": world_nonce, "nonce": manual_pending["nonce"],
		"revision": revision, "context": manual_pending["context"], "session": manual_pending["session"]
	}
	var destination:=_save_absolute()
	var path := destination+".manual"
	var temp := path + ".%s.tmp"%_save_lease.token
	var large_battle := str(manual_pending.get("context", {}).get("kind", "")) == "guild_mass_war"
	var file := FileAccess.open_compressed(temp, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD) if large_battle else FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_var(payload, false)
	file.flush()
	var error := file.get_error()
	file = null
	if error != OK:
		DirAccess.remove_absolute(temp)
		return false
	var saved: Variant = _read_save_data(temp)
	if not saved is Dictionary or saved != payload or not _save_identity_matches(destination,false):
		DirAccess.remove_absolute(temp)
		return false
	var written_hash:=_file_identity(temp)
	if written_hash.is_empty() or written_hash=="missing":
		DirAccess.remove_absolute(temp);return false
	if DirAccess.rename_absolute(temp,path)!=OK:
		DirAccess.remove_absolute(temp);return false
	_journal_expected_hash=written_hash
	return true

func _apply_manual_journal() -> void:
	# Ignore stale or foreign journals, including one left after a successfully
	# settled battle. Only the exact reserved pending encounter may resume.
	if manual_pending.is_empty() or str(manual_pending.get("nonce", "")).is_empty():
		return
	var path := _manual_journal_path()
	if not FileAccess.file_exists(path):
		return
	var raw: Variant = _read_save_data(path)
	if not raw is Dictionary:
		return
	var data: Dictionary = raw
	var revision := int(data.get("revision", 0))
	if int(data.get("version", 0)) != SAVE_VERSION or str(data.get("world_nonce", "")) != world_nonce or str(data.get("nonce", "")) != str(manual_pending["nonce"]) or revision <= int(manual_pending.get("revision", 0)) or revision > 100000:
		return
	if data.get("context", {}) != manual_pending.get("context", {}) or not data.get("session") is Dictionary:
		return
	var session: Dictionary = data["session"]
	var baseline: Dictionary = manual_pending.get("session", {})
	if bool(session.get("finished", false)) or not session.get("fighters") is Array or session.get("initial_units", []) != baseline.get("initial_units", []) or session.get("fighters", []).size() != baseline.get("fighters", []).size():
		return
	if session.get("rng_seed", 0) != baseline.get("rng_seed", 0):
		return
	manual_pending["session"] = session
	manual_pending["revision"] = revision

func _read_save_data(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var magic := file.get_buffer(4).get_string_from_ascii()
	file = null
	if magic == "GCPF":
		file = FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	else:
		# Backward-compatible with uncompressed FileAccess variant saves.
		file = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	return file.get_var(false)

func load_game(apply_offline: bool = true, async_catchup: bool = false) -> bool:
	_drain_autosave(false)
	var destination:=_save_absolute()
	if not FileAccess.file_exists(destination):return false
	if save_enabled and not _save_lease.acquire(destination):return _save_problem(_save_lease.last_error)
	var base_hash:=_file_identity(destination)
	var journal_hash:=_file_identity(destination+".manual")
	var loaded:=not base_hash.is_empty() and base_hash!="missing" and not journal_hash.is_empty() and _load_game_checked(apply_offline,async_catchup,destination,base_hash,journal_hash)
	if not loaded:
		# Do not leave a failed load path authorized for a later autosave.
		_save_expected_path=""; _save_expected_hash=""; _journal_expected_hash=""; _save_expected_stamp=[]
		_save_lease.release()
		if save_load_error.is_empty():save_load_error="Не удалось открыть сохранение. Файл защищён от перезаписи."
	return loaded

func _load_game_checked(apply_offline: bool, async_catchup: bool, destination:String, base_hash:String, journal_hash:String) -> bool:
	var raw: Variant = _read_save_data(destination)
	if not raw is Dictionary:
		return false
	var data: Dictionary = raw
	if int(data.get("version", 0)) != SAVE_VERSION or not data.get("player") is Dictionary or not data.get("npcs") is Array:
		return false
	var loaded_player: Dictionary = data["player"]
	var loaded_npcs: Array = data["npcs"]
	if loaded_player.is_empty() or loaded_npcs.size() != NPC_COUNT:
		push_warning("Сохранение неполное: ожидалось %d постоянных виртуальных игроков." % NPC_COUNT)
		return false
	if str(loaded_player.get("id", "")) != "player":
		return false
	var seen_ids := {"player": true}
	for npc in loaded_npcs:
		if not npc is Dictionary:
			return false
		var id := str(npc.get("id", ""))
		if id.is_empty() or seen_ids.has(id):
			push_warning("В сохранении обнаружены повторяющиеся или пустые идентификаторы NPC.")
			return false
		seen_ids[id] = true
	# Reject a damaged snapshot before replacing any live state.
	var integrity_error:=SaveIntegrity.validate(data)
	if not integrity_error.is_empty():return _save_problem(integrity_error+" Исходный файл защищён.")
	for key in ["guilds", "parties", "events", "chat", "rare_drops"]:
		if not data.get(key, []) is Array:
			return false
	for key in ["manual_pending", "season_state", "auction_state", "last_action"]:
		if not data.get(key, {}) is Dictionary:
			return false
	var seen_guilds := {}
	for record in data.get("guilds", []):
		if not record is Dictionary:
			return false
		var guild_id := str(record.get("id", ""))
		if guild_id.is_empty() or seen_guilds.has(guild_id):
			return false
		if not seen_ids.has(str(record.get("leader_id", ""))) or not record.get("members", []) is Array:
			return false
		for member_id in record.get("members", []):
			if not seen_ids.has(str(member_id)):
				return false
		seen_guilds[guild_id] = true
	var seen_parties := {}
	var party_members := {}
	for record in data.get("parties", []):
		if not record is Dictionary:
			return false
		var party_id := str(record.get("id", ""))
		if party_id.is_empty() or seen_parties.has(party_id) or not record.get("members") is Array:
			return false
		var roster: Array = record["members"]
		if roster.is_empty() or roster.size() > 5 or not str(record.get("leader_id", "")) in roster:
			return false
		for member_id in roster:
			var aid := str(member_id)
			if not seen_ids.has(aid) or party_members.has(aid):
				return false
			party_members[aid] = party_id
		seen_parties[party_id] = record
	for actor_data in [loaded_player] + loaded_npcs:
		if str(actor_data.get("party_id", "")) != str(party_members.get(str(actor_data["id"]), "")):
			return false
	var pending: Dictionary = data.get("manual_pending", {})
	if not pending.is_empty() and (not pending.get("context") is Dictionary or not pending.get("session") is Dictionary):
		return false
	if not pending.is_empty() and str(pending["context"].get("kind", "")) == "party_dungeon":
		var party_context: Dictionary = pending["context"]
		var party_record: Dictionary = seen_parties.get(str(party_context.get("party_id", "")), {})
		if party_record.is_empty() or str(party_record.get("pending_battle", "")) != str(party_context.get("nonce", "")):
			return false
		for member_id in party_context.get("left_ids", []):
			if not member_id in party_record["members"]:
				return false
	if not TeamArena.validate_loaded(data.get("team_arena_data", {}), seen_ids, pending):
		push_warning("Сохранение содержит неверный состав или незавершённый матч командной арены.")
		return false
	if not is_finite(float(data.get("time_min", 0.0))) or float(data.get("time_min", 0.0)) < 0.0:
		return false
	if _file_identity(destination)!=base_hash or _file_identity(destination+".manual")!=journal_hash:
		return _save_problem("Сохранение изменилось при чтении. Повторите запуск.")
	_save_expected_path=destination; _save_expected_hash=base_hash; _journal_expected_hash=journal_hash; _save_expected_stamp=_file_stamp(destination)
	if _save_conflict_path==destination:_save_conflict_path=""
	player = loaded_player
	npcs.assign(loaded_npcs)
	_rebuild_actor_index()
	guilds.assign(data.get("guilds", []))
	parties.assign(data.get("parties", []))
	manual_pending = data.get("manual_pending", {})
	manual_sequence = int(data.get("manual_sequence", 0))
	world_nonce = str(data.get("world_nonce", "legacy_%s" % data.get("rng_seed", 0)))
	season_state = data.get("season_state", {})
	season_days = int(data.get("season_days", 7))
	auction_state = data.get("auction_state", {})
	team_arena_data = data.get("team_arena_data", {})
	server_name = str(data.get("server_name", "Рубеж"))
	time_min = float(data.get("time_min", 0.0))
	clock_origin_min = float(data.get("clock_origin_min", 0.0))
	time_scale = int(data.get("time_scale", 1))
	if not time_scale in SPEEDS:
		time_scale = 1
	events.assign(data.get("events", []))
	chat.assign(data.get("chat", []))
	rare_drops.assign(data.get("rare_drops", []))
	last_action = data.get("last_action", {})
	rng.seed = int(data.get("rng_seed", 0))
	rng.state = int(data.get("rng_state", rng.state))
	_last_boss_announced = int(data.get("last_boss_announced", -1))
	_last_boss_warning = int(data.get("last_boss_warning", -1))
	farm_enabled = false
	last_battle.clear()
	_carry = clampf(float(data.get("carry", 0.0)), 0.0, 60.0)
	_save_elapsed = 0.0
	_last_tick_ms = Time.get_ticks_msec()
	offline_summary.clear()
	offline_catchup_active = false
	player_resting = false
	_ensure_season()
	_ensure_auction()
	_apply_manual_journal()
	save_load_error = ""
	if apply_offline:
		var elapsed_seconds := maxf(0.0, Time.get_unix_time_from_system() - float(data.get("saved_at_unix", Time.get_unix_time_from_system())))
		_prepare_offline(elapsed_seconds, async_catchup)
	changed.emit()
	return true

func _world_metrics() -> Dictionary:
	var totals := {"donated": 0, "packs": 0, "fights": 0, "levels": 0}
	for npc in npcs:
		totals["donated"] += int(npc.get("donated", 0))
		totals["packs"] += int(npc.get("total_packs", 0))
		# All settled battle kinds record one canonical stat per actual participant.
		# Use cumulative totals: history is clipped and mode-specific counters omit
		# team arena and guild PvP. Legacy saves without stats start at zero;
		# the offline summary uses only the difference across the catch-up interval.
		var battle_totals: Dictionary = npc.get("combat_stats_totals", {})
		totals["fights"] += int(battle_totals.get("battles", 0))
		totals["levels"] += int(npc.get("level", 1))
	return totals

func _prepare_offline(elapsed_seconds: float, async_catchup: bool) -> void:
	var elapsed_minutes := floori(elapsed_seconds / 60.0)
	var total := minf(elapsed_seconds / 60.0 + _carry, float(OFFLINE_CAP_MINUTES))
	var simulated := floori(total)
	_carry = total - simulated
	if simulated <= 0:
		return
	offline_catchup_active = true
	_offline_before = _world_metrics()
	_offline_started_at = time_min
	_offline_player_gold = int(player.get("gold", 0))
	_offline_refresh = 0
	offline_summary = {
		"elapsed_minutes": elapsed_minutes, "simulated_minutes": simulated,
		"remaining_minutes": simulated, "completed_minutes": 0, "done": false,
		"capped": elapsed_seconds / 60.0 > float(OFFLINE_CAP_MINUTES),
		"npc_spent": 0, "npc_packs": 0, "npc_fights": 0, "npc_levels": 0,
		"player_market_sales": 0, "player_market_wins": 0, "player_market_returns": 0, "player_market_events": [], "player_gold_delta": 0,
	}
	if not async_catchup:
		advance_minutes(simulated, false)
		offline_summary["remaining_minutes"] = 0
		offline_summary["completed_minutes"] = simulated
		_finish_offline()

func _process_offline() -> void:
	# 1–3 minutes per frame, up to 22 ms before yielding to the UI.
	var start := Time.get_ticks_usec()
	var remaining := int(offline_summary.get("remaining_minutes", 0))
	var count := 0
	while remaining > 0 and count < 3:
		advance_minutes(1, false)
		remaining -= 1
		count += 1
		if Time.get_ticks_usec() - start > 22000:
			break
	offline_summary["remaining_minutes"] = remaining
	offline_summary["completed_minutes"] = int(offline_summary.get("simulated_minutes", 0)) - remaining
	_offline_refresh += count
	if remaining <= 0:
		_finish_offline()
	elif _offline_refresh >= 10:
		_offline_refresh = 0
		changed.emit()

func _finish_offline() -> void:
	var after := _world_metrics()
	offline_summary["npc_spent"] = int(after["donated"]) - int(_offline_before.get("donated", 0))
	offline_summary["npc_packs"] = int(after["packs"]) - int(_offline_before.get("packs", 0))
	offline_summary["npc_fights"] = int(after["fights"]) - int(_offline_before.get("fights", 0))
	offline_summary["npc_levels"] = int(after["levels"]) - int(_offline_before.get("levels", 0))
	# Offline characters never receive fabricated combat rewards. Real pending
	# auction orders can, however, settle legitimately while the human is away.
	offline_summary["player_gold_delta"] = int(player.get("gold", 0)) - _offline_player_gold
	var market: Variant = _auction_script()
	if market != null:
		var rows: Array = market.history(self, str(player.get("id", "player")), 100)
		var actual_events: Array = []
		for row: Dictionary in rows:
			if float(row.get("time", 0.0)) <= _offline_started_at + 0.00001: continue
			if actual_events.size() < 12:
				actual_events.append(row.duplicate(true))
			var status := str(row.get("status", ""))
			if status == "sold":
				if str(row.get("seller_id", "")) == str(player.get("id", "player")):
					offline_summary["player_market_sales"] += 1
				elif str(row.get("buyer_id", "")) == str(player.get("id", "player")):
					offline_summary["player_market_wins"] += 1
			elif status in ["expired", "cancelled", "unsold"] and str(row.get("seller_id", "")) == str(player.get("id", "player")):
				offline_summary["player_market_returns"] += 1
		offline_summary["player_market_events"] = actual_events
	offline_summary["done"] = true
	offline_catchup_active = false
	_last_tick_ms = Time.get_ticks_msec()
	add_event("Сервер", "Пока вас не было (%d мин): NPC открыли %d паков, потратили %d виртуальных ₽ и набрали %d уровней.%s" % [
		int(offline_summary["simulated_minutes"]), int(offline_summary["npc_packs"]), int(offline_summary["npc_spent"]),
		int(offline_summary["npc_levels"]), " Применён лимит восстановления 12 часов." if offline_summary["capped"] else ""
	])
	if not offline_summary.get("player_market_events", []).is_empty():
		add_event("Аукцион", "Пока вас не было: продано %d ваших лотов, получено %d покупок, возвращено %d лотов." % [int(offline_summary["player_market_sales"]), int(offline_summary["player_market_wins"]), int(offline_summary["player_market_returns"])], {"important": true, "actor_id": str(player.get("id", "player")), "context": "offline_market"})
	save_game()
	changed.emit()
	if not manual_pending.is_empty():
		manual_updated.emit(manual_state())

func reset_game(confirmation: String = "") -> void:
	if offline_catchup_active:
		return
	var destination:=_save_absolute()
	if destination in [SaveLease.canonical(DEFAULT_SAVE),SaveLease.canonical("user://rubezh_beta_v4.save")] and (not player.is_empty() or FileAccess.file_exists(destination)) and confirmation != server_name:
		notice.emit("Для удаления единственного сервера введите его точное название.")
		return
	# UI owns explicit typed confirmation. No unrelated files are touched.
	_drain_autosave(false)
	if _save_conflict_path==destination:
		notice.emit("Сохранение изменено вне этого сеанса. Перезапустите игру перед удалением.");return
	if not _save_lease.acquire(destination):
		notice.emit(_save_lease.last_error);return
	if _save_expected_path!=destination:
		# An explicit reset is permitted to remove a protected/damaged slot,
		# but only while no other running session owns it.
		_save_expected_path=destination
		_save_expected_hash=_file_identity(destination)
		_save_expected_stamp=_file_stamp(destination)
		_journal_expected_hash=_file_identity(destination+".manual")
	if not _save_identity_matches(destination):
		notice.emit(save_load_error);return
	_save_generation += 1
	_save_committed_generation = _save_generation
	if FileAccess.file_exists(save_path):
		var error := DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
		if error != OK:
			notice.emit("Не удалось удалить сохранение.")
			return
	player = {}
	npcs.clear()
	_actor_index.clear()
	guilds.clear()
	parties.clear()
	manual_pending.clear()
	manual_sequence = 0
	world_nonce = ""
	_clear_manual_journal()
	_save_expected_path=""; _save_expected_hash=""; _journal_expected_hash=""; _save_expected_stamp=[]
	_save_lease.release()
	season_state.clear()
	auction_state.clear()
	team_arena_data.clear()
	save_load_error = ""
	events.clear()
	chat.clear()
	rare_drops.clear()
	last_action.clear()
	last_battle.clear()
	farm_enabled = false
	time_min = 0.0
	clock_origin_min = 0.0
	time_scale = 1
	offline_summary.clear()
	player_resting = false
	_carry = 0.0
	changed.emit()
