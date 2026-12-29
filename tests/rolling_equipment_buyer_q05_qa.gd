extends "res://tests/frontier_market_bag_logic_q01_qa.gd"
## Actual buyer inspection of physically escrowed NPC lots: known ineligible
## item properties, legal exact replacement projection, and a real purchase.

func _property_matches(lot:String,item:Dictionary)->bool:
	var panel:Control=tagged(ui.center,"market_item_properties",lot) as Control
	if panel==null:return false
	var exact:bool=contains_text(panel,"Суммарные свойства предмета · ГС "+ui._fmt(E.gear_item_score(item))) and contains_text(panel,"Продажа в лавку: %s зол. (не цена аукциона)"%ui._fmt(item.sell_price))
	for key in E.STAT_KEYS:
		if not item.get("stats",{}).has(key):continue
		var value:Label=tagged(panel,"market_property_stat",key) as Label
		exact=exact and value!=null and value.text==ui._stat_value(key,item.stats[key])
	if not str(item.get("set_id","" )).is_empty():exact=exact and contains_text(panel,"Комплект: "+str(item.get("set_name",item.set_id)))
	if not item.get("special_affix",{}).is_empty():exact=exact and contains_text(panel,"Особый аффикс (учтён): "+str(item.special_affix.name))
	return exact
func _show_lot(lot:String)->bool:
	var card:Control=tagged(ui.center,"commerce_auction_lot",lot) as Control
	if not check(card!=null,"actual lot card still exists"):return false
	ui.center_scroll.ensure_control_visible(card);await frames(3)
	return check(ui.center_scroll.get_global_rect().grow(1).encloses(card.get_global_rect()),"inspection and prices fit together in native viewport")
