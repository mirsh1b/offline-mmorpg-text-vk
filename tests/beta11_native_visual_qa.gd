extends "res://tests/beta10_visual_c05_native.gd"
## Fresh native Main at three actual window sizes. Reuse earlier check helpers,
## never modify or run the historical broad baseline. All routes under test are
## clicked via Godot Viewport input; canonical fixture content is explicitly
## marked and isolated. The final candidate requires the real renderer.
const B11Party=preload("res://scripts/parties.gd")
const B11Economy=preload("res://scripts/economy.gd")
const B11Scheduler=preload("res://scripts/activity_scheduler.gd")
var source_sha:=""
var party_id:=""

func _show_in_scroll(control:Control)->void:
	var ancestor:Node=control.get_parent()
	# Creation can have its own ScrollContainer; the old helper assumed a
	# mounted shell and failed for pre-character controls.
	while is_instance_valid(ancestor):
		if ancestor is ScrollContainer:
			ancestor.ensure_control_visible(control);await frames(2)
		ancestor=ancestor.get_parent()

func _pointer_at(control:Control)->bool:
	if not is_instance_valid(control) or not control.is_visible_in_tree():return false
	await _show_in_scroll(control)
	if not is_instance_valid(control):return false
	var box:Rect2=control.get_global_rect()
	if not check(box.size.x>1 and box.size.y>1 and root.get_visible_rect().has_point(box.get_center()),"actual pointer inside logical viewport "+str(box)):return false
	var at:Vector2=box.get_center()
	var motion:=InputEventMouseMotion.new();motion.position=at;motion.global_position=at;root.push_input(motion,true)
	await frames(1)
	for down in [true,false]:
		var ev:=InputEventMouseButton.new();ev.button_index=MOUSE_BUTTON_LEFT;ev.pressed=down;ev.position=at;ev.global_position=at
		root.push_input(ev,true);await frames(1)
	await frames(2)
	return true

func press(button:Button,desc:String)->bool:
	if not check(is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled,"actual enabled control "+desc):return false
	var count:=[0]
	button.pressed.connect(func():count[0]+=1,CONNECT_ONE_SHOT)
	var hit:bool=await _pointer_at(button)
	if hit and count[0]==1:clicks+=1
	print("B11_POINTER ",label," ",desc," dispatch=",count[0])
	return check(hit and count[0]==1,"exactly one real viewport pointer dispatch "+desc)

func _control_meta(node:Node,key:String)->Control:
	if node is Control and node.has_meta(key) and node.is_visible_in_tree():return node
	for c in node.get_children():
		var found:Control=_control_meta(c,key)
		if found!=null:return found
	return null

func _enter_field(field:LineEdit,value:String)->bool:
	if not check(is_instance_valid(field),"actual name field exists"):return false
	if not await _pointer_at(field):return false
	if not check(root.gui_get_focus_owner()==field,"actual pointer focuses text control"):return false
	# Enter through the actual native control (not Game.create_character).
	# Explicit assignment + native signal makes the fixture deterministic;
	# the player's selection/submission itself must be a viewport pointer.
	field.text=value;field.text_changed.emit(value)
	return check(field.text==value,"entered actual text field "+value)

func _resize(size:Vector2i)->void:
	resolution=size;root.size=size;label="%dx%d"%[size.x,size.y];await frames(6)
	check(root.size==size,"actual native root "+label+" logical="+str(root.get_visible_rect().size))

func _raw(name:String)->void:
	await frames(4);await RenderingServer.frame_post_draw
	var img:Image=root.get_texture().get_image()
	if not check(img!=null and not img.is_empty() and img.get_size()==resolution,"original native viewport "+name):return
	var path:String=capture_dir.path_join(label+"_"+name.validate_filename()+".png")
	if check(img.save_png(path)==OK,"save unedited original "+name):image_count+=1;print("B11_RAW ",path," size=",img.get_size())

