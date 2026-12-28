extends "res://tests/post_beta_provenance_pointer_qa.gd"
## One focused actual solo market journey. Inherit the existing viewport
## pointer/real scheduler helpers, not its multi-resolution dialogue suite.
## Run only in fresh isolated user data after source integration.
const A=preload("res://scripts/auction.gd")
const E=preload("res://scripts/economy.gd")
const WorldAI=preload("res://scripts/world.gd")
const G=preload("res://scripts/guilds.gd")
const Relations=preload("res://scripts/world_relations.gd")
const MarketFacts=preload("res://scripts/market_provenance.gd")
class LegacyCache extends RefCounted:
	var auction_state:Dictionary={}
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

func _weapon_sale(affinity:String,price:int)->String:
	# Two distinct real items and canonical transactions in this same isolated
	# world, not a manufactured price history. Common rarity avoids special
	# affix differences in the exact affinity-only comparison.
	var seller:Dictionary=game.get_actor(seller_id)
	var item:Dictionary=E.generate_item(1,[0,100,0,0,0,0],game.rng,"QA exact weapon comparator","weapon",affinity)
	if not check(E.assign_reward_item(seller,item).get("ok",false),"actual fixture owns "+affinity):return ""
	var id:String=str(item["id"]);var lot:String=""
	if not _settle(game.activity_start_economy(seller,"auction_list",{"item_id":id,"start_price":price,"buy_now":price,"duration":180})):return ""
	for row in A.catalog(game):
		if row.get("item",{}).get("id")==id:lot=str(row["id"]);break
	if not check(not lot.is_empty() and A.catalog_terms(game,game.player).get(lot)==A.lot_terms(game,game.player,lot),"canonical batch matches single live quote "+affinity):return ""
	if not _settle(game.activity_start_economy(game.player,"auction_buy",{"listing_id":lot})):return ""
	if not check(E.find_item(game.player,id).get("owner_id")=="player" and E.find_item(seller,id).is_empty(),"real settled exclusive weapon custody "+affinity):return ""
	return id

func _market_affinity_check()->bool:
	var bow_id:String=_weapon_sale("archer",400)
	if bow_id.is_empty():return false
	var sword_id:String=_weapon_sale("berserker",800)
	if sword_id.is_empty():return false
	var bow:Dictionary=E.find_item(game.player,bow_id)
	var sword:Dictionary=E.find_item(game.player,sword_id)
	var bm:Dictionary=game.market_observation(bow_id)
	var sm:Dictionary=game.market_observation(sword_id)
	var bp:Dictionary=A.market_insights(game,bow)
	var sp:Dictionary=A.market_insights(game,sword)
	if not check(A._market_base_key(bow)==A._market_base_key(sword) and A._market_key(bow)!=A._market_key(sword) and bm.get("comparison_kind")=="weapon_archer" and sm.get("comparison_kind")=="weapon_berserker" and bm.get("sale_count")==1 and sm.get("sale_count")==1 and bm.get("sold",[])[0].get("price")==400 and sm.get("sold",[])[0].get("price")==800 and bp.get("count")==1 and sp.get("count")==1 and bp.get("median")==400 and sp.get("median")==800,"two actual affinity-separated raw sales and cached estimates"):return false
	# Detached representation of the same actually completed sales before v3.
	# Omit only affinity metadata that old history never recorded; do not
	# mint an item, change price, overwrite game state or infer old affinity.
	var legacy:=LegacyCache.new()
	legacy.auction_state=game.auction_state.duplicate(true)
	var old_cache:Dictionary=legacy.auction_state["market_samples"]
	var mixed:Array=[]
	for key in old_cache.keys():
		if str(key).begins_with("weapon:"):
			mixed.append_array(old_cache[key]);old_cache.erase(key)
	old_cache[A._market_base_key(bow)]=mixed
	for row in legacy.auction_state["history"]:
		if row.get("slot")=="weapon":row.erase("affinity")
	legacy.auction_state["market_version"]=2
	var old_history:Array=legacy.auction_state["history"].duplicate(true)
	var seen:Dictionary=legacy.auction_state["market_seen_items"].duplicate(true)
	var ring_key:String=A._market_key(E.find_item(game.player,item_id))
	var old_ring:Array=old_cache.get(ring_key,[]).duplicate(true)
	var migrated:Dictionary=A.ensure_state(legacy)
	var actors:Dictionary={"player":game.player}
	for npc in game.npcs:actors[str(npc["id"])]=npc
	var observed:Dictionary=MarketFacts.observe(actors,game.guilds,migrated,bow,game.time_min)
	return check(migrated.get("market_version")==3 and migrated["history"]==old_history and migrated["market_seen_items"]==seen and migrated["market_samples"].get(ring_key,[])==old_ring and not migrated["market_samples"].has(A._market_base_key(bow)) and observed.get("ok",false) and observed.get("sale_count")==0 and observed.get("unknown_affinity_sales")==2,"detached legacy cache preserves real history and armor sample; unknown weapon sales are not falsely compared")

