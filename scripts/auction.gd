extends RefCounted
## Local persistent auction: genuine player/NPC inventories and gold. No fake
## counterparties, generated market listings, or external/real payments.
const Economy = preload("res://scripts/economy.gd")
const MAX_PRICE: int = 10000000
const MAX_LISTINGS: int = 1200
const MAX_PER_SELLER: int = 5
const MAX_PER_BIDDER: int = 10
const HISTORY_LIMIT: int = 600
const MARKET_DAYS: int = 7
const MARKET_SAMPLE_LIMIT: int = 12
const RELIST_COOLDOWN: float = 30.0
const MIN_DURATION: int = 60
const MAX_DURATION: int = 1440
const FAIR_MULTIPLIERS: Array[float] = [2.4,3.8,5.5,9.0,16.0,30.0]

static func _bad(error: String) -> Dictionary:
	return {"ok":false,"error":error}

static func _ok(data: Dictionary = {}) -> Dictionary:
	data["ok"] = true
	data["error"] = ""
	return data

static func ensure_state(game) -> Dictionary:
	if not game.auction_state is Dictionary:
		game.auction_state = {}
	var state: Dictionary = game.auction_state
	var defaults: Dictionary = {
		"listings":[], "history":[], "next_id":1, "fees_collected":0,
		"pending_gold":{}, "next_expiry":-1.0, "next_pending_check":0.0, "market_samples":{}, "market_seen_items":{}, "market_version":0, "next_market_prune":0.0
	}
	for key in defaults:
		if not state.has(key):
			state[key] = defaults[key]
	if not state["listings"] is Array:
		state["listings"] = []
	if not state["history"] is Array:
		state["history"] = []
	if not state["pending_gold"] is Dictionary:
		state["pending_gold"] = {}
	if not state["market_samples"] is Dictionary:
		state["market_samples"] = {}
	if not state.get("market_seen_items") is Dictionary:
		state["market_seen_items"] = {}
	var market_version:int=int(state.get("market_version",0))
	if market_version==2:
		# V2 mixed all weapon families in one cache. Its factual transaction
		# history and nonweapon samples still stand, as does resale dedup.
		# Never assign an affinity to an old sale without recorded evidence.
		for key in state["market_samples"].keys():
			if str(key).begins_with("weapon:"):state["market_samples"].erase(key)
		state["market_version"]=3
	elif market_version!=3:
		# Older numeric samples lack transaction identity/time; rebuild solely
		# from factual completed-sale history, not fabricated estimates.
		state["market_samples"] = {}
		state["market_seen_items"] = {}
		for row in state["history"]:
			if row.get("status","")=="sold":
				_add_market_sample(state,row)
		state["market_version"] = 3
	return state

static func listing_fee(start_price: int) -> int:
	if start_price <= 0 or start_price > MAX_PRICE:
		return 0
	return maxi(1, ceili(float(start_price) * 0.02))

static func sale_fee(price: int) -> int:
	if price <= 0 or price > MAX_PRICE:
		return 0
	return mini(price, maxi(1, ceili(float(price) * 0.05)))

static func _escrow_id(listing_id: String) -> String:
	return "auction_escrow:" + listing_id

static func _actor(game, id: String) -> Dictionary:
	return {} if id.is_empty() else game.get_actor(id)

static func _nick(actor: Dictionary) -> String:
	return str(actor.get("nick",actor.get("name","Герой")))

static func _real_actor(game, actor: Dictionary) -> bool:
	var id: String = str(actor.get("id",""))
	return not id.is_empty() and is_same(_actor(game,id),actor)

static func _valid_wallet(actor: Dictionary) -> bool:
	var gold: int = int(actor.get("gold", -1))
	return not actor.is_empty() and gold >= 0 and gold <= Economy.MAX_BALANCE

static func _find(state: Dictionary, listing_id: String) -> Dictionary:
	for listing in state["listings"]:
		if str(listing.get("id","")) == listing_id:
			return listing
	return {}

static func _next_bid(listing: Dictionary) -> int:
	var high: int = int(listing.get("highest_bid",0))
	return int(listing.get("start_price",1)) if high == 0 else high + maxi(1,ceili(float(high)*0.05))

static func _active(listing: Dictionary) -> bool:
	return str(listing.get("status","active")) == "active"

static func _at_or_after(game, minute:float)->bool:
	if _timing_enabled(game):return roundi(float(game.time_min)*60000.0)>=roundi(minute*60000.0)
	return float(game.time_min)>=minute

static func _is_expired(game, listing: Dictionary) -> bool:
	return _at_or_after(game,float(listing.get("expires_at",0.0)))

static func _view(game, listing: Dictionary) -> Dictionary:
	var view: Dictionary = listing.duplicate()
	# Item is display-context only; the escrow owns the actual Dictionary.
	view["item"] = listing.get("item",{}).duplicate(true)
	view["remaining"] = maxf(0.0,float(listing["expires_at"])-float(game.time_min))
	view["next_bid"] = _next_bid(listing)
	return view

static func catalog(game) -> Array:
	var result: Array = []
	for listing in ensure_state(game)["listings"]:
		if _active(listing) and not _is_expired(game,listing):
			result.append(_view(game,listing))
	result.sort_custom(func(a,b): return float(a["created_at"]) > float(b["created_at"]))
	return result

# Read-only current lot terms for presentation and NPC decisions. Existing
# bid/list/buy and the real Scheduler still perform all final validation and
# custody; this never reserves a lot or changes another actor's wallet.
static func _reserved_lots(game) -> Dictionary:
	var reserved: Dictionary = {}
	if not _timing_enabled(game): return reserved
	var data: Variant = game.get("activity_data")
	if not data is Dictionary or not data.get("jobs",{}) is Dictionary: return reserved
	for job in data.get("jobs",{}).values():
		var ctx: Dictionary = job.get("context",{})
		if ctx.get("adapter")!="economy_v1": continue
		var id: String = str(ctx.get("lot",{}).get("id",""))
		if not id.is_empty(): reserved[id]=true
	return reserved

