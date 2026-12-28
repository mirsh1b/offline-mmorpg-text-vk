extends SceneTree
# Actual solo Main window-close lifecycle, disposable profile only.
# Unique synthetic temp directories obstruct exact saves, never the durable slot.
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

func done(phase:String)->void:
	print("BETA10_SAVE_EXIT phase=",phase," checks=",checks," failures=",failures," actual_pointer_clicks=",clicks)
	quit(0 if failures==0 else 1)

func button(node:Node,caption:String)->Button:
	if node is Button and node.is_visible_in_tree() and not node.disabled and node.text==caption:return node
	# AcceptDialog owns an internal HBox, including its custom exit button.
	# Inspect the actual live internal controls as well as ordinary Main nodes.
	for child in node.get_children(true):
		var found:=button(child,caption)
		if found!=null:return found
	return null

func frames(n:int=3)->void:
	for _i in n:await process_frame

func click(window:Window,b:Button,label:String)->bool:
	if not check(is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled,label+" enabled actual control"):return false
	# Embedded popup controls are local to their Window. Dispatch through the
	# root exactly as the production pointer route (same as treasury QA).
	var at:Vector2=b.get_global_rect().get_center()
	if window!=root:at+=Vector2(window.position)
	if not check(root.get_visible_rect().has_point(at),label+" actual pointer target"):return false
	var fired:=[0]
	b.pressed.connect(func():fired[0]+=1,CONNECT_ONE_SHOT)
	var movement:=InputEventMouseMotion.new();movement.position=at;movement.global_position=at;root.push_input(movement,true)
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT;event.pressed=down;event.position=at;event.global_position=at
		root.push_input(event,true)
		if down:await process_frame
	if fired[0]==1:clicks+=1
	return check(fired[0]==1,label+" actual pointer delivery")

func obstruct(game:Node)->String:
	if not check(game._prepare_save_write(),"actual exclusive save lease before obstruction"):return ""
	var temp:String=game._save_absolute()+".sync_%s_%d.tmp" % [game._save_lease.token,game._save_generation+1]
	return temp if check(DirAccess.make_dir_absolute(temp)==OK,"unique next temp obstruction") else ""

