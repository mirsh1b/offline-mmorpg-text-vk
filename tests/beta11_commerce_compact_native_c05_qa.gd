extends "res://tests/post_beta_provenance_pointer_qa.gd"
## Beta11 compact commerce: exact native fold/width acceptance for the three
## affected pages only. Controlled fresh F2P world, real catalogue and lots.
const E=preload("res://scripts/economy.gd")
const A=preload("res://scripts/auction.gd")
var capture_dir:=""
var originals:=0

func all_meta(node:Node,key:String)->Array:
	var out:Array=[]
	if node.has_meta(key):out.append(node)
	for child in node.get_children():out.append_array(all_meta(child,key))
	return out

func tagged(node:Node,key:String,value:Variant)->Node:
	for child in all_meta(node,key):
		if child.get_meta(key)==value:return child
	return null

func exact_label(node:Node,caption:String)->Label:
	if node is Label and node.is_visible_in_tree() and node.text==caption:return node
	for child in node.get_children():
		var found=exact_label(child,caption)
		if found!=null:return found
	return null

func full_visible(c:Control)->bool:
	return is_instance_valid(c) and c.is_visible_in_tree() and ui.center_scroll.get_global_rect().grow(1.0).encloses(c.get_global_rect())

func snapshot(name:String,res:Vector2i)->void:
	if capture_dir.is_empty() or DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var image=root.get_texture().get_image()
	if check(image!=null and image.get_size()==res,"native exact viewport "+name):
		if check(image.save_png(capture_dir.path_join(name+".png"))==OK,"raw original "+name):originals+=1

func _rejection_lot(index:int,price:int)->Dictionary:
	# Owned real item deliberately above player level for the incompatibility
	# label. Economy generates and assigns it and the same auction action lists it.
	var actor:Dictionary=game.npcs[index]
	var item:Dictionary=E.generate_item(int(game.player["level"])+1,[0,100,0,0,0,0],game.rng,"QA exact ineligible item","ring","warrior")
	if not check(E.assign_reward_item(actor,item).get("ok",false),"controlled actual seller item"):return {}
	if not _settle(game.activity_start_economy(actor,"auction_list",{"item_id":item["id"],"start_price":price,"buy_now":price,"duration":180})):return {}
	for lot in A.catalog(game):
		if lot["item"]["id"]==item["id"]:return {"seller":actor["id"],"nick":actor["nick"],"lot_id":lot["id"],"item_id":item["id"],"price":price}
	return {}

func _shop(res:Vector2i)->void:
	if not await press(ui.nav_buttons.get("shop"),"shop exact Main"):return
	await frames(3)
	check(ui.center_scroll.scroll_vertical==0,"shop top of page, no scroll")
	var catalog=E.crystal_offers()
	var cards=all_meta(ui.center,"premium_crystal_offer")
	var shown=0
	check(cards.size()==catalog.size() and cards.size()==8,"all eight canonical offers")
	for offer in catalog:
		var id=str(offer["id"]);var card=tagged(ui.center,"premium_crystal_offer",id)
		if not check(card is Control,"actual offer "+id):continue
		var price=int(offer["price"]);var qty=int(offer["crystals"])
		var one=find_button(card,"%s ₽"%ui._fmt(price))
		var ten=find_button(card,"×10 · %s ₽"%ui._fmt(price*10))
		var amount=exact_label(card,"%s кристаллов"%ui._fmt(qty))
		var fits=full_visible(card) and full_visible(one) and full_visible(ten) and full_visible(amount)
		if fits:shown+=1
		check(fits,"full card and both exact-price buttons above fold "+id)
		check(one!=null and ten!=null and one.disabled and ten.disabled and one.get_meta("timed_action")=="buy_crystals" and ten.get_meta("timed_action")=="buy_crystals","exact F2P guard and actual purchase controls "+id)
	var gear=all_meta(ui.center,"timed_action").filter(func(n):return n is Button and n.get_meta("timed_action")=="buy_gear" and full_visible(n))
	print("B11_COMPACT_SHOP ",label," offers_visible=",shown,"/8 gear_visible=",gear.size()," clip=",ui.center_scroll.get_global_rect())
	check(shown==8 and gear.size()>=4,"actual eight complete offers and visible first gear row without scrolling")
	await snapshot(label+"_shop",res)

