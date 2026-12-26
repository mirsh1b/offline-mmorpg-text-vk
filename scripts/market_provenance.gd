extends RefCounted
## Pure observer of the authoritative existing auction and item custody.
## Does not call Auction.ensure_state (which can migrate mutable game state),
## invent a price, or replace Auction's quote, escrow or settlement logic.
const Auction=preload("res://scripts/auction.gd")
const Economy=preload("res://scripts/economy.gd")

static func _bad(message:String)->Dictionary:return {"ok":false,"error":message}
static func _text(v:Variant)->bool:return v is String and not v.is_empty()
static func _minute(v:Variant)->bool:return (v is int or v is float) and is_finite(float(v)) and float(v)>=0.0
static func _id(prefix:String,id:Variant)->bool:
	if not _text(id) or not id.begins_with(prefix):return false
	var tail:String=id.substr(prefix.length())
	return tail.is_valid_int() and tail.to_int()>0 and str(tail.to_int())==tail
static func _price(v:Variant,allow_zero:bool=false)->bool:
	return v is int and int(v)>=(0 if allow_zero else 1) and int(v)<=Auction.MAX_PRICE
static func _remember(index:Dictionary,item:Variant,owner:String,place:String)->bool:
	if not item is Dictionary or not _text(item.get("id")) or index.has(item["id"]):return false
	if item.has("owner_id") and item["owner_id"]!=owner:return false
	# Legacy absent owner metadata stays visibly unknown; location is the
	# authoritative storage container, not proof of minting/creation history.
	if item.has("origin_owner") and not _text(item["origin_owner"]):return false
	if item.has("origin_raw_id") and not _text(item["origin_raw_id"]):return false
	index[item["id"]]={"custodian":owner,"place":place,"owner_metadata":item.has("owner_id"),"origin_owner":item.get("origin_owner",""),"origin_raw_id":item.get("origin_raw_id","")}
	return true

static func custody(actors:Dictionary,guilds:Array,state:Dictionary)->Dictionary:
	# Internal staged loader/audit only. Does not expose NPC inventories in a
	# UI; no duplicate copies of physical item records are created.
	var index:Dictionary={};var guild_ids:Dictionary={};var lot_ids:Dictionary={}
	for id in actors:
		var actor:Variant=actors[id]
		if not _text(id) or not actor is Dictionary or actor.get("id")!=id or not actor.get("inventory",[]) is Array or not actor.get("equipment",{}) is Dictionary:return _bad("Некорректный владелец.")
		for item in actor.get("inventory",[]):
			if not _remember(index,item,id,"inventory"):return _bad("Дубликат или неверный владелец предмета.")
		for slot in actor.get("equipment",{}):
			var item:Variant=actor["equipment"][slot]
			if item is Dictionary and item.is_empty():continue
			if not _remember(index,item,id,"equipment:"+str(slot)):return _bad("Дубликат или неверный владелец экипировки.")
	for guild in guilds:
		if not guild is Dictionary or not _text(guild.get("id")) or guild_ids.has(guild["id"]) or actors.has(guild["id"]) or not guild.get("bank",[]) is Array:return _bad("Некорректный банк гильдии.")
		guild_ids[guild["id"]]=true
		for item in guild.get("bank",[]):
			if not _remember(index,item,guild["id"],"guild_bank"):return _bad("Дубликат или неверный владелец трофея.")
	if not state.get("listings",[]) is Array:return _bad("Некорректные лоты.")
	for lot in state.get("listings",[]):
		# Auction.tick preserves actual escrow on blocked failures as well.
		if not lot is Dictionary or not _id("auction_",lot.get("id")) or lot_ids.has(lot["id"]) or not lot.get("status","active") in ["active","blocked"] or not actors.has(lot.get("seller_id","")):return _bad("Некорректный лот.")
		lot_ids[lot["id"]]=true
		if not _remember(index,lot.get("item"),"auction_escrow:"+str(lot["id"]),"auction_escrow"):return _bad("Дубликат или неверное хранение лота.")
		# Actual auction transfers always populate owner metadata, unlike a
		# migrated legacy actor bag. An auction item must have that metadata.
		if not bool(index[lot["item"]["id"]]["owner_metadata"]):return _bad("Нет отметки хранения лота.")
	return {"ok":true,"index":index,"count":index.size()}

