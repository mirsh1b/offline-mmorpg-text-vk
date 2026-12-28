extends SceneTree
# Current Game + Main controls only; isolated levels/availability are fixture.
# Actual canonical party actions/receipts are never invented.
const Party=preload("res://scripts/parties.gd")
const S=preload("res://scripts/activity_scheduler.gd")
var game:Node
var ui
var checks:int=0
var failures:int=0
var clicks:int=0
func _initialize()->void:_run.call_deferred()
func ck(ok:bool,msg:String)->bool:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg)
	else:print("PASS ",msg)
	return ok
func stop()->void:
	if is_instance_valid(game):game.save_enabled=false
	print("BETA9_PARTY_UI_C02 checks=",checks," failures=",failures," pointer_clicks=",clicks)
	quit(0 if failures==0 else 1)
func frames(n:int=3)->void:
	for i in n:await process_frame
func meta(node:Node,key:String,value:Variant=null)->Control:
	if node is Control and node.is_visible_in_tree() and node.has_meta(key) and (value==null or node.get_meta(key)==value):return node
	for child in node.get_children():
		var found:=meta(child,key,value)
		if found!=null:return found
	return null
func pointer(control:Control,enabled:bool=true)->bool:
	if not ck(is_instance_valid(control) and control is Button and control.is_visible_in_tree() and control.disabled!=enabled,"actual button enabled="+str(enabled)):return false
	if ui.center_scroll.is_ancestor_of(control):ui.center_scroll.ensure_control_visible(control);await frames(2)
	if not ck(is_instance_valid(control) and root.get_visible_rect().has_point(control.get_global_rect().get_center()),"actual viewport pointer target"):return false
	var fired:Array=[0]
	control.pressed.connect(func():fired[0]+=1,CONNECT_ONE_SHOT)
	var at:Vector2=control.get_global_rect().get_center()
	var movement:=InputEventMouseMotion.new();movement.position=at;movement.global_position=at;root.push_input(movement,true)
	for down in [true,false]:
		var ev:=InputEventMouseButton.new()
		ev.button_index=MOUSE_BUTTON_LEFT;ev.pressed=down;ev.position=at;ev.global_position=at;root.push_input(ev,true);await process_frame
	await frames(2)
	if enabled and fired[0]==1:clicks+=1
	return ck(fired[0]==(1 if enabled else 0),"actual GUI dispatch")
func current()->Dictionary:return Party.party_of(game,game.player)
func active_id()->String:return str(game.activity_status("player").get("active",{}).get("job_id",""))
func receipt(id:String)->bool:
	return not id.is_empty() and game.activity_data.get("receipts",[]).filter(func(r):return r.get("id")==id).size()==1
func settle(id:String)->bool:
	if id.is_empty():return false
	for i in 12:
		if S.job(game,id).is_empty():return receipt(id)
		var due:int=S.next_due_ms(game)
		if due<0 or not game.activity_process_due_until(due).get("ok",false):return false
		await frames(2)
	return false
func action(ticket:Dictionary)->bool:return ck(ticket.get("ok",false) and await settle(str(ticket.get("job_id",""))),"actual canonical action/receipt "+str(ticket.get("error","")))
func refresh()->void:
	ui._render_center(true);await frames(4)
func goal(p:Dictionary)->Array:return [int(p.get("dungeon_id",0)),int(p.get("stage",1)),str(p.get("difficulty","normal"))]
func fixture(a:Dictionary,level:int)->void:
	a["level"]=level;a["online"]=true;a["break_until"]=0.0;a["energy"]=100.0;a["energy_time"]=float(game.time_min);a["session_end"]=float(game.time_min)+180.0
	a["time_profile"]={"version":1,"free_time":1.0,"flexibility":1.0,"work_kind":"none","work_start_min":0,"work_duration_min":0,"work_week_mask":0,"sleep_minutes":420}
	var schedule:Dictionary=a.get("schedule",{}).duplicate(true);schedule["week_mask"]=127;schedule["week_version"]=2;schedule["active_days"]=7;schedule["windows"]=[{"start":1080.0,"duration":180.0}];a["schedule"]=schedule