static func _lot_terms(game, actor: Dictionary, state: Dictionary, lot: Dictionary, reserved: Dictionary, bidder_count: int) -> Dictionary:
	if lot.is_empty() or not _active(lot) or _is_expired(game,lot) or not _valid_wallet(actor) or not _real_actor(game,actor): return {}
	var aid: String = str(actor["id"])
	var id: String = str(lot["id"])
	var seller_id: String = str(lot["seller_id"])
	var previous_id: String = str(lot.get("bidder_id",""))
	var high: int = int(lot.get("highest_bid",0))
	var buy: int = int(lot.get("buy_now",0))
	var item: Dictionary = lot.get("item",{})
	var credit: int = high if previous_id==aid else 0
	var next_bid: int = _next_bid(lot)
	var max_bid: int = mini(MAX_PRICE,int(actor["gold"])+credit)
	if buy>0: max_bid=mini(max_bid,buy-1)
	var out: Dictionary = {"terms":[id,seller_id,previous_id,high,lot.get("start_price"),buy,lot.get("expires_at"),item.get("id")],
		"bid_min":next_bid,"bid_max":maxi(0,max_bid),"bid_credit":credit,"buy_debit":maxi(0,buy-credit) if buy>0 else 0,
		"can_bid":false,"can_buy":false,"can_cancel":false,"reason":""}
	if reserved.has(id): out["reason"]="Лот занят другим действием."; return out
	if _timing_enabled(game) and roundi(float(game.time_min)*60000.0)+1000>=roundi(float(lot["expires_at"])*60000.0):
		out["reason"]="Лот истечёт до завершения действия."; return out
	if not _valid_wallet(_actor(game,seller_id)) or item.is_empty() or item.get("owner_id")!=_escrow_id(id) or (high>0 and not _valid_wallet(_actor(game,previous_id))):
		out["reason"]="Лот или участник сделки недоступен."; return out
	if seller_id==aid:
		out["can_cancel"]=high==0 and not Economy._has_owned_id(actor,str(item.get("id","")))
		if not out["can_cancel"]: out["reason"]="Лот с действующей ставкой нельзя снять."
		return out
	if int(state.get("pending_gold",{}).get(aid,0))>0:
		out["reason"]="Сначала получите ожидающие выплаты."; return out
	out["can_bid"]=(previous_id==aid or bidder_count<MAX_PER_BIDDER) and next_bid<=max_bid
	out["can_buy"]=buy>0 and buy>=credit and buy-credit<=int(actor["gold"]) and not Economy._has_owned_id(actor,str(item.get("id","")))
	if not out["can_bid"] and not out["can_buy"]: out["reason"]="Недостаточно золота, достигнут лимит ставок или следующий шаг превышает цену выкупа."
	return out

static func lot_terms(game, actor: Dictionary, listing_id: String) -> Dictionary:
	var state: Variant = game.get("auction_state")
	if not state is Dictionary or not state.get("listings") is Array or not state.get("pending_gold") is Dictionary: return {}
	return _lot_terms(game,actor,state,_find(state,listing_id),_reserved_lots(game),_count_bidder(state,str(actor.get("id",""))))

static func catalog_terms(game,actor:Dictionary)->Dictionary:
	# The catalogue's payable filter/sort uses one exact reservation and
	# bidder-count snapshot. A click still validates the current single lot.
	var state:Variant=game.get("auction_state")
	if not state is Dictionary or not state.get("listings") is Array or not state.get("pending_gold") is Dictionary:return {}
	var result:Dictionary={}
	var reserved:Dictionary=_reserved_lots(game)
	var bidder_count:int=_count_bidder(state,str(actor.get("id","")))
	for lot in state["listings"]:
		var terms:Dictionary=_lot_terms(game,actor,state,lot,reserved,bidder_count)
		if not terms.is_empty():result[str(lot["id"])]=terms
	return result

static func listing_terms(game, actor: Dictionary, item_id: String, start: int, buy: int, duration: int) -> Dictionary:
	# Quote exact fee and net seller proceeds only for this actual bag item.
	# Revalidation at click cannot silently substitute a different bag index.
	var out: Dictionary = {"allowed":false,"reason":"Предмет или условия недоступны.","fee":listing_fee(start),"buy_fee":sale_fee(buy),"buy_net":maxi(0,buy-sale_fee(buy))}
	if not _valid_wallet(actor) or not _real_actor(game,actor) or item_id.is_empty() or start<1 or start>MAX_PRICE or buy<0 or buy>MAX_PRICE or (buy>0 and buy<start) or duration<MIN_DURATION or duration>MAX_DURATION: return out
	var item: Dictionary = {}
	for held in actor.get("inventory",[]):
		if held.get("id")==item_id:
			if not item.is_empty(): return out
			item=held
	if item.is_empty() or (item.has("owner_id") and item["owner_id"]!=actor.get("id")) or (not item.has("owner_id") and not item_id.begins_with(str(actor["id"])+":")): return out
	for worn in actor.get("equipment",{}).values():
		if worn.get("id")==item_id: return out
	if item.has("auction_last_trade_at") and float(game.time_min)-float(item["auction_last_trade_at"])<RELIST_COOLDOWN:
		out["reason"]="Недавно купленный предмет нельзя сразу перепродать."; return out
	var state: Variant = game.get("auction_state")
	if not state is Dictionary or not state.get("listings") is Array or not state.get("pending_gold") is Dictionary: return out
	if int(state.get("pending_gold",{}).get(actor["id"],0))>0: out["reason"]="Сначала получите ожидающие выплаты."; return out
	var pending_lists: int = 0
	if _timing_enabled(game):
		var data: Variant = game.get("activity_data")
		if data is Dictionary:
			for job in data.get("jobs",{}).values():
				var ctx: Dictionary=job.get("context",{})
				if ctx.get("adapter")=="economy_v1" and ctx.get("kind")=="auction_list": pending_lists+=1
	if state["listings"].size()+pending_lists>=MAX_LISTINGS or _count_seller(state,str(actor["id"]))>=MAX_PER_SELLER:
		out["reason"]="Достигнут лимит активных лотов."; return out
	if int(state.get("next_id",0))<1 or int(state["next_id"])>=Economy.MAX_BALANCE: return out
	if int(actor["gold"])<int(out["fee"]): out["reason"]="Не хватает золота на комиссию выставления."; return out
	out["allowed"]=true; out["reason"]=""; return out

static func history(game, actor_id: String = "", limit: int = 100) -> Array:
	var result: Array = []
	var log: Array = ensure_state(game)["history"]
	var wanted: int = clampi(limit,1,HISTORY_LIMIT)
	for i in range(log.size()-1,-1,-1):
		var h: Dictionary = log[i]
		if actor_id.is_empty() or str(h["seller_id"]) == actor_id or str(h.get("buyer_id","")) == actor_id:
			result.append(h.duplicate(true))
			if result.size() >= wanted:
				break
	return result

