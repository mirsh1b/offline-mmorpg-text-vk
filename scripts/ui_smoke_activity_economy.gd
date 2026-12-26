extends SceneTree
## Focused real UI + Game durable timing smoke, no simulated UI timers or fake
## results. Use an isolated XDG data folder. No 6-hour soak: cancel fast-forward
## while the real sleep is still pending; Game's dedicated tests cover parity.
var ui:Control
var game:Node
var checks:int=0
var failures:int=0
var completions:Array=[]
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg)
func frames()->void:
	for i in range(3):await process_frame
func by_meta(node:Node,key:String)->Array:
	var found:Array=[]
	if node.has_meta(key):found.append(node)
	for child in node.get_children():found.append_array(by_meta(child,key))
	return found
func btn(method:String)->Button:
	for b in by_meta(ui.center,"timed_action"):
		if b.get_meta("timed_action")==method:return b
	return null
func current()->Dictionary:return game.activity_status("player")
func advance_to(ms:int)->void:
	var result:Dictionary=game.activity_process_due_until(ms)
	check(result.get("ok",false),"actual world advances to exact canonical boundary %d"%ms)
	ui._refresh_live()
	await frames()
func _run()->void:
	root.size=Vector2i(1920,1080)
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false;game.activity_worker_count=1
	game.save_path="user://activity_ui_economy_qa.save";game.reset_game()
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames()
	check(game.create_character("UI Время",0,"archer","UI timing smoke","f2p",927431).get("ok",false),"real five-class world and UI")
	game.set_speed(0)
	# Bounded explicit QA wallet for multiple separate paid paths in one test;
	# not a gameplay distribution, item creation or production grant.
	game.player["gold"]=maxi(int(game.player.get("gold",0)),1000)
	game.save_enabled=true;check(game.save_game(),"real durable fixture")
	game.activity_completed.connect(func(o):completions.append(o.duplicate(true)))
	await frames()
	check(ui._timing_enabled() and ui.activity_ui.panel.visible and not current().get("busy",true),"idle status visible")
	ui._go("shop");await frames()
	var shop=btn("buy_gear");check(shop!=null and not shop.disabled,"real purchase UI button available")
	var inventory:int=game.player.get("inventory",[]).size();var gold:int=game.player.get("gold",0)
	var started:Dictionary=ui._action("buy_gear",["weapon"])
	await frames()
	check(started.get("ok",false) and started.get("pending",false),"UI returns actual pending reservation, not purchase result")
	if not started.get("ok",false):quit(1);return
	check(game.player.inventory.size()==inventory and int(game.player.gold)<gold,"prepaid only, no early item")
	check(completions.is_empty() and ui.activity_ui.label.text.contains("Покупка снаряжения") and ui.activity_ui.label.text.contains("пауза"),"real pending text and paused world")
	var blocked=btn("buy_gear");check(blocked!=null and blocked.disabled,"second purchase button disabled")
	check(not ui._action("buy_gear",["weapon"]).get("ok",true),"central action guard rejects double reservation")
	var due:int=current()["active"]["due_ms"];var paid:int=game.player.gold
	await advance_to(due-1)
	check(game.player.inventory.size()==inventory and completions.is_empty(),"one millisecond before due no reward/receipt")
	await advance_to(due)
	check(game.player.inventory.size()==inventory+1 and int(game.player.gold)==paid,"actual purchase settles once without another debit")
	check(completions.size()==1 and completions[0].get("durable",false) and completions[0].get("job_id")==started.get("job_id"),"durable actual receipt exactly once")
	check(not current().get("busy",true) and ui.activity_ui.label.text.contains("Свободен"),"completion releases UI, not inferred reward")
	ui._go("inventory");await frames();var item:Dictionary=game.player.inventory.back()
	ui.selected_item=str(item["id"]);ui._render_center();await frames()
	check(btn("equip")!=null and btn("sell")!=null,"guard metadata on actual owned inventory item commands")
	ui._go("auction");await frames()
	var lots:int=int(game.auction_state.get("listings",[]).size());var list_request:Dictionary=ui._action("auction_list",[str(item["id"]),100,150,60])
	check(list_request.get("ok",false) and list_request.get("pending",false),"actual auction listing is pending")
	if list_request.get("ok",false):
		check(int(game.auction_state.get("listings",[]).size())==lots,"no premature visible lot")
		await advance_to(int(current()["active"]["due_ms"]))
		check(int(game.auction_state.get("listings",[]).size())==lots+1 and not current().get("busy",true),"real lot appears only at due")
	# Paid pack opening must not reveal loot before due OR before durable save.
	ui._go("packs");await frames()
	var key_request:Dictionary=ui._action("buy_pack",["normal",1])
	check(key_request.get("ok",false) and key_request.get("pending",false),"actual paid key pending: "+str(key_request))
	if key_request.get("ok",false):
		await advance_to(int(current()["active"]["due_ms"]))
		var before_open:int=completions.size();var pack_request:Dictionary=ui._action("open_pack",["normal",1])
		check(pack_request.get("ok",false) and pack_request.get("pending",false) and not is_instance_valid(ui.modal),"no pack reveal at accepted reservation")
		if pack_request.get("ok",false):
			var real_path:String=game.save_path;var pack_due:int=current()["active"]["due_ms"]
			game.save_path="user://activity-ui-missing-%d/fail.save"%OS.get_process_id()
			await advance_to(pack_due)
			check(current().get("pending_save",false) and completions.size()==before_open and not is_instance_valid(ui.modal),"failed write: no reveal and no durable success")
			check(ui.activity_ui.save_retry.visible and ui.activity_ui.label.text.contains("сохранения"),"UI shows pending-save blocker and retry")
			ui._go("inventory");check(ui.current_tab=="packs","unconfirmed mutated actor cannot be presented by switching tabs")
			game.save_path=real_path;ui.activity_ui.save_retry.pressed.emit();await frames()
			check(not current().get("pending_save",true) and completions.size()==before_open+1 and completions.back().get("durable",false),"retry publishes one durable overdue pack")
			check(is_instance_valid(ui.modal),"actual pack reveal first appears after durable retry")
			if is_instance_valid(ui.modal):ui._close_modal()
	# Explicit sleep controls never instantly jump or announce wake.
	ui.activity_ui.rest_menu();await frames()
	var rest_nodes=by_meta(ui.modal,"activity_rest_minutes");var sleep_nodes=by_meta(ui.modal,"activity_sleep_minutes")
	check(rest_nodes.size()==3 and sleep_nodes.size()==3,"rest menu offers exact 5/10/15m and 6/7/8h")
	check(rest_nodes.map(func(b):return int(b.get_meta("activity_rest_minutes")))==[5,10,15],"actual short rest choices")
	check(sleep_nodes.map(func(b):return int(b.get_meta("activity_sleep_minutes")))==[360,420,480],"actual sleep choices")
	var before_clock:int=current().get("now_ms",0);sleep_nodes[0].pressed.emit();await frames()
	check(current().get("active",{}).get("kind","")=="sleep" and current().get("now_ms",0)==before_clock,"sleep reserves without advancing world in button click")
	check(ui.activity_ui.forward.visible and ui.activity_ui.label.text.contains("Сон"),"wake advance visible only for actual sleep")
	ui.activity_ui.forward.pressed.emit();await frames()
	check(current().get("fast_forward",false) and ui.activity_ui.forward.text.contains("Стоп"),"advance-to-wake explicit, actual simulated fast-forward")
	ui.activity_ui.forward.pressed.emit();await frames()
	check(not current().get("fast_forward",true) and current().get("active",{}).get("kind","")=="sleep" and game.time_scale==0,"cancel restores pause and retains real sleep job")
	check(not ui._action("buy_gear",["weapon"]).get("ok",true),"sleep rejects overlapping active action")
	check(ui.activity_ui.physiology.visible,"separate actual physiology display")
	game.save_enabled=false
	print("ACTIVITY UI ECONOMY SMOKE ",checks," checks, failures=",failures)
	quit(failures)