func _packs(res:Vector2i)->void:
	if not await press(ui.nav_buttons.get("packs"),"packs exact Main"):return
	await frames(3)
	check(ui.center_scroll.scroll_vertical==0,"packs top of page, no scroll")
	var catalog=E.pack_catalog();var cards=all_meta(ui.center,"premium_pack_id")
	check(catalog.size()==cards.size() and cards.size()==5,"actual five canonical packs")
	var shown=0
	for i in catalog.size():
		var pack:Dictionary=catalog[i];var id=str(pack["id"]);var card=tagged(ui.center,"premium_pack_id",id)
		if not check(card is Control,"actual pack "+id):continue
		var actions=all_meta(card,"timed_action").filter(func(n):return n is Button and str(n.get_meta("timed_action")) in ["buy_pack","open_pack"])
		var fits=full_visible(card) and actions.all(func(n):return full_visible(n))
		var weights=E.effective_pack_weights(game.player,id)
		for index in weights.size():
			if float(weights[index])<=0:continue
			var name=exact_label(card,ui._rarity_name(index))
			var odds=exact_label(card,"%s%%"%str(snappedf(float(weights[index]),.001)))
			check(name!=null and odds!=null,"canonical computed odds "+id)
			fits=fits and full_visible(name) and full_visible(odds)
		var pity=all_meta(card,"pack_pity_caption")
		check(pity.size()==1,"actual guarantee caption "+id)
		fits=fits and pity.size()==1 and full_visible(pity[0])
		var open=find_button(card,"×1")
		var count=int(E.available_pack_count(game.player,id,ui._calendar()))
		check(actions.size()==(3 if id=="free" else 6) and open!=null and open.disabled==(count<1),"actual open/purchase actions "+id)
		if fits:shown+=1
		if i<4:check(fits,"complete above-fold pack incl actions and all odds "+id)
	print("B11_COMPACT_PACKS ",label," packs_visible=",shown,"/5 clip=",ui.center_scroll.get_global_rect())
	check(shown>=4,"at least four complete native pack cards above fold")
	await snapshot(label+"_packs",res)

func _market(res:Vector2i,lot:Dictionary,rejected:Dictionary)->void:
	if not await _search(lot):return
	await frames(3)
	var row=tagged(ui.center,"commerce_auction_lot",lot["lot_id"])
	var other=tagged(ui.center,"commerce_auction_lot",rejected["lot_id"])
	if not check(row is Control and other is Control,"actual two seller lots mounted"):return
	var quote:Dictionary=A.lot_terms(game,game.player,lot["lot_id"])
	check(not quote.get("can_bid",false) and quote.get("can_buy",false) and int(quote.get("buy_debit",0))==int(lot["price"]),"actual denied bid and affordable fixed buy-now")
	var price=all_meta(row,"commerce_auction_price_column")
	var denied=all_meta(row,"commerce_auction_denied_caption")
	var rejection=all_meta(other,"commerce_auction_rejection_caption")
	if check(price.size()==1 and denied.size()==1 and rejection.size()==1,"real quote denial and equipment rejection captions"):
		check(price[0].size.x>=400.0 and denied[0].size.x>=320.0 and denied[0].get_line_count()<=4,"full-width denial, at most four lines")
		check(rejection[0].size.x>=320.0 and rejection[0].get_line_count()<=3,"full-width actual equip rejection")
		print("B11_COMPACT_MARKET ",label," price=",price[0].size," denied=",denied[0].size," lines=",denied[0].get_line_count()," rejection=",rejection[0].size," lines=",rejection[0].get_line_count())
	var buy=find_button(row,"Выкупить: %s зол."%ui._fmt(lot["price"]))
	if not check(buy!=null and not buy.disabled and full_visible(buy),"actual exact affordable buy-now button visible above fold"):return
	await snapshot(label+"_auction",res)
	var before=int(game.player["gold"])
	if not await press(buy,"actual fixed buy-now pointer"):return
	var id:String=S.busy_job(game,"player")
	var job:Dictionary=S.job(game,id)
	if not check(job.get("kind")=="auction_buy" and job.get("context",{}).get("args",{}).get("listing_id")==lot["lot_id"] and int(game.player["gold"])==before-int(lot["price"]),"actual reservation exact visible lot and debit"):return
	if not _advance(int(job["end_ms"])):return
	check(not E.find_item(game.player,lot["item_id"]).is_empty(),"actual purchased physical item custody after due")

func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
	if not capture_dir.is_empty():DirAccess.make_dir_recursive_absolute(capture_dir)
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	game.save_path="user://beta11_compact_commerce_%d.save"%OS.get_process_id()
	if not check(game.player.is_empty() and game.create_character("QA герой",0,"warrior","QA Frontier","f2p",928137).get("ok",false),"fresh isolated F2P world"):quit(1);return
	game.set_speed(0);game.player["gold"]=10000
	var lots:Array=[];var rejected:Array=[]
	for i in 2:
		var lot=_npc_lot(i,250+i*50)
		var other=_rejection_lot(i,440+i*80)
		if not check(not lot.is_empty() and not other.is_empty(),"real fixed-price and ineligible owned seller lots"):quit(1);return
		lots.append(lot);rejected.append(other)
	root.size=Vector2i(1920,1080)
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(5);ui._close_modal()
	var sizes=[Vector2i(1920,1080),Vector2i(1600,900)]
	for i in sizes.size():
		var res:Vector2i=sizes[i]
		root.size=res;label="%dx%d"%[res.x,res.y];await frames(5)
		print("B11_COMPACT_VIEWPORT ",label," actual=",root.size," logical=",ui.size," renderer=",DisplayServer.get_name())
		await _shop(res);await _packs(res);await _market(res,lots[i],rejected[i])
	if not capture_dir.is_empty() and DisplayServer.get_name()!="headless":check(originals==6,"six exact native originals")
	game.save_enabled=false
	print("BETA11_COMMERCE_COMPACT checks=",checks," failures=",failures," clicks=",clicks," originals=",originals," renderer=",DisplayServer.get_name())
	quit(failures)