static func comparison_kind(item:Dictionary)->String:
	if str(item.get("slot",""))!="weapon":return "armor"
	var affinity:String=str(item.get("affinity",""))
	return "weapon_"+affinity if affinity in Economy.WEAPON_AFFINITIES else "weapon_unknown"

static func comparison_label(item:Dictionary)->String:
	return str({"armor":"Тот же слот снаряжения","weapon_warrior":"Меч воина","weapon_assassin":"Клинки ассасина","weapon_mage":"Посох мага","weapon_berserker":"Двуручный меч","weapon_archer":"Лук","weapon_unknown":"Тип старого оружия не подтверждён"}.get(comparison_kind(item),"Тип не подтверждён"))

static func _market_base_key(item: Dictionary) -> String:
	var level_band: int = floori(float(clampi(int(item.get("level",1)),1,Economy.MAX_LEVEL)-1)/5.0)
	var rank_band: int = floori(float(clampi(int(item.get("upgrade",0)),0,Economy.MAX_UPGRADE))/2.0)
	var special: bool = bool(item.get("special",false)) if item.has("special") else not item.get("special_affix",{}).is_empty()
	return "%s:%d:%d:%d:%d:%d:%s" % [str(item.get("slot","")),int(item.get("rarity",0)),level_band,rank_band,int(bool(item.get("unique",false))),int(special),str(item.get("set_id",""))]

static func _market_key(item:Dictionary)->String:
	var kind:String=comparison_kind(item)
	if kind=="weapon_unknown":return ""
	var base:String=_market_base_key(item)
	return base if kind=="armor" else base+":"+kind

static func _same_pair(a: Dictionary,b: Dictionary) -> bool:
	return (a.get("seller_id")==b.get("seller_id") and a.get("buyer_id")==b.get("buyer_id")) or (a.get("seller_id")==b.get("buyer_id") and a.get("buyer_id")==b.get("seller_id"))

static func _add_market_sample(state: Dictionary, row: Dictionary) -> void:
	var item_id: String = str(row.get("item_id",""))
	var at: float = float(row.get("time",0.0))
	var price: int = int(row.get("price",0))
	if item_id.is_empty() or price<=0:
		return
	var seen: Dictionary = state["market_seen_items"]
	var prior: float = float(seen.get(item_id,-INF))
	seen[item_id] = at
	# Rapid resales of one physical item and repeated same-pair transactions
	# remain factual history but cannot inflate the comparable-price sample.
	if at-prior<1440.0:
		return
	var key: String = _market_key(row)
	if key.is_empty():return # a real sale, but not a proven comparable weapon
	if not state["market_samples"].has(key):
		state["market_samples"][key] = []
	var sample: Array = state["market_samples"][key]
	for old in sample:
		if old is Dictionary and at-float(old.get("time",0))<60.0 and _same_pair(old,row):
			return
	sample.append({"price":price,"time":at,"item_id":item_id,"id":str(row.get("id","")),
		"seller_id":str(row.get("seller_id","")),"buyer_id":str(row.get("buyer_id",""))})
	while sample.size()>MARKET_SAMPLE_LIMIT:
		sample.pop_front()

static func _base_estimate(item: Dictionary) -> float:
	var rarity: int = clampi(int(item.get("rarity",0)),0,5)
	var level: int = clampi(int(item.get("level",1)),1,Economy.MAX_LEVEL)
	var rank: int = clampi(int(item.get("upgrade",0)),0,Economy.MAX_UPGRADE)
	var base: float = float(maxi(1,int(item.get("sell_price",1)))) * FAIR_MULTIPLIERS[rarity] + float(level)*10.0
	base += float(rank) * float(30+level*5) * (1.0+float(rarity)*0.5)
	if not str(item.get("set_id","")).is_empty():base*=1.65
	if bool(item.get("unique",false)):base*=2.8
	if not item.get("special_affix",{}).is_empty():base*=2.5
	if rank>=7:
		# Base valuation is not a recorded sale. For an unusually enhanced
		# item, include a conservative fraction of its expected real finishing
		# investment (sunk gold is not guaranteed resale value).
		var staged: Dictionary = item.duplicate()
		var investment: float = 0.0
		for previous_rank in range(6,rank):
			staged["upgrade"]=previous_rank
			investment+=float(Economy.upgrade_cost(staged))/Economy.upgrade_chance(staged)
		base+=investment*0.18
	return base

static func market_insights(game,item: Dictionary) -> Dictionary:
	var base: float = _base_estimate(item)
	var recent: Array = []
	var key:String=_market_key(item)
	if game!=null:
		var state: Dictionary=ensure_state(game)
		var now: float=float(game.time_min)
		var comparable_rows:Array=state["market_samples"].get(key,[]) if not key.is_empty() else []
		for row in comparable_rows:
			if not row is Dictionary or float(row["time"])>now or now-float(row["time"])>float(MARKET_DAYS)*1440.0: continue
			# Old cache entries could count a reverse-direction repeat. Keep
			# factual history intact, but do not use that repeat as a price fact.
			var repeat: bool = false
			for old in recent:
				if float(row["time"])-float(old["time"])<60.0 and _same_pair(old,row): repeat=true; break
			if not repeat: recent.append(row.duplicate(true))
	var prices: Array[int]=[]
	for row in recent:prices.append(int(row["price"]))
	prices.sort()
	var count: int=prices.size()
	var median: int=0
	if count>0:
		median=prices[floori(float(count)/2.0)] if count%2==1 else roundi(float(prices[count/2-1]+prices[count/2])/2.0)
	var estimate: float=base
	if count>=2:
		estimate=base*0.55+clampf(float(median),base*0.35,base*3.0)*0.45
	return {"count":count,"median":median,"low":prices[0] if count>0 else 0,"high":prices[-1] if count>0 else 0,
		"range":[prices[0],prices[-1]] if count>0 else [],"last_price":int(recent[-1]["price"]) if count>0 else 0,
		"last_time":float(recent[-1]["time"]) if count>0 else 0.0,"estimate":clampi(roundi(estimate),1,MAX_PRICE),
		"source":"actual" if count>0 else "base","estimate_uses_sales":count>=2,"sample_days":MARKET_DAYS,"samples":recent,"comparison_kind":comparison_kind(item),"comparison_label":comparison_label(item)}

