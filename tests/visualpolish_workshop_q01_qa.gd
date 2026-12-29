extends SceneTree
## Actual Main screen audit; optional native raw captures using isolated
## generated, owned and equipped items. No live user file or invented art.
const E=preload("res://scripts/economy.gd")
var ui:Control
var game:Node
var out:String=""
var requested:Vector2i=Vector2i(1920,1080)
var checks:int=0
var failures:int=0
var captures:int=0

func _initialize()->void:_run.call_deferred()
func _frames(n:int=5)->void:
	for i in n:await process_frame
func check(ok:bool,msg:String,detail:Variant="")->bool:
	checks+=1
	if not ok:failures+=1
	print("CHECK ","PASS" if ok else "FAIL"," ",msg," | ",detail)
	return ok
func stop()->void:
	print("WORKSHOP_Q01 checks=",checks," failures=",failures," originals=",captures," physical=",requested)
	quit(0 if failures==0 else 1)
func nodes(n:Node,key:String)->Array:
	var found:Array=[]
	if n.has_meta(key) and (not n is CanvasItem or n.is_visible_in_tree()):found.append(n)
	for child in n.get_children():found.append_array(nodes(child,key))
	return found
func btn(n:Node,title:String)->Button:
	if n is Button and n.text==title and n.is_visible_in_tree():return n
	for child in n.get_children():
		var b:Button=btn(child,title)
		if b!=null:return b
	return null
func capture(name:String)->void:
	if out.is_empty():return
	await RenderingServer.frame_post_draw
	var img:Image=root.get_texture().get_image()
	if check(img!=null and img.get_size()==requested and img.save_png(out.path_join(name+".png"))==OK,"raw native "+name,requested):captures+=1
func _rect(n:Control)->Rect2:return n.get_global_rect() if is_instance_valid(n) else Rect2()
func _create_item(p:Dictionary,slot:String,r:int,level:int,rng:RandomNumberGenerator,serial:int,equip:bool=false)->Dictionary:
	var weights:Array=[0,0,0,0,0,0];weights[r]=100
	var it:Dictionary=E.generate_item(level,weights,rng,"Изолированный QA трофей",slot,"warrior")
	if int(it.get("rarity",-1))!=r or not E.assign_reward_item(p,it,"qa:q01:polish:%d"%serial).get("ok",false):return {}
	if equip and not E.equip(p,str(it.id)).get("ok",false):return {}
	return it

