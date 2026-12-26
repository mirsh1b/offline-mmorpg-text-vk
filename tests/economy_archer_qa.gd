extends SceneTree
# Real bow ownership, priced shop, actual set rewards/collection, and auction
# custody. The one-hot rarity/stage fixtures are explicit unit tests only.
# No production world or user's saves are used; full class combat/world QA is
# independently run on the integrated fifth-class build.
const Economy=preload("res://scripts/economy.gd")
const Auction=preload("res://scripts/auction.gd")
const GameScript=preload("res://scripts/game.gd")
var failures:int=0
var checks:int=0
var rng:=RandomNumberGenerator.new()
const CLASSES:Array[String]=["warrior","assassin","mage","berserker","archer"]

func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: ",msg)

func _actor(id:String, cls:String, level:int=75)->Dictionary:
	var a:Dictionary=Economy.init_player({"id":id,"class_id":cls,"nick":id},"f2p",rng)
	a["level"]=level
	a["gold"]=1000000 # QA fixture wallet, all purchases/attempts still debit actual quotes.
	return a

func _drop(a:Dictionary,slot:String,family:String,level:int=75,rarity:int=3)->Dictionary:
	var weights:Array=[0,0,0,0,0,0];weights[rarity]=100
	return Economy.grant_rewards(a,0,0,{"chance":1.0,"tier":level,"weights":weights,"slot":slot,
		"source":"QA actual Archer set loot","set_family":family,"set_chance":1.0},rng)["items"][0]

func _collection_row(a:Dictionary,id:String)->Dictionary:
	for row in Economy.collection_catalog(a):
		if row["id"]==id:return row
	return {}

func _set_row(a:Dictionary,id:String)->Dictionary:
	for row in Economy.set_status(a):
		if row["id"]==id:return row
	return {}

func _arcane_aura_unlocked(a:Dictionary)->bool:
	for row in Economy.cosmetics_catalog(a):
		if row["id"]=="aura_set":return bool(row.get("unlocked",false))
	return false

func _shop_and_saved_affinity()->void:
	for cls in CLASSES:
		var actor:Dictionary=_actor("shop_"+cls,cls,30)
		var original:Dictionary=actor.duplicate(true)
		var encoded:Dictionary=bytes_to_var(var_to_bytes(actor))
		check(encoded==original and Economy.init_player(encoded,"f2p",rng)==original,"serialized existing actual item state never retconned "+cls)
		var row:Dictionary=Economy.shop_catalog(actor)[0]
		if cls=="archer":
			check(row["name"]=="Товар: Лук","real paid archer weapon product label")
		elif cls=="berserker":
			check(row["name"]=="Товар: Двуручный меч","existing sword catalog preserved")
		for i in range(24):
			var before:int=int(actor["gold"])
			var result:Dictionary=Economy.buy_gear(actor,"weapon",rng)
			check(result["ok"] and int(actor["gold"])==before-int(row["price"]),"paid targeted shop price unchanged")
			var item:Dictionary=result["item"]
			check(Economy.can_equip_item(actor,item),"every actual targeted shop weapon class-compatible")
			var affinity:String=str(item["affinity"])
			if cls in ["archer","berserker"]:
				check(affinity==cls,"exclusive class shop affinity exact")
			else:
				check(affinity in ["warrior","assassin","mage"] and not item.has("weapon_type"),"old targeted shop rolls only original pool")
		check(actor["inventory"].size()==24,"actual purchased items retained, no free duplicates")

func _sets()->void:
	var archer:Dictionary=_actor("archer_set","archer")
	check(not Economy.claim_collection(archer,"archer_collection")["ok"] and not _arcane_aura_unlocked(archer),"no free Archer achievement or cosmetic")
	var set_ids:Array=Economy.set_catalog().map(func(row):return row["id"])
	check(set_ids==["vanguard","shadow","arcanum","berserker","archer"],"four stable definitions plus Archer")
	var pieces:Array=[]
	for slot in Economy.SLOTS:
		pieces.append(_drop(archer,slot,"archer"))
	check(pieces[0]["affinity"]=="archer" and pieces[0]["weapon_type"]=="bow" and pieces[0]["set_id"]=="archer","Class set weapon actual usable bow")
	check(pieces[0]["set_name"]=="Клятва следопыта" and _collection_row(archer,"archer_collection")["progress"]==7,"seven actual discoveries of new family")
	check(Economy.set_bonuses(archer).is_empty(),"bag-only Archer set does not add combat bonuses")
	for i in range(6):
		var item:Dictionary=pieces[i]
		check(Economy.equip(archer,str(item["id"]))["ok"],"actual compatible family piece equips")
		var row:Dictionary=_set_row(archer,"archer")
		check(row["count"]==i+1 and row["active_tiers"].size()==floori(float(i+1)/2.0),"actual 2/4/6-piece bonuses")
	var bonuses:Dictionary=Economy.set_bonuses(archer)
	check(float(bonuses.get("atk",0.0))>0.0 and float(bonuses.get("speed",0.0))>0.0 and float(bonuses.get("crit",0.0))>0.0 and not bonuses.has("matk"),"legitimate physical ranged set bonuses")
	var before_gold:int=int(archer["gold"]);var before_crystals:int=int(archer["crystals"]);var before_keys:int=int(archer["keys"]["elite"])
	var collection:Dictionary=Economy.claim_collection(archer,"archer_collection")
	check(collection["ok"] and int(archer["gold"])==before_gold+1000 and int(archer["crystals"])==before_crystals+120 and int(archer["keys"]["elite"])==before_keys+1,"earned collection receipt pays existing system amounts once")
	var claimed:Dictionary=archer.duplicate(true)
	check(not Economy.claim_collection(archer,"archer_collection")["ok"] and archer==claimed and _arcane_aura_unlocked(archer),"no repeat claim; real collection unlocks set aura")
	# Same stage's allowed family is selected per actual recipient once.
	var stage:Dictionary={"chance":1.0,"tier":75,"weights":[0,0,100,0,0,0],"slot":"weapon","source":"QA target stage","set_family":"arcanum","set_families":["arcanum","berserker","archer"],"set_chance":1.0}
	for cls in CLASSES:
		var actor:Dictionary=_actor("stage_"+cls,cls)
		var item:Dictionary=Economy.grant_rewards(actor,0,0,stage,rng)["items"][0]
		var expected:String=cls if cls in ["archer","berserker"] else "arcanum"
		check(item["set_id"]==expected and item["rarity"]==2 and Economy.can_equip_item(actor,item),"targeted stage keeps exact old fallback and actual recipient compatible set "+cls)
	var disabled:Dictionary=stage.duplicate(true);disabled["set_chance"]=0.0
	var no_set:Dictionary=Economy.grant_rewards(archer,0,0,disabled,rng)["items"][0]
	check(str(no_set["set_id"]).is_empty() and int(no_set["rarity"])==2,"no secondary family or rarity roll on failed set chance")
	# Old stage family list without Archer leaves its original fallback;
	# an archer may own and sell that drop but cannot equip its weapon.
	var old_stage:Dictionary=stage.duplicate(true);old_stage["set_families"]=["arcanum","berserker"]
	var prior:Dictionary=Economy.grant_rewards(archer,0,0,old_stage,rng)["items"][0]
	check(prior["set_id"]=="arcanum" and not Economy.can_equip_item(archer,prior),"old stage metadata not retconned into free bow")

