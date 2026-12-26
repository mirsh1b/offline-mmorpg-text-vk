extends SceneTree
# Real Godot layout and interaction QA. Run using an isolated XDG/user
# data directory; optional captures require a live renderer and are never
# manufactured from a headless viewport.
const Guild=preload("res://scripts/guilds.gd")
const VISITS=["city","hero","inventory","dungeon","tower","arena","boss","packs","shop","vip","ranking","guilds","auction","seasons","party","chat","chronicle","collection","wardrobe","profile","history","stats"]
var ui
var game
var failures:int=0
var checks:int=0
var capture_dir=""
var capture_size=""

func _initialize()->void:
	call_deferred("run")

func check(condition:bool,message:String)->void:
	checks+=1
	if not condition:
		failures+=1
		push_error(message)

func frames()->void:
	for i in range(3):await process_frame

func nodes_with_meta(node:Node,key:String)->Array:
	var out:Array=[]
	if node.has_meta(key):out.append(node)
	for child in node.get_children():out.append_array(nodes_with_meta(child,key))
	return out

func find_button(node:Node,title:String)->Button:
	if node is Button and node.text==title:return node
	for child in node.get_children():
		var found=find_button(child,title)
		if found!=null:return found
	return null

func find_input(node:Node,hint:String)->LineEdit:
	if node is LineEdit and node.placeholder_text==hint:return node
	for child in node.get_children():
		var found=find_input(child,hint)
		if found!=null:return found
	return null

func find_option(node:Node,item_text:String="")->OptionButton:
	if node is OptionButton and (item_text.is_empty() or (node.item_count>0 and node.get_item_text(0)==item_text)):return node
	for child in node.get_children():
		var found=find_option(child,item_text)
		if found!=null:return found
	return null

func visible_rows(key:String)->int:
	var count:int=0
	var clip:Rect2=ui.center_scroll.get_global_rect()
	for row in nodes_with_meta(ui.center,key):
		if not row is Control:continue
		var rect:Rect2=row.get_global_rect()
		if rect.position.y>=clip.position.y-2.0 and rect.end.y<=clip.end.y+2.0 and rect.position.x>=clip.position.x-2.0 and rect.end.x<=clip.end.x+2.0:count+=1
	return count

func layout(label:String)->void:
	await frames()
	var available:Vector2=ui.center_scroll.size
	var content:Vector2=ui.center.get_combined_minimum_size()
	check(content.x<=available.x+4,"horizontal overflow "+label+" "+str(content)+" / "+str(available))
	check(ui.center.get_child_count()>0,"empty UI "+label)
	for surface in [ui.shell_top,ui.shell_nav,ui.shell_chat]:
		if surface.visible:
			var r:Rect2=surface.get_global_rect()
			check(r.position.x>=-1 and r.end.x<=ui.size.x+1 and r.end.y<=ui.size.y+1,"shell overflows "+label)
	print("DENSE ",capture_size," ",label," width ",content.x,"/",available.x," height ",content.y,"/",available.y)
	await capture(label)

func capture(label:String)->void:
	if capture_dir.is_empty():return
	if DisplayServer.get_name()=="headless":
		check(false,"raw screenshot requires a live renderer")
		return
	await RenderingServer.frame_post_draw
	var image:Image=root.get_texture().get_image()
	check(image!=null and not image.is_empty(),"live frame unavailable")
	if image!=null and not image.is_empty():
		var path=capture_dir.path_join("rubezh_"+capture_size+"_"+label.validate_filename()+".png")
		check(image.save_png(path)==OK,"save raw live frame")
		print("DENSE_RAW_FRAME ",path," size=",image.get_size())

