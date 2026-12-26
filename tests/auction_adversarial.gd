extends SceneTree
# Actual Game + Auction lifecycle, escrow, ownership, conservation, save/offline.
const Economy = preload("res://scripts/economy.gd")
const Auction = preload("res://scripts/auction.gd")
const GameScript = preload("res://scripts/game.gd")
const INT64_MAXIMUM: int = 9223372036854775807
var failures: int = 0

func check(condition: bool, label: String) -> void:
	if not condition:
		failures += 1
		printerr("FAIL: ",label)

func _wealth(game) -> int:
	var total: int = int(game.player["gold"])
	for a in game.npcs:
		total += int(a["gold"])
	for listing in game.auction_state["listings"]:
		total += int(listing["highest_bid"])
	for owed in game.auction_state["pending_gold"].values():
		total += int(owed)
	total += int(game.auction_state["fees_collected"])
	return total

func _ids(game) -> Dictionary:
	var ids: Dictionary = {}
	var actors: Array = [game.player]
	actors.append_array(game.npcs)
	for a in actors:
		var items: Array = a["inventory"].duplicate()
		items.append_array(a["equipment"].values())
		for item in items:
			var id: String = str(item["id"])
			check(not ids.has(id),"global actor item ID uniqueness")
			ids[id] = str(a["id"])
	for g in game.guilds:
		for item in g["bank"]:
			var id: String = str(item["id"])
			check(not ids.has(id),"guild bank uniqueness")
			ids[id] = str(g["id"])
	for listing in game.auction_state["listings"]:
		var item: Dictionary = listing["item"]
		var id: String = str(item["id"])
		check(not ids.has(id),"auction escrow unique ownership")
		check(str(item["owner_id"]) == "auction_escrow:"+str(listing["id"]),"auction escrow owner metadata")
		ids[id] = str(listing["id"])
	return ids

func _loot(game, a: Dictionary, level: int = 1, rarity: int = 2, slot: String = "ring") -> Dictionary:
	var weights: Array = [0,0,0,0,0,0]
	weights[rarity] = 100
	return Economy.grant_rewards(a,0,0,{"chance":1.0,"tier":level,"weights":weights,"slot":slot,"source":"QA actual loot"},game.rng)["items"][0]

