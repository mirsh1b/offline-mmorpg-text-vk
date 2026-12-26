extends SceneTree
## Actual two-process loopback/ENet + Main scene prototype QA. Shared files
## only rendezvous independent assertions; all world/commands/receipts travel
## through real CoopSession transport. Fresh isolated synthetic profiles.
const S=preload("res://scripts/activity_scheduler.gd")
const W=preload("res://scripts/activity_combat_worker.gd")
var role:String=""
var sync_dir:String=""
var port:int=7000
var session:Node
var game:Node
var ui:Control
var checks:int=0
var failures:int=0
var clicks:int=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->bool:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+role+" "+msg)
	return ok
func stop()->void:
	print("COOP_ENTRYPOINT_QA role=",role," checks=",checks," failures=",failures," actual_pointer_clicks=",clicks)
	quit(0 if failures==0 else 1)
func frames(n:int=3)->void:
	for _i in n:await process_frame
func wait_for(predicate:Callable,label:String,limit:int=30000)->bool:
	var deadline:int=Time.get_ticks_msec()+limit
	while Time.get_ticks_msec()<deadline:
		if bool(predicate.call()):return check(true,label)
		await process_frame
	return check(false,label+" timed out")
func state()->Dictionary:return session.call("status")
func marker_path(name:String)->String:return sync_dir.path_join(name+".bin")
func mark(name:String,data:Dictionary)->bool:
	var dst:String=marker_path(name);var tmp:String=dst+".tmp"
	if FileAccess.file_exists(dst) or FileAccess.file_exists(tmp):return check(false,"rendezvous marker already exists: "+name)
	var file:=FileAccess.open(tmp,FileAccess.WRITE)
	if file==null:return check(false,"rendezvous write "+name)
	file.store_var(data,false);file.close()
	return check(DirAccess.rename_absolute(tmp,dst)==OK,"independent actual rendezvous "+name)
func read_mark(name:String)->Dictionary:
	var f:=FileAccess.open(marker_path(name),FileAccess.READ)
	if f==null:return {}
	var v:Variant=f.get_var(false);f.close()
	return v if v is Dictionary else {}
func await_mark(name:String,limit:int=60000)->bool:
	return await wait_for(func():return FileAccess.file_exists(marker_path(name)),"peer reached "+name,limit)
func control(node:Node,key:String,value:Variant)->Control:
	if node is Control and node.is_visible_in_tree() and node.has_meta(key) and node.get_meta(key)==value:return node
	for c in node.get_children():
		var found:=control(c,key,value)
		if found!=null:return found
	return null
func text_button(node:Node,value:String)->Button:
	if node is Button and node.is_visible_in_tree() and not node.disabled and node.text==value:return node
	for c in node.get_children():
		var found:=text_button(c,value)
		if found!=null:return found
	return null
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
func press(meta:String)->bool:
	return await click(control(ui,"coop_control",meta) as Button,meta)
func fill(meta:String,value:String)->bool:
	var field:=control(ui,"coop_field",meta) as LineEdit
	if not check(is_instance_valid(field),"actual visible form "+meta):return false
	field.text=value;field.text_changed.emit(value)
	return check(field.text==value,"actual form value installed "+meta)
func ring_row(id:String,rows:Array)->Dictionary:
	var found:Array=rows.filter(func(r):return r.get("id","")==id)
	return found[0] if found.size()==1 else {}
func canonical(receipt:Dictionary)->Dictionary:
	var out:Dictionary={}
	for k in ["id","kind","seq","end_ms","digest"]:
		if receipt.has(k):out[k]=receipt[k]
	return out
func host_disk()->Dictionary:
	var d:Variant=game._read_save_data(game._save_absolute())
	return d if d is Dictionary else {}
func local_empty()->bool:
	return game.player.is_empty() and game.npcs.is_empty() and not game.save_enabled and not game.is_processing() and not FileAccess.file_exists(game.save_path)
