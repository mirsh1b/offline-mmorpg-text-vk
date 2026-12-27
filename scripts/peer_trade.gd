extends RefCounted
## Host-only, actor-agnostic direct item trade. No Game.player alias, scheduler
## job, client RPC, gameplay RNG or UI. A host adapter supplies authoritative
## live custody and the same synchronous durable save coordinator as economy.
const Economy=preload("res://scripts/economy.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const MAX_ITEMS:=8
const MAX_OPEN:=32
const MAX_RECEIPTS:=256
const TTL_MS:=300000
const MAX_SEQ:=1000000000000
const SIDE_KEYS:=["items","gold"]
const REF_KEYS:=["id","before","origin_owner","origin_raw_id"]
const RECEIPT_KEYS:=["id","seq","offer_id","revision","actor_a","actor_b","give_a","give_b","offer_digest","after_a","after_b","gold_before_a","gold_before_b","gold_after_a","gold_after_b","world_ms","receipt_digest"]
var _state:Dictionary={}
var _epoch:String=""
var _next_offer:int=1
var _offers:Dictionary={}
var _context:Callable
var _resolve:Callable
var _durable_commit:Callable
var _locked:bool=false

static func fresh_state()->Dictionary:
	return {"version":1,"next_seq":1,"receipts":[]}

static func _bad(error:String)->Dictionary:
	return {"ok":false,"error":error}

static func _exact(value:Variant,keys:Array)->bool:
	if not value is Dictionary or value.size()!=keys.size():return false
	for key in keys:
		if not value.has(key):return false
	return true

static func _id(value:Variant)->bool:
	return value is String and not value.is_empty() and value.length()<=512 and not value.contains("\u001f")

static func _hex(value:Variant,size:int)->bool:
	if not value is String or value.length()!=size:return false
	for n in value.length():
		if not "0123456789abcdef".contains(value.substr(n,1)):return false
	return true

static func _offer_id(value:Variant)->bool:
	if not value is String:return false
	var fields:PackedStringArray=value.split(":")
	return fields.size()==3 and fields[0]=="peer_offer" and _hex(fields[1],32) and fields[2].is_valid_int() and int(fields[2])>0 and int(fields[2])<MAX_SEQ and str(int(fields[2]))==fields[2]

static func _money(value:Variant)->bool:
	return value is int and value>=0 and value<=Economy.MAX_BALANCE

static func _empty_side()->Dictionary:
	return {"items":[],"gold":0}

static func _origin_id_valid(id:String,owner:String,raw:String)->bool:
	# Economy._assign_owned_id writes owner:serial:raw once. The present
	# carrier may differ; no transfer may mint a replacement origin.
	if raw.contains(":") or not id.begins_with(owner+":") or not id.ends_with(":"+raw):return false
	var serial:String=id.substr(owner.length()+1,id.length()-owner.length()-raw.length()-2)
	return serial.is_valid_int() and int(serial)>0 and int(serial)<=Economy.MAX_BALANCE and str(int(serial))==serial

static func _valid_side(side:Variant)->bool:
	if not _exact(side,SIDE_KEYS) or not _money(side.gold) or not side.items is Array or side.items.size()>MAX_ITEMS:return false
	var previous:String=""
	for row in side.items:
		if not _exact(row,REF_KEYS) or not _id(row.id) or not _hex(row.before,64) or not _id(row.origin_owner) or not _id(row.origin_raw_id):return false
		if not _origin_id_valid(row.id,row.origin_owner,row.origin_raw_id):return false
		if not previous.is_empty() and row.id<=previous:return false
		previous=row.id
	return true

static func _wire(offer:Dictionary)->Dictionary:
	return {"offer_id":offer.id,"revision":offer.revision,"actor_a":offer.actor_a,"actor_b":offer.actor_b,"give_a":offer.give_a.duplicate(true),"give_b":offer.give_b.duplicate(true)}

static func _offer_digest(offer:Dictionary)->String:
	return Worker.digest(_wire(offer))

static func _unique_sides(side_a:Dictionary,side_b:Dictionary)->bool:
	var seen:Dictionary={}
	for side in [side_a,side_b]:
		for row in side.items:
			if seen.has(row.id):return false
			seen[row.id]=true
	return not seen.is_empty() # This is item exchange/gift, not a gold-only remittance.

static func _valid_after(value:Variant,side:Dictionary)->bool:
	if not value is Dictionary or value.size()!=side.items.size():return false
	for row in side.items:
		if not _hex(value.get(row.id),64):return false
	return true

static func _valid_receipt(row:Variant,registered:Array)->bool:
	if not _exact(row,RECEIPT_KEYS):return false
	if not row.seq is int or row.seq<1 or row.seq>=MAX_SEQ or row.id!="peer_trade:%d"%row.seq or not _offer_id(row.offer_id) or not row.revision is int or row.revision<1 or row.revision>=MAX_SEQ:return false
	if not _id(row.actor_a) or not _id(row.actor_b) or row.actor_a==row.actor_b:return false
	if not registered.is_empty() and (not row.actor_a in registered or not row.actor_b in registered):return false
	if not _valid_side(row.give_a) or not _valid_side(row.give_b) or not _unique_sides(row.give_a,row.give_b) or not _valid_after(row.after_a,row.give_a) or not _valid_after(row.after_b,row.give_b):return false
	for field in ["gold_before_a","gold_before_b","gold_after_a","gold_after_b"]:
		if not _money(row[field]):return false
	if row.gold_before_a<row.give_a.gold or row.gold_before_b<row.give_b.gold:return false
	if row.gold_after_a!=row.gold_before_a-row.give_a.gold+row.give_b.gold or row.gold_after_b!=row.gold_before_b-row.give_b.gold+row.give_a.gold:return false
	if not row.world_ms is int or row.world_ms<0:return false
	var wire:Dictionary={"offer_id":row.offer_id,"revision":row.revision,"actor_a":row.actor_a,"actor_b":row.actor_b,"give_a":row.give_a,"give_b":row.give_b}
	if not _hex(row.offer_digest,64) or Worker.digest(wire)!=row.offer_digest:return false
	var body:Dictionary=row.duplicate(true);body.erase("receipt_digest")
	return _hex(row.receipt_digest,64) and Worker.digest(body)==row.receipt_digest

## Call in the v5 staged loader, before installing actors/ledger. Supply the
## exact registered human actor IDs (including offline accounts). The optional
## empty list is structural validation only, not a host identity gate.
static func valid_state(value:Variant,registered:Array=[],world_ms:int=-1)->bool:
	if not _exact(value,["version","next_seq","receipts"]) or not value.version is int or value.version!=1:return false
	if not value.next_seq is int or value.next_seq<1 or value.next_seq>MAX_SEQ or not value.receipts is Array:return false
	if value.receipts.size()!=mini(value.next_seq-1,MAX_RECEIPTS):return false
	var seen:Dictionary={};var expected:int=value.next_seq-value.receipts.size();var last_ms:int=-1
	for row in value.receipts:
		if not _valid_receipt(row,registered) or row.seq!=expected or seen.has(row.offer_id) or row.world_ms<last_ms or (world_ms>=0 and row.world_ms>world_ms):return false
		seen[row.offer_id]=true;expected+=1;last_ms=row.world_ms
	return true

## Trusted adapter only. epoch is a fresh independent 32 lowercase hex
## session nonce, NEVER an account token/credential or gameplay RNG. Live
## proposals are deliberately transient; reconnect uses the durable receipt.
## context() supplies canonical references, not client JSON:
## {actors:Array(all physical actor refs including NPCs+peers),guilds:Array,
##  auction:Dictionary,registered:Array(actual human IDs),sessions:Dictionary
##  (each online human ID -> changing nonsecret connection generation String),
##  busy:Dictionary(id membership for active/defense/manual/market locks),
##  can_mutate:bool(no pending save/offline/clock fault, save enabled),
##  now_ms:int(host monotonic ticks),world_ms:int(authoritative game clock)}.
## resolve(id) must return the actual Game.get_actor canonical Dictionary.
## durable_commit() must synchronously save the staged actual actor+ledger
## snapshot through the host coordinator and verify exact receipt/generation
## before returning true. False must mean no durable commit. If the
## coordinator cannot prove either outcome, return a non-bool indeterminate
## result: staged custody stays locked until a verified restart. No publish/
## signal or await inside the callback; only the outer host RPC returns success.
func bind(state:Dictionary,epoch:String,context:Callable,resolve:Callable,durable_commit:Callable)->bool:
	if _locked or not _epoch.is_empty() or not _hex(epoch,32) or not context.is_valid() or not resolve.is_valid() or not durable_commit.is_valid():return false
	if not valid_state(state):return false
	# A retained offer ID proves this epoch was already used. Never restart it.
	for row in state.receipts:
		if row.offer_id.begins_with("peer_offer:"+epoch+":"):return false
	_state=state;_epoch=epoch;_context=context;_resolve=resolve;_durable_commit=durable_commit
	var ctx:Dictionary=_live()
	if ctx.is_empty() or not valid_state(state,ctx.registered,ctx.world_ms):
		_state={};_epoch="";_context=Callable();_resolve=Callable();_durable_commit=Callable();return false
	return true

func _live()->Dictionary:
	if _epoch.is_empty() or not _context.is_valid():return {}
	var ctx:Variant=_context.call()
	if not _exact(ctx,["actors","guilds","auction","registered","sessions","busy","can_mutate","now_ms","world_ms"]):return {}
	if not ctx.actors is Array or not ctx.guilds is Array or not ctx.auction is Dictionary or not ctx.registered is Array or not ctx.sessions is Dictionary or not ctx.busy is Dictionary or not ctx.can_mutate is bool:return {}
	if not ctx.now_ms is int or ctx.now_ms<0 or ctx.now_ms>9223372036854775807-TTL_MS or not ctx.world_ms is int or ctx.world_ms<0:return {}
	var registered:Dictionary={}
	for id in ctx.registered:
		if not _id(id) or registered.has(id):return {}
		registered[id]=true
	if registered.is_empty():return {}
	for id in ctx.sessions:
		if not registered.has(id) or not _id(ctx.sessions[id]):return {}
	return ctx

func _actor(ctx:Dictionary,id:String,online:bool=true)->Dictionary:
	if not id in ctx.registered or (online and not ctx.sessions.has(id)):return {}
	var resolved:Variant=_resolve.call(id)
	if not resolved is Dictionary or resolved.get("id")!=id or not resolved.get("inventory") is Array or not resolved.get("equipment") is Dictionary:return {}
	var count:int=0
	for actual in ctx.actors:
		if not actual is Dictionary:return {}
		if actual.get("id")==id:
			if not is_same(actual,resolved):return {}
			count+=1
	return resolved if count==1 else {}

func _ready(ctx:Dictionary,actor:Dictionary)->bool:
	return ctx.can_mutate and not ctx.busy.has(actor.id) and not actor.has("activity_economy_hold") and _money(actor.get("gold"))

func _pair(ctx:Dictionary,offer:Dictionary,require_ready:bool=true)->Array:
	if ctx.now_ms>=offer.expires_at or ctx.sessions.get(offer.actor_a)!=offer.session_a or ctx.sessions.get(offer.actor_b)!=offer.session_b:return []
	var a:Dictionary=_actor(ctx,offer.actor_a);var b:Dictionary=_actor(ctx,offer.actor_b)
	if a.is_empty() or b.is_empty() or is_same(a,b) or is_same(a.inventory,b.inventory) or is_same(a.equipment,b.equipment):return []
	if require_ready and (not _ready(ctx,a) or not _ready(ctx,b)):return []
	return [a,b]

func _prune(ctx:Dictionary)->void:
	for id in _offers.keys():
		var offer:Dictionary=_offers[id]
		if ctx.now_ms>=offer.expires_at or ctx.sessions.get(offer.actor_a)!=offer.session_a or ctx.sessions.get(offer.actor_b)!=offer.session_b:_offers.erase(id)

func _member(offer:Dictionary,id:String)->bool:
	return offer.actor_a==id or offer.actor_b==id

func _public(offer:Dictionary,assets_current:bool=true,can_accept:bool=false)->Dictionary:
	var out:Dictionary=_wire(offer)
	out["digest"]=_offer_digest(offer);out["expires_at"]=offer.expires_at
	out["accepted_a"]=offer.consent.get(offer.actor_a,"")==out.digest
	out["accepted_b"]=offer.consent.get(offer.actor_b,"")==out.digest
	out["assets_current"]=assets_current;out["can_accept"]=can_accept
	out["items_a"]=offer.display_a.duplicate(true);out["items_b"]=offer.display_b.duplicate(true)
	return {"ok":true,"offer":out}

## Caller identity is resolved by the authenticated host session, not payload.
## target_id is an ordinary requested registered human destination.
func open_offer(auth_actor_id:String,target_id:Variant)->Dictionary:
	if _locked or not _id(auth_actor_id) or not _id(target_id) or auth_actor_id==target_id:return _bad("invalid_pair")
	var ctx:Dictionary=_live()
	if ctx.is_empty():return _bad("unavailable")
	_prune(ctx)
	var a:Dictionary=_actor(ctx,auth_actor_id);var b:Dictionary=_actor(ctx,target_id)
	if a.is_empty() or b.is_empty() or not _ready(ctx,a) or not _ready(ctx,b) or is_same(a,b) or is_same(a.inventory,b.inventory) or is_same(a.equipment,b.equipment):return _bad("unavailable")
	for offer in _offers.values():
		if _member(offer,auth_actor_id) or _member(offer,target_id):return _bad("trade_busy")
	if _offers.size()>=MAX_OPEN or _next_offer>=MAX_SEQ:return _bad("trade_limit")
	var id:String="peer_offer:%s:%d"%[_epoch,_next_offer];_next_offer+=1
	var offer:Dictionary={"id":id,"revision":1,"actor_a":auth_actor_id,"actor_b":target_id,"session_a":ctx.sessions[auth_actor_id],"session_b":ctx.sessions[target_id],"expires_at":ctx.now_ms+TTL_MS,"give_a":_empty_side(),"give_b":_empty_side(),"display_a":[],"display_b":[],"consent":{}}
	_offers[id]=offer
	return _public(offer)

func view_offer(auth_actor_id:String,offer_id:Variant)->Dictionary:
	if _locked or not _offer_id(offer_id):return _bad("unavailable")
	var ctx:Dictionary=_live()
	if ctx.is_empty():return _bad("unavailable")
	_prune(ctx)
	var offer:Dictionary=_offers.get(offer_id,{})
	if offer.is_empty() or not _member(offer,auth_actor_id):return _bad("unavailable")
	var pair:Array=_pair(ctx,offer,false)
	if pair.is_empty():return _bad("unavailable")
	# Show pinned terms honestly if real inventory changed since editing;
	# don't leave accepted badges on a stale item or unavailable wallet.
	var current:bool=not _check_sides(ctx,offer,pair).is_empty()
	if not current and not offer.consent.is_empty():
		if not _bump(offer):return _bad("trade_limit")
	return _public(offer,current,current and _unique_sides(offer.give_a,offer.give_b) and _ready(ctx,pair[0]) and _ready(ctx,pair[1]))

static func _tradeable(item:Dictionary,owner:String)->bool:
	# Current authored actual item ownership. A legacy raw/unregistered item
	# must not be assigned/minted just to make a trade possible.
	if not _id(item.get("id")) or not item.get("ownership_assigned") is bool or not item.ownership_assigned or item.get("owner_id")!=owner:return false
	if not _id(item.get("origin_owner")) or not _id(item.get("origin_raw_id")) or not _origin_id_valid(item.id,item.origin_owner,item.origin_raw_id):return false
	if not item.get("slot") is String or not item.slot in Economy.SLOTS or not item.get("stats") is Dictionary:return false
	if not item.get("rarity") is int or item.rarity<0 or item.rarity>5 or not item.get("level") is int or item.level<1 or item.level>Economy.MAX_LEVEL:return false
	for key in ["bound","locked","escrow"]:
		if item.has(key) and (not item[key] is bool or item[key]):return false
	for key in ["tradeable","tradable"]:
		if item.has(key) and (not item[key] is bool or not item[key]):return false
	return true

static func _build_side(actor:Dictionary,ids:Variant,gold:Variant)->Dictionary:
	if not ids is Array or ids.size()>MAX_ITEMS or not _money(gold) or not _money(actor.get("gold")) or gold>actor.gold:return {}
	var sorted:Array=[]
	for id in ids:
		if not _id(id) or id in sorted:return {}
		sorted.append(id)
	sorted.sort()
	var rows:Array=[];var display:Array=[];var refs:Dictionary={}
	for id in sorted:
		var actual:Dictionary={};var count:int=0
		for candidate in actor.inventory:
			if candidate is Dictionary and candidate.get("id")==id:
				actual=candidate;count+=1
		if count!=1 or not _tradeable(actual,actor.id):return {}
		for equipped in actor.equipment.values():
			if equipped is Dictionary and equipped.get("id")==id:return {}
		var digest:String=Worker.digest(actual)
		if digest.is_empty():return {}
		rows.append({"id":id,"before":digest,"origin_owner":actual.origin_owner,"origin_raw_id":actual.origin_raw_id})
		display.append(actual.duplicate(true));refs[id]=actual
	return {"side":{"items":rows,"gold":gold},"display":display,"refs":refs}

static func _count_item(item:Variant,counts:Dictionary,empty_ok:bool=false)->bool:
	if not item is Dictionary:return false
	if item.is_empty() and empty_ok:return true
	if not _id(item.get("id")):return false
	if counts.has(item.id):counts[item.id]+=1
	return true

static func _custody(ctx:Dictionary,side_a:Dictionary,side_b:Dictionary)->bool:
	# Full canonical owner:serial:raw ID is physical identity. Distinct
	# legitimate serials can share an RNG-derived raw origin; don't conflate
	# them. Every selected ID must appear once across all real containers.
	var counts:Dictionary={}
	for side in [side_a,side_b]:
		for row in side.items:
			if counts.has(row.id):return false
			counts[row.id]=0
	if counts.is_empty():return true
	for actor in ctx.actors:
		if not actor is Dictionary or not actor.get("inventory") is Array or not actor.get("equipment") is Dictionary:return false
		for item in actor.inventory:
			if not _count_item(item,counts):return false
		for item in actor.equipment.values():
			if not _count_item(item,counts,true):return false
	for guild in ctx.guilds:
		if not guild is Dictionary or not guild.get("bank",[]) is Array:return false
		for item in guild.get("bank",[]):
			if not _count_item(item,counts):return false
	var listings:Variant=ctx.auction.get("listings",[])
	if not listings is Array:return false
	for lot in listings:
		# Auction.tick can retain blocked listings with actual physical
		# escrow. Both active and blocked count; history is not a container.
		if not lot is Dictionary or not lot.get("status","active") in ["active","blocked"] or not _count_item(lot.get("item"),counts):return false
	for count in counts.values():
		if count!=1:return false
	return true

func _bump(offer:Dictionary)->bool:
	if offer.revision>=MAX_SEQ-1:
		_offers.erase(offer.id);return false
	offer.revision+=1;offer.consent.clear();return true

func set_offer(auth_actor_id:String,offer_id:Variant,revision:Variant,item_ids:Variant,gold:Variant)->Dictionary:
	if _locked or not _offer_id(offer_id) or not revision is int:return _bad("invalid_offer")
	var ctx:Dictionary=_live()
	if ctx.is_empty():return _bad("unavailable")
	_prune(ctx)
	var offer:Dictionary=_offers.get(offer_id,{})
	if offer.is_empty() or not _member(offer,auth_actor_id) or revision!=offer.revision:return _bad("stale_offer")
	var pair:Array=_pair(ctx,offer)
	if pair.is_empty():return _bad("unavailable")
	var side_a:bool=auth_actor_id==offer.actor_a
	var built:Dictionary=_build_side(pair[0] if side_a else pair[1],item_ids,gold)
	if built.is_empty():return _bad("invalid_assets")
	var key:String="give_a" if side_a else "give_b"
	if not _custody(ctx,built.side,_empty_side()):return _bad("invalid_custody")
	if offer[key]!=built.side:
		if not _bump(offer):return _bad("trade_limit")
		offer[key]=built.side;offer["display_a" if side_a else "display_b"]=built.display
	var current:bool=not _check_sides(ctx,offer,pair).is_empty()
	if not current and not offer.consent.is_empty():
		if not _bump(offer):return _bad("trade_limit")
	return _public(offer,current,current and _unique_sides(offer.give_a,offer.give_b))

static func _ids(side:Dictionary)->Array:
	var out:Array=[]
	for row in side.items:out.append(row.id)
	return out

static func _check_sides(ctx:Dictionary,offer:Dictionary,pair:Array)->Dictionary:
	if not _valid_side(offer.give_a) or not _valid_side(offer.give_b):return {}
	var a:Dictionary=pair[0];var b:Dictionary=pair[1]
	var own_a:Dictionary=_build_side(a,_ids(offer.give_a),offer.give_a.gold)
	var own_b:Dictionary=_build_side(b,_ids(offer.give_b),offer.give_b.gold)
	if own_a.is_empty() or own_b.is_empty() or own_a.side!=offer.give_a or own_b.side!=offer.give_b or not _custody(ctx,offer.give_a,offer.give_b):return {}
	var next_a:int=a.gold-offer.give_a.gold+offer.give_b.gold
	var next_b:int=b.gold-offer.give_b.gold+offer.give_a.gold
	if not _money(next_a) or not _money(next_b):return {}
	return {"a":a,"b":b,"own_a":own_a,"own_b":own_b,"gold_a":next_a,"gold_b":next_b}

static func _preflight(ctx:Dictionary,offer:Dictionary,pair:Array)->Dictionary:
	if not _unique_sides(offer.give_a,offer.give_b):return {}
	return _check_sides(ctx,offer,pair)

func cancel(auth_actor_id:String,offer_id:Variant,revision:Variant)->Dictionary:
	if _locked or not _offer_id(offer_id) or not revision is int:return _bad("invalid_offer")
	var ctx:Dictionary=_live()
	if ctx.is_empty():return _bad("unavailable")
	_prune(ctx)
	var offer:Dictionary=_offers.get(offer_id,{})
	if offer.is_empty() or not _member(offer,auth_actor_id) or revision!=offer.revision or _pair(ctx,offer,false).is_empty():return _bad("stale_offer")
	_offers.erase(offer_id);return {"ok":true,"cancelled":true}

## Called by the host disconnect/authority-revoke path, never a guest RPC.
## Changing session generations also rejects stale offers even if this hook
## is missed. Already committed receipts remain in the durable ledger.
func invalidate_actor(actor_id:String)->void:
	if _locked:return
	for id in _offers.keys():
		if _member(_offers[id],actor_id):_offers.erase(id)

static func _public_receipt(receipt:Dictionary,viewer:String)->Dictionary:
	# Both parties receive the exact receipt/line IDs, terms and digests.
	# Full before/after wallets stay canonical host-only; do not disclose the
	# counterparty's other gold or expose any session/account credential.
	var out:Dictionary=receipt.duplicate(true)
	var own_a:bool=viewer==receipt.actor_a
	out["own_gold_before"]=receipt.gold_before_a if own_a else receipt.gold_before_b
	out["own_gold_after"]=receipt.gold_after_a if own_a else receipt.gold_after_b
	for key in ["gold_before_a","gold_before_b","gold_after_a","gold_after_b"]:out.erase(key)
	return out

func receipt_view(auth_actor_id:String,receipt_id:Variant)->Dictionary:
	if _locked or not _id(receipt_id):return _bad("unavailable")
	var ctx:Dictionary=_live()
	if ctx.is_empty() or _actor(ctx,auth_actor_id).is_empty():return _bad("unavailable")
	for receipt in _state.get("receipts",[]):
		if receipt.id==receipt_id and _member(receipt,auth_actor_id):return {"ok":true,"receipt":_public_receipt(receipt,auth_actor_id)}
	return _bad("unavailable")

## Explicit acknowledgement of the exact host-published revision + offer
## digest. First party never moves assets. A repeated committed request can
## only receive the same retained receipt, never execute a second transfer.
func consent(auth_actor_id:String,offer_id:Variant,revision:Variant,digest:Variant)->Dictionary:
	if _locked or not _offer_id(offer_id) or not revision is int or not _hex(digest,64):return _bad("invalid_offer")
	var ctx:Dictionary=_live()
	if ctx.is_empty() or _actor(ctx,auth_actor_id).is_empty():return _bad("unavailable")
	for receipt in _state.get("receipts",[]):
		if receipt.offer_id==offer_id and receipt.revision==revision and receipt.offer_digest==digest and _member(receipt,auth_actor_id):return {"ok":true,"committed":true,"receipt":_public_receipt(receipt,auth_actor_id),"already_committed":true}
	_prune(ctx)
	var offer:Dictionary=_offers.get(offer_id,{})
	if offer.is_empty() or not _member(offer,auth_actor_id) or revision!=offer.revision or digest!=_offer_digest(offer):return _bad("stale_offer")
	var pair:Array=_pair(ctx,offer)
	if pair.is_empty():
		_bump(offer);return _bad("unavailable")
	var plan:Dictionary=_preflight(ctx,offer,pair)
	if plan.is_empty():
		_bump(offer);return _bad("assets_changed")
	offer.consent[auth_actor_id]=digest
	if offer.consent.get(offer.actor_a)!=digest or offer.consent.get(offer.actor_b)!=digest:return _public(offer,true,true)
	return _settle(ctx,offer,plan,auth_actor_id)

static func _move(a:Dictionary,b:Dictionary,offer:Dictionary,gold_a:int,gold_b:int)->bool:
	for row in offer.give_a.items:
		if not Economy.transfer_owned_item(a,b,row.id).get("ok",false):return false
	for row in offer.give_b.items:
		if not Economy.transfer_owned_item(b,a,row.id).get("ok",false):return false
	a["gold"]=gold_a;b["gold"]=gold_b
	return true

static func _after(actor:Dictionary,side:Dictionary)->Dictionary:
	var result:Dictionary={}
	for row in side.items:
		var item:Dictionary=Economy.find_item(actor,row.id)
		if item.is_empty() or item.get("owner_id")!=actor.id or item.get("origin_owner")!=row.origin_owner or item.get("origin_raw_id")!=row.origin_raw_id:return {}
		var digest:String=Worker.digest(item)
		if digest.is_empty():return {}
		result[row.id]=digest
	return result

static func _capture(actor:Dictionary)->Dictionary:
	return {"target":actor,"state":actor.duplicate(true),"bag":actor.inventory,"order":actor.inventory.duplicate(),"gear":actor.equipment}

static func _restore(record:Dictionary)->void:
	var target:Dictionary=record.target;var bag:Array=record.bag
	bag.assign(record.order)
	target.clear();target.merge(record.state,true)
	target["inventory"]=bag;target["equipment"]=record.gear

func _settle(ctx:Dictionary,offer:Dictionary,plan:Dictionary,auth_actor_id:String)->Dictionary:
	if _locked or not valid_state(_state,ctx.registered,ctx.world_ms) or _state.next_seq>=MAX_SEQ:
		_bump(offer);return _bad("trade_unavailable")
	var a:Dictionary=plan.a;var b:Dictionary=plan.b
	# Dry-run on detached copies before touching real custody; counters and
	# discovery are the existing Economy.transfer_owned_item behavior only.
	var ca:Dictionary=a.duplicate(true);var cb:Dictionary=b.duplicate(true)
	if not _move(ca,cb,offer,plan.gold_a,plan.gold_b):
		_bump(offer);return _bad("assets_changed")
	var after_a:Dictionary=_after(cb,offer.give_a);var after_b:Dictionary=_after(ca,offer.give_b)
	if not _valid_after(after_a,offer.give_a) or not _valid_after(after_b,offer.give_b):
		_bump(offer);return _bad("invalid_custody")
	# The only change to each physical item is current owner_id. A gift or
	# paid swap never resets upgrade, auction cooldown, source or origin.
	for spec in [[plan.own_a,offer.give_a,b.id,after_a],[plan.own_b,offer.give_b,a.id,after_b]]:
		for row in spec[1].items:
			var expected:Dictionary=spec[0].refs[row.id].duplicate(true)
			expected["owner_id"]=spec[2]
			if Worker.digest(expected)!=spec[3][row.id]:
				_bump(offer);return _bad("invalid_custody")
	var candidate_hash_a:String=Worker.digest(ca);var candidate_hash_b:String=Worker.digest(cb)
	if candidate_hash_a.is_empty() or candidate_hash_b.is_empty():
		_bump(offer);return _bad("invalid_custody")
	var seq:int=_state.next_seq
	var receipt:Dictionary={"id":"peer_trade:%d"%seq,"seq":seq,"offer_id":offer.id,"revision":offer.revision,"actor_a":offer.actor_a,"actor_b":offer.actor_b,"give_a":offer.give_a.duplicate(true),"give_b":offer.give_b.duplicate(true),"offer_digest":_offer_digest(offer),"after_a":after_a,"after_b":after_b,"gold_before_a":a.gold,"gold_before_b":b.gold,"gold_after_a":plan.gold_a,"gold_after_b":plan.gold_b,"world_ms":ctx.world_ms}
	receipt["receipt_digest"]=Worker.digest(receipt)
	if not _valid_receipt(receipt,ctx.registered):
		_bump(offer);return _bad("invalid_receipt")
	var records:Array=[_capture(a),_capture(b)]
	var item_records:Array=[]
	for own in [plan.own_a,plan.own_b]:
		for item in own.refs.values():item_records.append({"target":item,"state":item.duplicate(true)})
	var prior:Dictionary=_state.duplicate(true)
	_locked=true
	var moved:bool=_move(a,b,offer,plan.gold_a,plan.gold_b)
	var applied:bool=moved and Worker.digest(a)==candidate_hash_a and Worker.digest(b)==candidate_hash_b and _custody(ctx,offer.give_a,offer.give_b)
	if applied:
		_state.receipts.append(receipt);_state.next_seq=seq+1
		while _state.receipts.size()>MAX_RECEIPTS:_state.receipts.pop_front()
		applied=valid_state(_state,ctx.registered,ctx.world_ms)
	var committed:Variant=false
	if applied:committed=_durable_commit.call()
	if applied and not committed is bool:
		# Never roll back after an ambiguous or already-completed atomic
		# rename. No public receipt or further trade until the host resolves
		# the exact durable bytes. The coordinator freezes the entire world.
		return _bad("commit_indeterminate")
	if not committed:
		# Restore original physical item Dictionary refs, original bag arrays
		# and actor identity; no published receipt, no gold or collection delta.
		for record in item_records:
			record.target.clear();record.target.merge(record.state,true)
		for record in records:_restore(record)
		_state.clear();_state.merge(prior,true)
		_bump(offer);_locked=false
		return _bad("save_failed" if applied else "assets_changed")
	_offers.erase(offer.id);_locked=false
	return {"ok":true,"committed":true,"receipt":_public_receipt(receipt,auth_actor_id),"already_committed":false}