static func _valid_comparable(item:Variant)->bool:
	if not item is Dictionary:return false
	if not item.get("slot","") in Economy.SLOTS or not item.get("rarity") is int or int(item["rarity"])<0 or int(item["rarity"])>5:return false
	if not item.get("level") is int or int(item["level"])<1 or int(item["level"])>Economy.MAX_LEVEL:return false
	if not item.get("upgrade",0) is int or int(item.get("upgrade",0))<0 or int(item.get("upgrade",0))>Economy.MAX_UPGRADE:return false
	if not item.get("unique",false) is bool or not item.get("set_id","") is String:return false
	return item.get("special",false) is bool if item.has("special") else item.get("special_affix",{}) is Dictionary

static func _valid_history(row:Variant,actors:Dictionary,now:float)->bool:
	if not _valid_comparable(row) or not _id("auction_",row.get("id")) or not _text(row.get("item_id")) or not actors.has(row.get("seller_id","")) or not _minute(row.get("time")) or float(row["time"])>now:return false
	match row.get("status"):
		"sold":
			return actors.has(row.get("buyer_id","")) and row["buyer_id"]!=row["seller_id"] and row.get("mode") in ["auction","buy_now"] and _price(row.get("price")) and row.get("fee")==Auction.sale_fee(row["price"])
		"cancelled","expired":
			return row.get("buyer_id","")=="" and row.get("price",0)==0 and row.get("fee",0)==0
		_:return false

static func _valid_listing(lot:Dictionary,actors:Dictionary,now:float)->bool:
	if not _valid_comparable(lot.get("item")) or not _minute(lot.get("created_at")) or not _minute(lot.get("expires_at")) or float(lot["created_at"])>now or float(lot["expires_at"])<=float(lot["created_at"]):return false
	if not _price(lot.get("start_price")) or not _price(lot.get("buy_now"),true) or (lot["buy_now"]>0 and lot["buy_now"]<lot["start_price"]) or not _price(lot.get("highest_bid"),true):return false
	var bid:int=lot["highest_bid"]
	if bid==0:return lot.get("bidder_id","")==""
	return actors.has(lot.get("bidder_id","")) and lot["bidder_id"]!=lot["seller_id"] and bid>=int(lot["start_price"]) and (lot["buy_now"]==0 or bid<lot["buy_now"])

static func _summary(values:Array)->Dictionary:
	if values.is_empty():return {"count":0,"median":null,"range":[],"low":null,"high":null}
	var sorted:Array=values.duplicate();sorted.sort()
	var count:int=sorted.size()
	var middle:int=floori(float(count)/2.0)
	var median:float=float(sorted[middle]) if count%2==1 else (float(sorted[middle-1])+float(sorted[middle]))/2.0
	return {"count":count,"median":median,"range":[sorted[0],sorted[-1]],"low":sorted[0],"high":sorted[-1]}

