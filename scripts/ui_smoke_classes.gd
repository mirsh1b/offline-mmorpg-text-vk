extends SceneTree
# UI acceptance only. A base-only run verifies widgets without claiming that the
# other modules are integrated; the normal run requires all four real classes.
var failures:Array[String]=[]

func _initialize()->void:
	call_deferred("run")

func check(condition:bool,description:String)->void:
	if not condition:
		failures.append(description)
		printerr("FAIL: ",description)

func inside(rect:Rect2,bounds:Rect2)->bool:
	return bounds.grow(1.0).encloses(rect)

func labels(node:Node,needle:String="")->Array[Label]:
	var out:Array[Label]=[]
	if node is Label and (needle.is_empty() or node.text.contains(needle)):out.append(node)
	for child in node.get_children():out.append_array(labels(child,needle))
	return out

func buttons(node:Node,title:String)->Array[Button]:
	var out:Array[Button]=[]
	if node is Button and node.text==title:out.append(node)
	for child in node.get_children():out.append_array(buttons(child,title))
	return out

func controls_with(node:Node,meta:String)->Array[Control]:
	var out:Array[Control]=[]
	if node is Control and node.has_meta(meta):out.append(node)
	for child in node.get_children():out.append_array(controls_with(child,meta))
	return out

func option_contains(node:Node,needle:String)->bool:
	if node is OptionButton:
		for i in range(node.item_count):
			if node.get_item_text(i)==needle:return true
	for child in node.get_children():
		if option_contains(child,needle):return true
	return false

func ineligible_item(economy,actor:Dictionary,integrated:bool)->Dictionary:
	# Explicit test fixture, never awarded or written to a real save.
	var rng=RandomNumberGenerator.new()
	rng.seed=8206
	var it=economy.generate_item(int(actor.level) if integrated else int(actor.level)+1,[100,0,0,0,0,0],rng,"UI QA fixture","weapon","mage")
	return it

