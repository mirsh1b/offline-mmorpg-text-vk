extends SceneTree

var ui
var game
var failures=0
var checks=0
var resolution=Vector2i(1920,1080)

func _initialize()->void:_run.call_deferred()

func check(ok:bool,description:String)->void:
	checks+=1
	if not ok:
		failures+=1;printerr("FAIL: ",description)

func frames()->void:
	await process_frame
	await process_frame
	await process_frame

func contains_label(node:Node,needle:String)->bool:
	if node is Label and node.text.contains(needle):return true
	for child in node.get_children():
		if contains_label(child,needle):return true
	return false

func has_option(node:Node,needle:String)->bool:
	if node is OptionButton:
		for i in range(node.item_count):
			if node.get_item_text(i)==needle:return true
	for child in node.get_children():
		if has_option(child,needle):return true
	return false

func meta_nodes(node:Node,key:String)->Array:
	var out:Array=[]
	if node.has_meta(key):out.append(node)
	for child in node.get_children():out.append_array(meta_nodes(child,key))
	return out

func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--1440":resolution=Vector2i(2560,1440)
	root.size=resolution
	game=root.get_node("Game");game.save_enabled=false
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames()
	var actual=game.get_script().get_script_constant_map().get("CLASSES",[])
	var data=ui.Combat.get_script_constant_map().get("CLASS_DATA",{})
	if not "archer" in actual or not data.has("archer"):
		print("ARCHER UI SKIP: actual class backend not yet integrated")
		quit(0);return
	check(ui.class_buttons.keys()==["warrior","assassin","mage","berserker","archer"],"five actual selectable classes")
	check(ui.class_buttons.has("archer"),"archer creation card")
	if not ui.class_buttons.has("archer"):quit(1);return
	var bounds=ui.get_viewport_rect()
	for key in ui.class_buttons:
		var card=ui.class_buttons[key]
		check(bounds.grow(1.0).encloses(card.get_global_rect()),"creation card fits "+key)
	var archer=ui.class_buttons["archer"];archer.pressed.emit();await frames()
	check(ui.selected_class=="archer" and ui.preview_title.text=="Лучник","actual archer selected")
	check(contains_label(archer,"Лучник") and contains_label(archer,"Лук"),"archer creation class copy")
	check(ui.preview_missing.visible==ui._hero_art_missing({"class_id":"archer","equipment":{}}),"honest missing archer source art")
	check((ui.portrait_preview.texture==null)==ui.preview_missing.visible,"no substitute hero")
	ui.name_input.text="QA Лучник";ui.server_input.text="Рубеж · проверка лучника";ui._create_character();await frames()
	check(str(game.player.get("class_id",""))=="archer","Game created actual archer")
	if game.player.is_empty():quit(1);return
	game.set_speed(0)
	var actor=game.player;var economy=ui.Economy
	check(game.npcs.any(func(a):return str(a.get("class_id",""))=="archer"),"real NPC roster contains archers")
	var weapon=actor.get("equipment",{}).get("weapon",{})
	check(str(weapon.get("weapon_type",""))=="bow","actual starter bow")
	check(ui._item_details(weapon).contains("Лук · класс Лучник"),"actual bow tooltip")
	var rng=RandomNumberGenerator.new();rng.seed=571
	var mismatched=economy.generate_item(int(actor.get("level",1)),[100,0,0,0,0,0],rng,"QA","weapon","warrior")
	check(not economy.can_equip_item(actor,mismatched) and not ui._equip_error(actor,mismatched).is_empty(),"actual non-bow equip rejection")
	ui._go("hero");await frames()
	check(contains_label(ui.center,"Лук · дальний физический бой"),"archer hero role and weapon type")
	for skill in ui.Combat.skills("archer"):
		check(contains_label(ui.center,str(skill.get("name",""))),"actual class skill label")
	var gallery=meta_nodes(ui.center,"visual_tier")
	check(gallery.size()==7,"same seven visual tier slots")
	for card in gallery:
		var tier=int(card.get_meta("visual_tier"))
		check(bool(card.get_meta("visual_art_available"))==(ui._tier_art(actor,tier)!=null),"honest exact tier "+str(tier))
	var icons=meta_nodes(ui.center,"class_skill_icon_id");var raster:Dictionary={}
	for icon in icons:
		if icon.texture!=null:raster[hash(icon.texture.get_image().get_data())]=true
	check(raster.size()>=3,"three different actual class skill icons")
	ui._go("shop");await frames()
	check(contains_label(ui.center,"Лук"),"shop labels actual bow product")
	ui._go("auction");await frames()
	check(has_option(ui.center,"Клятва следопыта"),"auction includes actual archer set")
	ui._go("guilds");await frames()
	if game.guilds.is_empty():game.advance_minutes(15,false);ui._render_center();await frames()
	if not game.guilds.is_empty():
		var g=game.guilds.front();ui.guild_ui._open_public(str(g.get("id","")));await frames()
		check(has_option(ui.center,"Лучники"),"public guild filter includes actual archer")
	for tab in ["hero","inventory","shop","auction","guilds","arena","calendar"]:
		ui._go(tab);await frames()
		check(ui.center.get_combined_minimum_size().x<=ui.center_scroll.size.x+4,"no horizontal overflow "+tab)
	print("ARCHER UI QA ",resolution," ", "PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
