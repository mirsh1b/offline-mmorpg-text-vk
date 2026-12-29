extends "res://tests/frontier_market_bag_logic_q01_qa.gd"
## Actual hero loadout shortcuts to exact physical inventory slots. The
## controlled high-level starting gear uses canonical owned-item APIs; all
## user equip/remove actions and receipts are settled through Main.

func _opt(key:String)->OptionButton:return tagged(ui.center,"inventory_option",key) as OptionButton
func _ids(node:Node)->Array:
	var ids:Array=[]
	if node.has_meta("inventory_item_id"):ids.append(str(node.get_meta("inventory_item_id")))
	for child in node.get_children():ids.append_array(_ids(child))
	return ids
func _actual_slot_ids(slot:String)->Array:
	return game.player.inventory.filter(func(item):return str(item.get("slot",""))==slot).map(func(item):return str(item.id))
func _exact_slot_view(slot:String)->bool:
	var shown:Array=_ids(ui.center);var expected:Array=_actual_slot_ids(slot)
	shown.sort();expected.sort()
	return ui.current_tab=="inventory" and shown==expected and _opt("slot").selected==ui.SLOT_KEYS.find(slot)+1 and _opt("availability").selected==0 and ui.inventory_filter==-1 and ui.inventory_query.is_empty() and _opt("sort").selected==1
