extends SceneTree
# Controlled detached host uses real Economy, Auction, EconomyTiming, Combat
# worker and Scheduler. No full Game wiring, actual user save or new rates.
const E=preload("res://scripts/economy.gd")
const A=preload("res://scripts/auction.gd")
const S=preload("res://scripts/activity_scheduler.gd")
const T=preload("res://scripts/economy_timing.gd")
const C=preload("res://scripts/combat.gd")
const W=preload("res://scripts/activity_combat_worker.gd")
const P=preload("res://scripts/receipt_provenance.gd")
const M=preload("res://scripts/material_ledger.gd")
const Market=preload("res://scripts/market_provenance.gd")
const D=preload("res://scripts/world_dialogue.gd")
# QA-only explicit quantity to exercise the empty-by-default policy mechanics.
# This is NOT a feature policy, drop rate, item definition or actual reward.
const QA_POLICY={"qa-only":{"dungeon":{"qa_counter":1}}}
class Fixture extends RefCounted:
	var actors:Dictionary={}
	var rng:=RandomNumberGenerator.new()
	var activity_data:Dictionary={}
	var auction_state:Dictionary={}
	var guilds:Array=[]
	var rare_drops:Array=[]
	var offline_catchup_active:bool=false
	var time_min:float=0.0
	var time_scale:int=1
	var events:Array=[]
	var materials:Dictionary=M.new_state()
	var dialogue:Dictionary=D.new_state()
	var material_capture:Dictionary={}
	var dialogue_capture:Dictionary={}
	var no_policy:bool=false
	var precommit_denied:bool=false
	var invalid_packet_denied:bool=false
	var pure_capture:bool=false
	func _init():
		rng.seed=119284
		activity_data=S.new_state(rng.seed)
		for id in ["player","npc_a","npc_b","npc_c"]:
			var actor:Dictionary=E.init_player({"id":id,"nick":id,"class_id":"warrior","online":true,"energy":100.0,"energy_time":0.0,"level":30,"guild_id":"","combat_formation":"auto"},"f2p",rng)
			actor["gold"]=50000
			actors[id]=actor
		A.ensure_state(self)
	func get_actor(id:String)->Dictionary:return actors.get(id,{})
	func calendar_minutes()->float:return time_min
	func energy_of(actor:Dictionary)->int:return int(actor.get("energy",100))
	func activity_scheduler_enabled()->bool:return true
	func activity_busy(id:String)->bool:return S.is_busy(self,id)
	func add_event(category:String,message:String,_args:Dictionary={})->void:events.append([category,message])
	func snapshot()->Dictionary:return {"actors":actors,"activity":activity_data,"auction":auction_state,"guilds":guilds,"drops":rare_drops,"rng":rng.state,"time":time_min,"materials":materials,"dialogue":dialogue}
	func settle(packet:Dictionary)->Dictionary:
		if T.supported(packet["kind"]):return T.settle_scheduled(self,packet)
		if packet["kind"]=="chat_reply":
			dialogue_capture=D.capture_settlement(self,dialogue,packet)
			if not dialogue_capture["ok"]:return dialogue_capture
			precommit_denied=not D.append_completed(self,dialogue,dialogue_capture["capture"])["ok"]
			return {"ok":true,"action_ok":dialogue_capture["action_ok"]}
		var before:String=W.digest(snapshot())
		no_policy=not M.capture_award(self,packet,"qa-only")["ok"]
		material_capture=M.capture_award(self,packet,"qa-only",QA_POLICY)
		precommit_denied=not M.append_completed(self,materials,material_capture,QA_POLICY)["ok"]
		var altered:Dictionary=packet.duplicate(true);altered["passive_ids"]=["ghost"]
		invalid_packet_denied=not P.capture(self,altered)["ok"]
		pure_capture=W.digest(snapshot())==before
		return {"ok":true}
var checks:int=0
var failures:int=0
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL: ",label)
func _item(g:Fixture,id:String,rarity:int=2,slot:String="ring")->Dictionary:
	var weights:Array=[0,0,0,0,0,0];weights[rarity]=100
	var a:Dictionary=g.get_actor(id)
	var item:Dictionary=E.generate_item(30,weights,g.rng,"QA registered custody item",slot,"warrior")
	check(E.assign_reward_item(a,item)["ok"],"actual item award adapter")
	return item
