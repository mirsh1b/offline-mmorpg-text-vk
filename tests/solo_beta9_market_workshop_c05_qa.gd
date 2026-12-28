extends "res://tests/post_beta_provenance_pointer_qa.gd"
## One actual Main journey with a fresh isolated F2P save. Headless UI pointer
## checks do not claim native Windows rendering. Controlled owned fixtures are
## not claimed natural progression. All market/equip/vendor settlements are real.
const E=preload("res://scripts/economy.gd")
const C=preload("res://scripts/combat.gd")
const A=preload("res://scripts/auction.gd")
const Compare=preload("res://scripts/equipment_comparison.gd")

func tagged(node:Node,key:String,value:Variant)->Node:
	if node.has_meta(key) and node.get_meta(key)==value:return node
	for child in node.get_children():
		var hit:Node=tagged(child,key,value)
		if hit!=null:return hit
	return null
func _add_fixture(owner:Dictionary,slot:String,rarity:int,level:int=1)->Dictionary:
	var weights:Array=[0,0,0,0,0,0];weights[rarity]=100
	var item:Dictionary=E.generate_item(level,weights,game.rng,"QA controlled owned fixture",slot,"warrior")
	if not E.assign_reward_item(owner,item).get("ok",false):return {}
	return item
func _lot(owner:Dictionary,item:Dictionary,price:int)->String:
	if not _settle(game.activity_start_economy(owner,"auction_list",{"item_id":item["id"],"start_price":price,"buy_now":price,"duration":180})):return ""
	for lot in A.catalog(game):
		if lot.get("item",{}).get("id")==item["id"]:return str(lot["id"])
	return ""
func _job(kind:String)->Dictionary:
	var job:Dictionary=S.job(game,S.busy_job(game,"player"))
	if not check(job.get("kind")==kind,"actual canonical player job "+kind):return {}
	return job
func _receipt(id:String,kind:String)->bool:
	return game.activity_data.get("receipts",[]).filter(func(r):return r.get("id")==id and r.get("kind")==kind).size()==1
func _confirm_dialog(dialog:ConfirmationDialog)->bool:
	# Route mouse input through Main's root viewport to the visible embedded
	# confirmation window, using its reported bounds. Never emit signals.
	if not check(is_instance_valid(dialog) and dialog.visible,"actual visible confirmation window"):return false
	var b:Button=dialog.get_ok_button();var p:Vector2=b.get_global_rect().get_center()+Vector2(dialog.position)
	print("BETA9_MARKET_DIALOG bounds=",dialog.position," ",dialog.size," button=",b.get_global_rect())
	var confirmed:=[0];dialog.confirmed.connect(func():confirmed[0]+=1,CONNECT_ONE_SHOT)
	var move:=InputEventMouseMotion.new();move.position=p;move.global_position=p;root.push_input(move,true)
	await frames(1)
	for down in [true,false]:
		var event:=InputEventMouseButton.new();event.button_index=MOUSE_BUTTON_LEFT;event.pressed=down;event.position=p;event.global_position=p;root.push_input(event,true)
		await frames(1)
	await frames(2)
	if confirmed[0]==1:clicks+=1
	print("BETA9_MARKET_DIALOG confirmed=",confirmed[0]," pos=",p)
	return check(confirmed[0]==1,"exactly one real confirmation pointer dispatch")
func _journal()->Dictionary:
	return {"player":game.player.duplicate(true),"auction":game.auction_state.duplicate(true),"scheduler":game.activity_data.duplicate(true),"rng":game.rng.state,"time":game.time_min}
func _finish()->void:
	game.save_enabled=false
	print("BETA9_MARKET_WORKSHOP ",checks-failures,"/",checks," checks, pointer dispatches=",clicks," failures=",failures," renderer=",DisplayServer.get_name())
	quit(failures)
