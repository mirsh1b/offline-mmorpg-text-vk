extends "res://tests/post_beta_provenance_pointer_qa.gd"
## Focused Beta11 commerce flow. Generated QA items are explicitly controlled
## fixtures. Real Main, real Game catalog/action controls and viewport clicks.
## Headless output verifies geometry and dispatch only, not native appearance.
const E=preload("res://scripts/economy.gd")
const WeaponArt=preload("res://scripts/ui_commerce_item_art.gd")
var capture_dir:=""
var originals:=0

func meta_all(node:Node,key:String)->Array:
	var out:Array=[]
	if node.has_meta(key):out.append(node)
	for child in node.get_children():out.append_array(meta_all(child,key))
	return out

func tagged(node:Node,key:String,value:Variant)->Node:
	for child in meta_all(node,key):
		if child.get_meta(key)==value:return child
	return null

func exact_label(node:Node,caption:String)->bool:
	if node is Label and node.is_visible_in_tree() and node.text==caption:return true
	for child in node.get_children():
		if exact_label(child,caption):return true
	return false

func horizontal(node:Control)->bool:
	var clip=ui.center_scroll.get_global_rect()
	var rect=node.get_global_rect()
	return rect.position.x>=clip.position.x-1 and rect.end.x<=clip.end.x+1

func capture(name:String)->void:
	if capture_dir.is_empty() or DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var image=root.get_texture().get_image()
	if check(image!=null and image.get_size()==Vector2i(root.size),"actual native full canvas "+name):
		var path=capture_dir.path_join(name+".png")
		if check(image.save_png(path)==OK,"save original native "+name):originals+=1

func check_weapon_atlas()->void:
	var distinct:Dictionary={}
	for rarity in [4,5]:
		for affinity in WeaponArt.AFFINITIES:
			var item={"name":"QA exact affinity fixture","rarity":rarity,"slot":"weapon","affinity":affinity}
			var idx=WeaponArt.cell_index(item)
			var tex=WeaponArt.weapon_icon(item)
			check(idx==(rarity-4)*5+WeaponArt.AFFINITIES.find(affinity) and tex!=null and tex.get_size()==Vector2(192,192),"actual distinct menu weapon class/rarity mapping")
			if tex!=null:distinct[hash(tex.get_image().get_data())]=true
	check(distinct.size()==10,"10 distinct rendered original weapon thumbnails")
	check(WeaponArt.weapon_icon({"name":"QA","rarity":4,"slot":"weapon"})==null and WeaponArt.weapon_icon({"name":"QA","rarity":3,"slot":"weapon","affinity":"mage"})==null and WeaponArt.weapon_icon({"name":"QA","rarity":5,"slot":"ring","affinity":"mage"})==null and WeaponArt.weapon_icon({"name":"QA","rarity":5,"slot":"weapon","affinity":"warrior","weapon_type":"bow"})==null,"legacy/nonweapon/low tier/conflicting type retain old art")

