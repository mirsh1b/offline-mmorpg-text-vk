extends "res://tests/solo_beta9_market_workshop_c05_qa.gd"
## Focused actual Main click journey at a selected viewport. Fixture inventory
## is controlled, but listings, checkout, equip, enhancement and sale settle
## through the real scheduler and durable save. No world/loot rule edits.
var resolution:=Vector2i(1920,1080)
var out:=""
var captures:=0

func _pointer(control:Control)->bool:
	if not check(is_instance_valid(control) and control.is_visible_in_tree(),"visible actual control"):return false
	ui.center_scroll.ensure_control_visible(control);await frames(2)
	var pos:Vector2=control.get_global_rect().get_center()
	if not check(root.get_visible_rect().has_point(pos) and ui.center_scroll.get_global_rect().has_point(pos),"pointer within visible content"):return false
	var motion:=InputEventMouseMotion.new();motion.position=pos;motion.global_position=pos;root.push_input(motion,true)
	await frames(1)
	for down in [true,false]:
		var ev:=InputEventMouseButton.new();ev.button_index=MOUSE_BUTTON_LEFT;ev.pressed=down;ev.position=pos;ev.global_position=pos
		root.push_input(ev,true);await frames(1)
	await frames(2)
	return true

func _enter(field:LineEdit,value:String)->bool:
	if not await _pointer(field):return false
	if not check(root.gui_get_focus_owner()==field,"actual field focused"):return false
	# Deterministic text fixture as on the established native audit. Focus
	# and all submit/navigation/transaction choices are actual pointer input.
	field.text=value;field.text_changed.emit(value)
	return check(field.text==value,"actual field contains draft "+value)

func _key(target:Viewport,key:Key)->void:
	for down in [true,false]:
		var ev:=InputEventKey.new();ev.keycode=key;ev.pressed=down
		target.push_input(ev,true);await frames(1)

func _option(option:OptionButton,index:int)->bool:
	if not await _pointer(option):return false
	var popup:PopupMenu=option.get_popup()
	if not check(popup.visible,"actual opened selection popup"):return false
	var chosen:=[-1]
	option.item_selected.connect(func(value):chosen[0]=value,CONNECT_ONE_SHOT)
	# Uniform visible menu rows, no separators in these selectors. The
	# popup is an actual embedded Window; dispatch through its root.
	var top:float=popup.get_theme_stylebox("panel").get_margin(SIDE_TOP)
	var bottom:float=popup.get_theme_stylebox("panel").get_margin(SIDE_BOTTOM)
	var row_height:float=(float(popup.size.y)-top-bottom)/popup.item_count
	var pos:Vector2=Vector2(popup.position)+Vector2(popup.size.x*.5,top+(float(index)+.5)*row_height)
	print("POPUP geom=",popup.position," ",popup.size," top=",top," bottom=",bottom," index=",index," pos=",pos)
	var motion:=InputEventMouseMotion.new();motion.position=pos;motion.global_position=pos;root.push_input(motion,true)
	await frames(1)
	for down in [true,false]:
		var ev:=InputEventMouseButton.new();ev.button_index=MOUSE_BUTTON_LEFT;ev.pressed=down;ev.position=pos;ev.global_position=pos
		root.push_input(ev,true);await frames(1)
	await frames(3)
	print("POPUP chosen=",chosen[0])
	if chosen[0]==index:clicks+=1
	return check(chosen[0]==index,"actual popup pointer choice "+str(index))

func _control(key:String)->Control:return tagged(ui.center,"market_filter",key) as Control
func _reset_market()->bool:return await press(find_button(ui.center,"Сбросить фильтры"),"reset market")
func _raw(name:String)->void:
	if out.is_empty():return
	await frames(3);await RenderingServer.frame_post_draw
	var img:Image=root.get_texture().get_image()
	if check(img!=null and not img.is_empty() and img.get_size()==resolution and img.save_png(out.path_join(label+"_"+name+".png"))==OK,"raw native "+name):captures+=1

func _end()->void:
	print("Q01_LOGIC ",checks-failures,"/",checks," checks, pointer dispatches=",clicks," failures=",failures," originals=",captures," renderer=",DisplayServer.get_name()," res=",resolution)
	game.save_enabled=false
	quit(1 if failures>0 else 0)