func run()->void:
	var args=OS.get_cmdline_user_args()
	var isolated=args.has("--ui-only")
	var requested=Vector2i(1920,1080)
	for arg in args:
		if arg.begins_with("--size="):
			var dims=arg.trim_prefix("--size=").split("x")
			if dims.size()!=2 or not dims[0].is_valid_int() or not dims[1].is_valid_int() or int(dims[0])<1 or int(dims[1])<1:
				printerr("Invalid --size=WIDTHxHEIGHT");quit(2);return
			requested=Vector2i(int(dims[0]),int(dims[1]))
	root.size=requested
	var game=root.get_node("Game")
	game.save_enabled=false
	var ui=load("res://scenes/main.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	await process_frame
	var display_bounds=ui.get_viewport_rect()
	check(root.size==requested,"actual viewport window matches requested resolution")
	print("RESOLUTION requested=",requested," window=",root.size," canvas=",ui.size," visible_bounds=",display_bounds)
	check(game.player.is_empty(),"isolated QA world")
	if not game.player.is_empty():quit(1);return
	var expected=["warrior","assassin","mage","berserker"]
	var actual_ids=game.get_script().get_script_constant_map().get("CLASSES",[])
	var class_data=ui.Combat.get_script_constant_map().get("CLASS_DATA",{})
	if "archer" in actual_ids and class_data.has("archer"):expected.append("archer")
	check(ui.class_buttons.keys()==expected,"ordered actual creation classes")
	for i in range(expected.size()):
		var key=expected[i]
		var card=ui.class_buttons.get(key)
		if card==null:continue
		check(inside(card.get_global_rect(),display_bounds),"creation card inside viewport: "+key)
		for j in range(i):
			var other=ui.class_buttons[expected[j]]
			check(not card.get_global_rect().intersects(other.get_global_rect()),"creation cards do not overlap "+key)
		for label in labels(card):
			if label.visible:check(inside(label.get_global_rect(),card.get_global_rect()),"creation card label inside border: "+label.text)
		card.pressed.emit()
		await process_frame
		check(ui.selected_class==key and ui.preview_title.text==ui.CLASS_NAMES[key],"class selection and left preview: "+key)
		for other_key in expected:check(ui.class_buttons[other_key].button_pressed==(other_key==key),"only selected class is pressed: "+other_key)
		check(ui.preview_missing.visible==ui._hero_art_missing({"class_id":key,"equipment":{}}),"honest missing-art state: "+key)
		check((ui.portrait_preview.texture==null)==ui.preview_missing.visible,"no substitution shown at absent asset: "+key)
		print("CREATION CLASS ",key," rect=",card.get_global_rect()," art=",not ui.preview_missing.visible)
	var before_avatar=int(ui.selected_avatar)
	ui._change_avatar(1)
	check(ui.selected_avatar==posmod(before_avatar+1,6),"selected class avatar control")
	var create=buttons(ui,"ВОЙТИ В МИР")
	check(create.size()==1 and inside(create.front().get_global_rect(),display_bounds),"creation CTA inside viewport")
	check(not labels(ui.class_buttons["berserker"],"Двуручный меч").is_empty(),"berserker weapons identified at creation")
	if isolated:ui._choose_class("warrior")
	else:ui._choose_class("berserker")
	ui.name_input.text="UI Контроль"
	ui.server_input.text="UI QA изолированный"
	ui._create_character()
	await process_frame
	await process_frame
	check(not game.player.is_empty(),"UI creation actually started the world")
	if game.player.is_empty():quit(1);return
	game.set_speed(0)
	var p=game.player
	var econ=ui.Economy
	var expected_class="warrior" if isolated else "berserker"
	check(str(p.class_id)==expected_class,"created class matches selected class")
	if not isolated:
		check(econ.has_method("gear_visual_name") and econ.has_method("equip_rejection"),"authoritative tier names and class restriction API")
		check(p.equipment.weapon.get("weapon_type","")=="two_handed_sword","starter two-handed sword")
		check(game.npcs.any(func(a):return a.get("class_id","")=="berserker"),"real NPC roster contains the fourth class")
	check(game.npcs.size()==1000,"1000 population retained")
	var actor_before=p.duplicate(true)
	ui._go("hero")
	await process_frame
	await process_frame
	check(is_instance_valid(ui.tier_gallery_view),"hero visual tier gallery visible")
	var gallery=ui.tier_gallery_view
	var tiers=controls_with(gallery,"visual_tier")
	check(tiers.size()==7,"seven exact visual tier cards")
	var current=int(econ.gear_visual_tier(p))
	for card in tiers:
		var tier=int(card.get_meta("visual_tier"))
		check(bool(card.get_meta("active_visual_tier"))==(tier==current),"current tier highlight "+str(tier))
		check(not labels(card,ui._visual_tier_name(tier)).is_empty(),"localized tier name "+str(tier))
		var exact_asset=ui._tier_art(p,tier)
		check(bool(card.get_meta("visual_art_available"))==(exact_asset!=null),"exact art or explicit absence "+str(tier))
		check((not labels(card,"Графика недоступна").is_empty())==(exact_asset==null),"art absence not hidden "+str(tier))
		print("GALLERY TIER ",tier," actual=",tier==current," art=",exact_asset!=null)
	check(p==actor_before,"gallery does not mutate live actor/equipment")
	var false_override=p.duplicate(true)
	false_override["gear_visual_tier"]=6
	check(ui._visual_tier(false_override)==current,"live gear outranks arbitrary snapshot field")
	for cls in expected:
		for tier in range(7):
			check(ui._visual_tier({"class_id":cls,"gear_visual_tier":tier})==tier,"compact battle tier "+cls+"/"+str(tier))
	check(ui.center.get_combined_minimum_size().x<=ui.center_scroll.size.x+4,"hero width fits at requested resolution")
	# The real equip command and the UI button must agree. On old modules this
	# checks the level-gate; after integration it checks a class-only mismatch.
	var forbidden=ineligible_item(econ,p,not isolated)
	p.inventory.append(forbidden)
	var rejection=ui._equip_error(p,forbidden)
	check(not rejection.is_empty(),"canonical reason for incompatible gear")
	ui._go("inventory")
	ui.selected_item=str(forbidden.id)
	ui._render_center()
	await process_frame
	var forbidden_buttons=buttons(ui.center,"Надеть нельзя")
	check(forbidden_buttons.size()==1 and forbidden_buttons.front().disabled,"forbidden equip disabled")
	check(not labels(ui.center,rejection).is_empty(),"visible equip reason")
	check(labels(ui.center,"ГС после замены").is_empty(),"no illegal hypothetical gear score")
	var equipped_before=p.equipment.duplicate(true)
	check(not game.equip(str(forbidden.id)).get("ok",false),"engine rejects same forbidden item")
	check(p.equipment==equipped_before,"rejected equip leaves existing gear")
	ui._go("auction")
	await process_frame
	check(option_contains(ui.center,"Клятва сокрушителя"),"berserker set filter in actual auction")
	check(not buttons(ui.center,"Применить фильтры").is_empty(),"auction filter remains usable")
	check(ui.center.get_combined_minimum_size().x<=ui.center_scroll.size.x+4,"auction width fits at requested resolution")
	# Use actual canonical escrow instead of asserting an enabled purchase
	# button for a fictitious UI-only lot. The preceding forbidden gear is
	# an isolated fixture; register its actual ownership with a real NPC.
	p.inventory.erase(forbidden)
	var seller:Dictionary={}
	for actor in game.npcs:
		if not game.activity_busy(str(actor["id"])):seller=actor;break
	check(not seller.is_empty(),"available real NPC seller for incompatible item")
	if not seller.is_empty():
		check(econ.assign_reward_item(seller,forbidden,"qa:ui:incompatible_market").get("ok",false),"real seller owns fixture item")
		var auction=load("res://scripts/auction.gd")
		var posted:Dictionary={}
		if game.activity_scheduler_enabled():
			posted=game.activity_start_economy(seller,"auction_list",{"item_id":str(forbidden.id),"start_price":1,"buy_now":1,"duration":180})
			if posted.get("pending",false):
				var scheduler=load("res://scripts/activity_scheduler.gd")
				var job:Dictionary=scheduler.job(game,str(posted["job_id"]))
				check(game.activity_process_due_until(int(job["end_ms"])).get("ok",false),"canonical listing completes")
		else:posted=auction.list_item(game,seller,str(forbidden.id),1,1,180)
		var fixture:Dictionary={}
		for lot in auction.catalog(game):
			if lot.get("item",{}).get("id")==forbidden.id:fixture=lot;break
		check(posted.get("ok",false) and not fixture.is_empty(),"real incompatible lot in escrow")
		if not fixture.is_empty():
			var fixture_holder=VBoxContainer.new();ui.center.add_child(fixture_holder)
			ui.auction_ui._listing(fixture_holder,fixture,p)
			var buy=buttons(fixture_holder,"Выкупить: 1 зол.")
			check(not labels(fixture_holder,"Нельзя надеть").is_empty(),"auction warns of class/level incompatibility")
			check(buy.size()==1 and not buy.front().disabled,"real trade allowed although equip is not")
			fixture_holder.queue_free()
	ui._go("shop")
	await process_frame
	if not isolated:
		check(not labels(ui.center,"Двуручный меч").is_empty(),"shop explicitly sells the berserker weapon")
		check(not labels(ui.center,"Берсерк").is_empty() or ui._class(p)=="Берсерк","berserker labels")
	ui._go("hero")
	await process_frame
	check(game.set_combat_formation("back").get("ok",false),"existing formation command still works")
	check(game.set_combat_formation("auto").get("ok",false),"formation auto still works")
	if not isolated:check(not labels(ui.center,"Ярость берсерка").is_empty(),"hero skills sourced from real combat data")
	ui._go("dungeon")
	await process_frame
	ui.manual_mode=true
	ui._battle_action("player_dungeon",[0,1])
	await process_frame
	await process_frame
	check(ui.current_tab=="manual" and not game.manual_pending.is_empty(),"real dungeon manual starts")
	if not isolated:
		check(not labels(ui.center,"Ярость ").is_empty(),"actual rage meter from manual snapshot")
		var actions=ui.manual_ui.action_buttons
		check(actions.any(func(b):return b.text=="Размашистый удар"),"real berserker basic action text")
	check(ui.center.get_combined_minimum_size().x<=ui.center_scroll.size.x+4,"manual horizontal layout at requested resolution")
	var manual_cta=buttons(ui.center,"Завершить автобоем")
	check(manual_cta.size()==1 and inside(manual_cta.front().get_global_rect(),display_bounds),"existing auto completion CTA visible at requested resolution")
	if not game.manual_pending.is_empty():game.manual_auto()
	await process_frame
	if not isolated:
		var totals=game.player.get("combat_stats_totals",{})
		if totals.has("rage_gained"):
			ui._show_actor_stats(str(game.player.id))
			await process_frame
			check(not labels(ui.center,"Ярость накоплена").is_empty(),"actual persisted rage metric shown")
		else:check(false,"combat ledger records class-only rage counters")
	print("UI CLASS/TIER SMOKE ", "UI_ONLY" if isolated else "INTEGRATED"," failures=",failures)
	quit(0 if failures.is_empty() else 1)