func _set_surplus_check()->bool:
	var actor:Dictionary=game.get_actor(seller_id)
	actor["level"]=75
	var strong:Dictionary=E.generate_item(75,[0,0,100,0,0,0],game.rng,"QA stronger set","helmet","","vanguard",1.0)
	var weak:Dictionary=E.generate_item(1,[0,0,100,0,0,0],game.rng,"QA redundant set","helmet","","vanguard",1.0)
	if not check(strong.get("set_id")=="vanguard" and weak.get("set_id")=="vanguard" and weak.get("special_affix",{}).is_empty() and strong.get("special_affix",{}).is_empty() and E.assign_reward_item(actor,strong).get("ok",false) and E.assign_reward_item(actor,weak).get("ok",false),"actual controlled legal set pieces assigned"):return false
	if not _settle(game.activity_start_economy(actor,"equip",{"item_id":str(strong["id"])})):return false
	var choices:Dictionary=E.npc_set_choices(actor)
	var snapshot:Dictionary=actor.duplicate(true)
	if not check(E.item_score(strong,str(actor["class_id"]))>E.item_score(weak,str(actor["class_id"])) and choices.get("vanguard:helmet",{}).get("id")==strong["id"] and E.npc_loot_intent(actor,weak,choices)=="market" and E.npc_protected_loot(weak) and actor==snapshot,"dominated protected set duplicate can enter real market, no automatic vendor, item or stat mutation"):return false
	var price:int=A.estimate_price(weak,game)
	return check(A.listing_terms(game,actor,str(weak["id"]),price,price,180).get("allowed",false),"actual surplus has a lawful affordable listing quote")

func _guild_loot_case(guild:Dictionary,member:Dictionary,chief_best:bool)->bool:
	var aid:String=str(member["id"])
	var item:Dictionary=E.generate_item(1,[0,0,0,0,0,100],game.rng,"QA recorded contribution fixture","ring")
	# Explicit historic contribution setup, not a claimed raid victory.
	# The ownership, timed allocation, receipt and grievance change are real.
	item["guild_source"]=str(guild["id"]);item["guild_loot_policy"]="need_contribution"
	item["guild_contributors"]={"player":{"damage":1000 if chief_best else 1,"turns":1},aid:{"damage":1 if chief_best else 1000,"turns":1}}
	var owner:Dictionary=G._bank_owner(guild)
	if not check(E.assign_reward_item(owner,item).get("ok",false),"actual controlled guild-bank item custody"):return false
	guild["bank"]=owner["inventory"];guild["item_seq"]=owner["item_seq"];guild["reward_receipts"]=owner["reward_receipts"]
	var id:String=str(item["id"]);var rows:Array=G.loot_candidates(game,str(guild["id"]),id)
	if not check(rows.size()==2 and rows[0]["available"] and rows[1]["available"] and rows[0]["actor_id"]==("player" if chief_best else aid) and float(rows[0]["score"])-float(rows[1]["score"])>=0.18 and float(rows[0 if not chief_best else 1]["need"])>=0.08,"explicit genuine best-candidate score before allocation"):return false
	var prior:float=Relations.loot_grievance(member,game.player)
	var ticket:Dictionary=game.guild_allocate_loot(id,"player")
	if not check(ticket.get("ok",false) and ticket.get("pending",false),"real timed guild self-allocation"):return false
	var pending:Array=G.loot_candidates(game,str(guild["id"]),id,str(ticket["job_id"]))
	var chief_pending:Array=pending.filter(func(row):return row["actor_id"]=="player")
	if not check(chief_pending.size()==1 and not chief_pending[0]["available"],"timed but uncommitted allocation cannot ignore own lock"):return false
	if not _advance(int(S.job(game,str(ticket["job_id"]))["end_ms"])):return false
	var actual:float=Relations.loot_grievance(member,game.player)
	return check(E.find_item(game.player,id).get("owner_id")=="player" and G._find_bank_item(guild,id).is_empty() and (is_equal_approx(actual,prior) if chief_best else actual>prior),"actual self allocation yields "+("no false grievance" if chief_best else "genuine unfair grievance")+" and one physical transfer")