func check_catalog()->void:
	ui._go("guilds")
	await layout("guild_directory")
	var rows=nodes_with_meta(ui.center,"guild_directory_row")
	var shown=visible_rows("guild_directory_row")
	print("GUILD_ROWS default=",rows.size()," visible=",shown," world=",game.guilds.size())
	check(rows.size()==mini(game.guilds.size(),16),"directory page shows real 16 rows")
	check(shown>=mini(game.guilds.size(),13),"must expose at least 13 actual registry rows")
	for i in range(1,rows.size()):
		var first:Dictionary=Guild.get_guild(game,str(rows[i-1].get_meta("guild_directory_row")))
		var second:Dictionary=Guild.get_guild(game,str(rows[i].get_meta("guild_directory_row")))
		check(int(first.get("rating",1000))>=int(second.get("rating",1000)),"default rating sort")
	var search=find_input(ui.center,"Поиск: гильдия или глава")
	check(search!=null,"search field exists")
	var selected:Dictionary=game.guilds.back()
	if search!=null:
		search.text=str(selected.get("name",""));search.text_submitted.emit(search.text)
		await frames()
		var hits=nodes_with_meta(ui.center,"guild_directory_row")
		check(hits.any(func(r):return str(r.get_meta("guild_directory_row"))==str(selected.get("id",""))),"search reaches actual guild beyond visible page")
		var reset=find_button(ui.center,"Сброс")
		check(reset!=null,"clear filter exists")
		if reset!=null:reset.pressed.emit();await frames()
	var filter=find_option(ui.center,"Все гильдии")
	check(filter!=null,"admission filter")
	if filter!=null:
		filter.select(1);filter.item_selected.emit(1);await frames()
		for r in nodes_with_meta(ui.center,"guild_directory_row"):
			check(bool(Guild.get_guild(game,str(r.get_meta("guild_directory_row"))).get("open",false)),"open filter respects real state")
		filter=find_option(ui.center,"Все гильдии");filter.select(0);filter.item_selected.emit(0);await frames()
	var sort=find_option(ui.center,"По рейтингу")
	check(sort!=null,"directory sort")
	if sort!=null:
		sort.select(1);sort.item_selected.emit(1);await frames()
		var ordered=nodes_with_meta(ui.center,"guild_directory_row")
		for i in range(1,ordered.size()):
			check(int(Guild.get_guild(game,str(ordered[i-1].get_meta("guild_directory_row"))).get("level",1))>=int(Guild.get_guild(game,str(ordered[i].get_meta("guild_directory_row"))).get("level",1)),"actual guild level order")
		sort=find_option(ui.center,"По рейтингу");sort.select(0);sort.item_selected.emit(0);await frames()
	# User preference lives in its UI-only file, not the player save.
	if not ui.chat_expanded:ui.chat_toggle.pressed.emit();await frames()
	check(ui.chat_expanded and ui.chat_detail.visible,"chat opens")
	check(ui.shell_chat.size.y<=170,"compact chat remains small")
	var config=ConfigFile.new()
	check(config.load(ui.UI_PREFS_PATH)==OK and bool(config.get_value("layout","compact_chat",false)),"chat setting persisted")
	var open_rows=visible_rows("guild_directory_row")
	print("GUILD_ROWS expanded_chat=",open_rows," footer=",ui.shell_chat.size.y)
	check(open_rows>=mini(game.guilds.size(),12),"opened compact chat still permits 12 directory rows")
	ui.chat_toggle.pressed.emit();await frames()
	check(not ui.chat_expanded and not ui.chat_detail.visible,"chat collapses")
	check(ui.shell_chat.size.y<=42,"collapsed footer height")
	check(config.load(ui.UI_PREFS_PATH)==OK and not bool(config.get_value("layout","compact_chat",true)),"collapsed setting persisted")

func check_rank()->void:
	ui._go("ranking");ui.ranking_portraits=false;ui.ranking_query="";ui.ranking_page=0;ui._render_center()
	await layout("ranking_table")
	check(nodes_with_meta(ui.center,"rank_actor_id").size()==16,"dense ranking shows sixteen actual actors")
	check(visible_rows("rank_actor_id")>=15,"dense ranking rows visible")
	ui.ranking_page=62;ui._render_center();await frames()
	check(nodes_with_meta(ui.center,"rank_actor_id").size()==9,"last ranking page shows nine actors")
	var switch=find_button(ui.center,"Портреты")
	check(switch!=null,"portrait option retained")
	if switch!=null:switch.pressed.emit();await frames()
	check(ui.ranking_portraits,"portrait option switches")
	var table_button=find_button(ui.center,"Таблица")
	if table_button!=null:table_button.pressed.emit();await frames()
	ui.ranking_page=0;ui._render_center()