func _complete(g:Fixture,ticket:Dictionary)->Dictionary:
	check(ticket.get("ok",false),"actual reservation: "+str(ticket.get("error","")))
	if not ticket.get("ok",false):return {"ok":false}
	var job_id:String=ticket["job_id"];var job:Dictionary=S.job(g,job_id)
	g.time_min=S.to_minutes(int(job["end_ms"]))
	var result:Dictionary=S.complete(g,job_id,g.settle)
	check(result.get("ok",false),"actual completion: "+str(result.get("error","")))
	return result
func _market(g:Fixture,id:String,kind:String,args:Dictionary)->Dictionary:
	var completed:Dictionary=_complete(g,T.start_scheduled(g,g.get_actor(id),kind,args))
	return completed.get("outcome",{}).get("result",{})
func _list(g:Fixture,owner:String,item:Dictionary,price:int)->Dictionary:
	return _market(g,owner,"auction_list",{"item_id":item["id"],"start_price":price,"buy_now":price,"duration":180})
func _sell(g:Fixture,item:Dictionary,buyer:String,price:int)->bool:
	var lot:Dictionary=_list(g,"player",item,price)
	return not lot.is_empty() and _market(g,buyer,"auction_buy",{"listing_id":lot["id"]}).get("ok",false)
func _observe(g:Fixture,item:Dictionary)->Dictionary:return Market.observe(g.actors,g.guilds,g.auction_state,item,g.time_min)
func _market_dialogue()->void:
	var g=Fixture.new()
	var inspection:Dictionary=_item(g,"player")
	check(_observe(g,inspection)["completed_prices"]["median"]==null,"no actual sales means explicit null")
	check(_sell(g,inspection,"npc_a",200),"first real buy-now via Scheduler + EconomyTiming")
	g.time_min+=61.0
	var second:Dictionary=_item(g,"player")
	check(_sell(g,second,"npc_b",400),"second real buy-now via Scheduler + EconomyTiming")
	g.time_min+=61.0
	var third:Dictionary=_item(g,"npc_a")
	var listed:Dictionary=_list(g,"npc_a",third,9999)
	check(listed.get("ok",false),"real competing ask in actual escrow")
	var before:String=W.digest(g.snapshot());var view:Dictionary=_observe(g,inspection)
	check(view.get("ok",false),"read actual auction")
	if not view.get("ok",false):printerr(view);return
	check(view["completed_prices"]["median"]==300.0 and view["sale_count"]==2 and view["completed_prices"]["range"]==[200,400],"separate exact completed prices")
	check(view["ask_prices"]["buy_now"]["median"]==9999.0 and view["active_asks"].size()==1,"real ask excluded from completed prices")
	check(W.digest(g.snapshot())==before,"market observer no writes or RNG")
	check(Market.current_item(g.actors,g.guilds,g.auction_state,"player",third["id"],g.time_min)["ok"],"current public escrow visible")
	check(not Market.current_item(g.actors,g.guilds,g.auction_state,"player",inspection["id"],g.time_min)["ok"],"other private inventory not visible")
	check(Market.current_item(g.actors,g.guilds,g.auction_state,"npc_a",inspection["id"],g.time_min)["custody"]["custodian"]=="npc_a","actual current owner distinct from origin")
	var corrupt:Dictionary=g.auction_state.duplicate(true);corrupt["history"].append(corrupt["history"][0].duplicate(true))
	check(not Market.observe(g.actors,g.guilds,corrupt,inspection,g.time_min)["ok"],"duplicate sale history not used")
	var actors:Dictionary=g.actors.duplicate(true);actors["player"]["inventory"].append(actors["npc_a"]["inventory"][0].duplicate(true))
	check(not Market.custody(actors,g.guilds,g.auction_state)["ok"],"duplicate physical item rejected across custody")
	var intent:Dictionary=D.prepare(g,g.dialogue,"npc_a","ask_lot",listed["id"],"direct")
	check(intent.get("ok",false),"actual lot context and explicit typed direct option")
	check(W.digest(g.snapshot())==before,"prepare is read-only")
	if not intent.get("ok",false):return
	var ticket:Dictionary=S.reserve_activity(g,"chat_reply",intent["context"],["player"],{},1)
	var completed:Dictionary=_complete(g,ticket)
	check(completed.get("outcome",{}).get("action_ok",false) and g.precommit_denied,"accepted on exact real Scheduler boundary; precommit visibility denied")
	var captured:Dictionary=g.dialogue_capture.get("capture",{})
	var appended:Dictionary=D.append_completed(g,g.dialogue,captured)
	check(appended.get("ok",false),"receipt-backed dialogue append")
	if not appended.get("ok",false):printerr(appended);return
	g.dialogue=appended["state"]
	check(D.visible(g,g.dialogue,"player").size()==1 and D.visible(g,g.dialogue,"npc_a").size()==1 and D.visible(g,g.dialogue,"npc_b").is_empty(),"direct participants only")
	check(not D.append_completed(g,g.dialogue,captured)["ok"],"dialogue receipt duplicate refused")
	check(not D.prepare(g,g.dialogue,"npc_a","ask_lot",listed["id"],"trade")["ok"],"scope change cannot bypass source dedup")
	check(D.validate_loaded(bytes_to_var(var_to_bytes(g.dialogue)),g.activity_data,g.actors),"dialogue exact durable Variant roundtrip")
	var corrupt_dialogue:Dictionary=g.dialogue.duplicate(true);corrupt_dialogue["entries"][0]["message"]["reply"]="invented"
	corrupt_dialogue["entries"][0]["seal"]=P.seal(corrupt_dialogue["entries"][0],"seal")
	check(not D.validate_loaded(corrupt_dialogue,g.activity_data,g.actors),"self-resealed false response rejected")
	g.time_min+=61.0
	var another:Dictionary=_item(g,"npc_b")
	var another_lot:Dictionary=_list(g,"npc_b",another,1234)
	var stale:Dictionary=D.prepare(g,g.dialogue,"npc_b","ask_lot",another_lot["id"],"trade")
	check(stale.get("ok",false),"legitimate option before target logout")
	if stale.get("ok",false):
		ticket=S.reserve_activity(g,"chat_reply",stale["context"],["player"],{},1)
		g.get_actor("npc_b")["online"]=false
		completed=_complete(g,ticket)
		check(completed.get("ok",false) and not completed.get("outcome",{}).get("action_ok",true),"stale domain refusal settles once instead of wedging world")
		var refusal:Dictionary=D.append_completed(g,g.dialogue,g.dialogue_capture["capture"])
		check(refusal.get("ok",false) and D.visible(g,refusal["state"],"npc_c").is_empty(),"durable refusal is not public or fake chat")
	# Controlled structural membership fixture, not a generated guild plan.
	g.guilds=[{"id":"guild_fixture","members":["player","npc_a","npc_b"],"bank":[]}]
	for id in ["player","npc_a","npc_b"]:
		g.get_actor(id)["guild_id"]="guild_fixture";g.get_actor(id)["guild_joined_at"]=maxf(0.0,g.time_min-1.0)
	var audience:Dictionary=D._audience(g,"player","npc_a","guild")
	check(D.allowed(g,"npc_b",audience,"player","npc_a") and not D.allowed(g,"npc_c",audience,"player","npc_a"),"captured guild membership")
	g.guilds[0]["members"]=["player","npc_a","npc_c"];g.get_actor("npc_b")["guild_id"]="";g.get_actor("npc_c")["guild_id"]="guild_fixture";g.get_actor("npc_c")["guild_joined_at"]=g.time_min
	check(not D.allowed(g,"npc_b",audience,"player","npc_a") and not D.allowed(g,"npc_c",audience,"player","npc_a"),"former and newly joined members cannot read old private audience")
	g.guilds[0]["members"].append("npc_b");g.get_actor("npc_b")["guild_id"]="guild_fixture";g.get_actor("npc_b")["guild_joined_at"]=g.time_min
	check(not D.allowed(g,"npc_b",audience,"player","npc_a"),"same guild rejoin with new tenure cannot read old typed audience")
