extends SceneTree
## Focused actual Game auction and enhancement boundary. Explicit test-only
## wallet/level and one-hot generated pieces; no natural drop/progression claim.
const E=preload("res://scripts/economy.gd")
const A=preload("res://scripts/auction.gd")
const S=preload("res://scripts/activity_scheduler.gd")
var game:Node
var checks:int=0
var failures:int=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failures+=1;printerr("B12_C05_MARKET_FAIL ",label)
	return ok
func settle(ticket:Dictionary)->bool:
	if not check(ticket.get("ok",false) and ticket.get("pending",false),"actual canonical reservation "+str(ticket.get("error",""))):return false
	var id:String=str(ticket["job_id"]);var job:Dictionary=S.job(game,id);var end:int=int(job.get("end_ms",0))
	if not check(end>S.now_ms(game) and game.activity_process_due_until(end).get("ok",false),"actual timed completion "+id):return false
	var receipts:Array=game.activity_data.get("receipts",[]).filter(func(r):return r.get("id")==id)
	return check(receipts.size()==1 and int(receipts[0].get("end_ms",0))==end and S.job(game,id).is_empty(),"one actual due receipt "+id)
func _finish()->void:
	game.save_enabled=false
	print("B12_C05_MARKET_RESULT checks=",checks," failures=",failures)
	quit(failures)
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false;game.activity_worker_count=1;game.save_path="user://b12_c05_market_%d.save"%OS.get_process_id()
	if not check(game.create_character("QA Endgame",0,"archer","QA ONLY F2P", "f2p",927431).get("ok",false) and game.activity_scheduler_enabled(),"actual isolated canonical world"):_finish();return
	game.set_speed(0)
	var seller:Dictionary={}
	for a in game.npcs:
		if a.get("class_id")=="archer" and a.get("mode")=="f2p":seller=a;break
	if not check(not seller.is_empty(),"real seeded F2P archer"):_finish();return
	var aid:String=str(seller["id"]);seller["level"]=100;seller["online"]=true;seller["session_end"]=game.time_min+120.0;seller["next_action"]=game.time_min+120.0;seller["break_until"]=0.0
	check(S.transition_presence(game,aid,true).get("ok",false),"actual seller presence")
	seller["archetype"]="Экономный";seller["identity"]={"frugality":0.95,"ambition":0.8,"favorite_slot":"weapon","preferred_activity":"Экономика"};seller["season"]["focus"]="Экономика";seller["profile"]["risk"]=0.45;seller["profile"]["builds"]=0.85
	var rng:=RandomNumberGenerator.new();rng.seed=5911207
	var old:Dictionary=E.generate_item(100,[0,0,0,0,100,0],rng,"QA owned ring","ring","archer")
	if not check(E.assign_reward_item(seller,old).get("ok",false) and E.equip(seller,str(old["id"])).get("ok",false),"current actual worn ring"):_finish();return
	var loot:Dictionary={};var ratio:float=0.0
	for _i in range(120):
		var candidate:Dictionary=E.generate_item(100,[0,0,0,0,100,0],rng,"QA rare physical ring","ring","archer")
		var gain:float=float(E.compare_items(seller,candidate)["score_delta"])/maxf(1.0,E.item_score(old,"archer"))
		if gain>0.015 and gain<0.20:loot=candidate;ratio=gain;break
	if not check(not loot.is_empty() and E.assign_reward_item(seller,loot).get("ok",false),"one real marginal actual generated item"):_finish();return
	seller["gold"]=maxi(250,A.listing_fee(A.estimate_price(loot,game))*2)
	var competitor:Dictionary=seller.duplicate(true);competitor["archetype"]="PvP-фанат";competitor["season"]["focus"]="Арена"
	check(int(seller["gold"])<E.npc_gold_reserve(seller) and E.npc_loot_intent(seller,loot)=="market" and E.npc_loot_intent(competitor,E.find_item(competitor,str(loot["id"])))=="equip","same genuine marginal gear: poor trader sells, ambitious PvP resident equips")
	var old_gold:int=int(seller["gold"]);var item_id:String=str(loot["id"]);var provenance:String=str(loot["source"])
	for _i in range(80):
		if A.actor_action(game,seller):break
	var ticket_id:String=S.busy_job(game,aid);var listed:Dictionary=S.job(game,ticket_id)
	if not check(listed.get("kind")=="auction_list" and listed.get("context",{}).get("args",{}).get("item_id")==item_id and E.find_item(seller,item_id)==loot and game.auction_state["listings"].is_empty(),"actual NPC actor_action reserves exact loot, no premature public listing"):_finish();return
	if not settle({"ok":true,"pending":true,"job_id":ticket_id}):_finish();return
	var lot:Dictionary=game.auction_state["listings"][0];var lot_id:String=str(lot["id"]);var price:int=int(lot["buy_now"]);var fee:int=int(lot["listing_fee"])
	check(lot["item"]["id"]==item_id and E.find_item(seller,item_id).is_empty() and seller["gold"]==old_gold-fee,"exact posting escrow and gold fee")
	game.player["level"]=100;game.player["gold"]=price*2
	var gold:int=int(game.player["gold"])
	var quote:Dictionary=A.lot_terms(game,game.player,lot_id)
	var purchase:Dictionary=game.auction_buy(lot_id)
	if not check(quote["can_buy"] and quote["buy_debit"]==price and int(game.player["gold"])==gold-price and E.find_item(game.player,item_id).is_empty(),"quoted actual buyer debit; item not received early") or not settle(purchase):_finish();return
	var bought:Dictionary=E.find_item(game.player,item_id);var history:Array=A.history(game,"player").filter(func(row):return row.get("id")==lot_id)
	check(bought.get("owner_id")=="player" and bought.get("source")==provenance and seller["gold"]==old_gold-fee+price-A.sale_fee(price) and history.size()==1 and history[0].get("price")==price,"one real sale with custody and exact seller net")
	print("B12_C05_MARKET actual_gain=",ratio," listing=",lot_id," gold_price=",price," listing_fee=",fee," sale_fee=",A.sale_fee(price))
	game.player["gold"]=5000000 # explicit test treasury only
	var seen_failure:bool=false
	for _i in range(30):
		var before:Dictionary=E.find_item(game.player,item_id).duplicate(true);var q:Dictionary=E.upgrade_preview(before);var prior_gold:int=int(game.player["gold"])
		if q.is_empty():break
		var upgrade:Dictionary=game.upgrade(item_id)
		if not check(upgrade.get("ok",false) and E.find_item(game.player,item_id)==before and game.player["gold"]==prior_gold-q["cost"],"one quoted gold reserve, no early item change") or not settle(upgrade):_finish();return
		var after:Dictionary=E.find_item(game.player,item_id)
		if after==before:
			seen_failure=true
			check(int(after["upgrade"])==int(before["upgrade"]) and game.player["gold"]==prior_gold-q["cost"],"paid failure consumes only quoted gold, unchanged physical item and rank/stats")
			print("B12_C05_ENHANCE_EXPECTED_LOSS actual_rank=",after["upgrade"]," chance=",q["chance"]," gold=",q["cost"]," id=",item_id)
			break
		check(int(after["upgrade"])==int(before["upgrade"])+1 and after["owner_id"]==before["owner_id"] and game.player["gold"]==prior_gold-q["cost"],"paid success exact one rank, custody and gold")
	check(seen_failure and int(game.player["budget"])==0 and int(game.player["donated"])==0 and int(game.player["vip"])==0,"genuine observed paid failure; no rubles or VIP used")
	var snap:Dictionary=game.player.duplicate(true);var saved_rng:int=game.rng.state;var jobs:Dictionary=game.activity_data.duplicate(true)
	game.save_enabled=true
	check(game.save_game() and game.load_game(false) and game.player==snap and game.rng.state==saved_rng and game.activity_data==jobs,"actual isolated durable failed enhancement and transaction state")
	_finish()