func host_speed(mult:int)->bool:
	var r:Dictionary=session.call("host_set_speed",mult)
	return check(r.get("ok",false) and int(game.time_scale)==mult and int(state().get("world",{}).get("speed",-1))==mult,"actual authorized host speed "+str(mult))
func create_world(name:String)->bool:
	if not check(is_instance_valid(ui.name_input) and is_instance_valid(ui.server_input),"actual old character creation entrypoint"):return false
	ui.name_input.text=name;ui.server_input.text="QA Local World"
	if not await click(text_button(ui,"ВОЙТИ В МИР"),"actual local hero creation"):return false
	return await wait_for(func():return not game.player.is_empty() and game.npcs.size()==1000 and not game.offline_catchup_active,"actual 1000 NPC authoritative world created",30000)
func host_dungeon()->String:
	if not await click(ui.nav_buttons.get("dungeon") as Button,"actual host dungeon navigation"):return ""
	var b:=first_timed(ui.center,"player_dungeon")
	if not await click(b,"actual host dungeon reserve"):return ""
	var a:Dictionary=game.activity_status("player").get("active",{})
	var id:String=str(a.get("job_id",""))
	if not check(not id.is_empty() and a.get("kind")=="dungeon" and S.job(game,id).get("real_ids",[])==["player"],"actual host actor canonical job"):return ""
	return id
func verify_guest_pending(m:Dictionary,kind:String,actor_id:String)->bool:
	var id:String=str(m.get("job_id",""));var job:Dictionary=S.job(game,id)
	var disk:=host_disk()
	return check(not id.is_empty() and job.get("kind")==kind and job.get("context",{}).get("actor_id")==actor_id and job.get("real_ids",[])==[actor_id] and not job.get("manual",true) and disk.get("activity_data",{}).get("jobs",{}).get(id)==job and m.get("actor_id")==actor_id,"real separate guest "+kind+" reservation present in durable host bytes")
func host_confirm(id:String,actor_id:String,kind:String,name:String)->bool:
	if not await wait_for(func():
		var r:Dictionary=state().get("last_receipt",{})
		return r.get("id")==id and r.get("durable",false), "actual durable guest "+kind+" result",45000):return false
	if not host_speed(0):return false
	var s:=state();var receipt:Dictionary=s["last_receipt"];var ring:Dictionary=ring_row(id,game.activity_data["receipts"])
	var disk:=host_disk()
	var actor:Dictionary=game.get_actor(actor_id)
	var disk_actor:Dictionary={}
	for a in disk.get("npcs",[]):
		if a.get("id")==actor_id:disk_actor=a;break
	if not check(receipt.get("actor_id")==actor_id and receipt.get("kind")==kind and canonical(receipt).size()==5 and canonical(receipt)==ring and ring_row(id,disk.get("activity_data",{}).get("receipts",[]))==ring and S.job(game,id).is_empty() and not disk.get("activity_data",{}).get("jobs",{}).has(id) and not actor.is_empty() and not disk_actor.is_empty() and actor.get("gold")==disk_actor.get("gold") and actor.get("xp")==disk_actor.get("xp") and actor.get("tower")==disk_actor.get("tower"),"host actual ring and physical save exact guest receipt/actor, no duplicate job"):return false
	return mark(name,{"receipt":receipt,"actor":s["guest_actor"],"world":s["world"]})
func guest_reserve(control_id:String,kind:String,actor_id:String,name:String,prior_id:String="")->bool:
	if not await wait_for(func():
		var b:=control(ui,"coop_control",control_id) as Button
		return is_instance_valid(b) and not b.disabled,"actual supported guest control "+kind):return false
	if not await press(control_id):return false
	if not await wait_for(func():
		var s:=state();var ack:Dictionary=s.get("last_ack",{})
		return ack.get("ok",false) and ack.get("durable_reservation",false) and not str(ack.get("job_id","")).is_empty() and ack.get("job_id")!=prior_id and s.get("activity",{}).get("active",{}).get("job_id")==ack.get("job_id"),"guest actual durable "+kind+" reservation ack + current active job",30000):return false
	var ack:Dictionary=state()["last_ack"]
	return check(local_empty(),"guest has no local simulation/world/save after actual "+kind+" command") and mark(name,{"job_id":ack["job_id"],"actor_id":actor_id,"request_seq":ack["request_seq"]})
