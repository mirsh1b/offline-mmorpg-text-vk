extends SceneTree
# Earned cosmetics are visual-only and persistent; actual Game/World events
# unlock them. This test never uses real payments.
const Economy = preload("res://scripts/economy.gd")
const Combat = preload("res://scripts/combat.gd")
const GameScript = preload("res://scripts/game.gd")
const Seasons = preload("res://scripts/world_seasons.gd")
var failures: int = 0

func check(condition: bool,label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ",label)

func _row(p: Dictionary,id: String) -> Dictionary:
	for row in Economy.cosmetics_catalog(p):
		if row["id"]==id:return row
	return {}

func _loot(game,p: Dictionary,slot: String,rarity: int,level: int,family: String="") -> Dictionary:
	var weights: Array=[0,0,0,0,0,0]
	weights[rarity]=100
	return Economy.grant_rewards(p,0,0,{"chance":1.0,"tier":level,"weights":weights,"slot":slot,
		"set_family":family,"set_chance":1.0 if not family.is_empty() else 0.0,"source":"QA actual loot"},game.rng)["items"][0]

func _initialize() -> void:
	var game = GameScript.new()
	game.save_path = "user://cosmetics_qa_%d.save" % OS.get_process_id()
	game.save_enabled = false
	check(game.create_character("QA Cosmetic",0,"mage","Visual rewards QA","f2p",969302)["ok"],"actual server")
	var p: Dictionary = game.player
	var unlocked: int = 0
	var ids: Dictionary = {}
	for row in game.cosmetics_catalog():
		check(not ids.has(row["id"]) and not str(row["requirement"]).is_empty(),"unique cosmetic ID with real requirement")
		ids[row["id"]]=true
		if row["unlocked"]:unlocked+=1
	check(unlocked==4,"fresh F2P starts only default appearance in all four slots")
	var start_stats := Combat.stats(p)
	var start_power: int = Combat.power(p)
	var snapshot: Dictionary = p.duplicate(true)
	check(not game.equip_cosmetic("wing","wing_vip10")["ok"] and not game.equip_cosmetic("aura","wing_none")["ok"] and not game.equip_cosmetic("wing","invented_wings")["ok"],"locked, wrong slot, unknown IDs rejected")
	check(p==snapshot,"invalid cosmetic selection atomic")
	# Raw VIP flag or cached unlocked flags do not create a donor appearance.
	p["vip"]=10
	p["cosmetic_equipped"]["wing"]="wing_vip10"
	p["cosmetic_unlocks"]["wing_vip10"]=true
	check(Economy.cosmetic_visuals(p)["wing"]["style"]=="none","forged VIP/unlock flag never renders wing")
	check(not game.equip_cosmetic("wing","wing_vip10")["ok"],"forged VIP cannot equip")
	p["vip"]=0
	Economy.cosmetics_catalog(p)
	check(p["cosmetic_equipped"]["wing"]=="wing_none","invalid persisted appearance sanitized")
	check(Combat.stats(p)==start_stats and Combat.power(p)==start_power,"cosmetics do not modify actual stats or power")
	check(not Economy.auto_cosmetics(p)["ok"],"human's appearance is never auto-overwritten")
	# NPC donor gets real VIP through exactly the same finite virtual wallet.
	var donor: Dictionary=game.npcs[0]
	donor["budget"]=300000
	donor["budget_mode"]="whale"
	var donor_stats:=Combat.stats(donor)
	check(Economy.buy_crystals(donor,"whale",5)["ok"] and donor["vip"]==8 and donor["donated"]==49995,"real virtual purchase")
	check(Economy.auto_cosmetics(donor)["ok"],"NPC automatically equips actually earned visuals")
	var visuals:=Economy.cosmetic_visuals(donor)
	check(visuals["wing"]["id"]=="wing_vip8" and visuals["aura"]["id"]=="aura_vip8" and visuals["weapon_skin"]["id"]=="weapon_vip6" and visuals["frame"]["id"]=="frame_vip8","VIP8 donor actual differentiated appearance")
	check(Combat.stats(donor)==donor_stats,"VIP cosmetics never grant hidden attack/health")
	# Durable legitimate collection unlock, not just a forged claim flag.
	p["collection_claimed"]["vanguard_collection"]=true
	check(not _row(p,"aura_set")["unlocked"],"a forged claim flag without discoveries does not unlock cosmetic")
	p["collection_claimed"].erase("vanguard_collection")
	p["level"]=30
	for slot in Economy.SLOTS:
		_loot(game,p,slot,2,30,"vanguard")
	check(game.claim_collection("vanguard_collection")["ok"] and _row(p,"aura_set")["unlocked"],"actual seven-slot collection earns aura")
	var pre_aura:=Combat.stats(p)
	check(game.equip_cosmetic("aura","aura_set")["ok"] and Economy.cosmetic_visuals(p)["aura"]["style"]=="arcane","equip earned F2P collection aura")
	check(Combat.stats(p)==pre_aura,"earned aura remains pure visual")
	# Actual heroic finale using a strong late-game test fixture. Prior stages
	# are fixture progress; the final achievement must follow a real victory.
	p["level"]=100
	p["progress"]={}
	for dungeon in range(5):
		p["progress"][str(dungeon)]=4
		p["progress"]["elite_%d"%dungeon]=4
		p["progress"]["heroic_%d"%dungeon]=4 if dungeon<4 else 3
	check(not _row(p,"wing_heroic")["unlocked"] and _row(p,"wing_elite")["unlocked"],"partial heroic campaign not enough, real elite progress unlocks")
	for slot in Economy.SLOTS:
		_loot(game,p,slot,5,100,"arcanum")
	Economy.quick_equip(p)
	p["gold"]=100000000
	for item in p["equipment"].values():
		var attempts: int = 0
		while int(item["upgrade"])<5 and attempts<100:
			attempts+=1
			if not Economy.upgrade(p,str(item["id"]),game.rng)["ok"]:break
		check(int(item["upgrade"])==5,"actual fixture reached +5 through paid risk attempts")
	p["energy"]=100.0
	p["energy_time"]=game.time_min
	var victory: Dictionary=game.player_dungeon(4,4,false,"heroic")
	check(victory.get("ok",false) and int(victory.get("winner",1))==0,"actual heroic final boss victory")
	check(int(p["progress"].get("heroic_4",0))==4 and _row(p,"wing_heroic")["unlocked"],"actual final heroic clear unlocks top cosmetic")
	var hero_stats:=Combat.stats(p)
	check(game.equip_cosmetic("wing","wing_heroic")["ok"] and game.equip_cosmetic("weapon_skin","weapon_heroic")["ok"] and game.equip_cosmetic("frame","frame_heroic")["ok"],"real F2P heroic appearance equip")
	check(Economy.cosmetic_visuals(p)["wing"]["prestige"]>visuals["wing"]["prestige"] and Combat.stats(p)==hero_stats,"F2P prestige can exceed donor; no hidden stat bonus")
	# Actual victory on the final tower floor also qualifies independent prestige.
	p["tower"]=99
	check(not _row(p,"wing_tower")["unlocked"],"tower99 cannot equip floor100 appearance")
	p["energy"]=100.0
	p["energy_time"]=game.time_min
	var tower: Dictionary=game.player_tower(100,false)
	check(tower.get("ok",false) and int(tower.get("winner",1))==0 and p["tower"]==100,"actual floor100 combat victory")
	check(_row(p,"wing_tower")["unlocked"] and game.equip_cosmetic("wing","wing_tower")["ok"],"actual floor100 achievement unlocks celestial wings")
	# Receipt validation for real guild winner hook; duplicates cannot inflate.
	var raid_qa: Dictionary=game.npcs[1]
	for i in range(9):
		check(Economy.record_raid_achievement(raid_qa,0,"qa_raid_%d"%i),"unique actual raid receipt fixture")
	check(not Economy.record_raid_achievement(raid_qa,2,"qa_raid_0") and not Economy.record_raid_achievement(raid_qa,2),"duplicate/empty raid receipt rejected")
	check(not _row(raid_qa,"wing_raid")["unlocked"],"9 wins and no advanced raid not enough")
	check(Economy.record_raid_achievement(raid_qa,2,"qa_raid_9") and _row(raid_qa,"wing_raid")["unlocked"],"10 unique wins incl actual advanced tier unlock")
	# Finalize a season using 20 genuine arena victories, not a forged rank.
	for i in range(20):
		p["energy"]=100.0
		p["energy_time"]=game.time_min
		game.time_min += 5.0
		var b: Dictionary=game.npcs[i+10]
		var battle: Dictionary=game.do_arena(p,b,false)
		check(battle.get("ok",false) and int(battle.get("winner",1))==0,"actual arena win for season")
	check(not _row(p,"wing_season")["unlocked"],"current rank alone cannot unlock finalized season wing")
	var boundary: float=float(game.season_state["end"])
	check(Seasons.roll_to(game,boundary),"actual finalized standings")
	var last_season: Dictionary=p["season_history"][-1]
	check(int(last_season["rank"])<=10 and int(last_season["wins"])>=20 and _row(p,"wing_season")["unlocked"],"completed actual season top10 grants prestige wings")
	check(game.equip_cosmetic("wing","wing_season")["ok"],"equip finalized season winner cosmetic")
	# Durable proof survives the intentionally capped public season history.
	p["season_history"].clear()
	check(_row(p,"wing_season")["unlocked"],"durable finalized proof independent of bounded visible history")
	var invalid_season: Dictionary=game.npcs[2]
	check(not Economy.record_season_achievement(invalid_season,900,1,0),"rank without actual wins not qualified")
	check(not Economy.record_season_achievement(invalid_season,900,1,100),"same finalized season cannot be rewritten")
	check(not _row(invalid_season,"wing_season")["unlocked"],"unqualified proof yields no cosmetic")
	var older_save_actor: Dictionary=game.npcs[3]
	older_save_actor.erase("cosmetic_achievements")
	older_save_actor["season_history"]=[{"index":3,"rank":5,"wins":24}]
	check(_row(older_save_actor,"wing_season")["unlocked"],"older actual finalized season can migrate")
	older_save_actor["season_history"].clear()
	check(_row(older_save_actor,"wing_season")["unlocked"],"migrated proof survives old history trim")
	# FileAccess state and actual detailed combat visual receipt preserve
	# selected styles without changing stats.
	var chosen: Dictionary=p["cosmetic_equipped"].duplicate(true)
	var proof: Dictionary=p["cosmetic_achievements"].duplicate(true)
	var expected_stats: Dictionary=Combat.stats(p)
	game.save_enabled=true
	check(game.save_game() and game.load_game(false),"actual cosmetic FileAccess persistence")
	p=game.player
	check(p["cosmetic_equipped"]==chosen and p["cosmetic_achievements"]==proof,"equipped selections and earned proofs restored exactly")
	check(Combat.stats(p)==expected_stats and Economy.cosmetic_visuals(p)["wing"]["id"]=="wing_season","visual selection survives load without power")
	var detail:=Combat.fight(p,game.npcs[40],game.rng,true)
	check(detail.get("a",{}).get("cosmetic_visuals",{}).get("wing",{}).get("id","")=="wing_season","actual validated visual copied into combat summary")
	print("COSMETIC QA catalog=",ids.size()," actual season rank=",last_season["rank"]," wins=",last_season["wins"]," chosen=",chosen," F2P donated=",p["donated"])
	game.reset_game()
	game.free()
	print("COSMETICS ", "PASS" if failures==0 else "FAIL", " failures=",failures)
	quit(failures)
