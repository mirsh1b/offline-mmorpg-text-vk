extends SceneTree
# Future-only actual Game control. Do not run until the parent grants an
# isolated Godot lane. Never use a user's save. No generated/assigned reward,
# direct item/receipt/market-history write, seed search, or forced presence.
const E=preload("res://scripts/economy.gd")
const A=preload("res://scripts/auction.gd")
const S=preload("res://scripts/activity_scheduler.gd")
const T=preload("res://scripts/economy_timing.gd")
const W=preload("res://scripts/activity_combat_worker.gd")
const M=preload("res://scripts/market_provenance.gd")
const WORLD_SEED=801372
const PACK_COUNT=25
const PACK_SOURCES=12
const NATURAL_SHA="6be8eec93a5dec854a287363a62bd94698bfca0774bfd52bae3f6d45973c8a15"
var game:Node
var checks:int=0
var failures:int=0
var incomplete:bool=false
var paid_pack_receipts:Array=[]
var coverage:Dictionary={}

func _initialize()->void:_run.call_deferred()
func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: ",label)
	return ok
func _actor(id:String)->Dictionary:return game.get_actor(id)
func _actors()->Dictionary:
	var out:Dictionary={"player":game.player}
	for actor in game.npcs:out[actor["id"]]=actor
	return out
func _receipt(id:String)->Dictionary:
	for row in game.activity_data["receipts"]:
		if row["id"]==id:return row
	return {}
func _end(ticket:Dictionary)->int:return int(S.job(game,str(ticket.get("job_id",""))).get("end_ms",-1))
func _advance(ms:int)->bool:
	# Bounded canonical transaction fixture, NOT an autonomous world soak.
	# In the fresh control all actions finish before the first full world
	# service minute. No time_min edits or guessed activity completion.
	if not check(ms>=S.now_ms(game) and ms<60000,"fresh real transaction boundary before first service minute"):return false
	var result:Dictionary=game.activity_process_due_until(ms)
	return check(result.get("ok",false) and S.now_ms(game)==ms,"canonical Game due "+str(ms)+" "+str(result.get("error","")))
func _reserve(id:String,kind:String,args:Dictionary)->Dictionary:
	var actor:Dictionary=_actor(id)
	if not check(not actor.is_empty() and not game.activity_busy(id),"actual available actor "+kind):return {}
	var ticket:Dictionary=game.activity_start_economy(actor,kind,args)
	if not check(ticket.get("ok",false) and ticket.get("pending",false) and _end(ticket)>S.now_ms(game),"actual Game reservation "+kind+" "+str(ticket.get("error",""))):return {}
	return ticket
func _finish_batch(tickets:Array,kind:String)->bool:
	if tickets.is_empty():return false
	var boundary:int=-1
	var before:int=game.activity_data["receipts"].size()
	for ticket in tickets:
		if ticket.is_empty():return false
		boundary=maxi(boundary,_end(ticket))
	if not _advance(boundary):return false
	var good:bool=check(game.activity_data["receipts"].size()==before+tickets.size(),"exact retained receipt count "+kind)
	for ticket in tickets:
		var id:String=ticket["job_id"]
		var row:Dictionary=_receipt(id)
		good=check(row.get("kind")==kind and row.size()==5 and int(row.get("end_ms",-1))==boundary and S.job(game,id).is_empty(),"one actual five-key completed receipt "+kind) and good
	return good
func _finish(ticket:Dictionary,kind:String)->bool:
	return _finish_batch([ticket],kind)
func _available(actor:Dictionary)->bool:
	return bool(actor.get("online",false)) and float(actor.get("session_end",0.0))>game.time_min+1.0 and not game.activity_busy(actor["id"])
func _lot_for(item_id:String)->Dictionary:
	for lot in game.auction_state["listings"]:
		if lot["item"]["id"]==item_id:return lot
	return {}
func _terminal(id:String)->Dictionary:
	for row in game.auction_state["history"]:
		if row["id"]==id:return row
	return {}