func check_members()->void:
	ui._go("guilds");await frames()
	var input=find_input(ui.center,"Название гильдии")
	var create=find_button(ui.center,"Основать · 200 зол.")
	check(input!=null and create!=null and not create.disabled,"real founder form")
	if input==null or create==null:return
	var before=int(game.player.get("gold",0));input.text="Орден Плотного Интерфейса";create.pressed.emit();await frames()
	var own=Guild.guild_of(game,game.player)
	check(not own.is_empty() and int(game.player.get("gold",0))==before-200,"actual founding charge and membership")
	if own.is_empty():return
	game.guild_set_recruit_policy(8,"balanced",true,1)
	var recruited:Array=[]
	for actor in game.npcs:
		if not str(actor.get("guild_id","")).is_empty():continue
		var id=str(actor.get("id",""))
		if game.guild_invite(id).get("ok",false) and Guild.accept_invite(game,actor,str(own["id"])).get("ok",false):recruited.append(id)
		if recruited.size()>=7:break
	check(recruited.size()==7,"real recruited seven NPCs")
	ui.guild_ui.section="members";ui._render_center();await layout("guild_members")
	var rows=nodes_with_meta(ui.center,"guild_member_row")
	check(rows.size()==recruited.size()+1,"actual roster rows")
	for r in rows:
		var id=str(r.get_meta("guild_member_row"))
		if id=="player":continue
		var option=find_option(r);var assign=find_button(r,"Ранг")
		check(option!=null and assign!=null,"manager controls visible")
		if option!=null and assign!=null:
			option.select(3);assign.pressed.emit();await frames()
			check(str(game.get_actor(id).get("guild_rank",""))=="officer","actual promotion via roster control")
		break
	for section in ["recruit","raid","war","treasury","log"]:
		ui.guild_ui.section=section;ui._render_center();await layout("guild_"+section)
	ui.guild_ui.section="war";ui.guild_ui.mass_mode=true;ui._render_center();await layout("guild_mass_war");ui.guild_ui.mass_mode=false
	ui.guild_ui.section="treasury";ui._render_center();await frames()
	var deposit=find_button(ui.center,"Внести в казну")
	if deposit!=null and not deposit.disabled:
		before=int(game.player.get("gold",0));var treasury=int(own.get("treasury",0))
		deposit.pressed.emit();await frames()
		check(int(game.player.get("gold",0))<before and int(own.get("treasury",0))>treasury,"actual deposit via control")

func run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
	root.size=Vector2i(1920,1080)
	game=root.get_node("Game");game.save_enabled=false
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames()
	capture_size="1920x1080";await capture("creation")
	game.create_character("Демон_Длинный_Никнейм",2,"berserker","Рубеж — QA плотности интерфейса","f2p",5193781)
	game.set_speed(0)
	for i in range(8):
		if game.guilds.size()>=16:break
		game.advance_minutes(15,false)
	await frames()
	check(game.guilds.size()>=16,"actual registry populated")
	ui.chat_expanded=false;ui._sync_compact_chat()
	await check_catalog()
	await check_rank()
	for resolution in [Vector2i(1920,1080),Vector2i(2560,1440)]:
		root.size=resolution;capture_size="%dx%d"%[resolution.x,resolution.y]
		await frames()
		ui.selected_profile=str(game.npcs[999].get("id",""));ui.history_actor_id="player";ui.stats_actor_id="player"
		for tab in VISITS:
			ui._go(tab);await layout(tab)
		ui._go("profile")
		for section in ["overview","gear","career","identity","history"]:
			ui.profile_section=section;ui._render_center();await layout("profile_"+section)
		ui.profile_section="overview"
		ui._go("guilds");await frames()
		check(visible_rows("guild_directory_row")>=mini(game.guilds.size(),13),"guild directory visible in "+capture_size)
	# Exercise actions once on the same real world. Subsections checked at 1440,
	# then additional 1080 layout without replaying transactions.
	await check_members()
	root.size=Vector2i(1920,1080);capture_size="1920x1080";ui._go("guilds")
	for section in ["members","recruit","raid","war","treasury","log"]:
		ui.guild_ui.section=section;ui._render_center();await layout("guild_"+section)
	ui._go("dungeon");ui.manual_mode=true
	ui._battle_action("player_dungeon",[0,1]);await frames()
	check(ui.current_tab=="manual","real manual battle view")
	await layout("manual")
	var auto=find_button(ui.center,"Завершить автобоем")
	check(auto!=null and auto.get_global_rect().end.y<=ui.center_scroll.get_global_rect().end.y+2,"manual auto control visible")
	if auto!=null and not auto.disabled:auto.pressed.emit();await frames()
	check(game.manual_pending.is_empty(),"real battle finalized")
	await layout("battle")
	if ui._has_scoreboard(ui.battle_result):ui._show_scoreboard(ui.battle_result);await layout("scoreboard")
	print("DENSE UI QA ", "PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
