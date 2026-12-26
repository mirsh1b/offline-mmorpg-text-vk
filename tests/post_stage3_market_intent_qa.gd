extends SceneTree
# SOURCE-ONLY candidate fixture. Run later in isolated approved Godot lane.
# Actual generated QA-only inventory, no player save, no market sample writes,
# no changed production drop rates. Actual canonical Scheduler settlements.
const E=preload("res://scripts/economy.gd")
const A=preload("res://scripts/auction.gd")
const S=preload("res://scripts/activity_scheduler.gd")
const T=preload("res://scripts/economy_timing.gd")
const W=preload("res://scripts/activity_combat_worker.gd")
const M=preload("res://scripts/market_provenance.gd")

class Fixture extends RefCounted:
	var actors:Dictionary={}
	var rng:=RandomNumberGenerator.new()
	var activity_data:Dictionary={}
	var auction_state:Dictionary={}
	var guilds:Array=[]
	var events:Array=[]
	var time_min:float=0.0
	var offline_catchup_active:bool=false
	var time_scale:int=1
	func _init():
		rng.seed=210629
		activity_data=S.new_state(rng.seed)
		for id in ["player","collector","buyer","seller","other"]:
			var actor:Dictionary=E.init_player({"id":id,"nick":id,"class_id":"warrior","online":true,"energy":100.0,"energy_time":0.0,"level":1,"guild_id":"","combat_formation":"auto"},"f2p",rng)
			# QA-only explicit control wallets. No award/credit or real save.
			actor["level"]=90;actor["gold"]=50000
			actor["archetype"]="Коллекционер" if id=="collector" else "PvP-фанат"
			actor["identity"]={"favorite_slot":"weapon","frugality":0.5}
			actor["season"]={"focus":"Коллекция" if id=="collector" else "Арена"}
			actor["profile"]={"builds":1.0,"risk":0.5}
			actors[id]=actor
		A.ensure_state(self)
	func get_actor(id:String)->Dictionary:return actors.get(id,{})
	func calendar_minutes()->float:return time_min
	func energy_of(actor:Dictionary)->int:return int(actor.get("energy",100))
	func activity_scheduler_enabled()->bool:return true
	func activity_busy(id:String)->bool:return S.is_busy(self,id)
	func activity_start_economy(actor:Dictionary,kind:String,args:Dictionary)->Dictionary:return T.start_scheduled(self,actor,kind,args)
	func add_event(category:String,message:String,_args:Dictionary={})->void:events.append([category,message])
	func snapshot(include_rng:bool=true)->Dictionary:
		var result:Dictionary={"actors":actors,"activity":activity_data,"auction":auction_state,"events":events,"time":time_min}
		if include_rng:result["rng"]=rng.state
		return result
	func settle(packet:Dictionary)->Dictionary:return T.settle_scheduled(self,packet)

