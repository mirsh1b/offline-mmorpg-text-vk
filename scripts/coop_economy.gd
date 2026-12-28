extends RefCounted
## Actor-aware co-op economy adapter. No client actor IDs, quotes, rewards,
## whole-save views, or fabricated market receipts. Game owns transactions.
const Timed=preload("res://scripts/economy_timing.gd")
const Auction=preload("res://scripts/auction.gd")
const Economy=preload("res://scripts/economy.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const COMMANDS=["pack_open","pack_buy","equip","quick_equip","unequip","upgrade","sell","sell_rarity","buy_gear","buy_crystals","daily","collection_claim","tower_claim","auction_list","auction_buy","auction_bid","auction_cancel","auction_claim","cosmetic_equip","title_equip"]
const MARKET_EVENTS_LIMIT=80
# Quote payload is bounded independently of a potentially very large bag.
# A missing/truncated quote disables that specific UI action; the owned
# inventory itself remains exactly the existing projection.
const MAX_ITEM_QUOTES=10000
# Emergency allowance only for retained, not-yet-durable actual custody.
# Real per-actor lot caps (5 seller/10 bidder) bound offline changes.
const MARKET_EVENTS_HARD_LIMIT=100
const OWN_FIELDS=["class_id","level","xp","rating","gold","crystals","budget","budget_mode","donated","vip","keys","pity","last_free_chest","free_chests_used","last_daily","total_packs","total_items","gold_earned","xp_earned","collections","collection_claimed","tower_milestones","titles","active_title","cosmetic_equipped","cosmetic_unlocks","cosmetic_achievements","progress","tower","activity_crystals_total"]
const PUBLIC_ITEM_FIELDS=["name","slot","level","rarity","main_stats","bonus_stats","stats","sell_price","upgrade","icon","source","affinity","special_affix","set_id","set_name","set_family","weapon_type","unique","special"]
const PUBLIC_LOT_FIELDS=["id","status","seller_id","seller_nick","bidder_id","bidder_nick","start_price","buy_now","highest_bid","listing_fee","created_at","expires_at"]
const HISTORY_FIELDS=["id","status","mode","item_id","item_name","slot","rarity","level","upgrade","unique","special","set_id","seller_id","seller_nick","buyer_id","buyer_nick","price","fee","listing_fee","time"]

static func _bad(error:String)->Dictionary:return {"ok":false,"error":error}
static func _shape(args:Dictionary,required:Dictionary,optional:Dictionary={})->bool:
	for k in required:
		if not args.has(k) or typeof(args[k])!=required[k]:return false
	for k in args:
		if not k in required and (not optional.has(k) or typeof(args[k])!=optional[k]):return false
		if args[k] is String and args[k].length()>256:return false
	return Worker.plain(args)
static func market_command(kind:String)->bool:return kind in Timed.MARKET_KINDS
static func quote_day(calendar:float)->int:return Economy.day_index(calendar)
static func valid_command(kind:String,args:Dictionary)->bool:
	if not kind in COMMANDS or not Timed.supported(kind):return false
	match kind:
		"pack_open","pack_buy":return _shape(args,{"pack_id":TYPE_STRING},{"count":TYPE_INT})
		"equip","upgrade","sell":return _shape(args,{"item_id":TYPE_STRING})
		"quick_equip","daily","auction_claim":return args.is_empty()
		"unequip","buy_gear":return _shape(args,{"slot":TYPE_STRING})
		"sell_rarity":
			if not _shape(args,{"rarity":TYPE_INT},{"item_ids":TYPE_ARRAY}):return false
			if args.has("item_ids"):
				if args["item_ids"].size()>Timed.MAX_UNITS:return false
				for id in args["item_ids"]:
					if not id is String or id.is_empty() or id.length()>256:return false
			return true
		"buy_crystals":return _shape(args,{"offer_id":TYPE_STRING},{"count":TYPE_INT})
		"collection_claim":return _shape(args,{"collection_id":TYPE_STRING})
		"tower_claim":return _shape(args,{"floor":TYPE_INT})
		"auction_list":return _shape(args,{"item_id":TYPE_STRING,"start_price":TYPE_INT},{"buy_now":TYPE_INT,"duration":TYPE_INT})
		"auction_buy","auction_cancel":return _shape(args,{"listing_id":TYPE_STRING})
		"auction_bid":return _shape(args,{"listing_id":TYPE_STRING,"amount":TYPE_INT})
		"cosmetic_equip":return _shape(args,{"slot":TYPE_STRING,"cosmetic_id":TYPE_STRING})
		"title_equip":return _shape(args,{},{"title":TYPE_STRING})
	return false
static func start(game,actor_id:String,kind:String,args:Dictionary)->Dictionary:
	# Session has authenticated actor_id and established its dispatch scope.
	# Every price, resource, target, capacity, escrow and reward is computed
	# by the existing actual timed service, never trusted from the network.
	if not game.coop_real_human(actor_id) or not game.coop_controls_actor(actor_id) or not valid_command(kind,args):return _bad("Действие экономики недоступно.")
	var actor:Dictionary=game.get_actor(actor_id)
	if actor.is_empty() or str(actor.get("id",""))!=actor_id:return _bad("Герой недоступен.")
	return game.activity_start_economy(actor,kind,args)
static func rollback(game,job_id:String,kind:String)->bool:
	# Unlike plain Scheduler rollback, this also returns actual currency,
	# keys, incoming claim and the ownership hold marker.
	return Timed.supported(kind) and Timed.rollback_scheduled_start(game,job_id)
static func _pick(data:Dictionary,fields:Array)->Dictionary:
	var out:Dictionary={}
	for k in fields:
		if data.has(k):
			var value:Variant=data[k]
			out[k]=value.duplicate(true) if value is Array or value is Dictionary else value
	return out
static func _owned(actor:Dictionary)->Dictionary:
	var id:String=str(actor.get("id",""))
	var seen:Dictionary={};var bag:Array=[];var gear:Dictionary={}
	if not actor.get("inventory") is Array or not actor.get("equipment") is Dictionary:return {}
	for item in actor["inventory"]:
		if not item is Dictionary or item.get("owner_id")!=id or not item.get("id") is String or item["id"].is_empty() or seen.has(item["id"]) or not Worker.plain(item):return {}
		seen[item["id"]]=true;bag.append(item.duplicate(true))
	for slot in actor["equipment"]:
		var item:Variant=actor["equipment"][slot]
		if not item is Dictionary:return {}
		if item.is_empty():gear[slot]={};continue
		if item.get("owner_id")!=id or not item.get("id") is String or item["id"].is_empty() or seen.has(item["id"]) or not Worker.plain(item):return {}
		seen[item["id"]]=true;gear[slot]=item.duplicate(true)
	return {"inventory":bag,"equipment":gear}
static func _cap_reward(actor:Dictionary,reward:Dictionary)->bool:
	for k in ["gold","crystals"]:
		if int(actor.get(k,0))>Economy.MAX_BALANCE-int(reward.get(k,0)):return false
	for k in reward.get("keys",{}):
		if int(actor.get("keys",{}).get(k,0))>Economy.MAX_KEYS-int(reward["keys"][k]):return false
	return true

static func _catalog_quotes(actor:Dictionary,calendar:float)->Dictionary:
	# The actual current actor is read only. The cosmetic catalogue refreshes
	# cached entitlement fields, so call it on a detached copy of exactly the
	# needed real evidence, never the canonical actor or gameplay RNG.
	if not is_finite(calendar) or calendar<0.0:return {}
	for k in ["gold","crystals","donated"]:
		if not actor.get(k) is int or int(actor[k])<0 or int(actor[k])>Economy.MAX_BALANCE:return {}
	if not actor.get("budget") is int or int(actor["budget"])< -1 or int(actor["budget"])>Economy.MAX_BALANCE or not actor.get("keys") is Dictionary:return {}
	for key in actor["keys"]:
		if not actor["keys"][key] is int or int(actor["keys"][key])<0 or int(actor["keys"][key])>Economy.MAX_KEYS:return {}
	var upgrades:Dictionary={};var total:int=0
	for item in actor.get("inventory",[])+actor.get("equipment",{}).values():
		if item.is_empty():continue
		total+=1
		if upgrades.size()>=MAX_ITEM_QUOTES:continue
		var cost:int=Economy.upgrade_cost(item);var chance:float=Economy.upgrade_chance(item)
		upgrades[item["id"]]={"rank":int(item.get("upgrade",0)),"cost":cost,"chance":chance}
	var packs:Array=[]
	for row in Economy.pack_catalog():
		var id:String=str(row["id"]);var currency:String=str(row["currency"])
		var available:int=Economy.available_pack_count(actor,id,calendar)
		var open_max:int=mini(available,mini(Timed.MAX_UNITS,maxi(0,Economy.MAX_BALANCE-int(actor.get("item_seq",0)))))
		var buy_max:int=0
		if id!="free" and currency in ["gold","crystals"]:
			var price:int=int(row["price"]);var room:int=maxi(0,Economy.MAX_KEYS-int(actor.get("keys",{}).get(id,0)))
			if price>0:buy_max=mini(room,mini(Economy.MAX_PURCHASE_COUNT,floori(float(int(actor.get(currency,0)))/float(price))))
		var shown:Dictionary=_pick(row,["id","name","currency","price","description","pity_threshold","pity_rarity"])
		shown["available"]=available;shown["open_max"]=open_max;shown["buy_max"]=maxi(0,buy_max);shown["weights"]=Economy.effective_pack_weights(actor,id);shown["pity"]=int(actor.get("pity",{}).get(id,0));packs.append(shown)
	var crystals:Array=[]
	for row in Economy.crystal_offers():
		if row.get("virtual_only")!=true:continue
		var price:int=int(row["price"]);var amount:int=int(row["crystals"]);var max_count:int=100
		if price<=0 or amount<=0:continue
		var budget:int=int(actor.get("budget",0))
		if budget!=-1 or actor.get("budget_mode","")!="sandbox":max_count=mini(max_count,maxi(0,floori(float(budget)/float(price))))
		max_count=mini(max_count,maxi(0,floori(float(Economy.MAX_BALANCE-int(actor.get("crystals",0)))/float(amount))))
		max_count=mini(max_count,maxi(0,floori(float(Economy.MAX_BALANCE-int(actor.get("donated",0)))/float(price))))
		var shown:Dictionary=_pick(row,["id","name","price","crystals","bonus_percent","virtual_only"]);shown["max_count"]=max_count;crystals.append(shown)
	var benefits:Dictionary=Economy.vip_benefits(int(actor.get("vip",0)))
	var daily_reward:Dictionary={"gold":mini(int(benefits["daily_gold"]),Economy.MAX_BALANCE-int(actor.get("gold",0))),"crystals":mini(int(benefits["daily_crystals"]),Economy.MAX_BALANCE-int(actor.get("crystals",0))),"keys":{}}
	for key in ["normal","elite","legendary"]:
		daily_reward["keys"][key]=mini(int(benefits["daily_"+key+"_keys"]),Economy.MAX_KEYS-int(actor.get("keys",{}).get(key,0)))
	var collections:Array=Economy.collection_catalog(actor)
	var tower:Array=Economy.tower_milestone_catalog(actor)
	for rows in [collections,tower]:
		for row in rows:row["can_claim_now"]=bool(row.get("can_claim",false)) and _cap_reward(actor,row["rewards"])
	var cosmetic_evidence:Dictionary=_pick(actor,["cosmetic_equipped","cosmetic_unlocks","cosmetic_achievements","season_history","metrics","donated","level","progress","tower","collections","collection_claimed"])
	var cosmetics:Array=[]
	for row in Economy.cosmetics_catalog(cosmetic_evidence):
		# Public catalogue + this hero's actual entitlement and selected
		# state; no raw achievement receipts, other actor or account data.
		cosmetics.append(_pick(row,["id","slot","name","style","color","requirement","description","unlocked","equipped"]))
	return {"day":Economy.day_index(calendar),"gear_buy_available":int(actor.get("item_seq",0))<Economy.MAX_BALANCE,"upgrade_quotes":upgrades,"upgrade_quotes_complete":upgrades.size()==total,"packs":packs,"crystal_offers":crystals,"daily":{"available":Economy.daily_available(actor,calendar),"reward":daily_reward},"collections":collections,"tower_rewards":tower,"cosmetics":cosmetics}

static func own_projection(actor:Dictionary,market:Dictionary,calendar:float=-1.0)->Dictionary:
	var actor_id:String=str(actor.get("id",""));var items:Dictionary=_owned(actor)
	if actor_id.is_empty() or items.is_empty():return {}
	var view:Dictionary=_pick(actor,OWN_FIELDS)
	view["actor_id"]=actor_id;view["inventory"]=items["inventory"];view["equipment"]=items["equipment"]
	view["gear_score"]=Economy.gear_score(actor)
	view["shop_gear_price"]=Economy.shop_gear_price(actor)
	view["shop_catalog"]=Economy.shop_catalog(actor)
	view["pending_gold"]=int(market.get("pending_gold",{}).get(actor_id,0))
	# The exact frozen calendar is supplied by the existing snapshot
	# coordinator. Legacy/missing clock => no price/eligibility projection.
	var quotes:Dictionary=_catalog_quotes(actor,calendar)
	if not quotes.is_empty():view["action_quotes"]=quotes
	return view if Worker.plain(view) else {}
static func own_view(game,actor_id:String)->Dictionary:
	if not game.coop_real_human(actor_id):return {}
	return own_projection(game.get_actor(actor_id),game.auction_state,float(game.calendar_minutes()))
static func own_history(state:Dictionary,actor_id:String)->Array:
	var history:Array=[];var rows:Array=state.get("history",[])
	for i in range(rows.size()-1,-1,-1):
		var row:Variant=rows[i]
		if row is Dictionary and (row.get("seller_id")==actor_id or row.get("buyer_id")==actor_id):
			history.append(_pick(row,HISTORY_FIELDS))
			if history.size()>=100:break
	return history
static func frozen_views(snapshot:Dictionary)->Dictionary:
	# Called with the exact captured save state BEFORE the actual writer.
	# Only after its verified atomic commit can Session publish this copy.
	var views:Dictionary={};var state:Dictionary=snapshot.get("auction_state",{})
	var calendar:float=-1.0
	if snapshot.has("time_min") and snapshot.has("clock_origin_min"):calendar=float(snapshot["time_min"])+float(snapshot["clock_origin_min"])
	for actor in snapshot.get("peer_actors",[]):
		var aid:String=str(actor.get("id",""));var value:Dictionary=own_projection(actor,state,calendar)
		if not value.is_empty():views[aid]={"economy":value,"history":own_history(state,aid)}
	return views
static func _lot_view(game,lot:Dictionary)->Dictionary:
	var out:Dictionary=_pick(lot,PUBLIC_LOT_FIELDS)
	# Public listing item display is not a private owner's inventory or
	# provenance ledger. Strip internal origin/ownership metadata.
	var item:Dictionary=_pick(lot.get("item",{}),PUBLIC_ITEM_FIELDS)
	# Physical item IDs themselves encode original owner; listing ID is the only public command key.
	out["item"]=item
	out["remaining"]=maxf(0.0,float(lot.get("expires_at",0))-float(game.time_min))
	out["next_bid"]=Auction._next_bid(lot)
	return out
static func _market_quoter(game,actor_id:String,confirmed:Dictionary)->Dictionary:
	# Quote inputs are two views of the SAME current peer custody: the
	# confirmed exact own snapshot and live canonical actor. If a pending
	# settlement or intervening change separates them, no actionable quote.
	var actor:Dictionary=game.get_actor(actor_id);var own:Dictionary=confirmed.get("economy",{});var state:Dictionary=game.auction_state
	if actor.is_empty() or own.get("actor_id")!=actor_id or not actor.get("gold") is int or actor.get("gold")!=own.get("gold") or actor.get("inventory")!=own.get("inventory") or actor.get("equipment")!=own.get("equipment"):return {}
	if not state.get("listings") is Array or not state.get("pending_gold") is Dictionary or int(state["pending_gold"].get(actor_id,0))!=int(own.get("pending_gold",0)):return {}
	var data:Dictionary=game.activity_data
	if data.get("busy",{}).has(actor_id) or data.get("defense_busy",{}).has(actor_id) or game.actor_in_manual_battle(actor_id) or actor.has(Timed.MARKER):return {}
	var reserved:Dictionary={};var pending_lists:int=0
	# Read exact actual jobs; DO NOT call Scheduler.ensure_data or Auction.ensure_state.
	for job in data.get("jobs",{}).values():
		var context:Dictionary=job.get("context",{})
		if context.get("adapter")!=Timed.ADAPTER:continue
		if context.get("kind")=="auction_list":pending_lists+=1
		var id:String=str(context.get("lot",{}).get("id",""))
		if not id.is_empty():reserved[id]=true
	var now_ms:int=Scheduler.now_ms(game)
	var owed:int=int(state["pending_gold"].get(actor_id,0))
	var seller_count:int=Auction._count_seller(state,actor_id);var bidder_count:int=Auction._count_bidder(state,actor_id)
	var list_ok:bool=owed==0 and state["listings"].size()+pending_lists<Auction.MAX_LISTINGS and seller_count<Auction.MAX_PER_SELLER and int(state.get("next_id",0))>=1 and int(state.get("next_id",0))<Economy.MAX_BALANCE
	# Find the exact highest affordable ask using the real host fee function,
	# not a second client price formula. The guest chooses its own ask.
	var low:int=1;var high:int=Auction.MAX_PRICE;var max_start:int=0
	while low<=high:
		var middle:int=(low+high)/2
		if Auction.listing_fee(middle)<=int(actor["gold"]):max_start=middle;low=middle+1
		else:high=middle-1
	list_ok=list_ok and max_start>0
	var list_ids:Array=[];var scanned:int=0
	for item in actor.get("inventory",[]):
		scanned+=1
		if scanned>MAX_ITEM_QUOTES:break
		if not list_ok or not item is Dictionary or item.get("owner_id")!=actor_id or not item.get("id") is String:continue
		if item.has("auction_last_trade_at") and float(game.time_min)-float(item["auction_last_trade_at"])<Auction.RELIST_COOLDOWN:continue
		list_ids.append(item["id"])
	var listing:Dictionary={"allowed":list_ok,"item_ids":list_ids,"complete":actor.get("inventory",[]).size()<=MAX_ITEM_QUOTES,"seller_count":seller_count,"seller_limit":Auction.MAX_PER_SELLER,"min_duration":Auction.MIN_DURATION,"max_duration":Auction.MAX_DURATION,"max_price":Auction.MAX_PRICE,"max_start_price":max_start,"fee_min":Auction.listing_fee(1),"fee_per_10000":Auction.listing_fee(10000),"fee_rounding":"ceil"}
	return {"wallet":int(actor["gold"]),"owed":owed,"actor":actor,"reserved":reserved,"now_ms":now_ms,"bidder_count":bidder_count,"listing":listing,"claim_gold":mini(owed,maxi(0,Economy.MAX_BALANCE-int(actor["gold"])))}

static func _lot_quote(game,lot:Dictionary,actor_id:String,q:Dictionary)->Dictionary:
	var expires_ms:int=Scheduler.to_ms(float(lot.get("expires_at",0)))
	var out:Dictionary={"expires_ms":expires_ms,"can_bid":false,"can_buy":false,"can_cancel":false,"bid_min":0,"bid_max":0,"bid_credit":0,"buy_cost":0}
	if q.is_empty() or q["reserved"].has(lot.get("id","")) or int(q["now_ms"])+1000>=expires_ms:return out
	var seller_id:String=str(lot.get("seller_id",""));var old_id:String=str(lot.get("bidder_id",""));var high:int=int(lot.get("highest_bid",0));var buy:int=int(lot.get("buy_now",0))
	var held:Dictionary=lot.get("item",{})
	if not Auction._valid_wallet(game.get_actor(seller_id)) or held.is_empty() or held.get("owner_id")!=Auction._escrow_id(str(lot["id"])) or (high>0 and not Auction._valid_wallet(game.get_actor(old_id))):return out
	if seller_id==actor_id:
		out["can_cancel"]=high==0
		return out
	if int(q["owed"])>0:return out
	var credit:int=high if old_id==actor_id else 0
	var min_bid:int=Auction._next_bid(lot)
	var max_bid:int=mini(Auction.MAX_PRICE,int(q["wallet"])+credit)
	if buy>0:max_bid=mini(max_bid,buy-1)
	out["bid_min"]=min_bid;out["bid_max"]=maxi(0,max_bid);out["bid_credit"]=credit
	out["can_bid"]=(old_id==actor_id or int(q["bidder_count"])<Auction.MAX_PER_BIDDER) and min_bid<=max_bid
	out["buy_cost"]=buy-credit if buy>0 else 0
	out["can_buy"]=buy>0 and int(out["buy_cost"])>=0 and int(out["buy_cost"])<=int(q["wallet"]) and not Economy._has_owned_id(q["actor"],str(held.get("id","")))
	return out

static func market_view(game,actor_id:String,confirmed:Dictionary)->Dictionary:
	if not game.coop_real_human(actor_id) or confirmed.get("economy",{}).get("actor_id")!=actor_id:return {}
	# Public asking/bid state is live authoritative market data. Personal
	# wallet/history are from the verified host committed generation only.
	var state:Dictionary=game.auction_state
	var lots:Array=[];var q:Dictionary=_market_quoter(game,actor_id,confirmed)
	for lot in state.get("listings",[]):
		if lot is Dictionary and Auction._active(lot) and not Auction._is_expired(game,lot):
			var public_lot:Dictionary=_lot_view(game,lot)
			public_lot["quote"]=_lot_quote(game,lot,actor_id,q)
			lots.append(public_lot)
			if lots.size()>=Auction.MAX_LISTINGS:break
	lots.sort_custom(func(a,b):return float(a["created_at"])>float(b["created_at"]))
	var view={"actor_id":actor_id,"lots":lots,"history":confirmed.get("history",[]).duplicate(true),"pending_gold":int(confirmed["economy"].get("pending_gold",0)),"quote_world_ms":Scheduler.now_ms(game),"quote_ready":not q.is_empty(),"listing_quote":q.get("listing",{}),"claim_gold":int(q.get("claim_gold",0))}
	return view if Worker.plain(view) else {}
# Wire-only proof of the specific terms the guest actually received.  The
# server recomputes this against canonical live authority before reservation.
# No client-provided prices, item fields, actor IDs or rewards reach Timed.
static func _quote_row(own:Dictionary,key:String,id:Variant,id_key:String="id")->Dictionary:
	for row in own.get("action_quotes",{}).get(key,[]):
		if row is Dictionary and row.get(id_key)==id:return row
	return {}
static func _quote_item(own:Dictionary,id:String,bag_only:bool=false)->Dictionary:
	for item in own.get("inventory",[]):
		if item.get("id")==id and item.get("owner_id")==own.get("actor_id"):return item
	if not bag_only:
		for item in own.get("equipment",{}).values():
			if item.get("id")==id and item.get("owner_id")==own.get("actor_id"):return item
	return {}
static func quote_digest(action:String,args:Dictionary,own:Dictionary,market:Dictionary={})->String:
	if not valid_command(action,args) or not own.get("actor_id") is String or own["actor_id"].is_empty():return ""
	var q:Dictionary=own.get("action_quotes",{});var terms:Array=[]
	match action:
		"equip","upgrade","sell":
			var id:String=args["item_id"];var item:Dictionary=_quote_item(own,id,action!="upgrade")
			if item.is_empty():return ""
			terms=[item]
			if action=="equip":terms.append_array([own.get("class_id"),own.get("level"),own.get("equipment",{}).get(item.get("slot"),{})])
			if action=="upgrade":
				var upgrade:Dictionary=q.get("upgrade_quotes",{}).get(id,{})
				if upgrade.is_empty():return ""
				terms.append_array([upgrade,own.get("gold")])
			if action=="sell":terms.append(own.get("gold"))
		"quick_equip":terms=[own.get("class_id"),own.get("level"),own.get("inventory"),own.get("equipment")]
		"unequip":
			var item:Dictionary=own.get("equipment",{}).get(args["slot"],{})
			if item.is_empty():return ""
			terms=[item]
		"sell_rarity":
			# An explicit user-selected batch, never newly arrived items.
			if not args.get("item_ids") is Array or args["item_ids"].is_empty():return ""
			var items:Array=[];var seen:Dictionary={};var index:Dictionary={}
			for item in own.get("inventory",[]):
				if item.get("owner_id")==own["actor_id"]:index[item["id"]]=item
			for id in args["item_ids"]:
				var item:Dictionary=index.get(id,{})
				if item.is_empty() or item.get("rarity")!=args["rarity"] or seen.has(id):return ""
				seen[id]=true;items.append(item)
			terms=[items,own.get("gold")]
		"buy_gear":
			var product:Dictionary={}
			for row in own.get("shop_catalog",[]):
				if row.get("slot")==args["slot"]:product=row;break
			if product.is_empty() or q.get("gear_buy_available")!=true:return ""
			terms=[product,own.get("level"),own.get("class_id"),own.get("gold")]
		"pack_buy","pack_open":
			var row:Dictionary=_quote_row(own,"packs",args["pack_id"])
			if row.is_empty():return ""
			if action=="pack_buy":terms=[row.get("price"),row.get("currency"),row.get("buy_max"),own.get(row.get("currency",""))]
			else:
				terms=[row.get("open_max"),row.get("weights"),row.get("pity"),own.get("level"),own.get("class_id")]
				if args["pack_id"]=="free":terms.append(q.get("day"))
		"buy_crystals":
			var row:Dictionary=_quote_row(own,"crystal_offers",args["offer_id"])
			if row.is_empty() or row.get("virtual_only")!=true:return ""
			terms=[row,own.get("budget"),own.get("crystals"),own.get("donated")]
		"daily":
			if q.get("daily",{}).get("available")!=true:return ""
			terms=[q.get("day"),q["daily"]]
		"collection_claim","tower_claim":
			var row:Dictionary=_quote_row(own,"collections",args["collection_id"]) if action=="collection_claim" else _quote_row(own,"tower_rewards",args["floor"],"floor")
			if row.is_empty() or row.get("can_claim_now")!=true:return ""
			terms=[row]
		"cosmetic_equip":
			var row:Dictionary=_quote_row(own,"cosmetics",args["cosmetic_id"])
			if row.is_empty() or row.get("unlocked")!=true or row.get("slot")!=args["slot"]:return ""
			terms=[row]
		"title_equip":terms=[own.get("titles"),own.get("active_title")]
		_:
			if not action in Timed.MARKET_KINDS or market.get("actor_id")!=own["actor_id"] or market.get("quote_ready")!=true:return ""
			if action=="auction_claim":terms=[market.get("claim_gold"),own.get("pending_gold"),own.get("gold")]
			elif action=="auction_list":
				var listing:Dictionary=market.get("listing_quote",{});var item:Dictionary=_quote_item(own,args["item_id"],true)
				if item.is_empty() or not args["item_id"] in listing.get("item_ids",[]):return ""
				terms=[item,_pick(listing,["allowed","seller_count","seller_limit","min_duration","max_duration","max_price","max_start_price","fee_min","fee_per_10000","fee_rounding"]),own.get("gold")]
			else:
				var lot:Dictionary={}
				for row in market.get("lots",[]):
					if row.get("id")==args["listing_id"]:lot=row;break
				if lot.is_empty():return ""
				var fields:Array=PUBLIC_LOT_FIELDS+["item","next_bid","quote"]
				terms=[_pick(lot,fields),own.get("gold")]
	# No elapsed milliseconds or remaining-time counters in the proof. Real
	# expiry, reservations and daily/free-day changes still invalidate terms.
	return Worker.digest([own["actor_id"],action,args,terms])
static func live_quote_digest(game,actor_id:String,action:String,args:Dictionary,confirmed:Dictionary)->String:
	if not game.coop_real_human(actor_id):return ""
	var live:Dictionary=own_view(game,actor_id)
	if live.is_empty():return ""
	var market:Dictionary={}
	if action in Timed.MARKET_KINDS:
		# An exact current committed wallet is mandatory. Recompute just the
		# requested lot; do not generate or scan the public catalogue twice.
		var q:Dictionary=_market_quoter(game,actor_id,confirmed)
		if q.is_empty():return ""
		market={"actor_id":actor_id,"quote_ready":true,"listing_quote":q["listing"],"claim_gold":q["claim_gold"],"lots":[]}
		if args.has("listing_id"):
			var lot:Dictionary=_actual_lot(game.auction_state,args["listing_id"])
			if lot.is_empty() or not Auction._active(lot) or Auction._is_expired(game,lot):return ""
			var public_lot:Dictionary=_lot_view(game,lot);public_lot["quote"]=_lot_quote(game,lot,actor_id,q)
			market["lots"].append(public_lot)
	return quote_digest(action,args,live,market)

static func _actual_lot(state:Dictionary,lot_id:String)->Dictionary:
	for lot in state.get("listings",[]):
		if lot is Dictionary and lot.get("id")==lot_id:return lot
	return {}
static func _snapshot(game,actor_id:String,lot_ids:Array,item_ids:Array)->Dictionary:
	var actor:Dictionary=game.get_actor(actor_id);var state:Dictionary=game.auction_state
	if actor.is_empty():return {}
	var lots:Dictionary={};var held:Dictionary={};var terminal:Dictionary={}
	for id in lot_ids:
		var lot:Dictionary=_actual_lot(state,id)
		if not lot.is_empty():
			lots[id]={"id":id,"status":lot.get("status",""),"seller_id":lot.get("seller_id",""),"bidder_id":lot.get("bidder_id",""),"highest_bid":int(lot.get("highest_bid",0)),"item_id":lot.get("item",{}).get("id",""),"item_owner":lot.get("item",{}).get("owner_id","")}
		for row in state.get("history",[]):
			if row is Dictionary and row.get("id")==id and (row.get("seller_id")==actor_id or row.get("buyer_id")==actor_id):terminal[id]=_pick(row,HISTORY_FIELDS)
	for id in item_ids:
		var item:Dictionary=Economy.find_item(actor,id)
		if not item.is_empty():held[id]={"id":id,"owner_id":str(item.get("owner_id","")),"digest":Worker.digest(item)}
	return {"gold":int(actor.get("gold",0)),"pending_gold":int(state.get("pending_gold",{}).get(actor_id,0)),"lots":lots,"held":held,"terminal":terminal}
static func _capture(game,targets:Dictionary)->Dictionary:
	var out:Dictionary={}
	for aid in targets:
		var scope:Dictionary=targets[aid]
		var lot_ids:Array=scope.get("lot_ids",[]);var item_ids:Array=scope.get("item_ids",[])
		lot_ids.sort();item_ids.sort()
		var value:Dictionary=_snapshot(game,aid,lot_ids,item_ids)
		if not value.is_empty():out[aid]={"lot_ids":lot_ids,"item_ids":item_ids,"value":value}
	return out
static func _add(targets:Dictionary,aid:String,lot:Dictionary={})->void:
	if not targets.has(aid):targets[aid]={"lot_ids":[],"item_ids":[]}
	if lot.is_empty():return
	var id:String=str(lot.get("id",""));var iid:String=str(lot.get("item",{}).get("id",""))
	if not id.is_empty() and not id in targets[aid]["lot_ids"]:targets[aid]["lot_ids"].append(id)
	if not iid.is_empty() and not iid in targets[aid]["item_ids"]:targets[aid]["item_ids"].append(iid)
static func capture_active(game,packet:Dictionary)->Dictionary:
	# Exact real market packet before successful TimedEconomy settlement.
	# Direct peer initiator already has its own canonical action receipt;
	# only actual other peer counterparties need this additional proof.
	var kind:String=str(packet.get("kind",""))
	if not game._coop_v5 or game.coop_accounts.is_empty() or not kind in ["auction_buy","auction_bid","auction_cancel"]:return {}
	var ctx:Dictionary=packet.get("context",{});var initiator:String=str(ctx.get("actor_id",""))
	var lot:Dictionary=_actual_lot(game.auction_state,str(ctx.get("args",{}).get("listing_id","")))
	if lot.is_empty():return {}
	var targets:Dictionary={}
	for aid in [str(lot.get("seller_id","")),str(lot.get("bidder_id",""))]:
		if aid!=initiator and game.coop_real_human(aid):_add(targets,aid,lot)
	return _capture(game,targets)
static func capture_passive(game,at_ms:int)->Dictionary:
	if not game._coop_v5 or game.coop_accounts.is_empty():return {}
	var state:Dictionary=game.auction_state;var targets:Dictionary={}
	if Scheduler.to_ms(float(state.get("next_pending_check",0)))<=at_ms:
		for aid in game.coop_accounts:
			if int(state.get("pending_gold",{}).get(aid,0))>0:_add(targets,aid)
	for lot in state.get("listings",[]):
		if not lot is Dictionary or not Auction._active(lot) or Scheduler.to_ms(float(lot.get("expires_at",0)))>at_ms:continue
		for aid in [str(lot.get("seller_id","")),str(lot.get("bidder_id",""))]:
			if game.coop_real_human(aid):_add(targets,aid,lot)
	return _capture(game,targets)
static func _custody_changed(before:Dictionary,after:Dictionary,aid:String)->bool:
	for k in ["gold","pending_gold","held","terminal"]:
		if before[k]!=after[k]:return true
	var ids:Dictionary={}
	for id in before["lots"]:ids[id]=true
	for id in after["lots"]:ids[id]=true
	for id in ids:
		var old:Dictionary=before["lots"].get(id,{});var current:Dictionary=after["lots"].get(id,{})
		if old.is_empty()!=current.is_empty():return true
		if old.get("status")!=current.get("status") or old.get("item_owner")!=current.get("item_owner"):return true
		if (old.get("bidder_id")==aid)!=(current.get("bidder_id")==aid):return true
	# A seller-only public highest-bid update is live public market data,
	# not an own asset/payment transaction requiring a new disk write.
	return false
static func actual_deltas(game,before:Dictionary)->Array:
	var changes:Array=[]
	for aid in before:
		if not game.coop_real_human(aid):continue
		var b:Dictionary=before[aid]
		var after:Dictionary=_snapshot(game,aid,b["lot_ids"],b["item_ids"])
		if not after.is_empty() and _custody_changed(b["value"],after,aid):
			changes.append({"actor_id":aid,"before":b["value"].duplicate(true),"after":after})
	return changes
static func event_id(source:String,at_ms:int,aid:String,job_id:String)->String:
	return "market:%s:%d:%s:%s"%[source,at_ms,aid,job_id]
static func market_event(delta:Dictionary,source:String,at_ms:int,canonical:Dictionary={})->Dictionary:
	if not source in ["active","passive"] or not delta.get("actor_id") is String or not delta.get("before") is Dictionary or not delta.get("after") is Dictionary or delta["before"]==delta["after"]:return {}
	if source=="active" and (canonical.size()!=5 or canonical.get("end_ms")!=at_ms or not canonical.get("kind") in Timed.MARKET_KINDS):return {}
	if source=="passive" and not canonical.is_empty():return {}
	var receipt={"id":event_id(source,at_ms,delta["actor_id"],str(canonical.get("id",""))),"actor_id":delta["actor_id"],"source":source,"at_ms":at_ms,"canonical":canonical.duplicate(true),"before":delta["before"].duplicate(true),"after":delta["after"].duplicate(true)}
	receipt["digest"]=Worker.digest(receipt)
	return receipt if not str(receipt["digest"]).is_empty() else {}
static func _hex(value:Variant,length:int)->bool:
	if not value is String or value.length()!=length:return false
	for c in value:
		if not c in "0123456789abcdef":return false
	return true
static func _snapshot_valid(v:Variant,aid:String)->bool:
	if not v is Dictionary or v.size()!=5 or not v.get("gold") is int or int(v["gold"])<0 or int(v["gold"])>Economy.MAX_BALANCE or not v.get("pending_gold") is int or int(v["pending_gold"])<0 or not v.get("lots") is Dictionary or not v.get("held") is Dictionary or not v.get("terminal") is Dictionary:return false
	for id in v["held"]:
		var item:Variant=v["held"][id]
		if not item is Dictionary or item.size()!=3 or item.get("id")!=id or item.get("owner_id")!=aid or not _hex(item.get("digest"),64):return false
	for id in v["lots"]:
		var lot:Variant=v["lots"][id]
		if not lot is Dictionary or lot.size()!=7 or lot.get("id")!=id or not lot.get("status") is String or not lot.get("seller_id") is String or not lot.get("bidder_id") is String or not lot.get("highest_bid") is int or int(lot["highest_bid"])<0 or not lot.get("item_id") is String or not lot.get("item_owner") is String:return false
		if not lot["status"] in ["active","blocked"] or str(id).is_empty() or lot["seller_id"].is_empty() or lot["item_id"].is_empty() or lot["item_owner"]!=Auction._escrow_id(str(id)) or (int(lot["highest_bid"])>0)!=(not lot["bidder_id"].is_empty()):return false
	for id in v["terminal"]:
		var row:Variant=v["terminal"][id]
		if not row is Dictionary or row.get("id")!=id or (row.get("seller_id")!=aid and row.get("buyer_id")!=aid):return false
		if row.size()!=HISTORY_FIELDS.size():return false
		for k in row:
			if not k in HISTORY_FIELDS:return false
		for k in ["id","status","mode","item_id","item_name","slot","set_id","seller_id","seller_nick","buyer_id","buyer_nick"]:
			if not row.get(k) is String:return false
		for k in ["rarity","level","upgrade","price","fee","listing_fee"]:
			if not row.get(k) is int or int(row[k])<0:return false
		for k in ["unique","special"]:
			if not row.get(k) is bool:return false
		if not row.get("time") is float and not row.get("time") is int:return false
		if not is_finite(float(row["time"])) or float(row["time"])<0.0:return false
	return Worker.plain(v)
static func _scope_valid(before:Dictionary,after:Dictionary,aid:String)->bool:
	var all_lots:Dictionary={};var related:Dictionary={};var items:Dictionary={}
	for snapshot in [before,after]:
		for id in snapshot["lots"]:
			var lot:Dictionary=snapshot["lots"][id]
			all_lots[id]=true;items[lot["item_id"]]=true
			if lot["seller_id"]==aid or lot["bidder_id"]==aid:related[id]=true
		for id in snapshot["terminal"]:
			var row:Dictionary=snapshot["terminal"][id]
			all_lots[id]=true;related[id]=true;items[str(row.get("item_id",""))]=true
	for id in all_lots:
		if not related.has(id):return false
	for snapshot in [before,after]:
		for id in snapshot["held"]:
			if not items.has(id):return false
	if all_lots.is_empty():
		# Actual passive claim only moves claim into wallet; no free gold.
		return before["held"].is_empty() and after["held"].is_empty() and int(after["gold"])>=int(before["gold"]) and int(after["pending_gold"])<=int(before["pending_gold"]) and int(after["gold"])-int(before["gold"])==int(before["pending_gold"])-int(after["pending_gold"])
	return true
static func valid_market_event(e:Variant,aid:String,activity:Dictionary,clock_ms:int)->bool:
	if not e is Dictionary or e.size()!=8 or e.get("actor_id")!=aid or not e.get("source") in ["active","passive"] or not e.get("at_ms") is int or int(e["at_ms"])<0 or int(e["at_ms"])>clock_ms or not e.get("canonical") is Dictionary or not _snapshot_valid(e.get("before"),aid) or not _snapshot_valid(e.get("after"),aid) or e["before"]==e["after"] or not _hex(e.get("digest"),64):return false
	if not _scope_valid(e["before"],e["after"],aid):return false
	var copy:Dictionary=e.duplicate(true);copy.erase("digest")
	if Worker.digest(copy)!=e["digest"]:return false
	var source:String=e["source"];var canonical:Dictionary=e["canonical"];var at:int=e["at_ms"]
	if e.get("id")!=event_id(source,at,aid,str(canonical.get("id",""))):return false
	if source=="passive":return canonical.is_empty()
	if e["before"]["lots"].is_empty() and e["after"]["lots"].is_empty() and e["before"]["terminal"].is_empty() and e["after"]["terminal"].is_empty():return false
	if canonical.size()!=5 or canonical.get("end_ms")!=at or not canonical.get("kind") in Timed.MARKET_KINDS or not canonical.get("seq") is int or int(canonical["seq"])<1 or canonical.get("id")!="activity_job:%d"%int(canonical["seq"]) or not _hex(canonical.get("digest"),64):return false
	var rows:Variant=activity.get("receipts",[])
	if not rows is Array:return false
	var matching:Array=[]
	for row in rows:
		if row is Dictionary and row.get("id")==canonical["id"]:matching.append(row)
	if not matching.is_empty():return matching==[canonical]
	if rows.size()!=1024 or not rows[0] is Dictionary or not activity.get("seq") is int or int(canonical["seq"])>int(activity["seq"]) or activity.get("jobs",{}).has(canonical["id"]):return false
	return at<int(rows[0].get("end_ms",-1)) or (at==int(rows[0].get("end_ms",-1)) and int(canonical["seq"])<int(rows[0].get("seq",-1)))
static func valid_ledger(rows:Variant,aid:String,activity:Dictionary,clock_ms:int)->bool:
	if not rows is Array or rows.size()>MARKET_EVENTS_HARD_LIMIT:return false
	var seen:Dictionary={};var at:int=-1
	for e in rows:
		if not valid_market_event(e,aid,activity,clock_ms) or seen.has(e["id"]) or int(e["at_ms"])<at:return false
		seen[e["id"]]=true;at=e["at_ms"]
	return true
static func _event_side_view(side:Dictionary)->Dictionary:
	# Internal ledger keeps physical identities for custody. The guest sees
	# its own wallet change and public listing/history facts, not an
	# unrelated bidder's physical item ID or original-owner encoding.
	var lots:Array=[];var terminal:Array=[]
	for lot in side.get("lots",{}).values():
		lots.append(_pick(lot,["id","status","seller_id","bidder_id","highest_bid"]))
	for row in side.get("terminal",{}).values():
		var shown:Dictionary=_pick(row,HISTORY_FIELDS);shown.erase("item_id");terminal.append(shown)
	return {"gold":int(side.get("gold",0)),"pending_gold":int(side.get("pending_gold",0)),"lots":lots,"held_item_count":side.get("held",{}).size(),"terminal":terminal}
static func event_views(rows:Array,actor_id:String)->Array:
	var out:Array=[]
	for e in rows:
		if not e is Dictionary or e.get("actor_id")!=actor_id:continue
		out.append({"id":e.get("id",""),"actor_id":actor_id,"source":e.get("source",""),"at_ms":e.get("at_ms",0),"canonical":e.get("canonical",{}).duplicate(true),"digest":e.get("digest",""),"before":_event_side_view(e.get("before",{})),"after":_event_side_view(e.get("after",{}))})
	return out
