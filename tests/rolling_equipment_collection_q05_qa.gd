extends "res://tests/frontier_market_bag_logic_q01_qa.gd"
## Actual collection book: durable discoveries are not current holdings. Real
## controlled owned set pieces; actual vendor sale and claim receipts settle
## through Main. Never display undiscovered boss names or fabricate unlocks.
func _collection(id:String)->Control:return tagged(ui.center,"premium_collection_id",id) as Control
func _chip(id:String,slot:String)->Control:return tagged(ui.center,"collection_slot_record",id+":"+slot) as Control
func _state(id:String,slot:String,expected:String,known:bool)->bool:
	var chip:Control=_chip(id,slot)
	return chip!=null and chip.get_meta("collection_record_known")==known and chip.get_meta("collection_record_state")==expected and contains_text(chip,expected)
func _mask_matches(id:String,discovered:Array,accent:Color)->bool:
	var row:Control=tagged(_collection(id),"collection_progress_mask",true) as Control
	if row==null or row.get_child_count()!=ui.SLOT_KEYS.size():return false
	for i in range(ui.SLOT_KEYS.size()):
		var segment:ColorRect=row.get_child(i) as ColorRect
		if segment==null or segment.color!=(accent if ui.SLOT_KEYS[i] in discovered else Color("344650")):return false
	return true
func _entry(id:String)->Dictionary:
	for row in E.collection_catalog(game.player):
		if row.id==id:return row
	return {}
func _header_exact()->bool:
	var rows:Array=E.collection_catalog(game.player)
	var caption:Label=tagged(ui.center,"collection_reward_status",true) as Label
	return caption!=null and caption.text=="Награды получены: %d / %d · Собрано, ждёт награды: %d"%[rows.filter(func(a):return a.claimed).size(),rows.size(),rows.filter(func(a):return a.can_claim).size()]
func _show_collections()->bool:
	return await press(ui.nav_buttons.get("hero"),"actual hero") and await press(find_button(ui.center,"Коллекции"),"actual collection book link")
func _show_card(id:String)->bool:
	var card:Control=_collection(id)
	if not check(card!=null,"actual collection card "+id):return false
	ui.center_scroll.ensure_control_visible(card);await frames(3)
	if not check(ui.center_scroll.get_global_rect().grow(1).encloses(card.get_global_rect()),"actual card fits viewport "+id):return false
	for slot in E.SLOTS:
		var chip:Control=_chip(id,slot)
		if chip!=null and not check(card.get_global_rect().grow(1).encloses(chip.get_global_rect()),"slot chip inside card "+slot):return false
	return true