func _market_and_odds()->void:
	var g=GameScript.new();g.save_enabled=false
	g.player=_actor("player","mage")
	var seller:Dictionary=_actor("npc_seller","warrior")
	var buyer:Dictionary=_actor("npc_buyer","archer")
	g.npcs.append(seller);g.npcs.append(buyer);g._rebuild_actor_index()
	var bow:Dictionary=_drop(seller,"weapon","archer",70,4)
	var item_id:String=str(bow["id"]);var provenance:String=str(bow["source"])
	check(not Economy.can_equip_item(seller,bow) and Economy.npc_loot_intent(seller,bow)=="market","wrong-class real bow may be sold, not used")
	var total:int=int(g.player["gold"])+int(seller["gold"])+int(buyer["gold"])
	var post:Dictionary=Auction.list_item(g,seller,item_id,2500,3500,180)
	check(post["ok"] and Economy.find_item(seller,item_id).is_empty(),"actual bow transferred into listing escrow")
	if post["ok"]:
		var first:Dictionary=Auction.buy_now(g,g.player,str(post["id"]))
		check(first["ok"] and is_same(Economy.find_item(g.player,item_id),bow),"original class may actually own bow")
		var before:Dictionary=g.player.duplicate(true)
		check(not Economy.equip(g.player,item_id)["ok"] and g.player==before,"owning an actual bow does not bypass archer restriction")
		g.time_min+=61.0
		var second:Dictionary=Auction.list_item(g,g.player,item_id,3500,4000,180)
		check(second["ok"],"real cross-class resale through custody")
		if second["ok"]:
			check(Auction.buy_now(g,buyer,str(second["id"]))["ok"] and not Auction.buy_now(g,buyer,str(second["id"]))["ok"],"actual Archer buy once, no duplicate sale")
			check(Economy.equip(buyer,item_id)["ok"] and is_same(buyer["equipment"]["weapon"],bow) and str(bow["owner_id"])==str(buyer["id"]) and str(bow["source"])==provenance,"same actual bow and source ends equipped by rightful Archer")
			check(Economy.find_item(g.player,item_id).is_empty() and Economy.find_item(seller,item_id).is_empty(),"one owned instance after two actual transfers")
			check(total==int(g.player["gold"])+int(seller["gold"])+int(buyer["gold"])+int(g.auction_state["fees_collected"]),"true wallets and fees conserve gold")
	g.free()
	# All five conditional family outcomes use the same advertised set roll.
	var families:Dictionary={};var drops:int=0
	for i in range(5000):
		var item:Dictionary=Economy.generate_item(75,[0,0,100,0,0,0],rng,"QA random family","weapon","","heroic",0.10)
		check(item["rarity"]==2,"random set family never changes rarity")
		if str(item["set_id"]).is_empty():continue
		drops+=1
		var id:String=str(item["set_id"])
		families[id]=int(families.get(id,0))+1
		if id in ["archer","berserker"]:
			check(item["affinity"]==id,"random exclusive weapon family produces matching actual bow/sword")
		else:
			check(item["affinity"] in ["warrior","assassin","mage"],"old set families retain only legacy-compatible affinities")
	check(drops>=425 and drops<=575 and families.size()==5,"unchanged 10% set probability, all five actual families")
	print("ARCHER SET ODDS ",drops,"/5000 families=",families)

func _initialize()->void:
	rng.seed=820612
	_shop_and_saved_affinity()
	_sets()
	_market_and_odds()
	print("ARCHER ECONOMY QA checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
