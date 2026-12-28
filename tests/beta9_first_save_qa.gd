extends SceneTree
# One actual Main creation/retry journey in an explicitly disposable profile.
# A directory obstructs only the next unique synthetic temp file.
const S=preload("res://scripts/activity_scheduler.gd")
var checks:=0
var failures:=0
var clicks:=0

func _initialize()->void:_run.call_deferred()

func check(ok:bool,msg:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		push_error("FAIL "+msg)
	return ok

func done()->void:
	print("BETA9_FIRST_SAVE QA checks=",checks," failures=",failures," actual_pointer_clicks=",clicks)
	quit(0 if failures==0 else 1)

func button(node:Node,caption:String)->Button:
	if node is Button and node.is_visible_in_tree() and not node.disabled and node.text==caption:return node
	for child in node.get_children():
		var found:=button(child,caption)
		if found!=null:return found
	return null

func contains_text(node:Node,fragment:String)->bool:
	if node is Label and node.is_visible_in_tree() and fragment in node.text:return true
	for child in node.get_children():
		if contains_text(child,fragment):return true
	return false

func frames(n:int=3)->void:
	for _i in n:await process_frame

func click(b:Button,label:String)->bool:
	if not check(is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled,label+" enabled actual control"):return false
	var at:Vector2=b.get_global_rect().get_center()
	if not check(root.get_visible_rect().has_point(at),label+" actual pointer target"):return false
	var fired:=[0]
	b.pressed.connect(func():fired[0]+=1,CONNECT_ONE_SHOT)
	var movement:=InputEventMouseMotion.new();movement.position=at;movement.global_position=at;root.push_input(movement,true)
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT;event.pressed=down;event.position=at;event.global_position=at
		root.push_input(event,true);await process_frame
	await frames()
	if fired[0]==1:clicks+=1
	return check(fired[0]==1,label+" actual pointer delivery")

func _run()->void:
	Engine.max_fps=60;root.size=Vector2i(1920,1080)
	var xdg:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var expected:=OS.get_environment("RUBEZH_SOLO_QA_XDG").simplify_path()
	var user_root:=ProjectSettings.globalize_path("user://").simplify_path()
	if not check(expected.is_absolute_path() and expected==xdg and user_root.begins_with(expected.trim_suffix("/")+"/"),"explicit isolated synthetic save namespace"):done();return
	var game:Node=root.get_node_or_null("Game")
	if not check(game!=null and game.player.is_empty() and not FileAccess.file_exists(game.save_path) and not game.initial_save_pending(),"fresh actual solo slot"):done();return
	if not check(game._prepare_save_write(),"actual exclusive save lease before deliberate temp obstruction"):done();return
	var temp:String=game._save_absolute()+".sync_%s_%d.tmp" % [game._save_lease.token,game._save_generation+1]
	if not check(DirAccess.make_dir_absolute(temp)==OK,"deliberate unique temporary file write failure"):done();return
	if not check(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main entry"):done();return
	await frames(5)
	var ui=current_scene
	if not check(is_instance_valid(ui) and is_instance_valid(ui.name_input) and is_instance_valid(ui.server_input),"actual hero creation fields"):done();return
	ui.name_input.text="QA Retry Hero";ui.server_input.text="QA Retry World"
	var entered:=[0]
	game.session_created.connect(func():entered[0]+=1)
	if not await click(button(ui,"ВОЙТИ В МИР"),"create world"):done();return
	if not check(game.initial_save_pending() and entered[0]==0 and game.player.get("nick")=="QA Retry Hero" and game.npcs.size()==1000 and not FileAccess.file_exists(game.save_path),"new generated world held before first durable entry"):done();return
	var nonce:String=game.world_nonce
	var seed:int=game.rng.seed
	var rng_state:int=game.rng.state
	var actor_ids:Array=game.npcs.map(func(a):return a.get("id",""))
	var player:Dictionary=game.player.duplicate(true)
	var pending_status:Dictionary=game.activity_status()
	check(pending_status.get("pending_save",false) and contains_text(ui,"Первое сохранение не записано") and button(ui,"ВОЙТИ В МИР")==null and button(ui,"ПОВТОРИТЬ СОХРАНЕНИЕ")!=null,"persistent real retry panel, no playable creation/shell action")
	game._last_tick_ms=Time.get_ticks_msec()-60000
	await frames()
	game._advance_world(2.0,true)
	var rest:Dictionary=S.reserve_activity(game,"rest",{},["player"],{},5)
	var fight:Dictionary=S.reserve_combat(game,"arena",{},[],[],{})
	check(game.time_min==0.0 and game.activity_data.get("jobs",{}).is_empty() and not rest.get("ok",false) and not fight.get("ok",false) and not game.request_save() and not game.save_game() and not FileAccess.file_exists(game.save_path),"time, autosave, direct save and both reservation routes blocked while waiting")
	check(game.world_nonce==nonce and game.rng.seed==seed and game.rng.state==rng_state and game.player==player and game.npcs.map(func(a):return a.get("id",""))==actor_ids,"pending generated world unchanged")
	if not check(DirAccess.remove_absolute(temp)==OK,"remove only our synthetic obstruction"):done();return
	if not await click(button(ui,"ПОВТОРИТЬ СОХРАНЕНИЕ"),"retry exact world"):done();return
	var disk:Variant=game._read_save_data(game._save_absolute())
	check(not game.initial_save_pending() and entered[0]==1 and FileAccess.file_exists(game.save_path) and game.world_nonce==nonce and game.rng.seed==seed and game.rng.state==rng_state and game.npcs.map(func(a):return a.get("id",""))==actor_ids,"same generated world enters only once after verified retry")
	check(disk is Dictionary and disk.get("world_nonce")==nonce and disk.get("rng_seed")==seed and disk.get("rng_state")==rng_state and disk.get("player")==player and disk.get("npcs",[]).size()==1000 and disk.get("time_min")==0.0,"actual compressed durable world readback matches held state")
	check(button(ui,"ПОВТОРИТЬ СОХРАНЕНИЕ")==null and is_instance_valid(ui.center),"actual Main shell built after successful write")
	done()