static func _compatible_live_identity(item:Dictionary, other:Dictionary)->bool:
	# Only present full public item rows can establish a tighter comparison.
	# Equal name/rarity bands in a terminal row cannot recover a missing
	# weapon affinity or actual special-affix identity. Even here the price
	# is an ASK for compatible identity, not an identical-stat valuation.
	for key in ["slot","rarity","level","upgrade","name","set_id","special_affix","affinity"]:
		if not item.has(key) or not other.has(key):return false
	for key in ["slot","rarity","level","upgrade","name","set_id","affinity"]:
		if item[key]!=other[key]:return false
	if not _text(item["name"]) or bool(item.get("unique",false))!=bool(other.get("unique",false)):return false
	if bool(item.get("unique",false)) and not Economy.UNIQUE_BOSS_ITEMS.has(item["name"]):return false
	if not str(item["set_id"]).is_empty() and not Economy.SET_DEFINITIONS.has(item["set_id"]):return false
	if item["slot"]=="weapon" and item["affinity"] not in Economy.WEAPON_AFFINITIES:return false
	if item["slot"]!="weapon" and item["affinity"]!="":return false
	var a:Variant=item["special_affix"];var b:Variant=other["special_affix"]
	if not a is Dictionary or not b is Dictionary or a.is_empty()!=b.is_empty():return false
	if not a.is_empty():
		for key in ["name","stat","bonus"]:
			if not a.has(key) or not b.has(key) or a[key]!=b[key]:return false
		if not _text(a["name"]) or a["stat"] not in Economy.STAT_KEYS:return false
		if not (a["bonus"] is int or a["bonus"] is float) or not is_finite(float(a["bonus"])) or float(a["bonus"])<=0.0:return false
	return true