func _run()->void:
	Engine.max_fps=60;root.size=Vector2i(1920,1080)
	var xdg:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var expected:=OS.get_environment("RUBEZH_SOLO_QA_XDG").simplify_path()
	var user_root:=ProjectSettings.globalize_path("user://").simplify_path()
	if not check(expected.is_absolute_path() and expected==xdg and user_root.begins_with(expected.trim_suffix("/")+"/"),"explicit isolated synthetic save namespace"):done("guard");return
	var game:Node=root.get_node_or_null("Game")
	if not check(game!=null and not auto_accept_quit,"actual authoritative Game owns window exit"):done("guard");return
	if "--phase=restart" in OS.get_cmdline_user_args():
		var proof:=FileAccess.open("user://save-exit-proof.bin",FileAccess.READ)
		if not check(proof!=null and not game.player.is_empty(),"fresh process loaded same durable hero"):done("restart");return
		var expected_proof:Variant=proof.get_var(false);proof.close()
		var disk:Variant=game._read_save_data(game._save_absolute())
		check(disk is Dictionary and game.world_nonce==expected_proof["nonce"] and game.player.get("nick")==expected_proof["nick"] and game.npcs.size()==1000,"actual startup preserves world and hero")
		check(disk is Dictionary and disk.get("time_min")==expected_proof["time"] and game._file_identity(game._save_absolute())==expected_proof["hash"],"exact saved checkpoint survives quit and new startup")
		if check(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main on restart"):
			await frames(4)
			check(is_instance_valid(current_scene.center) and button(current_scene,"ВОЙТИ В МИР")==null,"same playable shell after reopen")
		done("restart");return
	if not check(game.player.is_empty() and not FileAccess.file_exists(game.save_path),"fresh actual solo slot"):done("close");return
	if not check(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main entry"):done("close");return
	await frames(5)
	var ui=current_scene
	ui.name_input.text="QA Exit Hero";ui.server_input.text="QA Exit World"
	var first_temp:=obstruct(game)
	if first_temp.is_empty():done("close");return
	if not await click(root,button(ui,"ВОЙТИ В МИР"),"create world"):done("close");return
	await frames(3)
	if not check(game.initial_save_pending() and not FileAccess.file_exists(game.save_path) and game.npcs.size()==1000,"actual generated world held before first save"):done("close");return
	var first_nonce:String=game.world_nonce
	var first_hero:Dictionary=game.player.duplicate(true)
	var first_exit_temp:=obstruct(game)
	if first_exit_temp.is_empty():done("close");return
	root.close_requested.emit()
	await frames(5)
	var initial_dialog:ConfirmationDialog=game.get_node_or_null("SaveExitConfirmation")
	if not check(is_instance_valid(initial_dialog) and initial_dialog.visible and "ещё не записаны" in initial_dialog.dialog_text,"initial pending close warns that hero/world are not saved"):done("close");return
	if not await click(initial_dialog,initial_dialog.get_cancel_button(),"stay with generated hero"):done("close");return
	await frames(3)
	check(game.initial_save_pending() and game.world_nonce==first_nonce and game.player==first_hero and not FileAccess.file_exists(game.save_path),"initial canceled exit retains same unsaved generated world")
	if not check(DirAccess.remove_absolute(first_temp)==OK and DirAccess.remove_absolute(first_exit_temp)==OK,"remove only unique first-save obstructions"):done("close");return
	if not await click(root,button(ui,"ПОВТОРИТЬ СОХРАНЕНИЕ"),"retry first exact world"):done("close");return
	await frames(3)
	if not check(not game.initial_save_pending() and FileAccess.file_exists(game.save_path) and game.npcs.size()==1000 and game.world_nonce==first_nonce,"same actual durable first world"):done("close");return
	game.time_scale=0
	game._advance_world(0.2,false)
	game._drain_autosave(false)
	var old_hash:String=game._file_identity(game._save_absolute())
	var nonce:String=game.world_nonce
	var held_time:float=game.time_min
	var hero:Dictionary=game.player.duplicate(true)
	var temp:=obstruct(game)
	if temp.is_empty():done("close");return
	# Godot's main Window emits close_requested on its own OS WM_CLOSE event.
	# Emit that actual root signal, not a notification to every nested Window;
	# the production autoload's binding, dialog and pointers do the rest.
	root.close_requested.emit()
	await frames(5)
	var dlg:ConfirmationDialog=game.get_node_or_null("SaveExitConfirmation")
	if not check(is_instance_valid(dlg) and dlg.visible and game._window_close_pending,"failed actual close request leaves visible risk dialog and live world"):done("close");return
	check(game.time_min==held_time and game.world_nonce==nonce and game.player==hero and game._file_identity(game._save_absolute())==old_hash,"failed close leaves live hero time and durable bytes unchanged")
	var discard_button:Button=button(dlg,"Выйти без сохранения")
	check(is_instance_valid(discard_button) and "могут быть потеряны" in dlg.dialog_text,"deliberate unsaved exit explicitly labeled with risk")
	if is_instance_valid(discard_button):
		var local_center:Vector2=discard_button.get_global_rect().get_center()
		var actual_center:Vector2=local_center+Vector2(dlg.position)
		print("BETA10_CLOSE_DISCARD visible=",discard_button.is_visible_in_tree()," caption=",discard_button.text," dialog=",dlg.size," button=",discard_button.get_global_rect()," root_pointer=",actual_center)
		check(dlg.get_visible_rect().has_point(local_center) and root.get_visible_rect().has_point(actual_center),"discard control actually fits visible dialog/root pointer region")
	else:check(false,"discard control actually fits visible dialog/root pointer region")
	if not await click(dlg,dlg.get_cancel_button(),"stay in game"):done("close");return
	await frames(3)
	check(not game._window_close_pending and not dlg.visible and game.world_nonce==nonce and game.time_min==held_time and game.player==hero and game._file_identity(game._save_absolute())==old_hash,"actual cancellation preserves full world and disk")
	if not check(DirAccess.remove_absolute(temp)==OK,"remove only our synthetic first obstruction"):done("close");return
	temp=obstruct(game)
	if temp.is_empty():done("close");return
	root.close_requested.emit()
	await frames(3)
	if not check(dlg.visible and game._window_close_pending,"second actual close again fails safely"):done("close");return
	if not check(DirAccess.remove_absolute(temp)==OK,"remove only our synthetic second obstruction"):done("close");return
	# This listener runs after Game's actual production confirmed handler.
	# The game itself requests quit on success. Its normal exit path is not
	# substituted by this fixture.
	dlg.confirmed.connect(func():
		var durable:Variant=game._read_save_data(game._save_absolute())
		var valid:bool=check(durable is Dictionary and durable.get("world_nonce")==nonce and durable.get("time_min")==held_time and durable.get("player")==hero and game._file_identity(game._save_absolute())!=old_hash,"retry saves exact current hero/time to a new durable checkpoint")
		var proof:=FileAccess.open("user://save-exit-proof.bin",FileAccess.WRITE)
		if valid and check(proof!=null,"write synthetic restart expectation"):
			proof.store_var({"nonce":nonce,"nick":hero["nick"],"time":held_time,"hash":game._file_identity(game._save_absolute())},false);proof.close()
		else:
			quit(1)
	,CONNECT_ONE_SHOT)
	if not await click(dlg,dlg.get_ok_button(),"retry save and exit"):done("close");return
	print("BETA10_SAVE_EXIT phase=close checks=",checks," failures=",failures," actual_pointer_clicks=",clicks)
	if failures>0:quit(1)
	# Success must really exit; if production forgot to quit this watchdog fails.
	await create_timer(2.0).timeout
	push_error("FAIL successful confirmed save did not exit")
	quit(1)