func _wallet(id:String)->int:return int(_actor(id)["gold"])
func _owned(id:String,item_id:String)->Dictionary:return E.find_item(_actor(id),item_id)
func _state_digest()->String:
	return W.digest({"actors":_actors(),"guilds":game.guilds,"auction":game.auction_state,"activity":game.activity_data,"rng_seed":game.rng.seed,"rng":game.rng.state,"time":game.time_min,"chat":game.chat,"events":game.events,"provenance":game._provenance.archive_for_save()})
func _physical(id:String,owner:String,place:String)->bool:
	var audit:Dictionary=M.custody(_actors(),game.guilds,game.auction_state)
	if not audit.get("ok",false):return false
	var one:Dictionary=audit["index"].get(id,{})
	return one.get("custodian")==owner and one.get("place")==place

func _create()->bool:
	game.save_enabled=false
	game.save_path="user://post_stage3_market_game_%d.save"%OS.get_process_id()
	var made:Dictionary=game.create_character("QA рынок",0,"warrior","QA рынок изолированный","f2p",WORLD_SEED)
	if not check(made.get("ok",false) and game.npcs.size()==1000,"actual fixed 1000-NPC world"):return false
	game.set_speed(0)
	return check(S.now_ms(game)==0 and game.auction_state["listings"].is_empty() and game.auction_state["history"].is_empty(),"new actual auction, no prefilled sample")

func _funded_packs(collector_id:String)->Array:
	# Explicit finite QA initial crystal/wallet budget only; all pack keys
	# are purchased, all items actually acquired through the normal live
	# pack table + pity and canonical Game receipts. No reward/rarity edits.
	var sources:Array=[]
	for actor in game.npcs:
		if actor["id"]!=collector_id and _available(actor):
			sources.append(str(actor["id"]))
			if sources.size()==PACK_SOURCES:break
	if not check(sources.size()==PACK_SOURCES,"real online distinct paid pack owners"):return []
	var definition:Dictionary=E.pack_info("legendary")
	var cost:int=int(definition["price"])*PACK_COUNT
	var old:Dictionary={}
	for id in sources:
		var actor:Dictionary=_actor(id)
		# This is a controlled synthetic world economy, NOT naturally earned
		# spending or an NPC-only grant; never record these as rewards.
		actor["crystals"]=int(actor["crystals"])+cost
		actor["gold"]=maxi(int(actor["gold"]),2000)
		var prior_ids:Dictionary={}
		for item in actor["inventory"]:prior_ids[item["id"]]=true
		old[id]={"crystals":int(actor["crystals"]),"keys":int(actor["keys"]["legendary"]),"items":prior_ids,"pity":int(actor["pity"]["legendary"])}
	game.player["gold"]=maxi(int(game.player["gold"]),50000)
	var funded_collector:Dictionary=_actor(collector_id)
	funded_collector["gold"]=maxi(_wallet(collector_id),50000)
	game.save_enabled=true
	if not check(game.save_game(),"actual isolated initial QA budget snapshot"):return []
	var buys:Array=[]
	for id in sources:
		var ticket:Dictionary=_reserve(id,"pack_buy",{"pack_id":"legendary","count":PACK_COUNT})
		if ticket.is_empty():return []
		buys.append(ticket)
	if not _finish_batch(buys,"pack_buy"):return []
	for id in sources:
		var actor:Dictionary=_actor(id)
		check(int(actor["crystals"])==int(old[id]["crystals"])-cost and int(actor["keys"]["legendary"])==int(old[id]["keys"])+PACK_COUNT,"actual finite paid pack debit and keys")
	var opens:Array=[]
	for id in sources:
		var ticket:Dictionary=_reserve(id,"pack_open",{"pack_id":"legendary","count":PACK_COUNT})
		if ticket.is_empty():return []
		opens.append(ticket)
	if not _finish_batch(opens,"pack_open"):return []
	var pool:Array=[]
	for idx in range(sources.size()):
		var id:String=sources[idx]
		var actor:Dictionary=_actor(id)
		var new_count:int=0
		var protected_count:int=0
		for item in actor["inventory"]:
			if old[id]["items"].has(item["id"]):continue
			new_count+=1
			if int(item["rarity"])>=4:
				protected_count+=1
				# Actual registry/custody, no invented acquisition origin.
				if E.npc_protected_loot(item) and item["owner_id"]==id and item["origin_owner"]==id and item["source"]==definition["name"] and item["set_id"]=="":
					pool.append({"seller":id,"item":item})
		check(new_count==PACK_COUNT and protected_count>0 and int(actor["keys"]["legendary"])==int(old[id]["keys"]),"actual paid acquisition count/normal pity/key consumption")
		paid_pack_receipts.append({"buy":buys[idx]["job_id"],"open":opens[idx]["job_id"],"count":new_count,"protected":protected_count})
	check(M.custody(_actors(),game.guilds,game.auction_state).get("ok",false),"actual unique paid-item physical custody")
	coverage["paid_pack_control"]=true
	print("PAID_CONTROL sources=",sources.size()," items=",sources.size()*PACK_COUNT," protected_candidates=",pool.size()," canonical_ms=",S.now_ms(game))
	return pool

