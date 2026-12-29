extends "res://tests/beta11_native_visual_qa.gd"
## Real existing bulk-sale confirmation, authentic generated isolated bag
## fixtures, actual pointer and Escape, canonical sale settlement only in QA.
var baseline:=false

func dialog()->ConfirmationDialog:
	for node in metanodes(ui,"bulk_sale_confirmation"):
		if node is ConfirmationDialog and node.visible:return node
	return null

func add_item(slot:String)->Dictionary:
	var rng:=RandomNumberGenerator.new();rng.seed=73519+int(game.player.get("item_seq",0))
	var item:Dictionary=B11Economy.generate_item(1,[100,0,0,0,0,0],rng,"QA controlled owned modal fixture",slot,"warrior")
	if not B11Economy.assign_reward_item(game.player,item).get("ok",false):return {}
	return item

func journal()->String:
	return W.digest([game.player,game.activity_data,game.rng.state,game.time_min])

func open_dialog()->ConfirmationDialog:
	ui.inventory_filter=0;ui._render_center();await frames(3)
	if not await press(find_button(ui.center,"Продать редкость"),"actual existing quote review"):return null
	var d:=dialog()
	if not check(is_instance_valid(d),"actual embedded ConfirmationDialog"):return null
	return d

func check_dialog(d:ConfirmationDialog,quote:Dictionary)->void:
	var normal:StyleBox=d.get_theme_stylebox("embedded_border","Window")
	var panel:StyleBox=d.get_theme_stylebox("panel","AcceptDialog")
	print("MODAL_NATIVE styles=",normal," ",panel," pos=",d.position," size=",d.size," text=",d.dialog_text)
	if normal is StyleBoxFlat:print("MODAL_NATIVE border bg=",normal.bg_color," edge=",normal.border_color)
	if panel is StyleBoxFlat:print("MODAL_NATIVE panel bg=",panel.bg_color," edge=",panel.border_color)
	check(d.title=="Массовая продажа" and d.dialog_text.contains("Продать %d"%int(quote["count"])) and d.dialog_text.contains(ui._fmt(quote["gold"])) and d.dialog_text.contains("экипированные вещи не продаются"),"exact actual quote/body retained")
	check(d.get_ok_button().text=="Продать" and d.get_cancel_button().text=="Отмена","real original confirm/cancel controls")
	if not baseline:
		check(normal is StyleBoxFlat and normal.bg_color==Color("24333d") and normal.border_color==Color("bda06b") and normal.shadow_size>=8,"actual premium embedded frame")
		check(panel is StyleBoxFlat and panel.bg_color==Color("18252e") and panel.border_color==Color("56656d"),"actual premium dialog interior")
		check(d.get_theme_color("title_color","Window")==ui.GOLD and d.get_theme_font_size("title_font_size","Window")==20,"actual readable premium title")
		var area:=Rect2(Vector2(d.position),Vector2(d.size))
		check(root.get_visible_rect().encloses(area),"complete dialog inside actual logical viewport")
		for button in [d.get_ok_button(),d.get_cancel_button()]:
			var box:=Rect2(button.get_global_rect().position+Vector2(d.position),button.get_global_rect().size)
			print("MODAL_NATIVE button=",button.text," actual=",button.size," min=",button.get_combined_minimum_size()," custom=",button.custom_minimum_size)
			check(area.encloses(box) and root.get_visible_rect().encloses(box) and not button.disabled and button.size.x>=130 and button.size.y>=36,"exact real visible action hit target "+button.text)
		check(d.get_ok_button().get_global_rect().end.x<=d.size.x and d.get_cancel_button().get_global_rect().end.x<=d.size.x,"native controls not clipped")

func dialog_click(d:ConfirmationDialog,confirm:bool)->bool:
	var b:Button=d.get_ok_button() if confirm else d.get_cancel_button()
	var p:Vector2=b.get_global_rect().get_center()+Vector2(d.position)
	var counts:=[0,0];d.confirmed.connect(func():counts[0]+=1,CONNECT_ONE_SHOT);d.canceled.connect(func():counts[1]+=1,CONNECT_ONE_SHOT)
	var motion:=InputEventMouseMotion.new();motion.position=p;motion.global_position=p;root.push_input(motion,true);await frames(1)
	for down in [true,false]:
		var ev:=InputEventMouseButton.new();ev.button_index=MOUSE_BUTTON_LEFT;ev.pressed=down;ev.position=p;ev.global_position=p;root.push_input(ev,true);await frames(1)
	await frames(3)
	if counts==([1,0] if confirm else [0,1]):clicks+=1
	return check(counts==([1,0] if confirm else [0,1]) and dialog()==null,"exactly one real native "+("confirm" if confirm else "cancel")+" dispatch")

