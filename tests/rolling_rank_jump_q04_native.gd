extends "res://tests/beta11_native_visual_qa.gd"
## Real roster, same seeded world and actual inputs. Parent/candidate matching
## screenshots target the same canonical actor and exact leaderboard page.
var baseline:bool=false

func keypress(code:Key,unicode_value:int=0,ctrl:bool=false)->void:
	for down in [true,false]:
		var ev:=InputEventKey.new();ev.keycode=code;ev.unicode=unicode_value;ev.ctrl_pressed=ctrl;ev.pressed=down
		root.push_input(ev,true);await frames(2)

func page_exact(board:Array)->bool:
	var rows:Array=metanodes(ui.center,"rank_actor_id")
	var expected:int=mini(ui.RANK_PAGE_SIZE,board.size()-ui.ranking_page*ui.RANK_PAGE_SIZE)
	var ok:=check(rows.size()==expected,"real page row count "+str(expected))
	for i in rows.size():
		var rank:int=ui.ranking_page*ui.RANK_PAGE_SIZE+i+1
		var row:Control=rows[i]
		var actor:Dictionary=board[rank-1]
		var metrics:Array=metanodes(row,"rank_metric_key")
		if not check(row.get_meta("rank_actor_id")==actor["id"] and row.get_meta("rank_place")==rank and metrics.size()==1 and metrics[0].get_meta("rank_metric_key")==ui.ranking_by and metrics[0].text==ui.rankings_ui._metric_value(actor,ui.ranking_by) and find_button(row,"История")!=null and find_button(row,"Профиль")!=null,"exact canonical Elo/identity/actions rank "+str(rank)):ok=false
	return ok

func jump_field()->LineEdit:
	var nodes:Array=metanodes(ui.center,"rank_jump_input")
	return nodes[0] as LineEdit if nodes.size()==1 else null

func type_keys(field:LineEdit,values:Array,expected:String)->bool:
	if not check(is_instance_valid(field),"actual native entry control"):return false
	if not await _pointer_at(field):return false
	if not check(root.gui_get_focus_owner()==field,"actual pointer focuses field"):return false
	await keypress(KEY_A,0,true)
	for pair in values:await keypress(pair[0],pair[1])
	return check(field.text==expected,"real keyboard enters "+expected)

func anchor(id:String,rank:int)->Control:
	var nodes:Array=metanodes(ui.center,"rank_jump_anchor")
	if not check(nodes.size()==1 and nodes[0].get_meta("rank_jump_anchor")==id and nodes[0].get_meta("rank_place")==rank,"one exact native jump anchor "+id+" #"+str(rank)):return null
	var node:Control=nodes[0]
	check(ui.center_scroll.get_global_rect().encloses(node.get_global_rect()),"exact target fully visible without another scroll")
	return node

func candidate_routes(board:Array,own:int)->void:
	var field:=jump_field()
	if not check(is_instance_valid(field) and field.text==str(own) and field.tooltip_text.contains("полном рейтинге"),"own visible canonical exact place control"):return
	if not check(anchor(str(game.player["id"]),own)!=null,"own target anchor"):return
	var nick:LineEdit=find_input(ui.center,"Поиск по нику")
	if not await type_keys(nick,[[KEY_Q,81],[KEY_A,65]],"QA"):return
	if not await press(find_button(ui.center,"Найти"),"real nickname filter"):return
	var filtered:Array=metanodes(ui.center,"rank_actor_id")
	if not check(ui.ranking_query=="QA" and filtered.size()==1 and filtered[0].get_meta("rank_place")==own and filtered[0].get_meta("rank_actor_id")==game.player["id"],"filter retains canonical global rank, not filtered ordinal"):return
	field=jump_field()
	if not await type_keys(field,[[KEY_0,48]],"0"):return
	await keypress(KEY_ENTER)
	if not check(ui.ranking_query=="QA" and ui.ranking_page==0 and field.get_theme_color("font_color")==ui.RED and exact_label(ui.center,"1–1001 !")!=null,"invalid global rank shows range and retains current filter/page"):return
	if not await type_keys(field,[[KEY_5,53],[KEY_0,48],[KEY_0,48]],"500"):return
	await keypress(KEY_ENTER);await frames(6)
	var npc_id:String=str(board[499]["id"])
	if not check(ui.ranking_by=="rating" and ui.ranking_query.is_empty() and ui.ranking_page==31 and npc_id!=game.player["id"],"keyboard jump clears nick filter to exact full Elo page"):return
	page_exact(board)
	var selected:Control=anchor(npc_id,500)
	if not is_instance_valid(selected):return
	await _raw("03-direct-rival")
	if not await press(find_button(selected,"Профиль"),"actual precise rival profile"):return
	if not check(ui.current_tab=="profile" and ui.selected_profile==npc_id,"actual canonical actor profile opened"):return
	if not await press(find_button(ui.center,"‹ Рейтинг"),"return from exact rival profile"):return
	if not check(ui.current_tab=="ranking" and ui.ranking_page==31,"return retains precise leaderboard page"):return
	selected=anchor(npc_id,500)
	if not is_instance_valid(selected):return
	if not await press(find_button(selected,"История"),"actual precise rival arena history"):return
	if not check(ui.current_tab=="history" and ui.history_actor_id==npc_id and ui.history_filter=="arena","actual arena history of exact rival"):return
	if not await press(find_button(ui.center,"Профиль"),"actual return to rival profile"):return
	if not await press(find_button(ui.center,"‹ Рейтинг"),"actual return from rival history/profile"):return
	if not check(anchor(npc_id,500)!=null,"history route returns exact target/page"):return
	if not await press(find_button(ui.center,"Портреты"),"actual portrait view"):return
	var portrait:Control=anchor(npc_id,500)
	if not check(is_instance_valid(portrait) and portrait.get_meta("rank_portrait_actor_id")==npc_id,"exact same actor and rank in portrait mode"):return
	if not await press(find_button(ui.center,"Таблица"),"actual return to table view"):return
	if not check(anchor(npc_id,500)!=null,"table anchor retained after portrait toggle"):return
	if not await press(find_button(ui.center,"ГС"),"actual gear-score ranking"):return
	if not check(ui.ranking_by=="gear_score" and metanodes(ui.center,"rank_jump_anchor").is_empty() and jump_field().text.is_empty(),"new metric clears old Elo anchor, no invented rank"):return
	var gs_board:Array=game.leaderboard("gear_score",1001)
	field=jump_field()
	if not await type_keys(field,[[KEY_1,49],[KEY_0,48],[KEY_0,48],[KEY_1,49]],"1001"):return
	if not await press(find_button(ui.center,"Перейти"),"mouse jumps to actual last global place"):return
	page_exact(gs_board)
	check(anchor(str(gs_board[1000]["id"]),1001)!=null and ui.ranking_page==62,"last place exact, even on partial page")

