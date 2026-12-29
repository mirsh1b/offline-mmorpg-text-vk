extends "res://tests/frontier_market_bag_logic_q01_qa.gd"
## Matched original native armory design capture with controlled mid-tier
## real worn gear. All inventory routes, comparisons and actual actions remain.
var baseline:=false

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
		if arg=="--baseline":baseline=true
		if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
	label="%dx%d armory %s"%[resolution.x,resolution.y,"BEFORE" if baseline else "AFTER"]
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	var xdg:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and OS.get_user_data_dir().begins_with(xdg+"/") and game.player.is_empty() and not FileAccess.file_exists(game.save_path),"fresh isolated user data root"):_end();return
	if not out.is_empty() and not check(DisplayServer.get_name()!="headless" and out.is_absolute_path() and DirAccess.make_dir_recursive_absolute(out)==OK,"native captures only"):_end();return
	game.save_path="user://rolling_q05_armory_%d.save"%OS.get_process_id()
	if not check(game.create_character("Дозорный",0,"warrior","QA Арсенал","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual new seeded solo game"):_end();return
	game.set_speed(0);game.player.level=45;game.player.gold=55000
	for slot in E.SLOTS:
		var rarity:int={"weapon":3,"chest":3,"helmet":2,"gloves":2,"boots":2,"ring":1,"amulet":2}[slot]
		var worn:Dictionary=_add_fixture(game.player,slot,rarity,40)
		if not check(not worn.is_empty() and E.equip(game.player,worn.id).get("ok",false),"controlled canonical worn item "+slot):_end();return
	var current:Dictionary=game.player.equipment.gloves.duplicate(true)
	var candidate:Dictionary=_add_fixture(game.player,"gloves",3,40)
	var locked:Dictionary=_add_fixture(game.player,"gloves",4,70)
	var other:Dictionary=_add_fixture(game.player,"ring",3,40)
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
	if not baseline:
		await _raw("01-armory")
		var hero:TextureRect=tagged(ui.center,"armory_actual_hero",true) as TextureRect
		var stage:Control=hero.get_parent() as Control if hero!=null else null
		if not check(hero!=null and hero.texture!=null and stage!=null and stage.get_global_rect().grow(1).encloses(hero.get_global_rect()) and clip.grow(1).encloses(hero.get_global_rect()) and hero.get_meta("hero_body_nominal_display_height",0)>=488 and absf(hero.get_global_rect().get_center().x-clip.get_center().x)<140,"actual enlarged full body centered and not clipped"):_end();return
		var head:Control=tagged(ui.center,"armory_header",true) as Control
		if not check(head!=null and clip.grow(1).encloses(head.get_global_rect()) and contains_text(head,"7 / 7 надето"),"actual header and exact equipment count"):_end();return
		for title in ["Инвентарь","Лучшая экипировка","Коллекции","Облик и ауры","Рассмотреть облик","Сравнить 7 обликов"]:
			var action:Button=find_button(ui.center,title)
			if not check(action!=null and clip.grow(1).encloses(action.get_global_rect()),"fully visible primary armory action "+title):_end();return
	for slot in ui.SLOT_KEYS:
		var card:Control=tagged(ui.center,"hero_loadout_slot",slot) as Control
		var shortcut:Button=tagged(card,"hero_bag_slot",slot) as Button
		if not check(card!=null and shortcut!=null and int(shortcut.get_meta("hero_bag_count"))==_actual_slot_ids(slot).size() and clip.grow(1).encloses(card.get_global_rect()) and clip.grow(1).encloses(shortcut.get_global_rect()),"exact owned count and full above-fold slot "+slot):_end();return
		if not baseline:
			var art:TextureRect=tagged(card,"armory_item_art",slot) as TextureRect
			var upgrade:Button=tagged(card,"upgrade_item_id",game.player.equipment[slot].id) as Button
			var remove:Button=find_button(card,"Снять")
			if not check(art!=null and art.texture!=null and art.size.x>=94 and clip.grow(1).encloses(art.get_global_rect()) and upgrade!=null and remove!=null and clip.grow(1).encloses(upgrade.get_global_rect()) and clip.grow(1).encloses(remove.get_global_rect()),"actual enlarged art and all timed item controls in safe viewport "+slot):_end();return
	if baseline:await _raw("01-armory")
	var details:Label=_label_named(ui.center,"Боевые характеристики")
	if not check(details!=null,"real combat details remain"):_end();return
	ui.center_scroll.ensure_control_visible(details);await frames(3)
	if not baseline:
		# Scroll the real view to its dedicated details chapter, rather than
		# claim the just-visible header proves all the stats/skill cards.
		ui.center_scroll.scroll_vertical+=roundi(details.get_global_rect().position.y-ui.center_scroll.get_global_rect().position.y)
		await frames(3)
		var stat_body:Node=details.get_parent().get_parent()
		var stats:Dictionary=C.stats(game.player)
		for key in ["hp","atk","matk","def","speed","crit","crit_dmg","dodge","lifesteal"]:
			if not check(contains_text(stat_body,ui._stat_name(key)) and contains_text(stat_body,ui._stat_value(key,stats[key])),"actual exact displayed stat "+key):_end();return
		for skill in C.skills(str(game.player.class_id)):
			if not check(contains_text(ui.center,str(skill.name)) and contains_text(ui.center,str(skill.description)),"actual canonical class skill "+str(skill.name)):_end();return
		var more:Button=find_button(ui.center,"Статистика боёв")
		if not check(more!=null and ui.center_scroll.get_global_rect().grow(1).encloses(more.get_global_rect()),"actual details action entirely accessible after scroll"):_end();return
	await _raw("02-details")
	if baseline:_end();return
	# All legacy exact slot navigation and canonical actions must remain.
	if not await press(ui.nav_buttons.get("hero"),"actual hero top again"):_end();return
	if not await press(tagged(ui.center,"hero_bag_slot","gloves") as Button,"one-click compare worn gloves"):_end();return
	if not check(_exact_slot_view("gloves") and _ids(ui.center).has(candidate.id) and _ids(ui.center).has(locked.id) and not _ids(ui.center).has(other.id) and _journal()==initial,"exact slot route clears stale restrictions, includes all real gloves, keeps sort, no mutation"):_end();return
	if not await press(tagged(ui.center,"inventory_item_id",locked.id) as Button,"inspect actual future item"):_end();return
	if not check(find_button(ui.center,"Надеть нельзя").disabled,"actual hero requirements preserved"):_end();return
	if not await press(tagged(ui.center,"inventory_item_id",candidate.id) as Button,"inspect actual suitable candidate"):_end();return
	var projection:Dictionary=Compare.replacement(game.player,candidate)
	if not check(contains_text(ui.center,ui._fmt(projection.gs_after)) and contains_text(ui.center,ui._fmt(projection.power_after)) and _journal()==initial,"exact canonical GS and combat comparison, no mutation"):_end();return
	await _raw("03-exact-worn-glove-comparison")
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
	await _raw("04-empty-slot-routing")
	var snapshot:Dictionary=_journal()
	check(game.save_game() and game.load_game(false) and _journal()==snapshot and _receipt(equip.id,"equip") and _receipt(unequip.id,"unequip"),"exact durable reload, two receipts")
	_end()

func _label_named(node:Node,caption:String)->Label:
	if node is Label and node.text==caption:return node
	for child in node.get_children():
		var found:Label=_label_named(child,caption)
		if found!=null:return found
	return null