static func estimate_price(item: Dictionary, game = null) -> int:
	if item.is_empty():return 0
	return int(market_insights(game,item)["estimate"])

static func _count_seller(state: Dictionary, actor_id: String) -> int:
	var n: int = 0
	for listing in state["listings"]:
		if str(listing.get("seller_id","")) == actor_id:
			n += 1
	return n

static func _count_bidder(state: Dictionary, actor_id: String) -> int:
	var n: int = 0
	for listing in state["listings"]:
		if str(listing.get("bidder_id","")) == actor_id and int(listing.get("highest_bid",0)) > 0:
			n += 1
	return n

static func _owe(state: Dictionary, actor: Dictionary, amount: int) -> int:
	# Escrow funds are never burned on wallet saturation. The excess becomes
	# a persistent claim, paid when the actor has wallet space again.
	if amount <= 0:
		return 0
	var credited: int = Economy._credit(actor,"gold",amount)
	var remaining: int = amount - credited
	if remaining > 0:
		var id: String = str(actor["id"])
		state["pending_gold"][id] = int(state["pending_gold"].get(id,0)) + remaining
	return credited

# Active market calls on a timed world must use a real scheduler job.
# This token accepts only the actual matching main-thread settling job,
# never a caller-provided price waiver or arbitrary wallet adjustment.
static func _timing_enabled(game) -> bool:
	return game.has_method("activity_scheduler_enabled") and bool(game.activity_scheduler_enabled())

static func _timing_context(game, actor: Dictionary, kind: String, token: String) -> Dictionary:
	if token.is_empty():return {}
	var data: Variant=game.get("activity_data")
	if not data is Dictionary:return {}
	var jobs: Variant=data.get("jobs",{})
	if not jobs is Dictionary:return {}
	var job: Variant=jobs.get(token,{})
	if not job is Dictionary or job.get("status")!="settling" or job.get("kind")!=kind:return {}
	var ctx: Variant=job.get("context",{})
	if not ctx is Dictionary or ctx.get("adapter")!="economy_v1" or ctx.get("actor_id")!=str(actor.get("id","")) or job.get("real_ids")!=[str(actor.get("id",""))]:return {}
	return ctx

static func _allowed_active(game,ctx:Dictionary,token:String)->bool:
	return not _timing_enabled(game) if token.is_empty() else not ctx.is_empty()

static func _market_action(game, actor:Dictionary, kind:String, args:Dictionary={}) -> Dictionary:
	if _timing_enabled(game):
		if not game.has_method("activity_start_economy"):return _bad("Планировщик аукциона ещё не подключён.")
		return game.activity_start_economy(actor,kind,args)
	match kind:
		"auction_list":return list_item(game,actor,str(args["item_id"]),int(args["start_price"]),int(args["buy_now"]),int(args["duration"]))
		"auction_bid":return bid(game,actor,str(args["listing_id"]),int(args["amount"]))
		"auction_buy":return buy_now(game,actor,str(args["listing_id"]))
		"auction_cancel":return cancel(game,actor,str(args["listing_id"]))
		"auction_claim":return claim_pending(game,actor)
	return _bad("Неизвестное действие аукциона.")

static func claim_pending(game, actor: Dictionary, passive:bool=false) -> Dictionary:
	if _timing_enabled(game) and not passive:return _bad("Получение выплаты требуется начать через планировщик.")
	if not _valid_wallet(actor) or not _real_actor(game,actor):
		return _bad("Кошелёк или владелец недоступен.")
	var state: Dictionary = ensure_state(game)
	var id: String = str(actor["id"])
	var owed: int = maxi(0,int(state["pending_gold"].get(id,0)))
	if owed == 0:
		return _bad("Нет ожидающих выплат.")
	var credited: int = Economy._credit(actor,"gold",owed)
	if credited <= 0:
		return _bad("Освободите место в игровом кошельке.")
	if credited == owed:
		state["pending_gold"].erase(id)
	else:
		state["pending_gold"][id] = owed-credited
	return _ok({"gold":credited,"remaining":owed-credited})

static func _recompute_expiry(state: Dictionary) -> void:
	var nearest: float = -1.0
	for listing in state["listings"]:
		if _active(listing):
			var expiry: float = float(listing.get("expires_at",0.0))
			nearest = expiry if nearest < 0.0 else minf(nearest,expiry)
	state["next_expiry"] = nearest

static func _record(game, state: Dictionary, listing: Dictionary, status: String, buyer: Dictionary = {}, price: int = 0, fee: int = 0, mode: String = "") -> void:
	var item: Dictionary = listing["item"]
	var row: Dictionary = {
		"id":listing["id"], "status":status, "mode":mode, "item_id":item["id"], "item_name":item.get("name","Предмет"),
		"slot":item.get("slot",""), "rarity":int(item.get("rarity",0)), "level":int(item.get("level",1)),
		"upgrade":int(item.get("upgrade",0)), "unique":bool(item.get("unique",false)), "special":not item.get("special_affix",{}).is_empty(),
		"set_id":str(item.get("set_id","")),
		"affinity":str(item["affinity"]) if item.get("slot")=="weapon" and str(item.get("affinity","")) in Economy.WEAPON_AFFINITIES else "",
		"seller_id":listing["seller_id"],"seller_nick":listing["seller_nick"],
		"buyer_id":str(buyer.get("id","")), "buyer_nick":_nick(buyer) if not buyer.is_empty() else "",
		"price":price,"fee":fee,"listing_fee":listing.get("listing_fee",0),"time":float(game.time_min)
	}
	state["history"].append(row)
	if status == "sold":
		_add_market_sample(state,row)
	while state["history"].size() > HISTORY_LIMIT:
		state["history"].pop_front()
	if status == "sold" and (int(item.get("rarity",0)) >= 4 or price >= 10000):
		game.add_event("Аукцион","%s купил у %s «%s» за %d золота." % [row["buyer_nick"],row["seller_nick"],row["item_name"],price])