func _creation()->bool:
	for size in [Vector2i(1920,1080),Vector2i(1600,900),Vector2i(1024,768)]:
		await _resize(size)
		await _raw("creation")
	if not check(game.player.is_empty() and is_instance_valid(ui.name_input) and is_instance_valid(ui.server_input),"actual fresh character selection at 1024x768"):return false
	if not await _enter_field(ui.name_input,"QA_B11_Hero"):return false
	if not await _enter_field(ui.server_input,"QA B11 Frontier"):return false
	if not await press(ui.class_buttons.get("warrior"),"select actual Warrior class"):return false
	check(ui.selected_class=="warrior" and ui.class_buttons["warrior"].button_pressed,"actual class selection retained")
	if not await press(find_button(ui,"›"),"cycle real avatar"):return false
	var chosen_avatar:int=ui.selected_avatar
	await _raw("creation_selected")
	if not await press(find_button(ui,"ВОЙТИ В МИР"),"actual create button at 1024x768"):return false
	for i in 900:
		if not game.player.is_empty() and game.npcs.size()==1000 and is_instance_valid(ui.center):break
		await process_frame
	var ready:bool=check(not game.player.is_empty() and game.npcs.size()==1000 and is_instance_valid(ui.center),"1024x768 actual world entered with 1000 NPCs")
	if not ready:return false
	check(game.player.get("nick")=="QA_B11_Hero" and game.server_name=="QA B11 Frontier" and game.player.get("class_id")=="warrior" and int(game.player.get("avatar",-1))==chosen_avatar and game.player.get("budget_mode")=="f2p","actual identity/class/avatar/F2P persisted")
	check(FileAccess.file_exists(game.save_path),"actual new fixture save committed to isolated namespace")
	game.save_enabled=false
	if is_instance_valid(ui.modal):ui._close_modal()
	await frames(6)
	var pause:Button=ui.header_labels.get("speed_0")
	if not await press(pause,"1024x768 actual pause action"):return false
	check(game.time_scale==0,"actual pause selected")
	await _raw("new_world_city")
	return true

func _inventory_fixture()->void:
	# Authentic production item generator/ownership, deliberately synthetic
	# fixture contents at level 1, no reward simulation or user's save.
	var rng:=RandomNumberGenerator.new();rng.seed=314817
	for rarity in 6:
		var weights:Array=[0,0,0,0,0,0];weights[rarity]=100
		for slot in ["weapon","chest"]:
			var item:Dictionary=B11Economy.generate_item(1,weights,rng,"Изолированная QA Beta11",slot,"warrior")
			if not check(int(item.get("rarity",-1))==rarity and item.get("slot")==slot,"real generated item fixture "+slot+" tier "+str(rarity)):continue
			B11Economy._assign_owned_id(game.player,item);game.player["inventory"].append(item)

func _inventory_detail()->void:
	var nodes:Array=metanodes(ui.center,"inventory_item_id")
	if not check(nodes.size()>=2,"actual owned inventory rows visible"):return
	var target:Control=nodes[1]
	var id:String=str(target.get_meta("inventory_item_id"))
	if await press(target as Button,"inspect exact actual owned item"):
		check(ui.selected_item==id and game.player["inventory"].filter(func(i):return str(i.get("id",""))==id).size()==1,"actual selected owned unique ID")
		await snapshot("inventory_detail")

func _nav(tab_id:String)->bool:
	return await press(ui.nav_buttons.get(tab_id),"nav "+tab_id) and check(ui.current_tab==tab_id and ui.nav_buttons[tab_id].button_pressed,"actual selected "+tab_id)

func _open_in_center(tab_id:String,title:String,name:String,whole_shell:bool=false)->bool:
	if not await press(find_button(ui if whole_shell else ui.center,title),"open "+name):return false
	if not check(ui.current_tab==tab_id,"actual route "+name):return false
	await snapshot(name);return true