func _guild_loot_check()->bool:
	if not check(G.guild_of(game,game.player).is_empty(),"fresh player can found controlled guild"):return false
	if not _settle(game.guild_create("QA экономика трофеев",true)):return false
	var guild:Dictionary=G.guild_of(game,game.player)
	var member:Dictionary={}
	for candidate in game.npcs:
		if G.guild_of(game,candidate).is_empty() and not S.is_busy(game,str(candidate["id"])) and str(candidate["id"]) not in [seller_id,rival_id]:
			member=candidate;break
	if not check(not guild.is_empty() and not member.is_empty(),"real guild and eligible independent NPC member"):return false
	_prepare_actor(member)
	if not _settle(G.apply(game,member,str(guild["id"]))):return false
	if not check(G.guild_of(game,member)==guild,"actual open-guild member joined"):return false
	return _guild_loot_case(guild,member,true) and _guild_loot_case(guild,member,false)

func _fair_npc_economy_check()->bool:
	# Controlled wallet/bag fixture on one actual seeded resident; all
	# subsequent choices, fees, custody, upgrades and receipts are canonical.
	var actor:Dictionary={}
	for candidate in game.npcs:
		if candidate.get("mode")=="f2p" and candidate.get("class_id")=="warrior" and candidate.get("archetype")!="Коллекционер" and int(candidate.get("level",0))==1 and candidate.get("inventory",[]).is_empty() and not S.is_busy(game,str(candidate["id"])) and str(candidate["id"]) not in [seller_id,rival_id]:
			actor=candidate;break
	if not check(not actor.is_empty(),"real independent F2P warrior for financial decision fairness"):return false
	_prepare_actor(actor)
	var aid:String=str(actor["id"])
	actor["profile"]["builds"]=1.0;actor["season"]["focus"]="Экономика"
	var snapshot:Dictionary=actor.duplicate(true)
	var policy:Dictionary=WorldAI.combat_choice_profile(actor)
	# Detached counterfactual, not a second resident or simulated payment.
	var rich:Dictionary=actor.duplicate(true)
	rich["mode"]="whale";rich["budget_mode"]="whale";rich["budget"]=300000
	rich["donated"]=E.VIP_THRESHOLDS[10];rich["vip"]=10;rich["spend_style"]="Конкурентный";rich["archetype"]="Кит";rich["profile"]["donation"]=1.0
	if not check(actor==snapshot and policy==WorldAI.combat_choice_profile(rich) and float(policy["gear_ready"])==0.0 and float(policy["test_chance"])==0.0 and E.vip_benefits(10)["gold_bonus"]>E.vip_benefits(0)["gold_bonus"],"same real starter build and traits get equal choice policy despite detached financial label; actual VIP benefits retained"):return false
	var bold:Dictionary=actor.duplicate(true);var cautious:Dictionary=actor.duplicate(true)
	bold["profile"]["aggression"]=1.0;bold["identity"]["ambition"]=1.0;bold["profile"]["risk"]=1.0
	cautious["profile"]["aggression"]=0.1;cautious["identity"]["ambition"]=0.1;cautious["profile"]["risk"]=0.1
	var bp:Dictionary=WorldAI.combat_choice_profile(bold);var cp:Dictionary=WorldAI.combat_choice_profile(cautious)
	if not check(float(bp["arena_gap"])<float(cp["arena_gap"]) and float(bp["arena_bonus"])>float(cp["arena_bonus"]) and float(bp["target_ratio"])>float(cp["target_ratio"]),"actual personality and risk still distinguish voluntary arena decisions"):return false
	var costly:Dictionary=E.generate_item(100,[0,0,0,0,0,100],game.rng,"QA held valuable surplus","weapon","archer")
	var cheap:Dictionary=E.generate_item(1,[0,100,0,0,0,0],game.rng,"QA held affordable surplus","weapon","archer")
	if not check(E.assign_reward_item(actor,costly).get("ok",false) and E.assign_reward_item(actor,cheap).get("ok",false) and E.npc_loot_intent(actor,costly)=="market" and not E.can_equip_item(actor,cheap),"two genuine physical unequal-value surplus candidates"):return false
	actor["gold"]=10
	var pricey:int=A.estimate_price(costly,game);var modest:int=A.estimate_price(cheap,game)
	var fee_total:int=int(A.ensure_state(game)["fees_collected"])
	if not check(pricey>modest and A.listing_fee(maxi(1,roundi(float(pricey)*0.65*0.72)))>10 and A.listing_fee(maxi(1,roundi(float(modest)*0.95)))<=10,"expensive candidate unaffordable at even minimum judge quote; ordinary candidate affordable at maximum"):return false
	# Production seller subdecision samples both distinct bag assets here;
	# no RNG replacement, quote override, fake buyer or immediate transfer.
	if not check(A._list_sampled_surplus(game,actor,float(actor["profile"]["risk"]),E.npc_set_choices(actor)),"actual NPC selects a viable alternative rather than skipping sale"):return false
	var listed:Dictionary=S.job(game,S.busy_job(game,aid))
	var args:Dictionary=listed.get("context",{}).get("args",{})
	var fee:int=A.listing_fee(int(args.get("start_price",0)))
	if not check(listed.get("kind")=="auction_list" and args.get("item_id")==cheap["id"] and fee>0 and fee<=10 and int(actor["gold"])==10-fee and not E.find_item(actor,str(costly["id"])).is_empty(),"real cheaper listing reservation prepays its unchanged actual fee; trophy retained"):return false
	if not _advance(int(listed["end_ms"])):return false
	var escrow:Array=game.auction_state["listings"].filter(func(row):return row.get("seller_id")==aid and row.get("item",{}).get("id")==cheap["id"])
	if not check(escrow.size()==1 and int(escrow[0]["listing_fee"])==fee and int(game.auction_state["fees_collected"])==fee_total+fee and E.find_item(actor,str(cheap["id"])).is_empty() and E.find_item(actor,str(costly["id"])).get("owner_id")==aid,"one actual affordable auction escrow, no subsidy or lost trophy"):return false
	# A bag entirely full of protected incompatible items cannot be
	# equipped or sold by ordinary cleanup. Existing safe upgrade still fits.
	actor["gold"]=10000
	for i in 25:
		var retained:Dictionary=E.generate_item(5,[0,0,100,0,0,0],game.rng,"QA protected held set","weapon","archer","archer",1.0)
		if not E.assign_reward_item(actor,retained).get("ok",false):return check(false,"actual protected fixture custody")
	if not check(actor["inventory"].size()==26 and actor["inventory"].all(func(it):return E.npc_protected_loot(it) and not E.can_equip_item(actor,it)),"actual full protected-only bag with no legal cleanup or equip"):return false
	var bag: Array=actor["inventory"].duplicate(true)
	var gold:int=int(actor["gold"])
	for attempt in 64:
		if WorldAI._try_maintenance(game,actor):break
	var enhancement:Dictionary=S.job(game,S.busy_job(game,aid))
	var worn_id:String=str(enhancement.get("context",{}).get("args",{}).get("item_id",""))
	var worn:Dictionary=E.find_item(actor,worn_id)
	var cost:int=E.upgrade_cost(worn)
	if not check(enhancement.get("kind")=="upgrade" and not worn.is_empty() and int(worn["upgrade"])==0 and E.upgrade_chance(worn)==1.0 and cost>0 and int(actor["gold"])==gold-cost and actor["inventory"]==bag,"protected-only bag no longer blocks real safe worn enhancement; unchanged actual cost"):return false
	if not _advance(int(enhancement["end_ms"])):return false
	var receipts:Array=game.activity_data.get("receipts",[]).filter(func(row):return row.get("id")==enhancement["id"] and row.get("kind")=="upgrade")
	return check(receipts.size()==1 and actor["inventory"]==bag and E.find_item(actor,worn_id).get("upgrade")==1 and int(actor["gold"])==gold-cost and float(WorldAI.combat_choice_profile(actor)["gear_ready"])>0.0,"actual safe enhancement and receipt retain every protected item; real worn upgrade affects choice")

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
	if not _market_affinity_check():_finish();return
	if not _set_surplus_check():_finish();return
	if not _guild_loot_check():_finish();return
	if not _fair_npc_economy_check():_finish();return
	_finish()