static func list_item(game, actor: Dictionary, item_id: String, start_price: int, buy_now: int = 0, duration: int = 180, timing_job:String="") -> Dictionary:
	var ctx:Dictionary=_timing_context(game,actor,"auction_list",timing_job)
	if not _allowed_active(game,ctx,timing_job):return _bad("Выставление лота требуется начать через планировщик.")
	var prepaid:bool=not ctx.is_empty()
	if prepaid and ctx.get("args")!={"item_id":item_id,"start_price":start_price,"buy_now":buy_now,"duration":duration}:return _bad("Резерв лота не совпадает.")
	if not _valid_wallet(actor) or not _real_actor(game,actor):
		return _bad("Кошелёк или владелец недоступен.")
	if start_price < 1 or start_price > MAX_PRICE or buy_now < 0 or buy_now > MAX_PRICE or (buy_now > 0 and buy_now < start_price):
		return _bad("Цена должна быть от 1 до %d; выкуп не ниже начальной цены." % MAX_PRICE)
	if duration < MIN_DURATION or duration > MAX_DURATION:
		return _bad("Срок лота от %d до %d минут." % [MIN_DURATION,MAX_DURATION])
	var state: Dictionary = ensure_state(game)
	var actor_id: String = str(actor.get("id",""))
	if actor_id.is_empty() or _actor(game,actor_id).is_empty():
		return _bad("Продавец не найден.")
	if not prepaid and int(state["pending_gold"].get(actor_id,0)) > 0:
		return _bad("Сначала получите ожидающие выплаты.")
	if state["listings"].size() >= MAX_LISTINGS or _count_seller(state,actor_id) >= MAX_PER_SELLER:
		return _bad("Лимит активных лотов.")
	var fee: int = listing_fee(start_price)
	if prepaid and int(ctx.get("reserve",{}).get("gold",-1))!=fee:return _bad("Резерв комиссии не совпадает.")
	if not prepaid and int(actor["gold"]) < fee:
		return _bad("Недостаточно золота для комиссии выставления.")
	var held: Dictionary = Economy.find_item(actor,item_id)
	if held.is_empty():
		return _bad("Предмет не найден.")
	if held.has("auction_last_trade_at") and float(game.time_min)-float(held["auction_last_trade_at"])<RELIST_COOLDOWN:
		return _bad("Недавно купленный предмет можно перепродать через 30 минут.")
	var serial: int = int(state["next_id"])
	if serial < 1 or serial >= Economy.MAX_BALANCE:
		return _bad("Лимит идентификаторов аукциона.")
	var id: String = "auction_%d" % serial
	if not _find(state,id).is_empty():
		return _bad("Идентификатор лота уже занят.")
	var escrow: Dictionary = {"id":_escrow_id(id),"inventory":[]}
	var transferred: Dictionary = Economy.transfer_owned_item(actor,escrow,item_id)
	if not transferred.get("ok",false):
		return transferred
	if not prepaid:actor["gold"] -= fee
	state["fees_collected"] = int(state["fees_collected"]) + fee
	state["next_id"] = serial+1
	var listing: Dictionary = {
		"id":id,"status":"active","item":transferred["item"],"seller_id":actor_id,"seller_nick":_nick(actor),
		"start_price":start_price,"buy_now":buy_now,"highest_bid":0,"bidder_id":"","bidder_nick":"",
		"listing_fee":fee,"created_at":float(game.time_min),"expires_at":float(game.time_min)+duration
	}
	state["listings"].append(listing)
	var nearest: float = float(state["next_expiry"])
	state["next_expiry"] = float(listing["expires_at"]) if nearest < 0.0 else minf(nearest,float(listing["expires_at"]))
	return _ok({"listing":_view(game,listing),"id":id,"fee":fee,"item":transferred["item"]})

static func bid(game, actor: Dictionary, listing_id: String, amount: int, timing_job:String="") -> Dictionary:
	var ctx:Dictionary=_timing_context(game,actor,"auction_bid",timing_job)
	if not _allowed_active(game,ctx,timing_job):return _bad("Ставку требуется начать через планировщик.")
	var prepaid:bool=not ctx.is_empty()
	if prepaid and ctx.get("args")!={"listing_id":listing_id,"amount":amount}:return _bad("Резерв ставки не совпадает.")
	if not _valid_wallet(actor) or not _real_actor(game,actor):
		return _bad("Кошелёк или владелец недоступен.")
	var state: Dictionary = ensure_state(game)
	var listing: Dictionary = _find(state,listing_id)
	if listing.is_empty() or not _active(listing) or _is_expired(game,listing):
		return _bad("Лот недоступен.")
	var actor_id: String = str(actor.get("id",""))
	if actor_id.is_empty() or actor_id == str(listing["seller_id"]) or _actor(game,actor_id).is_empty():
		return _bad("Нельзя ставить на собственный лот.")
	if not prepaid and int(state["pending_gold"].get(actor_id,0)) > 0:
		return _bad("Сначала получите ожидающие выплаты.")
	var old_bid: int = int(listing["highest_bid"])
	var old_id: String = str(listing["bidder_id"])
	if amount < _next_bid(listing) or amount > MAX_PRICE or (int(listing["buy_now"]) > 0 and amount >= int(listing["buy_now"])):
		return _bad("Ставка не соответствует шагу или цене выкупа.")
	if old_id != actor_id and _count_bidder(state,actor_id) >= MAX_PER_BIDDER:
		return _bad("Лимит активных ставок.")
	var debit: int = amount-old_bid if old_id == actor_id else amount
	if debit <= 0 or (not prepaid and int(actor["gold"]) < debit):
		return _bad("Недостаточно золота для ставки.")
	if prepaid and int(ctx.get("reserve",{}).get("gold",-1))!=debit:return _bad("Резерв ставки не совпадает.")
	var old_bidder: Dictionary = _actor(game,old_id)
	if old_bid > 0 and old_id != actor_id and not _valid_wallet(old_bidder):
		return _bad("Не удалось вернуть предыдущую ставку.")
	if not prepaid:actor["gold"] -= debit
	if old_bid > 0 and old_id != actor_id:
		_owe(state,old_bidder,old_bid)
	listing["highest_bid"] = amount
	listing["bidder_id"] = actor_id
	listing["bidder_nick"] = _nick(actor)
	return _ok({"listing":_view(game,listing),"id":listing_id,"escrow":amount,"debit":debit})

