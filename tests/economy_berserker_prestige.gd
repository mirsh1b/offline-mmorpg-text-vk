extends SceneTree
# Real item creation/acquisition/equip/upgrade receipts. The late-game
# levels and cleared-content facts below are intentionally QA fixtures; no
# production path grants extra gold, levels, loot or achievements.
const Economy = preload("res://scripts/economy.gd")
const Combat = preload("res://scripts/combat.gd")
const Auction = preload("res://scripts/auction.gd")
const GameScript = preload("res://scripts/game.gd")

var failures: int = 0
var checks: int = 0
var rng := RandomNumberGenerator.new()
const CLASSES: Array[String] = ["warrior","assassin","mage","berserker","archer"]
const NAMES: Array[String] = ["Базовый","Усиленный","Элитный","Трофейный","Реликтовый","Легендарный","Астральный"]

func check(ok: bool, msg: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",msg)

func _actor(id: String, cls: String, level: int = 1) -> Dictionary:
	var a: Dictionary = Economy.init_player({"id":id,"class_id":cls,"nick":id},"f2p",rng)
	a["level"] = level
	a["gold"] = 50000000 # QA wallet; upgrades still debit their real cost.
	return a

func _piece(a: Dictionary, slot: String, level: int, rarity: int, rank: int = 0) -> Dictionary:
	var weights: Array = [0,0,0,0,0,0]
	weights[rarity] = 100
	var item: Dictionary = Economy.generate_item(level,weights,rng,"QA exact gear fixture",slot,str(a["class_id"]))
	check(Economy.assign_reward_item(a,item)["ok"],"fixture registers genuine item and owner ID")
	check(Economy.equip(a,str(item["id"]))["ok"],"fixture equips actual owner item")
	_pay_to_rank(a,item,rank)
	return item

func _pay_to_rank(a: Dictionary, item: Dictionary, target: int) -> void:
	var tries: int = 0
	while int(item.get("upgrade",0))<target and tries<1000:
		tries+=1
		var cost: int = Economy.upgrade_cost(item)
		var before: int = int(a["gold"])
		var previous: Dictionary = item.duplicate(true)
		var result: Dictionary = Economy.upgrade(a,str(item["id"]),rng)
		check(result["ok"] and int(a["gold"])==before-cost,"fixture uses paid real upgrade")
		if not result["ok"]:break
		if not result["upgraded"]:check(item==previous,"fixture failed enhancement preserves item and achieved rank")
	check(int(item["upgrade"])==target,"fixture attains exact rank through real paid attempts")

func _drop(a: Dictionary, slot: String, level: int, rarity: int, family: String = "") -> Dictionary:
	var weights: Array = [0,0,0,0,0,0]
	weights[rarity] = 100
	var reward: Dictionary = Economy.grant_rewards(a,0,0,{"chance":1.0,"tier":level,"weights":weights,"slot":slot,
		"source":"QA actual loot","set_family":family,"set_chance":1.0},rng)
	return reward["items"][0]

func _owned_ids(a: Dictionary) -> Dictionary:
	var ids: Dictionary = {}
	var held: Array = a["inventory"].duplicate()
	held.append_array(a["equipment"].values())
	for item in held:
		var id: String = str(item["id"])
		check(not id.is_empty() and not ids.has(id),"unique physical owner item id")
		check(str(item.get("owner_id","")) == str(a["id"]),"canonical owner retained")
		ids[id]=true
	return ids

func _weapons_and_drops() -> void:
	for cls in CLASSES:
		var a: Dictionary = _actor("starter_"+cls,cls,30)
		var weapon: Dictionary = a["equipment"]["weapon"]
		check(a["equipment"].size()==7 and not a["equipment"].has("shield"),"canonical seven starter slots "+cls)
		check(weapon["affinity"]==cls and Economy.can_equip_item(a,weapon),"starter weapon affinity "+cls)
		if cls=="berserker":
			check(weapon["weapon_type"]=="two_handed_sword" and str(weapon["name"]).begins_with("Двуручный меч"),"real heavy two-handed sword metadata")
			check(float(weapon["main_stats"]["atk"])>0.0 and not weapon["main_stats"].has("def") and not weapon["main_stats"].has("matk"),"offensive weapon base rather than shield or magic")
		elif cls=="archer":
			check(weapon["weapon_type"]=="bow" and str(weapon["name"]).begins_with("Лук"),"real archer bow metadata")
			check(float(weapon["main_stats"]["atk"])>0.0 and float(weapon["main_stats"]["speed"])>0.0 and float(weapon["main_stats"]["crit"])>0.0 and not weapon["main_stats"].has("matk") and not weapon["main_stats"].has("def"),"physical ranged bow base stats")
		else:
			check(not weapon.has("weapon_type"),"original item schema retained "+cls)
		var a_gold: int = int(a["gold"])
		var bought: Dictionary = Economy.buy_gear(a,"weapon",rng)
		var shop: Dictionary = bought["item"]
		check(bought["ok"] and int(a["gold"])==a_gold-int(bought["cost"]) and Economy.can_equip_item(a,shop),"paid targeted shop weapon usable "+cls)
		check(Economy.gear_visual_tier(a)==0,"bag shop item cannot advance starter visual "+cls)
		var old_gs: int = Economy.gear_score(a)
		var old_power: int = Combat.power(a)
		check(Economy.equip(a,str(shop["id"]))["ok"] and Economy.gear_score(a)>old_gs and Combat.power(a)>old_power,"actual replacement improves GS and combat power "+cls)
		var before_upgrade_gs: int = Economy.gear_score(a)
		var before_upgrade_power: int = Combat.power(a)
		var gold: int = int(a["gold"])
		var price: int = Economy.upgrade_cost(shop)
		check(Economy.upgrade(a,str(shop["id"]),rng)["ok"] and int(a["gold"])==gold-price,"real paid upgrade")
		check(Economy.gear_score(a)>before_upgrade_gs and Combat.power(a)>before_upgrade_power,"weapon upgrade improves GS and combat power")
		# All original cross-affinity behavior remains. A legacy weapon missing
		# newly added metadata is still wearable by any original class.
		var old_weapon: Dictionary = weapon.duplicate(true)
		old_weapon.erase("affinity")
		check(Economy.can_equip_item(a,old_weapon)==(cls not in ["berserker","archer"]),"legacy weapon remains valid only for original classes")
		for affinity in CLASSES:
			var candidate: Dictionary = Economy.generate_item(30,[0,0,0,0,0,100],rng,"QA class matrix","weapon",affinity)
			var allowed: bool = affinity==cls if cls in ["berserker","archer"] else affinity not in ["berserker","archer"]
			check(Economy.can_equip_item(a,candidate)==allowed,"class weapon matrix %s/%s" % [cls,affinity])
			check(Economy.equip_rejection(a,candidate).is_empty()==allowed,"explicit eligibility rationale")
			check(Economy.assign_reward_item(a,candidate)["ok"],"cross-class loot can be actually owned")
			if not allowed:
				var prior: Dictionary = a.duplicate(true)
				var result: Dictionary = Economy.equip(a,str(candidate["id"]))
				check(not result["ok"] and not str(result["error"]).is_empty() and a==prior,"rejected weapon leaves gold/gear/ownership unchanged")
				check(Economy.item_score(candidate,cls)==0.0 and Economy.compare_items(a,candidate)["score_delta"]<=0.0,"unwearable weapon not a market or NPC upgrade")
			else:
				check(Economy.compare_items(a,candidate)["can_equip"],"comparison reports eligible item")
		var before_quick: Dictionary = _owned_ids(a)
		Economy.quick_equip(a)
		check(Economy.can_equip_item(a,a["equipment"]["weapon"]) and a["equipment"]["weapon"]["affinity"] in CLASSES,"quick-equip never selects forbidden exclusive weapon")
		check(_owned_ids(a)==before_quick,"quick-equip conserves every owned object")
		var too_high: Dictionary = Economy.generate_item(31,[0,0,0,0,0,100],rng,"QA level gate","weapon",cls)
		check(not Economy.can_equip_item(a,too_high),"existing level restriction retained")

	# Packs and ordinary dungeon loot still use a global pool, not secretly
	# restricted class rewards or extra compensation for the new class.
	var roller: Dictionary = _actor("roller","berserker",60)
	var affinities: Dictionary = {}
	for i in range(160):
		var item: Dictionary = _drop(roller,"weapon",60,2)
		affinities[item["affinity"]]=true
	check(affinities.size()==5 and affinities.has("archer"),"real loot produces all five weapon affinities")
	check(Economy.purchase_pack(roller,"normal",400)["ok"],"real priced packs")
	var opened: Dictionary = Economy.open_pack(roller,"normal",-1,0.0,rng)
	var pack_affinities: Dictionary = {}
	for item in opened["items"]:
		if item["slot"]=="weapon":
			pack_affinities[item["affinity"]]=true
	check(opened["count"]==400 and pack_affinities.size()==5 and pack_affinities.has("archer") and roller["keys"]["normal"]==0,"real pack loot includes all five affinities")
	print("WEAPONS loot affinities=",affinities.keys()," pack affinities=",pack_affinities.keys())

func _sets_and_market() -> void:
	var a: Dictionary = _actor("set_berserker","berserker",75)
	var set_ids: Array = Economy.set_catalog().map(func(row):return row["id"])
	check(set_ids==["vanguard","shadow","arcanum","berserker","archer"],"original four set IDs preserved and Archer appended")
	var items: Array = []
	for slot in Economy.SLOTS:
		items.append(_drop(a,slot,75,3,"berserker"))
	check(items[0]["affinity"]=="berserker" and items[0]["set_id"]=="berserker","real targeted set roll yields a usable two-handed sword")
	# The additive elite/heroic stage list is resolved once for its actual
	# recipient without any second rarity, set chance or extra item roll.
	var stage: Dictionary = {"chance":1.0,"tier":75,"weights":[0,0,100,0,0,0],"slot":"weapon","source":"QA opt-in stage fixture",
		"set_family":"arcanum","set_families":["arcanum","berserker","archer"],"set_chance":1.0}
	var new_stage: Dictionary = Economy.grant_rewards(a,0,0,stage,rng)["items"][0]
	var mage: Dictionary = _actor("old_set_stage","mage",75)
	var old_stage: Dictionary = Economy.grant_rewards(mage,0,0,stage,rng)["items"][0]
	check(new_stage["set_id"]=="berserker" and new_stage["affinity"]=="berserker" and new_stage["rarity"]==2,"shared stage targets berserker class on direct reward API")
	check(old_stage["set_id"]=="arcanum" and Economy.can_equip_item(mage,old_stage) and old_stage["rarity"]==2,"shared stage retains original class fallback")
	check(Economy.set_bonuses(a).is_empty(),"collected bag items do not confer actual set buffs")
	for i in range(6):
		var item: Dictionary = items[i]
		check(Economy.equip(a,str(item["id"]))["ok"],"real set piece equip")
		var row: Dictionary = Economy.set_status(a)[3]
		check(row["count"]==i+1 and row["active_tiers"].size()==floori(float(i+1)/2.0),"actual 2/4/6-piece bonuses")
	var no_set: Dictionary = a.duplicate(true)
	for item in no_set["equipment"].values():
		item["set_id"]=""
	check(Economy.gear_score(no_set)==Economy.gear_score(a) and Combat.power(a)>Combat.power(no_set),"new set impacts real power, not raw GS")
	check(Economy.claim_collection(a,"berserker_collection")["ok"],"all seven real discoveries can claim new collection")
	var once: Dictionary = a.duplicate(true)
	check(not Economy.claim_collection(a,"berserker_collection")["ok"] and a==once,"collection receipt prevents repeat rewards")
	var set_weapon: Dictionary = items[0]
	check(Economy.unequip(a,"weapon")["ok"],"remove actual set weapon")
	check(Economy.set_status(a)[3]["count"]==5,"unequip removes actual set tier")
	check(Economy.quick_equip(a)["count"]>=1 and Economy.set_status(a)[3]["count"]>=6,"quick equip restores beneficial actual set")
	check(set_weapon["id"]==a["equipment"]["weapon"]["id"],"same owned weapon, not replaced with a fabricated item")

	# The real market allows trading ineligible items, not equipping them.
	var g=GameScript.new()
	g.save_enabled=false
	g.save_path="user://economy_berserker_%d.save"%OS.get_process_id()
	g.player=_actor("player","mage",75)
	var seller: Dictionary = _actor("npc_seller","warrior",75)
	var buyer: Dictionary = _actor("npc_buyer","berserker",75)
	g.npcs.append(seller)
	g.npcs.append(buyer)
	g._rebuild_actor_index()
	var sword: Dictionary = _drop(seller,"weapon",70,4,"berserker")
	var id: String=str(sword["id"])
	var total_before: int=int(g.player["gold"])+int(seller["gold"])+int(buyer["gold"])
	var listing: Dictionary=Auction.list_item(g,seller,id,200,300,180)
	check(listing["ok"] and Economy.find_item(seller,id).is_empty(),"real listing moves actual item into escrow")
	if listing["ok"]:
		check(Auction.buy_now(g,g.player,str(listing["id"]))["ok"],"original class can own/trade a two-handed sword")
		check(str(Economy.find_item(g.player,id)["owner_id"])=="player","market custody updated without changing ID")
		var before: Dictionary = g.player.duplicate(true)
		check(not Economy.equip(g.player,id)["ok"] and g.player==before,"market acquisition does not bypass class restriction")
		g.time_min+=61.0
		var second: Dictionary=Auction.list_item(g,g.player,id,350,400,180)
		check(second["ok"],"incompatible weapon remains sellable")
		if second["ok"]:
			check(Auction.buy_now(g,buyer,str(second["id"]))["ok"],"new class buys real listed two-handed sword")
			check(Economy.find_item(g.player,id).is_empty() and Economy.find_item(seller,id).is_empty() and str(Economy.find_item(buyer,id)["owner_id"])=="npc_buyer","one actual owned item across resales")
			check(Economy.equip(buyer,id)["ok"] and buyer["equipment"]["weapon"]["id"]==id,"same real sword equipped by eligible buyer")
			var total_after: int=int(g.player["gold"])+int(seller["gold"])+int(buyer["gold"])
			check(total_after+int(g.auction_state["fees_collected"])==total_before,"market gold plus fees conserved exactly")
	g.free()

func _elite_proof(a: Dictionary) -> void:
	a["progress"]={}
	for i in range(5):
		a["progress"][str(i)]=4
		a["progress"]["elite_%d"%i]=4

func _check_tier(a: Dictionary, tier: int, msg: String) -> void:
	var before: Dictionary=a.duplicate(true)
	check(Economy.gear_visual_tier(a)==tier,msg+" expected="+str(tier)+" got="+str(Economy.gear_visual_tier(a)))
	check(a==before,"visual tier is pure: "+msg)

func _visual_tiers(cls: String) -> void:
	var a: Dictionary = _actor("visual_"+cls,cls,100)
	a["vip"]=10
	a["donated"]=1000000
	a["power"]=999999999
	a["gear_visual_tier"]=6
	a["rating"]=99999
	a["cosmetic_equipped"]["wing"]="wing_vip10"
	_check_tier(a,0,"old starter and forged visual/VIP flags")
	_piece(a,"weapon",20,2)
	_piece(a,"helmet",20,2)
	_check_tier(a,0,"two developed pieces insufficient")
	_piece(a,"ring",20,2)
	_check_tier(a,1,"original threshold three total/two visible")
	for slot in ["weapon","helmet","chest","gloves"]:
		_piece(a,slot,75,3)
	_check_tier(a,2,"old four epic lvl75 objects still elite not prestige")
	_piece(a,"ring",39,3)
	_check_tier(a,2,"lvl39 epic fifth piece not trophy")
	_piece(a,"ring",40,3)
	_check_tier(a,3,"five epic 40+ pieces, at least three visible")
	for slot in ["weapon","helmet","chest","ring","amulet"]:
		_piece(a,slot,60,4)
	a["tower"]=60
	_check_tier(a,3,"jewelry cannot replace fourth visible relic")
	_piece(a,"gloves",70,3,5)
	_check_tier(a,3,"epic relic alternative requires +6")
	var epic: Dictionary=a["equipment"]["gloves"]
	_pay_to_rank(a,epic,6)
	a["tower"]=59
	_check_tier(a,3,"real tier4 gear but no qualifying clear")
	a["tower"]=60
	_check_tier(a,4,"relic via tower60 and alternate epic +6")
	for slot in ["weapon","helmet","chest","gloves","ring","amulet"]:
		_piece(a,slot,75,4,5)
	a["tower"]=80
	_check_tier(a,4,"tower80 alone not legendary")
	_elite_proof(a)
	a["tower"]=79
	a["progress"]["heroic_0"]=3
	_check_tier(a,4,"elite clear and neither heroic clear nor tower80")
	a["progress"]["heroic_0"]=4
	_check_tier(a,5,"full elite plus one heroic clear")
	a["progress"]["heroic_0"]=0
	a["tower"]=80
	_check_tier(a,5,"full elite plus tower80 alternate")
	for slot in Economy.SLOTS:
		_piece(a,slot,90,4,8)
	_piece(a,"weapon",90,5,8)
	a["tower"]=100
	for i in range(5):
		a["progress"]["heroic_%d"%i]=4
	_check_tier(a,5,"one mythic not enough for astral")
	_piece(a,"amulet",90,5,7)
	_check_tier(a,5,"all seven must have +8")
	var second: Dictionary=a["equipment"]["amulet"]
	_pay_to_rank(a,second,8)
	a["progress"]["heroic_4"]=3
	_check_tier(a,5,"full heroic campaign required even with tower100")
	a["progress"]["heroic_4"]=4
	a["tower"]=99
	_check_tier(a,5,"full heroic alone and transient rating cannot unlock astral")
	a["tower"]=100
	_check_tier(a,6,"all seven real astral gear pieces, two mythic, full heroic and tower100")
	var power: int = Combat.power(a)
	var gs: int = Economy.gear_score(a)
	a["tower"]=99
	_check_tier(a,5,"visual proof gate drops but same actual gear")
	check(Combat.power(a)==power and Economy.gear_score(a)==gs,"visual tier grants no combat stats")
	check(Economy.record_season_achievement(a,10,5,19),"valid finalized top100 fixture")
	_check_tier(a,5,"top10 but fewer than 20 wins")
	check(Economy.record_season_achievement(a,11,10,20),"finalized season receipt fixture")
	_check_tier(a,6,"top10 with 20 actual recorded wins and full heroic")
	# Remove season proof from an independent fixture, not from saved players.
	var raid: Dictionary = a.duplicate(true)
	raid["cosmetic_achievements"]["season_receipts"]={}
	for i in range(9):
		check(Economy.record_raid_achievement(raid,2,"qa:%d"%i),"durable advanced raid receipt fixture")
	_check_tier(raid,5,"9 unique raid wins insufficient")
	check(Economy.record_raid_achievement(raid,2,"qa:9"),"tenth durable veteran raid receipt fixture")
	_check_tier(raid,6,"raid veteran receipt and full heroic alternate")
	# Corrupt fixtures cannot count fictitious duplicates, mismatched slots,
	# empty IDs or missing stats toward an all-seven astral requirement.
	var duplicate: Dictionary = a.duplicate(true)
	duplicate["equipment"]["amulet"]["id"]=duplicate["equipment"]["weapon"]["id"]
	_check_tier(duplicate,5,"duplicate item ID never counts twice")
	duplicate=a.duplicate(true)
	duplicate["equipment"]["amulet"]["slot"]="ring"
	_check_tier(duplicate,5,"mismatched slot not counted")
	duplicate=a.duplicate(true)
	duplicate["equipment"]["amulet"]["id"]=""
	_check_tier(duplicate,5,"empty id not counted")
	duplicate=a.duplicate(true)
	duplicate["equipment"]["amulet"]["stats"]={}
	_check_tier(duplicate,5,"item without stats not counted")
	check(Economy.unequip(a,"weapon")["ok"],"actual unequip")
	_check_tier(a,5,"astral drops on real unequip despite durable proof")
	check(Economy.quick_equip(a)["count"]>=1,"quick equips real compatible weapon again")
	_check_tier(a,6,"real gear plus retained proof restores astral")
	# Save data survives native Variant serialization; no tier cache is needed.
	var serialized: Dictionary=bytes_to_var(var_to_bytes(a))
	check(serialized==a and Economy.gear_visual_tier(serialized)==6,"existing Variant save representation preserves actual gear/proofs")
	Economy.init_player(serialized,"f2p",rng)
	check(serialized==a and Economy.gear_visual_tier(serialized)==6,"idempotent economy init preserves saved state")
	print("VISUAL ",cls," tiers 0..6 verified, GS=",Economy.gear_score(a))

func _initialize() -> void:
	rng.seed=7391652
	for i in range(NAMES.size()):
		check(Economy.gear_visual_name(i)==NAMES[i],"canonical visual label "+str(i))
	_weapons_and_drops()
	_sets_and_market()
	for cls in CLASSES:
		_visual_tiers(cls)
	print("BERSERKER/PRESTIGE ECONOMY checks=",checks," failures=",failures)
	quit(failures)