func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--size=1600x900":resolution=Vector2i(1600,900)
		if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
	label="%dx%d buyer inspection"%[resolution.x,resolution.y]
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	var xdg:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and OS.get_user_data_dir().begins_with(xdg+"/") and game.player.is_empty() and not FileAccess.file_exists(game.save_path),"fresh isolated user data root"):_end();return
	if not out.is_empty() and not check(DisplayServer.get_name()!="headless" and out.is_absolute_path() and DirAccess.make_dir_recursive_absolute(out)==OK,"native captures only"):_end();return
	game.save_path="user://rolling_q05_buyer_%d.save"%OS.get_process_id()
	if not check(game.create_character("Покупатель",0,"warrior","QA Buyer","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual new seeded solo game"):_end();return
	game.set_speed(0);game.player.gold=5000
	var npc:Dictionary=game.npcs[0];npc.online=true;npc.gold=10000;npc.energy=100.0;npc.energy_time=game.time_min;npc.session_end=game.time_min+120.0;npc.break_until=0.0;npc.next_action=game.time_min+60.0
	if not check(S.transition_presence(game,str(npc.id),true).get("ok",false),"actual NPC seller available"):_end();return
	var good:Dictionary=_add_fixture(npc,"ring",2)
	var future:Dictionary=E.generate_item(20,[0,0,0,0,0,100],game.rng,"QA controlled owned set fixture","ring","warrior",str(E.SET_IDS.front()),1.0)
	var bow:Dictionary=E.generate_item(1,[0,0,0,100,0,0],game.rng,"QA controlled owned bow fixture","weapon","archer")
	if not check(not good.is_empty() and E.assign_reward_item(npc,future).get("ok",false) and E.assign_reward_item(npc,bow).get("ok",false),"actual three controlled physically owned items"):_end();return
	var good_lot:String=_lot(npc,good,400);var future_lot:String=_lot(npc,future,700);var bow_lot:String=_lot(npc,bow,500)
	if not check(not good_lot.is_empty() and not future_lot.is_empty() and not bow_lot.is_empty() and E.find_item(npc,future.id).is_empty() and E.find_item(npc,bow.id).is_empty(),"actual three real NPC escrows"):_end();return
	game.save_enabled=true
	if not check(game.save_game(),"actual isolated initial commit"):_end();return
	root.borderless=true;root.size=resolution;root.position=Vector2i.ZERO
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(5);ui._close_modal()
	if not await _search({"nick":npc.nick}):_end();return
	var initial:Dictionary=_journal()
	for pair in [[good_lot,good],[future_lot,future],[bow_lot,bow]]:
		var summary:Label=tagged(ui.center,"market_item_summary",pair[0]) as Label
		if not check(summary!=null and summary.text.contains(ui.SLOT_NAMES[pair[1].slot]) and summary.text.contains("ГС "+ui._fmt(E.gear_item_score(pair[1]))),"actual unexpanded slot and absolute GS "+str(pair[0])):_end();return
	if not await press(tagged(ui.center,"market_item_properties_lot",future_lot) as Button,"inspect exact higher-level lot"):_end();return
	var future_card:Control=tagged(ui.center,"commerce_auction_lot",future_lot) as Control
	var quote:Dictionary=A.lot_terms(game,game.player,future_lot)
	if not check(_property_matches(future_lot,future) and contains_text(future_card,"требуется ур. 20, у героя 1") and tagged(future_card,"market_comparison_lot",future_lot)==null and quote.can_buy and not find_button(future_card,"Выкупить: 700 зол.").disabled and _journal()==initial,"future item properties exact, no fictional power estimate, real buy still available"):_end();return
	if not await _show_lot(future_lot):_end();return
	await _raw("01-future-lot-exact-properties")
	if not await press(tagged(ui.center,"market_item_properties_lot",bow_lot) as Button,"inspect actual incompatible bow"):_end();return
	var bow_card:Control=tagged(ui.center,"commerce_auction_lot",bow_lot) as Control
	if not check(_property_matches(bow_lot,bow) and contains_text(bow_card,"Специализация: Лук") and contains_text(bow_card,"Лук предназначен для лучника") and tagged(bow_card,"market_comparison_lot",bow_lot)==null and tagged(ui.center,"market_item_properties",future_lot)==null and _journal()==initial,"off-class bow has exact stats and truthful denial; no stale physical selection"):_end();return
	if not await press(tagged(ui.center,"market_item_properties_lot",good_lot) as Button,"inspect eligible actual ring") or not await press(tagged(ui.center,"market_compare_lot",good_lot) as Button,"compare with actually worn ring"):_end();return
	var projection:Dictionary=Compare.replacement(game.player,good)
	var good_card:Control=tagged(ui.center,"commerce_auction_lot",good_lot) as Control
	var compare:Control=tagged(good_card,"market_comparison_lot",good_lot) as Control
	if not check(_property_matches(good_lot,good) and compare!=null and contains_text(compare,"ГС %+d"%projection.gs_delta) and contains_text(compare,"Мощь %+d"%projection.power_delta) and contains_text(good_card,"Надето: "+str(game.player.equipment.ring.name)) and contains_text(good_card,"Подходит по классу и уровню") and tagged(ui.center,"market_item_properties",bow_lot)==null and _journal()==initial,"absolute item and exact legal replacement projection coexist; no mutation"):_end();return
	if not await _show_lot(good_lot):_end();return
	await _raw("02-legal-item-compare-with-price")
	# Live rebuild retains the exact disclosure by physical lot ID.
	if not await press(find_button(ui.center,"Обновить"),"refresh actual market with property disclosure") or not check(_property_matches(good_lot,good) and tagged(ui.center,"market_comparison_stats",good_lot)!=null and _journal()==initial,"exact disclosure and comparison survive refresh"):_end();return
	good_card=tagged(ui.center,"commerce_auction_lot",good_lot) as Control
	var gold:int=game.player.gold;var worn:Dictionary=game.player.equipment.duplicate(true)
	if not await press(find_button(good_card,"Выкупить: 400 зол."),"buy exact inspected lot at actual price"):_end();return
	var buy:Dictionary=_job("auction_buy")
	if buy.is_empty() or not check(buy.context.args.listing_id==good_lot and int(game.player.gold)==gold-400 and game.player.equipment==worn,"exact reserved price and lot, no premature wear") or not _advance(int(buy.end_ms)):_end();return
	if not check(E.find_item(game.player,good.id).get("owner_id")=="player" and game.player.equipment==worn and _receipt(buy.id,"auction_buy"),"actual purchased custody and unchanged worn equipment"):_end();return
	await frames(3)
	if not await press(find_button(ui.center,"Обновить"),"refresh after real buy") or not check(tagged(ui.center,"market_item_properties",good_lot)==null and tagged(ui.center,"commerce_auction_lot",good_lot)==null and tagged(ui.center,"commerce_auction_lot",future_lot)!=null,"sold selection cannot disclose or buy a replacement lot"):_end();return
	var snapshot:Dictionary=_journal()
	check(game.save_game() and game.load_game(false) and _journal()==snapshot and _receipt(buy.id,"auction_buy"),"exact durable reload and receipt")
	_end()