static func _settle(game, state: Dictionary, listing: Dictionary, buyer: Dictionary, price: int, mode: String, debit: int) -> Dictionary:
	var seller: Dictionary = _actor(game,str(listing["seller_id"]))
	if not _valid_wallet(seller) or not _valid_wallet(buyer) or str(seller["id"]) == str(buyer["id"]):
		return _bad("Участник сделки недоступен.")
	if price < 1 or price > MAX_PRICE or debit < 0 or int(buyer["gold"]) < debit:
		return _bad("Недостаточно золота или неверная цена.")
	var previous_bid: int = int(listing["highest_bid"])
	var previous_id: String = str(listing["bidder_id"])
	var previous: Dictionary = _actor(game,previous_id)
	if previous_bid > 0 and previous_id != str(buyer["id"]) and not _valid_wallet(previous):
		return _bad("Не удалось вернуть предыдущую ставку.")
	var item: Dictionary = listing["item"]
	var owner: Dictionary = {"id":_escrow_id(str(listing["id"])),"inventory":[item]}
	# Transfer is validated before any money changes hands. The canonical
	# escrow item is removed exactly once, never duplicated or regenerated.
	var moved: Dictionary = Economy.transfer_owned_item(owner,buyer,str(item["id"]))
	if not moved.get("ok",false):
		return moved
	buyer["gold"] -= debit
	if previous_bid > 0 and previous_id != str(buyer["id"]):
		_owe(state,previous,previous_bid)
	var fee: int = sale_fee(price)
	_owe(state,seller,price-fee)
	state["fees_collected"] = int(state["fees_collected"]) + fee
	item["auction_last_trade_at"] = float(game.time_min)
	_record(game,state,listing,"sold",buyer,price,fee,mode)
	state["listings"].erase(listing)
	_recompute_expiry(state)
	return _ok({"item":moved["item"],"items":[moved["item"]],"price":price,"fee":fee,"seller_gold":price-fee,"mode":mode,"id":listing["id"],"buyer_id":buyer["id"],"seller_id":seller["id"]})

static func buy_now(game, actor: Dictionary, listing_id: String, timing_job:String="") -> Dictionary:
	var ctx:Dictionary=_timing_context(game,actor,"auction_buy",timing_job)
	if not _allowed_active(game,ctx,timing_job):return _bad("Выкуп требуется начать через планировщик.")
	var prepaid:bool=not ctx.is_empty()
	if prepaid and ctx.get("args")!={"listing_id":listing_id}:return _bad("Резерв выкупа не совпадает.")
	if not _valid_wallet(actor) or not _real_actor(game,actor):
		return _bad("Кошелёк или владелец недоступен.")
	var state: Dictionary = ensure_state(game)
	var listing: Dictionary = _find(state,listing_id)
	if listing.is_empty() or not _active(listing) or _is_expired(game,listing):
		return _bad("Лот недоступен.")
	var actor_id: String = str(actor.get("id",""))
	if actor_id.is_empty() or actor_id == str(listing["seller_id"]) or _actor(game,actor_id).is_empty():
		return _bad("Нельзя выкупить собственный лот.")
	if not prepaid and int(state["pending_gold"].get(actor_id,0)) > 0:
		return _bad("Сначала получите ожидающие выплаты.")
	var price: int = int(listing["buy_now"])
	if price <= 0:
		return _bad("Для лота доступен только аукцион.")
	var debit: int = price-int(listing["highest_bid"]) if str(listing["bidder_id"]) == actor_id else price
	if debit<0 or (prepaid and int(ctx.get("reserve",{}).get("gold",-1))!=debit):return _bad("Резерв выкупа не совпадает.")
	return _settle(game,state,listing,actor,price,"buy_now",0 if prepaid else debit)

static func _return_unsold(game, state: Dictionary, listing: Dictionary, status: String) -> Dictionary:
	var seller: Dictionary = _actor(game,str(listing["seller_id"]))
	if seller.is_empty():
		return _bad("Продавец недоступен.")
	var item: Dictionary = listing["item"]
	var owner: Dictionary = {"id":_escrow_id(str(listing["id"])),"inventory":[item]}
	var moved: Dictionary = Economy.transfer_owned_item(owner,seller,str(item["id"]))
	if not moved.get("ok",false):
		return moved
	_record(game,state,listing,status)
	state["listings"].erase(listing)
	_recompute_expiry(state)
	return _ok({"item":moved["item"],"items":[moved["item"]],"id":listing["id"],"status":status})

static func cancel(game, actor: Dictionary, listing_id: String, timing_job:String="") -> Dictionary:
	var ctx:Dictionary=_timing_context(game,actor,"auction_cancel",timing_job)
	if not _allowed_active(game,ctx,timing_job):return _bad("Отмену лота требуется начать через планировщик.")
	if not ctx.is_empty() and ctx.get("args")!={"listing_id":listing_id}:return _bad("Резерв отмены не совпадает.")
	var state: Dictionary = ensure_state(game)
	var listing: Dictionary = _find(state,listing_id)
	if listing.is_empty() or not _active(listing) or _is_expired(game,listing):
		return _bad("Лот недоступен.")
	if not _real_actor(game,actor) or str(actor.get("id","")) != str(listing["seller_id"]):
		return _bad("Отменить лот может только продавец.")
	if int(listing["highest_bid"]) > 0:
		return _bad("Нельзя отменить лот с действующей ставкой.")
	return _return_unsold(game,state,listing,"cancelled")

static func tick(game, _minutes: float = 0.0) -> void:
	var state: Dictionary = ensure_state(game)
	var now: float = float(game.time_min)
	if _at_or_after(game,float(state.get("next_market_prune",0))):
		state["next_market_prune"]=now+1440.0
		for id in state["market_seen_items"].keys():
			if now-float(state["market_seen_items"][id])>1440.0:
				state["market_seen_items"].erase(id)
		for key in state["market_samples"].keys():
			var live: Array=[]
			for row in state["market_samples"][key]:
				if row is Dictionary and now-float(row["time"])<=MARKET_DAYS*1440.0:live.append(row)
			if live.is_empty():state["market_samples"].erase(key)
			else:state["market_samples"][key]=live
	if _at_or_after(game,float(state["next_pending_check"])):
		state["next_pending_check"] = now+5.0
		for id in state["pending_gold"].keys():
			var actor: Dictionary = _actor(game,str(id))
			if _valid_wallet(actor):
				claim_pending(game,actor,true)
	var nearest: float = float(state["next_expiry"])
	if nearest < 0.0 or not _at_or_after(game,nearest):
		return
	var expiries:Array=state["listings"].duplicate()
	expiries.sort_custom(func(a,b):
		var x:int=roundi(float(a.get("expires_at",0.0))*60000.0);var y:int=roundi(float(b.get("expires_at",0.0))*60000.0)
		if x!=y:return x<y
		return int(str(a.get("id","")).trim_prefix("auction_"))<int(str(b.get("id","")).trim_prefix("auction_")))
	for listing in expiries:
		if not _active(listing) or not _is_expired(game,listing):
			continue
		var amount: int = int(listing["highest_bid"])
		var result: Dictionary
		if amount > 0:
			var buyer: Dictionary = _actor(game,str(listing["bidder_id"]))
			result = _settle(game,state,listing,buyer,amount,"auction",0)
		else:
			result = _return_unsold(game,state,listing,"expired")
		if not result.get("ok",false):
			# Retain the actual escrow on inconsistent/corrupt state instead
			# of duplicating assets or burning the bidder's committed funds.
			listing["status"] = "blocked"
			listing["error"] = str(result.get("error","Не удалось завершить лот."))
	_recompute_expiry(state)