func _material()->void:
	var g=Fixture.new()
	check(M.validate_loaded(g.materials,g.activity_data,g.actors),"empty legacy migration, no backdated grants")
	var player:Dictionary=g.get_actor("player")
	var foe:Dictionary=C.enemy(0,1,"normal")
	var started:Dictionary=S.reserve_combat(g,"dungeon",{"actor_id":"player","kind":"dungeon"},[player],[foe],{"player":10},{"detailed":false})
	check(started.get("ok",false),"actual PvE combat reserve")
	if not started.get("ok",false):return
	check(S.resolve_batch(g,[started["job_id"]],1).get("ok",false),"actual Combat worker resolves")
	var completed:Dictionary=_complete(g,started)
	check(completed.get("ok",false) and g.no_policy and g.precommit_denied and g.invalid_packet_denied and g.pure_capture,"empty production policy, actual capture, fake packet, no premature reward or RNG")
	check(g.material_capture.get("ok",false),"actual active winning participant under QA-only explicit policy")
	if not g.material_capture.get("ok",false):printerr(g.material_capture);return
	var next:Dictionary=M.append_completed(g,g.materials,g.material_capture,QA_POLICY)
	check(next.get("ok",false),"actual completed material receipt under isolated QA policy")
	if not next.get("ok",false):printerr(next);return
	check(g.materials["entries"].is_empty() and next["lots"].size()==1,"detached immutable ledger")
	g.materials=next["state"]
	var lot:Dictionary=next["lots"].values()[0]
	check(lot["issued"]==1 and lot["holdings"]=={"actor:player":1} and lot["consumed"]==0,"actual origin actor, conserved QA unit")
	check(not M.append_completed(g,g.materials,g.material_capture,QA_POLICY)["ok"],"same material receipt cannot reissue")
	check(M.validate_loaded(bytes_to_var(var_to_bytes(g.materials)),g.activity_data,g.actors,{},QA_POLICY),"exact staged material roundtrip")
	check(not M.validate_loaded(g.materials,g.activity_data,g.actors),"unapproved production registry rejects QA policy")
	var tampered:Dictionary=g.materials.duplicate(true);tampered["entries"][0]["grants"][0]["quantity"]=99;tampered["entries"][0]["seal"]=P.seal(tampered["entries"][0],"seal")
	check(not M.validate_loaded(tampered,g.activity_data,g.actors,{},QA_POLICY),"self-resealed unapproved material quantity rejected")
	# Pure conservation fold test only (no material scheduler/action exists).
	var lots:Dictionary=next["lots"].duplicate(true);var escrows:Dictionary={};var lot_id:String=lots.keys()[0]
	var reserve:Dictionary={"kind":"material_reserve","actor_id":"player","recipient":"npc_a","escrow":{"id":"qa_escrow","owner_id":"player"},"moves":[{"lot":lot_id,"quantity":1}]}
	check(M._movement(lots,escrows,reserve) and lots[lot_id]["holdings"]=={"escrow:qa_escrow":1},"structural escrow reserve moves unit without mint")
	var settle:Dictionary=reserve.duplicate(true);settle["kind"]="material_settle";settle["actor_id"]="npc_a"
	check(M._movement(lots,escrows,settle) and escrows.is_empty() and lots[lot_id]["holdings"]=={"actor:npc_a":1},"structural terminal escrow conserves unit")
	check(not M._movement(lots.duplicate(true),escrows.duplicate(true),settle),"structural duplicate terminal settle refused")
	var consume:Dictionary={"kind":"material_consume","actor_id":"npc_a","recipient":"","escrow":{},"moves":[{"lot":lot_id,"quantity":1}]}
	check(M._movement(lots,escrows,consume) and lots[lot_id]["consumed"]==1 and lots[lot_id]["holdings"].is_empty(),"structural consume preserves issued=held+consumed")
func _initialize()->void:
	_market_dialogue()
	_material()
	print("POST_BETA_ECONOMY_DIALOGUE ",checks-failures,"/",checks," checks; failures=",failures)
	quit(failures)