func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--size=1600x900":resolution=Vector2i(1600,900)
		if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
	label="%dx%d collection records"%[resolution.x,resolution.y]
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	var xdg:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and OS.get_user_data_dir().begins_with(xdg+"/") and game.player.is_empty() and not FileAccess.file_exists(game.save_path),"fresh isolated user data root"):_end();return
	if not out.is_empty() and not check(DisplayServer.get_name()!="headless" and out.is_absolute_path() and DirAccess.make_dir_recursive_absolute(out)==OK,"native captures only"):_end();return
	game.save_path="user://rolling_q05_collection_%d.save"%OS.get_process_id()
	if not check(game.create_character("Собиратель",0,"warrior","QA Collection","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual new seeded solo game"):_end();return
	game.set_speed(0);game.player.level=45;game.player.gold=5000
	var sale_item:Dictionary={}
	for slot in E.SLOTS:
		var rarity:int=4 if slot in ["ring","chest"] else 3
		var weights:Array=[0,0,0,0,0,0];weights[rarity]=100
		var item:Dictionary=E.generate_item(40,weights,game.rng,"QA controlled owned set fixture",slot,"warrior","vanguard",1.0)
		if not check(item.set_id=="vanguard" and E.assign_reward_item(game.player,item).get("ok",false),"actual canonical discovered set piece "+slot):_end();return
		if slot in ["weapon","helmet"]:
			if not check(E.equip(game.player,item.id).get("ok",false),"canonical controlled worn set piece "+slot):_end();return
		if slot=="ring":sale_item=item
	if not check(not sale_item.is_empty() and _entry("vanguard_collection").progress==7 and _entry("vanguard_collection").can_claim and _entry("legendary_wardrobe").progress==2 and _entry("boss_relics").progress==0,"canonical set complete, legendary two, boss undiscovered"):_end();return
	game.save_enabled=true
	if not check(game.save_game(),"actual isolated initial commit"):_end();return
	root.borderless=true;root.size=resolution;root.position=Vector2i.ZERO
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(5);ui._close_modal()
	var initial:Dictionary=_journal()
	if not await _show_collections():_end();return
	if not check(_mask_matches("legendary_wardrobe",["chest","ring"],ui.TEAL) and _mask_matches("vanguard_collection",ui.SLOT_KEYS,ui.GREEN) and tagged(_collection("boss_relics"),"collection_progress_mask",true)==null,"exact slot-aligned bars, anonymous boss retains count-only display"):_end();return
	if not check(_header_exact() and _state("vanguard_collection","weapon","Надето",true) and _state("vanguard_collection","helmet","Надето",true) and _state("vanguard_collection","ring","В сумке",true) and _state("legendary_wardrobe","chest","В сумке",true) and _state("legendary_wardrobe","weapon","Не открыто",false),"actual discovered, worn, held and undiscovered states from true book and holdings"):_end();return
	var boss:Control=_collection("boss_relics")
	var known:Label=tagged(boss,"collection_known_names","boss_relics") as Label
	var undisclosed:bool=known!=null and known.text.contains("пока нет") and known.text.contains("До награды осталось: 5")
	for name in E.UNIQUE_BOSS_ITEMS:undisclosed=undisclosed and not known.text.contains(str(name)) and not known.tooltip_text.contains(str(name))
	if not check(undisclosed and _journal()==initial,"no unknown boss names or fake unlocks; actual read-only view"):_end();return
	if not await _show_card("vanguard_collection"):_end();return
	await _raw("01-recorded-current-holdings")
	if not await press(ui.nav_buttons.get("inventory"),"navigate physical bag to sell real discovery") or not await press(tagged(ui.center,"inventory_item_id",sale_item.id) as Button,"select exact discovered ring"):_end();return
	var price:int=int(sale_item.sell_price);var gold:int=game.player.gold
	if not await press(find_button(ui.center,"Продать за "+ui._fmt(price)),"actual sale of discovered ring"):_end();return
	var sale:Dictionary=_job("sell")
	if sale.is_empty() or not check(game.player.gold==gold and sale.context.args.get("item_ids",[])==[sale_item.id],"actual sale reservation of exact ring, no early payment") or not _advance(int(sale.end_ms)):_end();return
	if not check(E.find_item(game.player,sale_item.id).is_empty() and game.player.gold==gold+price and _receipt(sale.id,"sell") and _entry("vanguard_collection").progress==7 and _entry("legendary_wardrobe").progress==2,"real sold item no longer owned, discovery retained canonically"):_end();return
	if not await _show_collections():_end();return
	if not check(_mask_matches("legendary_wardrobe",["chest","ring"],ui.TEAL),"sold item's segment still aligns with historical discovery chip"):_end();return
	if not check(_state("vanguard_collection","ring","Открыто",true) and _state("legendary_wardrobe","ring","Открыто",true) and _state("vanguard_collection","weapon","Надето",true) and _state("legendary_wardrobe","chest","В сумке",true) and _header_exact(),"historical sold discovery visibly distinct from current ownership"):_end();return
	if not await _show_card("legendary_wardrobe"):_end();return
	await _raw("02-historical-legendary-discovery")
	var row:Dictionary=_entry("vanguard_collection");var reward:Dictionary=row.rewards
	var crystals:int=game.player.crystals;gold=game.player.gold
	var keys:int=int(game.player.keys.elite)
	var aura_before:Array=E.cosmetics_catalog(game.player).filter(func(x):return x.id=="aura_set")
	if not check(aura_before.size()==1 and not aura_before[0].unlocked,"legitimate completed book does not falsely grant claimed aura"):_end();return
	if not await press(find_button(_collection("vanguard_collection"),"Получить награду"),"claim real completed collection"):_end();return
	var claim:Dictionary=_job("collection_claim")
	if claim.is_empty() or not check(claim.context.args.collection_id=="vanguard_collection" and not game.player.collection_claimed.get("vanguard_collection",false) and game.player.gold==gold and game.player.crystals==crystals,"real collection reservation, no premature reward") or not _advance(int(claim.end_ms)):_end();return
	var aura_after:Array=E.cosmetics_catalog(game.player).filter(func(x):return x.id=="aura_set")
	if not check(game.player.collection_claimed.get("vanguard_collection",false) and game.player.gold==gold+int(reward.gold) and game.player.crystals==crystals+int(reward.crystals) and int(game.player.keys.elite)==keys+int(reward.keys.elite) and reward.title in game.player.titles and aura_after[0].unlocked and _receipt(claim.id,"collection_claim"),"actual exact reward/title/earned aura and one receipt"):_end();return
	await frames(3)
	if not check(_header_exact() and find_button(_collection("vanguard_collection"),"Получено").disabled and _state("vanguard_collection","ring","Открыто",true),"updated truthful reward header, claimed disabled, historical record retained"):_end();return
	if not await _show_card("vanguard_collection"):_end();return
	await _raw("03-claimed-real-reward")
	var snapshot:Dictionary=_journal()
	check(game.save_game() and game.load_game(false) and _journal()==snapshot and _receipt(sale.id,"sell") and _receipt(claim.id,"collection_claim"),"exact durable reload and two receipts")
	_end()