# NPC price judgement uses actual observed trades and today's competing
# asks. Expert builders are more accurate; novices have a wider judgement
# range. This only sets a real seller's ask, never creates a fake settlement.
static func npc_rare_quote(game, actor: Dictionary, item: Dictionary) -> Dictionary:
	var fair: int = estimate_price(item,game)
	var skill: float = clampf(float(actor.get("profile",{}).get("builds",0.5)),0.0,1.0)
	var identity: Dictionary = actor.get("identity",{})
	var careful: float = clampf(float(identity.get("frugality",0.5)),0.0,1.0)
	if str(actor.get("archetype","")) == "Оптимизатор":
		skill = maxf(skill,0.86)
	var uncertainty: float = lerpf(0.35,0.07,skill)
	var need: bool = int(actor.get("gold",0)) < Economy.npc_gold_reserve(actor)
	var rng: RandomNumberGenerator = game.rng
	var judged: float = float(fair)*rng.randf_range(1.0-uncertainty,1.0+uncertainty)
	var start_price: int = clampi(roundi(judged * lerpf(0.72,0.90,careful)),1,MAX_PRICE)
	var buy_price: int = clampi(roundi(judged * (0.99 if need else lerpf(1.12,1.20,careful))),start_price,MAX_PRICE)
	return {"fair":fair,"start_price":start_price,"buy_now":buy_price,"cash_need":need}

# One bounded real surplus decision. Quote each distinct sampled candidate
# in order of appeal until an actual affordable listing can be reserved.
# A costly trophy must not hide an ordinary sale the owner can fund.
static func _list_sampled_surplus(game,actor:Dictionary,risk:float,set_choices:Dictionary)->bool:
	var state:Dictionary=ensure_state(game)
	var rng:RandomNumberGenerator=game.rng
	var actor_id:String=str(actor.get("id",""))
	var gold:int=int(actor.get("gold",0))
	var cls:String=str(actor.get("class_id","warrior"))
	var inventory:Array=actor.get("inventory",[])
	var equipment:Dictionary=actor.get("equipment",{})
	var candidates:Array=[]
	# Sparse partial shuffle: up to sixteen distinct actual bag indices,
	# bounded work even for a very full collector's bag.
	var remap:Dictionary={}
	var remaining:int=inventory.size()
	for i in mini(16,remaining):
		var pos:int=rng.randi_range(0,remaining-1)
		var index:int=int(remap.get(pos,pos))
		remaining-=1
		remap[pos]=int(remap.get(remaining,remaining));remap.erase(remaining)
		var item:Dictionary=inventory[index]
		if item.has("auction_last_trade_at") and float(game.time_min)-float(item["auction_last_trade_at"])<RELIST_COOLDOWN:continue
		if int(item.get("rarity",0))<1 and not Economy.npc_protected_loot(item):continue
		if Economy.npc_protected_loot(item):
			if Economy.npc_loot_intent(actor,item,set_choices)!="market":continue
		else:
			var current:Dictionary=equipment.get(str(item.get("slot","")),{})
			var gain:float=Economy.item_score(item,cls)-Economy.item_score(current,cls)
			if not str(current.get("set_id","")).is_empty():gain=float(Economy.compare_items(actor,item)["score_delta"])
			if gain>0.01 and int(item.get("level",1))>=int(actor["level"])-2:continue
		var fair:int=estimate_price(item,game)
		candidates.append({"item":item,"fair":fair})
	candidates.sort_custom(func(x,y):
		if int(x["fair"])!=int(y["fair"]):return int(x["fair"])>int(y["fair"])
		return str(x["item"]["id"])<str(y["item"]["id"]))
	var market:Array=state["listings"]
	for row in candidates:
		var selected:Dictionary=row["item"]
		var fair:int=int(row["fair"])
		var start_price:int
		var buy_price:int
		var rare:bool=Economy.npc_protected_loot(selected)
		var cash_need:bool=false
		if rare:
			var quote:Dictionary=npc_rare_quote(game,actor,selected)
			start_price=int(quote["start_price"]);buy_price=int(quote["buy_now"])
			cash_need=bool(quote["cash_need"])
		else:
			start_price=clampi(roundi(float(fair)*rng.randf_range(0.60,0.95)),1,MAX_PRICE)
			buy_price=clampi(roundi(float(fair)*rng.randf_range(1.0,1.35)),start_price,MAX_PRICE)
		# Fees are real gold sinks. Never discount the listing fee or spend
		# fictional future proceeds to make a trophy affordable.
		if gold<listing_fee(start_price):continue
		var comparable_key:String=_market_key(selected)
		var competing:int=0
		for i in mini(24,market.size()):
			var other:Dictionary=market[rng.randi_range(0,market.size()-1)]
			if not comparable_key.is_empty() and _active(other) and _market_key(other["item"])==comparable_key and int(other["buy_now"])>0 and str(other["seller_id"])!=actor_id:
				competing=int(other["buy_now"]) if competing==0 else mini(competing,int(other["buy_now"]))
		# Real competing asks can influence an impatient seller, but are
		# not historical sales and cannot reduce the auction start below its ask.
		if competing>0 and (cash_need or gold<500 or risk<0.5):
			buy_price=clampi(mini(buy_price,maxi(start_price,roundi(float(competing)*0.97))),start_price,MAX_PRICE)
		var duration:int=180 if rng.randf()<0.65 else 360
		var terms:Dictionary=listing_terms(game,actor,str(selected["id"]),start_price,buy_price,duration)
		if not terms.get("allowed",false):continue
		var posted:Dictionary=_market_action(game,actor,"auction_list",{"item_id":str(selected["id"]),"start_price":start_price,"buy_now":buy_price,"duration":duration})
		if posted.get("ok",false):
			actor["activity"]="Продаёт редкий трофей ради золота" if rare and cash_need else "Выставляет трофей на аукцион"
			return true
	return false

