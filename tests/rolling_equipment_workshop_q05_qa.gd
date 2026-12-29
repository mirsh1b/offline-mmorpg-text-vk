extends "res://tests/frontier_market_bag_logic_q01_qa.gd"
## Focused actual Main inventory search, new slot/eligibility/sort selectors,
## immutable presentation, exact equip and sale receipts, contextual reward reset.

func _opt(key:String)->OptionButton:return tagged(ui.center,"inventory_option",key) as OptionButton
func _bag_ids(node:Node)->Array:
	var ids:Array=[]
	if node.has_meta("inventory_item_id"):ids.append(str(node.get_meta("inventory_item_id")))
	for child in node.get_children():ids.append_array(_bag_ids(child))
	return ids
func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--size=1600x900":resolution=Vector2i(1600,900)
		if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
	label="%dx%d"%[resolution.x,resolution.y]
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	var xdg:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and OS.get_user_data_dir().begins_with(xdg+"/") and game.player.is_empty() and not FileAccess.file_exists(game.save_path),"fresh isolated user data root"):_end();return
	if not out.is_empty() and not check(DisplayServer.get_name()!="headless" and out.is_absolute_path() and DirAccess.make_dir_recursive_absolute(out)==OK,"native captures only"):_end();return
	game.save_path="user://rolling_q05_workshop_%d.save"%OS.get_process_id()
	if not check(game.create_character("Дозорный",0,"warrior","QA Workshop","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual new seeded solo game"):_end();return
	game.set_speed(0);game.player.gold=10000
	var ring:Dictionary=_add_fixture(game.player,"ring",3)
	var other_ring:Dictionary=_add_fixture(game.player,"ring",1)
	var future_ring:Dictionary=_add_fixture(game.player,"ring",5,70)
	var gloves:Dictionary=_add_fixture(game.player,"gloves",3)
	var worn:Dictionary=game.player.equipment.duplicate(true)
	if not check(not ring.is_empty() and not other_ring.is_empty() and not future_ring.is_empty() and not gloves.is_empty(),"actual controlled reward items assigned through canonical custody"):_end();return
	game.save_enabled=true
	if not check(game.save_game(),"actual isolated initial commit"):_end();return
	root.borderless=true;root.size=resolution;root.position=Vector2i.ZERO
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(5);ui._close_modal()
	if not await press(ui.nav_buttons.get("inventory"),"enter actual bag"):_end();return
	var initial:Dictionary=_journal()
	if not check(_bag_ids(ui.center).has(ring.id) and _bag_ids(ui.center).has(future_ring.id) and _bag_ids(ui.center).has(gloves.id),"default view includes distinct slots and future item"):_end();return
	await _raw("01-bag-default")
	if not await _enter(find_input(ui.center,"Поиск предметов"),"не применённый запрос"):_end();return
	if not await _option(_opt("slot"),ui.SLOT_KEYS.find("ring")+1):_end();return
	if not check(_bag_ids(ui.center).has(ring.id) and _bag_ids(ui.center).has(future_ring.id) and not _bag_ids(ui.center).has(gloves.id) and ui.inventory_query.is_empty() and find_input(ui.center,"Поиск предметов").text=="не применённый запрос","actual slot filter excludes other items, preserves unsubmitted search"):_end();return
	if not await _option(_opt("availability"),1):_end();return
	if not check(_bag_ids(ui.center).has(ring.id) and _bag_ids(ui.center).has(other_ring.id) and not _bag_ids(ui.center).has(future_ring.id),"can-equip filter uses canonical hero requirements"):_end();return
	if not await _option(_opt("sort"),1):_end();return
	var ids:Array=_bag_ids(ui.center)
	var exact:bool=true
	for i in range(1,ids.size()):
		var a:int=E.gear_item_score(E.find_item(game.player,ids[i-1]));var b:int=E.gear_item_score(E.find_item(game.player,ids[i]))
		exact=exact and a>=b
	if not check(exact and find_input(ui.center,"Поиск предметов").text=="не применённый запрос" and _journal()==initial,"exact GS order and draft; sort/filters mutate no game state"):_end();return
	await _raw("02-ring-gs-available")
	if not await _option(_opt("availability"),2):_end();return
	if not check(_bag_ids(ui.center)==[future_ring.id] and find_button(ui.center,"Надеть нельзя").disabled,"future-level ring visible only in unmet requirements and cannot be equipped"):_end();return
	if not await _option(_opt("slot"),ui.SLOT_KEYS.find("gloves")+1):_end();return
	if not check(_bag_ids(ui.center).is_empty() and ui.selected_item.is_empty() and contains_text(ui.center,"Нет предметов по выбранным фильтрам"),"empty filtered result clears stale selection and offers real recovery"):_end();return
	if not await press(find_button(ui.center,"Сбросить фильтр"),"real reset filters"):_end();return
	if not check(_opt("slot").selected==0 and _opt("availability").selected==0 and _opt("sort").selected==1 and find_input(ui.center,"Поиск предметов").text.is_empty() and _journal()==initial,"reset returns all items, preserves chosen sort, no mutation"):_end();return
	if not await _option(_opt("sort"),3):_end();return
	ids=_bag_ids(ui.center);exact=true
	for i in range(1,ids.size()):exact=exact and int(E.find_item(game.player,ids[i-1]).sell_price)>=int(E.find_item(game.player,ids[i]).sell_price)
	if not check(exact and _journal()==initial,"exact vendor-price sort"):_end();return
	if not await press(tagged(ui.center,"inventory_item_id",ring.id) as Button,"inspect exact ring"):_end();return
	var projected:Dictionary=Compare.replacement(game.player,ring)
	if not check(contains_text(ui.center,ui._fmt(projected.power_after)) and contains_text(ui.center,ui._fmt(projected.gs_after)) and tagged(ui.center,"inspector_action_item",ring.id)!=null,"selected exact item, canonical comparison remains"):_end();return
	if not await press(find_button(ui.center,"Надеть"),"equip exact inspection target"):_end();return
	var eq:Dictionary=_job("equip")
	if eq.is_empty() or not _advance(int(eq.end_ms)) or not check(game.player.equipment.ring.id==ring.id and _receipt(eq.id,"equip") and C.power(game.player)==projected.power_after,"true equip receipt and exact preview power"):_end();return
	await frames(3)
	# Quote includes same-rarity items hidden by all presentation filters.
	if not await _option(_opt("slot"),ui.SLOT_KEYS.find("ring")+1):_end();return
	if not await _option(tagged(ui.center,"inventory_rarity_filter",true) as OptionButton,4):_end();return
	if not check(_bag_ids(ui.center).is_empty() and not _bag_ids(ui.center).has(gloves.id),"slot filters hide same-rarity bag item"):_end();return
	var quote:Dictionary=E.rarity_sale_quote(game.player,3)
	if not check(quote.item_ids.has(gloves.id) and not quote.item_ids.has(ring.id),"canonical quote includes hidden bag item, excludes worn item"):_end();return
	if not await press(find_button(ui.center,"Продать редкость"),"review complete rarity quote"):_end();return
	var dialog:ConfirmationDialog=tagged(ui,"bulk_sale_confirmation",true) as ConfirmationDialog
	if not check(dialog!=null and dialog.dialog_text.contains("поиском и фильтрами") and dialog.dialog_text.contains(ui._fmt(quote.gold)),"confirmation says all hidden filters and exact amount"):_end();return
	await _raw("03-bulk-sale-hidden-same-rarity")
	var gold:int=game.player.gold
	if not await _confirm_dialog(dialog):_end();return
	var sale:Dictionary=_job("sell_rarity")
	if sale.is_empty() or not _advance(int(sale.end_ms)) or not check(E.find_item(game.player,gloves.id).is_empty() and game.player.equipment.ring.id==ring.id and int(game.player.gold)==gold+int(quote.gold) and _receipt(sale.id,"sell_rarity"),"exact durable sale, hidden quote target, worn gear preserved"):_end();return
	# Actual free chest reward route must clear all newly introduced filters.
	if not await press(ui.nav_buttons.get("packs"),"navigate packs from filtered bag"):_end();return
	var free:Control=tagged(ui.center,"premium_pack_id","free") as Control
	if not await press(find_button(free,"×1"),"open real free pack"):_end();return
	var pack:Dictionary=_job("pack_open")
	if pack.is_empty() or not _advance(int(pack.end_ms)):_end();return
	var close:Button=find_button(ui.modal,"В инвентарь") if is_instance_valid(ui.modal) else null
	var until:int=Time.get_ticks_msec()+6000
	while is_instance_valid(close) and close.disabled and Time.get_ticks_msec()<until:await process_frame
	if not await press(close,"open inventory from actual earned reward"):_end();return
	if not check(ui.current_tab=="inventory" and _opt("slot").selected==0 and _opt("availability").selected==0 and ui.inventory_filter==-1 and ui.inventory_query.is_empty() and _receipt(pack.id,"pack_open"),"all constraints cleared on reward route, real granted item accessible"):_end();return
	await _raw("04-bag-reward-reset")
	var final:Dictionary=_journal()
	check(game.save_game() and game.load_game(false) and _journal()==final and _receipt(eq.id,"equip") and _receipt(sale.id,"sell_rarity") and _receipt(pack.id,"pack_open"),"final exact durable reload and three receipts")
	_end()
