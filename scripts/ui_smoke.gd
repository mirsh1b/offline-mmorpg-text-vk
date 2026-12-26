extends SceneTree

var failures: Array[String] = []

func _initialize() -> void:
	call_deferred("run")

func check(condition:bool,description:String)->void:
	if not condition:
		failures.append(description)
		printerr("FAIL: ",description)

func run() -> void:
	var game = root.get_node("Game")
	game.save_enabled=false
	var ui = load("res://scenes/main.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	print("UI CREATION READY ",ui.name_input.text)
	check(ui.name_input!=null,"creation form exists")
	if game.player.is_empty():
		game.create_character("Тестовый Странник",2,"warrior","Теневой Рубеж","medium",42096)
	await process_frame
	game.set_speed(0)
	check(game.npcs.size()==1000,"1000 persistent NPCs")
	for tab in ["city","hero","inventory","dungeon","tower","arena","boss","packs","shop","vip","ranking","guilds","auction","chronicle","chat","seasons","collection","wardrobe"]:
		ui._go(tab)
		await process_frame
		check(ui.center.get_child_count()>0,"tab "+tab+" produces real UI")
		print("UI TAB ",tab," child count ",ui.center.get_child_count()," min ",ui.center.get_combined_minimum_size())
	# The last page and search must reach members outside top 50.
	ui._go("ranking")
	ui.ranking_portraits=true
	ui.ranking_page=62
	ui._render_center()
	await process_frame
	check(ui.ranking_page==62,"full population pageable")
	var rank_grid:GridContainer
	for c in ui.center.get_children():
		if c is GridContainer:rank_grid=c;break
	check(is_instance_valid(rank_grid) and rank_grid.get_child_count()==9,"page 63 contains final 9 actual actors")
	ui.ranking_query=str(game.npcs[999].nick)
	ui.ranking_page=0
	ui._render_center()
	await process_frame
	rank_grid=null
	for c in ui.center.get_children():
		if c is GridContainer:rank_grid=c;break
	check(is_instance_valid(rank_grid) and rank_grid.get_child_count()>=1,"search exact final NPC")
	ui.ranking_query=""
	ui._profile(str(game.npcs[999].id))
	await process_frame
	check(ui.current_tab=="profile","last NPC profile reachable")
	print("UI PROFILE READY")
	check(game.claim_daily().get("ok",false),"claim real daily")
	ui._go("guilds")
	await process_frame
	check(ui.guild_ui!=null,"guild tab initialized")
	check(game.guild_create("Орден Испытания",true).get("ok",false),"found real guild")
	ui._go("guilds")
	await process_frame
	for section in ["members","recruit","raid","war","treasury","log"]:
		ui.guild_ui.section=section
		ui._render_center()
		await process_frame
		print("GUILD UI ",section," children=",ui.center.get_child_count())
		check(ui.center.get_child_count()>3,"guild section "+section)
	check(game.guild_contribute(20).get("ok",false),"treasury contribution")
	check(game.guild_grant_treasury("player",20).get("ok",false),"treasury grant")
	if game.has_method("guild_invest"):
		var Guild=load("res://scripts/guilds.gd");var g=Guild.guild_of(game,game.player)
		if int(g.get("treasury",0))>=100:check(game.guild_invest(100).get("ok",false),"real irreversible guild investment")
	if game.has_method("guild_set_recruit_policy"):check(game.guild_set_recruit_policy(6,"elite").get("ok",false),"leader recruit policy")
	var candidate={}
	for a in game.npcs:
		if str(a.get("guild_id","")).is_empty():candidate=a;break
	if not candidate.is_empty():
		check(game.guild_invite(str(candidate.id)).get("ok",false),"guild invite")
		var guild_module=load("res://scripts/guilds.gd")
		check(guild_module.accept_invite(game,candidate,str(game.player.guild_id)).get("ok",false),"NPC accepts real invitation")
		check(game.guild_set_rank(str(candidate.id),"officer").get("ok",false),"actual guild rank assignment")
		if game.has_method("guild_kick"):check(game.guild_kick(str(candidate.id)).get("ok",false) and str(candidate.get("guild_id",""))=="","actual leader member removal")
	ui._go("city")
	await process_frame
	check(game.buy_crystals("medium").get("ok",false),"buy virtual crystals")
	if game.has_method("equip_cosmetic"):
		var before_power=ui._stat_power(game.player)
		var equipped=false
		for appearance in game.cosmetics_catalog():
			if appearance.get("unlocked",false) and not str(appearance.get("id","")).ends_with("_none"):
				var equip=game.equip_cosmetic(str(appearance.get("slot","")),str(appearance.get("id","")))
				check(equip.get("ok",false),"real earned cosmetic equip")
				equipped=true
				break
		check(equipped and ui._stat_power(game.player)==before_power,"cosmetic has no power effect")
		ui._go("wardrobe")
		await process_frame
		print("COSMETICS actual selected ",game.player.get("cosmetic_equipped",{}))
	ui._go("packs")
	check(game.buy_pack("normal",1).get("ok",false),"buy real pack key")
	check(game.open_pack("normal",1).get("ok",false),"open real pack")
	await create_timer(2.4).timeout
	check(is_instance_valid(ui.modal),"actual pack overlay")
	ui._close_modal()
	ui._go("inventory")
	await process_frame
	if not game.player.inventory.is_empty():
		ui.selected_item=str(game.player.inventory[0].id)
		ui._render_center()
	await process_frame
	ui._go("auction")
	await process_frame
	check(ui.auction_ui!=null,"auction tab initialized")
	if not game.player.inventory.is_empty():
		var lot=game.auction_list(str(game.player.inventory[0].id),40,70,180)
		check(lot.get("ok",false),"actual auction listing")
		ui.auction_ui.section="mine"
		ui._render_center()
		await process_frame
		var catalog=game.auction_catalog()
		for l in catalog:
			if str(l.get("seller_id",""))=="player":check(game.auction_cancel(str(l.id)).get("ok",false),"actual auction cancellation");break
	for section in ["buy","sell","mine","history"]:
		ui.auction_ui.section=section
		ui._render_center()
		await process_frame
		print("AUCTION UI ",section," children=",ui.center.get_child_count())
	ui._go("dungeon")
	ui.selected_difficulty="elite"
	ui._render_center()
	await process_frame
	check(not ui.Combat.mode_unlocked(game.player,"elite"),"elite gate actual")
	ui.selected_difficulty="heroic"
	ui._render_center()
	await process_frame
	check(not ui.Combat.mode_unlocked(game.player,"heroic"),"heroic gate actual")
	ui.selected_difficulty="normal"
	ui._render_center()
	await process_frame
	var result = game.player_dungeon(0,1)
	check(result.get("ok",false),"actual dungeon combat")
	await create_timer(0.7).timeout
	print("UI BATTLE ",game.last_battle.get("winner",-1)," tab ",ui.current_tab)
	check(ui.current_tab=="battle","battle opens from Game signal")
	check(is_instance_valid(ui.active_battle),"native visual battle component")
	if is_instance_valid(ui.active_battle):ui.active_battle.skip()
	await process_frame
	check(ui.center.get_node_or_null("ResultPanel")!=null,"battle reward panel is present")
	ui._go("arena")
	await process_frame
	ui._go("dungeon")
	ui.manual_mode=true
	ui._battle_action("player_dungeon",[0,1])
	await process_frame
	check(ui.current_tab=="manual" and not game.manual_pending.is_empty(),"manual starts from UI toggle")
	var snapshot=game.manual_state()
	var old_events=snapshot.get("events",[]).size()
	ui._set_manual_speed(4)
	ui._set_manual_auto(true)
	await create_timer(.62).timeout
	ui._set_manual_auto(false)
	check(game.manual_pending.is_empty() or game.manual_state().get("events",[]).size()>old_events,"real reversible auto turns advance")
	snapshot=game.manual_state()
	if not snapshot.is_empty():
		var choice=snapshot.get("choice",{})
		var step=game.manual_step(int(choice.get("recommended_target",1)),str(choice.get("recommended_skill","basic")))
		check(step.get("ok",false),"real manual ability choice")
		await process_frame
		if not game.manual_pending.is_empty():check(game.manual_auto().get("ok",false),"manual to auto finalizes real battle")
		await process_frame
		check(game.manual_pending.is_empty() and ui.current_tab=="battle","manual finalized to battle result")
	ui.manual_mode=false
	ui.history_actor_id="player"
	ui.history_filter="all"
	ui.history_page=0
	ui._go("history")
	await process_frame
	check(ui.center.get_child_count()>3,"real full battle history")
	ui._go("city")
	var energy = game.energy_of()
	var old_time = game.time_min
	check(energy<100,"battle consumes energy")
	check(game.rest_player(15).get("ok",false),"rest action")
	check(game.energy_of()>energy and game.time_min>=old_time+15,"rest recharges by advancing world")
	game._prepare_offline(900.0,false)
	ui._refresh_live()
	await process_frame
	check(ui.offline_panel.visible and ui.offline_text.text.contains("Мин") or ui.offline_text.text.contains("мин"),"offline summary visible")
	ui._go("chronicle")
	await process_frame
	check(ui.center.get_child_count()>3,"chronicle real records")
	ui._go("chat")
	await process_frame
	var options=game.chat_replies("Мир","",{})
	print("QUICK REPLIES ",options.size())
	check(not options.is_empty(),"actual quick replies available after simulation")
	for option in options:
		if option.get("enabled",false):
			var old_chat_size=game.chat.size()
			var reply=game.chat_reply(str(option.id),str(option.get("target_id","")),str(option.get("channel","Мир")),option.get("context",{}))
			check(reply.get("ok",false),"actual contextual reply")
			print("QUICK REPLY ",reply)
			break
	ui._go("city")
	await process_frame
	print("UI SMOKE ","PASS" if failures.is_empty() else "FAIL","; REAL ACTORS=",game.npcs.size()," VIP=",game.player.vip," PACKS=",game.player.total_packs," ENERGY=",game.energy_of()," OFFLINE=",game.offline_summary)
	quit(0 if failures.is_empty() else 1)
