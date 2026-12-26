extends RefCounted
## Audit-only counters. The runner injects these observers into a disposable
## copy, never into production gameplay. They read actual awarded/paid/sold
## items after the existing validated transaction; do not touch RNG or actors.
static var acquired: Dictionary={}
static var enhancements: Dictionary={}
static var sales: Dictionary={}
static var enhancement_gold: int=0
static var rare_posts: Dictionary={}
static var rare_sale_prices: Dictionary={}
static var acquired_actual_spending: Dictionary={}
static var enhancements_actual_spending: Dictionary={}

static func funding(a: Dictionary)->String:
	if not a.has("class_id"):return "guild_or_custody"
	return "f2p" if int(a.get("initial_budget",a.get("budget",0)))==0 else "donor"

# Preserve old funding cohort keys for comparable seed audits, and separately
# identify whether an actor has actually spent virtual budget at observation.
static func actual_funding(a:Dictionary)->String:
	if not a.has("class_id"):return "guild_or_custody"
	if int(a.get("donated",0))>0:return "actual_donor"
	return "budgeted_unspent" if int(a.get("initial_budget",a.get("budget",0)))>0 else "f2p"

static func band(a:Dictionary)->String:
	var level:int=int(a.get("level",1))
	return "early" if level<30 else ("mid" if level<75 else "late")

static func count(map:Dictionary,key:String,by:int=1)->void:
	map[key]=int(map.get(key,0))+by

static func award(owner:Dictionary,item:Dictionary)->void:
	var rarity:int=int(item.get("rarity",0))
	if rarity<4:return
	var group:String=funding(owner)
	var source:String=str(item.get("source","unknown"))
	count(acquired,"%s|%s|%s|r%d"%[group,band(owner),source,rarity])
	count(acquired_actual_spending,"%s|%s|%s|r%d"%[actual_funding(owner),band(owner),source,rarity])

static func upgrade(owner:Dictionary,item:Dictionary,cost:int,success:bool,rank_before:int)->void:
	var rank_target:int=rank_before+1
	var key:String="%s|%s|%s|r%d|+%d|%s"%[funding(owner),band(owner),str(owner.get("archetype","player")),int(item.get("rarity",0)),rank_target,"success" if success else "failed"]
	count(enhancements,key)
	count(enhancements_actual_spending,"%s|%s|r%d|+%d|%s"%[actual_funding(owner),band(owner),int(item.get("rarity",0)),rank_target,"success" if success else "failed"])
	enhancement_gold+=cost

static func post(actor:Dictionary,item:Dictionary,start_price:int,buy_price:int,cash_need:bool)->void:
	var rarity:int=int(item.get("rarity",0))
	if rarity<4:return
	var key:String="%s|%s|%s|r%d"%[str(actor.get("archetype","player")),funding(actor),"cash_need" if cash_need else "other",rarity]
	if not rare_posts.has(key):rare_posts[key]={"count":0,"start_sum":0,"buy_sum":0,"buy_max":0}
	var row:Dictionary=rare_posts[key]
	row["count"]+=1;row["start_sum"]+=start_price;row["buy_sum"]+=buy_price;row["buy_max"]=maxi(int(row["buy_max"]),buy_price)

static func sale(row:Dictionary,item:Dictionary,seller:Dictionary,buyer:Dictionary)->void:
	if str(row.get("status",""))!="sold":return
	if int(item.get("rarity",0))<4:return
	var key:String="%s|%s|%s|r%d"%[str(seller.get("archetype","player")),funding(buyer),str(item.get("source","unknown")),int(item.get("rarity",0))]
	count(sales,key)
	var price_key:String="r%d"%int(item.get("rarity",0))
	if not rare_sale_prices.has(price_key):rare_sale_prices[price_key]={"count":0,"sum":0,"min":int(row.get("price",0)),"max":0}
	var paid:Dictionary=rare_sale_prices[price_key]
	var price:int=int(row.get("price",0))
	paid["count"]+=1;paid["sum"]+=price;paid["min"]=mini(int(paid["min"]),price);paid["max"]=maxi(int(paid["max"]),price)

static func snapshot()->Dictionary:
	return {"acquired":acquired,"enhancements":enhancements,"enhancement_gold":enhancement_gold,"sales":sales,"npc_rare_posts":rare_posts,"actual_rare_sale_prices":rare_sale_prices,"acquired_actual_spending":acquired_actual_spending,"enhancements_actual_spending":enhancements_actual_spending}