func _run()->void:
	label="Beta9 market/workshop"
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	game.save_path="user://solo_beta9_market_workshop_%d.save"%OS.get_process_id()
	if not check(game.player.is_empty() and game.create_character("QA герой",0,"warrior","QA frontier","f2p",928137).get("ok",false) and game.npcs.size()==1000,"fresh real F2P world"):quit(1);return
	game.set_speed(0);game.player["gold"]=10000
	var seller:Dictionary=game.npcs[0];seller["online"]=true;seller["gold"]=10000;seller["energy"]=100.0;seller["energy_time"]=game.time_min;seller["session_end"]=game.time_min+120.0;seller["break_until"]=0.0;seller["next_action"]=game.time_min+60.0
	if not check(S.transition_presence(game,str(seller["id"]),true).get("ok",false),"actual existing seller available"): _finish();return
	var item:Dictionary=_add_fixture(seller,"ring",2)
	var forbidden:Dictionary=_add_fixture(seller,"ring",2,2)
	if not check(not item.is_empty() and not forbidden.is_empty(),"explicit controlled owned seller items"): _finish();return
	var item_id:String=item["id"];var lot:String=_lot(seller,item,400);var denied_lot:String=_lot(seller,forbidden,500)
	if not check(not lot.is_empty() and not denied_lot.is_empty() and E.find_item(seller,item_id).is_empty(),"real physical lot escrow"): _finish();return
	game.save_enabled=true
	if not check(game.save_game(),"fresh isolated initial save"): _finish();return
	root.size=Vector2i(1920,1080);ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(5);ui._close_modal()
	if not await _search({"nick":seller["nick"]}):_finish();return
	var original:Dictionary=game.player.duplicate(true);var before_rng:int=game.rng.state
	var hypothetical:Dictionary=original.duplicate(true);hypothetical["equipment"]["ring"]=item.duplicate(true)
	var gs_before:int=E.gear_score(original);var gs_after:int=E.gear_score(hypothetical);var power_before:int=C.power(original);var power_after:int=C.power(hypothetical)
	var row:Node=tagged(ui.center,"market_comparison_lot",lot)
	if not check(row!=null and contains_text(row,"ГС %+d"%(gs_after-gs_before)) and contains_text(row,"Мощь %+d"%(power_after-power_before)) and tagged(ui.center,"market_comparison_lot",denied_lot)==null and contains_text(ui.center,"Недостаточный уровень героя"),"real eligible lot Δ exact independently evaluated, ineligible lot shows no projection"): _finish();return
	if not await press(tagged(ui.center,"market_compare_lot",lot) as Button,"expand actual lot comparison"): _finish();return
	var details:Node=tagged(ui.center,"market_comparison_stats",lot)
	var expected_stats:Dictionary=C.stats(hypothetical);var old_stats:Dictionary=C.stats(original);var stats_exact:bool=details is Label
	for key in E.STAT_KEYS:
		var change:float=float(expected_stats[key])-float(old_stats[key])
		if is_zero_approx(change):continue
		var text:String=ui._stat_value(key,change)
		if change>0 and not text.begins_with("+"):text="+"+text
		stats_exact=stats_exact and details.text.contains(ui._stat_name(key)+" "+text)
	if not check(stats_exact and game.player==original and game.rng.state==before_rng and not S.is_busy(game,"player"),"real expanded combat deltas with no mutation/RNG/lock"): _finish();return
	var gold:int=game.player["gold"]
	if not await press(find_button(ui.center,"Выкупить: 400 зол."),"actual quote buy-now"): _finish();return
	var buy:Dictionary=_job("auction_buy")
	if buy.is_empty() or not check(buy["context"]["args"]["listing_id"]==lot and int(game.player["gold"])==gold-400 and E.gear_score(game.player)==gs_before and C.power(game.player)==power_before,"actual debit no premature equip") or not _advance(int(buy["end_ms"])): _finish();return
	if not check(E.find_item(game.player,item_id).get("owner_id")=="player" and E.gear_score(game.player)==gs_before and C.power(game.player)==power_before and _receipt(buy["id"],"auction_buy"),"real receipt purchase owns but does not equip"): _finish();return
	if not await press(ui.nav_buttons.get("inventory"),"navigate actual bag"): _finish();return
	if not await press(tagged(ui.center,"inventory_item_id",item_id) as Button,"select exact purchased item"): _finish();return
	if not await press(find_button(ui.center,"Надеть"),"actual equip exact item"): _finish();return
	var equip:Dictionary=_job("equip")
	if equip.is_empty() or not _advance(int(equip["end_ms"])): _finish();return
	if not check(E.gear_score(game.player)==gs_after and C.power(game.player)==power_after and C.stats(game.player)==expected_stats and _receipt(equip["id"],"equip"),"actual equipped GS/power/stats match market preview exactly"): _finish();return
	# Controlled late reward arriving between dialog and approval. The previous
	# equipped common ring is also physically in the bag now.
	var extra:Dictionary=_add_fixture(game.player,"gloves",0)
	var worn:Dictionary=game.player["equipment"].duplicate(true)
	if not check(not extra.is_empty(),"controlled pre-dialog physical bag item"): _finish();return
	ui.inventory_filter=0;ui._render_center();await frames(3)
	var quote:Dictionary=E.rarity_sale_quote(game.player,0);var quoted_ids:Array=quote["item_ids"]
	if not check(quoted_ids.size()>=2 and not quoted_ids.has(item_id),"actual quote of bag-only items"): _finish();return
	if not await press(find_button(ui.center,"Продать редкость"),"actual bulk sale review"): _finish();return
	var d:ConfirmationDialog=tagged(ui,"bulk_sale_confirmation",true) as ConfirmationDialog
	if not check(d!=null and d.size.x>=565 and d.dialog_text.contains("Продать %d"%quoted_ids.size()) and d.dialog_text.contains(ui._fmt(quote["gold"])),"actual reviewed subset count and quote"): _finish();return
	var late:Dictionary=_add_fixture(game.player,"boots",0);var late_id:String=late.get("id","")
	if not check(not late_id.is_empty() and not quoted_ids.has(late_id),"controlled late same-rarity owned reward"): _finish();return
	gold=game.player["gold"]
	if not await _confirm_dialog(d):_finish();return
	var sale:Dictionary=_job("sell_rarity")
	if sale.is_empty():_finish();return
	var actual_ids:Array=sale["context"]["args"]["item_ids"].duplicate();actual_ids.sort();quoted_ids.sort()
	if not check(actual_ids==quoted_ids and int(sale["context"]["incoming"]["gold"])==quote["gold"] and int(game.player["gold"])==gold and not E.find_item(game.player,late_id).is_empty(),"canonical review subset exact, no early payout, late item unreserved") or not _advance(int(sale["end_ms"])): _finish();return
	var absent:bool=true
	for id in quoted_ids:absent=absent and E.find_item(game.player,id).is_empty()
	if not check(absent and game.player["equipment"]==worn and E.find_item(game.player,late_id).get("owner_id")=="player" and int(game.player["gold"])==gold+int(quote["gold"]) and _receipt(sale["id"],"sell_rarity"),"real settlement preserves late and worn items, correct payout one receipt"): _finish();return
	ui._render_center();await frames(3)
	if not await press(find_button(ui.center,"Продать редкость"),"review remaining late item"): _finish();return
	d=tagged(ui,"bulk_sale_confirmation",true) as ConfirmationDialog
	if not check(d!=null,"second real confirmation"): _finish();return
	# Explicit stale-value QA tamper, not a feature or claimed world outcome.
	E.find_item(game.player,late_id)["sell_price"]=int(late["sell_price"])+1
	var unchanged:Dictionary=_journal()
	if not await _confirm_dialog(d):_finish();return
	if not check(_journal()==unchanged and not S.is_busy(game,"player"),"stale reviewed price rejects without reservation/debit/item mutation"): _finish();return
	if not check(game.player.get("donated",0)==0 and game.player.get("vip",0)==0 and game.player.get("budget",0)==0,"pure F2P fixture no RUB spend"): _finish();return
	if not check(game.save_game() and game.load_game(false) and _journal()==unchanged and _receipt(buy["id"],"auction_buy") and _receipt(equip["id"],"equip") and _receipt(sale["id"],"sell_rarity"),"durable exact reload with one receipt per real transaction"): _finish();return
	_finish()
