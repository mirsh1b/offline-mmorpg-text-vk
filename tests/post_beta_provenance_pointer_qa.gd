extends SceneTree
## Actual main UI, viewport mouse input, real canonical source auction and
## typed direct reply. Headless hit-testing is not Windows native rendering.
const S=preload("res://scripts/activity_scheduler.gd")
const W=preload("res://scripts/activity_combat_worker.gd")
var game:Node
var ui:Control
var checks:=0
var failures:=0
var clicks:=0
var label:=""

func _initialize()->void:_run.call_deferred()
func check(ok:bool,message:String)->bool:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",label," ",message)
	return ok
func frames(n:int=3)->void:
	for i in n:await process_frame
func find_button(node:Node,caption:String)->Button:
	if node is Button and node.text==caption and node.is_visible_in_tree():return node
	for child in node.get_children():
		var found:Button=find_button(child,caption)
		if found!=null:return found
	return null
func find_input(node:Node,caption:String)->LineEdit:
	if node is LineEdit and node.placeholder_text==caption and node.is_visible_in_tree():return node
	for child in node.get_children():
		var found:LineEdit=find_input(child,caption)
		if found!=null:return found
	return null
func contains_text(node:Node,fragment:String)->bool:
	if node is Label or node is RichTextLabel:
		if node.is_visible_in_tree() and str(node.text).contains(fragment):return true
	for child in node.get_children():
		if contains_text(child,fragment):return true
	return false
func press(button:Button,desc:String)->bool:
	if not check(is_instance_valid(button) and button.is_visible_in_tree() and not button.disabled,"actionable "+desc):return false
	if ui.center.is_ancestor_of(button):
		ui.center_scroll.ensure_control_visible(button)
		await frames(2)
	if not is_instance_valid(button):return check(false,"stale button "+desc)
	var pos:Vector2=button.get_global_rect().get_center()
	if ui.center.is_ancestor_of(button):
		var panel:Rect2=ui.center_scroll.get_global_rect()
		if not check(pos.x>=panel.position.x and pos.x<=panel.end.x,"inside horizontal visible auction/chat panel "+desc):return false
	var count:=[0]
	button.pressed.connect(func():count[0]+=1,CONNECT_ONE_SHOT)
	var motion:=InputEventMouseMotion.new();motion.position=pos;motion.global_position=pos;root.push_input(motion,true)
	await frames(1)
	for down in [true,false]:
		var event:=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT;event.pressed=down;event.position=pos;event.global_position=pos;root.push_input(event,true)
		await frames(1)
	await frames(2)
	if count[0]==1:clicks+=1
	print("POINTER ",label," ",desc," pos=",pos," count=",count[0])
	return check(count[0]==1,"exactly one real pointer dispatch "+desc)
func _advance(ms:int)->bool:
	var result:Dictionary=game.activity_process_due_until(ms)
	return check(result.get("ok",false),"actual canonical due "+str(ms)+" "+str(result.get("error","")))
func _settle(ticket:Dictionary)->bool:
	if not check(ticket.get("ok",false) and ticket.get("pending",false),"real reservation "+str(ticket.get("error",""))):return false
	var job:Dictionary=S.job(game,ticket["job_id"])
	return _advance(job["end_ms"])
func _npc_lot(index:int,price:int)->Dictionary:
	# Explicit controlled QA wallet and online interval; existing real source
	# creates and lists the item and pays its actual quoted gold/fees.
	var actor:Dictionary=game.npcs[index];actor["online"]=true;actor["gold"]=10000
	actor["energy"]=100.0;actor["energy_time"]=game.time_min;actor["session_end"]=game.time_min+120.0;actor["break_until"]=0.0
	S.transition_presence(game,str(actor["id"]),true)
	if not _settle(game.activity_start_economy(actor,"buy_gear",{"slot":"ring"})):return {}
	var item:Dictionary=actor["inventory"].back()
	if not _settle(game.activity_start_economy(actor,"auction_list",{"item_id":item["id"],"start_price":price,"buy_now":price,"duration":180})):return {}
	for lot in game.auction_state["listings"]:
		if lot["item"]["id"]==item["id"]:return {"seller":actor["id"],"nick":actor["nick"],"lot_id":lot["id"],"item_id":item["id"],"price":price}
	return {}
func _search(lot:Dictionary)->bool:
	if ui.current_tab!="auction":
		if not await press(ui.nav_buttons.get("auction"),"navigate actual auction"):return false
	var field:LineEdit=find_input(ui.center,"Название предмета или продавца")
	if not check(is_instance_valid(field),"actual market search field"):return false
	field.text=lot["nick"]
	if not await press(find_button(ui.center,"Найти"),"exact seller search"):return false
	return check(ui.auction_ui.query==lot["nick"],"exact selected seller filter")
