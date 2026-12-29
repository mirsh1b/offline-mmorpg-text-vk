extends "res://tests/ui_logic_routes_q04.gd"
## Combined exact source integration smoke. All fixtures are isolated and
## explicit; no external save, no alternate rendering, no fabricated UI.
const Auction=preload("res://scripts/auction.gd")
var requested:=Vector2i(1920,1080)

func _capture(id:String)->void:
	if id in ["shop","donation","party-draft"]:await _raw(id)

func _prepare_gear()->bool:
	# Bounded *test-only* progression and enhancement fixture; previous QA
	# proves acquisition mechanics separately. Equip real owned generated data.
	game.player.level=100
	game.player.tower=100
	for i in 5:
		for key in [str(i),"elite_%d"%i,"heroic_%d"%i]:game.player.progress[key]=4
	var rng:=RandomNumberGenerator.new();rng.seed=53411
	var seq:int=0
	for slot in B11Economy.SLOTS:
		seq+=1
		var item:Dictionary=B11Economy.generate_item(95,[0,0,0,0,0,100],rng,"QA integration owned fixture",slot,"mage")
		item["upgrade"]=8
		if not check(B11Economy.assign_reward_item(game.player,item,"qa:combined:gear:%d"%seq).get("ok",false) and B11Economy.equip(game.player,str(item.id)).get("ok",false),"actual owned/equipped mythic mage slot "+str(slot)):return false
	if not check(B11Economy.gear_visual_tier(game.player)==6,"actual gear and controlled progression qualify tier6"):return false
	for slot in ["gloves","boots","ring"]:
		seq+=1
		var item:Dictionary=B11Economy.generate_item(60,[0,0,100,0,0,0],rng,"QA integration owned bag",slot,"mage")
		if not check(B11Economy.assign_reward_item(game.player,item,"qa:combined:bag:%d"%seq).get("ok",false),"actual owned bag item "+str(slot)):return false
	return true

func _hero_bag_auction()->void:
	if not _prepare_gear():return
	if not await _nav("hero"):return
	var slots:Array=metanodes(ui.center,"hero_loadout_slot")
	var gallery:Array=metanodes(ui.center,"visual_tier")
	var active:Array=gallery.filter(func(n):return bool(n.get_meta("active_visual_tier",false)))
	if not check(slots.size()==7 and gallery.size()==7 and active.size()==1 and int(active[0].get_meta("visual_tier"))==6,"actual seven slots, seven gallery samples, current real tier6"):return
	for tier in [5,6]:
		var tex:Texture2D=ui._tier_art(game.player,tier)
		if not check(tex!=null and tex.resource_path.ends_with("hero_mage_prestige_%d.png"%(tier-2)),"exact imported approved Mage raster tier "+str(tier)):return
		var preview:Array=metanodes(ui.center,"visual_tier_preview").filter(func(n):return int(n.get_meta("visual_tier_preview"))==tier)
		if not check(preview.size()==1 and preview[0] is TextureRect and preview[0].texture!=null,"actual displayed native Mage gallery texture "+str(tier)):return
	await _raw("mage-equipped")
	await _show_in_scroll(gallery.back());await _raw("mage-tier-gallery")
	if not await _nav("inventory"):return
	var items:Array=metanodes(ui.center,"inventory_item_id")
	if not check(items.size()>=3,"actual owned real bag items mounted"):return
	var pick:Button=null
	for item in items:
		if item is Button and not item.disabled:pick=item;break
	if not check(pick!=null,"actual clickable owned bag item"):return
	var id:String=str(pick.get_meta("inventory_item_id"))
	if not await press(pick,"actual selected owned bag item"):return
	var actions:Array=metanodes(ui.center,"inspector_action_item")
	if not check(metanodes(ui.center,"inventory_inspector").size()==1 and actions.size()>=2 and actions.all(func(n):return str(n.get_meta("inspector_action_item"))==id),"actual bag inspector actions match selected owned item id"):return
	await _raw("bag-selected")
	var seller:Dictionary=game.npcs[0]
	seller.online=true;seller.gold=10000;seller.energy=100.0;seller.energy_time=game.time_min;seller.session_end=game.time_min+120.0;seller.break_until=0.0;seller.next_action=game.time_min+60.0
	if not check(S.transition_presence(game,str(seller.id),true).get("ok",false),"actual online seller fixture"):return
	var rng:=RandomNumberGenerator.new();rng.seed=99471
	var listing:Dictionary=B11Economy.generate_item(20,[0,0,100,0,0,0],rng,"QA actual auction fixture","ring","mage")
	if not check(B11Economy.assign_reward_item(seller,listing,"qa:combined:auction").get("ok",false),"actual seller owns generated item"):return
	if not await _settle_ticket(game.activity_start_economy(seller,"auction_list",{"item_id":listing.id,"start_price":400,"buy_now":400,"duration":180})):return
	var lot_id:String=""
	for lot in Auction.catalog(game):
		if lot.get("item",{}).get("id")==listing.id:lot_id=str(lot.id);break
	if not check(not lot_id.is_empty() and B11Economy.find_item(seller,listing.id).is_empty(),"actual escrow reservation and physical item removed from seller"):return
	if not await _nav("auction"):return
	var visible_lots:Array=metanodes(ui.center,"commerce_auction_lot")
	if not check(visible_lots.any(func(n):return str(n.get_meta("commerce_auction_lot"))==lot_id),"actual exact canonical auction listing rendered"):return
	await _raw("auction-listing")