func exercise(size:Vector2i)->void:
	await _resize(size)
	if not await _nav("ranking"):return
	if not await press(find_button(ui.center,"Арена"),"select actual career Elo"):return
	var board:Array=game.leaderboard("rating",1001)
	var own:int=0
	for i in board.size():
		if board[i]["id"]==game.player["id"]:own=i+1;break
	if not check(board.size()==1001 and own>0,"actual full canonical board and own rank "+str(own)):return
	await _raw("01-ranking")
	if not await press(find_button(ui.center,"Моё место"),"actual own rank jump"):return
	check(ui.ranking_query.is_empty() and ui.ranking_page==(own-1)/ui.RANK_PAGE_SIZE,"own exact canonical page")
	page_exact(board)
	var row:Control=null
	for candidate in metanodes(ui.center,"rank_actor_id"):
		if candidate.get_meta("rank_actor_id")==game.player["id"]:row=candidate;break
	if not check(is_instance_valid(row),"actual own row mounted"):return
	var clip:Rect2=ui.center_scroll.get_global_rect()
	print("RANK_NATIVE own=",own," page=",ui.ranking_page," row=",row.get_global_rect()," clip=",clip," fully_visible=",clip.encloses(row.get_global_rect()))
	await _raw("02-own-place")
	if not baseline:
		check(clip.encloses(row.get_global_rect()),"own jump fully reveals last row")
		await candidate_routes(board,own)

func _run()->void:
	Engine.max_fps=60
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
		if arg=="--baseline":baseline=true
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/") and capture_dir.is_absolute_path() and DisplayServer.get_name()!="headless" and DirAccess.make_dir_recursive_absolute(capture_dir)==OK,"isolated native display/profile"):
		quit(2);return
	game=root.get_node("Game")
	if not check(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null,"fresh standalone world"):
		quit(2);return
	game.save_enabled=false;game.set_process(false);game.activity_worker_count=1;game.save_path="user://q04_rank_isolated.save"
	if not check(game.create_character("QA Дозорный",0,"warrior","QA Рубеж","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual new solo NPC world"):
		quit(2);return
	game.set_speed(0);game.advance_minutes(30,false)
	root.borderless=true;root.position=Vector2i.ZERO;root.size=Vector2i(1920,1080)
	if not check(change_scene_to_file("res://scenes/main.tscn")==OK,"actual current Main"):
		quit(2);return
	await frames(8);ui=current_scene
	if is_instance_valid(ui.modal):ui._close_modal()
	var before:String=W.digest([game.player,game.npcs,game.activity_data,game.rng.state])
	for size in [Vector2i(1920,1080),Vector2i(1600,900)]:await exercise(size)
	check(before==W.digest([game.player,game.npcs,game.activity_data,game.rng.state]) and not FileAccess.file_exists(game.save_path),"navigation never alters score/history/NPCs/RNG/resources")
	check(image_count==(4 if baseline else 6),"matching native originals plus real direct rival frames")
	print("RANK_JUMP_Q04_NATIVE ","PASS" if failures==0 else "FAIL"," baseline=",baseline," checks=",checks," clicks=",clicks," failures=",failures," images=",image_count)
	quit(0 if failures==0 else 1)
