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

func meta_button(node:Node,key:String)->Button:
	if node is Button and node.is_visible_in_tree() and not node.disabled and node.has_meta(key):return node
	for c in node.get_children():
		var found:=meta_button(c,key)
		if found!=null:return found
	return null

func tooltip_button(node:Node,value:String)->Button:
	if node is Button and node.is_visible_in_tree() and not node.disabled and node.tooltip_text==value:return node
	for c in node.get_children():
		var found:=tooltip_button(c,value)
		if found!=null:return found
	return null

func meta_control(node:Node,key:String)->Control:
	if node is Control and node.is_visible_in_tree() and node.has_meta(key):return node
	for c in node.get_children():
		var found:=meta_control(c,key)
		if found!=null:return found
	return null

func contains_text(node:Node,fragment:String)->bool:
	if node is Label and node.is_visible_in_tree() and fragment in node.text:return true
	for c in node.get_children():
		if contains_text(c,fragment):return true
	return false

func collect_buttons(node:Node,value:String,out:Array)->void:
	if node is Button and node.is_visible_in_tree() and not node.disabled and node.text==value:out.append(node)
	for c in node.get_children():collect_buttons(c,value,out)

func fits_horizontally(node:Control,label:String)->bool:
	if not check(is_instance_valid(node) and is_instance_valid(ui.center_scroll),label+" actual mounted control"):return false
	var bounds:Rect2=ui.center_scroll.get_global_rect()
	var item:Rect2=node.get_global_rect()
	return check(item.size.x>1 and item.position.x>=bounds.position.x-2.0 and item.end.x<=bounds.end.x+2.0,label+" row fits scrolling viewport horizontally")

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
	if not check(rect.size.x>1 and rect.size.y>1 and root.get_visible_rect().has_point(rect.get_center()),"actual pointer target in viewport "+label):return false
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
	if not await visit_workspace(Vector2i(1920,1080)):return
	if not await visit_workspace(Vector2i(1600,900)):return
	root.size=Vector2i(1920,1080);await frames(5)
	if not await click(ui.nav_buttons.get("dungeon") as Button,"actual dungeon navigation"):return
	if not await click(first_timed(ui.center,"player_dungeon"),"actual solo dungeon reserve"):return
	var active:Dictionary=game.activity_status("player").get("active",{})
	var id:String=str(active.get("job_id",""))
	if not check(not id.is_empty() and active.get("kind")=="dungeon" and S.job(game,id).get("real_ids",[])==["player"],"actual canonical player job"):return
	if not await click(ui.header_labels.get("speed_20") as Button,"actual solo speed x20"):return
	if not await wait_for(func():return not ring_row(id,game.activity_data["receipts"]).is_empty(),"actual solo dungeon completion",45000):return
	game.set_speed(0)
	# Return through the real replay/navigation back button before any
	# optional follow-up action; the initial dungeon remains the proof.
	if ui.current_tab=="battle":
		if not await click(text_button(ui.center,"‹ Вернуться"),"actual leave completed replay"):return
	if not await contextual_chat_action():return
	if not check(game.save_game(),"actual completed save"):return
	var disk:Dictionary=raw_disk()
	var row:Dictionary=ring_row(id,disk.get("activity_data",{}).get("receipts",[]))
	if not check(disk.get("version")==4 and not disk.has("peer_actors") and not disk.has("coop_accounts") and row==ring_row(id,game.activity_data["receipts"]) and row.size()==5 and S.job(game,id).is_empty() and sentinel_hash()==old_hash,"durable canonical receipt, original solo schema and intact sentinel"):return
	var manual_id:String=await manual_decision()
	if failures>0:return
	var proof:=FileAccess.open(PROOF,FileAccess.WRITE)
	if not check(proof!=null,"write isolated restart proof"):return
	proof.store_var({"world_nonce":disk["world_nonce"],"nick":disk["player"]["nick"],"receipt":row,"sentinel":old_hash,"manual_id":manual_id});proof=null

