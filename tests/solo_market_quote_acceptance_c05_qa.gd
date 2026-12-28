extends "res://tests/post_beta_provenance_pointer_qa.gd"
## One focused actual solo market journey. Inherit the existing viewport
## pointer/real scheduler helpers, not its multi-resolution dialogue suite.
## Run only in fresh isolated user data after source integration.
const A=preload("res://scripts/auction.gd")
const E=preload("res://scripts/economy.gd")
const WorldAI=preload("res://scripts/world.gd")
var seller_id:String=""
var rival_id:String=""
var lot_id:String=""
var item_id:String=""
var item_source:String=""

func _money(id:String)->int:return int(game.get_actor(id).get("gold",-1))
func _quote()->Dictionary:return A.lot_terms(game,game.player,lot_id)
func _snapshot()->Dictionary:
	return {"player":game.player.duplicate(true),"seller":game.get_actor(seller_id).duplicate(true),"rival":game.get_actor(rival_id).duplicate(true),"auction":game.auction_state.duplicate(true),"jobs":game.activity_data.duplicate(true),"rng":game.rng.state,"time":game.time_min}
func _player_job(kind:String,amount:int=-1)->Dictionary:
	var id:String=S.busy_job(game,"player")
	var job:Dictionary=S.job(game,id)
	var args:Dictionary=job.get("context",{}).get("args",{})
	if not check(job.get("kind")==kind and args.get("listing_id")==lot_id and (amount<0 or int(args.get("amount",-1))==amount),"exact actual player reservation "+kind):return {}
	return job
func _prepare_actor(actor:Dictionary)->void:
	# Explicit isolated QA financial/presence fixture: actual Game actor,
	# not a fabricated market counterparty. Every subsequent move is real.
	actor["online"]=true;actor["gold"]=10000;actor["energy"]=100.0;actor["energy_time"]=game.time_min
	actor["session_end"]=game.time_min+120.0;actor["break_until"]=0.0;actor["next_action"]=game.time_min+60.0
	check(S.transition_presence(game,str(actor["id"]),true).get("ok",false),"actual fixture actor presence")
func _button_action(caption:String,kind:String,amount:int=-1)->Dictionary:
	ui._render_center();await frames(3)
	if not await press(find_button(ui.center,caption),caption):return {}
	return _player_job(kind,amount)
func _mythic_ai_check(mode:String)->bool:
	# Explicit isolated QA endgame wallet fixture; use a real seeded resident
	# of this financial mode and the production NPC action/timing adapters.
	# No simulated donation, newly granted crystals or RNG scripting.
	var actor:Dictionary={}
	for candidate in game.npcs:
		var id:String=str(candidate["id"])
		if candidate.get("mode")==mode and id not in [seller_id,rival_id] and not S.is_busy(game,id):
			actor=candidate;break
	if not check(not actor.is_empty(),"actual seeded "+mode+" resident available"):return false
	_prepare_actor(actor)
	var id:String=str(actor["id"])
	actor["level"]=75;actor["gold"]=0;actor["spend_style"]="Без доната" if mode=="f2p" else "Планирующий"
	actor["identity"]["frugality"]=0.90;actor["identity"]["ambition"]=0.90;actor["profile"]["persistence"]=0.90
	actor["season"]["focus"]="Коллекция"
	actor["last_free_chest"]=E.day_index(game.calendar_minutes());actor["free_chests_used"]=int(E.vip_benefits(int(actor["vip"]))["free_chests"])
	for pack_id in WorldAI.PACK_IDS:actor["keys"][pack_id]=0
	var price:int=int(E.pack_info("mythic")["price"])
	var before:Array=[actor["budget"],actor["donated"],actor["vip"],actor["inventory"].size()]
	actor["crystals"]=price-1
	if not check(WorldAI._prefers_mythic_savings(actor) and not WorldAI._try_pack(game,actor) and not S.is_busy(game,id) and int(actor["crystals"])==price-1,"patient "+mode+" saves below full mythic price"):return false
	actor["crystals"]=price
	# Allow ordinary probabilistic decisions without overriding the saved RNG.
	# The real policy is not required to purchase on its first decision.
	for attempt in range(24):
		if WorldAI._try_pack(game,actor):break
	var job:Dictionary=S.job(game,S.busy_job(game,id))
	var args:Dictionary=job.get("context",{}).get("args",{})
	if not check(job.get("kind")=="pack_buy" and args.get("pack_id")=="mythic" and args.get("count")==1 and int(actor["crystals"])==0 and int(actor["keys"]["mythic"])==0,"actual "+mode+" timed mythic buy reserves exactly one existing wallet cost"):return false
	if not _advance(int(job["end_ms"])):return false
	actor=game.get_actor(id)
	return check(actor.get("mode")==mode and int(actor["keys"]["mythic"])==1 and int(actor["crystals"])==0 and [actor["budget"],actor["donated"],actor["vip"],actor["inventory"].size()]==before,"actual "+mode+" settlement grants only purchased key, no rubles, VIP or fabricated item")

