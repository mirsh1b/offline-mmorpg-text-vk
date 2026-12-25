extends SceneTree

func _initialize()->void:
	call_deferred("run")

func find_reveal(node:Node):
	if node.has_method("_page_total") and node.has_method("skip"):return node
	for c in node.get_children():
		var result=find_reveal(c)
		if result!=null:return result
	return null

func run()->void:
	var game=root.get_node("Game")
	game.save_enabled=false
	var ui=load("res://scenes/main.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	game.create_character("Тестовый Кит",1,"mage","Нагрузочный QA","sandbox",2026)
	game.set_speed(0)
	await process_frame
	var start_events=game.events.size()
	var Economy=load("res://scripts/economy.gd")
	var offer_amount=1
	for offer in Economy.crystal_offers():
		if offer.get("id","")=="whale":offer_amount=int(offer.get("crystals",1));break
	var cost=1800*1000
	var remaining=ceili(float(cost)/maxi(1,offer_amount))
	while remaining>0:
		var batch=mini(100,remaining)
		if not game.buy_crystals("whale",batch).get("ok",false):printerr("BULK currency purchase failed");quit(1);return
		remaining-=batch
	if not game.buy_pack("mythic",1000).get("ok",false):printerr("BULK key purchase failed");quit(2);return
	var before_rare=game.rare_drops.size()
	var before_inventory=game.player.inventory.size()
	ui._go("packs")
	var t=Time.get_ticks_msec()
	var result=game.open_pack("mythic",-1)
	var elapsed=Time.get_ticks_msec()-t
	if not result.get("ok",false) or result.get("items",[]).size()!=1000:printerr("BULK open failed ",result.get("error",""));quit(3);return
	await process_frame
	var reveal=find_reveal(ui.modal)
	if reveal==null:printerr("BULK reveal missing");quit(4);return
	reveal.skip()
	await process_frame
	var page_count=reveal._page_total()
	var card_count=reveal._cards.size()
	if page_count!=50 or card_count>20:printerr("BULK reveal invalid ",page_count," ",card_count);quit(5);return
	reveal._show_page(49)
	await process_frame
	var actual_count=game.rare_drops.back().get("count",0)
	if game.rare_drops.size()!=before_rare+1:printerr("BULK rare feed spam");quit(6);return
	ui._close_modal()
	ui._go("inventory")
	await process_frame
	var grid:GridContainer
	var stack:Array=[ui.center]
	while not stack.is_empty():
		var node=stack.pop_back()
		if node is GridContainer:grid=node;break
		stack.append_array(node.get_children())
	if grid==null or grid.get_child_count()>24:printerr("BULK inventory too many nodes");quit(7);return
	var inv_count=grid.get_child_count()
	var before_power=ui._stat_power(game.player)
	for pair in [["wing","wing_vip10"],["aura","aura_vip8"],["weapon_skin","weapon_vip6"],["frame","frame_vip8"]]:
		if not game.equip_cosmetic(pair[0],pair[1]).get("ok",false):printerr("BULK cosmetic failure ",pair);quit(8);return
	if before_power!=ui._stat_power(game.player):printerr("BULK cosmetic affected combat");quit(9);return
	ui._go("wardrobe")
	await process_frame
	print("BULK UI PASS; 1000 actual mythic pack opens ",elapsed,"ms, gift items=",game.player.inventory.size()-before_inventory," real rare count=",actual_count," grouped rare transactions=",game.rare_drops.size()-before_rare," reveal pages=",page_count," live cards=",card_count," inv page=",inv_count," VIP=",game.player.vip," actual cosmetic=",game.player.cosmetic_equipped," events added=",game.events.size()-start_events)
	quit()
