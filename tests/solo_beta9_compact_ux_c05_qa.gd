extends "res://tests/post_beta_provenance_pointer_qa.gd"
## Single actual City/hero text and pointer-hover proof; no world advancement,
## save or item mutation. This headless check does not claim rendered pixels.
func slot_card(node:Node,slot:String)->Control:
	if node is Control and node.has_meta("hero_loadout_slot") and node.get_meta("hero_loadout_slot")==slot:return node
	for child in node.get_children():
		var hit:Control=slot_card(child,slot)
		if hit!=null:return hit
	return null
func title_for(node:Node,name:String)->Label:
	if node is Label and node.is_visible_in_tree() and node.text==name+" ⓘ":return node
	for child in node.get_children():
		var hit:Label=title_for(child,name)
		if hit!=null:return hit
	return null
func _run()->void:
	label="Beta9 compact UX"
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	game.save_path="user://solo_beta9_compact_ux_%d.save"%OS.get_process_id()
	if not check(game.player.is_empty() and game.create_character("QA интерфейс",0,"warrior","QA мир","f2p",928137).get("ok",false),"fresh actual isolated F2P world"):quit(1);return
	game.set_speed(0);root.size=Vector2i(1920,1080)
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(5);ui._close_modal()
	var snapshot:Dictionary=game.player.duplicate(true);var random:int=game.rng.state
	if ui.current_tab!="city" and not await press(ui.nav_buttons.get("city"),"actual city navigation"):quit(failures);return
	check(contains_text(ui.center,"Лидеры виртуального доната") and not contains_text(ui.center,"Властители сервера") and is_instance_valid(find_button(ui.center,"Рейтинг доната")),"actual city names virtual spending, not overall power")
	if not await press(ui.nav_buttons.get("hero"),"actual hero navigation"):quit(failures);return
	for slot in ui.SLOT_KEYS:
		var item:Dictionary=game.player["equipment"].get(slot,{})
		var card:Control=slot_card(ui.center,slot)
		if not check(card!=null and not item.is_empty(),"actual worn item "+slot):continue
		var title:Label=title_for(card,str(item["name"]))
		check(title!=null and title.mouse_filter==Control.MOUSE_FILTER_PASS and title.tooltip_text==ui._item_details(item),"actual worn title exposes exact item details "+slot)
	var ring:Dictionary=game.player["equipment"]["ring"]
	var ring_title:Label=title_for(slot_card(ui.center,"ring"),str(ring["name"]))
	if ring_title!=null:
		ui.center_scroll.ensure_control_visible(ring_title);await frames(3)
		var pos:Vector2=ring_title.get_global_rect().get_center()
		var motion:=InputEventMouseMotion.new();motion.position=pos;motion.global_position=pos;root.push_input(motion,true);await frames(3)
		check(root.gui_get_hovered_control()==ring_title and ring_title.get_tooltip()==ui._item_details(ring),"actual mouse reaches worn-item detail title with correct tooltip")
	else:check(false,"actual ring title missing")
	check(game.player==snapshot and game.rng.state==random and not S.is_busy(game,"player"),"inspection did not unequip/mutate/reserve or draw RNG")
	print("BETA9_COMPACT_UX ",checks-failures,"/",checks," checks, pointer dispatches=",clicks," failures=",failures," renderer=",DisplayServer.get_name())
	quit(failures)