static func observe(actors:Dictionary,guilds:Array,state:Dictionary,item:Dictionary,now:float,minutes:float=10080.0)->Dictionary:
	# Prices only from actual retained terminal rows; the current model-based
	# Auction estimate, NPC ask heuristics and cached market_samples are NOT
	# observations. This independent view changes none of them.
	if not _minute(now) or not _minute(minutes) or minutes<=0.0 or not _valid_comparable(item):return _bad("Некорректный запрос рынка.")
	var owned:Dictionary=custody(actors,guilds,state)
	if not owned["ok"]:return owned
	var history:Variant=state.get("history",[])
	if not history is Array or history.size()>Auction.HISTORY_LIMIT:return _bad("Некорректная история торгов.")
	var key:String=Auction._market_key(item);var cutoff:float=maxf(0.0,now-minutes)
	var previous_time:float=-1.0;var seen_lots:Dictionary={};var seen_items:Dictionary={};var seen_pairs:Dictionary={}
	var sold:Array=[];var samples:Array=[];var observed_prices:Array=[];var excluded:int=0
	for row in history:
		if not _valid_history(row,actors,now) or seen_lots.has(row["id"]) or float(row["time"])<previous_time:return _bad("Повреждённая или дублированная история торгов.")
		seen_lots[row["id"]]=true;previous_time=float(row["time"])
		if row["status"]!="sold":continue
		var item_id:String=row["item_id"];var at:float=row["time"]
		# Every resale is a real sale. Repeated physical items and same pair
		# within existing observation gaps stay in raw volume, but do not
		# overweight the comparable-price sample. Symmetric pair key.
		var old:float=float(seen_items.get(item_id,-INF));seen_items[item_id]=at
		var pair:Array=[row["seller_id"],row["buyer_id"]];pair.sort()
		var pair_key:String=JSON.stringify(pair)+":"+Auction._market_key(row)
		var pair_old:float=float(seen_pairs.get(pair_key,-INF));seen_pairs[pair_key]=at
		if at<cutoff or Auction._market_key(row)!=key:continue
		var fact:Dictionary={"sale_id":row["id"],"item_id":item_id,"price":row["price"],"time":at,"mode":row["mode"]}
		sold.append(fact)
		if at-old<1440.0 or at-pair_old<60.0:
			excluded+=1;continue
		samples.append(fact.duplicate(true));observed_prices.append(row["price"])
	var asks:Array=[];var opening_asks:Array=[];var buy_now_asks:Array=[];var bid_prices:Array=[];var blocked:int=0;var expired_unsettled:int=0
	var compatible_opening:Array=[];var compatible_buy_now:Array=[];var compatible_bids:Array=[];var compatible_count:int=0
	for lot in state.get("listings",[]):
		if seen_lots.has(lot["id"]) or not _valid_listing(lot,actors,now):return _bad("Лот и история не согласованы.")
		if Auction._market_key(lot["item"])!=key:continue
		if lot.get("status","active")=="blocked":blocked+=1;continue
		if float(lot["expires_at"])<=now:expired_unsettled+=1;continue
		var compatible:bool=_compatible_live_identity(item,lot["item"])
		asks.append({"lot_id":lot["id"],"item_id":lot["item"]["id"],"start_price":lot["start_price"],"highest_bid":lot["highest_bid"],"buy_now":lot["buy_now"],"expires_at":lot["expires_at"],"comparison_scope":"compatible_identity" if compatible else "coarse_bucket"})
		opening_asks.append(lot["start_price"])
		if int(lot["buy_now"])>0:buy_now_asks.append(lot["buy_now"])
		if int(lot["highest_bid"])>0:bid_prices.append(lot["highest_bid"])
		if compatible:
			compatible_count+=1
			compatible_opening.append(lot["start_price"])
			if int(lot["buy_now"])>0:compatible_buy_now.append(lot["buy_now"])
			if int(lot["highest_bid"])>0:compatible_bids.append(lot["highest_bid"])
	var summary:Dictionary=_summary(observed_prices)
	summary["last_price"]=samples.back()["price"] if not samples.is_empty() else null
	summary["last_time"]=samples.back()["time"] if not samples.is_empty() else null
	var retained_from:Variant=float(history[0]["time"]) if not history.is_empty() else null
	var asks_summary:Dictionary={"opening":_summary(opening_asks),"buy_now":_summary(buy_now_asks),"highest_bid":_summary(bid_prices)}
	summary["comparison_scope"]="coarse_bucket"
	summary["confidence"]="multiple_coarse_samples" if samples.size()>=2 else ("single_coarse_sample" if samples.size()==1 else "no_observed_sample")
	var compatible_summary:Dictionary={"opening":_summary(compatible_opening),"buy_now":_summary(compatible_buy_now),"highest_bid":_summary(compatible_bids)}
	var model:Dictionary=Auction.market_price_projection(state,item,now)
	# The model's coarse cached aggregate is separate from retained terminal
	# evidence. Never publish cached actor/item IDs as a second history.
	model.erase("samples")
	return {"ok":true,"observed":{"from":cutoff,"through":now,"retained_from":retained_from,"coverage":"retained_history_only","history_limit":Auction.HISTORY_LIMIT,"history_rows":history.size(),"possibly_truncated":history.size()==Auction.HISTORY_LIMIT},"sold":sold,"sale_count":sold.size(),"sample":samples,"sample_excluded":excluded,"completed_prices":summary,"active_asks":asks,"ask_prices":asks_summary,"compatible_ask_count":compatible_count,"coarse_only_ask_count":asks.size()-compatible_count,"compatible_ask_prices":compatible_summary,"blocked_escrow":blocked,"expired_unsettled_escrow":expired_unsettled,"price_status":"observed_sales" if not samples.is_empty() else "no_observed_sales","estimate":model}

static func current_item(actors:Dictionary,guilds:Array,state:Dictionary,viewer_id:String,item_id:String,now:float)->Dictionary:
	# Only actual own equipment/bag or public active listing; a historical
	# snapshot is not the current owner. Do not reveal private guild/NPC bags.
	if not actors.has(viewer_id) or not _text(item_id) or not _minute(now):return _bad("Предмет недоступен.")
	var audit:Dictionary=custody(actors,guilds,state)
	if not audit["ok"]:return audit
	var entry:Dictionary=audit["index"].get(item_id,{})
	var visible:bool=entry.get("custodian")==viewer_id
	if not visible and entry.get("place")=="auction_escrow":
		for lot in state.get("listings",[]):
			if lot["item"]["id"]==item_id and lot.get("status","active")=="active" and _minute(lot.get("expires_at")) and float(lot["expires_at"])>now:visible=true;break
	if not visible:return _bad("Предмет недоступен.")
	return {"ok":true,"item_id":item_id,"custody":entry.duplicate(true),"origin_status":"recorded_origin_metadata" if not entry["origin_owner"].is_empty() and not entry["origin_raw_id"].is_empty() else "unknown_legacy_origin","history_coverage":"current_custody_only"}
