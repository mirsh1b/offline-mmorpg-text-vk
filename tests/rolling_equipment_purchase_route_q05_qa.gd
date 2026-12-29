extends "res://tests/frontier_market_bag_logic_q01_qa.gd"
## Same actual purchase in a multi-page bag and stale filter scenario.
## Fixture items are explicitly controlled; purchase/equip/sale are real receipts.
var baseline:=false
func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--size=1600x900":resolution=Vector2i(1600,900)
		if arg=="--baseline":baseline=true
		if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
	label="%dx%d purchase route %s"%[resolution.x,resolution.y,"BEFORE" if baseline else "AFTER"]
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	var xdg:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and OS.get_user_data_dir().begins_with(xdg+"/") and game.player.is_empty() and not FileAccess.file_exists(game.save_path),"fresh isolated user data root"):_end();return
	if not out.is_empty() and not check(DisplayServer.get_name()!="headless" and out.is_absolute_path() and DirAccess.make_dir_recursive_absolute(out)==OK,"native captures only"):_end();return
	game.save_path="user://q05_purchase_route_%d.save"%OS.get_process_id()
	if not check(game.create_character("Дозорный",0,"warrior","QA Purchase Route","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual new seeded solo game"):_end();return
	game.set_speed(0);game.player.gold=10000
	var npc:Dictionary=game.npcs[0];npc.online=true;npc.gold=10000;npc.energy=100.0;npc.energy_time=game.time_min;npc.session_end=game.time_min+120.0;npc.break_until=0.0;npc.next_action=game.time_min+60.0
	if not check(S.transition_presence(game,str(npc.id),true).get("ok",false),"actual online seller fixture"):_end();return
	var item:Dictionary=_add_fixture(npc,"ring",0)
	var lot:String=_lot(npc,item,400)
	if not check(not lot.is_empty() and E.find_item(npc,item.id).is_empty(),"real exact market escrow"):_end();return
	for i in range(26):
		var fixture:Dictionary=_add_fixture(game.player,"boots" if i%2==0 else "helmet",2)
		if fixture.is_empty():check(false,"controlled higher-rarity page fixture");_end();return
	if not check(game.player.inventory.size()>24,"controlled multi-page bag, initial gear unchanged"):_end();return
	game.save_enabled=true
	if not check(game.save_game(),"actual isolated initial commit"):_end();return
	root.borderless=true;root.size=resolution;root.position=Vector2i.ZERO
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(5);ui._close_modal()
	if not await press(ui.nav_buttons.get("inventory"),"actual bag"):_end();return
	if not await _option(tagged(ui.center,"inventory_rarity_filter",true) as OptionButton,3):_end();return
	var slot_idx:int=ui.SLOT_KEYS.find("boots")+1
	if not await _option(tagged(ui.center,"inventory_option","slot") as OptionButton,slot_idx):_end();return
	if not await _option(tagged(ui.center,"inventory_option","sort") as OptionButton,2):_end();return
	var search:LineEdit=find_input(ui.center,"Поиск предметов")
	if not await _enter(search,"старый запрос"):_end();return
	if not check(ui.inventory_filter==2 and ui.workshop_ui._inventory_slot=="boots" and ui.workshop_ui._inventory_sort==2 and ui.workshop_ui._inventory_draft=="старый запрос","actual conflicting bag filters and pending draft"):_end();return
	if not await press(ui.nav_buttons.get("auction"),"actual auction"):_end();return
	var field:LineEdit=tagged(ui.center,"market_filter","query") as LineEdit
	if not await _enter(field,str(npc.nick)) or not await press(find_button(ui.center,"Найти"),"exact seller search"):_end();return
	var row:Node=tagged(ui.center,"commerce_auction_lot",lot)
	if row==null or not await press(find_button(row,"Выкупить: 400 зол."),"actual exact buy-now"):_end();return
	var buy:Dictionary=_job("auction_buy")
	if buy.is_empty() or not check(buy.context.args.listing_id==lot and not game.player.inventory.any(func(x):return x.id==item.id) and tagged(ui.center,"market_purchase_route",item.id)==null,"no premature item or shortcut before settlement") or not _advance(int(buy.end_ms)):_end();return
	if not check(E.find_item(game.player,item.id).get("owner_id")=="player" and _receipt(buy.id,"auction_buy"),"actual durable physical purchase receipt"):_end();return
	await frames(3);ui._render_center();await frames(3)
	var before:Dictionary=_journal()
	if not baseline:
		var latest:Button=tagged(ui.center,"market_purchase_route",item.id) as Button
		if not check(latest!=null and latest.get_meta("market_purchase_source")=="latest" and contains_text(ui.center,"ПОСЛЕДНЯЯ ПОКУПКА · В СУМКЕ") and _journal()==before,"actual settled purchase shortcut without mutation"):_end();return
	await _raw("01-after-actual-purchase")
	if not await press(find_button(ui.center,"История сделок"),"actual transaction history"):_end();return
	if not check(contains_text(ui.center,str(item.name)) and contains_text(ui.center,"400 зол.") and _journal()==before,"actual purchase history and unchanged ownership"):_end();return
	await _raw("02-purchase-history")
	if baseline:
		if not await press(ui.nav_buttons.get("inventory"),"actual ordinary bag return"):_end();return
		check(tagged(ui.center,"inventory_item_id",item.id)==null and ui.inventory_filter==2 and ui.workshop_ui._inventory_slot=="boots","actual purchase hidden by old filters")
		await _raw("03-bag")
		_end();return
	var route:Button=tagged(ui.center,"market_purchase_route",item.id) as Button
	var custody:Label=tagged(ui.center,"market_purchase_custody",item.id) as Label
	if not check(route!=null and route.get_meta("market_purchase_source")=="history" and custody!=null and custody.text=="В сумке" and custody.size.x>=custody.get_minimum_size().x and custody.size.x>=45 and custody.get_parent().size.y<=70 and contains_text(ui.center,"Куплено"),"real owned purchase row with current custody and exact link"):_end();return
	if not await press(route,"actual purchase history → exact bag item"):_end();return
	if not _focused(item.id,before):_end();return
	await _raw("03-bag")
	# Reset another conflicting filter via real pointer, then exercise the
	# new shortcut directly from the actual auction catalog, not history.
	if not await _option(tagged(ui.center,"inventory_rarity_filter",true) as OptionButton,3):_end();return
	if not check(tagged(ui.center,"inventory_item_id",item.id)==null,"actual selected rarity hides the item again"):_end();return
	if not await press(ui.nav_buttons.get("auction"),"actual auction return") or not await press(find_button(ui.center,"Торговые лоты"),"actual trade catalog"):_end();return
	route=tagged(ui.center,"market_purchase_route",item.id) as Button
	if not check(route!=null and route.get_meta("market_purchase_source")=="latest","same actual latest purchase link") or not await press(route,"actual latest purchase → exact bag item") or not _focused(item.id,before):_end();return
	var equip:Button=find_button(ui.center,"Надеть")
	if not check(equip!=null and equip.get_meta("inspector_action_item")==item.id,"exact owned target on inspector action") or not await press(equip,"equip only real purchased item"):_end();return
	var job:Dictionary=_job("equip")
	if job.is_empty() or not check(job.context.args.item_ids==[item.id],"canonical exact equip job") or not _advance(int(job.end_ms)):_end();return
	if not check(game.player.equipment.ring.id==item.id and _receipt(job.id,"equip") and not game.player.inventory.any(func(x):return x.id==item.id),"actual durable equip, no longer in bag"):_end();return
	if not await press(ui.nav_buttons.get("auction"),"actual return after equip"):_end();return
	if not check(tagged(ui.center,"market_purchase_route",item.id)==null,"catalog does not promise a now-worn item in the bag") or not await press(find_button(ui.center,"История сделок"),"actual purchase history after equip"):_end();return
	custody=tagged(ui.center,"market_purchase_custody",item.id) as Label
	var final_state:Dictionary=_journal()
	if not check(custody!=null and custody.text=="Сейчас надето" and custody.size.x>=custody.get_minimum_size().x and custody.size.x>=70 and custody.get_parent().size.y<=70 and tagged(ui.center,"market_purchase_route",item.id)==null and not ui.workshop_ui.open_owned_bag_item(item.id) and ui.current_tab=="auction" and _journal()==final_state,"worn custody distinguished and stale route declines without changing anything"):_end();return
	check(game.save_game() and game.load_game(false) and _journal()==final_state and _receipt(buy.id,"auction_buy") and _receipt(job.id,"equip"),"exact durable reload and both actual receipts")
	_end()
func _focused(item_id:String,before:Dictionary)->bool:
	var cell:Control=tagged(ui.center,"inventory_item_id",item_id) as Control
	var inspector:Node=tagged(ui.center,"inventory_selected_id",item_id)
	return check(ui.current_tab=="inventory" and ui.selected_item==item_id and ui.inventory_page==1 and ui.inventory_filter==-1 and ui.inventory_query=="" and ui.workshop_ui._inventory_slot=="" and ui.workshop_ui._inventory_availability==0 and ui.workshop_ui._inventory_draft==null and ui.workshop_ui._inventory_sort==2 and ui.workshop_ui._inventory_focus_id=="" and cell!=null and cell.get_meta("inventory_selected",false) and inspector!=null and ui.center_scroll.get_global_rect().grow(1).encloses(cell.get_global_rect()) and _journal()==before,"actual exact selected ID on sorted page 2, filters/draft cleared only, no mutation")
