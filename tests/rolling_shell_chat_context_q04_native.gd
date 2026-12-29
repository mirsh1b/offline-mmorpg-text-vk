extends "res://tests/beta11_native_visual_qa.gd"
## Actual solo world advances naturally to genuine stored NPC chat. No
## injected dialogue, no NPC rule modifications, no replies or live save.

func source_title(msg:Dictionary)->String:
	return "Ответ: %s · Мир · %s"%[str(msg["nick"]),ui._short_time(float(msg["time"]))]

func check_selected(msg:Dictionary,visible:bool)->void:
	var c=ui.chat_ui;var words:String=str(msg["text"])
	check(c.selected_context==msg and c.selected_target==msg["actor_id"] and msg in c._entries(),"actual exact currently visible source and NPC identity")
	check(c.compact_context.text==source_title(msg)+" · "+words.replace("\r"," ").replace("\n"," ") and c.compact_context.tooltip_text==source_title(msg)+"\n"+words,"compact complete actual source preview and exact public hover")
	check(c.compact_context.autowrap_mode==TextServer.AUTOWRAP_OFF and c.compact_context.text_overrun_behavior==TextServer.OVERRUN_TRIM_ELLIPSIS,"compact preview stays one line")
	check(c.compact_clear.visible and c.compact_context.get_theme_color("font_color")==c.TEAL,"explicit active context and clear control")
	var matching:Array=c.context_refs.keys().filter(func(k):return c.context_refs[k]==msg)
	var highlighted:Array=Array(c.rich.text.split("\n")).filter(func(line):return line.contains("[bgcolor=#263b45]"))
	check(matching.size()==1 and highlighted.size()==1 and highlighted[0].contains("[url="+str(matching[0])+"]") and highlighted[0].contains(ui._escape(words)),"one exact real source marked, not every message by actor")
	if visible:
		var idx:int=int(str(matching[0]).trim_prefix("msg_"))
		var scroll:VScrollBar=c.rich.get_v_scroll_bar()
		var offset:float=c.rich.get_paragraph_offset(idx)
		print("CHAT_SOURCE_SCROLL source=",idx," offset=",offset," scroll=",scroll.value," rich=",c.rich.size)
		check(offset-scroll.value>=-2 and offset-scroll.value<=c.rich.size.y-5,"exact selected paragraph remains in visible compact history")
		check(c.compact_context.is_visible_in_tree() and c.compact_clear.is_visible_in_tree() and ui.shell_chat.get_global_rect().encloses(c.compact_clear.get_global_rect()),"visible compact context and clear action fully fit")

func check_cleared()->void:
	var c=ui.chat_ui
	check(c.selected_context.is_empty() and c.selected_target.is_empty() and c.compact_context.tooltip_text.is_empty() and not c.compact_clear.visible and not c.rich.text.contains("[bgcolor=#263b45]"),"clear removes old target, preview tooltip and marker")
	check(c._options().is_empty(),"no stale actions after deselection")
	if c.rich.is_visible_in_tree():
		var scroll:VScrollBar=c.rich.get_v_scroll_bar()
		check(scroll.max_value-scroll.page-scroll.value<=3,"clearing returns to latest compact messages")

func click_compact_source()->Dictionary:
	var r:RichTextLabel=ui.chat_ui.rich
	var refs:Dictionary=ui.chat_ui.context_refs.duplicate(true)
	if not check(r.is_visible_in_tree() and refs.size()>=2 and r.get_line_count()>=2,"actual populated visible compact RichTextLabel"):return {}
	await frames(3)
	var last:int=r.get_line_count()-1
	var scroll:VScrollBar=r.get_v_scroll_bar()
	var y:float=clampf(r.get_line_offset(last)-scroll.value+8,8,r.size.y-8)
	var p:Vector2=r.get_global_rect().position+Vector2(110,y)
	var received:Array=[];r.meta_clicked.connect(func(meta):received.append(str(meta)),CONNECT_ONE_SHOT)
	var motion:=InputEventMouseMotion.new();motion.position=p;motion.global_position=p;root.push_input(motion,true);await frames(1)
	for down in [true,false]:
		var ev:=InputEventMouseButton.new();ev.button_index=MOUSE_BUTTON_LEFT;ev.pressed=down;ev.position=p;ev.global_position=p;root.push_input(ev,true);await frames(1)
	await frames(3)
	print("CHAT_ACTUAL_META clicks=",received," position=",p," last_line=",last," scroll=",scroll.value)
	if not check(received.size()==1 and refs.has(received[0]),"one real native compact message link dispatch"):return {}
	clicks+=1
	return refs[received[0]]

func full_message_row(msg:Dictionary)->Control:
	for row in metanodes(ui.center,"social_chat_row"):
		if row.get_meta("social_chat_row")==msg["actor_id"] and contains_text(row,str(msg["text"])):return row
	return null