func guest_confirm(name:String,actor_id:String,kind:String)->bool:
	if not await await_mark(name):return false
	var proof:=read_mark(name);var expected:Dictionary=proof.get("receipt",{})
	if not await wait_for(func():
		var s:=state();var r:Dictionary=s.get("last_receipt",{});var world:Dictionary=s.get("world",{})
		return r.get("id")==expected.get("id") and r.get("durable",false) and world.get("now_ms")==proof.get("world",{}).get("now_ms") and int(world.get("speed",-1))==0,"actual guest receives confirmed host clock/receipt "+kind,30000):return false
	var s:=state()
	if not await wait_for(func():
		var label:=control(ui,"coop_receipt",true) as Label
		return is_instance_valid(label) and label.text.contains(str(expected.get("id",""))),"actual UI shows durably received receipt "+kind):return false
	return check(s.get("actor_id")==actor_id and s.get("actor")==proof.get("actor") and s.get("last_receipt")==expected and canonical(expected).size()==5 and str(expected.get("digest","")).length()==64 and expected.get("kind")==kind and local_empty(),"guest actual mirrored state and exact canonical result proof; no local grant") 
func run_solo()->void:
	if not await press("solo"):stop();return
	if not check(state().get("mode")=="solo" and not state().get("listening",false) and not state().get("connected",false),"ordinary solo chosen without network"):stop();return
	if not await create_world("QA Solo"):stop();return
	if not check(game.save_enabled and game.player.get("id")=="player" and not str(game.save_path).contains("coop") and FileAccess.file_exists(game.save_path),"actual original isolated solo save"):stop();return
	if not await click(ui.header_labels.get("speed_0") as Button,"actual solo pause"):stop();return
	var id:=await host_dungeon()
	if id.is_empty():stop();return
	if not await click(ui.header_labels.get("speed_20") as Button,"actual solo speed x20"):stop();return
	if not await wait_for(func():return not ring_row(id,game.activity_data["receipts"]).is_empty(),"actual original solo dungeon settlement",45000):stop();return
	check(ring_row(id,host_disk().get("activity_data",{}).get("receipts",[]))==ring_row(id,game.activity_data["receipts"]) and state().get("mode")=="solo","original solo durable receipt unchanged by network menu")
	stop()
