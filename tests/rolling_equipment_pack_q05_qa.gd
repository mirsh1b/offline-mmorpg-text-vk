extends "res://tests/frontier_market_bag_logic_q01_qa.gd"
## Actual Main paid Buy All confirmation and exact reviewed count. Wallet
## movements below are explicit controlled QA fixtures between review/commit,
## while purchase, opening, item custody and receipts use the real scheduler.

func _pack_card(id:String)->Control:return tagged(ui.center,"premium_pack_id",id) as Control
func _cancel_dialog(d:ConfirmationDialog)->bool:
	if not check(d!=null and d.visible,"actual visible confirmation before cancellation"):return false
	var b:Button=d.get_cancel_button();var pos:Vector2=b.get_global_rect().get_center()+Vector2(d.position)
	var cancelled:=[0];d.canceled.connect(func():cancelled[0]+=1,CONNECT_ONE_SHOT)
	var motion:=InputEventMouseMotion.new();motion.position=pos;motion.global_position=pos;root.push_input(motion,true)
	await frames(1)
	for down in [true,false]:
		var ev:=InputEventMouseButton.new();ev.button_index=MOUSE_BUTTON_LEFT;ev.pressed=down;ev.position=pos;ev.global_position=pos;root.push_input(ev,true);await frames(1)
	await frames(2)
	if cancelled[0]==1:clicks+=1
	return check(cancelled[0]==1,"actual cancel once")