func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--size=1600x900":resolution=Vector2i(1600,900)
		if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
	label="%dx%d"%[resolution.x,resolution.y]
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	var xdg:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and OS.get_user_data_dir().begins_with(xdg+"/") and game.player.is_empty() and not FileAccess.file_exists(game.save_path),"fresh isolated user data root"):quit(2);return
	if not out.is_empty() and not check(DisplayServer.get_name()!="headless" and out.is_absolute_path() and DirAccess.make_dir_recursive_absolute(out)==OK,"native captures only"):quit(2);return
	game.save_path="user://frontier_q01_logic_%d.save"%OS.get_process_id()
	if not check(game.create_character("Дозорный",0,"warrior","QA Frontier","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual new seeded solo game"): _end();return
	game.set_speed(0);game.player.gold=10000
	var npc:Dictionary=game.npcs[0];npc.online=true;npc.gold=10000;npc.energy=100.0;npc.energy_time=game.time_min;npc.session_end=game.time_min+120.0;npc.break_until=0.0;npc.next_action=game.time_min+60.0
	if not check(S.transition_presence(game,str(npc.id),true).get("ok",false),"actual online seller fixture"):_end();return
	var good:Dictionary=_add_fixture(npc,"ring",2)
	var forbidden:Dictionary=_add_fixture(npc,"ring",2,2)
	var other:Dictionary=_add_fixture(npc,"helmet",3)
	var lot:String=_lot(npc,good,400);var high_lot:String=_lot(npc,forbidden,500);var other_lot:String=_lot(npc,other,600)
	if not check(not lot.is_empty() and not high_lot.is_empty() and not other_lot.is_empty() and E.find_item(npc,good.id).is_empty(),"real three auction escrows"):_end();return
	game.save_enabled=true
	if not check(game.save_game(),"actual isolated initial commit"):_end();return
	root.borderless=true;root.size=resolution;root.position=Vector2i.ZERO
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(5);ui._close_modal()
	if not await press(ui.nav_buttons.get("auction"),"navigate market"):_end();return
	var before:Dictionary=_journal()
	var a=ui.auction_ui
	if not await _enter(_control("query") as LineEdit,str(npc.nick)):_end();return
	if not await _option(_control("rarity") as OptionButton,3):_end();return
	var slot_idx:int=ui.SLOT_KEYS.find("ring")+1
	if not await _option(_control("slot") as OptionButton,slot_idx):_end();return
	if not await _option(_control("sort") as OptionButton,5):_end();return
	var high:SpinBox=_control("max_level")
	if not await _enter(high.get_line_edit(),"1"):_end();return
	if not await press(_control("compatible") as CheckButton,"choose wearable only"):_end();return
	if not await _option(_control("afford") as OptionButton,3):_end();return
	if not check(a.query=="" and a.rarity_filter==-1 and a.slot_filter=="" and a.sort_mode==0 and a.max_level==100 and not a.equippable_only and a.affordability_filter==0 and contains_text(ui.center,"Изменения не применены"),"all edits are still one visible draft"):_end();return
	if not await press(find_button(ui.center,"Обновить"),"market refresh with draft"):_end();return
	if not check((_control("query") as LineEdit).text==npc.nick and (_control("rarity") as OptionButton).selected==3 and (_control("slot") as OptionButton).selected==slot_idx and (_control("sort") as OptionButton).selected==5 and int((_control("max_level") as SpinBox).value)==1 and (_control("compatible") as CheckButton).button_pressed and (_control("afford") as OptionButton).selected==3 and contains_text(ui.center,"Изменения не применены"),"all pending values survive actual refresh"):_end();return
	await _raw("auction_draft")
	if not await press(find_button(ui.center,"Найти"),"apply all filter fields from search"):_end();return
	if not check(a.query==npc.nick and a.rarity_filter==2 and a.slot_filter=="ring" and a.sort_mode==5 and a.max_level==1 and a.equippable_only and a.affordability_filter==3 and a._buy_draft.is_empty(),"atomic applied search, bounds, slot, rarity, money, sort and wearable"):_end();return
	if not check(tagged(ui.center,"commerce_auction_lot",lot)!=null and tagged(ui.center,"commerce_auction_lot",high_lot)==null and tagged(ui.center,"commerce_auction_lot",other_lot)==null and contains_text(ui.center,"ЛОТЫ · 1") and _journal()==before,"actual exact one filtered listing; no mutation"):_end();return
	await _raw("auction_applied")
	# Reset must also discard pending draft while preserving last applied sort.
	if not await _enter(_control("query") as LineEdit,"не существующий") or not await _reset_market():_end();return
	if not check(a.query=="" and a.rarity_filter==-1 and a.min_level==1 and a.max_level==100 and a.slot_filter=="" and not a.equippable_only and a.affordability_filter==0 and a.sort_mode==5 and a._buy_draft.is_empty() and _journal()==before,"canonical reset retains chosen sort and clears pending input"):_end();return
	if not await _enter(_control("query") as LineEdit,str(npc.nick)) or not await press(find_button(ui.center,"Применить фильтры"),"apply via dedicated button"):_end();return
	if not check(a.query==npc.nick and tagged(ui.center,"commerce_auction_lot",lot)!=null,"same apply via dedicated button"):_end();return
	var gold:int=game.player.gold
	if not await press(find_button(tagged(ui.center,"commerce_auction_lot",lot),"Выкупить: 400 зол."),"actual exact buy-now"):_end();return
	var buy:Dictionary=_job("auction_buy")
	if buy.is_empty() or not check(buy.context.args.listing_id==lot and int(game.player.gold)==gold-400,"real exact debit and escrow reservation") or not _advance(int(buy.end_ms)):_end();return
	if not check(E.find_item(game.player,good.id).get("owner_id")=="player" and _receipt(buy.id,"auction_buy"),"real owned reward and unique buy receipt"):_end();return
	var gloves:Dictionary=_add_fixture(game.player,"gloves",0)
	var boots:Dictionary=_add_fixture(game.player,"boots",0)
	if not check(not gloves.is_empty() and not boots.is_empty(),"controlled owned items two slots"):_end();return
	if not await press(ui.nav_buttons.get("inventory"),"navigate real bag"):_end();return
	if not await press(tagged(ui.center,"inventory_item_id",good.id) as Button,"inspect exact purchased item") or not await press(find_button(ui.center,"Надеть"),"equip exact item"):_end();return
	var eq:Dictionary=_job("equip")
	if eq.is_empty() or not _advance(int(eq.end_ms)) or not check(game.player.equipment.ring.id==good.id and _receipt(eq.id,"equip"),"actual equip receipt"):_end();return
	if not await press(ui.nav_buttons.get("hero"),"actual equipped hero"):_end();return
	var worn_ring:Dictionary=game.player.equipment.ring
	var rank:int=int(worn_ring.upgrade);var cost:int=E.upgrade_cost(worn_ring)
	gold=game.player.gold
	var upgrade_button:Button=tagged(ui.center,"upgrade_item_id",good.id) as Button
	if not check(upgrade_button!=null and not upgrade_button.disabled and upgrade_button.text.contains(ui._fmt(cost)) and upgrade_button.tooltip_text.contains("%"),"hero exact upgrade cost and chance") or not await press(upgrade_button,"actual worn ring enhancement"):_end();return
	var upgrade:Dictionary=_job("upgrade")
	if upgrade.is_empty() or not check(upgrade.context.args.item_id==good.id and int(game.player.gold)==gold-cost,"exact same worn item and paid reservation") or not _advance(int(upgrade.end_ms)):_end();return
	if not check(game.player.equipment.ring.id==good.id and int(game.player.equipment.ring.upgrade) in [rank,rank+1] and _receipt(upgrade.id,"upgrade"),"actual enhancement receipt, item and prior rank never lost"):_end();return
	await _raw("hero_enhancement")
	if not await press(ui.nav_buttons.get("inventory"),"hero to real inventory"):_end();return
	ui._render_center();await frames(3)
	var search:LineEdit=find_input(ui.center,"Поиск предметов")
	if not await _enter(search,str(ui.SLOT_NAMES["gloves"])):_end();return
	if not await _option(tagged(ui.center,"inventory_rarity_filter",true) as OptionButton,1):_end();return
	if not check(ui.inventory_query=="" and ui.inventory_filter==0 and find_input(ui.center,"Поиск предметов").text==str(ui.SLOT_NAMES["gloves"]) and contains_text(ui.center,"Новый запрос не применён") and tagged(ui.center,"inventory_item_id",boots.id)!=null,"bag rarity selection preserves unapplied query and still shows hidden-to-be item"):_end();return
	ui._render_center(true);await frames(3)
	if not check(find_input(ui.center,"Поиск предметов").text==str(ui.SLOT_NAMES["gloves"]) and ui.inventory_query=="","actual Main rebuild preserves bag draft"):_end();return
	await _raw("bag_draft")
	if not await press(find_button(ui.center,"Найти"),"apply bag text"):_end();return
	if not check(tagged(ui.center,"inventory_item_id",gloves.id)!=null and tagged(ui.center,"inventory_item_id",boots.id)==null and ui.inventory_query==str(ui.SLOT_NAMES["gloves"]) and contains_text(ui.center,"включает всю сумку"),"search hides unrelated same-rarity items and explains all-bag scope"):_end();return
	var quote:Dictionary=E.rarity_sale_quote(game.player,0);var expected:Array=quote.item_ids.duplicate();expected.sort()
	if not check(expected.has(gloves.id) and expected.has(boots.id) and not expected.has(good.id),"actual canonical full-bag quote includes selected and hidden item only in bag"):_end();return
	if not await press(find_button(ui.center,"Продать редкость"),"review exact bulk sale"):_end();return
	var dialog:ConfirmationDialog=tagged(ui,"bulk_sale_confirmation",true) as ConfirmationDialog
	if not check(dialog!=null and dialog.dialog_text.contains("включая скрытые") and dialog.dialog_text.contains("Продать %d"%quote.count) and dialog.dialog_text.contains(ui._fmt(quote.gold)),"actual confirmation says hidden scope, count and exact total"):_end();return
	await _raw("bag_sale_confirmation")
	gold=game.player.gold;var worn:Dictionary=game.player.equipment.duplicate(true)
	if not await _confirm_dialog(dialog):_end();return
	var sale:Dictionary=_job("sell_rarity")
	if sale.is_empty():_end();return
	var ids:Array=sale.context.args.item_ids.duplicate();ids.sort()
	if not check(ids==expected and int(sale.context.incoming.gold)==int(quote.gold) and int(game.player.gold)==gold,"exact same canonical reviewed subset, no early payout") or not _advance(int(sale.end_ms)):_end();return
	if not check(E.find_item(game.player,gloves.id).is_empty() and E.find_item(game.player,boots.id).is_empty() and game.player.equipment==worn and game.player.gold==gold+int(quote.gold) and _receipt(sale.id,"sell_rarity"),"settlement sells reviewed bag subset, equipment intact"):_end();return
	ui._render_center();await frames(3)
	if not await press(find_button(ui.center,"Сбросить фильтр"),"reset bag filter"):_end();return
	if not check(ui.inventory_filter==-1 and ui.inventory_query=="" and find_input(ui.center,"Поиск предметов").text=="","actual clear bag reset"):_end();return
	# Inspect and open the genuine free chest through actual navigation; the
	# current available count and guaranteed table are Economy's exact rules.
	if not await press(ui.nav_buttons.get("packs"),"navigate treasure room"):_end();return
	var free:Control=tagged(ui.center,"premium_pack_id","free") as Control
	var pack_count:int=E.available_pack_count(game.player,"free",game.calendar_minutes())
	var bag_count:int=game.player.inventory.size()
	if not check(free!=null and pack_count>0 and contains_text(free,"Доступно сегодня: %d"%pack_count),"actual current free chest count"):_end();return
	await _raw("packs_free")
	if not await press(find_button(free,"×1"),"open one available free chest"):_end();return
	var pack:Dictionary=_job("pack_open")
	if pack.is_empty() or not check(pack.context.args.pack_id=="free" and pack.context.args.count==1 and game.player.inventory.size()==bag_count,"exact free opening, no premature reward") or not _advance(int(pack.end_ms)):_end();return
	if not check(game.player.inventory.size()==bag_count+1 and E.available_pack_count(game.player,"free",game.calendar_minutes())==pack_count-1 and _receipt(pack.id,"pack_open"),"actual reward custody, free count and receipt"):_end();return
	if is_instance_valid(ui.modal):
		var close:Button=find_button(ui.modal,"В инвентарь")
		var until:int=Time.get_ticks_msec()+6000
		while is_instance_valid(close) and close.disabled and Time.get_ticks_msec()<until:await process_frame
		if not await press(close,"actual earned reward to inventory") or not check(ui.current_tab=="inventory" and ui.inventory_filter==-1 and ui.inventory_query=="","actual pack to inventory route reset"):_end();return
	else:
		check(false,"actual pack reward reveal exists");_end();return
	var snapshot:Dictionary=_journal()
	check(game.save_game() and game.load_game(false) and _journal()==snapshot and _receipt(buy.id,"auction_buy") and _receipt(eq.id,"equip") and _receipt(sale.id,"sell_rarity") and _receipt(upgrade.id,"upgrade") and _receipt(pack.id,"pack_open"),"durable exact reload and all five receipts")
	_end()