func visit_workspace(resolution:Vector2i)->bool:
	root.size=resolution
	await frames(5)
	var label:String="%dx%d"%[resolution.x,resolution.y]
	if not check(root.size==resolution,label+" configured actual root window; logical viewport "+str(root.get_visible_rect().size)):return false
	if not await click(ui.nav_buttons.get("guilds") as Button,label+" guild directory"):return false
	if not check(ui.current_tab=="guilds" and contains_text(ui.center,"Реестр гильдий"),label+" actual public guild directory"):return false
	var guild:Button=meta_button(ui.center,"guild_profile_id")
	if not await click(guild,label+" inspect actual guild"):return false
	if not check(not str(ui.guild_ui.public_guild_id).is_empty() and not game.guilds.filter(func(g):return g.get("id")==ui.guild_ui.public_guild_id).is_empty(),label+" exact existing guild selected"):return false
	var row:Control=meta_control(ui.center,"guild_public_member_row")
	if not fits_horizontally(row,label+" guild roster"):return false
	var member:Button=meta_button(ui.center,"guild_public_actor_id")
	if not check(is_instance_valid(member) and not game.get_actor(str(member.get_meta("guild_public_actor_id"))).is_empty() and contains_text(row,"ГС ") and contains_text(row,"Мощь "),label+" actual member level/GS/power present"):return false
	if not await click(member,label+" inspect real hero equipment"):return false
	if not check(ui.current_tab=="profile" and ui.profile_section=="gear",label+" actual profile equipment route"):return false
	# Navigation preserves the inspected guild by design. Return through
	# both visible controls so the second resolution starts at the registry.
	if not await click(text_button(ui.center,"‹ Гильдии"),label+" return actual guild profile"):return false
	if not await click(text_button(ui.center,"‹ Реестр"),label+" return actual guild registry"):return false
	if not await click(tooltip_button(ui,"Открыть общий игровой календарь"),label+" calendar header control"):return false
	if not check(ui.current_tab=="calendar" and contains_text(ui.center,"Календарь Рубежа") and contains_text(ui.center,"БЛИЖАЙШЕЕ ПОДТВЕРЖДЁННОЕ ОКНО"),label+" calendar summary and real route"):return false
	var event:Control=meta_control(ui.center,"calendar_event")
	if is_instance_valid(event):
		if not fits_horizontally(event,label+" calendar event"):return false
		if not check(not str(event.get_meta("calendar_event")).is_empty(),label+" actual canonical event identity"):return false
	else:print(label+" calendar contains no current matching event; no synthetic calendar row added")
	if not await click(ui.nav_buttons.get("chat") as Button,label+" NPC chat"):return false
	if not check(ui.current_tab=="chat" and contains_text(ui.center,"Общение сервера") and ui.chat_ui.selected_context.is_empty() and ui.chat_ui._options().is_empty(),label+" actual contextual chat starts without anonymous reply"):return false
	for tab in ["hero","inventory","city"]:
		if not await click(ui.nav_buttons.get(tab) as Button,label+" actual "+tab+" tab"):return false
		if not check(ui.current_tab==tab and ui.center.get_child_count()>0 and not any_network_control(ui),label+" actual content and no network controls "+tab):return false
	return true

func contextual_chat_action()->bool:
	if not await click(ui.nav_buttons.get("chat") as Button,"actual chat after dungeon"):return false
	# Source rows must be real. We may wait for the real world to speak,
	# never create an NPC, actor message or mock interaction as a fixture.
	var chosen_index:int=_chat_candidate()
	if chosen_index<0:
		if not await click(ui.header_labels.get("speed_20") as Button,"advance actual world for NPC dialogue"):return false
		var deadline:int=Time.get_ticks_msec()+8000
		while Time.get_ticks_msec()<deadline and chosen_index<0:
			await frames(10);chosen_index=_chat_candidate()
		if not await click(ui.header_labels.get("speed_0") as Button,"pause after actual dialogue wait"):return false
		chosen_index=_chat_candidate()
	if chosen_index<0:
		print("NPC_CONTEXT not exercised: fresh real world had no eligible displayed NPC greeting; no fabricated row")
		return true
	var buttons:Array=[];collect_buttons(ui.center,"Действия",buttons)
	if not check(chosen_index<buttons.size(),"actual source action control in chat history"):return false
	if not await click(buttons[chosen_index] as Button,"select actual NPC source"):return false
	var selected:Dictionary=ui.chat_ui.selected_context
	var actor_id:String=str(selected.get("actor_id",""))
	if not check(not actor_id.is_empty() and actor_id!="player" and not game.get_actor(actor_id).is_empty() and selected in ui.chat_ui._entries(),"selected actual stored NPC row and actor"):return false
	var option:Dictionary={}
	for candidate in ui.chat_ui._options():
		if candidate.get("id")=="greet" and candidate.get("target_id")==actor_id and candidate.get("enabled",false):option=candidate;break
	if option.is_empty():
		print("NPC_CONTEXT source became unavailable before dispatch; no alternative or fabricated choice")
		return true
	if not await click(text_button(ui.center,str(option["label"])),"send actual context greeting to selected NPC"):return false
	var active:Dictionary=game.activity_status("player").get("active",{})
	var id:String=str(active.get("job_id",""))
	var job:Dictionary=S.job(game,id)
	if not check(not id.is_empty() and job.get("kind")=="chat_reply" and job.get("real_ids")==["player"] and job.get("context",{}).get("target_id")==actor_id,"canonical actual NPC dialogue bound to selected interlocutor"):return false
	if not await click(ui.header_labels.get("speed_20") as Button,"advance actual context action"):return false
	if not await wait_for(func():return not ring_row(id,game.activity_data["receipts"]).is_empty(),"actual context reply canonical completion",20000):return false
	if not await click(ui.header_labels.get("speed_0") as Button,"pause following context completion"):return false
	if not check(game.save_game() and ring_row(id,raw_disk().get("activity_data",{}).get("receipts",[]))==ring_row(id,game.activity_data["receipts"]),"actual NPC reply receipt durable"):return false
	return true

