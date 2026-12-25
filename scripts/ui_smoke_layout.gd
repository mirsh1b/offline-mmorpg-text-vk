extends SceneTree

func _initialize()->void:
	call_deferred("run")

func find_button(node:Node,title:String)->Button:
	if node is Button and node.text==title:return node
	for c in node.get_children():
		var result=find_button(c,title)
		if result!=null:return result
	return null

func run()->void:
	root.size=Vector2i(1920,1080)
	var game=root.get_node("Game")
	game.save_enabled=false
	var ui=load("res://scenes/main.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	await process_frame
	print("CREATION root=",root.size," UI=",ui.size," shell=",ui.shell.size," shell_min=",ui.shell.get_combined_minimum_size()," name rect=",ui.name_input.get_global_rect())
	var name_rect=ui.name_input.get_global_rect()
	if name_rect.end.x>1920 or name_rect.end.y>1080:printerr("Creation field overflows")
	var create=find_button(ui,"ВОЙТИ В МИР")
	print("CREATE CTA rect=",create.get_global_rect() if create!=null else "missing")
	if create==null or create.get_global_rect().end.y>1080:printerr("CREATE CTA OVERFLOW")
	game.create_character("Герой_Длинный_Никнейм",3,"mage","Теневой Рубеж — длительное имя","medium",4007)
	game.set_speed(0)
	game.advance_minutes(15,false)
	ui._refresh_live()
	await process_frame
	await process_frame
	print("MAIN root=",root.size," UI=",ui.size," shell=",ui.shell.size," shell_min=",ui.shell.get_combined_minimum_size()," top=",ui.shell_top.get_global_rect()," nav=",ui.shell_nav.get_global_rect()," chat=",ui.shell_chat.get_global_rect())
	var overflows:Array[String]=[]
	for tab in ["city","hero","inventory","dungeon","tower","arena","boss","packs","shop","vip","ranking","guilds","auction","chronicle","chat","seasons","collection","wardrobe"]:
		ui._go(tab)
		await process_frame
		await process_frame
		var available=ui.center_scroll.size.x
		var minimum=ui.center.get_combined_minimum_size().x
		print("LAYOUT ",tab," width ",minimum," / ",available," height ",ui.center.get_combined_minimum_size().y," / ",ui.center_scroll.size.y," shell ",ui.shell.size.x)
		if minimum>available+4:overflows.append(tab)
	ui._go("dungeon")
	ui.selected_difficulty="normal"
	ui.manual_mode=true
	ui._battle_action("player_dungeon",[0,1])
	await process_frame
	await process_frame
	print("MANUAL LAYOUT center_min=",ui.center.get_combined_minimum_size()," viewport=",ui.center_scroll.size," tab=",ui.current_tab)
	var choice=find_button(ui,"Завершить автобоем")
	print("MANUAL CTA rect=",choice.get_global_rect() if choice!=null else "missing")
	if not game.manual_pending.is_empty():game.manual_forfeit()
	print("LAYOUT OVERFLOWS ",overflows)
	quit()
