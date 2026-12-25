extends SceneTree
const Combat = preload("res://scripts/combat.gd")
const Economy = preload("res://scripts/economy.gd")
const CLASSES = ["warrior", "assassin", "mage"]

func _actor(cls: String, level: int, random: RandomNumberGenerator, weights: Array) -> Dictionary:
	var p: Dictionary = {"id":"bench", "nick":cls, "class_id":cls, "level":level, "equipment":{}}
	for slot in Economy.SLOTS:
		p["equipment"][slot] = Economy.generate_item(level, weights, random, "bench", slot, cls)
	return p

func _init() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 987654
	var n: int = 120
	for d in Combat.dungeons():
		var stages: Array = d["stages"]
		for i in range(stages.size()):
			var stage: Dictionary = stages[i]
			var level: int = int(stage["min_level"])
			var results: Array = []
			for cls in CLASSES:
				var count: int = 0
				for j in range(n):
					var p: Dictionary = _actor(cls, level, rng, [45, 40, 15, 0, 0, 0])
					if Combat.fight(p, Combat.enemy(d["id"], i + 1), rng, false)["winner"] == 0:
						count += 1
				results.append("%s=%d%%" % [cls, roundi(float(count)*100.0/n)])
			print("D", d["id"], " S", i+1, " minLV", level, " actual enemyLV", stage["level"], " ", " ".join(results))
	quit()
