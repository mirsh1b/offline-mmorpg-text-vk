extends SceneTree

const Combat = preload("res://scripts/combat.gd")
const CLASSES = ["warrior", "assassin", "mage"]
var errors: int = 0

func _init() -> void:
	var begin: int = Time.get_ticks_msec()
	_test_stats()
	_test_replay()
	_test_catalog()
	_test_packs()
	_test_balance()
	_test_performance()
	print("COMBAT VALIDATION: %d errors, elapsed=%d ms" % [errors, Time.get_ticks_msec() - begin])
	quit(0 if errors == 0 else 1)

func _check(condition: bool, message: String) -> void:
	if not condition:
		errors += 1
		push_error(message)

func _actor(cls: String, level: int, geared: bool = false) -> Dictionary:
	var actor: Dictionary = {
		"id": "hero_" + cls, "nick": cls, "class_id": cls, "level": level, "equipment": {},
	}
	if geared:
		var baseline: Dictionary = Combat.base_stats(cls, level)
		actor["equipment"]["weapon"] = {"stats": {"atk": float(baseline["atk"]) * 0.20, "matk": float(baseline["matk"]) * 0.20, "crit": 0.025, "lifesteal": 0.015}}
		actor["equipment"]["chest"] = {"stats": {"hp": float(baseline["hp"]) * 0.20, "def": float(baseline["def"]) * 0.20}}
		actor["equipment"]["boots"] = {"stats": {"speed": float(baseline["speed"]) * 0.06, "dodge": 0.022}}
	return actor

func _test_stats() -> void:
	for cls in CLASSES:
		var a: Dictionary = _actor(cls, 1)
		var stronger: Dictionary = _actor(cls, 10)
		var equipped: Dictionary = _actor(cls, 1, true)
		var st: Dictionary = Combat.stats(a)
		var st2: Dictionary = Combat.stats(equipped)
		_check(st2["hp"] > st["hp"], "gear hp should improve")
		_check(st2["atk"] > st["atk"], "gear attack should improve")
		_check(Combat.power(equipped) > Combat.power(a), "gear power should improve")
		_check(Combat.power(stronger) > Combat.power(a), "level power should improve")
		_check(Combat.skills(cls).size() == 3, "three skills")
	print("PASS stats & classes")

func _test_replay() -> void:
	var rng1: RandomNumberGenerator = RandomNumberGenerator.new()
	var rng2: RandomNumberGenerator = RandomNumberGenerator.new()
	var rng3: RandomNumberGenerator = RandomNumberGenerator.new()
	var kinds: Dictionary = {}
	for cls in CLASSES:
		for enemy_cls in CLASSES:
			for seed_number in range(25):
				var a: Dictionary = _actor(cls, 17, true)
				var b: Dictionary = _actor(enemy_cls, 17, true)
				var a_before: Dictionary = a.duplicate(true)
				var b_before: Dictionary = b.duplicate(true)
				rng1.seed = seed_number
				rng2.seed = seed_number
				rng3.seed = seed_number
				var detailed: Dictionary = Combat.fight(a, b, rng1, true)
				var repeat: Dictionary = Combat.fight(a, b, rng2, true)
				var silent: Dictionary = Combat.fight(a, b, rng3, false)
				_check(a == a_before and b == b_before, "actor inputs mutated")
				_check(detailed == repeat, "seeded detailed replay differs")
				_check(silent["events"].is_empty(), "silent replay contains events")
				_check(rng1.state == rng3.state, "logging consumed RNG")
				for k in ["winner", "rounds", "a_hp", "b_hp", "a_damage", "b_damage"]:
					_check(detailed[k] == silent[k], "silent and detailed differ on " + k)
				_check(detailed["winner"] == 0 or detailed["winner"] == 1, "invalid winner")
				_check(detailed["rounds"] <= Combat.MAX_ACTIONS, "action cap exceeded")
				_check(not detailed["events"].is_empty(), "detailed replay missing events")
				if not detailed["events"].is_empty():
					var last: Dictionary = detailed["events"].back()
					_check(last["a_hp"] == detailed["a_hp"] and last["b_hp"] == detailed["b_hp"], "last log HP differs from final result")
				for event in detailed["events"]:
					kinds[event["kind"]] = true
					_check(int(event["a_hp"]) >= 0 and int(event["a_hp"]) <= int(detailed["a_max_hp"]), "a hp outside range")
					_check(int(event["b_hp"]) >= 0 and int(event["b_hp"]) <= int(detailed["b_max_hp"]), "b hp outside range")
					_check(int(event["actor"]) in [0,1] and int(event["target"]) in [0,1], "invalid actor/target")
	for kind in ["attack", "miss", "heal", "status", "shield", "dot", "reflect", "stun"]:
		_check(kinds.has(kind), "missing event kind: " + kind)
	print("PASS replay/no mutation/all events: ", kinds.keys())