func escape_dialog(d:ConfirmationDialog)->void:
	var counts:=[0,0];d.confirmed.connect(func():counts[0]+=1,CONNECT_ONE_SHOT);d.canceled.connect(func():counts[1]+=1,CONNECT_ONE_SHOT)
	for down in [true,false]:
		var ev:=InputEventKey.new();ev.keycode=KEY_ESCAPE;ev.pressed=down;root.push_input(ev,true);await frames(2)
	check(counts==[0,1] and dialog()==null,"actual Escape cancels exactly once, never confirms")

func exercise(size:Vector2i)->void:
	await _resize(size)
	if not check(not add_item("ring").is_empty() and not add_item("gloves").is_empty(),"explicit generated owned bag fixtures"):return
	if not await _nav("inventory"):return
	var quote:Dictionary=B11Economy.rarity_sale_quote(game.player,0)
	if not check(quote.get("ok",false) and int(quote["count"])>=2,"real existing bag-only sale quote"):return
	var stable:=journal();var d:=await open_dialog()
	if d==null:return
	check_dialog(d,quote);await _raw("01-bulk-review")
	if baseline:return
	if not await dialog_click(d,false):return
	check(journal()==stable,"pointer cancel does not mutate any state, RNG or currency")
	d=await open_dialog()
	if d==null:return
	await escape_dialog(d);check(journal()==stable,"Escape causes no transaction or currency mutation")
	d=await open_dialog()
	if d==null:return
	# Late same-rarity reward is outside the exact reviewed quote; sale should
	# neither remove it nor transfer gold before canonical job settlement.
	var late:Dictionary=add_item("boots");var late_id:String=str(late.get("id",""))
	var worn:Dictionary=game.player["equipment"].duplicate(true);var gold:int=game.player["gold"]
	check(not late_id.is_empty() and not quote["item_ids"].has(late_id),"actual late reward not quoted")
	if not await dialog_click(d,true):return
	var job:Dictionary=S.job(game,S.busy_job(game,"player"))
	var ids:Array=job.get("context",{}).get("args",{}).get("item_ids",[]).duplicate();ids.sort()
	var expected:Array=quote["item_ids"].duplicate();expected.sort()
	if not check(job.get("kind")=="sell_rarity" and ids==expected and game.player["gold"]==gold and int(job.get("context",{}).get("incoming",{}).get("gold",0))==int(quote["gold"]),"real confirm reserves exact reviewed subset with no early payout"):return
	if not check(game.activity_process_due_until(int(job["end_ms"])).get("ok",false),"actual canonical sale settles"):return
	var absent:bool=expected.all(func(id):return B11Economy.find_item(game.player,id).is_empty())
	check(absent and game.player["gold"]==gold+int(quote["gold"]) and game.player["equipment"]==worn and not B11Economy.find_item(game.player,late_id).is_empty() and game.player.get("donated",0)==0,"exact confirmed sale, worn/late items intact, no real RUB or accidental spend")
	check(game.activity_data["receipts"].filter(func(r):return r.get("id")==job["id"]).size()==1,"one real receipt only")

func _run()->void:
	Engine.max_fps=60
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
		if arg=="--baseline":baseline=true
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/") and capture_dir.is_absolute_path() and DisplayServer.get_name()!="headless" and DirAccess.make_dir_recursive_absolute(capture_dir)==OK,"isolated native display/profile"):
		quit(1);return
	game=root.get_node("Game")
	if not check(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null,"fresh standalone world"):
		quit(1);return
	game.save_enabled=false;game.set_process(false);game.activity_worker_count=1;game.save_path="user://q04_modal_isolated.save"
	if not check(game.create_character("QA Дозорный",0,"warrior","QA Рубеж","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual new solo NPC world"):
		quit(1);return
	game.set_speed(0)
	root.borderless=true;root.position=Vector2i.ZERO;root.size=Vector2i(1920,1080)
	if not check(change_scene_to_file("res://scenes/main.tscn")==OK,"actual current Main"):
		quit(1);return
	await frames(8);ui=current_scene
	if is_instance_valid(ui.modal):ui._close_modal()
	if baseline:await exercise(Vector2i(1600,900))
	else:
		for size in [Vector2i(1920,1080),Vector2i(1600,900)]:await exercise(size)
	check(not FileAccess.file_exists(game.save_path),"isolated no save")
	check(image_count==(1 if baseline else 2),"expected native originals")
	print("ROLLING_SHELL_MODAL_Q04_NATIVE ","PASS" if failures==0 else "FAIL"," baseline=",baseline," checks=",checks," clicks=",clicks," failures=",failures," images=",image_count)
	quit(0 if failures==0 else 1)