func _choose(pool:Array,collector:Dictionary)->Dictionary:
	# Prefer a REAL distinct-source dominated physical pair and a third
	# still public comparable reference. If that rare coincidence is absent
	# in the single seed, the competitive price control remains valid;
	# duplicate-positive coverage is explicitly NOT_EXERCISED.
	var fallback:Dictionary={}
	for weak in pool:
		if not E.npc_collection_interest(collector,weak["item"]):continue
		for strong in pool:
			if weak["seller"]==strong["seller"] or A._market_key(weak["item"])!=A._market_key(strong["item"]):continue
			if not E.npc_collection_interest(collector,strong["item"]):continue
			for third in pool:
				if third["seller"] in [weak["seller"],strong["seller"]] or A._market_key(third["item"])!=A._market_key(weak["item"]):continue
				var row:Dictionary={"weak":weak,"strong":strong,"reference":third,"dominance":false}
				if fallback.is_empty():fallback=row
				if E.npc_noninferior_trophy(collector,strong["item"],weak["item"]) and not E.npc_noninferior_trophy(collector,weak["item"],strong["item"]):
					row["dominance"]=true
					return row
				break
	return fallback

func _listed(row:Dictionary,opening:int,buy_price:int)->Dictionary:
	return _reserve(row["seller"],"auction_list",{"item_id":row["item"]["id"],"start_price":opening,"buy_now":buy_price,"duration":180})