func _run()->void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):out=a.trim_prefix("--out=")
		if a=="--size=1600x900":requested=Vector2i(1600,900)
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and OS.get_environment("RUBEZH_UI_QA_XDG").simplify_path()==xdg and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/"),"isolated test data root"):stop();return
	if not out.is_empty() and not check(DisplayServer.get_name()!="headless" and out.is_absolute_path() and DirAccess.make_dir_recursive_absolute(out)==OK,"native captures only"):stop();return
	game=root.get_node("Game")
	if not check(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null,"fresh standalone world"):stop();return
	game.set_process(false);game.save_enabled=false;game.activity_worker_count=1
	root.borderless=true;root.size=requested;root.position=Vector2i.ZERO
	if not check(change_scene_to_file("res://scenes/main.tscn")==OK,"real Main"):stop();return
	await _frames(8);ui=current_scene
	var viewport:Rect2=root.get_visible_rect()
	var create:Button=btn(ui,"ВОЙТИ В МИР")
	check(ui.class_buttons.size()==5 and viewport.grow(1).encloses(_rect(create)),"actual creation CTA and five classes",[_rect(create),viewport])
	for k in ui.class_buttons:
		var card:Control=ui.class_buttons[k]
		check(viewport.grow(1).encloses(_rect(card)),"actual creation class visible "+str(k),_rect(card))
		var content:Control=null
		for child in card.get_children():
			if child is MarginContainer:content=child
		if content!=null:print("CREATION_CARD ",k," card=",_rect(card)," footer=",_rect(content)," end_delta=",_rect(content).end.y-_rect(card).end.y)
	await capture("01-creation")
	if not check(game.create_character("QA Герой_Длинный_Ник",0,"warrior","QA Frontier","f2p",928137).get("ok",false),"actual seeded solo character created"):stop();return
	game.set_speed(0)
	await _frames(4)
	ui._go("hero");await _frames()
	var slots:Array=nodes(ui.center,"hero_loadout_slot")
	var preview:Array=nodes(ui.center,"hero_preview_nominal")
	var gallery:Array=nodes(ui.center,"visual_tier")
	print("HERO_NOVICE viewport=",_rect(ui.center_scroll)," center_min=",ui.center.get_combined_minimum_size()," first_slot=",_rect(slots.front()) if not slots.is_empty() else Rect2()," last_slot=",_rect(slots.back()) if not slots.is_empty() else Rect2()," preview=",_rect(preview.front()) if not preview.is_empty() else Rect2()," gallery=",_rect(gallery.front()) if not gallery.is_empty() else Rect2())
	check(slots.size()==7 and preview.size()==1 and gallery.size()==7,"actual seven loadout slots and seven distinct art tiers")
	await capture("02-novice-hero")
	ui._go("inventory");await _frames()
	print("INVENTORY_START viewport=",_rect(ui.center_scroll)," center_min=",ui.center.get_combined_minimum_size()," cells=",nodes(ui.center,"inventory_item_id").size())
	await capture("03-novice-bag")
	var p:Dictionary=game.player
	p.level=65
	var rng:=RandomNumberGenerator.new();rng.seed=53411
	var serial:int=0
	for slot in E.SLOTS:
		serial+=1
		if not check(not _create_item(p,slot,serial%6,60,rng,serial,true).is_empty(),"real equipped "+slot):stop();return
	for r in range(6):
		for slot in ["weapon","helmet","chest","gloves","boots","ring","amulet"]:
			serial+=1
			if not check(not _create_item(p,slot,r,60,rng,serial,false).is_empty(),"real owned tier "+str(r)+" "+slot):stop();return
	await _frames()
	ui._go("hero");await _frames()
	slots=nodes(ui.center,"hero_loadout_slot");preview=nodes(ui.center,"hero_preview_nominal");gallery=nodes(ui.center,"visual_tier")
	print("HERO_EQUIPPED viewport=",_rect(ui.center_scroll)," center_min=",ui.center.get_combined_minimum_size()," first_slot=",_rect(slots.front())," last_slot=",_rect(slots.back())," preview=",_rect(preview.front())," gallery=",_rect(gallery.front()))
	check(_rect(ui.center_scroll).grow(1).encloses(_rect(slots.front())) and _rect(ui.center_scroll).grow(1).encloses(_rect(slots.back())),"all 7 equipped cards entirely on first viewport")
	await capture("04-equipped-hero")
	ui.center_scroll.ensure_control_visible(gallery.back());await _frames()
	await capture("05-hero-tier-gallery")
	ui._go("inventory");await _frames()
	var items:Array=nodes(ui.center,"inventory_item_id")
	var inspector:Array=nodes(ui.center,"inventory_inspector")
	var action:Array=nodes(ui.center,"inspector_action_item")
	print("INVENTORY_FULL viewport=",_rect(ui.center_scroll)," center_min=",ui.center.get_combined_minimum_size()," cells=",items.size()," first=",_rect(items.front())," last=",_rect(items.back())," inspector=",_rect(inspector.front()) if not inspector.is_empty() else Rect2()," equip=",_rect(action.front()) if not action.is_empty() else Rect2())
	check(items.size()==ui.INVENTORY_PAGE_SIZE and inspector.size()==1 and action.size()==2,"actual full first page and exact selected equip/sell actions")
	check(_rect(ui.center_scroll).grow(1).encloses(_rect(action.front())) and _rect(ui.center_scroll).grow(1).encloses(_rect(action.back())),"equip and sell actions available without scrolling")
	check(_rect(ui.center_scroll).grow(1).encloses(_rect(items.front())),"inventory grid begins in reachable viewport")
	await capture("06-equipped-bag")
	stop()
