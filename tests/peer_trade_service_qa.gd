extends SceneTree
## Focused isolated service contract. Real Economy acquisitions and physical
## transfer; deliberately malformed custody only in labelled negative cases.
## The durable callback uses a real isolated atomic file, NOT Game v5 save
## integration. That host adapter/native two-client gate remains separate.
const Trade=preload("res://scripts/peer_trade.gd")
const Economy=preload("res://scripts/economy.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const A_ID="player"
const B_ID="peer_11111111111111111111111111111111"
const C_ID="peer_22222222222222222222222222222222"
const NPC_ID="npc_fixture"
const DIR="user://peer_trade_qa"
const SAVE=DIR+"/atomic.save"
const TMP=DIR+"/atomic.tmp"
var checks:int=0
var failures:int=0
var attempts:int=0
var committed_writes:int=0
var denied_in_commit:bool=false
var ledger:Dictionary={}
var ctx:Dictionary={}
var trade:Variant
var a:Dictionary={}
var b:Dictionary={}
var c:Dictionary={}
var npc:Dictionary={}

func _initialize()->void:_run.call_deferred()

func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1;printerr("PEER_TRADE_FAIL ",label)

func rng(seed:int)->RandomNumberGenerator:
	var r:=RandomNumberGenerator.new();r.seed=seed;return r

func make_actor(id:String,seed:int)->Dictionary:
	return Economy.init_player({"id":id,"nick":"QA","class_id":"warrior","level":20,"avatar":0},"f2p",rng(seed))

func grant_gold(actor:Dictionary,amount:int)->void:
	Economy.grant_rewards(actor,amount,0,{},rng(73091))

func reward(actor:Dictionary,seed:int,slot:String="weapon")->Dictionary:
	var item:Dictionary=Economy.generate_item(20,[0,100,0,0,0,0],rng(seed),"QA detached genuine reward",slot,"warrior")
	var result:Dictionary=Economy.assign_reward_item(actor,item,"peer_trade_qa:%d"%seed)
	check(result.get("ok",false),"actual generated reward ownership registered")
	return result.get("item",{})

func resolve(id:String)->Dictionary:
	for actor in ctx.actors:
		if actor.id==id:return actor
	return {}

func live()->Dictionary:return ctx

func snapshot()->Dictionary:
	return {"actors":ctx.actors.duplicate(true),"ledger":ledger.duplicate(true),"world_ms":ctx.world_ms}

func state_hash()->String:return Worker.digest(snapshot())

func read_snapshot(path:String)->Dictionary:
	var f:=FileAccess.open(path,FileAccess.READ)
	if f==null:return {}
	var result:Variant=f.get_var(false);f.close()
	return result if result is Dictionary else {}

func persist()->bool:
	attempts+=1
	# A staged internal receipt is not yet a publicly confirmed receipt.
	var staged:Dictionary=ledger.receipts.back()
	denied_in_commit=not trade.receipt_view(A_ID,staged.id).get("ok",false)
	var data:Dictionary=snapshot()
	var file:=FileAccess.open(TMP,FileAccess.WRITE)
	if file==null:return false # genuine filesystem failure before commit
	file.store_var(data,false);file.flush();file.close()
	var wanted:String=Worker.digest(data)
	if wanted.is_empty() or Worker.digest(read_snapshot(TMP))!=wanted:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP));return false
	var err:int=DirAccess.rename_absolute(ProjectSettings.globalize_path(TMP),ProjectSettings.globalize_path(SAVE))
	if err!=OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP));return false
	# Never return false after a verified durable rename. If the readback
	# assertion fails, stop the test rather than claim a rollback of disk.
	if Worker.digest(read_snapshot(SAVE))!=wanted:
		printerr("PEER_TRADE_FATAL ambiguous disk verification after rename");quit(2);return true
	committed_writes+=1
	return true

func open_pair()->Dictionary:
	var out:Dictionary=trade.open_offer(A_ID,B_ID)
	check(out.get("ok",false),"actual two registered online canonical actors open proposal")
	return out.get("offer",{})

func edit(offer:Dictionary,who:String,items:Variant,gold:Variant)->Dictionary:
	var out:Dictionary=trade.set_offer(who,offer.offer_id,offer.revision,items,gold)
	check(out.get("ok",false),"valid own side edit")
	return out.get("offer",{})