func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--size=1600x900":resolution=Vector2i(1600,900)
		if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
	label="%dx%d slot route"%[resolution.x,resolution.y]
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	var xdg:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and OS.get_user_data_dir().begins_with(xdg+"/") and game.player.is_empty() and not FileAccess.file_exists(game.save_path),"fresh isolated user data root"):_end();return
	if not out.is_empty() and not check(DisplayServer.get_name()!="headless" and out.is_absolute_path() and DirAccess.make_dir_recursive_absolute(out)==OK,"native captures only"):_end();return
	game.save_path="user://rolling_q05_slot_route_%d.save"%OS.get_process_id()
	if not check(game.create_character("Рыцарь",0,"warrior","QA Slot","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual new seeded solo game"):_end();return
	game.set_speed(0);game.player.level=65;game.player.gold=10000
	for slot in E.SLOTS:
		var worn:Dictionary=_add_fixture(game.player,slot,4,60)
		if not check(not worn.is_empty() and E.equip(game.player,worn.id).get("ok",false),"controlled canonical worn item "+slot):_end();return
	var current:Dictionary=game.player.equipment.gloves.duplicate(true)
	var candidate:Dictionary=_add_fixture(game.player,"gloves",5,60)
	var locked:Dictionary=_add_fixture(game.player,"gloves",5,90)
	var other:Dictionary=_add_fixture(game.player,"ring",3,60)
	if not check(not candidate.is_empty() and not locked.is_empty() and not other.is_empty(),"real owned candidate, future-level item and unrelated slot"):_end();return
	game.save_enabled=true
	if not check(game.save_game(),"actual isolated initial commit"):_end();return
	root.borderless=true;root.size=resolution;root.position=Vector2i.ZERO
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(5);ui._close_modal()
	if not await press(ui.nav_buttons.get("inventory"),"enter actual bag first"):_end();return
	var initial:Dictionary=_journal()
	if not await _option(_opt("sort"),1) or not await _option(_opt("slot"),ui.SLOT_KEYS.find("ring")+1) or not await _option(_opt("availability"),2) or not await _option(tagged(ui.center,"inventory_rarity_filter",true) as OptionButton,6):_end();return
	if not await _enter(find_input(ui.center,"Поиск предметов"),"не существует") or not await press(find_button(ui.center,"Найти"),"apply unrelated old search"):_end();return
	if not check(_ids(ui.center).is_empty() and _journal()==initial,"unrelated old constraints do not mutate inventory"):_end();return
	if not await press(ui.nav_buttons.get("hero"),"enter actual hero loadout"):_end();return
	var clip:Rect2=ui.center_scroll.get_global_rect()
	for slot in ui.SLOT_KEYS:
		var card:Control=tagged(ui.center,"hero_loadout_slot",slot) as Control
		var shortcut:Button=tagged(card,"hero_bag_slot",slot) as Button
		if not check(card!=null and shortcut!=null and int(shortcut.get_meta("hero_bag_count"))==_actual_slot_ids(slot).size() and clip.grow(1).encloses(card.get_global_rect()) and clip.grow(1).encloses(shortcut.get_global_rect()),"exact owned count and full above-fold slot "+slot):_end();return
	await _raw("01-equipped-slot-shortcuts")
	if not await press(tagged(ui.center,"hero_bag_slot","gloves") as Button,"one-click compare worn gloves"):_end();return
	if not check(_exact_slot_view("gloves") and _ids(ui.center).has(candidate.id) and _ids(ui.center).has(locked.id) and not _ids(ui.center).has(other.id) and _journal()==initial,"exact slot route clears stale restrictions, includes all real gloves, keeps sort, no mutation"):_end();return
	if not await press(tagged(ui.center,"inventory_item_id",locked.id) as Button,"inspect actual future item"):_end();return
	if not check(find_button(ui.center,"Надеть нельзя").disabled,"actual hero requirements preserved"):_end();return
	if not await press(tagged(ui.center,"inventory_item_id",candidate.id) as Button,"inspect actual suitable candidate"):_end();return
	var projection:Dictionary=Compare.replacement(game.player,candidate)
	if not check(contains_text(ui.center,ui._fmt(projection.gs_after)) and contains_text(ui.center,ui._fmt(projection.power_after)) and _journal()==initial,"exact canonical GS and combat comparison, no mutation"):_end();return
	await _raw("02-exact-worn-glove-comparison")
	if not await press(find_button(ui.center,"Надеть"),"equip exact compared glove"):_end();return
	var equip:Dictionary=_job("equip")
	if equip.is_empty() or not _advance(int(equip.end_ms)) or not check(game.player.equipment.gloves.id==candidate.id and C.power(game.player)==projection.power_after and _actual_slot_ids("gloves").has(current.id) and _receipt(equip.id,"equip"),"real equip matches exact comparison and previous worn item returns to bag"):_end();return
	if not await press(ui.nav_buttons.get("hero"),"return hero after wear"):_end();return
	var glove_card:Control=tagged(ui.center,"hero_loadout_slot","gloves") as Control
	if not check(int((tagged(glove_card,"hero_bag_slot","gloves") as Button).get_meta("hero_bag_count"))==_actual_slot_ids("gloves").size(),"actual count reflects settled equipment swap"):_end();return
	if not await press(find_button(glove_card,"Снять"),"remove exact glove"):_end();return
	var unequip:Dictionary=_job("unequip")
	if unequip.is_empty() or not _advance(int(unequip.end_ms)) or not check(game.player.equipment.get("gloves",{}).is_empty() and _actual_slot_ids("gloves").has(candidate.id) and _receipt(unequip.id,"unequip"),"actual unequip receipt and returned item"):_end();return
	await frames(3)
	var empty_button:Button=tagged(ui.center,"hero_bag_slot","gloves") as Button
	if not check(empty_button!=null and empty_button.text.begins_with("Найти в сумке") and int(empty_button.get_meta("hero_bag_count"))==_actual_slot_ids("gloves").size(),"empty slot uses actual count and exact route too"):_end();return
	if not await press(empty_button,"one-click from empty glove slot") or not check(_exact_slot_view("gloves"),"all actual same-slot items visible from empty slot"):_end();return
	await _raw("03-empty-slot-routing")
	var snapshot:Dictionary=_journal()
	check(game.save_game() and game.load_game(false) and _journal()==snapshot and _receipt(equip.id,"equip") and _receipt(unequip.id,"unequip"),"exact durable reload, two receipts")
	_end()
