extends "res://tests/beta11_native_visual_qa.gd"
## Actual shop and treasury native Main. The optional --require-c03 flag
## verifies the separately accepted exact bulk-confirmation patch is present
## in the integrated fixture; this presentation checkpoint owns no purchase.
var baseline:bool=false
var require_c03:bool=false

func fits(label_node:Label)->bool:
	return label_node.get_theme_font("font").get_string_size(label_node.text,HORIZONTAL_ALIGNMENT_LEFT,-1,label_node.get_theme_font_size("font_size")).x<=label_node.size.x+1

func full_rows(rows:Array)->int:
	return rows.filter(func(row):return ui.center_scroll.get_global_rect().encloses(row.get_global_rect())).size()

func audit_shop()->void:
	var products:Array=ui.Economy.shop_catalog(game.player)
	var cards:Array=metanodes(ui.center,"premium_shop_gear")
	check(cards.size()==products.size() and cards.size()==7 and metanodes(ui.center,"premium_crystal_offer").is_empty(),"exact seven gold-only shop slots")
	for product in products:
		var slot:String=str(product["slot"])
		var found:Array=cards.filter(func(card):return card.get_meta("premium_shop_gear")==slot)
		if not check(found.size()==1,"one real card for "+slot):continue
		var card:Control=found[0]
		for idx in product["weights"].size():
			if float(product["weights"][idx])<=0:continue
			check(exact_label(card,ui._rarity_name(idx))!=null and exact_label(card,"%s%%"%str(snappedf(float(product["weights"][idx]),.001)))!=null,"exact actual probability "+slot+" tier"+str(idx))
		if not baseline:
			var art:Array=metanodes(card,"commerce_showcase_art")
			if check(art.size()==1 and art[0] is TextureRect and art[0].texture is AtlasTexture,"actual original unframed rarity sample "+slot):
				var icon:TextureRect=art[0];var crop:AtlasTexture=icon.texture
				var cell:int=int(icon.get_meta("equipment_art_cell"))
				check(icon.get_meta("commerce_original_atlas_sample",false) and crop.atlas.resource_path==ui.UIArtwork.ATLAS_PATH and crop.region==Rect2(cell*192,192,192,192) and icon.mouse_filter==Control.MOUSE_FILTER_IGNORE and card.get_global_rect().encloses(icon.get_global_rect()),"exact approved uncommon atlas cell, real native showcase "+slot)
			check(exact_label(card,"ОБРАЗЕЦ · НЕОБЫЧНЫЙ")!=null,"representative sample explicitly labeled, not owned loot")
		var price:int=int(product["price"])
		var buy:Button=find_button(card,"%s зол."%ui._fmt(price))
		check(buy!=null and buy.get_meta("timed_action")=="buy_gear" and buy.disabled==(price>int(game.player["gold"])) and buy.tooltip_text.contains("Случайный товар"),"real exact gold purchase and availability "+slot)
	print("SHOP_VISIBLE ",label," ",full_rows(cards),"/",cards.size())
	if not baseline:check(full_rows(cards)==cards.size(),"all seven shop products visible without scrolling")
	check(metanodes(ui.center,"commerce_gold_market_link").size()==1,"real auction bridge retained")
	if not baseline:check(metanodes(ui.center,"commerce_market_art").size()==1,"actual painterly merchant doorway, not generic token")

func audit_packs()->void:
	var catalog:Array=ui.Economy.pack_catalog()
	var cards:Array=metanodes(ui.center,"premium_pack_id")
	check(cards.size()==catalog.size(),"all real pack types, no invented offerings")
	for pack in catalog:
		var id:String=str(pack["id"])
		var found:Array=cards.filter(func(card):return card.get_meta("premium_pack_id")==id)
		if not check(found.size()==1,"real exact pack card "+id):continue
		var card:Control=found[0]
		if not baseline:
			var art:Array=metanodes(card,"commerce_showcase_art")
			var rarity:int=int(pack.get("pity_rarity",2))
			check(art.size()==1 and art[0] is TextureRect and art[0].texture==ui.Art.chest(ui.RARITY[rarity],false,230) and card.get_global_rect().encloses(art[0].get_global_rect()) and art[0].mouse_filter==Control.MOUSE_FILTER_IGNORE,"exact actual larger painted closed chest "+id)
		var weights:Array=ui.Economy.effective_pack_weights(game.player,id)
		for idx in weights.size():
			if float(weights[idx])<=0:continue
			check(exact_label(card,ui._rarity_name(idx))!=null and exact_label(card,"%s%%"%str(snappedf(float(weights[idx]),.001)))!=null,"actual effective odds "+id+" tier"+str(idx))
		var count:int=ui.Economy.available_pack_count(game.player,id,ui._calendar())
		var pity:Array=metanodes(card,"pack_pity_caption")
		var expected:String="Гарант %d/%d · %s+"%[int(game.player.get("pity",{}).get(id,0)),maxi(1,int(pack.get("pity_threshold",1))),ui._rarity_name(int(pack.get("pity_rarity",2)))]
		check(pity.size()==1 and pity[0].text==expected and fits(pity[0]),"exact untruncated real guarantee "+id)
		var open=find_button(card,"×1")
		check(open!=null and open.get_meta("timed_action")=="open_pack" and open.disabled==(count<1),"real single open availability "+id)
		if require_c03:
			var opening:Array=metanodes(card,"pack_bulk_open")
			check(opening.size()==1 and opening[0].text=="Все · "+ui._fmt(count) and opening[0].disabled==(count<1),"accepted bulk opening exact count "+id)
		if id!="free":
			var price:int=int(pack["price"]);var unit:String="зол." if pack["currency"]=="gold" else "кр."
			var buy:Button=find_button(card,"Ключ · %s %s"%[ui._fmt(price),unit])
			check(buy!=null and buy.get_meta("timed_action")=="buy_pack","actual exact buy control "+id)
			if require_c03:
				var quote:Dictionary=ui.commerce_ui._pack_bulk_quote(game.player,pack)
				var captions:Array=metanodes(card,"pack_bulk_quote")
				var bulk:Array=metanodes(card,"pack_bulk_buy")
				check(captions.size()==1 and captions[0].text=="Купить ключи · все %s за %s %s"%[ui._fmt(quote["count"]),ui._fmt(quote["cost"]),unit] and fits(captions[0]) and bulk.size()==1 and bulk[0].disabled==(int(quote["count"])<=0),"accepted exact full bulk quote "+id)
	print("PACKS_VISIBLE ",label," ",full_rows(cards),"/",cards.size())
	if not baseline:
		check(full_rows(cards)==cards.size(),"all actual pack cards visible without scrolling")
		var guide:Array=metanodes(ui.center,"commerce_f2p_guide")
		check(guide.size()==1 and metanodes(guide[0],"timed_action").is_empty() and ui.center_scroll.get_global_rect().encloses(guide[0].get_global_rect()),"actual old F2P guidance editorial card, no extra offer/action")

