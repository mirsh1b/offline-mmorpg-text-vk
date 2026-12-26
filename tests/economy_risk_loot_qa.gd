extends SceneTree
# Isolated actual Economy/World/Auction transactions. The wealthy fixture
# wallet and one-hot gear rolls are QA only: the real 1000 NPC audit uses
# natural earned wallets and the unchanged drop tables instead.
const Economy=preload("res://scripts/economy.gd")
const Auction=preload("res://scripts/auction.gd")
const World=preload("res://scripts/world.gd")
const GameScript=preload("res://scripts/game.gd")
var failures:int=0
var checks:int=0
var rng:=RandomNumberGenerator.new()

func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: ",msg)

func _piece(a:Dictionary,slot:String,level:int,rarity:int,affinity:String="warrior")->Dictionary:
	var weights:Array=[0,0,0,0,0,0];weights[rarity]=100
	var item:Dictionary=Economy.generate_item(level,weights,rng,"actual QA item",slot,affinity)
	check(bool(Economy.assign_reward_item(a,item)["ok"]),"one actual fixture item registered")
	return item

func _pay_to(a:Dictionary,item:Dictionary,target:int,random:RandomNumberGenerator)->void:
	var tries:int=0
	while int(item.get("upgrade",0))<target and tries<1000:
		tries+=1
		var rank:int=int(item.get("upgrade",0))
		var cost:int=Economy.upgrade_cost(item)
		var gold:int=int(a["gold"])
		var before:Dictionary=item.duplicate(true)
		var result:Dictionary=Economy.upgrade(a,str(item["id"]),random)
		check(bool(result.get("ok",false)) and int(a["gold"])==gold-cost,"real paid attempt debits one quoted price")
		check(int(result.get("rank_before",-1))==rank and int(result.get("rank_after",-1))==int(item["upgrade"]),"returned exact attained rank")
		if result.get("upgraded",false):
			check(int(item["upgrade"])==rank+1 and Economy.item_score(item,str(a["class_id"]))>Economy.item_score(before,str(a["class_id"])),"success increases actual rank/stats")
		else:
			check(item==before,"paid failure preserves all item fields and stats")
		if not result.get("ok",false):break
	check(int(item["upgrade"])==target,"rank target attained through bounded real paid attempts")

func _enhance()->void:
	var a:Dictionary=Economy.init_player({"id":"qa_risk","class_id":"berserker"},"f2p",rng)
	a["level"]=100
	a["gold"]=500000000
	var weapon:Dictionary=_piece(a,"weapon",90,4,"berserker")
	check(Economy.equip(a,str(weapon["id"]))["ok"],"real item worn")
	var last_chance:float=1.0
	for target in range(1,11):
		var chance:float=Economy.upgrade_chance(weapon)
		check(chance>0.0 and chance<=last_chance,"positive non-increasing odds")
		check((is_equal_approx(chance,1.0) if target<=3 else chance<last_chance),"safe first three then strict reduction")
		var before:Dictionary=a.duplicate(true)
		var old_state:int=rng.state
		a["gold"]=0
		var no_money:Dictionary=a.duplicate(true)
		check(not Economy.upgrade(a,str(weapon["id"]),rng)["ok"] and a==no_money and rng.state==old_state,"unaffordable attempt costs and rolls nothing")
		a["gold"]=before["gold"]
		if target>3:
			check(not Economy.upgrade(a,str(weapon["id"]))["ok"] and a==before,"risk cannot silently use an unpersisted RNG")
			# One real RNG draw per paid attempt. Two QA copies of an actual
			# state with the same persisted RNG state reproduce the outcome.
			var expected_rng:=RandomNumberGenerator.new(); expected_rng.state=old_state
			var expected:bool=expected_rng.randf()<chance
			var sample:Dictionary=a.duplicate(true)
			var shadow_rng:=RandomNumberGenerator.new(); shadow_rng.state=old_state
			var result:Dictionary=Economy.upgrade(sample,str(weapon["id"]),shadow_rng)
			check(result["ok"] and result["upgraded"]==expected and shadow_rng.state==expected_rng.state,"risky attempt exactly one shared RNG draw")
			check(sample["gold"]==before["gold"]-Economy.upgrade_cost(weapon),"paid result debit exact")
			var worn:Dictionary=sample["equipment"]["weapon"]
			check(int(worn["upgrade"])==target if expected else worn==weapon,"same attained rank and intact item on failure")
		_pay_to(a,weapon,target,rng)
		if target<=3:check(rng.state==old_state,"guaranteed enhancement does not change RNG sequence")
		last_chance=chance
	var snap:Dictionary=a.duplicate(true);var final_state:int=rng.state
	check(Economy.upgrade_chance(weapon)==0.0 and Economy.upgrade_cost(weapon)==0,"cap has no quoted attempt")
	check(not Economy.upgrade(a,str(weapon["id"]),rng)["ok"] and a==snap and rng.state==final_state,"cap/invalid no debit or RNG")
	check(not Economy.upgrade(a,"duplicate-item-not-owned",rng)["ok"] and a==snap and rng.state==final_state,"foreign identifier no debit or RNG")