func _initialize() -> void:
	var game = GameScript.new()
	game.save_path = "user://auction_adversarial_%d.save" % OS.get_process_id()
	game.save_enabled = false
	check(game.create_character("QA Auction",0,"warrior","Auction QA","f2p",709411)["ok"],"create actual server")
	check(game.npcs.size() == 1000,"1000 persistent NPCs")
	var p: Dictionary = game.player
	var a: Dictionary = game.npcs[0]
	var b: Dictionary = game.npcs[1]
	p["gold"] = 10000
	a["gold"] = 10000
	b["gold"] = 10000
	var item := _loot(game,p)
	var item_id: String = str(item["id"])
	var baseline: int = _wealth(game)
	var all_ids: Dictionary = _ids(game)
	var before: Dictionary = p.duplicate(true)
	check(not game.auction_list(item_id,-1,0,180)["ok"] and not game.auction_list(item_id,INT64_MAXIMUM,0,180)["ok"] and not game.auction_list(item_id,100,50,180)["ok"] and p == before,"invalid prices atomic")
	check(not game.auction_list(str(p["equipment"]["weapon"]["id"]),100,500,60)["ok"],"equipped item cannot be posted")
	var posted: Dictionary = game.auction_list(item_id,100,500,60)
	check(posted["ok"],"player listing via Game wrapper")
	var listing_id: String = str(posted["id"])
	var state: Dictionary = game.auction_state
	check(state["listings"].size()==1 and int(p["gold"])==10000-Auction.listing_fee(100),"listing fee charged")
	check(Economy.find_item(p,item_id).is_empty() and is_same(state["listings"][0]["item"],item),"same item moved to escrow")
	check(_ids(game).size()==all_ids.size() and _wealth(game)==baseline,"listing asset and gold conservation")
	check(not game.auction_list(item_id,100,500,60)["ok"],"same item cannot be listed twice")
	check(not game.auction_bid(listing_id,100)["ok"] and not game.auction_buy(listing_id)["ok"],"seller cannot self-bid or buy")
	check(not Auction.cancel(game,a,listing_id)["ok"],"outside actor cannot cancel")
	check(not Auction.bid(game,a.duplicate(true),listing_id,100)["ok"],"forged bidder identity rejected")
	check(not Auction.bid(game,a,listing_id,99)["ok"] and not Auction.bid(game,a,listing_id,INT64_MAXIMUM)["ok"],"invalid bid amount rejected")
	check(Auction.bid(game,a,listing_id,100)["ok"] and int(a["gold"])==9900,"first bid actual escrow")
	check(Auction.bid(game,a,listing_id,120)["ok"] and int(a["gold"])==9880,"same bidder raises only difference")
	check(Auction.bid(game,b,listing_id,130)["ok"] and int(a["gold"])==10000 and int(b["gold"])==9870,"outbid exact refund and new escrow")
	check(not game.auction_cancel(listing_id)["ok"],"seller cannot cancel an active bid")
	check(_wealth(game)==baseline,"bid escrow conservation")
	var bought: Dictionary = Auction.buy_now(game,b,listing_id)
	check(bought["ok"] and int(b["gold"])==9500 and int(p["gold"])==10000-2+475,"buy-now highest bidder pays only difference; fee exact")
	check(is_same(Economy.find_item(b,item_id),item) and item["owner_id"]==b["id"],"same escrow item transferred to buyer")
	check(not Auction.buy_now(game,b,listing_id)["ok"] and not Auction.bid(game,a,listing_id,150)["ok"],"completed buy cannot replay")
	check(_wealth(game)==baseline and _ids(game).size()==all_ids.size(),"settlement gold/item conservation")
	var hist: Array = Auction.history(game)
	check(hist.size()==1 and hist[0]["status"]=="sold" and hist[0]["price"]==500 and hist[0]["buyer_id"]==b["id"],"history records actual trade price and buyer")
	# Bid-only auction expiry; unsold cancellation and expiry both return exact gear.
	var next_item := _loot(game,p)
	var bid_lot: Dictionary = game.auction_list(str(next_item["id"]),100,0,60)
	check(bid_lot["ok"] and Auction.bid(game,a,str(bid_lot["id"]),100)["ok"],"bid-only listing with actual bid")
	check(not Auction.buy_now(game,a,str(bid_lot["id"]))["ok"],"no invented buy-now price")
	var wealth_before: int = _wealth(game)
	game.time_min += 60.0
	Auction.tick(game,60.0)
	check(is_same(Economy.find_item(a,str(next_item["id"])),next_item),"expiry settles actual highest bidder")
	check(_wealth(game)==wealth_before and Auction.history(game)[0]["price"]==100,"expiry money conserved and actual price")
	var historic_count: int = Auction.history(game).size()
	Auction.tick(game,60.0)
	check(Auction.history(game).size()==historic_count and _wealth(game)==wealth_before,"expiry tick cannot repeat reward")
	var cancel_item := _loot(game,p)
	var cancelled: Dictionary = game.auction_list(str(cancel_item["id"]),50,200,60)
	check(cancelled["ok"] and game.auction_cancel(str(cancelled["id"]))["ok"],"valid cancel")
	check(is_same(Economy.find_item(p,str(cancel_item["id"])),cancel_item),"cancel returns same actual item")
	check(not game.auction_cancel(str(cancelled["id"]))["ok"],"cancel refund cannot repeat")
	var unsold: Dictionary = game.auction_list(str(cancel_item["id"]),50,200,60)
	game.time_min += 60.0
	Auction.tick(game,60.0)
	check(is_same(Economy.find_item(p,str(cancel_item["id"])),cancel_item) and Auction.history(game)[0]["status"]=="expired","unsold expiry returns same gear")
	var key: String = Auction._market_key(item)
	check(state["market_samples"].has(key) and state["market_samples"][key].size()==2,"only two actual sales form market sample")
	check(Auction.estimate_price(item,game)>0,"actual comparable price estimate")
	# Wallet saturation on outbid preserves refunds in pending ledger.
	a["gold"] = Economy.MAX_BALANCE
	var pending_item := _loot(game,p)
	var pending_lot: Dictionary = game.auction_list(str(pending_item["id"]),100,0,60)
	check(pending_lot["ok"] and Auction.bid(game,a,str(pending_lot["id"]),100)["ok"],"large valid wallet bid")
	Economy.grant_rewards(a,100,0,{},game.rng)
	wealth_before = _wealth(game)
	check(Auction.bid(game,b,str(pending_lot["id"]),110)["ok"] and int(a["gold"])==Economy.MAX_BALANCE and int(state["pending_gold"][a["id"]])==100,"outbid saturated wallet keeps pending refund")
	check(_wealth(game)==wealth_before and not Auction.claim_pending(game,a)["ok"],"pending escrow refund conserved")
	a["gold"] -= 150 # isolated test fixture creates wallet space
	wealth_before = _wealth(game)
	check(Auction.claim_pending(game,a)["ok"] and not state["pending_gold"].has(a["id"]) and _wealth(game)==wealth_before,"pending refund claimed once")
	check(not Auction.claim_pending(game,a)["ok"],"pending refund replay blocked")
	game.time_min += 60.0
	Auction.tick(game,60.0)
	# Real NPC decision can post redundant gear, and another actual NPC can
	# decide to bid/buy based on need. No synthetic listing or fake buyer.
	var npc_seller: Dictionary = game.npcs[2]
	var npc_buyer: Dictionary = game.npcs[3]
	npc_seller["gold"] = 5000
	npc_seller["level"] = 15
	npc_buyer["gold"] = 25000
	npc_buyer["level"] = 15
	# The marketplace custody test is class-neutral. A generated weapon can
	# now be a class-incompatible two-handed sword, so use a real shared slot
	# and verify that the stronger item was actually equipped. The separate
	# berserker economy test verifies ownership/trade of restricted weapons.
	var strong := _loot(game,npc_seller,15,4,"ring")
	check(Economy.equip(npc_seller,str(strong["id"]))["ok"] and is_same(npc_seller["equipment"]["ring"],strong),"real NPC equips the stronger ring")
	var surplus := _loot(game,npc_seller,15,2,"ring")
	var auction_before: int = state["listings"].size()
	for i in range(300):
		Auction.actor_action(game,npc_seller)
		if state["listings"].size()>auction_before:
			break
	check(state["listings"].size()>auction_before,"NPC decision posts genuine surplus")
	var npc_lot: Dictionary = state["listings"][-1]
	check(str(npc_lot["seller_id"]) == str(npc_seller["id"]) and npc_lot["item"]["id"]==surplus["id"],"actual NPC seller and item")
	for i in range(400):
		Auction.actor_action(game,npc_buyer)
		if Auction._find(state,str(npc_lot["id"])).is_empty() or str(npc_lot["bidder_id"])==str(npc_buyer["id"]):
			break
	check(Auction._find(state,str(npc_lot["id"])).is_empty() or str(npc_lot["bidder_id"])==str(npc_buyer["id"]),"NPC makes real useful purchase/bid")
	# Actual FileAccess and offline expiry (player has escrowed bid on item
	# only a high-level test player can currently use).
	p["level"] = 50
	p["gold"] = 20000
	var high_item := _loot(game,npc_seller,50,5,"amulet")
	var high_id: String = str(high_item["id"])
	var high_lot: Dictionary = Auction.list_item(game,npc_seller,high_id,10000,0,60)
	check(high_lot["ok"] and game.auction_bid(str(high_lot["id"]),10000)["ok"],"real player high bid before offline")
	var high_lot_id: String = str(high_lot["id"])
	var offline_duration: int = 61
	if "--quick" in OS.get_cmdline_user_args():
		# Save near the real 60-minute expiry for a quick CI check; full mode
		# simulates all 61 actual world minutes.
		game.time_min += 59.0
		offline_duration = 2
	var snapshot: Dictionary = game.auction_state.duplicate(true)
	var player_snapshot: Dictionary = p.duplicate(true)
	game.save_enabled = true
	check(game.save_game() and game.load_game(false),"save/reload pending escrow")
	check(game.auction_state==snapshot and game.player==player_snapshot,"exact persisted lot/item/escrow/history state")
	check(not game.auction_cancel(high_lot_id)["ok"],"loaded buyer cannot cancel seller lot")
	check(game.save_game(Time.get_unix_time_from_system()-float(offline_duration)*60.0),"backdate isolated save")
	var pre_time: float = game.time_min
	check(game.load_game(true,false),"offline actual catch-up with expiry")
	check(game.time_min==pre_time+float(offline_duration) and game.npcs.size()==1000,"offline exact duration and actors")
	var found: Dictionary = Economy.find_item(game.player,high_id)
	check(not found.is_empty() and str(found.get("owner_id",""))=="player","offline expiry transferred actual item to absent winning bidder")
	check(Auction._find(game.auction_state,high_lot_id).is_empty(),"offline expired lot removed")
	var sales_count: int = 0
	for h in Auction.history(game,"player",600):
		if h["id"]==high_lot_id and h["status"]=="sold" and h["price"]==10000:
			sales_count += 1
	check(sales_count==1,"one actual offline trade receipt")
	var actual_offline_summary: Dictionary = game.offline_summary.duplicate(true)
	var post_offline: Dictionary = game.auction_state.duplicate(true)
	var post_player: Dictionary = game.player.duplicate(true)
	check(game.load_game(true,false) and game.auction_state==post_offline and game.player==post_player,"immediate reload does not replay offline auction settlement")
	_ids(game)
	print("AUCTION QA actual trades/history=",game.auction_state["history"].size()," fees=",game.auction_state["fees_collected"]," offline=",actual_offline_summary)
	game.reset_game()
	game.free()
	print("AUCTION ADVERSARIAL ", "PASS" if failures==0 else "FAIL", " failures=",failures)
	quit(failures)