func _profile_journey()->void:
	if not await _nav("guilds"):return
	var rows:Array=metanodes(ui.center,"guild_directory_row")
	if not check(not rows.is_empty(),"actual guild rows"):return
	var actual:Array=game.guilds.filter(func(g):return str(g.get("id",""))==str(rows[0].get_meta("guild_directory_row")))
	if not check(actual.size()==1,"real unique listed guild"):return
	var guild:Dictionary=actual[0]
	if await _open_in_center("guilds","Открыть состав","guild_public"):
		check(ui.guild_ui.public_guild_id==str(guild.get("id","")),"actual guild identity selected")
		check_guild_public(guild)
		var member:Control=_control_meta(ui.center,"guild_public_actor_id")
		if check(member!=null,"actual member profile control"):
			var id:String=str(member.get_meta("guild_public_actor_id"))
			if await press(member as Button,"open real guild member profile"):
				check(ui.current_tab=="profile" and ui.selected_profile==id and not game.get_actor(id).is_empty(),"real actor profile route")
				for pair in [["overview","Обзор"],["gear","Экипировка и сравнение"],["career","Карьера и бюджет"],["identity","Личность и активность"],["history","История боёв"]]:
					if await press(find_button(ui.center,pair[1]),"actual profile "+pair[0]):
						check(ui.profile_section==pair[0],"actual profile subsection "+pair[0]);await snapshot("profile_"+pair[0])
				await _open_in_center("history","Вся история игрока","history")
	# Return through visible navigation; remove no domain state and don't
	# rely on direct profile calls or UI mode assignment.
	if await _nav("guilds") and not str(ui.guild_ui.public_guild_id).is_empty():
		await press(find_button(ui.center,"‹ Реестр"),"return to actual guild catalogue")

func _resolution_journey(size:Vector2i)->void:
	await _resize(size)
	var tabs:Array=["city","hero","inventory","dungeon","tower","arena","boss","packs","shop","donation","vip","ranking","guilds","auction","seasons","party","chat"]
	for tab in tabs:
		if not await _nav(tab):continue
		await snapshot(tab)
		match tab:
			"shop":check(metanodes(ui.center,"premium_crystal_offer").is_empty(),"gold shop excludes donor packs")
			"donation":check_donation()
			"packs":await check_pack()
			"guilds":
				check_guild_catalog()
				var directory:Array=metanodes(ui.center,"guild_directory_row")
				var clip:Rect2=ui.center_scroll.get_global_rect()
				var fully_visible:int=directory.filter(func(r):return r.get_global_rect().position.y>=clip.position.y and r.get_global_rect().end.y<=clip.end.y).size()
				check(fully_visible>=mini(8,directory.size()),"native compact guild catalogue visibility "+str(fully_visible))
			"inventory":await _inventory_detail()
			"ranking":
				var own:Control=_control_meta(ui.center,"ranking_own_place")
				var board:Array=game.leaderboard(ui.ranking_by,game.npcs.size()+1)
				var rank:int=0
				for i in board.size():
					if str(board[i].get("id",""))=="player":rank=i+1;break
				check(own!=null and rank>0 and int(own.get_meta("ranking_own_place"))==rank,"actual player's place from real leaderboard")
			"chat":check(ui.chat_ui.selected_context.is_empty() and ui.chat_ui._options().is_empty(),"no anonymous reply in actual initial chat")
	if await _nav("donation"):
		if await _open_in_center("vip","Зал VIP","donation_linked_vip"):
			await _open_in_center("wardrobe","Косметические награды","vip_linked_wardrobe")
	if await _nav("city"):
		await _open_in_center("calendar","Календарь","calendar")
		if await _nav("city"):
			await _open_in_center("chronicle","Все записи","chronicle",true)
	if await _nav("hero"):
		await _open_in_center("collection","Коллекции","collection")
		if await _nav("hero"):await _open_in_center("wardrobe","Облик и ауры","wardrobe")
		if await _nav("hero") and await press(find_button(ui.center,"Рассмотреть облик"),"actual visual inspector"):
			check(is_instance_valid(ui.modal) and ui.modal.has_meta("visual_inspector"),"actual inspector modal");await snapshot("visual_inspector")
			await press(find_button(ui.modal,"Закрыть"),"close actual visual inspector")
		if await _nav("hero") and await _open_in_center("stats","Статистика боёв","stats"):
			await _open_in_center("battle_reports","Отчёты и повторы","battle_reports")
	if await press(ui.header_labels.get("rest_button"),"actual rest menu"):
		check(is_instance_valid(ui.modal) and ui.modal.has_meta("activity_rest_menu"),"actual rest modal")
		await snapshot("rest");await press(find_button(ui.modal,"Закрыть"),"close actual rest menu")
	if await _nav("auction"):
		for caption in ["Выставить предмет","Мои лоты и ставки","История сделок","Торговые лоты"]:
			await _open_in_center("auction",caption,"auction_"+caption)
	if await _nav("arena"):
		for pair in [[2,"2×2 · пара"],[5,"5×5 · команда"],[1,"1×1 · личный рейтинг"]]:
			if await press(find_button(ui.center,pair[1]),"actual arena mode "+str(pair[0])):
				check(ui.arena_ui.mode==pair[0],"actual arena mode selected");await snapshot("arena_"+str(pair[0]))
	await _profile_journey()