func run_host()->void:
	var solo_path:String=game.save_path
	if not check(game.player.is_empty() and not FileAccess.file_exists(solo_path),"fresh no original solo save"):stop();return
	if not await press("host_form") or not fill("bind_address","127.0.0.1") or not fill("port",str(port)) or not await press("host_start"):stop();return
	if not check(state().get("mode")=="host" and state().get("listening",false) and state().get("bind_address")=="127.0.0.1" and str(state().get("invite_code","")).length()==32,"actual loopback listener and host-only code"):stop();return
	if not await press("host_world") or not await create_world("QA Host"):stop();return
	if not check(game.player.get("id")=="player" and game.save_enabled and game.save_path!=solo_path and FileAccess.file_exists(game.save_path) and not FileAccess.file_exists(solo_path),"actual separate host save; solo path untouched"):stop();return
	if not await click(ui.header_labels.get("speed_0") as Button,"actual host pause"):stop();return
	var initial_now:int=S.now_ms(game);var initial_seq:int=int(game.activity_data["seq"])
	if not mark("host_ready",{"code":state()["invite_code"],"world":state()["world"],"port":port}):stop();return
	if not await await_mark("mismatch_done"):stop();return
	if not check(not state().get("connected",false) and state().get("guest_actor",{}).is_empty() and S.now_ms(game)==initial_now and int(game.activity_data["seq"])==initial_seq,"wrong protocol never assigned a guest or mutated paused world"):stop();return
	if not mark("mismatch_checked",{}) or not await await_mark("wrong_code_done"):stop();return
	if not check(not state().get("connected",false) and state().get("guest_actor",{}).is_empty() and S.now_ms(game)==initial_now and int(game.activity_data["seq"])==initial_seq,"wrong code never assigned a guest or mutated paused world"):stop();return
	if not mark("negative_checked",{}):stop();return
	if not await await_mark("guest_connected"):stop();return
	var connected:=read_mark("guest_connected")
	var guest_id:String=str(connected["actor_id"])
	if not check(guest_id!="player" and not guest_id.is_empty() and state().get("connected",false) and state().get("guest_actor",{}).get("id")==guest_id and game.get_actor(guest_id).get("id")==guest_id and game.coop_controls_actor(guest_id) and int(game.time_scale)==0,"actual same authoritative world and separately controlled guest; unauthorized speed unchanged"):stop();return
	if not await await_mark("guest_dungeon_reserved"):stop();return
	var m:=read_mark("guest_dungeon_reserved")
	if not verify_guest_pending(m,"dungeon",guest_id):stop();return
	var own:=await host_dungeon()
	if own.is_empty():stop();return
	var gid:String=str(m["job_id"])
	if not check(own!=gid and S.job(game,gid).get("real_ids",[])==[guest_id] and S.job(game,own).get("real_ids",[])==["player"] and not S.job(game,gid).is_empty() and not S.job(game,own).is_empty(),"two actual independent simultaneous jobs in the same paused world"):stop();return
	if not await click(ui.header_labels.get("speed_20") as Button,"actual host UI speed x20"):stop();return
	if not check(game.time_scale==20,"only host UI changed simulation speed"):stop();return
	if not await wait_for(func():return not ring_row(own,game.activity_data["receipts"]).is_empty(),"actual host own dungeon completed",45000):stop();return
	if not await host_confirm(gid,guest_id,"dungeon","dungeon_done"):stop();return
	if not check(ring_row(own,host_disk().get("activity_data",{}).get("receipts",[]))==ring_row(own,game.activity_data["receipts"]),"host independent reward receipt persisted too"):stop();return
	var before_dup:String=W.digest([game.player,game.get_actor(guest_id),game.activity_data,game.rng.state,game.time_min])
	if not mark("duplicate_ready",{}):stop();return
	if not await await_mark("duplicate_sent"):stop();return
	await create_timer(.8).timeout
	if not check(not before_dup.is_empty() and W.digest([game.player,game.get_actor(guest_id),game.activity_data,game.rng.state,game.time_min])==before_dup and ring_row(gid,game.activity_data["receipts"]).size()==5,"actual duplicate network command never reserves or pays twice"):stop();return
	if not mark("duplicate_checked",{}):stop();return
	if not await await_mark("guest_disconnected"):stop();return
	if not await wait_for(func():return not state().get("connected",false),"host observed real disconnect"):stop();return
	if not mark("host_disconnected",{"actor_id":guest_id}):stop();return
	if not await await_mark("guest_reconnected"):stop();return
	if not check(state().get("connected",false) and state().get("guest_actor",{}).get("id")==guest_id and game.coop_controls_actor(guest_id) and canonical(state()["last_receipt"])==ring_row(gid,game.activity_data["receipts"]),"same assigned actor and receipt after actual reconnect"):stop();return
	if not mark("reconnect_checked",{}):stop();return
	for spec in [["rest","rest5"],["tower","tower"]]:
		var kind:String=spec[0]
		if not await await_mark(kind+"_reserved"):stop();return
		var req:=read_mark(kind+"_reserved")
		if not verify_guest_pending(req,kind,guest_id):stop();return
		if kind=="rest" and not check(S.job(game,str(req["job_id"])).get("duration_ms")==300000,"actual requested five game minutes"):stop();return
		if not host_speed(20) or not await host_confirm(req["job_id"],guest_id,kind,kind+"_done"):stop();return
	if not await await_mark("guest_finished"):stop();return
	check(not FileAccess.file_exists(solo_path) and game.save_path!=solo_path and game.coop_controls_actor(guest_id),"host never used local solo save; final separate controlled actor")
	session.disconnect_session()
	stop()
