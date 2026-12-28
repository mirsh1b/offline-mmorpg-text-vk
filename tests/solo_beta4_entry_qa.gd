extends SceneTree
## Focused current-solo release gate. Real Main controls, canonical receipt,
## actual durable save and a second process. Never uses the player's XDG.
const S=preload("res://scripts/activity_scheduler.gd")
const COOP_SENTINEL="user://rubezh_coop_v5.save"
const PROOF="user://beta4_solo_entry_qa.proof"
var game:Node
var ui
var checks:int=0
var failures:int=0
var clicks:int=0
var phase:String=""

func _initialize()->void:_run.call_deferred()

func check(ok:bool,msg:String)->bool:
	checks+=1
	if not ok:
		failures+=1
		push_error("FAIL "+msg)
	return ok

func stop()->void:
	print("SOLO_BETA4_ENTRY phase=",phase," checks=",checks," failures=",failures," actual_pointer_clicks=",clicks)
	quit(0 if failures==0 else 1)

func frames(n:int=3)->void:
	for _i in n:await process_frame

func wait_for(predicate:Callable,label:String,limit:int=30000)->bool:
	var deadline:int=Time.get_ticks_msec()+limit
	while Time.get_ticks_msec()<deadline:
		if bool(predicate.call()):return check(true,label)
		await process_frame
	return check(false,label+" timed out")

func text_button(node:Node,value:String)->Button:
	if node is Button and node.is_visible_in_tree() and not node.disabled and node.text==value:return node
	for c in node.get_children():
		var found:=text_button(c,value)
		if found!=null:return found
	return null

func any_network_control(node:Node)->bool:
	if node.has_meta("coop_mode_menu") or node.has_meta("coop_control"):return true
	if node is Button and node.text in ["Сеть","Режим игры","Кооператив"]:return true
	for c in node.get_children():
		if any_network_control(c):return true
	return false

func first_timed(node:Node,method:String)->Button:
	if node is Button and node.is_visible_in_tree() and not node.disabled and node.get_meta("timed_action","")==method:return node
	for c in node.get_children():
		var found:=first_timed(c,method)
		if found!=null:return found
	return null

func click(b:Button,label:String)->bool:
	if not check(is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled,"actual enabled Control "+label):return false
	if is_instance_valid(ui.center_scroll) and ui.center_scroll.is_ancestor_of(b):
		ui.center_scroll.ensure_control_visible(b);await frames(2)
	if not check(is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled,"same Control before first input "+label):return false
	var rect:Rect2=b.get_global_rect()
	if not check(rect.size.x>1 and rect.size.y>1 and Rect2(Vector2.ZERO,Vector2(root.size)).has_point(rect.get_center()),"actual pointer target in viewport "+label):return false
	var fired:=[0]
	b.pressed.connect(func():fired[0]+=1,CONNECT_ONE_SHOT)
	var at:Vector2=rect.get_center()
	var movement:=InputEventMouseMotion.new();movement.position=at;movement.global_position=at;root.push_input(movement,true)
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT;event.pressed=down;event.position=at;event.global_position=at
		root.push_input(event,true);await process_frame
	await frames(2)
	if fired[0]==1:clicks+=1
	return check(fired[0]==1,"one actual GUI pointer dispatch "+label)

func raw_disk()->Dictionary:
	var value:Variant=game._read_save_data(game._save_absolute())
	return value if value is Dictionary else {}

func ring_row(id:String,rows:Array)->Dictionary:
	var found:Array=rows.filter(func(r):return r.get("id","")==id)
	return found[0] if found.size()==1 else {}

func sentinel_hash()->String:return FileAccess.get_sha256(ProjectSettings.globalize_path(COOP_SENTINEL))