func bulk_dialog()->ConfirmationDialog:
	for node in metanodes(ui,"pack_bulk_confirmation"):
		if node is ConfirmationDialog and node.visible:return node
	return null

func exercise(size:Vector2i)->void:
	await _resize(size)
	if not await _nav("shop"):return
	audit_shop();await _raw("01-shop")
	var bridge:Array=metanodes(ui.center,"commerce_gold_market_link")
	if bridge.size()!=1 or not await press(bridge[0],"actual auction bridge"):return
	check(ui.current_tab=="auction","actual existing auction route")
	if not await _nav("packs"):return
	audit_packs();await _raw("02-packs")
	if not require_c03:return
	var stable:String=W.digest([game.player,game.activity_data,game.rng.state])
	var available:Array=metanodes(ui.center,"pack_bulk_buy").filter(func(b):return not b.disabled)
	if not check(not available.is_empty(),"actual affordable bulk-key button with review"):return
	var id:String=str(available[0].get_meta("pack_bulk_buy"))
	var quote:Dictionary=ui.commerce_ui._pack_bulk_quote(game.player,ui.Economy.pack_info(id))
	if not await press(available[0],"actual accepted bulk quote review"):return
	var dialog:=bulk_dialog()
	if not check(is_instance_valid(dialog) and dialog.get_meta("pack_bulk_confirmation")==id and dialog.dialog_text.contains(ui._fmt(quote["count"])) and dialog.dialog_text.contains(ui._fmt(quote["cost"])) and dialog.dialog_text.contains("Ключи не открываются автоматически"),"actual exact accepted count/cost confirmation"):return
	await _raw("03-bulk-review")
	var canceled:=[0,0];dialog.confirmed.connect(func():canceled[0]+=1,CONNECT_ONE_SHOT);dialog.canceled.connect(func():canceled[1]+=1,CONNECT_ONE_SHOT)
	for down in [true,false]:
		var ev:=InputEventKey.new();ev.keycode=KEY_ESCAPE;ev.pressed=down;root.push_input(ev,true);await frames(2)
	check(canceled==[0,1] and bulk_dialog()==null and stable==W.digest([game.player,game.activity_data,game.rng.state]),"actual Escape cancels only, no keys/gold/receipt/RNG mutation")

func _run()->void:
	Engine.max_fps=60
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
		if arg=="--baseline":baseline=true
		if arg=="--require-c03":require_c03=true
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/") and capture_dir.is_absolute_path() and DisplayServer.get_name()!="headless" and DirAccess.make_dir_recursive_absolute(capture_dir)==OK,"isolated native display/profile"):
		quit(2);return
	game=root.get_node("Game")
	if not check(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null,"fresh standalone world"):
		quit(2);return
	game.save_enabled=false;game.set_process(false);game.activity_worker_count=1;game.save_path="user://q04_commerce_visual.save"
	if not check(game.create_character("QA Дозорный",0,"warrior","QA Рубеж","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual new solo NPC world"):
		quit(2);return
	game.set_speed(0);game.advance_minutes(30,false)
	root.borderless=true;root.position=Vector2i.ZERO;root.size=Vector2i(1920,1080)
	if not check(change_scene_to_file("res://scenes/main.tscn")==OK,"actual current Main"):
		quit(2);return
	await frames(8);ui=current_scene
	if is_instance_valid(ui.modal):ui._close_modal()
	if not check(not require_c03 or ui.commerce_ui.has_method("_pack_bulk_quote"),"exact accepted C03 present when required"):quit(2);return
	var before:String=W.digest([game.player,game.npcs,game.season_state,game.activity_data,game.rng.state])
	for size in [Vector2i(1920,1080),Vector2i(1600,900)]:await exercise(size)
	check(before==W.digest([game.player,game.npcs,game.season_state,game.activity_data,game.rng.state]) and not FileAccess.file_exists(game.save_path),"navigation never alters money, keys, receipts, ranks or RNG")
	check(image_count==(6 if require_c03 else 4),"matching raw native shop, packs and separate actual quote")
	print("COMMERCE_VISUAL_Q04_NATIVE ","PASS" if failures==0 else "FAIL"," baseline=",baseline," c03=",require_c03," checks=",checks," clicks=",clicks," failures=",failures," images=",image_count)
	quit(0 if failures==0 else 1)