func exercise(size:Vector2i)->void:
	await _resize(size)
	if not await _nav("city"):return
	if not ui.chat_expanded:
		if not await press(ui.chat_toggle,"actual compact chat reveal"):return
	if not await press(ui.chat_ui.compact_tabs["Мир"],"actual public channel"):return
	check_cleared()
	var msg:=await click_compact_source()
	if msg.is_empty():return
	check(msg in game.chat and not str(msg.get("actor_id","")).is_empty() and not game.get_actor(str(msg["actor_id"])).is_empty(),"actual source from natural world simulation, no synthetic message")
	check_selected(msg,true);await _raw("01-compact-exact-source")
	if not await press(ui.chat_ui.compact_clear,"actual compact clear choice"):return
	check_cleared()
	if not await _nav("chat"):return
	var entries:Array=ui.chat_ui._entries()
	var mounted:Array=entries.slice(maxi(0,entries.size()-ui.chat_ui.HISTORY_PAGE_SIZE),entries.size())
	var chosen:Dictionary={}
	for source in mounted:
		if source!=msg and not str(source.get("actor_id","")).is_empty() and not game.get_actor(str(source["actor_id"])).is_empty():chosen=source;break
	if not check(not chosen.is_empty(),"second actual earlier NPC source"):return
	var original_row:Control=full_message_row(chosen)
	if not await press(find_button(original_row,"Действия"),"actual earlier full-chat source"):return
	check_selected(chosen,false)
	var visible_row:Control=full_message_row(chosen)
	check(is_instance_valid(visible_row) and contains_text(visible_row,"ВЫБРАНО") and exact_label(ui.center,source_title(chosen))!=null and exact_label(ui.center,str(chosen["text"]))!=null,"full selected marker and exact channel/time/source in context")
	await _raw("02-full-exact-source")
	if not await _nav("city"):return
	check_selected(chosen,true);await _raw("03-compact-earlier-source")
	if not await _nav("chat"):return
	if not await press(find_button(ui.center,"Сбросить выбор"),"actual full clear choice"):return
	check_cleared()
	if not await press(ui.chat_ui.full_tabs["Гильдия"],"actual unaffiliated private channel"):return
	check(ui.chat_ui.channel=="Гильдия" and ui.chat_ui._entries().is_empty() and ui.chat_ui.selected_context.is_empty() and ui.chat_ui.compact_context.tooltip_text.is_empty() and not ui.chat_ui.compact_clear.visible,"no previous public/private source revived")

func _run()->void:
	Engine.max_fps=60
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/") and capture_dir.is_absolute_path() and DisplayServer.get_name()!="headless" and DirAccess.make_dir_recursive_absolute(capture_dir)==OK,"isolated native display/profile"):
		quit(1);return
	game=root.get_node("Game")
	if not check(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null,"fresh standalone world"):
		quit(1);return
	game.save_enabled=false;game.set_process(false);game.activity_worker_count=1;game.save_path="user://q04_chat_isolated.save"
	if not check(game.create_character("QA Дозорный",0,"warrior","QA Рубеж","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual new solo NPC world"):
		quit(1);return
	game.set_speed(0)
	for step in range(3):
		game.advance_minutes(10,false)
		var real:Array=game.chat.filter(func(r):return r.get("channel")=="Мир" and not str(r.get("actor_id","")).is_empty() and not game.get_actor(str(r["actor_id"])).is_empty())
		if real.size()>=5:break
	var actual_public:Array=game.chat.filter(func(r):return r.get("channel")=="Мир" and not str(r.get("actor_id","")).is_empty() and not game.get_actor(str(r["actor_id"])).is_empty())
	if not check(actual_public.size()>=5 and game.time_min>0,"natural world generated real NPC source rows without injected dialogue"):
		quit(1);return
	print("CHAT_NATURAL rows=",actual_public.size()," game_minutes=",game.time_min)
	root.borderless=true;root.position=Vector2i.ZERO;root.size=Vector2i(1920,1080)
	if not check(change_scene_to_file("res://scenes/main.tscn")==OK,"actual current Main"):
		quit(1);return
	await frames(8);ui=current_scene
	if is_instance_valid(ui.modal):ui._close_modal()
	var before:String=W.digest([game.player,game.chat,game.activity_data,game.rng.state])
	for size in [Vector2i(1920,1080),Vector2i(1600,900)]:await exercise(size)
	check(before==W.digest([game.player,game.chat,game.activity_data,game.rng.state]) and not FileAccess.file_exists(game.save_path),"navigation never invents chat, changes NPC/actor, spends resources or writes a save")
	check(image_count==6,"six actual native screenshots")
	print("ROLLING_SHELL_CHAT_Q04_NATIVE ","PASS" if failures==0 else "FAIL"," checks=",checks," clicks=",clicks," failures=",failures," images=",image_count)
	quit(0 if failures==0 else 1)