func _chat_candidate()->int:
	if ui.current_tab!="chat" or ui.chat_ui.channel!="Мир":return -1
	var entries:Array=ui.chat_ui._entries()
	var end:int=maxi(0,entries.size()-ui.chat_ui.history_page*ui.chat_ui.HISTORY_PAGE_SIZE)
	var records:Array=entries.slice(maxi(0,end-ui.chat_ui.HISTORY_PAGE_SIZE),end)
	var candidates:Array=[]
	for row in records:
		var id:String=str(row.get("actor_id",""))
		if id!="player" and not game.get_actor(id).is_empty():candidates.append(row)
	var controls:Array=[];collect_buttons(ui.center,"Действия",controls)
	# If newer rows have not yet rendered, don't map a stale index.
	if controls.size()!=candidates.size():return -1
	for i in range(candidates.size()-1,-1,-1):
		var row:Dictionary=candidates[i]
		var parent:Node=controls[i].get_parent()
		if not contains_text(parent,str(row.get("text",""))):continue
		for option in game.chat_replies("Мир",str(row["actor_id"]),row):
			if option.get("id")=="greet" and option.get("target_id")==row["actor_id"] and option.get("enabled",false):return i
	return -1

func manual_decision()->String:
	# Same test world, one legal real pointer decision, no second battle suite.
	if not await click(ui.nav_buttons.get("dungeon") as Button,"manual dungeon tab"):return ""
	var toggle:Button=ui.header_labels.get("manual_toggle") as Button
	if not is_instance_valid(toggle) or toggle.disabled:
		print("MANUAL not exercised: no enabled manual toggle");return ""
	if not await click(toggle,"enable actual manual mode"):return ""
	if not check(ui.manual_mode,"manual mode actual toggle"):return ""
	var action:Button=first_timed(ui.center,"player_dungeon")
	if not is_instance_valid(action):
		print("MANUAL not exercised: no legal second dungeon action");return ""
	if not await click(action,"reserve actual manual dungeon"):return ""
	var active:Dictionary=game.activity_status("player").get("active",{})
	var id:String=str(active.get("job_id",""));var job:Dictionary=S.job(game,id)
	if not check(not id.is_empty() and job.get("real_ids")==["player"] and job.get("options",{}).get("controlled_ids")==["player"],"actual canonical manual player reservation"):return ""
	if int(game.time_scale)==0:
		var clock:Button=ui.header_labels.get("speed_1") as Button
		if ui.current_tab=="manual":clock=meta_button(ui.center,"manual_world_speed")
		if not await click(clock,"start actual manual decision clock"):return ""
	if not await wait_for(func():return ui.current_tab=="manual" and meta_button(ui.center,"skill_id")!=null,"actual owned manual target/skill controls",30000):return ""
	if int(game.time_scale)!=0:
		if not await click(meta_button(ui.center,"manual_world_speed"),"pause at actual manual decision"):return ""
	var before:int=int(game._save_committed_generation)
	var skill:Button=meta_button(ui.center,"skill_id")
	if not await click(skill,"one legal actual manual skill decision"):return ""
	var disk:Dictionary=raw_disk()
	var durable:Dictionary=disk.get("activity_data",{}).get("jobs",{}).get(id,{})
	var receipt:Dictionary=ring_row(id,disk.get("activity_data",{}).get("receipts",[]))
	if not check(int(game._save_committed_generation)>before and ((not durable.is_empty() and durable==S.job(game,id)) or not receipt.is_empty()),"manual decision saved in actual canonical job or receipt"):return ""
	return id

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
	var manual_id:String=str(proof.get("manual_id",""))
	if not manual_id.is_empty():
		var pending:Dictionary=S.job(game,manual_id)
		var completed:Dictionary=ring_row(manual_id,game.activity_data["receipts"])
		check((not pending.is_empty() and pending.get("options",{}).get("controlled_ids")==["player"]) or not completed.is_empty(),"actual prior manual decision restored or settled canonically")
