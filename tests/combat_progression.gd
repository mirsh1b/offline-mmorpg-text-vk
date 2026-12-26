extends SceneTree
const Combat = preload("res://scripts/combat.gd")
const Economy = preload("res://scripts/economy.gd")
const CLASSES = ["warrior", "assassin", "mage"]
var failures: int = 0

func _new(cls: String, rng: RandomNumberGenerator) -> Dictionary:
	return Economy.init_player({"id":"hero", "nick":cls, "class_id":cls}, "f2p", rng)

func _test_progression(cls: String, seed_value: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var p: Dictionary = _new(cls, rng)
	var dungeons: Array = Combat.dungeons()
	var progress: Array = [0,0,0,0,0]
	var fights: int = 0
	var losses: int = 0
	var boss_attempts: Array = [0,0,0,0,0]
	for step in range(160):
		var now: float = float(step) * 7.0
		if Economy.daily_available(p, now): Economy.claim_daily(p, now)
		for pack_id in ["free","normal","elite","legendary"]:
			if Economy.available_pack_count(p, pack_id, now) > 0:
				Economy.open_pack(p, pack_id, -1, now, rng)
		Economy.quick_equip(p)
		var d: int = 0
		var stage: int = 1
		# Sequential clear, repeat mastered encounters when locked or recovering.
		for i in range(dungeons.size()):
			if progress[i] < dungeons[i]["stages"].size():
				d = i
				stage = progress[i] + 1
				break
		var min_level: int = int(dungeons[d]["stages"][stage-1]["min_level"])
		if p["level"] < min_level or (step > 1 and step % 4 == 3):
			if progress[d] > 0:
				stage = progress[d]
			elif d > 0:
				d -= 1
				stage = progress[d]
			else:
				stage = 1
		var enemy: Dictionary = Combat.enemy(d,stage)
		var is_boss: bool = bool(enemy.get("boss", false))
		var already: bool = progress[d] >= stage
		if is_boss and not already:
			boss_attempts[d] += 1
		fights += 1
		var result: Dictionary = Combat.fight(p, enemy, rng, false)
		if result["won"]:
			if is_boss and not already:
				var gear_rarities: Array = []
				for item in p["equipment"].values():
					gear_rarities.append(item["rarity"])
				print(cls, " seed ", seed_value, " boss ",d," clear fights ",fights," level ",p["level"]," attempts ",boss_attempts[d], " power ratio ",snappedf(float(Combat.power(p))/Combat.power(enemy),0.01), " gear ",gear_rarities)
			progress[d] = maxi(stage, progress[d])
			var reward: Dictionary = Combat.stage_info(d,stage)
			Economy.grant_rewards(p,reward["gold"],reward["xp"],reward,rng)
		else:
			losses += 1
		Economy.quick_equip(p)
		for rarity in [0,1,2]: Economy.sell_rarity(p, rarity)
		if step % 4 == 0 and p["gold"] >= 350:
			Economy.purchase_pack(p,"normal",2)
			Economy.open_pack(p,"normal",2,now,rng)
			Economy.quick_equip(p)
		elif step % 5 == 0:
			var slot: String = ""
			var score: float = INF
			for i in p["equipment"]:
				var gear: Dictionary = p["equipment"][i]
				var cost: int = Economy.upgrade_cost(gear)
				var item_score: float = Economy.item_score(gear,cls)
				if cost > 0 and cost < p["gold"]/2 and item_score < score:
					slot = i
					score = item_score
			if not slot.is_empty(): Economy.upgrade(p,p["equipment"][slot]["id"],rng)
		if progress.back() == 4:
			break
	print("Progress ", cls," seed ",seed_value,": ",progress," level=",p["level"]," losses=",losses,"/",fights)
	if progress.back() < 4:
		failures += 1
		push_error("Not all encounters cleared by 160 benchmark fights.")
	if int(p["donated"]) != 0 or int(p["vip"]) != 0:
		failures += 1
		push_error("F2P test paid virtual budget unexpectedly.")
func _init() -> void:
	for cls in CLASSES:
		for seed_value in [2171,4113]:
			_test_progression(cls,seed_value)
	quit(0 if failures == 0 else 1)