func accept(offer:Dictionary,who:String)->Dictionary:
	return trade.consent(who,offer.offer_id,offer.revision,offer.digest)

func current(offer:Dictionary,who:String=A_ID)->Dictionary:
	return trade.view_offer(who,offer.offer_id).get("offer",{})

func cancel_pair(offer:Dictionary)->void:
	check(trade.cancel(A_ID,offer.offer_id,offer.revision).get("cancelled",false),"authorized current cancel")

func exactly_owned(owner:Dictionary,item:Dictionary)->bool:
	var count:int=0
	for candidate in owner.inventory:
		if candidate.id==item.id:
			if not is_same(candidate,item):return false
			count+=1
	return count==1 and item.owner_id==owner.id

func immutable_item(item:Dictionary,prior:Dictionary,new_owner:String)->bool:
	var expected:Dictionary=prior.duplicate(true);expected["owner_id"]=new_owner
	return Worker.digest(expected)==Worker.digest(item)

func _run()->void:
	# Must use a separate XDG sandbox. Refuse existing proof files: no user
	# save overwritten and no previous fixture reused.
	var game:Node=root.get_node_or_null("Game")
	if is_instance_valid(game):game.set_process(false);game.save_enabled=false
	var absolute:String=ProjectSettings.globalize_path(DIR)
	if DirAccess.dir_exists_absolute(absolute) or FileAccess.file_exists(SAVE):
		printerr("PEER_TRADE_FATAL fresh isolated QA directory required");quit(2);return
	if DirAccess.make_dir_recursive_absolute(absolute)!=OK:
		printerr("PEER_TRADE_FATAL cannot create isolated proof directory");quit(2);return
	a=make_actor(A_ID,41001);b=make_actor(B_ID,41002);c=make_actor(C_ID,41003);npc=make_actor(NPC_ID,41004)
	grant_gold(a,15000);grant_gold(b,15000)
	var gift:Dictionary=reward(a,41011)
	var first:Dictionary=reward(a,41012,"helmet")
	var second:Dictionary=reward(b,41013,"boots")
	var rollback_item:Dictionary=reward(a,41014,"chest")
	var stale_item:Dictionary=reward(a,41015,"weapon")
	var escrow_item:Dictionary=reward(a,41016,"ring")
	# Actual paid acquisitions using the same fixed RNG seed intentionally
	# exercise legitimate distinct persisted serials with identical raw RNG
	# origin. Not a fake duplicate item or live seed search.
	var buy1:Dictionary=Economy.buy_gear(a,"weapon",rng(41101))
	var buy2:Dictionary=Economy.buy_gear(a,"weapon",rng(41101))
	check(buy1.get("ok",false) and buy2.get("ok",false),"two actual paid shop acquisitions")
	if gift.is_empty() or first.is_empty() or second.is_empty() or rollback_item.is_empty() or stale_item.is_empty() or escrow_item.is_empty() or not buy1.get("ok",false) or not buy2.get("ok",false):
		quit(2);return
	var same_raw_one:Dictionary=buy1.item;var same_raw_two:Dictionary=buy2.item
	check(same_raw_one.id!=same_raw_two.id and same_raw_one.origin_owner==same_raw_two.origin_owner and same_raw_one.origin_raw_id==same_raw_two.origin_raw_id,"actual separate serials may share raw origin")
	ledger=Trade.fresh_state()
	ctx={"actors":[a,b,c,npc],"guilds":[],"auction":{"listings":[]},"registered":[A_ID,B_ID,C_ID],"sessions":{A_ID:"host-generation-one",B_ID:"guest-generation-one",C_ID:"observer-generation-one"},"busy":{},"can_mutate":true,"now_ms":1000,"world_ms":60000}
	trade=Trade.new()
	check(trade.bind(ledger,"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa",live,resolve,persist),"bind actual authoritative fixture references")
	check(Trade.valid_state(ledger,ctx.registered,ctx.world_ms),"fresh typed trade-specific ledger valid")
	var spoof=Trade.new()
	var detached_lookup:Callable=func(id:String):return resolve(id).duplicate(true)
	check(spoof.bind(Trade.fresh_state(),"cccccccccccccccccccccccccccccccc",live,detached_lookup,persist) and not spoof.open_offer(A_ID,B_ID).get("ok",false),"detached actor dictionaries cannot impersonate canonical refs")
	var escrow:Dictionary={"id":"auction_escrow:qa_actual_adapter","inventory":[]}
	check(Economy.transfer_owned_item(a,escrow,escrow_item.id).get("ok",false),"actual physical move into detached auction escrow adapter")
	ctx.auction.listings.append({"id":"qa_actual_adapter","status":"active","item":escrow_item})
	var escrow_offer:Dictionary=open_pair()
	check(not trade.set_offer(A_ID,escrow_offer.offer_id,escrow_offer.revision,[escrow_item.id],0).get("ok",false),"actual escrow-owned physical item unavailable in former actor bag")
	cancel_pair(escrow_offer)
	check(Economy.transfer_owned_item(escrow,a,escrow_item.id).get("ok",false),"actual adapter returns same physical item")
	ctx.auction.listings.clear()
	var initial:String=state_hash()
	check(not trade.open_offer(A_ID,NPC_ID).get("ok",false),"NPC is not registered human")
	check(not trade.open_offer(A_ID,A_ID).get("ok",false),"self trade rejected")
	check(not trade.open_offer(A_ID,{"id":B_ID}).get("ok",false),"client actor object payload rejected")
	var b_gear:Dictionary=b.equipment;b["equipment"]=a.equipment
	check(not trade.open_offer(A_ID,B_ID).get("ok",false),"shared physical equipment dictionary alias rejected")
	b["equipment"]=b_gear
	check(state_hash()==initial and attempts==0,"invalid open no canonical mutation/write")
	var offer:Dictionary=open_pair()
	if offer.is_empty():quit(2);return
	check(not trade.view_offer(C_ID,offer.offer_id).get("ok",false),"unrelated authenticated actor cannot inspect private offer")
	check(not trade.open_offer(C_ID,B_ID).get("ok",false),"one open pair per actual actor")
	check(not trade.set_offer(C_ID,offer.offer_id,offer.revision,[gift.id],0).get("ok",false),"unrelated actor cannot edit")
	check(not trade.set_offer(B_ID,offer.offer_id,offer.revision,[gift.id],0).get("ok",false),"cannot offer other actor's actual property")
	check(not trade.set_offer(A_ID,offer.offer_id,offer.revision,[gift.id,gift.id],0).get("ok",false),"duplicate selected ID rejected")
	check(not trade.set_offer(A_ID,offer.offer_id,offer.revision,[gift.id],1.0).get("ok",false),"noninteger gold rejected")
	check(not trade.set_offer(A_ID,offer.offer_id,offer.revision,[gift.id],-1).get("ok",false),"negative gold rejected")
	check(not trade.set_offer(A_ID,offer.offer_id,offer.revision,[gift.id],a.gold+1).get("ok",false),"insufficient gold rejected")
	var equipped:Dictionary=a.equipment.weapon
	check(not trade.set_offer(A_ID,offer.offer_id,offer.revision,[equipped.id],0).get("ok",false),"equipped actual item rejected")
	check(state_hash()==initial and attempts==0,"typed negatives preserve canonical actors and ledger")
	# Same selected ID copied to each impossible physical location. These
	# are explicit tamper fixtures, NOT real auction/guild transactions.
	for status in ["active","blocked","unknown"]:
		ctx.auction.listings.append({"id":"qa_corrupt_"+status,"status":status,"item":gift.duplicate(true)})
		check(not trade.set_offer(A_ID,offer.offer_id,offer.revision,[gift.id],0).get("ok",false),"copied "+status+" escrow custody fails closed")
		ctx.auction.listings.clear()
	ctx.guilds.append({"id":"qa_corrupt_bank","bank":[gift.duplicate(true)]})
	check(not trade.set_offer(A_ID,offer.offer_id,offer.revision,[gift.id],0).get("ok",false),"copied guild bank custody fails closed")
	ctx.guilds.clear()
	npc.inventory.append(gift.duplicate(true))
	check(not trade.set_offer(A_ID,offer.offer_id,offer.revision,[gift.id],0).get("ok",false),"copied NPC custody fails closed")
	npc.inventory.pop_back()
	check(state_hash()==initial and attempts==0,"negative fixture cleanup exact, no transfer/write")
	# Explicit protective metadata in synthetic negative, restored exactly.
	gift["tradeable"]=false
	check(not trade.set_offer(A_ID,offer.offer_id,offer.revision,[gift.id],0).get("ok",false),"explicit nontradeable property rejected")
	gift.erase("tradeable")
	check(state_hash()==initial,"tradeability negative restored")
	offer=edit(offer,A_ID,[gift.id],0)
	var stale_rev:int=offer.revision;var stale_digest:String=offer.digest
	var first_accept:Dictionary=accept(offer,A_ID)
	check(first_accept.get("ok",false) and not first_accept.get("committed",false) and first_accept.offer.accepted_a and not first_accept.offer.accepted_b,"first consent never transfers")
	check(state_hash()==initial and attempts==0,"first consent no write/physical move")
	offer=edit(offer,B_ID,[],10)
	check(not offer.accepted_a and not offer.accepted_b and offer.revision>stale_rev,"changed other side invalidates both consents")
	check(not trade.consent(A_ID,offer.offer_id,stale_rev,stale_digest).get("ok",false),"stale exact revision/digest rejected")
	offer=edit(offer,B_ID,[],0)
	check(not trade.consent(C_ID,offer.offer_id,offer.revision,offer.digest).get("ok",false),"third actor cannot consent")
	var old_gift:Dictionary=gift.duplicate(true);var gold_a:int=a.gold;var gold_b:int=b.gold
	var seq_a:int=a.item_seq;var seq_b:int=b.item_seq;var a_bag:Array=a.inventory;var b_bag:Array=b.inventory
	check(accept(offer,A_ID).get("ok",false),"current exact first gift consent")
	var gifted:Dictionary=accept(offer,B_ID)
	check(gifted.get("committed",false) and committed_writes==1 and attempts==1 and denied_in_commit,"zero-gold gift one actual durable write, no precommit publication")
	check(exactly_owned(b,gift) and Economy.find_item(a,gift.id).is_empty() and immutable_item(gift,old_gift,B_ID),"same actual gift object moves once, origin and properties preserved")
	check(is_same(a.inventory,a_bag) and is_same(b.inventory,b_bag) and a.gold==gold_a and b.gold==gold_b and a.item_seq==seq_a and b.item_seq==seq_b,"gift no wallet change/mint/actor bag replacement")
	check(Trade.valid_state(ledger,ctx.registered,ctx.world_ms) and Worker.digest(read_snapshot(SAVE))==state_hash(),"exact persisted physical gift+typed receipt")
	if not gifted.get("committed",false):quit(1);return
	var gift_receipt:Dictionary=gifted.receipt
	check(not gift_receipt.has("gold_before_a") and not gift_receipt.has("gold_before_b") and gift_receipt.own_gold_before==gold_b,"public receipt only own wallet, no counterparty balance")
	check(not trade.receipt_view(C_ID,gift_receipt.id).get("ok",false),"unrelated actor cannot read durable receipt")
	var after_gift:String=state_hash()
	var repeat:Dictionary=accept(offer,A_ID)
	check(repeat.get("already_committed",false) and repeat.receipt.id==gift_receipt.id and state_hash()==after_gift and attempts==1,"same offer replay returns same retained receipt only")
	# Legal same raw RNG origin, distinct serials: transfer one actual
	# item while retaining the other actual identity; paid bilateral exchange.
	offer=open_pair();offer=edit(offer,A_ID,[first.id,same_raw_one.id],23);offer=edit(offer,B_ID,[second.id],71)
	var before_a:int=a.gold;var before_b:int=b.gold;var old_first:Dictionary=first.duplicate(true);var old_second:Dictionary=second.duplicate(true)
	check(offer.can_accept,"both sides and headroom current")
	check(accept(offer,B_ID).get("ok",false),"first paid bilateral consent")
	var paid:Dictionary=accept(offer,A_ID)
	check(paid.get("committed",false) and committed_writes==2 and attempts==2,"actual paid bilateral physical swap once")
	check(exactly_owned(b,first) and exactly_owned(a,second) and exactly_owned(b,same_raw_one) and exactly_owned(a,same_raw_two),"exact two-way custody, distinct actual serials stay distinct")
	check(immutable_item(first,old_first,B_ID) and immutable_item(second,old_second,A_ID),"paid swap preserves item stats/upgrades/origin")
	check(a.gold==before_a-23+71 and b.gold==before_b-71+23 and a.gold+b.gold==before_a+before_b,"exact gold conservation no fee or mint")
	check(ledger.receipts.size()==2 and ledger.next_seq==3 and Worker.digest(read_snapshot(SAVE))==state_hash(),"paid swap exact second durable receipt")
	# Actual recipient wallet cap and gold-only scope; no clipped credit,
	# no gold-only remittance. C's lawful fixture reward is not a trade.
	grant_gold(c,Economy.MAX_BALANCE)
	check(c.gold==Economy.MAX_BALANCE,"actual wallet cap reached via Economy credit")
	var cap_open:Dictionary=trade.open_offer(A_ID,C_ID)
	check(cap_open.get("ok",false),"actual registered counterparty at cap opens proposal")
	var cap_offer:Dictionary=edit(cap_open.offer,A_ID,[escrow_item.id],1)
	check(not cap_offer.assets_current and not cap_offer.can_accept and not accept(cap_offer,A_ID).get("ok",false),"recipient cap overflow rejected, never clips or burns gold")
	cap_offer=current(cap_offer);cancel_pair(cap_offer)
	offer=open_pair();offer=edit(offer,A_ID,[],1);offer=edit(offer,B_ID,[],1)
	check(not offer.can_accept and not accept(offer,A_ID).get("ok",false),"gold-only transfer outside item trade scope")
	offer=current(offer);cancel_pair(offer)
	check(attempts==2 and committed_writes==2,"no invalid-cap or gold-only write")
	# A real equip removes offered bag custody; pinned stale view cannot
	# retain accepted badges or execute after the underlying item changes.
	offer=open_pair();offer=edit(offer,A_ID,[stale_item.id],0)
	check(accept(offer,A_ID).get("ok",false),"first consent before actual stale item action")
	check(Economy.equip(a,stale_item.id).get("ok",false),"actual offered item equipped by owner")
	var old_offer:Dictionary=offer
	offer=current(offer)
	check(not offer.is_empty() and not offer.assets_current and not offer.can_accept and not offer.accepted_a and not offer.accepted_b,"stale visible terms cannot remain accepted")
	check(not accept(old_offer,B_ID).get("ok",false) and attempts==2,"old consent cannot transfer equipped item")
	check(Economy.unequip(a,"weapon").get("ok",false),"actual owner unequips again")
	cancel_pair(offer)
	# Actor lock / save-fault / session generation authority. No fake
	# scheduler job: the host context mirrors actual integration contract.
	offer=open_pair();offer=edit(offer,A_ID,[rollback_item.id],0)
	ctx.busy[B_ID]=true
	check(not accept(offer,A_ID).get("ok",false),"busy counterparty cannot consent")
	ctx.busy.clear();offer=current(offer)
	b["activity_economy_hold"]={}
	check(not accept(offer,A_ID).get("ok",false),"existing actor hold marker blocks direct trade")
	b.erase("activity_economy_hold");offer=current(offer)
	ctx.can_mutate=false
	check(not accept(offer,A_ID).get("ok",false),"pending save/offline gate blocks new trade")
	ctx.can_mutate=true;offer=current(offer)
	check(accept(offer,A_ID).get("ok",false),"first consent after actual eligibility restored")
	ctx.sessions[B_ID]="guest-generation-two"
	check(not accept(offer,B_ID).get("ok",false) and trade.view_offer(A_ID,offer.offer_id).get("ok",false)==false,"new authenticated connection generation invalidates stale offer")
	check(trade.receipt_view(B_ID,gift_receipt.id).get("ok",false),"same registered actor reconnect reads own committed receipt")
	check(attempts==2 and committed_writes==2,"stale/busy/reconnect no write")
	offer=open_pair();offer=edit(offer,A_ID,[rollback_item.id],0)
	ctx.now_ms+=Trade.TTL_MS+1
	check(not accept(offer,A_ID).get("ok",false),"expired transient offer cannot execute")
	offer=open_pair();offer=edit(offer,A_ID,[rollback_item.id],0)
	trade.invalidate_actor(B_ID)
	check(not accept(offer,A_ID).get("ok",false),"host disconnect/revoke hook cancels transient offer")
	# Genuine filesystem fault at exact temp path BEFORE rename. Restore
	# same original actor and item/bag references, ledger, disk and consent.
	offer=open_pair();offer=edit(offer,A_ID,[rollback_item.id],50);offer=edit(offer,B_ID,[],20)
	var before_fault:String=state_hash();var disk_before:String=FileAccess.get_sha256(SAVE)
	var before_item:Dictionary=rollback_item.duplicate(true);var ledger_before:String=Worker.digest(ledger)
	var real_a:Dictionary=a;var real_b:Dictionary=b;var original_a_bag:Array=a.inventory;var original_b_bag:Array=b.inventory
	check(DirAccess.make_dir_absolute(ProjectSettings.globalize_path(TMP))==OK,"actual temp path blocked by isolated directory")
	check(accept(offer,B_ID).get("ok",false),"first fault-case consent no write")
	var failed:Dictionary=accept(offer,A_ID)
	check(not failed.get("ok",false) and failed.get("error")=="save_failed" and attempts==3 and committed_writes==2 and denied_in_commit,"actual writer failure returns no confirmed receipt")
	check(state_hash()==before_fault and Worker.digest(ledger)==ledger_before and FileAccess.get_sha256(SAVE)==disk_before,"exact actors+gold+ledger and prior disk unchanged after failure")
	check(is_same(a,real_a) and is_same(b,real_b) and is_same(a.inventory,original_a_bag) and is_same(b.inventory,original_b_bag) and exactly_owned(a,rollback_item) and Worker.digest(rollback_item)==Worker.digest(before_item),"rollback restores original actor/bag/physical item references")
	check(DirAccess.remove_absolute(ProjectSettings.globalize_path(TMP))==OK,"remove own isolated temp-path fault")
	offer=current(offer)
	check(not offer.accepted_a and not offer.accepted_b,"failed writer invalidates both consents")
	check(accept(offer,A_ID).get("ok",false),"explicit current retry first consent")
	var retry:Dictionary=accept(offer,B_ID)
	check(retry.get("committed",false) and attempts==4 and committed_writes==3 and ledger.next_seq==4,"same trade new revision genuine retry exactly once")
	check(exactly_owned(b,rollback_item) and immutable_item(rollback_item,before_item,B_ID) and Worker.digest(read_snapshot(SAVE))==state_hash(),"actual committed retry physical item and receipt durable")
	if not retry.get("committed",false):quit(1);return
	# Loaded structural/identity/time validation; same actor after new
	# host session can inspect/replay receipt but never transfer twice.
	var saved:Dictionary=read_snapshot(SAVE)
	check(Trade.valid_state(saved.ledger,ctx.registered,ctx.world_ms),"actual saved typed receipt ledger loads")
	var tampered:Dictionary=saved.ledger.duplicate(true);tampered.receipts.back().gold_after_a+=1
	check(not Trade.valid_state(tampered,ctx.registered,ctx.world_ms),"forged receipt amount rejected")
	tampered=saved.ledger.duplicate(true);tampered.next_seq+=1
	check(not Trade.valid_state(tampered,ctx.registered,ctx.world_ms),"forged sequence/high-water rejected")
	check(not Trade.valid_state(saved.ledger,[A_ID,C_ID],ctx.world_ms) and not Trade.valid_state(saved.ledger,ctx.registered,ctx.world_ms-1),"unregistered historical actor or future receipt rejected")
	ctx.actors=saved.actors;ledger=saved.ledger
	var resumed=Trade.new()
	check(resumed.bind(ledger,"bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",live,resolve,persist),"new session actual saved detached ledger")
	trade=resumed
	var resumed_hash:String=state_hash()
	var replay:Dictionary=accept(offer,A_ID)
	check(replay.get("already_committed",false) and replay.receipt.id==retry.receipt.id and attempts==4 and state_hash()==resumed_hash,"restart same receipt no second move/write")
	# No source-level full Game/peer claim: this proof is a real isolated
	# callback, not the later host v5 coordinator/native two-client test.
	print("PEER_TRADE_QA ", "PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures," actual_write_attempts=",attempts," actual_commits=",committed_writes," receipts=",ledger.receipts.size()," full_host_adapter=false"," save_sha=",FileAccess.get_sha256(SAVE))
	quit(0 if failures==0 else 1)
