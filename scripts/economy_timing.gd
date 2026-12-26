extends RefCounted
## Canonical noncombat economy adapter. The scheduler owns time, actor locks,
## seeds and receipts; this adapter owns actual inputs, capacity and identities.
## No worker, global reward RNG, save, yield, simulated result or fake item.
const Economy=preload("res://scripts/economy.gd")
const Auction=preload("res://scripts/auction.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const ADAPTER="economy_v1"
const MAX_UNITS=10000
const MARKER="activity_economy_hold"
const KINDS=["pack_open","pack_buy","equip","quick_equip","unequip","upgrade","sell","sell_rarity","buy_gear","buy_crystals","daily","collection_claim","tower_claim","auction_list","auction_buy","auction_bid","auction_cancel","auction_claim","cosmetic_equip","title_equip"]
const MARKET_KINDS=["auction_list","auction_buy","auction_bid","auction_cancel","auction_claim"]

static func _bad(message:String)->Dictionary:return {"ok":false,"error":message}
static func _ok(data:Dictionary={})->Dictionary:
	data["ok"]=true;data["error"]="";return data
static func supported(kind:String)->bool:return kind in KINDS
static func _empty_reserve()->Dictionary:return {"gold":0,"crystals":0,"budget":0,"keys":{}}
static func _empty_incoming()->Dictionary:return {"gold":0,"crystals":0,"donated":0,"keys":{}}
static func _noop()->Dictionary:return _ok({"pending":false,"count":0,"items":[]})
static func _text(args:Dictionary,key:String)->String:
	var value:Variant=args.get(key,"")
	return str(value) if value is String else ""
static func _int(args:Dictionary,key:String,default_value:int=-1)->int:
	var value:Variant=args.get(key,default_value)
	return int(value) if value is int else -2147483648
static func _actor(game,id:String)->Dictionary:
	var a:Dictionary=game.get_actor(id)
	return a if str(a.get("id",""))==id else {}
static func _calendar(game)->float:
	return float(game.calendar_minutes()) if game.has_method("calendar_minutes") else float(game.time_min)
static func _marker(job_id:String,ctx:Dictionary)->Dictionary:
	return {"job_id":job_id,"digest":ctx["digest"],"reserve":ctx["reserve"].duplicate(true),"incoming":ctx["incoming"].duplicate(true)}
static func _digest_context(ctx:Dictionary)->String:
	var plain:Dictionary=ctx.duplicate(true);plain.erase("digest")
	return Worker.digest(plain)
static func _new_context(actor:Dictionary,kind:String,calendar:float)->Dictionary:
	return {"adapter":ADAPTER,"actor_id":str(actor["id"]),"kind":kind,"args":{},"units":1,"start_calendar":calendar,
		"reserve":_empty_reserve(),"incoming":_empty_incoming(),"items":[],"slots":{},"lot":{},"claim":0,"guard":{},"cash_need":false}
static func _guard(ctx:Dictionary,actor:Dictionary,fields:Array)->void:
	for field in fields:
		var value:Variant=actor.get(field)
		ctx["guard"][field]=value.duplicate(true) if value is Dictionary or value is Array else value
static func _valid_resource_map(map:Variant,fields:Array)->bool:
	if not map is Dictionary or map.size()!=fields.size()+1 or not map.get("keys") is Dictionary:return false
	for key in fields:
		if not map.get(key) is int or int(map[key])<0 or int(map[key])>Economy.MAX_BALANCE:return false
	for key in map["keys"]:
		if key=="free" or Economy.pack_info(str(key)).is_empty() or not map["keys"][key] is int or int(map["keys"][key])<0 or int(map["keys"][key])>Economy.MAX_KEYS:return false
	return true

static func _capacity_ok(actor:Dictionary,ctx:Dictionary,withdrawn:bool)->bool:
	var reserve:Dictionary=ctx["reserve"];var incoming:Dictionary=ctx["incoming"]
	for key in ["gold","crystals","budget","donated"]:
		var value:int=int(actor.get(key,0));var down:int=int(reserve.get(key,0));var up:int=int(incoming.get(key,0))
		if key=="budget" and value==-1 and str(actor.get("budget_mode",""))=="sandbox":
			if down!=0 or up!=0:return false
			continue
		if value<0 or value>Economy.MAX_BALANCE:return false
		if not withdrawn and down>value:return false
		if value+(down if withdrawn else 0)+up>Economy.MAX_BALANCE:return false
	var keys:Variant=actor.get("keys",{})
	if not keys is Dictionary:return false
	var packs:Dictionary={}
	for id in reserve["keys"]:packs[id]=true
	for id in incoming["keys"]:packs[id]=true
	for id in packs:
		var value:int=int(keys.get(id,0));var down:int=int(reserve["keys"].get(id,0));var up:int=int(incoming["keys"].get(id,0))
		if value<0 or value>Economy.MAX_KEYS or (not withdrawn and down>value) or value+(down if withdrawn else 0)+up>Economy.MAX_KEYS:return false
	return true

static func _held_index(actor:Dictionary)->Dictionary:
	# A physical item stays in its current owner's bag or slot until due.
	# Its ID appears once, not as a second copied object in scheduler data.
	var out:Dictionary={}
	var bag:Variant=actor.get("inventory",[]);var gear:Variant=actor.get("equipment",{})
	if not bag is Array or not gear is Dictionary:return {}
	for item in bag:
		if not item is Dictionary:continue
		var id:String=str(item.get("id",""))
		if id.is_empty() or out.has(id):return {}
		out[id]={"item":item,"where":"inventory"}
	for slot in gear:
		var item:Variant=gear[slot]
		if not item is Dictionary or item.is_empty():continue
		var id:String=str(item.get("id",""))
		if id.is_empty() or out.has(id):return {}
		out[id]={"item":item,"where":"equipment:"+str(slot)}
	return out
static func _entry_owned(actor:Dictionary,entry:Dictionary)->bool:
	if entry.is_empty() or not entry.get("item") is Dictionary:return false
	var item:Dictionary=entry["item"]
	# Legacy owned item IDs are valid in their actual old owner inventory.
	return not item.has("owner_id") or str(item["owner_id"])==str(actor["id"])
static func _add_item(ctx:Dictionary,actor:Dictionary,index:Dictionary,id:String,bag_only:bool=false,unique_hint:bool=false)->bool:
	var entry:Dictionary=index.get(id,{})
	if not _entry_owned(actor,entry) or (bag_only and entry["where"]!="inventory"):return false
	if not unique_hint:
		for row in ctx["items"]:
			if row["id"]==id:return true
	var digest:String=Worker.digest(entry["item"])
	if digest.is_empty():return false
	ctx["items"].append({"id":id,"where":entry["where"],"digest":digest})
	return true
static func _slot_guard(ctx:Dictionary,actor:Dictionary,index:Dictionary,slot:String)->bool:
	var item:Dictionary=actor.get("equipment",{}).get(slot,{})
	var id:String=str(item.get("id",""))
	ctx["slots"][slot]=id
	return id.is_empty() or _add_item(ctx,actor,index,id)
static func _refs_valid(ctx:Dictionary,actor:Dictionary)->bool:
	if ctx["items"].is_empty() and ctx["slots"].is_empty():return true
	var index:Dictionary=_held_index(actor)
	var seen:Dictionary={}
	for ref in ctx["items"]:
		if not ref is Dictionary or not ref.get("id") is String or not ref.get("where") is String or not ref.get("digest") is String:return false
		var id:String=ref["id"];var entry:Dictionary=index.get(id,{})
		if seen.has(id) or not _entry_owned(actor,entry) or entry["where"]!=ref["where"] or Worker.digest(entry["item"])!=ref["digest"]:return false
		seen[id]=true
	for slot in ctx["slots"]:
		if not slot in Economy.SLOTS or not ctx["slots"][slot] is String or str(actor.get("equipment",{}).get(slot,{}).get("id",""))!=ctx["slots"][slot]:return false
	return true

static func _incoming_reward(ctx:Dictionary,reward:Dictionary)->void:
	ctx["incoming"]["gold"]=int(reward.get("gold",0));ctx["incoming"]["crystals"]=int(reward.get("crystals",0))
	ctx["incoming"]["keys"]=reward.get("keys",{}).duplicate(true)
static func _actual_collection(actor:Dictionary,id:String)->Dictionary:
	for row in Economy.collection_catalog(actor):
		if row["id"]==id:return row
	return {}
static func _actual_tower(actor:Dictionary,floor:int)->Dictionary:
	for row in Economy.tower_milestone_catalog(actor):
		if int(row["floor"])==floor:return row
	return {}
static func _offer(offer_id:String)->Dictionary:
	for row in Economy.crystal_offers():
		if row["id"]==offer_id:return row
	return {}

static func _pending_market_count(game,kind:String)->int:
	var count:int=0
	for job in Scheduler.ensure_data(game)["jobs"].values():
		var ctx:Dictionary=job.get("context",{})
		if ctx.get("adapter")==ADAPTER and ctx.get("kind")==kind:count+=1
	return count
static func _lot_reserved(game,id:String)->bool:
	for job in Scheduler.ensure_data(game)["jobs"].values():
		var ctx:Dictionary=job.get("context",{})
		if ctx.get("adapter")==ADAPTER and str(ctx.get("lot",{}).get("id",""))==id:return true
	return false
static func _listing_state_valid(state:Dictionary)->bool:
	return state.get("listings") is Array and state.get("pending_gold") is Dictionary
static func _safe_lot(state:Dictionary,id:String)->Dictionary:
	if not state.get("listings") is Array or id.is_empty():return {}
	for row in state["listings"]:
		if not row is Dictionary:return {}
		if str(row.get("id",""))==id:return row
	return {}
static func _market_state(game,kind:String)->Dictionary:
	if kind in MARKET_KINDS:return Auction.ensure_state(game)
	var state:Variant=game.get("auction_state")
	return state if state is Dictionary else {}
static func _plan_market(game,actor:Dictionary,ctx:Dictionary,params:Dictionary)->Dictionary:
	var kind:String=ctx["kind"];var state:Dictionary=Auction.ensure_state(game)
	var actor_id:String=ctx["actor_id"]
	if not _listing_state_valid(state) or not Auction._valid_wallet(actor):return _bad("Кошелёк или аукцион недоступен.")
	if kind=="auction_claim":
		var owed:int=int(state["pending_gold"].get(actor_id,0))
		var amount:int=mini(owed,Economy.MAX_BALANCE-int(actor["gold"]))
		if amount<=0:return _bad("Нет доступной выплаты или места в кошельке.")
		ctx["claim"]=amount;ctx["incoming"]["gold"]=amount
		return _ok(ctx)
	if kind!="auction_cancel" and int(state["pending_gold"].get(actor_id,0))>0:return _bad("Сначала получите ожидающие выплаты.")
	if kind=="auction_list":
		var id:String=_text(params,"item_id");var start_price:int=_int(params,"start_price");var buy_price:int=_int(params,"buy_now",0);var duration:int=_int(params,"duration",180)
		if start_price<1 or start_price>Auction.MAX_PRICE or buy_price<0 or buy_price>Auction.MAX_PRICE or (buy_price>0 and buy_price<start_price) or duration<Auction.MIN_DURATION or duration>Auction.MAX_DURATION:return _bad("Некорректная цена или срок лота.")
		if state["listings"].size()+_pending_market_count(game,"auction_list")>=Auction.MAX_LISTINGS or Auction._count_seller(state,actor_id)>=Auction.MAX_PER_SELLER:return _bad("Лимит активных лотов.")
		if int(state.get("next_id",0))<1 or int(state["next_id"])>=Economy.MAX_BALANCE:return _bad("Лимит идентификаторов аукциона.")
		var index:Dictionary=_held_index(actor)
		if not _add_item(ctx,actor,index,id,true):return _bad("Предмет продажи не находится у владельца в сумке.")
		var item:Dictionary=index[id]["item"]
		if not item.has("owner_id") and not id.begins_with(actor_id+":"):return _bad("Предмет не зарегистрирован у владельца.")
		if item.has("auction_last_trade_at") and float(game.time_min)-float(item["auction_last_trade_at"])<Auction.RELIST_COOLDOWN:return _bad("Недавно купленный предмет нельзя сразу перепродать.")
		ctx["args"]={"item_id":id,"start_price":start_price,"buy_now":buy_price,"duration":duration}
		ctx["reserve"]["gold"]=Auction.listing_fee(start_price)
		ctx["cash_need"]=int(actor["gold"])<Economy.npc_gold_reserve(actor)
		return _ok(ctx)
	var listing_id:String=_text(params,"listing_id")
	var listing:Dictionary=Auction._find(state,listing_id)
	if listing.is_empty() or not Auction._active(listing) or Auction._is_expired(game,listing) or _lot_reserved(game,listing_id):return _bad("Лот недоступен или занят другим действием.")
	# A timed interaction must FINISH before real expiry. Passive expiry is
	# never shifted by a bid/purchase/cancel reservation at the last instant.
	if Scheduler.now_ms(game)+1000>=Scheduler.to_ms(float(listing["expires_at"])):return _bad("Срок лота истечёт до завершения действия.")
	var seller:Dictionary=_actor(game,str(listing["seller_id"]))
	if seller.is_empty() or not Auction._valid_wallet(seller):return _bad("Продавец недоступен.")
	var held:Dictionary=listing.get("item",{})
	if held.is_empty() or str(held.get("owner_id",""))!=Auction._escrow_id(listing_id):return _bad("Нарушена собственность лота.")
	var old_bid:int=int(listing.get("highest_bid",0));var old_id:String=str(listing.get("bidder_id",""))
	if old_bid>0 and not Auction._valid_wallet(_actor(game,old_id)):return _bad("Предыдущая ставка недоступна.")
	ctx["lot"]={"id":listing_id,"digest":Worker.digest(listing)}
	ctx["args"]={"listing_id":listing_id}
	match kind:
		"auction_cancel":
			if actor_id!=str(listing["seller_id"]) or old_bid>0:return _bad("Нельзя отменить чужой лот или действующую ставку.")
		"auction_buy":
			if actor_id==str(listing["seller_id"]) or Economy._has_owned_id(actor,str(held["id"])):return _bad("Невозможно выкупить свой или уже полученный предмет.")
			var price:int=int(listing.get("buy_now",0))
			if price<=0:return _bad("Для лота доступен только аукцион.")
			ctx["reserve"]["gold"]=price-old_bid if old_id==actor_id else price
		"auction_bid":
			if actor_id==str(listing["seller_id"]):return _bad("Нельзя ставить на собственный лот.")
			var amount:int=_int(params,"amount")
			if amount<Auction._next_bid(listing) or amount>Auction.MAX_PRICE or (int(listing["buy_now"])>0 and amount>=int(listing["buy_now"])):return _bad("Ставка не соответствует шагу или цене выкупа.")
			if old_id!=actor_id and Auction._count_bidder(state,actor_id)>=Auction.MAX_PER_BIDDER:return _bad("Лимит активных ставок.")
			ctx["reserve"]["gold"]=amount-old_bid if old_id==actor_id else amount
			ctx["args"]["amount"]=amount
		_:return _bad("Неизвестное действие рынка.")
	return _ok(ctx)

static func _plan(game,actor:Dictionary,kind:String,params:Dictionary)->Dictionary:
	var ctx:Dictionary=_new_context(actor,kind,_calendar(game))
	if kind in MARKET_KINDS:return _plan_market(game,actor,ctx,params)
	match kind:
		"pack_buy":
			var id:String=_text(params,"pack_id");var pack:Dictionary=Economy.pack_info(id)
			if pack.is_empty() or id=="free":return _bad("Этот сундук нельзя купить.")
			var count:int=_int(params,"count",1);var currency:String=str(pack["currency"]);var price:int=int(pack["price"])
			var capacity:int=Economy.MAX_KEYS-int(actor.get("keys",{}).get(id,0))
			if count==-1:count=mini(capacity,mini(Economy.MAX_PURCHASE_COUNT,floori(float(actor[currency])/float(price))))
			if count<1 or count>Economy.MAX_PURCHASE_COUNT or count>capacity:return _bad("Недопустимое количество или недостаточно места для ключей.")
			ctx["units"]=count;ctx["args"]={"pack_id":id,"count":count};ctx["reserve"][currency]=price*count;ctx["incoming"]["keys"][id]=count
		"pack_open":
			var id:String=_text(params,"pack_id")
			if Economy.pack_info(id).is_empty():return _bad("Неизвестный пак.")
			var available:int=Economy.available_pack_count(actor,id,float(ctx["start_calendar"]))
			var count:int=_int(params,"count",1)
			if count==-1:count=available
			if count<1 or count>available or count>MAX_UNITS:return _bad("Недостаточно сундуков или откройте не более 10000 за раз.")
			if int(actor.get("item_seq",0))>Economy.MAX_BALANCE-count:return _bad("Лимит идентификаторов предметов.")
			ctx["units"]=count;ctx["args"]={"pack_id":id,"count":count}
			if id!="free":ctx["reserve"]["keys"][id]=count
			_guard(ctx,actor,["level","class_id","vip","pity","last_free_chest","free_chests_used"])
		"buy_gear":
			var slot:String=_text(params,"slot")
			if not slot in Economy.SLOTS:return _bad("Неизвестный товар.")
			if int(actor.get("item_seq",0))>=Economy.MAX_BALANCE:return _bad("Лимит идентификаторов предметов.")
			ctx["args"]={"slot":slot};ctx["reserve"]["gold"]=Economy.shop_gear_price(actor)
			_guard(ctx,actor,["level","class_id"])
		"buy_crystals":
			var id:String=_text(params,"offer_id");var offer:Dictionary=_offer(id);var count:int=_int(params,"count",1)
			if offer.is_empty() or count<1 or count>100:return _bad("Недопустимое количество или набор кристаллов.")
			var cost:int=int(offer["price"])*count
			ctx["units"]=count;ctx["args"]={"offer_id":id,"count":count}
			if int(actor.get("budget",0))!=-1:ctx["reserve"]["budget"]=cost
			ctx["incoming"]["crystals"]=int(offer["crystals"])*count;ctx["incoming"]["donated"]=cost
			_guard(ctx,actor,["budget_mode","donated","vip"])
		"upgrade","equip","unequip","quick_equip","sell","sell_rarity":
			var index:Dictionary=_held_index(actor)
			if index.is_empty() and (not actor.get("inventory",[]).is_empty() or not actor.get("equipment",{}).is_empty()):return _bad("Повторяющийся или повреждённый предмет.")
			if kind=="upgrade":
				var id:String=_text(params,"item_id")
				if not _add_item(ctx,actor,index,id):return _bad("Предмет не найден.")
				var item:Dictionary=index[id]["item"];var cost:int=Economy.upgrade_cost(item)
				if cost<=0 or Economy.upgrade_chance(item)<=0.0:return _bad("Предмет полностью улучшен.")
				ctx["args"]={"item_id":id};ctx["reserve"]["gold"]=cost
			elif kind in ["sell","sell_rarity"]:
				var ids:Array=[]
				if kind=="sell":
					var id:String=_text(params,"item_id")
					if id.is_empty():return _bad("Предмет продажи не найден.")
					ids.append(id)
				else:
					var rarity:int=_int(params,"rarity")
					if rarity<0 or rarity>=Economy.RARITY_NAMES.size():return _bad("Неизвестная редкость.")
					var supplied:Variant=params.get("item_ids",null)
					if supplied!=null and not supplied is Array:return _bad("Некорректный список предметов.")
					var selected:Dictionary={}
					if supplied is Array:
						for id in supplied:
							if not id is String or selected.has(id):return _bad("Повторяющийся предмет продажи.")
							selected[id]=true
					var bag:Array=actor.get("inventory",[])
					for i in range(bag.size()-1,-1,-1):
						var item:Dictionary=bag[i];var id:String=str(item["id"])
						if int(item.get("rarity",0))==rarity and (supplied==null or selected.has(id)):ids.append(id)
					if supplied!=null and ids.size()!=supplied.size():return _bad("Не все предметы указанной редкости доступны.")
				if ids.is_empty():return _noop()
				if ids.size()>MAX_UNITS:return _bad("Разделите продажу на действия не более 10000 предметов.")
				var price:int=0
				for id in ids:
					if not _add_item(ctx,actor,index,str(id),true,true):return _bad("Предмет продажи не принадлежит сумке.")
					var value:int=clampi(int(index[id]["item"].get("sell_price",0)),0,Economy.MAX_BALANCE)
					if price>Economy.MAX_BALANCE-value:return _bad("Достигнут лимит игрового кошелька.")
					price+=value
				ctx["units"]=ids.size();ctx["args"]={"item_ids":ids};ctx["incoming"]["gold"]=price
			elif kind=="unequip":
				var slot:String=_text(params,"slot")
				if not slot in Economy.SLOTS or not _slot_guard(ctx,actor,index,slot) or str(ctx["slots"].get(slot,"")).is_empty():return _bad("Слот уже пуст.")
				ctx["args"]={"slot":slot}
			else:
				var chosen:Array=[]
				if kind=="equip":
					var id:String=_text(params,"item_id")
					if not _add_item(ctx,actor,index,id,true):return _bad("Предмет не находится в сумке.")
					var reason:String=Economy.equip_rejection(actor,index[id]["item"])
					if not reason.is_empty():return _bad(reason)
					chosen.append(id)
				else:
					# Read-only choice on a detached actual actor snapshot. The
					# due transaction uses these exact selected physical IDs,
					# not newly arrived passive gear or a second equipment search.
					var preview:Dictionary=Economy.quick_equip(actor.duplicate(true))
					if not preview.get("ok",false):return preview
					for item in preview.get("items",[]):chosen.append(str(item["id"]))
					if chosen.is_empty():return _noop()
				for id in chosen:
					if not _add_item(ctx,actor,index,str(id),true) or not _slot_guard(ctx,actor,index,str(index[id]["item"]["slot"])):return _bad("Предмет экипировки недоступен.")
				ctx["units"]=chosen.size();ctx["args"]={"item_ids":chosen}
				_guard(ctx,actor,["class_id","level"])
		"daily":
			if not Economy.daily_available(actor,float(ctx["start_calendar"])):return _bad("Ежедневный подарок уже получен.")
			var benefits:Dictionary=Economy.vip_benefits(int(actor.get("vip",0)))
			ctx["incoming"]["gold"]=mini(int(benefits["daily_gold"]),Economy.MAX_BALANCE-int(actor["gold"]))
			ctx["incoming"]["crystals"]=mini(int(benefits["daily_crystals"]),Economy.MAX_BALANCE-int(actor["crystals"]))
			for pack in ["normal","elite","legendary"]:
				ctx["incoming"]["keys"][pack]=mini(int(benefits["daily_"+pack+"_keys"]),Economy.MAX_KEYS-int(actor["keys"].get(pack,0)))
			_guard(ctx,actor,["vip","last_daily"])
		"collection_claim":
			var id:String=_text(params,"collection_id");var row:Dictionary=_actual_collection(actor,id)
			if row.is_empty() or not bool(row.get("can_claim",false)):return _bad("Коллекция ещё не собрана или уже получена.")
			ctx["args"]={"collection_id":id};_incoming_reward(ctx,row["rewards"])
		"tower_claim":
			var floor:int=_int(params,"floor");var row:Dictionary=_actual_tower(actor,floor)
			if row.is_empty() or not bool(row.get("can_claim",false)):return _bad("Этаж не покорён или награда уже получена.")
			ctx["args"]={"floor":floor};_incoming_reward(ctx,row["rewards"])
		"cosmetic_equip":
			var slot:String=_text(params,"slot");var id:String=_text(params,"cosmetic_id")
			var preview:Dictionary=Economy.equip_cosmetic(actor.duplicate(true),slot,id)
			if not preview.get("ok",false):return preview
			ctx["args"]={"slot":slot,"cosmetic_id":id}
		"title_equip":
			if not params.get("title","") is String:return _bad("Неизвестное звание.")
			var title:String=str(params.get("title",""))
			if not title.is_empty() and not title in actor.get("titles",[]):return _bad("Это звание ещё не получено.")
			ctx["args"]={"title":title}
		_:return _bad("Неизвестное действие экономики.")
	return _ok(ctx)

static func start_scheduled(game,actor:Dictionary,kind:String,args:Dictionary={})->Dictionary:
	if not supported(kind) or actor.is_empty() or not is_same(_actor(game,str(actor.get("id",""))),actor):return _bad("Нет реального владельца или действия.")
	var id:String=str(actor["id"])
	if actor.has(MARKER) or Scheduler.is_busy(game,id):return _bad("Герой уже занят другим действием.")
	# Legacy manual battle lock remains authoritative during migration.
	if game.has_method("activity_busy") and game.activity_busy(id):return _bad("Герой уже занят другим действием.")
	var planned:Dictionary=_plan(game,actor,kind,args)
	if not planned.get("ok",false) or (planned.has("pending") and not planned["pending"]):return planned
	planned.erase("ok");planned.erase("error")
	if not _valid_resource_map(planned["reserve"],["gold","crystals","budget"]) or not _valid_resource_map(planned["incoming"],["gold","crystals","donated"]) or not _capacity_ok(actor,planned,false):
		return _bad("Недостаточно свободных ресурсов или места для награды.")
	if not _verify_quote(planned,actor,_market_state(game,kind)):return _bad("Некорректная смета действия.")
	var units:int=planned["units"]
	# Fail closed on older staging schedulers that still silently clamp bulk.
	if units<1 or units>MAX_UNITS or Scheduler.noncombat_duration_ms(kind,units)!=units*1000:return _bad("Недопустимая длительность; разделите действие.")
	planned["digest"]=_digest_context(planned)
	if str(planned["digest"]).is_empty():return _bad("Некорректный переносимый резерв.")
	var ticket:Dictionary=Scheduler.reserve_activity(game,kind,planned,[id],{},units)
	if not ticket.get("ok",false):return ticket
	# Exactly one main-thread transaction, no callback/yield/save before
	# both scheduler and actual currency/key/claim reservations exist.
	for key in ["gold","crystals","budget"]:
		var amount:int=int(planned["reserve"][key])
		if amount>0:actor[key]=int(actor[key])-amount
	for pack in planned["reserve"]["keys"]:
		actor["keys"][pack]=int(actor["keys"][pack])-int(planned["reserve"]["keys"][pack])
	if int(planned["claim"])>0:
		var state:Dictionary=Auction.ensure_state(game);var remaining:int=int(state["pending_gold"][id])-int(planned["claim"])
		if remaining==0:state["pending_gold"].erase(id)
		else:state["pending_gold"][id]=remaining
	actor[MARKER]=_marker(str(ticket["job_id"]),planned)
	ticket["pending"]=true;ticket["units"]=units
	return ticket

static func _valid_context_shape(ctx:Variant)->bool:
	if not ctx is Dictionary or ctx.get("adapter")!=ADAPTER or not ctx.get("actor_id") is String or not supported(str(ctx.get("kind",""))):return false
	if not ctx.get("args") is Dictionary or not ctx.get("guard") is Dictionary or not ctx.get("units") is int or int(ctx["units"])<1 or int(ctx["units"])>MAX_UNITS:return false
	if not ctx.get("start_calendar") is float and not ctx.get("start_calendar") is int:return false
	if not is_finite(float(ctx["start_calendar"])) or not ctx.get("items") is Array or not ctx.get("slots") is Dictionary or not ctx.get("lot") is Dictionary or not ctx.get("claim") is int or int(ctx["claim"])<0 or int(ctx["claim"])>Economy.MAX_BALANCE or not ctx.get("cash_need") is bool:return false
	if not _valid_resource_map(ctx.get("reserve"),["gold","crystals","budget"]) or not _valid_resource_map(ctx.get("incoming"),["gold","crystals","donated"]):return false
	return ctx.get("digest","")==_digest_context(ctx) and not str(ctx.get("digest","")).is_empty()
static func _reservation_valid(job:Dictionary,actor:Dictionary,market:Dictionary)->bool:
	var ctx:Variant=job.get("context")
	if not _valid_context_shape(ctx):return false
	var id:String=str(job.get("id",""))
	if job.get("kind")!=ctx["kind"] or job.get("real_ids")!=[str(actor.get("id",""))] or ctx["actor_id"]!=str(actor.get("id","")) or not job.get("result") is Dictionary or job["result"].get("interaction_units")!=ctx["units"]:return false
	if actor.get(MARKER)!=_marker(id,ctx) or not _capacity_ok(actor,ctx,true) or not _refs_valid(ctx,actor):return false
	for field in ctx["guard"]:
		if actor.get(field)!=ctx["guard"][field]:return false
	if not ctx["lot"].is_empty():
		if not _listing_state_valid(market):return false
		var lot:Dictionary=_safe_lot(market,str(ctx["lot"].get("id","")))
		if lot.is_empty() or not Auction._active(lot) or Worker.digest(lot)!=ctx["lot"].get("digest","") or int(job.get("end_ms",0))>=Scheduler.to_ms(float(lot["expires_at"])):return false
	if int(ctx["claim"])>0 and (ctx["kind"]!="auction_claim" or ctx["incoming"]["gold"]!=ctx["claim"]):return false
	return true

static func rollback_scheduled_start(game,job_id:String)->bool:
	var j:Dictionary=Scheduler.job(game,job_id);var ctx:Dictionary=j.get("context",{})
	var actor:Dictionary=_actor(game,str(ctx.get("actor_id","")))
	if actor.is_empty() or j.get("status")!="timed" or not _reservation_valid(j,actor,_market_state(game,str(ctx.get("kind","")))):return false
	if not Scheduler.rollback_start(game,job_id):return false
	for key in ["gold","crystals","budget"]:
		var amount:int=int(ctx["reserve"][key])
		if amount>0:actor[key]=int(actor[key])+amount
	for pack in ctx["reserve"]["keys"]:actor["keys"][pack]=int(actor["keys"].get(pack,0))+int(ctx["reserve"]["keys"][pack])
	if int(ctx["claim"])>0:
		var state:Dictionary=Auction.ensure_state(game);var aid:String=ctx["actor_id"]
		state["pending_gold"][aid]=int(state["pending_gold"].get(aid,0))+int(ctx["claim"])
	actor.erase(MARKER)
	return true

static func _has_ref(ctx:Dictionary,id:String,bag_only:bool=false)->bool:
	for row in ctx["items"]:
		if str(row.get("id",""))==id and (not bag_only or row.get("where")=="inventory"):return true
	return false

static func _verify_quote(ctx:Dictionary,actor:Dictionary,market:Dictionary)->bool:
	# Validate exact inputs and outputs, not the mere presence of a saved
	# marker. A changed/corrupt quote must never burn money, yield free gear,
	# acquire an unreserved item or charge a second time.
	var kind:String=ctx["kind"];var args:Dictionary=ctx["args"];var units:int=int(ctx["units"])
	var reserve:Dictionary=_empty_reserve();var incoming:Dictionary=_empty_incoming()
	var multi:bool=kind in ["pack_buy","pack_open","buy_crystals","sell","sell_rarity","quick_equip"]
	if not multi and units!=1:return false
	if kind!="auction_claim" and int(ctx["claim"])!=0:return false
	if kind not in ["auction_buy","auction_bid","auction_cancel"] and not ctx["lot"].is_empty():return false
	match kind:
		"pack_buy":
			var id:String=_text(args,"pack_id");var pack:Dictionary=Economy.pack_info(id);var count:int=_int(args,"count")
			if id=="free" or pack.is_empty() or count<1 or count>Economy.MAX_PURCHASE_COUNT or count!=units:return false
			reserve[str(pack["currency"])]=count*int(pack["price"]);incoming["keys"][id]=count
		"pack_open":
			var id:String=_text(args,"pack_id");var count:int=_int(args,"count")
			if Economy.pack_info(id).is_empty() or count<1 or count!=units or int(actor.get("item_seq",0))>Economy.MAX_BALANCE-count:return false
			if id=="free":
				if Economy.available_pack_count(actor,id,float(ctx["start_calendar"]))<count:return false
			else:reserve["keys"][id]=count
		"buy_gear":
			if not _text(args,"slot") in Economy.SLOTS or int(actor.get("item_seq",0))>=Economy.MAX_BALANCE:return false
			reserve["gold"]=Economy.shop_gear_price(actor)
		"buy_crystals":
			var offer:Dictionary=_offer(_text(args,"offer_id"));var count:int=_int(args,"count")
			if offer.is_empty() or count<1 or count>100 or count!=units:return false
			var cost:int=int(offer["price"])*count
			if int(actor.get("budget",0))!=-1:reserve["budget"]=cost
			incoming["donated"]=cost;incoming["crystals"]=int(offer["crystals"])*count
		"upgrade":
			var id:String=_text(args,"item_id");var item:Dictionary=Economy.find_item(actor,id)
			if not _has_ref(ctx,id) or item.is_empty() or Economy.upgrade_cost(item)<=0 or Economy.upgrade_chance(item)<=0.0:return false
			reserve["gold"]=Economy.upgrade_cost(item)
		"sell","sell_rarity":
			var ids:Variant=args.get("item_ids",[])
			if not ids is Array or ids.is_empty() or ids.size()!=units or (kind=="sell" and units!=1):return false
			var price:int=0;var seen:Dictionary={};var index:Dictionary=_held_index(actor);var reserved_ids:Dictionary={}
			for ref in ctx["items"]:
				if ref.get("where")=="inventory":reserved_ids[ref["id"]]=true
			for id in ids:
				if not id is String or seen.has(id) or not reserved_ids.has(id) or not index.has(id):return false
				seen[id]=true
				var item:Dictionary=index[id]["item"]
				price+=clampi(int(item.get("sell_price",0)),0,Economy.MAX_BALANCE)
				if price>Economy.MAX_BALANCE:return false
			incoming["gold"]=price
		"equip","quick_equip":
			var ids:Variant=args.get("item_ids",[])
			if not ids is Array or ids.is_empty() or ids.size()!=units or (kind=="equip" and units!=1):return false
			var slots:Dictionary={}
			for id in ids:
				if not id is String or not _has_ref(ctx,id,true) or Economy._item_index(actor,id)<0:return false
				var item:Dictionary=Economy.find_item(actor,id);var slot:String=str(item.get("slot",""))
				if slots.has(slot) or not ctx["slots"].has(slot) or not Economy.can_equip_item(actor,item):return false
				slots[slot]=true
		"unequip":
			var slot:String=_text(args,"slot")
			var item:Dictionary=actor.get("equipment",{}).get(slot,{})
			if item.is_empty() or not ctx["slots"].has(slot) or not _has_ref(ctx,str(item.get("id",""))):return false
		"daily":
			if not Economy.daily_available(actor,float(ctx["start_calendar"])):return false
			var benefits:Dictionary=Economy.vip_benefits(int(actor.get("vip",0)))
			# Daily rewards already use actual capped credits. The held headroom
			# may be less than the advertised benefit when submitted near cap.
			incoming=ctx["incoming"].duplicate(true)
			if int(incoming["gold"])>int(benefits["daily_gold"]) or int(incoming["crystals"])>int(benefits["daily_crystals"]) or int(incoming["donated"])!=0:return false
			for pack in incoming["keys"]:
				if pack not in ["normal","elite","legendary"] or int(incoming["keys"][pack])>int(benefits["daily_"+str(pack)+"_keys"]):return false
		"collection_claim","tower_claim":
			var row:Dictionary=_actual_collection(actor,_text(args,"collection_id")) if kind=="collection_claim" else _actual_tower(actor,_int(args,"floor"))
			if not bool(row.get("can_claim",false)):return false
			var rewards:Dictionary=row["rewards"]
			incoming["gold"]=int(rewards["gold"]);incoming["crystals"]=int(rewards["crystals"]);incoming["keys"]=rewards["keys"].duplicate(true)
		"cosmetic_equip":
			if not Economy.equip_cosmetic(actor.duplicate(true),_text(args,"slot"),_text(args,"cosmetic_id")).get("ok",false):return false
		"title_equip":
			if not args.has("title") or not args.get("title","") is String or (not str(args["title"]).is_empty() and not args["title"] in actor.get("titles",[])):return false
		"auction_list":
			var id:String=_text(args,"item_id");var start_price:int=_int(args,"start_price");var buy_price:int=_int(args,"buy_now");var duration:int=_int(args,"duration")
			if not _has_ref(ctx,id,true) or Economy._item_index(actor,id)<0 or start_price<1 or start_price>Auction.MAX_PRICE or buy_price<0 or buy_price>Auction.MAX_PRICE or (buy_price>0 and buy_price<start_price) or duration<Auction.MIN_DURATION or duration>Auction.MAX_DURATION:return false
			reserve["gold"]=Auction.listing_fee(start_price)
		"auction_buy","auction_bid","auction_cancel":
			var lot_id:String=_text(args,"listing_id");var lot:Dictionary=_safe_lot(market,lot_id)
			if str(ctx["lot"].get("id",""))!=lot_id or lot.is_empty() or not lot.get("item") is Dictionary or str(lot["item"].get("owner_id",""))!=Auction._escrow_id(lot_id):return false
			if not lot.get("seller_id") is String or not lot.get("bidder_id") is String or not lot.get("highest_bid") is int or not lot.get("buy_now") is int:return false
			if kind=="auction_cancel":
				if str(lot["seller_id"])!=ctx["actor_id"] or int(lot["highest_bid"])>0:return false
			else:
				if str(lot["seller_id"])==ctx["actor_id"]:return false
				if kind=="auction_buy" and Economy._has_owned_id(actor,str(lot["item"]["id"])):return false
				var price:int=int(lot["buy_now"]) if kind=="auction_buy" else _int(args,"amount")
				if price<=0 or price>Auction.MAX_PRICE:return false
				if kind=="auction_bid" and (price<Auction._next_bid(lot) or (int(lot["buy_now"])>0 and price>=int(lot["buy_now"]))):return false
				if str(lot["bidder_id"])==ctx["actor_id"]:price-=int(lot["highest_bid"])
				if price<0:return false
				reserve["gold"]=price
		"auction_claim":
			if int(ctx["claim"])<=0:return false
			incoming["gold"]=int(ctx["claim"])
		_:return false
	return reserve==ctx["reserve"] and incoming==ctx["incoming"]

static func _execute(game,actor:Dictionary,ctx:Dictionary,job_id:String,seed:int)->Dictionary:
	var args:Dictionary=ctx["args"];var kind:String=ctx["kind"]
	var rng:=RandomNumberGenerator.new();rng.seed=seed
	var result:Dictionary={}
	match kind:
		"pack_open":result=Economy.open_pack(actor,str(args["pack_id"]),int(args["count"]),float(ctx["start_calendar"]),rng)
		"pack_buy":result=Economy.purchase_pack(actor,str(args["pack_id"]),int(args["count"]))
		"buy_gear":result=Economy.buy_gear(actor,str(args["slot"]),rng)
		"buy_crystals":result=Economy.buy_crystals(actor,str(args["offer_id"]),int(args["count"]))
		"upgrade":result=Economy.upgrade(actor,str(args["item_id"]),rng)
		"sell","sell_rarity":result=Economy.sell_ids(actor,args["item_ids"])
		"equip","quick_equip":
			var equipped:Array=[]
			# Every item, slot and eligibility was validated together; no
			# interleaving or new selection between these canonical swaps.
			for id in args["item_ids"]:
				var moved:Dictionary=Economy.equip(actor,str(id))
				if not moved.get("ok",false):return moved
				equipped.append(moved["item"])
			result=_ok({"items":equipped,"count":equipped.size(),"item":equipped[0]})
		"unequip":result=Economy.unequip(actor,str(args["slot"]))
		"daily":result=Economy.claim_daily(actor,float(ctx["start_calendar"]))
		"collection_claim":result=Economy.claim_collection(actor,str(args["collection_id"]))
		"tower_claim":result=Economy.award_tower_milestone(actor,int(args["floor"]))
		"cosmetic_equip":result=Economy.equip_cosmetic(actor,str(args["slot"]),str(args["cosmetic_id"]))
		"title_equip":
			actor["active_title"]=str(args["title"]);result=_ok({"title":str(args["title"])})
		"auction_list":result=Auction.list_item(game,actor,str(args["item_id"]),int(args["start_price"]),int(args["buy_now"]),int(args["duration"]),job_id)
		"auction_bid":result=Auction.bid(game,actor,str(args["listing_id"]),int(args["amount"]),job_id)
		"auction_buy":result=Auction.buy_now(game,actor,str(args["listing_id"]),job_id)
		"auction_cancel":result=Auction.cancel(game,actor,str(args["listing_id"]),job_id)
		"auction_claim":
			var amount:int=int(ctx["claim"])
			var credited:int=Auction._owe(Auction.ensure_state(game),actor,amount)
			result=_ok({"gold":credited,"remaining":int(Auction.ensure_state(game)["pending_gold"].get(str(actor["id"]),0))})
		_:result=_bad("Неизвестный обработчик действия.")
	return result

static func settle_scheduled(game,packet:Dictionary)->Dictionary:
	var id:String=str(packet.get("job_id",""));var j:Dictionary=Scheduler.job(game,id)
	var ctx:Dictionary=j.get("context",{});var actor:Dictionary=_actor(game,str(ctx.get("actor_id","")))
	var market:Dictionary=_market_state(game,str(ctx.get("kind","")))
	var exact:bool=packet.get("kind")==j.get("kind") and packet.get("start_ms")==j.get("start_ms") and packet.get("ended_ms")==j.get("end_ms") and packet.get("duration_ms")==j.get("duration_ms") and packet.get("real_ids")==j.get("real_ids") and packet.get("result")==j.get("result")
	if j.is_empty() or j.get("status")!="settling" or not exact or packet.get("receipt")!=id or packet.get("context")!=ctx or packet.get("reward_seed")!=j.get("reward_seed") or Scheduler.now_ms(game)!=int(j.get("end_ms",-1)) or actor.is_empty() or not _reservation_valid(j,actor,market) or not _verify_quote(ctx,actor,market):
		return _bad("Резерв экономики или владение нарушено; действие остановлено без повторного списания.")
	# All validation first. Restore ONLY existing prepaid input into its
	# isolated wallet for the underlying shared method, not input+live balance
	# (which could overflow or erase a concurrent passive auction payment).
	# Market methods validate the actual settling job and consume prepaid gold
	# directly; no temporary credit or second debit.
	var live:Dictionary={};var live_keys:Dictionary={}
	var market_kind:bool=str(ctx["kind"]) in MARKET_KINDS
	if not market_kind:
		for key in ["gold","crystals","budget"]:
			var amount:int=int(ctx["reserve"][key])
			if amount<=0:continue
			live[key]=actor[key];actor[key]=amount
		for pack in ctx["reserve"]["keys"]:
			var amount:int=int(ctx["reserve"]["keys"][pack])
			if amount<=0:continue
			live_keys[pack]=actor["keys"].get(pack,0);actor["keys"][pack]=amount
	actor.erase(MARKER)
	var result:Dictionary=_execute(game,actor,ctx,id,int(packet["reward_seed"]))
	# These methods' validation precedes mutation, and the preflight above
	# fixes every cost/selected item. On an unexpected false keep the hold
	# and the scheduler job instead of discarding resources or rerolling.
	for key in live:actor[key]=live[key]
	for pack in live_keys:actor["keys"][pack]=live_keys[pack]
	if not result.get("ok",false):
		actor[MARKER]=_marker(id,ctx)
		return _bad(str(result.get("error","Не удалось завершить зарезервированное действие.")))
	# Return truthful final live balances, not the temporary prepaid wallet.
	if ctx["kind"]=="pack_open":result["remaining"]=Economy.available_pack_count(actor,str(ctx["args"]["pack_id"]),float(ctx["start_calendar"]))
	if ctx["kind"]=="buy_crystals":result["budget"]=actor["budget"]
	result["canonical_job_id"]=id;result["start_ms"]=int(packet["start_ms"]);result["ended_ms"]=int(packet["ended_ms"]);result["canonical_duration_ms"]=int(packet["duration_ms"])
	return _ok({"result":result,"actor_id":ctx["actor_id"],"action":{"kind":ctx["kind"],"args":ctx["args"].duplicate(true)}})

static func validate_loaded(activity_data:Dictionary,actors_by_id:Dictionary,auction_state:Dictionary)->bool:
	# Legacy snapshots have no timed holds and remain untouched. Validate all
	# additive pending escrow markers before a loader replaces the live world.
	var actor_holds:Dictionary={};var lot_locks:Dictionary={}
	if not activity_data.get("jobs",{}) is Dictionary:return false
	for id in activity_data.get("jobs",{}):
		var job:Variant=activity_data["jobs"][id]
		if not job is Dictionary:return false
		var ctx:Variant=job.get("context",{})
		if not ctx is Dictionary:return false
		if ctx.get("adapter")!=ADAPTER:
			if supported(str(job.get("kind",""))):return false
			continue
		var aid:String=str(ctx.get("actor_id",""));var actor:Variant=actors_by_id.get(aid)
		if not actor is Dictionary or actor_holds.has(aid) or not _reservation_valid(job,actor,auction_state) or not _verify_quote(ctx,actor,auction_state):return false
		actor_holds[aid]=true
		var lot:String=str(ctx.get("lot",{}).get("id",""))
		if not lot.is_empty():
			if lot_locks.has(lot):return false
			lot_locks[lot]=true
	for aid in actors_by_id:
		var actor:Variant=actors_by_id[aid]
		if not actor is Dictionary or (actor.has(MARKER) and not actor_holds.has(aid)):return false
	return true

static func next_passive_ms(game)->int:
	# Independent actual market clock. No actor is made busy by expiry,
	# automatic pending-credit recovery or pruning completed market data.
	var state:Dictionary=Auction.ensure_state(game);var nearest:int=-1
	var now:int=Scheduler.now_ms(game)
	for key in ["next_expiry","next_market_prune","next_pending_check"]:
		var minute:float=float(state.get(key,-1))
		if minute<0.0:continue
		var at:int=maxi(now,Scheduler.to_ms(minute))
		if nearest<0 or at<nearest:nearest=at
	return nearest

static func settle_passive(game,at_ms:int)->Dictionary:
	if Scheduler.now_ms(game)!=at_ms or next_passive_ms(game)!=at_ms:return _bad("Не достигнута каноническая граница аукциона.")
	Auction.tick(game,0.0)
	return _ok({"time_ms":at_ms})