func _competitive()->void:
	if not _create():return
	var collector_id:String=""
	for actor in game.npcs:
		if actor["archetype"]=="Коллекционер" and _available(actor):
			collector_id=actor["id"];break
	if not check(not collector_id.is_empty(),"real online collector, no identity mutation"):return
	var pool:Array=_funded_packs(collector_id)
	if failures>0 or pool.is_empty():return
	var selected:Dictionary=_choose(pool,_actor(collector_id))
	if not check(not selected.is_empty(),"single fixed paid-roll control contains 3 actual same-bucket distinct sellers"):return
	var dominance:bool=selected["dominance"]
	var weak:Dictionary=selected["weak"];var strong:Dictionary=selected["strong"];var ref:Dictionary=selected["reference"]
	var weak_id:String=weak["item"]["id"];var strong_id:String=strong["item"]["id"];var ref_id:String=ref["item"]["id"]
	var sellers:Dictionary={}
	for row in [weak,strong,ref]:sellers[row["seller"]]=_wallet(row["seller"])
	var collector_gold:int=_wallet(collector_id);var human_gold:int=_wallet("player")
	var fees_before:int=game.auction_state["fees_collected"]
	var listing_tickets:Array=[_listed(weak,100,200),_listed(strong,200,400),_listed(ref,300,900)]
	if not _finish_batch(listing_tickets,"auction_list"):return
	var weak_lot:Dictionary=_lot_for(weak_id);var strong_lot:Dictionary=_lot_for(strong_id);var ref_lot:Dictionary=_lot_for(ref_id)
	if not check(not weak_lot.is_empty() and not strong_lot.is_empty() and not ref_lot.is_empty(),"three actual public escrows"):return
	var weak_lot_id:String=weak_lot["id"];var strong_lot_id:String=strong_lot["id"];var ref_lot_id:String=ref_lot["id"]
	for pair in [[weak_id,weak_lot_id],[strong_id,strong_lot_id],[ref_id,ref_lot_id]]:
		check(_physical(pair[0],A._escrow_id(pair[1]),"auction_escrow"),"exact sold-as-listed real physical item, not generated offer")
	var before:String=_state_digest()
	var initial:Dictionary=game.market_observation(ref_id)
	if not check(initial.get("ok",false),"actual current public reference observation"):return
	check(initial["sale_count"]==0 and initial["completed_prices"]["median"]==null and initial["active_asks"].size()==3 and initial["estimate"]["source"]=="base","three actual asks are not completed sales")
	check(_state_digest()==before,"actual model/observation read-only")
	var first_bid:int=A._next_bid(strong_lot)
	if not _finish(_reserve(collector_id,"auction_bid",{"listing_id":strong_lot_id,"amount":first_bid}),"auction_bid"):return
	check(_wallet(collector_id)==collector_gold-first_bid and _owned(collector_id,strong_id).is_empty() and _physical(strong_id,A._escrow_id(strong_lot_id),"auction_escrow"),"actual leading escrow debit, not collector-owned item")
	var collector:Dictionary=_actor(collector_id)
	var leading:Array=A._own_leading_items(game,game.auction_state,collector_id)
	check(leading.size()==1 and leading[0]["id"]==strong_id and E.npc_collection_interest(collector,strong_lot["item"]),"own leading intent does not discover/own a trophy")
	check(not E.npc_has_physical_replacement(collector,strong_lot["item"]) and A._own_leading_items(game,game.auction_state,"player").is_empty(),"leading bidder is not physical custody and not another actor's intent")
	if dominance:
		check(not E.npc_purchase_redundant(collector,weak_lot["item"],[]) and E.npc_purchase_redundant(collector,weak_lot["item"],leading),"actual own-leading comparable intent filters weak candidate without fake purchase")
	var raised:int=A._next_bid(_lot_for(strong_id))
	if not _finish(game.auction_bid(strong_lot_id,raised),"auction_bid"):return
	check(raised>first_bid and _wallet(collector_id)==collector_gold and _wallet("player")==human_gold-raised and _lot_for(strong_id)["bidder_id"]=="player","actual competing outbid and exact predecessor refund")
	check(A._own_leading_items(game,game.auction_state,collector_id).is_empty() and not E.npc_purchase_redundant(_actor(collector_id),weak_lot["item"],[]),"outbid removes own duplicate suppression")
	before=_state_digest()
	var stale:Dictionary=game.activity_start_economy(_actor(collector_id),"auction_bid",{"listing_id":strong_lot_id,"amount":first_bid})
	check(not stale.get("ok",false) and not game.activity_busy(collector_id) and _state_digest()==before,"stale lower bid rejected with no debit, job, receipt, RNG or state mutation")
	if not _finish(_reserve(collector_id,"auction_buy",{"listing_id":weak_lot_id}),"auction_buy"):return
	var first_owned:Dictionary=_owned(collector_id,weak_id)
	check(not first_owned.is_empty() and _physical(weak_id,collector_id,"inventory") and not E.npc_has_physical_replacement(_actor(collector_id),first_owned) and E.npc_loot_intent(_actor(collector_id),first_owned)!="market","first actual bought collector trophy not released by discovery alone")
	if not _finish(_reserve(collector_id,"auction_buy",{"listing_id":strong_lot_id}),"auction_buy"):return
	check(_wallet(collector_id)==collector_gold-600 and _wallet("player")==human_gold and _owned(collector_id,strong_id).get("id")==strong_id and _physical(strong_id,collector_id,"inventory") and _physical(weak_id,collector_id,"inventory"),"actual second sale, previous player stake refunded; each exact physical item moves once")
	if dominance:
		var weak_owned:Dictionary=_owned(collector_id,weak_id);var strong_owned:Dictionary=_owned(collector_id,strong_id)
		check(E.npc_has_physical_replacement(_actor(collector_id),weak_owned) and not E.npc_has_physical_replacement(_actor(collector_id),strong_owned) and E.npc_loot_intent(_actor(collector_id),weak_owned)=="market" and E.npc_loot_intent(_actor(collector_id),strong_owned)!="market","real bought duplicate becomes surplus only with physical noninferior keeper")
		coverage["collector_physical_and_bid_duplicate"]=true
	else:
		incomplete=true
		coverage["collector_physical_and_bid_duplicate"]="NOT_EXERCISED: no naturally rolled strict comparable pair in fixed bounded control"
	for data in [[weak["seller"],100,200,weak_lot_id,weak_id],[strong["seller"],200,400,strong_lot_id,strong_id]]:
		var terminal:Dictionary=_terminal(data[3])
		check(terminal.get("status")=="sold" and terminal.get("mode")=="buy_now" and terminal.get("buyer_id")==collector_id and terminal.get("seller_id")==data[0] and terminal.get("item_id")==data[4] and terminal.get("price")==data[2] and terminal.get("fee")==A.sale_fee(data[2]),"actual terminal lot, buyer, seller, price and sale fee")
		check(_wallet(data[0])==int(sellers[data[0]])-A.listing_fee(data[1])+int(data[2])-A.sale_fee(data[2]),"exact actual seller payout minus both fees")
	check(_wallet(ref["seller"])==int(sellers[ref["seller"]])-A.listing_fee(300) and game.auction_state["fees_collected"]==fees_before+A.listing_fee(100)+A.listing_fee(200)+A.listing_fee(300)+A.sale_fee(200)+A.sale_fee(400),"actual gold conservation across fees, competing stakes and physical sales")
	var observation:Dictionary=game.market_observation(ref_id)
	if not check(observation.get("ok",false),"actual public comparable retained market evidence"):return
	check(observation["sale_count"]==2 and observation["completed_prices"]["count"]==2 and observation["completed_prices"]["median"]==300.0 and observation["completed_prices"]["comparison_scope"]=="coarse_bucket" and observation["active_asks"].size()==1 and observation["ask_prices"]["buy_now"]["median"]==900.0,"two distinct actual sale prices, separate unexecuted ask")
	var base:float=A._base_estimate(_lot_for(ref_id)["item"])
	var expected:int=clampi(roundi(base*0.55+clampf(300.0,base*0.35,base*3.0)*0.45),1,A.MAX_PRICE)
	check(observation["estimate"]["estimate"]==expected and observation["estimate"]["source"]=="model_blended" and observation["estimate"]["cache_status"]=="shape_only" and observation["estimate"]["count"]==2 and observation["estimate"]["confidence"]=="multiple_coarse_samples" and not observation["estimate"].has("samples"),"unchanged numeric model, factual coarse sale evidence distinct from cache confidence")
	check(not game.market_observation(weak_id).get("ok",false) and not game.item_provenance(strong_id).get("ok",false),"private other actor physical trophy does not become public after sale")
	var saved_receipts:Array=game.activity_data["receipts"].duplicate(true)
	var old_history:Array=game.auction_state["history"].duplicate(true)
	var save_path:String=game.save_path
	check(game.save_game() and game.load_game(false) and game.save_path==save_path,"actual isolated durable snapshot reload")
	check(game.market_observation(ref_id)==observation and game.activity_data["receipts"]==saved_receipts and game.auction_state["history"]==old_history and _physical(weak_id,collector_id,"inventory") and _physical(strong_id,collector_id,"inventory"),"actual durable prices, receipt ring and current custody survive reload exactly")
	if not _finish(_reserve(ref["seller"],"auction_cancel",{"listing_id":ref_lot_id}),"auction_cancel"):return
	check(_terminal(ref_lot_id).get("status")=="cancelled" and _terminal(ref_lot_id).get("price")==0 and _physical(ref_id,ref["seller"],"inventory") and not game.market_observation(ref_id).get("ok",false),"actual cancelled no-bid lot returns same physical item, no public price claim")
	var internal_after:Dictionary=M.observe(_actors(),game.guilds,game.auction_state,_owned(ref["seller"],ref_id),game.time_min)
	check(internal_after.get("ok",false) and internal_after["completed_prices"]==observation["completed_prices"] and internal_after["active_asks"].is_empty(),"cancelled actual lot is not an observed sale, no price cache inflation")
	var count_after:int=game.activity_data["receipts"].size()
	check(_advance(S.now_ms(game)) and game.activity_data["receipts"].size()==count_after and game.save_game(),"same due cannot replay transaction or award")
	coverage["competitive_price_and_custody"]=true

