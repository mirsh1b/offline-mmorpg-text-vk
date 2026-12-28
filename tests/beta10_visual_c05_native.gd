extends "res://tests/post_beta_provenance_pointer_qa.gd"
## Real Main, both actual canvas/window sizes, each primary tab through a
## viewport mouse click. Original PNG captures require a live Godot renderer.
var capture_dir:=""
var resolution:=Vector2i.ZERO
var image_count:=0

func snapshot(name:String)->void:
	await frames(4)
	if not check(ui.center.get_child_count()>0,"nonempty actual "+name):return
	var content:Vector2=ui.center.get_combined_minimum_size()
	var available:Vector2=ui.center_scroll.size
	check(content.x<=available.x+4,"actual horizontal overflow "+name+" "+str(content)+" / "+str(available))
	for surface in [ui.shell_top,ui.shell_nav,ui.shell_chat]:
		if surface.visible:
			var r:Rect2=surface.get_global_rect()
			check(r.position.x>=-1 and r.end.x<=ui.size.x+1 and r.end.y<=ui.size.y+1,"shell overflows "+name+" "+str(r))
	print("VISUAL_LAYOUT ",label," ",name," content=",content," scroll=",available," logical=",ui.size)
	if capture_dir.is_empty():return
	await RenderingServer.frame_post_draw
	var img:Image=root.get_texture().get_image()
	if not check(img!=null and not img.is_empty() and img.get_size()==resolution,"real native viewport PNG "+name+" "+str(root.size)):return
	var path:=capture_dir.path_join(label+"_"+name.validate_filename()+".png")
	if check(img.save_png(path)==OK,"save original PNG "+name):
		image_count+=1
		print("VISUAL_RAW ",path," size=",img.get_size())

func subpage(tab:String,page_name:String,caption:String)->void:
	var b:Button=find_button(ui,caption)
	if not await press(b,"open "+page_name):return
	check(ui.current_tab==tab,"subpage parent "+page_name)
	await snapshot(page_name)

func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
	if not capture_dir.is_empty():
		if not check(DisplayServer.get_name()!="headless","native renderer required"):quit(1);return
		DirAccess.make_dir_recursive_absolute(capture_dir)
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	game.save_path="user://beta10_visual_c05_%d.save"%OS.get_process_id()
	root.size=Vector2i(1920,1080)
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(6)
	if not capture_dir.is_empty():
		await RenderingServer.frame_post_draw
		var creation:Image=root.get_texture().get_image()
		if check(creation!=null and not creation.is_empty() and creation.get_size()==Vector2i(1920,1080),"real creation image"):check(creation.save_png(capture_dir.path_join("1920x1080_creation.png"))==OK,"save creation")
	if not check(game.player.is_empty() and game.create_character("Демон_Длинный_Никнейм",2,"warrior","Рубеж — обзор интерфейса","f2p",928137).get("ok",false),"fresh actual world"):quit(1);return
	game.set_speed(0);await frames(6)
	check(game.npcs.size()==1000,"1000 actual NPCs")
	ui._close_modal()
	var tabs:Array=["city","hero","inventory","dungeon","tower","arena","boss","packs","shop","vip","ranking","guilds","auction","seasons","party","chat"]
	for res in [Vector2i(1920,1080),Vector2i(1600,900)]:
		resolution=res;root.size=res;label="%dx%d"%[res.x,res.y];await frames(6)
		check(root.size==res,"actual size "+label)
		for tab in tabs:
			if not await press(ui.nav_buttons.get(tab),"nav "+tab):continue
			check(ui.current_tab==tab and ui.nav_buttons[tab].button_pressed,"actual selected "+tab)
			await snapshot(tab)
		if await press(ui.nav_buttons.get("city"),"city secondary"):
			await subpage("calendar","calendar","Календарь")
			await press(ui.nav_buttons.get("city"),"city again")
			await subpage("chronicle","chronicle","Все записи")
		if await press(ui.nav_buttons.get("hero"),"hero secondary"):
			await subpage("collection","collection","Коллекции")
			await press(ui.nav_buttons.get("hero"),"hero again")
			await subpage("wardrobe","wardrobe","Облик и ауры")
			await press(ui.nav_buttons.get("hero"),"hero modal")
			if await press(find_button(ui.center,"Рассмотреть облик"),"actual portrait inspector"):
				check(is_instance_valid(ui.modal) and ui.modal.has_meta("visual_inspector"),"actual visual inspector")
				await snapshot("visual_inspector")
				await press(find_button(ui.modal,"Закрыть"),"close real inspector")
		if await press(ui.header_labels.get("rest_button"),"actual rest menu"):
			check(is_instance_valid(ui.modal) and ui.modal.has_meta("activity_rest_menu"),"actual rest modal")
			await snapshot("rest")
			await press(find_button(ui.modal,"Закрыть"),"close rest")
		if await press(ui.nav_buttons.get("auction"),"auction subtabs"):
			for caption in ["Выставить предмет","Мои лоты и ставки","История сделок","Торговые лоты"]:
				await subpage("auction","auction_"+caption,caption)
		if await press(ui.nav_buttons.get("arena"),"arena modes"):
			for mode in [2,5]:
				ui.arena_ui.mode=mode;ui._render_center();await snapshot("arena_%d"%mode)
			ui.arena_ui.mode=1
		if await press(ui.nav_buttons.get("guilds"),"guild directory"):
			if not game.guilds.is_empty():
				ui.guild_ui.public_guild_id=str(game.guilds.front()["id"]);ui._render_center();await snapshot("guild_public")
				ui.guild_ui.public_guild_id=""
		ui._profile(str(game.npcs[999].id))
		await snapshot("profile")
		for section in ["gear","career","identity","history"]:
			ui.profile_section=section;ui._render_center();await snapshot("profile_"+section)
		ui._show_actor_history("player");await snapshot("history")
		ui._show_actor_stats("player");await snapshot("stats")
		ui._open_battle_reports();await snapshot("battle_reports")
		ui.profile_section="overview"
	print("VISUAL_C05 ", "PASS" if failures==0 else "FAIL"," checks=",checks," clicks=",clicks," failures=",failures," originals=",image_count)
	quit(0 if failures==0 else 1)