func journey(res:Vector2i,lot:Dictionary)->void:
	root.size=res;label="%dx%d"%[res.x,res.y];await frames(5)
	if not await press(ui.nav_buttons.get("inventory"),"inventory actual Main"):return
	var cards=meta_all(ui.center,"inventory_item_id")
	check(cards.size()==24 and cards[0].get_parent() is GridContainer and cards[0].get_parent().columns==4,"real 4-column 24-item inventory page")
	for card in cards:
		var id=str(card.get_meta("inventory_item_id"))
		check(not E.find_item(game.player,id).is_empty() and horizontal(card),"real owned card bounds "+id)
		var item=E.find_item(game.player,id)
		var fresh=WeaponArt.weapon_icon(item)
		if fresh!=null:
			var icons=meta_all(card,"equipment_art_cell")
			check(icons.size()==1 and icons[0].texture==fresh and icons[0].get_meta("equipment_illustrated",false),"new exact original menu thumbnail bound to physical item")
		var status=meta_all(card,"inventory_card_status")
		check(status.size()==1 and status[0].get_global_rect().end.y<=card.get_global_rect().end.y+1,"compact card real eligibility/GS retained")
	await capture(label+"_bag")
	if cards.size()>1 and await press(cards[1],"real item card selection"):
		var inspector=meta_all(ui.center,"inventory_inspector")
		check(inspector.size()==1 and str(inspector[0].get_meta("inventory_selected_id"))==ui.selected_item,"exact inspector physical ID")
	if not await press(ui.nav_buttons.get("shop"),"shop actual Main"):return
	var offers=E.crystal_offers()
	var products=meta_all(ui.center,"premium_crystal_offer")
	check(products.size()==offers.size(),"exact product count")
	for offer in offers:
		var panel=tagged(ui.center,"premium_crystal_offer",str(offer.get("id","")))
		if not check(panel is Control and horizontal(panel),"canonical offer visible width"):continue
		var amount=int(offer.get("crystals",0));var price=int(offer.get("price",0))
		var buy=find_button(panel,"%s ₽"%ui._fmt(price))
		var ten=find_button(panel,"×10 · %s ₽"%ui._fmt(price*10))
		check(exact_label(panel,"%s кристаллов"%ui._fmt(amount)) and buy!=null and ten!=null and buy.disabled and ten.disabled,"actual F2P price and disabled actions")
	await capture(label+"_shop")
	if not await press(ui.nav_buttons.get("packs"),"packs actual Main"):return
	for pack in E.pack_catalog():
		var id=str(pack.get("id",""));var panel=tagged(ui.center,"premium_pack_id",id)
		if not check(panel is Control and horizontal(panel),"pack no horizontal overflow "+id):continue
		var weights=E.effective_pack_weights(game.player,id)
		for index in weights.size():
			if float(weights[index])<=0:continue
			check(exact_label(panel,ui._rarity_name(index)) and exact_label(panel,"%s%%"%str(snappedf(float(weights[index]),.001))),"true computed odds "+id)
		var open=find_button(panel,"×1")
		check(open!=null and open.disabled==(E.available_pack_count(game.player,id,ui._calendar())<1),"true open availability")
	await capture(label+"_packs")
	if not await press(ui.nav_buttons.get("vip"),"VIP actual Main"):return
	var tiers=meta_all(ui.center,"vip_level")
	check(tiers.size()==E.vip_catalog().size(),"exact VIP tier count")
	for tier in E.vip_catalog():
		var row=tagged(ui.center,"vip_level",tier["level"])
		check(row is Control and horizontal(row) and exact_label(row,ui._fmt(tier["threshold"])),"true tier and threshold width")
	await capture(label+"_vip")
	if not await press(ui.nav_buttons.get("hero"),"hero actual Main"):return
	if not await press(find_button(ui.center,"Коллекции"),"collection actual hero link"):return
	var images:Dictionary={}
	for entry in E.collection_catalog(game.player):
		var id=str(entry["id"]);var panel=tagged(ui.center,"premium_collection_id",id)
		if not check(panel is Control and horizontal(panel),"real collection panel "+id):continue
		var texture=tagged(panel,"commerce_collection_emblem",id)
		if not check(texture is TextureRect and texture.texture!=null,"real original collection emblem "+id):continue
		var image=texture.texture.get_image()
		check(image.get_size()==Vector2i(144,144),"framed original icon")
		var border_clear=true
		for i in 144:
			if image.get_pixel(i,0).a>.02 or image.get_pixel(i,143).a>.02 or image.get_pixel(0,i).a>.02 or image.get_pixel(143,i).a>.02:border_clear=false
		check(border_clear,"alpha-safe padded preview "+id)
		images[hash(image.get_data())]=true
		var claim=find_button(panel,"Получено" if entry["claimed"] else "Получить награду")
		check(claim!=null and claim.disabled==(entry["claimed"] or not entry["can_claim"]),"true collection reward availability")
	check(images.size()==E.collection_catalog(game.player).size(),"distinct real rendered collection emblem images")
	await capture(label+"_collections")
	if not await _search(lot):return
	var row=tagged(ui.center,"commerce_auction_lot",lot["lot_id"])
	check(row is Control and horizontal(row),"real exact auction lot row")
	var buy=find_button(ui.center,"Выкупить: %s зол."%ui._fmt(lot["price"]))
	check(buy!=null and horizontal(buy) and not buy.disabled,"true affordable quoted buy-now visible")
	await capture(label+"_auction")
	var facts=find_button(ui.center,"Факты рынка")
	if facts==null:
		if await press(find_button(ui.center,"Скрыть факты"),"close real prior market details"):facts=find_button(ui.center,"Факты рынка")
	if await press(facts,"real auction details"):
		check(contains_text(ui.center,"Это заявки, не цены завершённых продаж."),"actual market facts retained")

func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
	if not capture_dir.is_empty():DirAccess.make_dir_recursive_absolute(capture_dir)
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	game.save_path="user://beta11_commerce_%d.save"%OS.get_process_id()
	if not check(game.player.is_empty() and game.create_character("QA герой",0,"warrior","QA Frontier","f2p",928137).get("ok",false),"fresh isolated F2P world"):quit(1);return
	game.set_speed(0);game.player["gold"]=10000
	for rarity in range(6):
		for slot in ["weapon","helmet","ring","boots"]:
			var weights:Array=[0,0,0,0,0,0];weights[rarity]=100
			var item=E.generate_item(1,weights,game.rng,"QA controlled commerce fixture",slot,"warrior")
			check(E.assign_reward_item(game.player,item).get("ok",false),"controlled owned bag fixture")
	var lot=_npc_lot(0,250)
	if not check(not lot.is_empty(),"real reserved NPC auction lot"):quit(1);return
	root.size=Vector2i(1920,1080)
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(5);ui._close_modal()
	check_weapon_atlas()
	for res in [Vector2i(1920,1080),Vector2i(1600,900)]:await journey(res,lot)
	game.save_enabled=false
	print("BETA11_COMMERCE checks=",checks," failures=",failures," clicks=",clicks," originals=",originals," renderer=",DisplayServer.get_name())
	quit(failures)