func _party_journey()->void:
	if not await _nav("party"):return
	var btn:Control=_control_meta(ui.center,"party_create_submit")
	if not await press(btn as Button,"actual found party creation button"):return
	var job_id:String=str(game.activity_status("player").get("active",{}).get("job_id",""))
	if not check(not job_id.is_empty(),"actual reserved group creation"):return
	for i in 12:
		if B11Scheduler.job(game,job_id).is_empty():break
		var due:int=B11Scheduler.next_due_ms(game)
		if due<0 or not game.activity_process_due_until(due).get("ok",false):break
		await frames(2)
	var p:Dictionary=B11Party.party_of(game,game.player)
	if not check(not p.is_empty() and p.get("members",[]).has("player") and game.activity_data.get("receipts",[]).filter(func(r):return r.get("id")==job_id).size()==1,"actual canonical party receipt and member identity"):return
	party_id=str(p.get("id",""));ui._render_center();await snapshot("party_members_actual")

func _finish()->void:
	if is_instance_valid(game):game.save_enabled=false
	print("B11_NATIVE ","PASS" if failures==0 else "FAIL"," checks=",checks," clicks=",clicks," failures=",failures," originals=",image_count," source=",source_sha)
	quit(0 if failures==0 else 1)

func _run()->void:
	Engine.max_fps=60
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
		if arg.begins_with("--source-sha="):source_sha=arg.trim_prefix("--source-sha=")
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var expected:String=OS.get_environment("RUBEZH_B11_QA_XDG").simplify_path()
	if not check(expected.is_absolute_path() and expected==xdg and ProjectSettings.globalize_path("user://").simplify_path().begins_with(expected.trim_suffix("/")+"/") and capture_dir.is_absolute_path(),"explicit isolated native save namespace and capture directory"):_finish();return
	if not check(DisplayServer.get_name()!="headless" and source_sha.length()==40 and DirAccess.make_dir_recursive_absolute(capture_dir)==OK,"real renderer, exact source pin and output"):_finish();return
	game=root.get_node_or_null("Game")
	if not check(game!=null and game.player.is_empty() and root.get_node_or_null("CoopSession")==null and not FileAccess.file_exists(game.save_path),"fresh actual solo Game, no existing save"):_finish();return
	game.set_process(false);game.activity_worker_count=1;game.save_path="user://beta11_isolated_native.save"
	root.borderless=true;root.position=Vector2i.ZERO;root.size=Vector2i(1920,1080)
	if not check(change_scene_to_file("res://scenes/main.tscn")==OK,"actual current Main scene"):_finish();return
	await frames(8);ui=current_scene
	if not check(ui!=null and not FileAccess.file_exists(game.save_path),"actual Main creation scene ready") or not await _creation():_finish();return
	_inventory_fixture()
	for size in [Vector2i(1920,1080),Vector2i(1600,900)]:await _resolution_journey(size)
	await _resize(Vector2i(1920,1080));await _party_journey()
	check(image_count>=60 and clicks>=60,"broad actual visual coverage, no placeholder snapshots")
	_finish()
