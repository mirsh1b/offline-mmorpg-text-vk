extends SceneTree
# Real set drops, actual combat stats, bundle selection, collection provenance,
# one-time claims, auction/guild acquisition and FileAccess persistence.
const Economy = preload("res://scripts/economy.gd")
const Combat = preload("res://scripts/combat.gd")
const Auction = preload("res://scripts/auction.gd")
const GameScript = preload("res://scripts/game.gd")
var failures: int = 0

func check(condition: bool,label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ",label)

func _row(p: Dictionary,id: String) -> Dictionary:
	for row in Economy.collection_catalog(p):
		if row["id"] == id:return row
	return {}

func _set_row(p: Dictionary,id: String) -> Dictionary:
	for row in Economy.set_status(p):
		if row["id"] == id:return row
	return {}

func _drop(p: Dictionary,rng: RandomNumberGenerator,slot: String,family: String,rarity: int = 2,level: int = 30) -> Dictionary:
	var weights: Array = [0,0,0,0,0,0]
	weights[rarity] = 100
	return Economy.grant_rewards(p,0,0,{"chance":1.0,"tier":level,"weights":weights,"slot":slot,"source":"Элита QA","set_family":family,"set_chance":1.0},rng)["items"][0]

func _test_rolls_and_real_stats(rng: RandomNumberGenerator) -> void:
	var count: int = 0
	var families: Dictionary = {}
	for i in range(5000):
		var item := Economy.generate_item(30,[0,0,100,0,0,0],rng,"Элита","ring","","elite_forest",0.1)
		check(item["rarity"] == 2,"set chance never changes rarity")
		if not str(item["set_id"]).is_empty():
			count += 1
			families[item["set_id"]] = int(families.get(item["set_id"],0))+1
			check(item["set_name"] != "" and item["set_family"] == "elite_forest","set drop descriptive metadata")
	check(count>=425 and count<=575 and families.size()==5 and families.has("vanguard") and families.has("shadow") and families.has("arcanum") and families.has("berserker") and families.has("archer"),"advertised 10% conditional set roll and all 5 real families")
	for i in range(100):
		var common := Economy.generate_item(30,[100,0,0,0,0,0],rng,"Элита","ring","","vanguard",1.0)
		var normal := Economy.generate_item(30,[0,0,100,0,0,0],rng,"Обычный данж")
		check(common["set_id"] == "" and normal["set_id"] == "","common and normal gear cannot silently roll sets")
	print("SET ODDS ",count,"/5000 families=",families)
	var actor := Economy.init_player({"id":"set_qa","nick":"Комплект","class_id":"warrior","level":30},"f2p",rng)
	var pieces: Array = []
	for slot in Economy.SLOTS:
		pieces.append(_drop(actor,rng,slot,"vanguard"))
	check(Economy.set_bonuses(actor).is_empty(),"inventory set items do not give phantom bonuses")
	check(_row(actor,"vanguard_collection")["progress"] == 7,"actual acquisition records all distinct slots")
	var last_hp_bonus: float = 0.0
	for i in range(6):
		check(Economy.equip(actor,str(pieces[i]["id"]))["ok"],"equip real set piece")
		var status := _set_row(actor,"vanguard")
		check(status["count"] == i+1,"active set piece count")
		if i+1 == 2 or i+1 == 4 or i+1 == 6:
			check(status["active_tiers"].has(i+1),"actual tier activated")
			var backup: Dictionary = actor.duplicate(true)
			for item in backup["equipment"].values():
				item["set_id"] = ""
			var with_set := Combat.stats(actor)
			var without_set := Combat.stats(backup)
			var bonus := Economy.set_bonuses(actor)
			check(absf(float(with_set["hp"])-float(without_set["hp"])-float(bonus.get("hp",0.0))) <= 1.0,"combat health includes actual set bonus")
			check(is_equal_approx(float(with_set["def"])-float(without_set["def"]),float(bonus.get("def",0.0))),"combat defense includes actual set bonus")
			check(Combat.power(actor)>Combat.power(backup),"actual combat power reflects set bonuses")
			check(float(bonus.get("hp",0.0))>=last_hp_bonus,"higher set tier does not reduce hp")
			last_hp_bonus=float(bonus.get("hp",0.0))
	var six := Economy.set_bonuses(actor)
	check(Economy.unequip(actor,str(pieces[5]["slot"]))["ok"],"unequip actual piece")
	check(not _set_row(actor,"vanguard")["active_tiers"].has(6) and Economy.set_bonuses(actor) != six,"removing piece removes real bonus")
	# Fixture where two pieces are each slightly weaker alone but stronger
	# together. Quick-equip must recognize the real 2-piece synergy.
	var bundle := Economy.init_player({"id":"bundle","nick":"QA","class_id":"warrior"},"f2p",rng)
	for slot in ["helmet","chest"]:
		var weak := _drop(bundle,rng,slot,"vanguard",2,1)
		weak["stats"] = bundle["equipment"][slot]["stats"].duplicate(true)
		weak["stats"]["hp"] = maxf(0.0,float(weak["stats"].get("hp",1.0))-1.0)
		check(Economy.compare_items(bundle,weak)["score_delta"]<0.0,"single weaker set piece is not better in isolation")
	check(Economy.quick_equip(bundle)["count"]>=2 and _set_row(bundle,"vanguard")["count"]>=2,"quick-equip selects real beneficial set bundle")
	check(Economy.set_bonuses(bundle).get("hp",0.0)>0.0,"selected bundle actually grants combat stats")

func _collection_persistence() -> void:
	var game = GameScript.new()
	game.save_path = "user://endgame_economy_%d.save" % OS.get_process_id()
	game.save_enabled = false
	check(game.create_character("QA Collection",0,"warrior","Endgame QA","f2p",612284)["ok"],"actual server for collection")
	var p: Dictionary = game.player
	p["level"] = 40
	p["gold"] = 20000
	var npc: Dictionary = game.npcs[0]
	npc["gold"] = 20000
	npc["level"] = 40
	for slot in Economy.SLOTS:
		var item := _drop(p,game.rng,slot,"arcanum",2,30)
		if slot=="weapon":
			check(Economy.sell(p,str(item["id"]))["ok"],"sale of actually discovered set item")
	check(_row(p,"arcanum_collection")["can_claim"],"historical collection retains legitimately sold discovery")
	var gold_before: int = int(p["gold"])
	var crystals_before: int = int(p["crystals"])
	var key_before: int = int(p["keys"]["elite"])
	var first: Dictionary = game.claim_collection("arcanum_collection")
	check(first["ok"] and int(p["gold"])==gold_before+1000 and int(p["crystals"])==crystals_before+120 and int(p["keys"]["elite"])==key_before+1,"claim exact recorded collection reward")
	check(str(p["active_title"])=="Мастер арканума" and p["titles"].has("Мастер арканума"),"actual title awarded")
	var after_first: Dictionary = p.duplicate(true)
	check(not game.claim_collection("arcanum_collection")["ok"] and p==after_first,"collection cannot claim twice")
	# Real auction and actual guild-bank transfer each discover a new slot.
	var sell_item := _drop(npc,game.rng,"ring","shadow",2,30)
	var listed := Auction.list_item(game,npc,str(sell_item["id"]),100,200,60)
	check(listed["ok"] and game.auction_buy(str(listed["id"]))["ok"],"actual auction acquisition")
	check(_row(p,"shadow_collection")["progress"]==1,"auction item records legitimate discovery")
	var guild_bank: Dictionary = {"id":"guild_endgame_qa","inventory":[],"item_seq":0,"reward_receipts":{}}
	var guild_item := Economy.generate_item(30,[0,0,100,0,0,0],game.rng,"Рейд","amulet","","shadow",1.0)
	check(Economy.assign_reward_item(guild_bank,guild_item,"raid:qa:0")["ok"],"shared guild reward item assigned")
	check(Economy.transfer_owned_item(guild_bank,p,str(guild_item["id"]))["ok"],"actual guild-bank item custody transfer")
	check(_row(p,"shadow_collection")["progress"]==2,"guild item records new legitimate discovery")
	check(not game.claim_collection("shadow_collection")["ok"],"incomplete collection cannot claim")
	# Collect all five named boss artifacts through real 1% conditional rolls.
	var attempts: int = 0
	for unique_name in Economy.UNIQUE_BOSS_ITEMS:
		var found: bool = false
		for i in range(1400):
			attempts += 1
			var reward := Economy.grant_rewards(p,0,0,{"chance":1.0,"tier":30,"weights":[0,0,100,0,0,0],"source":"Boss QA","unique_item":unique_name},game.rng)
			var item: Dictionary = reward["items"][0]
			if bool(item.get("unique",false)):
				found = true
				check(item["name"]==unique_name,"named drop truly generated")
				break
		check(found,"actual rare boss artifact found")
	check(_row(p,"boss_relics")["progress"]==5 and _row(p,"boss_relics")["can_claim"],"all five actual rare discoveries recorded")
	# Saturated reward claim is atomic and remains claimable.
	p["gold"] = Economy.MAX_BALANCE
	var full: Dictionary = p.duplicate(true)
	check(not game.claim_collection("boss_relics")["ok"] and p==full and _row(p,"boss_relics")["can_claim"],"wallet-full claim atomic without consuming entitlement")
	p["gold"] = 20000
	check(game.claim_collection("boss_relics")["ok"] and p["titles"].has("Хранитель реликвий"),"named collection reward and title")
	# Tower receipts are separate from regular repeated floor battle rewards.
	p["tower"] = 9
	var tower_before: Dictionary = p.duplicate(true)
	check(not Economy.award_tower_milestone(p,10)["ok"] and p==tower_before,"unreached tower milestone rejected")
	p["energy"] = 100.0
	p["energy_time"] = game.time_min
	var tower_result: Dictionary = game.player_tower(10,false)
	check(tower_result.get("ok",false) and int(tower_result.get("winner",1))==0 and p["tower"]==10,"actual tower boss first clear")
	check(tower_result.get("reward",{}).get("milestone",{}).get("ok",false) and bool(p["tower_milestones"].get("10",false)),"actual Game first-clear victory auto-awards floor10 receipt")
	var repeated_tower: Dictionary = game.player_tower(10,false)
	check(repeated_tower.get("ok",false) and not repeated_tower.get("reward",{}).has("milestone"),"real repeat floor battle cannot repeat milestone")
	var milestone_before: Dictionary = p.duplicate(true)
	check(not Economy.award_tower_milestone(p,10)["ok"] and p==milestone_before,"tower reward cannot repeat")
	p["tower"] = 100 # late-game proof fixture, not progression shortcut in play.
	var mythic_keys: int = int(p["keys"]["mythic"])
	var items_before: int = int(p["total_items"])
	var last_milestone: Dictionary = game.claim_tower_milestone(100)
	check(last_milestone["ok"] and int(p["keys"]["mythic"])==mythic_keys+1 and int(p["total_items"])==items_before,"floor100 prize is mythic KEY not fabricated mythic item")
	check(p["titles"].has("Покоритель башни"),"floor100 title")
	game.save_enabled = true
	var before: Dictionary = p.duplicate(true)
	check(game.save_game() and game.load_game(false),"FileAccess save/reload actual discoveries & claims")
	check(game.player==before,"collection history and titles exact across save")
	check(not game.claim_collection("boss_relics")["ok"] and not game.claim_collection("arcanum_collection")["ok"],"no duplicated rewards after load")
	check(not Economy.award_tower_milestone(game.player,100)["ok"],"no duplicated tower milestone after load")
	print("COLLECTION QA actual boss rolls=",attempts," claimed=",game.player["collection_claimed"]," shadow_progress=",_row(game.player,"shadow_collection")["progress"])
	game.reset_game()
	game.free()

func _initialize() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed=739101
	_test_rolls_and_real_stats(rng)
	_collection_persistence()
	print("ENDGAME ECONOMY ", "PASS" if failures==0 else "FAIL", " failures=",failures)
	quit(failures)