func _marginal(actor:Dictionary,item:Dictionary)->Dictionary:
	# Require a positive actual marginal gain on existing real worn gear;
	# exclude set math from this particular comparison, not from production.
	var slot:String=str(item.get("slot",""))
	var current:Dictionary=actor.get("equipment",{}).get(slot,{})
	if current.is_empty() or not E.npc_protected_loot(item) or not E.can_equip_item(actor,item) or not item.get("set_id","").is_empty() or not current.get("set_id","").is_empty() or slot==actor.get("identity",{}).get("favorite_slot",""):return {}
	var cls:String=actor["class_id"]
	var current_score:float=E.item_score(current,cls)
	var delta:float=E.item_score(item,cls)-current_score
	var ratio:float=delta/maxf(1.0,current_score)
	var threshold:float=lerpf(0.08,0.22,clampf(float(actor.get("identity",{}).get("frugality",0.5)),0.0,1.0))
	if delta<=0.001 or ratio>=threshold:return {}
	return {"ratio":ratio,"threshold":threshold,"slot":slot}

func _natural(input:String)->void:
	# Read-only actual mature synthetic 1000-NPC snapshot; no replay of the
	# controlled market or artificial custody. Root/QA must provide an
	# isolated recovered archive member, NEVER a personal save.
	if not check(not input.is_empty() and FileAccess.file_exists(input) and FileAccess.get_sha256(input)==NATURAL_SHA,"pinned genuine synthetic V3 input bytes"):return
	var copy:String="user://post_stage3_market_natural_%d.save"%OS.get_process_id()
	if not check(DirAccess.copy_absolute(ProjectSettings.globalize_path(input),ProjectSettings.globalize_path(copy))==OK and FileAccess.get_sha256(copy)==NATURAL_SHA,"isolated exact copy, original untouched"):return
	game.save_path=copy;game.save_enabled=false
	if not check(game.load_game(false) and game.npcs.size()==1000 and S.now_ms(game)==6120*60000,"actual mature unchanged V3 world load"):return
	game.set_speed(0)
	var audit:Dictionary=M.custody(_actors(),game.guilds,game.auction_state)
	if not check(audit.get("ok",false),"actual natural global physical custody"):return
	var before:String=_state_digest()
	var first:int=0;var redundant:int=0;var trader:int=0;var grinder:int=0
	var trader_preview_refusal:int=0;var grinder_preview_equip:int=0
	var own_lead:int=0
	for actor in game.npcs:
		var kind:String=actor.get("archetype","")
		var focus:String=actor.get("season",{}).get("focus",actor.get("identity",{}).get("preferred_activity",""))
		var cash_goal:bool=kind in ["Экономный","Казуал"] or focus=="Экономика"
		var cash_need:bool=int(actor["gold"])<E.npc_gold_reserve(actor)
		var is_collector:bool=kind=="Коллекционер"
		var is_grinder:bool=kind in ["Задрот","PvE-фармер"] and not cash_goal
		var relevant:Array=[]
		if is_collector or (cash_goal and cash_need and not is_collector) or is_grinder:
			for item in actor["inventory"]:
				if not E.npc_protected_loot(item):continue
				if is_collector:
					if E.npc_has_physical_replacement(actor,item):
						redundant+=1
						check(E.npc_loot_intent(actor,item)=="market","natural collector actual physical spare")
					else:
						first+=1
						check(E.npc_loot_intent(actor,item)!="market","natural collector no noninferior physical spare")
				elif not _marginal(actor,item).is_empty():
					var intent:String=E.npc_loot_intent(actor,item)
					if cash_goal and cash_need:
						trader+=1
						check(intent=="market","actual cash-constrained trader marginal non-favorite intent")
					elif is_grinder:
						grinder+=1
						check(intent=="equip","actual grinder marginal non-favorite intent")
					relevant.append(item)
			if not relevant.is_empty():
				# Same real quick_equip policy on a detached actual actor copy;
				# neither live owner nor RNG/event/receipt may be altered.
				var proposed:Dictionary=E.quick_equip(actor.duplicate(true))
				if not check(proposed.get("ok",false),"actual policy preview on detached custody"):return
				var selected_ids:Dictionary={}
				for picked in proposed.get("items",[]):selected_ids[picked["id"]]=true
				for item in relevant:
					if cash_goal and cash_need:
						trader_preview_refusal+=1
						check(not selected_ids.has(item["id"]),"actual trader protected sale-intended item excluded from quick-equip")
					elif selected_ids.has(item["id"]):
						grinder_preview_equip+=1
		var leading:Array=A._own_leading_items(game,game.auction_state,actor["id"])
		if leading.is_empty():continue
		for lot in game.auction_state["listings"]:
			if lot.get("seller_id")==actor["id"] or lot.get("bidder_id")==actor["id"] or lot.get("status")!="active" or A._is_expired(game,lot):continue
			if E.npc_purchase_redundant(actor,lot["item"],leading) and not E.npc_purchase_redundant(actor,lot["item"],[]):
				own_lead+=1
				break
	check(_state_digest()==before and FileAccess.get_sha256(input)==NATURAL_SHA and FileAccess.get_sha256(copy)==NATURAL_SHA,"natural projections do not write save/custody/RNG/time/events/receipts")
	coverage["natural_collector_first"]=first
	coverage["natural_collector_physical_duplicate"]=redundant
	coverage["natural_own_live_bid_duplicate"]=own_lead
	coverage["natural_cash_margin_trader"]=trader
	coverage["natural_cash_margin_trader_preview_refusal"]=trader_preview_refusal
	coverage["natural_grinder_margin"]=grinder
	coverage["natural_grinder_preview_equip"]=grinder_preview_equip
	print("NATURAL_READ_ONLY actual_trophies_no_spare=",first," actual_spares=",redundant," actual_own_bid_intents=",own_lead," trader_margin=",trader," trader_preview_refuses=",trader_preview_refusal," grinder_margin=",grinder," grinder_preview_equips=",grinder_preview_equip)
	for key in coverage:
		if int(coverage[key])==0:
			incomplete=true
			print("NOT_EXERCISED ",key," (actual pinned natural condition absent; no seed hunt or fake controls)")
func _run()->void:
	game=root.get_node("Game")
	game.set_process(false);game.activity_worker_count=1
	var natural:String=""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--natural="):natural=arg.trim_prefix("--natural=")
	if natural.is_empty():_competitive()
	else:_natural(natural)
	game.save_enabled=false
	print("POST_STAGE3_MARKET_ACTUAL_GAME ",checks-failures,"/",checks," failures=",failures," coverage_incomplete=",incomplete," coverage=",JSON.stringify(coverage))
	# Exit 2 is honest incomplete coverage, never accepted as a full pass.
	quit(1 if failures>0 or checks==0 else (2 if incomplete else 0))