var checks:int=0
var failures:int=0
func check(ok:bool,note:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: ",note)

func _piece(g:Fixture,slot:String,affinity:String="warrior",level:int=30,rarity:int=4)->Dictionary:
	var weights:Array=[0,0,0,0,0,0];weights[rarity]=100
	for i in range(200):
		var item:Dictionary=E.generate_item(level,weights,g.rng,"QA registered market intent",slot,affinity)
		if item["special_affix"].is_empty():return item
	check(false,"bounded actual plain item generation")
	return {}

func _register(g:Fixture,owner:String,item:Dictionary)->bool:
	if item.is_empty():return false
	var ok:bool=E.assign_reward_item(g.get_actor(owner),item)["ok"]
	check(ok,"register genuine distinct generated QA item")
	return ok

func _pair(g:Fixture,slot:String="ring",affinity:String="warrior")->Dictionary:
	# Two separately generated physical pieces; never edit a stat, duplicate an
	# owned record, or invent an origin. Only register selected real QA pieces.
	var buckets:Dictionary={}
	for i in range(850):
		var candidate:Dictionary=_piece(g,slot,affinity)
		if candidate.is_empty():break
		var keys:Array=candidate["bonus_stats"].keys();keys.sort()
		var key:String=JSON.stringify(keys)
		if not buckets.has(key):buckets[key]=[]
		for previous in buckets[key]:
			var stronger:bool=E.npc_noninferior_trophy(g.actors["buyer"],candidate,previous)
			var weaker:bool=E.npc_noninferior_trophy(g.actors["buyer"],previous,candidate)
			if stronger!=weaker:
				return {"strong":candidate if stronger else previous,"weak":previous if stronger else candidate}
		buckets[key].append(candidate)
	check(false,"find a real strictly non-inferior same-kind pair within bound")
	return {}

func _market(g:Fixture,actor_id:String,kind:String,args:Dictionary)->Dictionary:
	var ticket:Dictionary=T.start_scheduled(g,g.get_actor(actor_id),kind,args)
	check(ticket.get("ok",false),"actual reservation "+kind+": "+str(ticket.get("error","")))
	if not ticket.get("ok",false):return {}
	var job_id:String=ticket["job_id"];var job:Dictionary=S.job(g,job_id)
	g.time_min=S.to_minutes(int(job["end_ms"]))
	var completed:Dictionary=S.complete(g,job_id,g.settle)
	check(completed.get("ok",false),"actual completed "+kind)
	var result:Dictionary=completed.get("outcome",{}).get("result",{})
	check(result.get("ok",false),"actual economic settlement "+kind)
	return result

func _list(g:Fixture,id:String,item:Dictionary,opening:int,buy_now:int)->Dictionary:
	return _market(g,id,"auction_list",{"item_id":item["id"],"start_price":opening,"buy_now":buy_now,"duration":180})

func _own_bids(g:Fixture,id:String)->Array:return A._own_leading_items(g,g.auction_state,id)
func _view(g:Fixture,item:Dictionary)->Dictionary:return M.observe(g.actors,g.guilds,g.auction_state,item,g.time_min)

func _collector()->void:
	var g=Fixture.new()
	var pair:Dictionary=_pair(g)
	if pair.is_empty():return
	var weak:Dictionary=pair["weak"];var strong:Dictionary=pair["strong"]
	var collector:Dictionary=g.actors["collector"]
	if not _register(g,"collector",weak):return
	# Already discovered does not mean spare custody. Out-of-level collector
	# in a cash-focused season retains first actual trophy.
	collector["level"]=10;collector["gold"]=0;collector["season"]["focus"]="Экономика"
	check(bool(collector["collections"]["legendary"].get("ring",false)),"actual registered discovery")
	var before:String=W.digest(g.snapshot())
	check(not E.npc_has_physical_replacement(collector,weak) and E.npc_loot_intent(collector,weak)=="hold","first actual physical trophy held through cash need")
	check(W.digest(g.snapshot())==before,"first trophy policy read-only")
	if not _register(g,"collector",strong):return
	check(E.npc_has_physical_replacement(collector,weak) and not E.npc_has_physical_replacement(collector,strong),"only real dominated copy surplus")
	check(E.npc_loot_intent(collector,weak)=="market" and E.npc_loot_intent(collector,strong)=="hold","surplus via market; actual stronger trophy remains")
	# Remove stronger copy through genuine transfer: old discovery and a
	# possible public ask cannot serve as physical replacement.
	check(E.transfer_owned_item(collector,g.actors["seller"],str(strong["id"]))["ok"],"actual physical transfer")
	check(not E.npc_has_physical_replacement(collector,weak) and E.npc_loot_intent(collector,weak)=="hold","first remaining trophy reprotected immediately")
	var mythic:Dictionary=_piece(g,"ring","warrior",30,5)
	if not _register(g,"collector",mythic):return
	check(not E.npc_noninferior_trophy(collector,mythic,weak) and not E.npc_noninferior_trophy(collector,weak,mythic),"rarity-specific physical trophies not interchangeable")
	var bow:Dictionary=_piece(g,"weapon","archer");var blade:Dictionary=_piece(g,"weapon","warrior")
	if not _register(g,"collector",bow) or not _register(g,"collector",blade):return
	check(not E.npc_noninferior_trophy(collector,bow,blade) and not E.npc_noninferior_trophy(collector,blade,bow),"weapon affinity preserved")
	var set_a:Dictionary=E.generate_item(30,[0,0,0,0,100,0],g.rng,"QA registered set","ring","","vanguard",1.0)
	var set_b:Dictionary=E.generate_item(30,[0,0,0,0,100,0],g.rng,"QA registered set","ring","","shadow",1.0)
	if not _register(g,"collector",set_a) or not _register(g,"collector",set_b):return
	check(set_a["set_id"]=="vanguard" and set_b["set_id"]=="shadow" and not E.npc_noninferior_trophy(collector,set_a,set_b) and not E.npc_noninferior_trophy(collector,set_b,set_a),"genuine different set-family same-slot trophies are distinct")
	var special:Dictionary={}
	for i in range(2000):
		var generated:Dictionary=E.generate_item(30,[0,0,0,0,100,0],g.rng,"QA registered special","ring")
		if not generated["special_affix"].is_empty():
			special=generated;break
	check(not special.is_empty(),"bounded genuine rare special-affix roll (actual configured chance)")
	if not special.is_empty() and _register(g,"collector",special):
		check(not E.npc_noninferior_trophy(collector,special,weak) and not E.npc_noninferior_trophy(collector,weak,special),"genuine special versus ordinary same-slot trophy distinct")
	var unknown:Dictionary=weak.duplicate(true);unknown.erase("special_affix")
	check(not E.npc_noninferior_trophy(collector,strong,unknown),"unknown legacy identity fails closed, no migration")
	check(M.custody(g.actors,g.guilds,g.auction_state)["ok"],"all actual physical trophies unique in custody")

func _future_dominance()->void:
	var g=Fixture.new()
	var buyer:Dictionary=g.actors["buyer"]
	var lower:Dictionary=_piece(g,"ring","warrior",30)
	if not _register(g,"buyer",lower):return
	var actual_base:Dictionary=lower["base_main"].duplicate(true)
	var actual_bonus:Dictionary=lower["base_bonus"].duplicate(true)
	# Three legitimate guaranteed paid upgrades; no direct rank or stat edits.
	for i in range(3):
		check(E.upgrade(buyer,str(lower["id"]),g.rng).get("upgraded",false),"actual paid lower-level enhancement")
	check(lower["upgrade"]==3 and lower["base_main"]==actual_base and lower["base_bonus"]==actual_bonus,"actual base vectors survive real enhancement")
	var higher:Dictionary={}
	var lower_cap:Dictionary=lower.duplicate();lower_cap["upgrade"]=E.MAX_UPGRADE;E._recompute_item(lower_cap)
	for i in range(1000):
		var item:Dictionary=_piece(g,"ring","warrior",31)
		if E._npc_stat_vector_at_least(lower["stats"],item["stats"]) and (not E._npc_stat_vector_at_least(lower["base_main"],item["base_main"]) or not E._npc_stat_vector_at_least(lower["base_bonus"],item["base_bonus"])):
			var cap:Dictionary=item.duplicate();cap["upgrade"]=E.MAX_UPGRADE;E._recompute_item(cap)
			if not E._npc_stat_vector_at_least(lower_cap["stats"],cap["stats"]):
				higher=item;break
	check(not higher.is_empty(),"bounded genuine lower-level current domination but weaker actual base")
	if not higher.is_empty() and _register(g,"buyer",higher):
		var before:String=W.digest(g.snapshot())
		check(not E.npc_noninferior_trophy(buyer,lower,higher),"enhanced apparent duplicate cannot lose stronger future base")
		var alt_cap:Dictionary=lower.duplicate();var higher_cap:Dictionary=higher.duplicate()
		alt_cap["upgrade"]=E.MAX_UPGRADE;higher_cap["upgrade"]=E.MAX_UPGRADE
		E._recompute_item(alt_cap);E._recompute_item(higher_cap)
		check(not E._npc_stat_vector_at_least(alt_cap["stats"],higher_cap["stats"]),"actual equal-max projection exposes loss")
		check(W.digest(g.snapshot())==before,"equal-rank projection changes no real physical item, RNG or time")
		var unknown:Dictionary=higher.duplicate(true);unknown.erase("base_bonus")
		check(not E.npc_noninferior_trophy(buyer,lower,unknown),"legacy missing base never inferred from enhanced stats")
	var set_low:Dictionary=E.generate_item(30,[0,0,0,0,100,0],g.rng,"QA registered set","ring","","vanguard",1.0)
	var set_high:Dictionary=E.generate_item(31,[0,0,0,0,100,0],g.rng,"QA registered set","ring","","vanguard",1.0)
	var set_partner:Dictionary=E.generate_item(40,[0,0,0,0,100,0],g.rng,"QA registered set","helmet","","vanguard",1.0)
	for item in [set_low,set_high,set_partner]:
		if not _register(g,"buyer",item):return
	check(E.equip(buyer,str(set_partner["id"]))["ok"] and E.equip(buyer,str(set_low["id"]))["ok"],"actual lower-level two-piece set equipped")
	var low_hp:float=0.0
	for row in E._set_info(buyer["equipment"]):
		if row["id"]=="vanguard":low_hp=float(row["bonuses"].get("hp",0.0))
	check(E.equip(buyer,str(set_high["id"]))["ok"],"actual higher-level same-family replacement equipped")
	var high_hp:float=0.0
	for row in E._set_info(buyer["equipment"]):
		if row["id"]=="vanguard":high_hp=float(row["bonuses"].get("hp",0.0))
	check(high_hp>low_hp and low_hp>0.0 and not E.npc_noninferior_trophy(buyer,set_low,set_high),"actual set threshold scales with level; preserve higher-level set piece")
	check(M.custody(g.actors,g.guilds,g.auction_state)["ok"],"all actual enhancement and set test custody unique")

func _buy_duplicate_rng(g:Fixture,weak_lot:Dictionary,strong_lot:Dictionary)->void:
	var buyer:Dictionary=g.actors["buyer"]
	var rng_seed:int=-1
	var expected:int=0
	# Deliberate QA seed search, not new production randomness. Choose the
	# existing market-buy gate and at least one sampled weak lot. Existing
	# own leading strong lot is skipped by baseline bidder condition.
	for seed in range(5000):
		var probe:=RandomNumberGenerator.new();probe.seed=seed
		if probe.randf()<0.035:continue
		if not buyer.get("inventory",[]).is_empty() and probe.randf()<0.05+0.07*float(buyer["profile"]["builds"]):continue
		if probe.randf()>0.08+0.10*float(buyer["profile"]["builds"]):continue
		var eligible:int=0
		for i in range(mini(26,g.auction_state["listings"].size())):
			var sampled:Dictionary=g.auction_state["listings"][probe.randi_range(0,g.auction_state["listings"].size()-1)]
			if sampled["id"]==strong_lot["id"]:continue
			if sampled["id"]==weak_lot["id"]:
				# This QA candidate has an affordable nonzero buy-now, actual
				# wear gain and protected intent. Baseline conditional draw.
				probe.randf();eligible+=1
		if eligible>0:
			rng_seed=seed;expected=probe.state;break
	check(rng_seed>=0,"bounded QA seed with actual market sample")
	if rng_seed<0:return
	g.rng.seed=rng_seed
	var before:String=W.digest(g.snapshot(false));var receipts:int=g.activity_data["receipts"].size()
	check(not A.actor_action(g,buyer),"real sampled redundant protected buy makes no action")
	check(g.rng.state==expected,"exact pre-existing conditional purchase RNG draws, no added or omitted sample")
	check(W.digest(g.snapshot(false))==before and g.activity_data["receipts"].size()==receipts and not S.is_busy(g,"buyer"),"no unnecessary gold reserve, custody, receipt, activity or time change")

func _purchase_intent()->void:
	var g=Fixture.new()
	var pair:Dictionary=_pair(g)
	if pair.is_empty():return
	var weak:Dictionary=pair["weak"];var strong:Dictionary=pair["strong"]
	var buyer:Dictionary=g.actors["buyer"]
	if not _register(g,"seller",weak) or not _register(g,"buyer",strong):return
	check(E.npc_loot_intent(buyer,weak)=="equip" and E.npc_loot_intent(buyer,strong)=="equip","fixture real candidate and owned better equip-intended")
	var before:String=W.digest(g.snapshot())
	check(E.npc_purchase_redundant(buyer,weak,[]),"same-kind actual bag already provides non-inferior equipment intent")
	check(W.digest(g.snapshot())==before,"own bag decision pure")
	check(E.transfer_owned_item(buyer,g.actors["other"],str(strong["id"]))["ok"],"real alternative moves out of buyer custody")
	check(not E.npc_purchase_redundant(buyer,weak,[]),"foreign private bag cannot suppress buyer")
	var weak_lot:Dictionary=_list(g,"seller",weak,100,150)
	var strong_lot:Dictionary=_list(g,"other",strong,100,160)
	if weak_lot.is_empty() or strong_lot.is_empty():return
	var strong_id:String=str(strong_lot["id"])
	var wallet:int=int(buyer["gold"])
	var result:Dictionary=_market(g,"buyer","auction_bid",{"listing_id":strong_id,"amount":100})
	if result.is_empty():return
	check(int(buyer["gold"])==wallet-100 and E.find_item(buyer,str(strong["id"])).is_empty(),"real leading escrow debit, no physical award")
	check(_own_bids(g,"buyer").size()==1 and E.npc_purchase_redundant(buyer,weak,_own_bids(g,"buyer")),"current own leading bid only protects redundant purchase intent")
	check(not E.npc_has_physical_replacement(buyer,weak),"leading bid is not owned trophy")
	_buy_duplicate_rng(g,weak_lot,strong_lot)
	result=_market(g,"collector","auction_bid",{"listing_id":strong_id,"amount":105})
	if result.is_empty():return
	check(int(buyer["gold"])==wallet and _own_bids(g,"buyer").is_empty(),"actual outbid returns gold and removes intent")
	check(not E.npc_purchase_redundant(buyer,weak,_own_bids(g,"buyer")),"outbid does not suppress later legal purchase")
	check(_market(g,"buyer","auction_buy",{"listing_id":str(weak_lot["id"])}).get("ok",false),"actual legal nonduplicate buy still works")
	check(E.find_item(buyer,str(weak["id"])).get("owner_id","")==buyer["id"] and M.custody(g.actors,g.guilds,g.auction_state)["ok"],"actual purchase transfers one item; custody holds")

func _price()->void:
	var g=Fixture.new()
	var target:Dictionary=_piece(g,"weapon","warrior")
	if not _register(g,"player",target):return
	var base:float=A._base_estimate(target)
	var base_price:int=clampi(roundi(base),1,A.MAX_PRICE)
	var before:String=W.digest(g.snapshot())
	var projection:Dictionary=A.market_price_projection(g.auction_state,target,g.time_min)
	check(projection["source"]=="base" and projection["estimate"]==base_price and projection["confidence"]=="no_observed_sample","no sample: unchanged model-only valuation")
	var stale_samples:Dictionary={};stale_samples[A._market_key(target)]=[200]
	var legacy:Dictionary={"market_version":1,"market_samples":stale_samples}
	var old_legacy:Dictionary=legacy.duplicate(true)
	check(A.market_price_projection(legacy,target,g.time_min)["estimate"]==base_price and legacy==old_legacy and W.digest(g.snapshot())==before,"pure legacy projection never migrates or invents sales")
	for pair in [["buyer",200],["other",400]]:
		var item:Dictionary=_piece(g,"weapon","warrior")
		if not _register(g,"seller",item):return
		var lot:Dictionary=_list(g,"seller",item,int(pair[1]),int(pair[1]))
		if lot.is_empty():return
		if _market(g,str(pair[0]),"auction_buy",{"listing_id":str(lot["id"])}).is_empty():return
		projection=A.market_price_projection(g.auction_state,target,g.time_min)
		var view:Dictionary=_view(g,target)
		if not view.get("ok",false):
			check(false,"valid actual market observer: "+str(view.get("error","")));return
		check(view["completed_prices"]["comparison_scope"]=="coarse_bucket" and not view["estimate"].has("samples"),"historical sale evidence coarse; no secondary cached history exposure")
		if int(pair[1])==200:
			check(projection["source"]=="base" and projection["estimate"]==base_price and projection["count"]==1,"one actual sale does not turn model into an observed quote")
		else:
			var expected:int=clampi(roundi(base*0.55+clampf(300.0,base*0.35,base*3.0)*0.45),1,A.MAX_PRICE)
			check(projection["source"]=="model_blended" and projection["estimate"]==expected and projection["count"]==2,"two actual samples: unchanged old numerical blend, honest source")
			check(view["completed_prices"]["median"]==300.0 and view["completed_prices"]["confidence"]=="multiple_coarse_samples","actual retained sales median separately")
			# Only copied synthetic negative states, never repair/mutate live
			# cache or claim self-consistent shape is independent sale evidence.
			var key:String=A._market_key(target)
			for kind in ["duplicate","string_price","future_time","nan_time","oversized"]:
				var bad:Dictionary=g.auction_state.duplicate(true)
				var rows:Array=bad["market_samples"][key]
				match kind:
					"duplicate":rows.append(rows[0].duplicate(true))
					"string_price":rows[0]["price"]="200"
					"future_time":rows[-1]["time"]=g.time_min+1.0
					"nan_time":rows[0]["time"]=NAN
					"oversized":
						while rows.size()<=A.MARKET_SAMPLE_LIMIT:rows.append(rows[0].duplicate(true))
				var invalid:Dictionary=A.market_price_projection(bad,target,g.time_min)
				check(invalid["source"]=="base" and invalid["cache_status"]=="invalid_shape" and invalid["confidence"]=="unknown_cache" and invalid["estimate"]==base_price,"invalid copied cache model-only "+kind)
			check(A.market_price_projection(g.auction_state,target,g.time_min)==projection,"negative copies did not mutate actual price cache")
		g.time_min+=61.0
	# Actual current asks: exact captured identity and an incompatible weapon
	# with the same coarse bucket. No ask enters completed-sale statistics.
	var compatible:Dictionary=_piece(g,"weapon","warrior")
	var coarse:Dictionary=_piece(g,"weapon","archer")
	var ranked:Dictionary=_piece(g,"weapon","warrior")
	for item in [compatible,coarse,ranked]:
		if not _register(g,"seller",item):return
	check(E.upgrade(g.actors["seller"],str(ranked["id"]),g.rng).get("upgraded",false),"real paid rank +1")
	for row in [[compatible,900],[coarse,1200],[ranked,1500]]:
		if _list(g,"seller",row[0],int(row[1]),int(row[1])).is_empty():return
	before=W.digest(g.snapshot())
	var observed:Dictionary=_view(g,target)
	check(observed.get("ok",false),"real active market observation")
	if not observed.get("ok",false):return
	check(observed["compatible_ask_count"]==1 and observed["coarse_only_ask_count"]==2 and observed["compatible_ask_prices"]["buy_now"]["median"]==900.0,"exact known current affinity/rank/name distinguished from coarse asks")
	check(observed["completed_prices"]["median"]==300.0 and observed["completed_prices"]["count"]==2 and observed["ask_prices"]["buy_now"]["median"]==1200.0,"active asks not sale prices")
	check(W.digest(g.snapshot())==before,"all pricing observation read-only, no RNG, custody, time or state change")
	g.time_min+=181.0
	var expired:Dictionary=_view(g,target)
	check(expired.get("ok",false) and expired["active_asks"].is_empty() and expired["expired_unsettled_escrow"]==3,"expired unsettled escrow is not current ask")

func _initialize()->void:
	_collector()
	_future_dominance()
	_purchase_intent()
	_price()
	print("POST_STAGE3_MARKET_INTENT_QA ", "PASS" if failures==0 else "FAIL", " checks=",checks," failures=",failures)
	quit(failures)
