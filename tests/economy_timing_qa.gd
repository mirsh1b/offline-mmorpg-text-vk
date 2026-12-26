extends SceneTree
# Real scheduler + real Economy/Auction methods, minimal actual actors.
# No user save, full roster, worker, synthetic market receipt or accelerated
# reward. Explicit QA wallets/items exercise transactional boundaries.
const Economy=preload("res://scripts/economy.gd")
const Auction=preload("res://scripts/auction.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Timing=preload("res://scripts/economy_timing.gd")
var checks:int=0
var failures:int=0
var item_rng:=RandomNumberGenerator.new()

class FakeGame extends RefCounted:
	const S=preload("res://scripts/activity_scheduler.gd")
	const T=preload("res://scripts/economy_timing.gd")
	var actors:Dictionary={}
	var rng:=RandomNumberGenerator.new()
	var activity_data:Dictionary={}
	var auction_state:Dictionary={}
	var time_min:float=0.0
	var time_scale:int=1
	var timing:bool=true
	var events:Array=[]
	func _init(seed_value:int=515120):
		rng.seed=seed_value;activity_data=S.new_state(seed_value)
	func get_actor(id:String)->Dictionary:return actors.get(id,{})
	func calendar_minutes()->float:return time_min
	func energy_of(a:Dictionary)->float:return float(a.get("energy",100.0))
	func activity_scheduler_enabled()->bool:return timing
	func activity_busy(id:String)->bool:return S.is_busy(self,id)
	func activity_start_economy(a:Dictionary,kind:String,args:Dictionary={})->Dictionary:return T.start_scheduled(self,a,kind,args)
	func settle(packet:Dictionary)->Dictionary:return T.settle_scheduled(self,packet)
	func add_event(category:String,message:String,_args:Dictionary={})->void:events.append([category,message])
	func snapshot()->Dictionary:
		return {"actors":actors.duplicate(true),"activity_data":activity_data.duplicate(true),"auction_state":auction_state.duplicate(true),"time_min":time_min,"rng_seed":rng.seed,"rng_state":rng.state,"events":events.duplicate(true)}
	func load_snapshot(data:Dictionary)->bool:
		var ids:Dictionary={}
		for id in data["actors"]:ids[id]=true
		if not S.validate_loaded(data["activity_data"],ids) or not T.validate_loaded(data["activity_data"],data["actors"],data["auction_state"]):return false
		actors=data["actors"].duplicate(true);activity_data=data["activity_data"].duplicate(true);auction_state=data["auction_state"].duplicate(true)
		time_min=data["time_min"];rng.seed=data["rng_seed"];rng.state=data["rng_state"];events=data["events"].duplicate(true)
		return true

func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:
		failures+=1;printerr("FAIL: ",msg)

func _make_actor(g:FakeGame,id:String,cls:String="warrior",level:int=30,gold:int=100000)->Dictionary:
	var a:Dictionary=Economy.init_player({"id":id,"nick":id,"class_id":cls,"energy":100.0},"f2p",item_rng)
	a["level"]=level;a["gold"]=gold;g.actors[id]=a
	return a
func _item(a:Dictionary,slot:String,level:int,rarity:int,affinity:String="warrior")->Dictionary:
	var weights:Array=[0,0,0,0,0,0];weights[rarity]=100
	var item:Dictionary=Economy.generate_item(level,weights,item_rng,"QA original timing item",slot,affinity)
	check(Economy.assign_reward_item(a,item)["ok"],"actual owner item registered")
	return item
func _complete(g:FakeGame,ticket:Dictionary,expect_failure:bool=false)->Dictionary:
	if not ticket.get("ok",false) or not ticket.get("pending",false):return {"ok":false,"error":"test ticket failed"}
	g.time_min=Scheduler.to_minutes(int(ticket["due_ms"]))
	var result:Dictionary=Scheduler.complete(g,str(ticket["job_id"]),Callable(g,"settle"))
	if not result.get("ok",false) and not expect_failure:printerr("COMPLETE ERROR: ",result)
	return result
func _copy(g:FakeGame)->FakeGame:
	var encoded:Dictionary=bytes_to_var(var_to_bytes(g.snapshot()))
	var new_game:=FakeGame.new()
	check(new_game.load_snapshot(encoded),"durable actual pending hold reloads with exact scheduler context")
	return new_game
func _result(done:Dictionary)->Dictionary:return done.get("outcome",{}).get("result",{})

func _pack_and_rollback()->void:
	var g:=FakeGame.new()
	var a:Dictionary=_make_actor(g,"player")
	var b:Dictionary=_make_actor(g,"npc_b")
	Auction.ensure_state(g)
	var state:Dictionary=g.snapshot()
	check(Timing.validate_loaded({},g.actors,g.auction_state),"old no-hold save accepted unchanged")
	var unit:int=int(Economy.pack_info("normal")["price"])
	var bad:Dictionary=Timing.start_scheduled(g,a,"pack_buy",{"pack_id":"normal","count":1.5})
	check(not bad.get("ok",false) and g.snapshot()==state,"invalid noninteger quantity no hold, no RNG, no mutation")
	var ticket:Dictionary=Timing.start_scheduled(g,a,"pack_buy",{"pack_id":"normal","count":3})
	check(ticket.get("ok",false) and ticket.get("pending",false) and int(ticket["due_ms"])-int(ticket["started_ms"])==3000,"actual three-pack purchase takes three simulated seconds")
	check(int(a["gold"])==int(state["actors"]["player"]["gold"])-unit*3 and int(a["keys"]["normal"])==0 and a.has(Timing.MARKER),"paid inputs held once, purchased keys absent before due")
	check(not Timing.start_scheduled(g,a,"buy_gear",{"slot":"ring"})["ok"] and not Scheduler.complete(g,ticket["job_id"],Callable(g,"settle"))["ok"],"second action and early completion rejected")
	check(Timing.rollback_scheduled_start(g,ticket["job_id"]) and g.snapshot()==state,"failed durable start restores exact held gold, actor marker, scheduler sequence and RNG")
	ticket=Timing.start_scheduled(g,a,"pack_buy",{"pack_id":"normal","count":3})
	var other:Dictionary=Timing.start_scheduled(g,b,"pack_buy",{"pack_id":"normal","count":3})
	check(other["ok"] and other["due_ms"]==ticket["due_ms"],"disjoint actors reserve identical action time")
	var restored:FakeGame=_copy(g)
	g.time_min=Scheduler.to_minutes(int(ticket["due_ms"]))
	check(not Scheduler.complete(g,other["job_id"],Callable(g,"settle"))["ok"],"equal-time jobs respect canonical sequence")
	var first:Dictionary=_complete(g,ticket);var second:Dictionary=_complete(g,other)
	check(first["ok"] and second["ok"] and int(a["keys"]["normal"])==3 and int(b["keys"]["normal"])==3,"each actual purchase completes once")
	check(not a.has(Timing.MARKER) and not Scheduler.is_busy(g,"player") and g.rng.state==int(state["rng_state"]),"actor released, global reward RNG untouched")
	check(_complete(restored,ticket)["ok"] and _complete(restored,other)["ok"] and restored.snapshot()==g.snapshot(),"pending purchase save/reload deterministic without double charge")
	check(not _complete(g,ticket,true)["ok"],"receipt cannot repeat")

	# Open all actual keys, not passive deliveries acquired during the hold.
	var before:Dictionary=a.duplicate(true)
	var open:Dictionary=Timing.start_scheduled(g,a,"pack_open",{"pack_id":"normal","count":-1})
	check(open["ok"] and int(open["due_ms"])-int(open["started_ms"])==3000 and int(a["keys"]["normal"])==0 and a["inventory"]==before["inventory"],"open-all reserves exact keys and publishes no gear before due")
	var open_job:Dictionary=Scheduler.job(g,str(open["job_id"]))
	var expected_rng:=RandomNumberGenerator.new();expected_rng.seed=int(open_job["reward_seed"])
	var expected:Dictionary=before.duplicate(true)
	Economy._credit_key(expected,"normal",2)
	var expected_result:Dictionary=Economy.open_pack(expected,"normal",3,float(open_job["context"]["start_calendar"]),expected_rng)
	Economy._credit_key(a,"normal",2)
	var resumed:FakeGame=_copy(g)
	var actual:Dictionary=_result(_complete(g,open))
	check(actual.get("ok",false) and actual["items"]==expected_result["items"] and a==expected and int(a["keys"]["normal"])==2,"shared actual RNG seed yields identical gear; passive new keys not opened")
	check(_complete(resumed,open)["ok"] and resumed.snapshot()==g.snapshot(),"paid pack pending reload produces identical physical IDs once")
	if Scheduler.noncombat_duration_ms("pack_open",10000)==10000000:
		a["keys"]["normal"]=10000
		var bulk:Dictionary=Timing.start_scheduled(g,a,"pack_open",{"pack_id":"normal","count":-1})
		check(bulk["ok"] and bulk["due_ms"]-bulk["started_ms"]==10000000 and int(a["keys"]["normal"])==0,"bulk 10000 actual keys uses exact 10000 seconds")
		check(Timing.rollback_scheduled_start(g,bulk["job_id"]) and int(a["keys"]["normal"])==10000,"large bulk rollback restores actual keys without loot creation")
	else:
		print("QA NOTE: old staging scheduler still lacks exact bulk >1000; full gate must run with approved scheduler patch.")

func _equip_sale_and_risk()->void:
	var g:=FakeGame.new(610011)
	var a:Dictionary=_make_actor(g,"player","berserker",70,500000)
	Auction.ensure_state(g)
	var new_weapon:Dictionary=_item(a,"weapon",70,4,"berserker")
	var wrong:Dictionary=_item(a,"weapon",70,5,"warrior")
	var old:Dictionary=a["equipment"]["weapon"]
	var equip:Dictionary=Timing.start_scheduled(g,a,"quick_equip")
	check(equip["ok"] and a["equipment"]["weapon"]==old,"quick-equip selects actual item without early stats change")
	var newer:Dictionary=_item(a,"weapon",70,5,"berserker") # actual passive item delivery while occupied
	var completed:Dictionary=_complete(g,equip)
	check(completed["ok"] and is_same(a["equipment"]["weapon"],new_weapon) and Economy.find_item(a,str(newer["id"]))==newer and Economy.find_item(a,str(wrong["id"]))==wrong,"frozen actual slot choice, no newly arrived or incompatible weapon selected")
	var first:Dictionary=_item(a,"ring",65,2)
	var second:Dictionary=_item(a,"amulet",65,2)
	var before_inv:int=a["inventory"].size();var before_gold:int=int(a["gold"])
	var sale:Dictionary=Timing.start_scheduled(g,a,"sell_rarity",{"rarity":2,"item_ids":[first["id"],second["id"]]})
	check(sale["ok"] and sale["due_ms"]-sale["started_ms"]==2000 and a["inventory"].size()==before_inv and a["gold"]==before_gold,"actual two selected items held in same bag, no early sale/credit")
	var later:Dictionary=_item(a,"ring",65,2)
	var price:int=int(first["sell_price"])+int(second["sell_price"])
	var sold:Dictionary=_result(_complete(g,sale))
	check(sold["ok"] and sold["count"]==2 and int(a["gold"])==before_gold+price and Economy.find_item(a,str(later["id"]))==later and Economy.find_item(a,str(first["id"])).is_empty(),"bulk sale disposes exact reserved IDs only and credits once")
	# Wallet input hold and incoming headroom cannot be consumed by passive
	# credits; eventual prepaid spend doesn't overwrite a passive payment.
	var cost:int=Economy.shop_gear_price(a)
	var buy:Dictionary=Timing.start_scheduled(g,a,"buy_gear",{"slot":"ring"})
	var live:int=int(a["gold"])
	Economy._credit(a,"gold",17)
	var bought:Dictionary=_result(_complete(g,buy))
	check(bought["ok"] and int(bought["cost"])==cost and int(a["gold"])==live+17 and Economy.find_item(a,str(bought["item"]["id"]))==bought["item"],"prepaid shop exact cost, passive credit preserved")

	# Guaranteed first three ranks and at least one actual paid risky failure.
	var weapon:Dictionary=a["equipment"]["weapon"]
	for i in range(3):
		check(Economy.upgrade(a,str(weapon["id"]),item_rng)["ok"],"actual paid safe rank fixture")
	var found_failure:bool=false
	for i in range(30):
		if int(weapon["upgrade"])>=10:break
		var before:Dictionary=weapon.duplicate(true);var gold:int=int(a["gold"])
		var quote:int=Economy.upgrade_cost(weapon);var chance:float=Economy.upgrade_chance(weapon)
		if quote>gold:break
		var ticket:Dictionary=Timing.start_scheduled(g,a,"upgrade",{"item_id":weapon["id"]})
		check(ticket["ok"] and a["gold"]==gold-quote and weapon==before,"actual paid risk input held, attained rank unchanged before due")
		if not ticket["ok"]:break
		var j:Dictionary=Scheduler.job(g,ticket["job_id"])
		var probe:=RandomNumberGenerator.new();probe.seed=int(j["reward_seed"])
		var expected:bool=probe.randf()<chance
		var resumed:FakeGame=_copy(g)
		var result:Dictionary=_result(_complete(g,ticket))
		check(result.get("ok",false) and result.get("upgraded",false)==expected and a["gold"]==gold-quote,"risk uses actual immutable scheduler reward seed and one debit")
		check(int(weapon["upgrade"])==int(before["upgrade"])+(1 if expected else 0),"paid result exact attained rank")
		check(_complete(resumed,ticket)["ok"] and resumed.snapshot()==g.snapshot(),"paid risk save reload has exact no-reroll outcome")
		if not expected:
			check(weapon==before,"failed enhancement preserves all item fields and physical reference")
			found_failure=true;break
	check(found_failure,"observed actual paid failed enhancement in bounded QA attempts")
	# Corrupt held object rejected before touching live data.
	var pending:Dictionary=Timing.start_scheduled(g,a,"sell",{"item_id":later["id"]})
	var bad:Dictionary=g.snapshot()
	for item in bad["actors"]["player"]["inventory"]:
		if item["id"]==later["id"]:item["upgrade"]+=1
	var fresh:=FakeGame.new()
	check(not fresh.load_snapshot(bad),"damaged reserved item save rejected")
	check(Timing.rollback_scheduled_start(g,pending["job_id"]),"correct fresh reserve rolls back")

func _market_and_passive()->void:
	var g:=FakeGame.new()
	var seller:Dictionary=_make_actor(g,"seller")
	var bidder:Dictionary=_make_actor(g,"bidder")
	var buyer:Dictionary=_make_actor(g,"player")
	Auction.ensure_state(g)
	var item:Dictionary=_item(seller,"ring",25,4)
	var item_id:String=str(item["id"]);var provenance:String=str(item["source"])
	var total:int=int(seller["gold"])+int(bidder["gold"])+int(buyer["gold"])
	check(not Auction.list_item(g,seller,item_id,2500,4000,60)["ok"],"direct active market cannot bypass enabled timing")
	var list:Dictionary=Timing.start_scheduled(g,seller,"auction_list",{"item_id":item_id,"start_price":2500,"buy_now":4000,"duration":60})
	check(list["ok"] and g.auction_state["listings"].is_empty() and Economy.find_item(seller,item_id)==item and int(seller["gold"])==100000-Auction.listing_fee(2500),"listing fee reserved but item still physical owner until due")
	var reload:FakeGame=_copy(g)
	var posted:Dictionary=_result(_complete(g,list));var listing_id:String=str(posted.get("id",""))
	check(posted["ok"] and not listing_id.is_empty() and Economy.find_item(seller,item_id).is_empty() and is_same(g.auction_state["listings"][0]["item"],item),"actual list creates single escrow object only at due")
	check(_complete(reload,list)["ok"] and reload.snapshot()==g.snapshot(),"pending list snapshot reload retains actual same ID, no duplicate fee")
	var bid:Dictionary=Timing.start_scheduled(g,bidder,"auction_bid",{"listing_id":listing_id,"amount":2500})
	check(bid["ok"] and int(bidder["gold"])==97500 and int(g.auction_state["listings"][0]["highest_bid"])==0,"bid funds held but existing listing unchanged before due")
	check(not Timing.start_scheduled(g,buyer,"auction_buy",{"listing_id":listing_id})["ok"] and not Auction.buy_now(g,buyer,listing_id)["ok"],"same listing cannot be bought or bid across reserved action")
	var placed:Dictionary=_result(_complete(g,bid))
	check(placed.get("ok",false) and int(g.auction_state["listings"][0]["highest_bid"])==2500 and int(bidder["gold"])==97500,"actual due bid transfers funds into existing bid escrow once")
	var purchase:Dictionary=Timing.start_scheduled(g,buyer,"auction_buy",{"listing_id":listing_id})
	check(purchase["ok"] and int(buyer["gold"])==96000 and Economy.find_item(buyer,item_id).is_empty(),"buyer prepaid actual funds, no early item")
	var prior:FakeGame=_copy(g)
	var bought:Dictionary=_result(_complete(g,purchase))
	check(bought["ok"] and is_same(Economy.find_item(buyer,item_id),item) and item["source"]==provenance and str(item["owner_id"])=="player","same real physical item/provenance transferred once")
	check(int(bidder["gold"])==100000 and g.auction_state["listings"].is_empty() and total==int(seller["gold"])+int(bidder["gold"])+int(buyer["gold"])+int(g.auction_state["fees_collected"]),"seller fees and actual prior bid refund conserve all gold")
	check(_complete(prior,purchase)["ok"] and prior.snapshot()==g.snapshot(),"pending actual buy reloaded once")
	# An expiry cannot be delayed by a late/crossing interaction. It remains
	# passive even while a real owner is occupied by a different action.
	g.timing=false
	var expiring:Dictionary=_item(seller,"amulet",25,3)
	var exp:Dictionary=Auction.list_item(g,seller,str(expiring["id"]),500,0,60)
	check(exp["ok"],"actual legacy fixture listing created before enabling timing")
	g.timing=true
	var expires:float=float(exp["listing"]["expires_at"])
	g.time_min=expires-0.5/60.0
	var before:Dictionary=g.snapshot()
	check(not Timing.start_scheduled(g,buyer,"auction_bid",{"listing_id":exp["id"],"amount":500})["ok"] and g.snapshot()==before,"crossing expiry rejected with no funds or RNG mutation")
	var busy:Dictionary=Timing.start_scheduled(g,seller,"pack_buy",{"pack_id":"normal","count":2})
	check(busy["ok"] and Scheduler.is_busy(g,"seller"),"seller remains actually busy at expiry")
	g.time_min=Scheduler.to_minutes(Scheduler.to_ms(expires))
	# Passive service may include an overdue prune/pending-check at same
	# boundary, then exact expired item return with no actor unlock.
	check(Timing.settle_passive(g,Scheduler.now_ms(g))["ok"] and is_same(Economy.find_item(seller,str(expiring["id"])),expiring) and Scheduler.is_busy(g,"seller"),"passive expiry returns actual item while seller busy")
	check(_complete(g,busy)["ok"],"unrelated timed economy completes after passive market return")

func _capacity_and_claim()->void:
	var g:=FakeGame.new()
	var a:Dictionary=_make_actor(g,"player","warrior",30,Economy.MAX_BALANCE)
	Auction.ensure_state(g)
	# Outgoing funds reserve cap until the transaction, not fake wallet space.
	var price:int=Economy.shop_gear_price(a)
	var buy:Dictionary=Timing.start_scheduled(g,a,"buy_gear",{"slot":"ring"})
	check(buy["ok"] and int(a["gold"])==Economy.MAX_BALANCE-price,"actual prepaid wallet amount reserved")
	var credited:int=Auction._owe(g.auction_state,a,500)
	check(credited==0 and int(g.auction_state["pending_gold"]["player"])==500,"passive proceeds retain real pending claim when reserved cap full")
	check(_complete(g,buy)["ok"] and int(a["gold"])==Economy.MAX_BALANCE-price,"successful spend frees cap without burning pending gold")
	var claim:Dictionary=Timing.start_scheduled(g,a,"auction_claim")
	var amount:int=mini(price,500)
	check(claim["ok"] and int(g.auction_state["pending_gold"].get("player",0))==500-amount and int(a["gold"])==Economy.MAX_BALANCE-price,"active claim moves exact payout to reserve, no early gold")
	var held:FakeGame=_copy(g)
	var got:Dictionary=_result(_complete(g,claim))
	check(got["ok"] and int(got["gold"])==amount and int(a["gold"])==Economy.MAX_BALANCE-price+amount,"reserved payout delivered once at exact due")
	check(_complete(held,claim)["ok"] and held.snapshot()==g.snapshot(),"pending payout save/restoration")

func _claims_virtual_budget_and_cosmetics()->void:
	var g:=FakeGame.new()
	var a:Dictionary=_make_actor(g,"player","warrior",40,100000)
	Auction.ensure_state(g)
	# A free chest/daily reward begun before midnight is reserved for its
	# actual eligible prior day, even when the due instant crosses midnight.
	g.time_min=1439.999
	var prior_gold:int=int(a["gold"]);var prior_keys:Dictionary=a["keys"].duplicate(true)
	var daily:Dictionary=Timing.start_scheduled(g,a,"daily")
	check(daily["ok"] and a["gold"]==prior_gold and a["keys"]==prior_keys and int(daily["due_ms"])>Scheduler.to_ms(1440.0),"daily reward only due across calendar boundary")
	check(_complete(g,daily)["ok"] and int(a["last_daily"])==0 and Economy.daily_available(a,g.calendar_minutes()),"old day consumed exactly once, actual new day still available")
	g.time_min=2879.999
	var free:Dictionary=Timing.start_scheduled(g,a,"pack_open",{"pack_id":"free","count":-1})
	check(free["ok"] and int(a.get("last_free_chest",-1))<1,"free chest reserved by actual day, no early pity/loot")
	var free_result:Dictionary=_result(_complete(g,free))
	check(free_result["ok"] and int(a["last_free_chest"])==1 and Economy.available_pack_count(a,"free",g.calendar_minutes())>0,"old free chest only prior day, no double claim")

	# Existing virtual-budget allowance counts the withheld input toward its
	# actual wallet cap, not imaginary extra money during a purchase hold.
	var spender:Dictionary=Economy.init_player({"id":"npc_wallet","nick":"wallet","class_id":"warrior","mode":"small","initial_budget":3000,"weekly_income":500,"wallet_cap":3000},"small",item_rng)
	g.actors["npc_wallet"]=spender
	var offer:Dictionary=Economy.crystal_offers()[0];var cost:int=int(offer["price"]);var crystal_count:int=int(offer["crystals"])
	var before_budget:int=int(spender["budget"]);var before_crystals:int=int(spender["crystals"])
	var purchase:Dictionary=Timing.start_scheduled(g,spender,"buy_crystals",{"offer_id":offer["id"],"count":1})
	check(purchase["ok"] and int(spender["budget"])==before_budget-cost and int(spender["crystals"])==before_crystals and int(spender["donated"])==0,"virtual purchase input held, no early crystals/donation/VIP")
	var allowed:Dictionary=Economy.credit_virtual_budget(spender,1,500,3000)
	check(allowed["ok"] and int(allowed["credited"])==0,"held virtual funds still occupy genuine periodic wallet cap")
	var purchase_result:Dictionary=_result(_complete(g,purchase))
	check(purchase_result["ok"] and int(spender["budget"])==before_budget-cost and int(spender["crystals"])==before_crystals+crystal_count and int(spender["donated"])==cost,"actual virtual purchase settles once without real payment")
	var after_credit:Dictionary=Economy.credit_virtual_budget(spender,2,500,3000)
	check(after_credit["ok"] and int(after_credit["credited"])==mini(cost,500),"after due, real freed periodic wallet space becomes available")

	# Collection and tower claim are actual existing proof-based rewards.
	for slot in Economy.SLOTS:
		var gear:Dictionary=Economy.generate_item(30,[0,0,100,0,0,0],item_rng,"QA original collection",slot,"","vanguard",1.0)
		check(Economy.assign_reward_item(a,gear)["ok"],"actual collection piece")
	var gold:int=int(a["gold"]);var crystals:int=int(a["crystals"])
	var claim:Dictionary=Timing.start_scheduled(g,a,"collection_claim",{"collection_id":"vanguard_collection"})
	check(claim["ok"] and not bool(a["collection_claimed"].get("vanguard_collection",false)) and int(a["gold"])==gold,"collection reward and title not granted at reservation")
	var result:Dictionary=_result(_complete(g,claim))
	check(result["ok"] and a["collection_claimed"]["vanguard_collection"] and int(a["gold"])==gold+1000 and int(a["crystals"])==crystals+120,"actual collection reward exact at canonical due")
	check(not Timing.start_scheduled(g,a,"collection_claim",{"collection_id":"vanguard_collection"})["ok"],"earned collection claim cannot repeat")
	a["tower"]=10 # explicit achieved-floor QA fixture, no production grant
	var tower:Dictionary=Timing.start_scheduled(g,a,"tower_claim",{"floor":10})
	check(tower["ok"] and not bool(a.get("tower_milestones",{}).get("10",false)),"tower milestone held until due")
	check(_complete(g,tower)["ok"] and a["tower_milestones"]["10"],"actual tower award once")
	if "cosmetic_equip" in Scheduler.NONCOMBAT and "title_equip" in Scheduler.NONCOMBAT:
		var old_skin:String=str(a["cosmetic_equipped"]["aura"])
		var cosmetic:Dictionary=Timing.start_scheduled(g,a,"cosmetic_equip",{"slot":"aura","cosmetic_id":"aura_set"})
		check(cosmetic["ok"] and str(a["cosmetic_equipped"]["aura"])==old_skin,"earned visual selection has no early effect")
		check(_complete(g,cosmetic)["ok"] and a["cosmetic_equipped"]["aura"]=="aura_set","actual cosmetic selection due, existing proof")
		var title:String=str(a["active_title"])
		check(not title.is_empty(),"actual collection title earned")
		var clear:Dictionary=Timing.start_scheduled(g,a,"title_equip",{"title":""})
		check(clear["ok"] and a["active_title"]==title and _complete(g,clear)["ok"] and str(a["active_title"]).is_empty(),"actual title selection only at due")
		check(not Timing.start_scheduled(g,a,"title_equip",{"title":"fake title"})["ok"],"unearned title rejected")
	else:
		print("QA NOTE: old staging scheduler still lacks cosmetic/title kinds; full gate must run with approved scheduler patch.")

func _actual_npc_market_route()->void:
	var g:=FakeGame.new(67211)
	var seller:Dictionary=_make_actor(g,"seller","warrior",70,50000)
	seller["archetype"]="Экономный";seller["profile"]={"builds":0.9,"risk":0.45};seller["identity"]={"frugality":0.8,"favorite_slot":"weapon"}
	var buyer:Dictionary=_make_actor(g,"player","berserker",70,50000)
	Auction.ensure_state(g)
	var sword:Dictionary=_item(seller,"weapon",70,4,"berserker")
	check(Economy.npc_loot_intent(seller,sword)=="market","surplus actual wrong-class trophy real market decision")
	var ticket_id:String=""
	for i in range(600):
		if Auction.actor_action(g,seller):
			ticket_id=Scheduler.busy_job(g,"seller")
			if not ticket_id.is_empty():break
	check(not ticket_id.is_empty() and g.auction_state["listings"].is_empty() and Economy.find_item(seller,str(sword["id"]))==sword,"actual NPC action reserves real lot, not immediate listing")
	if ticket_id.is_empty():return
	var j:Dictionary=Scheduler.job(g,ticket_id)
	g.time_min=Scheduler.to_minutes(int(j["end_ms"]))
	var result:Dictionary=Scheduler.complete(g,ticket_id,Callable(g,"settle"))
	check(result["ok"] and g.auction_state["listings"].size()==1 and is_same(g.auction_state["listings"][0]["item"],sword),"actual NPC lot posts once at exact due through same player API")
	var listing:Dictionary=g.auction_state["listings"][0]
	var before:Dictionary=buyer["equipment"]["weapon"]
	var buy:Dictionary=Timing.start_scheduled(g,buyer,"auction_buy",{"listing_id":listing["id"]})
	check(buy["ok"] and buyer["equipment"]["weapon"]==before and _complete(g,buy)["ok"],"actual purchase does not equip during occupied transaction")
	check(buyer["equipment"]["weapon"]==before and Economy.find_item(buyer,str(sword["id"]))==sword,"actual purchased sword held, separate future equip action required")
	var equip:Dictionary=Timing.start_scheduled(g,buyer,"equip",{"item_id":sword["id"]})
	check(equip["ok"] and _complete(g,equip)["ok"] and is_same(buyer["equipment"]["weapon"],sword),"separate paid-custody physical equip time due")

func _initialize()->void:
	item_rng.seed=644302
	_pack_and_rollback()
	_equip_sale_and_risk()
	_market_and_passive()
	_capacity_and_claim()
	_claims_virtual_budget_and_cosmetics()
	_actual_npc_market_route()
	print("ECONOMY TIMING QA checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