func wrong_protocol(code:String)->bool:
	# The test is an actual incompatible ENet peer in choose mode, not a
	# fabricated local denial or edited host version. Same local RPC path.
	var net:=ENetMultiplayerPeer.new()
	if not check(net.create_client("127.0.0.1",port)==OK,"actual incompatible probe connection created"):return false
	root.multiplayer.multiplayer_peer=net
	if not await wait_for(func():return net.get_connection_status()==MultiplayerPeer.CONNECTION_CONNECTED,"actual incompatible probe connected"):return false
	Callable(session,"_rpc_hello").rpc_id(1,0,code)
	if not await wait_for(func():return net.get_connection_status()==MultiplayerPeer.CONNECTION_DISCONNECTED,"actual incompatible protocol rejected remotely",10000):return false
	net.close();root.multiplayer.multiplayer_peer=OfflineMultiplayerPeer.new()
	return check(state().get("mode")=="choose" and state().get("actor_id","")=="" and game.player.is_empty(),"no guest identity or local world from incompatible network version")
func run_guest()->void:
	if not await await_mark("host_ready"):stop();return
	var ready:=read_mark("host_ready");var code:String=str(ready["code"])
	if not await wrong_protocol(code) or not mark("mismatch_done",{}) or not await await_mark("mismatch_checked"):stop();return
	if not await press("join_form") or not fill("join_address","127.0.0.1") or not fill("port",str(port)):stop();return
	var wrong:String="0".repeat(32) if code!="0".repeat(32) else "f".repeat(32)
	if not fill("code",wrong) or not await press("join_start"):stop();return
	if not await wait_for(func():return state().get("mode")=="choose" and not state().get("connected",false),"actual wrong invitation rejected remotely",15000):stop();return
	if not mark("wrong_code_done",{}) or not await await_mark("negative_checked"):stop();return
	if not await wait_for(func():return control(ui,"coop_field","code")!=null,"real join form after refusal"):stop();return
	if not fill("code",code) or not await press("join_start"):stop();return
	if not await wait_for(func():return state().get("mode")=="guest" and state().get("world_ready",false) and not state().get("actor",{}).is_empty(),"actual authenticated guest assigned a real actor and host state"):stop();return
	var s:=state();var guest_id:String=str(s["actor_id"])
	if not await wait_for(func():
		var actual_label:=control(ui,"coop_actor",true) as Label
		return is_instance_valid(actual_label) and actual_label.text.contains(guest_id),"actual assigned guest identity visible in guest workspace"):stop();return
	if not check(guest_id!="player" and s["actor"]["id"]==guest_id and s["world"].get("server_name")==ready["world"].get("server_name") and s["world"].get("now_ms")==ready["world"].get("now_ms") and int(s["world"]["speed"])==0 and s.get("invite_code","")=="" and not ui.shell.is_visible_in_tree() and local_empty(),"real host snapshot, separate actor, no local Game shell/save, no code leak"):stop();return
	if not check(not session.call("submit","set_speed",{"mult":20}).get("ok",false) and not session.call("host_set_speed",20).get("ok",false) and int(state()["world"]["speed"])==0,"guest speed commands rejected, host clock remains paused"):stop();return
	if not mark("guest_connected",{"actor_id":guest_id}) or not await guest_reserve("dungeon","dungeon",guest_id,"guest_dungeon_reserved"):stop();return
	if not await guest_confirm("dungeon_done",guest_id,"dungeon"):stop();return
	var first:Dictionary=state()["last_receipt"];var first_id:String=first["id"]
	if not await await_mark("duplicate_ready"):stop();return
	# Actual repeated previously acknowledged command with same sequence and
	# same authenticated connection. No UI retry or fresh action requested.
	Callable(session,"_rpc_command").rpc_id(1,session.get("_session_id"),session.get("_epoch"),int(session.get("_next_seq")),"dungeon",{})
	if not mark("duplicate_sent",{}) or not await await_mark("duplicate_checked"):stop();return
	if not check(state().get("last_receipt")==first and local_empty(),"duplicate preserves actual mirrored receipt"):stop();return
	if not await press("disconnect") or not mark("guest_disconnected",{}) or not await await_mark("host_disconnected"):stop();return
	if not await wait_for(func():return control(ui,"coop_field","code")!=null,"actual reconnect form"):stop();return
	if not fill("code",code) or not await press("join_start"):stop();return
	if not await wait_for(func():return state().get("mode")=="guest" and state().get("actor_id")==guest_id and state().get("last_receipt",{}).get("id")==first_id and state().get("world_ready",false),"actual reconnect retains same assigned hero and last genuine receipt"):stop();return
	if not check(state()["last_receipt"]==first and local_empty(),"reconnect exact existing receipt, not a new character or reward"):stop();return
	if not mark("guest_reconnected",{}) or not await await_mark("reconnect_checked"):stop();return
	var prior:String=first_id
	for spec in [["rest","rest5"],["tower","tower"]]:
		var kind:String=spec[0]
		var prior_clock:int=int(state().get("world",{}).get("now_ms",-1))
		if not await guest_reserve(spec[1],kind,guest_id,kind+"_reserved",prior):stop();return
		if kind=="rest" and not await wait_for(func():
			var w:Dictionary=state().get("world",{})
			return int(w.get("speed",-1))==20 and int(w.get("now_ms",-1))>prior_clock,"actual guest receives advancing host x20 canonical time during five-minute rest",18000):stop();return
		if not await guest_confirm(kind+"_done",guest_id,kind):stop();return
		prior=str(state()["last_receipt"]["id"])
	if not mark("guest_finished",{}):stop();return
	stop()