static func actor_action(game, actor: Dictionary) -> bool:
	# NPCs use exactly the same listing, bidding and purchase functions.
	# The decision source is individual taste, need, and a finite wallet.
	if not _valid_wallet(actor) or not _real_actor(game,actor) or str(actor.get("id","")) == "player":
		return false
	if _timing_enabled(game) and game.has_method("activity_busy") and game.activity_busy(str(actor["id"])):return false
	var state: Dictionary = ensure_state(game)
	var rng: RandomNumberGenerator = game.rng
	var actor_id: String = str(actor["id"])
	if int(state["pending_gold"].get(actor_id,0)) > 0:
		return bool(_market_action(game,actor,"auction_claim").get("ok",false))
	var profile: Dictionary = actor.get("profile",{})
	var risk: float = clampf(float(profile.get("risk",0.5)),0.0,1.0)
	var builds: float = clampf(float(profile.get("builds",0.5)),0.0,1.0)
	var gold: int = int(actor["gold"])
	var cls: String = str(actor.get("class_id","warrior"))
	var inventory: Array = actor.get("inventory",[])
	var equipment: Dictionary = actor.get("equipment",{})
	var set_choices:Dictionary=Economy.npc_set_choices(actor)
	# A cash-constrained or price-sensitive seller may withdraw an old
	# unbid overpriced lot, paying the original sunk listing fee.
	if rng.randf()<0.035:
		for listing in state["listings"]:
			if str(listing["seller_id"])!=actor_id or not _active(listing) or int(listing["highest_bid"])>0 or float(game.time_min)-float(listing["created_at"])<90.0:continue
			var fair: int=estimate_price(listing["item"],game)
			if int(listing["buy_now"])>roundi(float(fair)*1.3) and risk<0.7:
				var removed: Dictionary=_market_action(game,actor,"auction_cancel",{"listing_id":str(listing["id"])})
				if removed.get("ok",false):
					actor["activity"]="Пересматривает цену непроданного лота"
					return true
	# Try selling authentic surplus. Valuable items are not automatically
	# posted if they are good enough to equip as an immediate upgrade.
	if not inventory.is_empty() and gold>=2 and rng.randf()<0.05+0.07*builds and _count_seller(state,actor_id)<MAX_PER_SELLER:
		if _list_sampled_surplus(game,actor,risk,set_choices):return true
	var listings: Array = state["listings"]
	if listings.is_empty() or gold < 100 or rng.randf() > 0.08+0.10*builds:
		return false
	var reserve: int = maxi(60,roundi(float(gold)*(0.35-0.18*risk)))
	var money: int = gold-reserve
	var chosen: Dictionary = {}
	var chosen_bid: int = 0
	var should_buy: bool = false
	var best_value: float = 0.0
	var reserved: Dictionary = _reserved_lots(game)
	var bidder_count: int = _count_bidder(state,actor_id)
	for i in range(mini(26,listings.size())):
		var listing: Dictionary = listings[rng.randi_range(0,listings.size()-1)]
		if not _active(listing) or _is_expired(game,listing) or str(listing["seller_id"]) == actor_id or str(listing["bidder_id"]) == actor_id:
			continue
		var terms: Dictionary = _lot_terms(game,actor,state,listing,reserved,bidder_count)
		if not terms.get("can_bid",false) and not terms.get("can_buy",false): continue
		var item: Dictionary = listing["item"]
		var collection: bool = Economy.npc_collection_interest(actor,item)
		if not Economy.can_equip_item(actor,item) and not collection:
			continue
		var old: Dictionary = equipment.get(str(item["slot"]),{})
		var delta: float = Economy.item_score(item,cls)-Economy.item_score(old,cls)
		if not str(item.get("set_id","")).is_empty() or not str(old.get("set_id","")).is_empty():
			delta = float(Economy.compare_items(actor,item)["score_delta"])
		var protected: bool = Economy.npc_protected_loot(item)
		if protected and not collection and Economy.npc_loot_intent(actor,item,set_choices) != "equip":
			continue
		if not collection and delta <= maxf(0.5,Economy.item_score(old,cls)*0.06):
			continue
		var fair: int = estimate_price(item,game)
		var cap: int = mini(money,roundi(float(fair)*(0.80+0.55*risk)))
		if protected:
			# A collector can purchase a missing actual discovery, not another
			# copy of a completed entry. Respect real reserves before bidding.
			var rare_money: int = gold-maxi(reserve,Economy.npc_gold_reserve(actor))
			cap = mini(cap,maxi(0,rare_money))
			if collection:
				delta = maxf(delta, maxf(4.0,Economy.item_score(old,cls)*0.18))
		var bid_amount: int = int(terms["bid_min"])
		var buy_price: int = int(terms["buy_debit"])
		var buy: bool = terms["can_buy"] and buy_price <= cap and (not terms["can_bid"] or rng.randf()<0.65 or bid_amount >= buy_price)
		var cost: int = buy_price if buy else bid_amount
		if cost <= 0 or cost > cap or (not buy and not terms["can_bid"]):
			continue
		var value: float = delta/pow(float(cost),0.60)
		if value > best_value:
			best_value = value
			chosen = listing
			chosen_bid = bid_amount
			should_buy = buy
	if chosen.is_empty():
		return false
	var result: Dictionary = _market_action(game,actor,"auction_buy",{"listing_id":str(chosen["id"])}) if should_buy else _market_action(game,actor,"auction_bid",{"listing_id":str(chosen["id"]),"amount":chosen_bid})
	if result.get("ok",false):
		actor["activity"] = "Покупает экипировку на аукционе" if should_buy else "Делает ставку на аукционе"
		if should_buy and not bool(result.get("pending",false)):
			Economy.quick_equip(actor)
		return true
	return false