func _test_catalog() -> void:
	var ds: Array = Combat.dungeons()
	_check(ds.size() == 5, "dungeon count")
	for d in ds:
		var stages: Array = d["stages"]
		_check(stages.size() >= 3, "dungeon stages")
		_check(bool(stages.back().get("boss", false)), "dungeon boss missing")
		for i in range(stages.size()):
			var st: Dictionary = Combat.stage_info(d["id"], i + 1)
			var enemy: Dictionary = Combat.enemy(d["id"], i + 1)
			var sum: float = 0.0
			for weight in st["loot_weights"]:
				sum += float(weight)
			_check(absf(sum - 100.0) < 0.001, "loot weights %s stage %d sum=%f" % [d["name"], i+1, sum])
			_check(Combat.stats(enemy)["hp"] > 0, "enemy stats")
	_check(Combat.enemy(-1, 1).is_empty(), "invalid dungeon")
	_check(Combat.enemy(0, 0).is_empty(), "0-based stage should be invalid")
	_check(Combat.power(Combat.tower_enemy(10)) > Combat.power(Combat.tower_enemy(1)), "tower progression")
	_check(Combat.power(Combat.world_boss(12)) > Combat.power(_actor("warrior", 12)), "world boss weaker than normal")
	print("PASS catalog")

func _test_packs() -> void:
	var rng := RandomNumberGenerator.new()
	for seed_value in range(60):
		rng.seed = seed_value
		var foe: Dictionary = Combat.enemy(4, 1)
		foe["base_stats"]["lifesteal"] = 0.30
		var result: Dictionary = Combat.fight(_actor("mage", 23, true), foe, rng)
		var prev_alive: int = int(foe["group_size"])
		for event in result["events"]:
			_check(int(event["b_alive"]) <= prev_alive, "dead pack member resurrected")
			prev_alive = int(event["b_alive"])
	print("PASS pack membership monotonic")
	
func _test_balance() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 734122
	var count: int = 250
	for cls in CLASSES:
		var row: Array = []
		for enemy_cls in CLASSES:
			var victories: int = 0
			for i in range(count):
				if Combat.fight(_actor(cls, 10, true), _actor(enemy_cls, 10, true), rng, false)["winner"] == 0:
					victories += 1
			row.append("%s:%d%%" % [enemy_cls, roundi(float(victories) * 100.0 / count)])
		print("PvP ", cls, " ", " ".join(row))
		# First stage should be reliable with an un-equipped new hero.
		var first_wins: int = 0
		for i in range(count):
			if Combat.fight(_actor(cls, 1), Combat.enemy(0, 1), rng, false)["winner"] == 0:
				first_wins += 1
		_check(float(first_wins) / count > 0.85, "new player suffers too many first-stage losses %s" % cls)
		print("New ", cls, " forest stage 1: ", roundi(float(first_wins) * 100.0 / count), "%")
		for d in Combat.dungeons():
			var win_count: int = 0
			var st: Dictionary = d["stages"].back()
			for i in range(count):
				if Combat.fight(_actor(cls, int(st["level"]), true), Combat.enemy(d["id"], d["stages"].size()), rng, false)["winner"] == 0:
					win_count += 1
			print("Boss ", d["id"], " ", cls, " level ", st["level"], " partial synthetic gear: ", roundi(float(win_count)*100.0/count), "%")

func _test_performance() -> void:
	var rng: RandomNumberGenerator = RandomNumberGenerator.new()
	rng.seed = 546
	var a: Dictionary = _actor("warrior", 10, true)
	var b: Dictionary = _actor("mage", 10, true)
	var begin: int = Time.get_ticks_msec()
	for i in range(2000):
		Combat.fight(a, b, rng, false)
	print("PERF silent 2000 fights: ", Time.get_ticks_msec() - begin, " ms")
