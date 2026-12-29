extends "res://tests/frontier_market_bag_logic_q01_qa.gd"
## Actual seller selection/terms survive refresh by physical item ID. An
## unavailable prior selection never becomes an unreviewed different item.

func _sell_field(key:String)->Control:return tagged(ui.center,"market_sell_field",key) as Control
func _number(key:String,n:int)->bool:
	var field:SpinBox=_sell_field(key) as SpinBox
	if not await _enter(field.get_line_edit(),str(n)):return false
	await _key(root,KEY_ENTER)
	return check(int(field.value)==n,"actual committed spin value "+key)
func _terms()->Array:
	return [str(ui.auction_ui._sell_draft.get("item_id","")),int((_sell_field("start") as SpinBox).value),int((_sell_field("buy_now") as SpinBox).value),int((_sell_field("duration") as SpinBox).value)]
func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--size=1600x900":resolution=Vector2i(1600,900)
		if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
	label="%dx%d auction draft"%[resolution.x,resolution.y]
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	var xdg:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and OS.get_user_data_dir().begins_with(xdg+"/") and game.player.is_empty() and not FileAccess.file_exists(game.save_path),"fresh isolated user data root"):_end();return
	if not out.is_empty() and not check(DisplayServer.get_name()!="headless" and out.is_absolute_path() and DirAccess.make_dir_recursive_absolute(out)==OK,"native captures only"):_end();return
	game.save_path="user://rolling_q05_auction_%d.save"%OS.get_process_id()
	if not check(game.create_character("Торговец",0,"warrior","QA Auction","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual new seeded solo game"):_end();return
	game.set_speed(0);game.player.gold=10000
	var first:Dictionary=_add_fixture(game.player,"gloves",1)
	var chosen:Dictionary=_add_fixture(game.player,"ring",3)
	var third:Dictionary=_add_fixture(game.player,"helmet",2)
	if not check(not first.is_empty() and not chosen.is_empty() and not third.is_empty(),"actual three owned reward items"):_end();return
	game.save_enabled=true
	if not check(game.save_game(),"actual isolated initial commit"):_end();return
	root.borderless=true;root.size=resolution;root.position=Vector2i.ZERO
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(5);ui._close_modal()
	if not await press(ui.nav_buttons.get("auction"),"enter actual auction") or not await press(find_button(ui.center,"Выставить предмет"),"enter auction sale form"):_end();return
	var journal:Dictionary=_journal()
	var idx:int=game.player.inventory.find(chosen)
	if not await _option(_sell_field("item") as OptionButton,idx):_end();return
	if not await _number("start",1377) or not await _number("buy_now",2117) or not await _number("duration",360):_end();return
	var desired:Array=[chosen.id,1377,2117,360]
	if not check(_terms()==desired and _journal()==journal and not find_button(ui.center,"Выставить на аукцион").disabled,"actual exact draft and valid fee quote, no game mutations"):_end();return
	if not await press(find_button(ui.center,"Обновить"),"actual refresh button"):_end();return
	if not check(_terms()==desired and _journal()==journal and (_sell_field("item") as OptionButton).selected==idx,"exact chosen item and terms survive live UI reconstruction"):_end();return
	await _raw("01-rebuilt-seller-terms")
	if not await _number("buy_now",30):_end();return
	if not await press(find_button(ui.center,"Обновить"),"refresh invalid draft"):_end();return
	if not check(_terms()==[chosen.id,1377,30,360] and find_button(ui.center,"Выставить на аукцион").disabled and _journal()==journal,"invalid prices preserved without enabling action or changing world"):_end();return
	if not await _number("buy_now",2117):_end();return
	# Depart and return through actual navigation; draft still uses item ID.
	if not await press(ui.nav_buttons.get("shop"),"visit genuine gold shop"):_end();return
	var product:Control=tagged(ui.center,"premium_shop_gear","weapon") as Control
	var cost:int=E.shop_gear_price(game.player)
	if not check(product!=null and contains_text(product,"все можно надеть") and contains_text(product,"70.0%") and contains_text(product,"27.0%") and contains_text(product,"3.0%"),"truthful legacy shop compatibility and unchanged 70/27/3 chance"):_end();return
	await _raw("02-truthful-gold-shop")
	var before_gold:int=game.player.gold
	var before_count:int=game.player.inventory.size()
	if not await press(find_button(product,"%s зол."%ui._fmt(cost)),"buy genuine random weapon with gold"):_end();return
	var purchase:Dictionary=_job("buy_gear")
	if purchase.is_empty() or not _advance(int(purchase.end_ms)):_end();return
	var weapon:Dictionary=game.player.inventory.back()
	if not check(game.player.inventory.size()==before_count+1 and int(game.player.gold)==before_gold-cost and E.equip_rejection(game.player,weapon).is_empty() and weapon.get("source")=="Магазин" and _receipt(purchase.id,"buy_gear"),"real weapon receipt compatible; exact gold cost"):_end();return
	if not await press(ui.nav_buttons.get("auction"),"return auction after bag grows"):_end();return
	if not check(_terms()==desired and not find_button(ui.center,"Выставить на аукцион").disabled,"physical item and prices survive navigation and actual bag growth"):_end();return
	# Exact listing and fee then verify the stale selection cannot post again.
	var quote:Dictionary=A.listing_terms(game,game.player,chosen.id,1377,2117,360);before_gold=game.player.gold
	if not await press(find_button(ui.center,"Выставить на аукцион"),"submit exact restored listing"):_end();return
	var listing:Dictionary=_job("auction_list")
	if listing.is_empty():_end();return
	var args:Dictionary=listing.context.args
	if not check(args.item_id==chosen.id and args.start_price==1377 and args.buy_now==2117 and args.duration==360 and int(game.player.gold)==before_gold-int(quote.fee),"exact selected ID and prices reserved; canonical fee debited") or not _advance(int(listing.end_ms)):_end();return
	var lots:Array=A.catalog(game).filter(func(l):return l.get("item",{}).get("id")==chosen.id)
	if not check(lots.size()==1 and int(lots[0].start_price)==1377 and int(lots[0].buy_now)==2117 and E.find_item(game.player,chosen.id).is_empty() and not E.find_item(game.player,first.id).is_empty() and not E.find_item(game.player,third.id).is_empty() and _receipt(listing.id,"auction_list"),"real one lot with exact terms, physical custody and neighbors retained"):_end();return
	await frames(3)
	if not await press(find_button(ui.center,"Обновить"),"refresh after item enters escrow"):_end();return
	var stable:Dictionary=_journal()
	if not check(_terms()==desired and contains_text(ui.center,"Предмет больше не доступен") and find_button(ui.center,"Выставить на аукцион").disabled and _journal()==stable,"stale draft stays visibly unavailable; no substitute item"):_end();return
	await _raw("03-stale-item-blocked")
	var next_idx:int=game.player.inventory.find(third)
	if not await _option(_sell_field("item") as OptionButton,next_idx):_end();return
	if not check(_terms()[0]==third.id and not find_button(ui.center,"Выставить на аукцион").disabled and _journal()==stable,"explicit new item selection re-enables valid quote without listing"):_end();return
	check(game.save_game() and game.load_game(false) and _journal()==stable and _receipt(purchase.id,"buy_gear") and _receipt(listing.id,"auction_list"),"exact durable reload, two receipts")
	_end()