func _run()->void:
	Engine.max_fps=60;root.size=Vector2i(1920,1080)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--phase="):phase=arg.trim_prefix("--phase=")
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var expected:String=OS.get_environment("RUBEZH_SOLO_QA_XDG").simplify_path()
	var user_root:String=ProjectSettings.globalize_path("user://").simplify_path()
	if not check(phase in ["create","restart"] and expected.is_absolute_path() and expected==xdg and user_root.begins_with(expected.trim_suffix("/")+"/"),"explicit isolated synthetic save namespace"):stop();return
	game=root.get_node_or_null("Game")
	if not check(game!=null and root.get_node_or_null("CoopSession")==null and not (root.get_multiplayer().multiplayer_peer is ENetMultiplayerPeer),"actual project has no active LAN autoload or ENet"):stop();return
	var expected_path:String="user://rubezh_beta_v4.save" if OS.has_feature("rubezh_qa") else "user://rubezh_v4.save"
	if not check(game.save_path==expected_path and not game._coop_v5 and game.peer_actors.is_empty(),"original v4 solo path and no extra real actors"):stop();return
	if not check(not game.coop_begin_local(true).get("ok",false) and game.save_path==expected_path,"legacy host entry cannot open another save"):stop();return
	if not check(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main scene entry"):stop();return
	if not await wait_for(func():return current_scene!=null and current_scene.get_child_count()>0,"actual Main UI built"):stop();return
	ui=current_scene
	if not check(not any_network_control(ui),"no mode/network controls in Main"):stop();return
	if phase=="create":await create_world()
	else:await read_world()
	stop()

func create_world()->void:
	if not check(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and not FileAccess.file_exists(COOP_SENTINEL),"fresh actual solo slot"):return
	# An isolated sentinel proves the subsequent real process leaves an old
	# co-op slot untouched, without obtaining or changing any real player file.
	var sentinel:=FileAccess.open(COOP_SENTINEL,FileAccess.WRITE)
	if not check(sentinel!=null,"write isolated co-op sentinel"):return
	sentinel.store_string("separate archived slot sentinel");sentinel=null
	var old_hash:String=sentinel_hash()
	if not check(is_instance_valid(ui.name_input) and is_instance_valid(ui.server_input),"actual creation entry directly visible"):return
	ui.name_input.text="QA Solo Beta4";ui.server_input.text="QA Solo World"
	if not await click(text_button(ui,"ВОЙТИ В МИР"),"actual local hero creation"):return
	if not await wait_for(func():return not game.player.is_empty() and game.npcs.size()==1000 and not game.offline_catchup_active,"actual one persistent 1000 NPC world"):return
	if not check(game.save_enabled and game.player.get("id")=="player" and FileAccess.file_exists(game.save_path) and not any_network_control(ui),"actual original isolated solo save and shell"):return
	if not await click(ui.header_labels.get("speed_0") as Button,"actual solo pause"):return
	if not await click(ui.nav_buttons.get("dungeon") as Button,"actual dungeon navigation"):return
	if not await click(first_timed(ui.center,"player_dungeon"),"actual solo dungeon reserve"):return
	var active:Dictionary=game.activity_status("player").get("active",{})
	var id:String=str(active.get("job_id",""))
	if not check(not id.is_empty() and active.get("kind")=="dungeon" and S.job(game,id).get("real_ids",[])==["player"],"actual canonical player job"):return
	if not await click(ui.header_labels.get("speed_20") as Button,"actual solo speed x20"):return
	if not await wait_for(func():return not ring_row(id,game.activity_data["receipts"]).is_empty(),"actual solo dungeon completion",45000):return
	game.set_speed(0)
	if not check(game.save_game(),"actual completed save"):return
	var disk:Dictionary=raw_disk()
	var row:Dictionary=ring_row(id,disk.get("activity_data",{}).get("receipts",[]))
	if not check(disk.get("version")==4 and not disk.has("peer_actors") and not disk.has("coop_accounts") and row==ring_row(id,game.activity_data["receipts"]) and row.size()==5 and S.job(game,id).is_empty() and sentinel_hash()==old_hash,"durable canonical receipt, original solo schema and intact sentinel"):return
	var proof:=FileAccess.open(PROOF,FileAccess.WRITE)
	if not check(proof!=null,"write isolated restart proof"):return
	proof.store_var({"world_nonce":disk["world_nonce"],"nick":disk["player"]["nick"],"receipt":row,"sentinel":old_hash});proof=null

func read_world()->void:
	var proof_file:=FileAccess.open(PROOF,FileAccess.READ)
	if not check(proof_file!=null,"restart proof from actual prior process"):return
	var proof:Variant=proof_file.get_var(false);proof_file=null
	if not check(proof is Dictionary and proof.get("receipt") is Dictionary,"prior durable proof shape"):return
	if not await wait_for(func():return not game.player.is_empty() and not game.offline_catchup_active,"actual Main automatically loaded the prior save",30000):return
	var row:Dictionary=proof["receipt"];var id:String=row["id"]
	var disk:Dictionary=raw_disk()
	check(game.world_nonce==proof["world_nonce"] and game.player.get("nick")==proof["nick"] and game.npcs.size()==1000 and not any_network_control(ui),"same real hero/world, no mode chooser at restart")
	check(ring_row(id,game.activity_data["receipts"])==row and ring_row(id,disk.get("activity_data",{}).get("receipts",[]))==row and S.job(game,id).is_empty(),"exact prior canonical receipt remains once, never replayed")
	check(disk.get("version")==4 and not disk.has("peer_actors") and not disk.has("coop_accounts") and sentinel_hash()==proof["sentinel"],"separate old co-op sentinel unchanged across both processes")
