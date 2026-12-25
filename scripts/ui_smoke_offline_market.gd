extends SceneTree

func _initialize()->void:
	call_deferred("run")

func run()->void:
	var game=root.get_node("Game")
	game.save_enabled=false
	var ui=load("res://scenes/main.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	game.create_character("Торговый QA",0,"warrior","Проверка расчётов","f2p",3201)
	game.set_speed(0)
	if not game.open_pack("free",1).get("ok",false):printerr("Free chest failed");quit(1);return
	await process_frame
	ui._close_modal()
	var item=game.player.inventory[0]
	if not game.auction_list(str(item.id),15,0,60).get("ok",false):printerr("Listing failed");quit(2);return
	var listing={}
	for l in game.auction_catalog():
		if str(l.get("seller_id",""))=="player":listing=l;break
	if listing.is_empty():printerr("Actual lot not found");quit(3);return
	var Auction=load("res://scripts/auction.gd")
	var bid={}
	for npc in game.npcs:
		if int(npc.get("gold",0))>=15:
			bid=Auction.bid(game,npc,str(listing.id),15)
			if bid.get("ok",false):break
	if not bid.get("ok",false):printerr("Real NPC bid failed");quit(4);return
	game._prepare_offline(3660.0,false)
	ui._go("city")
	ui._refresh_live()
	await process_frame
	var summary=game.offline_summary
	print("OFFLINE actual market summary ",summary)
	print("OFFLINE UI text=",ui.offline_text.text," button=",ui.offline_market_button.visible)
	if int(summary.get("player_market_sales",0))<1 or not ui.offline_market_button.visible or not ui.offline_text.text.contains("Аукцион:"):printerr("Offline market UI missing actual sale");quit(5);return
	ui.offline_market_button.pressed.emit()
	await process_frame
	if ui.current_tab!="auction" or ui.auction_ui.section!="history":printerr("Offline market history link failed");quit(6);return
	print("OFFLINE MARKET UI PASS")
	quit()