func _exercise(lot:Dictionary,res:Vector2i)->void:
	root.size=res;label="%dx%d"%[res.x,res.y]
	await frames(5)
	print("VIEWPORT ",label," actual=",root.size," logical=",ui.size," renderer=",DisplayServer.get_name())
	if not await _search(lot):return
	var before:String=W.digest([game.player,game.auction_state,game.rng.state,game.activity_data])
	if not await press(find_button(ui.center,"Факты рынка"),"open actual market facts"):return
	check(ui.auction_ui.detailed_item_id==lot["item_id"] and contains_text(ui.center,"Это заявки, не цены завершённых продаж."),"actual selected real lot details separates asks")
	check(W.digest([game.player,game.auction_state,game.rng.state,game.activity_data])==before,"pointer read-only market facts no mutation or RNG")
	var prior_messages:int=game.dialogue_messages().size()
	var preview:Dictionary=game.contextual_dialogue_preview(lot["seller"],"ask_lot",lot["lot_id"],"direct")
	if prior_messages>0:
		var ask:Button=find_button(ui.center,"Спросить продавца")
		var wait_ms:int=int(preview.get("cooldown_remaining_ms",0))
		check(not preview.get("ok",false) and wait_ms>0 and is_instance_valid(ask) and ask.disabled,"actual cooldown truthfully disables new seller question")
		var blocked_typed:bool=false;var generic_trade:bool=false
		for option in game.chat_replies("Торговля",lot["seller"],{"actor_id":lot["seller"]}):
			if option["id"]=="typed:ask_lot" and not option["enabled"]:blocked_typed=true
			if option["id"]=="trade":generic_trade=true
		check(blocked_typed and not generic_trade,"same actual cooldown cannot fall through generic trade reply")
		if wait_ms>0:
			check(_advance(S.now_ms(game)+wait_ms),"advance the existing exact canonical cooldown, no reset")
			ui._refresh_live();await frames(3)
		check(game.contextual_dialogue_preview(lot["seller"],"ask_lot",lot["lot_id"],"direct").get("ok",false),"actual cooldown elapsed, available again")
	if not await press(find_button(ui.center,"Спросить продавца"),"actual seller direct reply button"):return
	var id:String=game.activity_data["busy"].get("player","")
	var job:Dictionary=S.job(game,id)
	if not check(job.get("kind")=="chat_reply" and job.get("context",{}).get("adapter")=="world_dialogue_v1" and job["context"]["intent"]["target"]==lot["seller"] and job["context"]["intent"]["source_id"]==lot["lot_id"] and int(job["end_ms"])-int(job["start_ms"])==1000,"pointer starts exact real sourced one-second reply"):return
	check(game.dialogue_messages().size()==prior_messages,"no premature private response")
	if not _advance(job["end_ms"]):return
	await frames(3)
	check(game.dialogue_messages().size()==prior_messages+2,"real private response after durable receipt")
	if not await press(ui.nav_buttons.get("chat"),"navigate actual existing chat"):return
	if not await press(find_button(ui.center,"Личное"),"select typed private channel"):return
	var entries:Array=ui.chat_ui._entries()
	check(ui.chat_ui.channel=="Личное" and entries.size()==prior_messages+2 and entries.back().get("dialogue_receipt")==id and contains_text(ui.center,"Выкуп"),"actual private channel renders actual seller reply")
	if not await _search(lot):return
	var buy_caption:String="Выкупить: %s зол."%ui._fmt(lot["price"])
	if not await press(find_button(ui.center,buy_caption),"actual buy-now pointer"):return
	id=game.activity_data["busy"].get("player","")
	job=S.job(game,id)
	if not check(job.get("kind")=="auction_buy" and job.get("context",{}).get("args",{}).get("listing_id")==lot["lot_id"],"real exact auction-buy reservation"):return
	if not _advance(job["end_ms"]):return
	await frames(3)
	var actual:Dictionary=game.market_observation(lot["item_id"])
	var found:bool=false
	for row in actual.get("sold",[]):
		if row["item_id"]==lot["item_id"] and row["price"]==lot["price"]:found=true
	check(actual.get("ok",false) and found and actual["custody"]["custody"]["custodian"]=="player","real post-pointer sale, exact gold and physical item custody")
	check(not game.contextual_dialogue_preview(lot["seller"],"ask_lot",lot["lot_id"],"direct").get("ok",false),"sold source now unavailable, cannot issue stale reply")
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	game.save_path="user://post_beta_provenance_pointer_%d.save"%OS.get_process_id()
	check(game.create_character("QA кнопки",0,"warrior","QA рынок","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual world with 1000 NPC")
	game.set_speed(0);game.player["gold"]=10000
	var lots:Array=[]
	for i in 3:
		var lot:Dictionary=_npc_lot(i,200+i*50)
		if not check(not lot.is_empty(),"actual NPC lot for pointer fixture"):quit(1);return
		lots.append(lot)
	game.save_enabled=true
	if not check(game.save_game(),"actual isolated initial durable save"):quit(1);return
	root.size=Vector2i(1920,1080)
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui)
	await frames(5)
	ui._close_modal()
	var resolutions:Array=[Vector2i(1920,1080),Vector2i(2560,1440),Vector2i(1280,720)]
	for i in resolutions.size():await _exercise(lots[i],resolutions[i])
	check(game.dialogue_messages().size()==6,"three real direct conversations, no extra stream")
	game.save_enabled=false
	print("POST_BETA_PROVENANCE_POINTER ",checks-failures,"/",checks," checks, pointer dispatches=",clicks," failures=",failures)
	quit(failures)