func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--size=1600x900":resolution=Vector2i(1600,900)
		if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
	label="%dx%d pack review"%[resolution.x,resolution.y]
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	var xdg:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and OS.get_user_data_dir().begins_with(xdg+"/") and game.player.is_empty() and not FileAccess.file_exists(game.save_path),"fresh isolated user data root"):_end();return
	if not out.is_empty() and not check(DisplayServer.get_name()!="headless" and out.is_absolute_path() and DirAccess.make_dir_recursive_absolute(out)==OK,"native captures only"):_end();return
	game.save_path="user://rolling_q05_pack_review_%d.save"%OS.get_process_id()
	if not check(game.create_character("Кладоискатель",0,"warrior","QA Pack","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual new seeded solo game"):_end();return
	game.set_speed(0)
	var price:int=E.pack_info("normal").price;var elite_price:int=E.pack_info("elite").price
	game.player.gold=price*4+10;game.player.crystals=elite_price*3+9	# deliberate wallet fixture
	game.player.pity.normal=int(E.pack_info("normal").pity_threshold)-1
	game.save_enabled=true
	if not check(game.save_game(),"actual isolated initial commit"):_end();return
	root.borderless=true;root.size=resolution;root.position=Vector2i.ZERO
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(5);ui._close_modal()
	if not await press(ui.nav_buttons.get("packs"),"enter genuine pack screen"):_end();return
	var initial:Dictionary=_journal()
	var clip:Rect2=ui.center_scroll.get_global_rect()
	for id in ["free","normal","elite","legendary"]:
		var card:Control=_pack_card(id)
		if not check(card!=null and clip.grow(1).encloses(card.get_global_rect()),"complete pack card above fold "+id):_end();return
	var caption:Label=tagged(ui.center,"pack_bulk_quote","normal") as Label
	var elite_caption:Label=tagged(ui.center,"pack_bulk_quote","elite") as Label
	if not check(caption!=null and caption.text.contains("все 4 за %s зол."%ui._fmt(price*4)) and elite_caption!=null and elite_caption.text.contains("все 3 за %s кр."%ui._fmt(elite_price*3)),"visible exact gold and crystal maximum costs"):_end();return
	var odds:Array=E.effective_pack_weights(game.player,"normal")
	if not check(contains_text(_pack_card("normal"),"Следующий гарантирован") and float(odds[0])==0.0 and float(odds[1])==0.0 and _journal()==initial,"display keeps genuine due pity and read-only quote"):_end();return
	await _raw("01-visible-exact-bulk-quotes")
	if not await press(tagged(ui.center,"pack_bulk_buy","normal") as Button,"review four paid keys"):_end();return
	var dialog:ConfirmationDialog=tagged(ui,"pack_bulk_confirmation","normal") as ConfirmationDialog
	if not check(dialog!=null and dialog.dialog_text.contains("Количество: 4") and dialog.dialog_text.contains(ui._fmt(price*4)) and dialog.dialog_text.contains("Останется 10 золота") and _journal()==initial,"exact review and no spend before confirmation"):_end();return
	await _raw("02-confirm-exact-paid-keys")
	if not await _cancel_dialog(dialog) or not check(_journal()==initial,"cancel leaves exact state"):_end();return
	# Balance grows before confirmation. The reviewed four-key count must
	# remain explicit rather than recalculating the now greater maximum.
	if not await press(tagged(ui.center,"pack_bulk_buy","normal") as Button,"review same four keys again"):_end();return
	dialog=tagged(ui,"pack_bulk_confirmation","normal") as ConfirmationDialog
	game.player.gold+=price # explicit controlled late earned-gold fixture
	var gold:int=game.player.gold;var keys:int=E.available_pack_count(game.player,"normal",game.calendar_minutes())
	if not await _confirm_dialog(dialog):_end();return
	var buy:Dictionary=_job("pack_buy")
	if buy.is_empty() or not check(buy.context.args.pack_id=="normal" and buy.context.args.count==4 and int(game.player.gold)==gold-price*4 and E.available_pack_count(game.player,"normal",game.calendar_minutes())==keys,"exact reviewed reservation, no early keys or increased purchase") or not _advance(int(buy.end_ms)):_end();return
	if not check(E.available_pack_count(game.player,"normal",game.calendar_minutes())==keys+4 and _receipt(buy.id,"pack_buy"),"four actual keys after durable receipt"):_end();return
	await frames(3)
	# Crystal affordability falls before the submitted quote. Do not silently
	# purchase fewer keys and do not spend a now-invalid old amount.
	if not await press(tagged(ui.center,"pack_bulk_buy","elite") as Button,"review crystal keys"):_end();return
	dialog=tagged(ui,"pack_bulk_confirmation","elite") as ConfirmationDialog
	if not check(dialog!=null and dialog.dialog_text.contains("Количество: 3") and dialog.dialog_text.contains(ui._fmt(elite_price*3)),"actual exact crystal quote"):_end();return
	game.player.crystals-=elite_price # explicit controlled late spend fixture
	var after_fixture:Dictionary=_journal()
	if not await _confirm_dialog(dialog) or not check(not S.is_busy(game,"player") and _journal()==after_fixture,"stale quote rejected, no crystal spend or partial reservation"):_end();return
	var count:int=E.available_pack_count(game.player,"normal",game.calendar_minutes())
	var open:Button=tagged(ui.center,"pack_bulk_open","normal") as Button
	var bag_count:int=game.player.inventory.size()
	if not check(open!=null and open.text=="Все · "+ui._fmt(count) and count==keys+4,"all-opening control exposes exact available count"):_end();return
	await _raw("03-open-exact-owned-count")
	if not await press(open,"open exactly visible normal keys"):_end();return
	var opening:Dictionary=_job("pack_open")
	if opening.is_empty() or not check(opening.context.args.pack_id=="normal" and opening.context.args.count==count and game.player.inventory.size()==bag_count,"exact opening reservation; no premature items") or not _advance(int(opening.end_ms)):_end();return
	if not check(game.player.inventory.size()==bag_count+count and E.available_pack_count(game.player,"normal",game.calendar_minutes())==0 and _receipt(opening.id,"pack_open"),"actual received owned items and exact spent keys"):_end();return
	var received:Array=game.player.inventory.slice(bag_count)
	if not check(received.front().get("pity_guaranteed",false) and int(received.front().rarity)>=int(E.pack_info("normal").pity_rarity),"canonical due pity actually preserved"):_end();return
	var snapshot:Dictionary=_journal()
	check(game.save_game() and game.load_game(false) and _journal()==snapshot and _receipt(buy.id,"pack_buy") and _receipt(opening.id,"pack_open"),"exact durable reload, two receipts")
	_end()