func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--size=1600x900":requested=Vector2i(1600,900)
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
		if arg.begins_with("--source-sha="):source_sha=arg.trim_prefix("--source-sha=")
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and OS.get_environment("RUBEZH_SOLO_QA_XDG").simplify_path()==xdg and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/") and DisplayServer.get_name()!="headless" and source_sha.length()==40 and capture_dir.is_absolute_path() and DirAccess.make_dir_recursive_absolute(capture_dir)==OK,"isolated data, exact source and actual native renderer"):quit(2);return
	fixture_mode="small";use_pixels=true
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false;game.save_path="user://q06_combined_review.save"
	root.borderless=true;root.size=requested;root.position=Vector2i.ZERO;Engine.max_fps=60
	if not check(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null and game.create_character("QA Маг",0,"mage","QA Review","small",928137).get("ok",false) and game.npcs.size()==1000,"actual new isolated seeded Mage with NPC world"):quit(2);return
	game.set_speed(0);ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(6);ui._close_modal()
	await _resize(requested)
	var before:String=_before_digest()
	await _trade()
	check(_before_digest()==before,"shop/donation/auction/VIP routing never spends or mutates canonical state")
	await _read_only_dungeon()
	# One real settlement and one genuine contextual city route, not a
	# repeated comprehensive membership journey.
	if requested==Vector2i(1600,900):
		game.player.level=5;game.player.progress[ui.Combat.progress_key("normal",0)]=1
		if await _settle_ticket(game.party_create("QA Обзор",true,3)):
			var own:Dictionary=PartyRules.party_of(game,game.player)
			check(not own.is_empty() and own.get("leader_id")=="player","actual settled self-led group")
			if await _nav("city"):
				check(ui.city_party_button.text=="Мой отряд","contextual correct own-group route")
				if await press(ui.city_party_button,"actual city own-party button"):
					check(ui.current_tab=="party" and PartyRules.party_of(game,game.player).id==own.id,"actual group transition opens exact settled group")
					await _raw("party-own")
	await _hero_bag_auction()
	check(not FileAccess.file_exists(game.save_path) and game.save_enabled==false,"no save written")
	print("Q06_COMBINED_UI source=",source_sha," checks=",checks," failures=",failures," clicks=",clicks," originals=",image_count," resolution=",requested)
	quit(0 if failures==0 else 1)
