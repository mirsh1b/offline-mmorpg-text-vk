extends "res://tests/beta11_native_visual_qa.gd"
## Matching parent/candidate actual natural world at both resolutions, same
## previously selected message ID/time/context. No fabricated rows or captures.
var baseline:bool=false
var target:Dictionary={}
const PROOF="user://q04_goal_chat_native_source.bin"

func old_goal(row:Dictionary)->bool:
	return row.get("channel")=="Мир" and row.get("context",{}).get("kind")=="plan" and str(row.get("text","")).begins_with("Моя текущая цель: ")
func row_control(msg:Dictionary)->Control:
	for row in metanodes(ui.center,"social_chat_row"):
		if row.get_meta("social_chat_row")==msg["actor_id"] and contains_text(row,str(msg["text"])):return row
	return null
func exercise(size:Vector2i)->void:
	await _resize(size)
	if not await _nav("chat"):return
	var entries:Array=ui.chat_ui._entries()
	var mounted:Array=entries.slice(maxi(0,entries.size()-ui.chat_ui.HISTORY_PAGE_SIZE),entries.size())
	if target.is_empty() and baseline:
		for row in mounted:
			if old_goal(row):target=row.duplicate(true);break
		if not check(not target.is_empty(),"actual natural parent goal source in visible history"):return
		var out:=FileAccess.open(PROOF,FileAccess.WRITE)
		if not check(out!=null,"save exact prior source for matching comparison"):return
		out.store_var(target,false);out.close()
	var exact:Dictionary={}
	for row in mounted:
		if row.get("actor_id")==target.get("actor_id") and row.get("time")==target.get("time") and row.get("thread_id")==target.get("thread_id") and row.get("context")==target.get("context"):exact=row;break
	if not check(not exact.is_empty() and exact in game.chat and not game.get_actor(str(exact["actor_id"])).is_empty(),"same actual source actor/time/thread/context in matching world"):return
	var row:=row_control(exact)
	if not check(is_instance_valid(row),"actual mounted source row"):return
	if not await press(find_button(row,"Действия"),"actual source action"):return
	check(ui.chat_ui.selected_context==exact and ui.chat_ui.selected_target==exact["actor_id"] and exact_label(ui.center,str(exact["text"]))!=null,"exact selected actual source displayed")
	var options:Array=ui.chat_ui._options()
	check(options.any(func(o):return o.get("id")=="season") and not options.any(func(o):return o.get("id") in ["loot","congrats"]),"actual plan context offers related season question, no false find/win")
	check(find_button(ui.center,"Какая цель на сезон?")!=null,"real related native player action")
	if not baseline:
		var original:String=str(target["text"]).trim_prefix("Моя текущая цель: ").trim_suffix(".")
		check(exact["text"]!=target["text"] and str(exact["text"]).contains(original) and str(exact["text"]).contains("ур."),"same true goal with actual progress wording")
	print("GOAL_CHAT_NATIVE source=",exact.get("nick")," : ",exact.get("text")," thread=",exact.get("thread_id"))
	await _raw("01-goal-dialogue")
func _run()->void:
	Engine.max_fps=60
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
		if arg=="--baseline":baseline=true
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/") and capture_dir.is_absolute_path() and DisplayServer.get_name()!="headless" and DirAccess.make_dir_recursive_absolute(capture_dir)==OK,"isolated native display/profile"):
		quit(2);return
	if not baseline:
		var input:=FileAccess.open(PROOF,FileAccess.READ)
		if not check(input!=null,"matching actual parent source exists"):quit(2);return
		target=input.get_var(false);input.close()
	game=root.get_node("Game")
	if not check(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null,"fresh standalone world"):
		quit(2);return
	game.save_enabled=false;game.set_process(false);game.activity_worker_count=1;game.save_path="user://q04_goal_chat_isolated.save"
	if not check(game.create_character("QA Дозорный",0,"warrior","QA Рубеж","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual new solo NPC world"):
		quit(2);return
	game.set_speed(0);game.advance_minutes(10,false)
	var actual:Array=game.chat.filter(func(row):return row.get("channel")=="Мир" and not str(row.get("actor_id","")).is_empty() and not game.get_actor(str(row["actor_id"])).is_empty())
	check(actual.size()>=5 and game.time_min==10.0,"actual natural stored world rows")
	root.borderless=true;root.position=Vector2i.ZERO;root.size=Vector2i(1920,1080)
	if not check(change_scene_to_file("res://scenes/main.tscn")==OK,"actual current Main"):
		quit(2);return
	await frames(8);ui=current_scene
	if is_instance_valid(ui.modal):ui._close_modal()
	var before:String=W.digest([game.player,game.chat,game.activity_data,game.rng.state])
	for size in [Vector2i(1920,1080),Vector2i(1600,900)]:await exercise(size)
	check(before==W.digest([game.player,game.chat,game.activity_data,game.rng.state]) and not FileAccess.file_exists(game.save_path),"navigation never invents chat, changes actor or consumes RNG/resources")
	check(image_count==2,"two matching native originals")
	print("GOAL_CHAT_Q04_NATIVE ","PASS" if failures==0 else "FAIL"," baseline=",baseline," checks=",checks," clicks=",clicks," failures=",failures," images=",image_count)
	quit(0 if failures==0 else 1)