func _run()->void:
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path();var expected:String=OS.get_environment("RUBEZH_SOLO_QA_XDG").simplify_path()
	if not ck(expected.is_absolute_path() and expected==xdg and ProjectSettings.globalize_path("user://").simplify_path().begins_with(expected.trim_suffix("/")+"/"),"isolated test data namespace"):stop();return
	Engine.max_fps=60;root.size=Vector2i(1920,1080)
	game=root.get_node_or_null("Game")
	if not ck(game!=null and game.player.is_empty() and root.get_node_or_null("CoopSession")==null,"fresh solo Game"):stop();return
	game.set_process(false);game.activity_worker_count=1;game.save_path="user://beta9_party_ui_c02.save"
	if not ck(not FileAccess.file_exists(game.save_path) and game.create_character("QA Party",0,"warrior","QA Party World","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual new 1000 NPC world"):stop();return
	game.set_speed(0);fixture(game.player,12)
	if not ck(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main entry"):stop();return
	await frames(8);ui=current_scene
	if not await pointer(ui.nav_buttons.get("party")):stop();return
	var natural:Array=goal(Party._goal(game,game.player))
	if not ck(natural[0]>0 and meta(ui.center,"party_create_goal").selected==0,"advanced actual automatic goal, not first stage draft"):stop();return
	var name:LineEdit=meta(ui.center,"party_create_name")
	# Form input is directly populated through its native control/change
	# signal; every player mutation below is dispatched by viewport pointer.
	name.text="QA Party Auto";name.text_changed.emit(name.text)
	var size:SpinBox=meta(ui.center,"party_create_size");size.value=4
	if not await pointer(meta(ui.center,"party_create_open")):stop();return
	await refresh()
	if not ck(meta(ui.center,"party_create_name").text=="QA Party Auto" and int(meta(ui.center,"party_create_size").value)==4 and not meta(ui.center,"party_create_open").button_pressed,"typed form survives actual rebuild"):stop();return
	if not await pointer(meta(ui.center,"party_create_submit")):stop();return
	var id:String=active_id()
	if not ck(await settle(id) and goal(current())==natural and current().name=="QA Party Auto" and current().target_size==4 and not current().open and active_id().is_empty(),"real auto goal/creation receipt, no implicit second request"):stop();return
	await refresh()
	var picker:OptionButton=meta(ui.center,"party_edit_goal")
	if not ck(picker.get_item_metadata(picker.selected)==natural and meta(ui.center,"party_explicit_draft")==null,"editor displays actual automatic goal, no false draft"):stop();return
	if not await action(game.party_disband()):stop();return
	await refresh()
	name=meta(ui.center,"party_create_name");name.text="QA Party Explicit";name.text_changed.emit(name.text)
	picker=meta(ui.center,"party_create_goal")
	var choice:Array=[];var choice_idx:int=-1
	for i in range(1,picker.item_count):
		var value:Array=picker.get_item_metadata(i)
		if value!=natural and int(value[0])>0:choice=value.duplicate();choice_idx=i;break
	if not ck(choice_idx>=0 and Party._gate(game.player,choice[2],choice[0],choice[1]).is_empty(),"explicit alternate legal advanced stage from native picker"):stop();return
	picker.select(choice_idx);picker.item_selected.emit(choice_idx)
	await refresh()
	picker=meta(ui.center,"party_create_goal")
	if not ck(picker.get_item_metadata(picker.selected)==choice,"explicit draft survives redraw before creation"):stop();return
	if not await pointer(meta(ui.center,"party_create_submit")):stop();return
	id=active_id()
	if not ck(await settle(id) and goal(current())==natural and active_id().is_empty(),"new actual engine goal unchanged until explicit action"):stop();return
	await refresh()
	var party_id:String=str(current().id)
	picker=meta(ui.center,"party_edit_goal")
	if not ck(meta(ui.center,"party_explicit_draft",party_id)!=null and picker.get_item_metadata(picker.selected)==choice,"draft bound to actual new committed party identity"):stop();return
	if not await pointer(meta(ui.center,"party_apply_goal")):stop();return
	id=active_id()
	if not ck(await settle(id) and goal(current())==choice,"explicit goal applies through separate canonical receipt"):stop();return
	await refresh()
	if not ck(meta(ui.center,"party_explicit_draft")==null,"draft cleared after actual application"):stop();return
	var npcs:Array=[]
	for npc in game.npcs:
		if Party.party_of(game,npc).is_empty():npcs.append(npc)
		if npcs.size()==2:break
	if not ck(npcs.size()==2,"two actual independent NPCs"):stop();return
	fixture(npcs[0],12);fixture(npcs[1],20);await refresh()
	var invite:Control=meta(ui.center,"party_outgoing_invite",str(npcs[0].id))
	if not is_instance_valid(invite):invite=meta(ui.center,"party_outgoing_invite")
	if not ck(is_instance_valid(invite),"real eligible candidate control"):stop();return
	var invited_id:String=str(invite.get_meta("party_outgoing_invite"))
	if not await pointer(invite):stop();return
	id=active_id()
	if not ck(await settle(id) and Party._find(current().invitations,invited_id)>=0,"actual outgoing invitation receipt"):stop();return
	await refresh()
	if not ck(meta(ui.center,"party_outgoing_pending",invited_id)!=null and meta(ui.center,"party_outgoing_invite",invited_id)==null,"pending invitation displayed; no duplicate candidate button"):stop();return
	if not await action(game.party_disband()):stop();return
	await refresh()
	var leader:Dictionary=npcs[1]
	if str(leader.id)==invited_id:leader=npcs[0]
	fixture(leader,20)
	if not await action(Party.create(game,leader,"QA NPC invitation",true,3)):stop();return
	var incoming:Dictionary=Party.party_of(game,leader);var incoming_id:String=str(incoming.id)
	var low:Array=[0,1,"normal"];var high:Array=goal(Party._goal(game,leader))
	if not ck(Party._gate(game.player,high[2],high[0],high[1])!="" and Party._gate(leader,high[2],high[0],high[1])=="","actual inaccessible advanced goal for player, legitimate for NPC"):stop();return
	if not await action(Party.set_goal(game,leader,low[0],low[1],low[2],3,true)):stop();return
	if not await action(Party.invite(game,leader,"player")):stop();return
	await refresh()
	var accept:Control=meta(ui.center,"party_invite_accept",incoming_id);var decline:Control=meta(ui.center,"party_invite_decline",incoming_id);var detail:Control=meta(ui.center,"party_invitation_detail",incoming_id)
	if not ck(is_instance_valid(accept) and not accept.disabled and not decline.disabled and leader.nick in detail.text,"actual eligible invite with identity and goal"):stop();return
	if not await action(Party.set_goal(game,leader,high[0],high[1],high[2],3,true)):stop();return
	await refresh()
	accept=meta(ui.center,"party_invite_accept",incoming_id);decline=meta(ui.center,"party_invite_decline",incoming_id)
	if not ck(accept.disabled and not decline.disabled and accept.tooltip_text==Party._gate(game.player,high[2],high[0],high[1]),"actual changed goal blocks acceptance but not decline, exact backend reason"):stop();return
	if not await pointer(accept,false) or not ck(active_id().is_empty(),"blocked invite click makes no reservation"):stop();return
	if not await pointer(decline):stop();return
	id=active_id()
	if not ck(await settle(id) and Party._find(incoming.invitations,"player")<0 and current().is_empty(),"decline is real canonical action despite inaccessible goal"):stop();return
	if not await action(Party.set_goal(game,leader,low[0],low[1],low[2],3,true)) or not await action(Party.invite(game,leader,"player")):stop();return
	await refresh()
	if not await pointer(meta(ui.center,"party_invite_accept",incoming_id)):stop();return
	id=active_id()
	if not ck(await settle(id) and str(current().id)==incoming_id and str(current().leader_id)==str(leader.id),"actual eligible acceptance joins invited NPC party"):stop();return
	var disk:Dictionary=game._read_save_data(game._save_absolute())
	if not ck(disk.get("player",{}).get("party_id")==incoming_id and disk.get("activity_data",{}).get("receipts",[]).filter(func(row):return row.get("id")==id).size()==1,"actual durable membership/one receipt; no inherited draft"):stop();return
	stop()