func _finish()->void:
	game.save_enabled=false
	print("SOLO_MARKET_QUOTE ",checks-failures,"/",checks," checks, pointer dispatches=",clicks," failures=",failures)
	quit(failures)
func _run()->void:
	label="solo market"
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	game.save_path="user://solo_market_quote_c05_%d.save"%OS.get_process_id()
	if not check(game.player.is_empty() and game.create_character("QA рынок",0,"warrior","Рынок QA","f2p",928137).get("ok",false) and game.npcs.size()==1000,"fresh actual world"):quit(1);return
	game.set_speed(0);game.player["gold"]=10000
	var seller:Dictionary=game.npcs[0];var rival:Dictionary=game.npcs[1]
	seller_id=str(seller["id"]);rival_id=str(rival["id"])
	_prepare_actor(seller);_prepare_actor(rival)
	if not _settle(game.activity_start_economy(seller,"buy_gear",{"slot":"ring"})): _finish();return
	var item:Dictionary=seller["inventory"].back();item_id=str(item["id"]);item_source=str(item["source"])
	var start_gold:int=_money("player");var seller_gold:int=_money(seller_id);var rival_gold:int=_money(rival_id)
	var fees_before:int=int(A.ensure_state(game)["fees_collected"])
	if not _settle(game.activity_start_economy(seller,"auction_list",{"item_id":item_id,"start_price":1000,"buy_now":5000,"duration":180})): _finish();return
	for lot in A.catalog(game):
		if lot.get("item",{}).get("id")==item_id:lot_id=str(lot["id"]);break
	if not check(not lot_id.is_empty() and E.find_item(seller,item_id).is_empty() and _money(seller_id)==seller_gold-20,"same real escrow item and listing fee20"): _finish();return
	var before:Dictionary=_snapshot();var q:Dictionary=_quote()
	check(q.get("can_bid",false) and q.get("bid_min")==1000 and q.get("bid_max")==4999 and q.get("bid_credit")==0 and q.get("buy_debit")==5000 and _snapshot()==before,"read-only exact initial market terms")
	game.save_enabled=true
	if not check(game.save_game(),"fresh committed lot fixture"): _finish();return
	root.size=Vector2i(1920,1080);ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(5);ui._close_modal()
	if not await _search({"nick":seller["nick"]}):_finish();return
	var first:Dictionary=await _button_action("Ставка · 1 000","auction_bid",1000)
	if first.is_empty():_finish();return
	check(_money("player")==start_gold-1000 and not _quote().get("can_bid",false) and not _quote().get("can_buy",false),"prepaid first bid and reserved lot unavailable")
	if not _advance(int(first["end_ms"])):_finish();return
	q=_quote();check(q.get("bid_credit")==1000 and q.get("bid_min")==1050 and q.get("buy_debit")==4000,"own escrow credit, minimum next bid, exact buy top-up")
	var raised:Dictionary=await _button_action("Повысить · 50","auction_bid",1050)
	if raised.is_empty():_finish();return
	check(_money("player")==start_gold-1050,"own raise prepays only +50, not total 1050")
	if not _advance(int(raised["end_ms"])):_finish();return
	var stale:Dictionary=_quote();check(stale.get("bid_credit")==1050,"raised escrow now1050")
	if not _settle(game.activity_start_economy(game.get_actor(rival_id),"auction_bid",{"listing_id":lot_id,"amount":1103})):_finish();return
	q=_quote();check(_money("player")==start_gold and _money(rival_id)==rival_gold-1103 and q.get("bid_credit")==0 and q.get("bid_min")==1159,"actual NPC outbid returns1050 once, new minimum and full price")
	before=_snapshot();ui.auction_ui._commit_lot("auction_buy",lot_id,stale)
	check(_snapshot()==before and not S.is_busy(game,"player"),"materially stale displayed buy credit cannot reserve a changed debit")
	var rebound:Dictionary=await _button_action("Ставка · 1 159","auction_bid",1159)
	if rebound.is_empty():_finish();return
	if not _advance(int(rebound["end_ms"])):_finish();return
	q=_quote();check(_money(rival_id)==rival_gold and _money("player")==start_gold-1159 and q.get("buy_debit")==3841,"previous rival refund exact; own new escrow reduces buy cost")
	var bought:Dictionary=await _button_action("Выкупить: 5 000 зол. · доплата 3 841","auction_buy")
	if bought.is_empty():_finish();return
	var end:int=int(bought["end_ms"])
	check(_money("player")==start_gold-5000 and E.find_item(game.player,item_id).is_empty() and not _quote().get("can_buy",false),"prepaid only actual top-up, no early asset")
	before=_snapshot()
	if not check(game.save_game() and game.load_game(false) and _snapshot()==before,"actual pending v4 buy save/reload exact actors, ledger, scheduler and RNG"):_finish();return
	if not _advance(end):_finish();return
	var owned:Dictionary=E.find_item(game.player,item_id)
	check(not owned.is_empty() and owned.get("owner_id")=="player" and owned.get("source")==item_source and E.find_item(game.get_actor(seller_id),item_id).is_empty() and E.find_item(game.get_actor(rival_id),item_id).is_empty() and _quote().is_empty(),"one physical item and provenance transferred, no remaining lot")
	var history:Array=A.history(game,"player").filter(func(row):return row.get("id")==lot_id)
	check(history.size()==1 and history[0].get("price")==5000 and history[0].get("fee")==250 and history[0].get("listing_fee")==20 and history[0].get("buyer_id")=="player" and history[0].get("seller_id")==seller_id,"one genuine terminal sale exact price and two fees")
	check(_money("player")==start_gold-5000 and _money(rival_id)==rival_gold and _money(seller_id)==seller_gold-20+4750 and int(game.auction_state["fees_collected"])==fees_before+270,"exact buyer debit, two refunds, seller net and fee conservation")
	var observed:Dictionary=game.market_observation(item_id)
	check(observed.get("ok",false) and observed.get("custody",{}).get("custody",{}).get("custodian")=="player","authoritative current item custody observer")
	before=_snapshot();var upgrade:Dictionary=E.upgrade_preview(owned)
	check(not upgrade.is_empty() and upgrade.get("cost")==E.upgrade_cost(owned) and upgrade.get("chance")==E.upgrade_chance(owned) and upgrade.get("gear_score_gain",0)>0 and _snapshot()==before,"next-rank preview reads actual cost/chance/stats with no mutation or RNG draw")
	check(_advance(end) and _snapshot()==before,"duplicate due cannot debit or transfer again")
	check(game.save_game() and game.load_game(false) and _snapshot()==before,"final actual committed market state reload exact")
	# Keep the verified original market journey unchanged; this narrow
	# final pair uses the same isolated world and scheduler, no new suite.
	game.save_enabled=false
	if not _mythic_ai_check("f2p"):_finish();return
	if not _mythic_ai_check("small"):_finish();return
	_finish()