func _run()->void:
	Engine.max_fps=60;root.size=Vector2i(1920,1080)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):role=arg.trim_prefix("--role=")
		if arg.begins_with("--sync-dir="):sync_dir=arg.trim_prefix("--sync-dir=")
		if arg.begins_with("--port="):port=int(arg.trim_prefix("--port="))
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var expected:String=OS.get_environment("C04_COOP_QA_XDG").simplify_path()
	var user_root:String=ProjectSettings.globalize_path("user://").simplify_path()
	if not check(role in ["solo","host","guest"] and expected.is_absolute_path() and expected==xdg and user_root.begins_with(expected.trim_suffix("/")+"/") and sync_dir.is_absolute_path() and DirAccess.dir_exists_absolute(sync_dir) and "--coop-test-mode" in OS.get_cmdline_user_args(),"explicit isolated synthetic profile and actual test-mode entry"):stop();return
	session=root.get_node_or_null("CoopSession");game=root.get_node_or_null("Game")
	if not check(session!=null and game!=null and state().get("mode")=="choose" and game.player.is_empty(),"actual integrated core and no preexisting local world"):stop();return
	if not check(change_scene_to_file("res://scenes/main.tscn")==OK,"actual project Main scene entrypoint"):stop();return
	if not await wait_for(func():return current_scene!=null and control(current_scene,"coop_control","solo")!=null,"actual Main mode chooser loaded"):stop();return
	ui=current_scene as Control
	match role:
		"solo":await run_solo()
		"host":await run_host()
		"guest":await run_guest()