func _npc_loot()->void:
	var game=GameScript.new()
	game.save_enabled=false
	game.save_path="user://risk_loot_qa_%d.save"%OS.get_process_id()
	check(game.create_character("LootQA",0,"warrior","QA","f2p",42104)["ok"],"real 1000 actor world")
	var seller:Dictionary=game.npcs[0]
	var buyer:Dictionary=game.npcs[1]
	seller["class_id"]="warrior";seller["level"]=90;seller["gold"]=50000000
	seller["identity"]={"favorite_slot":"weapon","frugality":0.95,"preferred_activity":"Экономика","ambition":0.5}
	seller["season"]={"focus":"Экономика"}
	seller["profile"]["builds"]=0.85;seller["profile"]["risk"]=0.45
	seller["archetype"]="Экономный"
	var original:Dictionary=_piece(seller,"ring",90,4)
	check(Economy.equip(seller,str(original["id"]))["ok"],"real current legendary equipped")
	var marginal:Dictionary={}
	for i in range(400):
		var candidate:Dictionary=_piece(seller,"ring",90,4)
		var delta:float=float(Economy.compare_items(seller,candidate)["score_delta"])
		var gain:float=delta/maxf(1.0,Economy.item_score(original,"warrior"))
		if gain>0.015 and gain<0.20 and not Economy.npc_collection_interest(seller,candidate):
			marginal=candidate;break
		Economy.sell(seller,str(candidate["id"]))
	check(not marginal.is_empty(),"find genuine marginal rare alternative without editing stats")
	if marginal.is_empty():
		game.free();return
	seller["gold"]=maxi(250,Auction.listing_fee(Auction.estimate_price(marginal,game))*2)
	check(seller["gold"]<Economy.npc_gold_reserve(seller),"cash constrained real trader")
	check(Economy.npc_loot_intent(seller,marginal)=="market","trader sells marginal nonfavorite rare to finance goal")
	Economy.quick_equip(seller)
	check(Economy.find_item(seller,str(marginal["id"]))==marginal and seller["equipment"]["ring"]==original,"auto equip respects trader real sale intent")
	var old_kind:String=seller["archetype"]
	seller["archetype"]="PvP-фанат";seller["season"]={"focus":"Арена"}
	check(Economy.npc_loot_intent(seller,marginal)=="equip","PvP grinder chooses same actual useful item over gold")
	seller["archetype"]=old_kind;seller["season"]={"focus":"Экономика"}
	# Collector distinguishes a named trophy from the same raw combat need;
	# use an actual generated wrong-class rare sword, not a fictional listing.
	var wrong:Dictionary=_piece(seller,"weapon",90,5,"berserker")
	seller["archetype"]="Коллекционер";seller["season"]={"focus":"Коллекция"}
	check(Economy.npc_loot_intent(seller,wrong)=="hold","collector retains incompatible mythic physical trophy")
	seller["archetype"]=old_kind;seller["season"]={"focus":"Экономика"}
	check(Economy.npc_loot_intent(seller,wrong)=="market","cash trader routes incompatible mythic to actual market")
	# Quote variability comes from actual skill, with no manufactured samples.
	var initial_history:int=Auction.history(game).size()
	var estimate:int=Auction.estimate_price(marginal,game)
	var expertise_error:float=0.0;var novice_error:float=0.0
	for i in range(80):
		var state:int=game.rng.state
		seller["archetype"]="Оптимизатор";seller["profile"]["builds"]=0.9
		var expert:Dictionary=Auction.npc_rare_quote(game,seller,marginal)
		game.rng.state=state
		seller["archetype"]="Новичок";seller["profile"]["builds"]=0.1
		var novice:Dictionary=Auction.npc_rare_quote(game,seller,marginal)
		check(int(expert["start_price"])<=int(expert["buy_now"]) and int(novice["start_price"])<=int(novice["buy_now"]),"valid true rare ask prices")
		expertise_error+=absf(float(expert["buy_now"])-float(estimate)*0.99)
		novice_error+=absf(float(novice["buy_now"])-float(estimate)*0.99)
	check(expertise_error<novice_error and Auction.history(game).size()==initial_history,"skill affects quoted accuracy, no fake prices or sales")
	seller["archetype"]="Экономный";seller["profile"]["builds"]=0.85
	# Put the incompatible trophy into another genuine owner's custody so
	# the economic resident has one marginal rare alternative to list.
	check(Economy.transfer_owned_item(seller,game.npcs[2],str(wrong["id"]))["ok"],"actual incompatible trophy transferred without duplication")
	var item_id:String=str(marginal["id"]);var provenance:String=str(marginal["source"])
	var price:int=Auction.estimate_price(marginal,game)
	seller["gold"]=maxi(seller["gold"],Auction.listing_fee(price)*2)
	var seller_gold:int=int(seller["gold"])
	var posted:Dictionary={}
	for i in range(800):
		if Auction.actor_action(game,seller):
			for lot in game.auction_state["listings"]:
				if str(lot["seller_id"])==str(seller["id"]) and str(lot["item"]["id"])==item_id:posted=lot;break
		if not posted.is_empty():break
	check(not posted.is_empty() and Economy.find_item(seller,item_id).is_empty(),"actual NPC actor_action lists the marginal rare decision through escrow")
	if not posted.is_empty():
		price=int(posted["buy_now"])
		buyer["gold"]=price*3
		var buyer_gold:int=int(buyer["gold"])
		var fee:int=int(posted["listing_fee"])
		var result:Dictionary=Auction.buy_now(game,buyer,str(posted["id"]))
		check(result["ok"] and int(buyer["gold"])==buyer_gold-price and int(seller["gold"])==seller_gold-fee+price-Auction.sale_fee(price),"actual rare sale and exact money/fees")
		check(Economy.find_item(buyer,item_id)==marginal and str(marginal["owner_id"])==str(buyer["id"]) and str(marginal["source"])==provenance,"same physical item and provenance through escrow")
		check(not Auction.buy_now(game,buyer,str(posted["id"]))["ok"] and Auction.history(game).size()==initial_history+1,"settlement exactly once")
	# Vendor maintenance cannot discard an authentically enhanced cheap item.
	seller["gold"]=50000000
	var common:Dictionary=_piece(seller,"ring",1,0)
	_pay_to(seller,common,7,rng)
	World._sell_ordinary_npc_rarity(seller,0)
	check(Economy.find_item(seller,str(common["id"]))==common,"real +7 cheap item protected from NPC bulk cleanup")
	# Show real budget-sensitive willingness without a wealth or VIP bonus.
	var chase_item:Dictionary=_piece(seller,"weapon",90,4,"warrior")
	check(Economy.equip(seller,str(chase_item["id"]))["ok"],"actual long-lived favorite worn")
	_pay_to(seller,chase_item,7,rng)
	var risk_cost:int=Economy.upgrade_cost(chase_item)
	seller["gold"]=risk_cost*3
	seller["archetype"]="Экономный";seller["profile"]["risk"]=0.12
	seller["identity"]["frugality"]=0.95
	check(not Economy.npc_upgrade_willing(seller,chase_item),"frugal resident refuses excessive real risk")
	seller["archetype"]="PvP-фанат";seller["profile"]["risk"]=0.92
	seller["identity"]["ambition"]=0.95
	check(Economy.npc_upgrade_willing(seller,chase_item),"ambitious PvP resident accepts same actual affordable item risk")
	var before:Dictionary=chase_item.duplicate(true);var before_gold:int=int(seller["gold"])
	var state:int=game.rng.state
	var expected_rng:=RandomNumberGenerator.new();expected_rng.state=state
	var expected:bool=expected_rng.randf()<Economy.upgrade_chance(chase_item)
	# Only the relevant stable weapon is a candidate; keep other actual gear
	# in the same owner's inventory instead of deleting it.
	for slot in Economy.SLOTS:
		if slot!="weapon":Economy.unequip(seller,slot)
	check(World._try_equipment_upgrade(game,seller,true,true),"world NPC makes actual risk attempt")
	check(seller["gold"]==before_gold-risk_cost and game.rng.state==expected_rng.state,"world uses exact shared RNG and one real payment")
	check(int(chase_item["upgrade"])==8 if expected else chase_item==before,"world result never breaks gear or loses attained rank")
	game.free()

func _initialize()->void:
	rng.seed=177612
	_enhance()
	_npc_loot()
	print("ECONOMY RISK LOOT QA checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
