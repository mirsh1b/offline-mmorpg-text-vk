extends SceneTree

func _initialize()->void:
	call_deferred("run")

func run()->void:
	var game=root.get_node("Game")
	game.save_enabled=false
	var ui=load("res://scenes/main.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	if game.player.is_empty():game.create_character("Глава Испытания",0,"warrior","Проверка Групп","f2p",42096)
	game.set_speed(0)
	var Guild=load("res://scripts/guilds.gd")
	var create=game.guild_create("Орден Испытания",true)
	if not create.get("ok",false):printerr("create fail ",create);quit(1);return
	var own=Guild.guild_of(game,game.player)
	game.guild_set_recruit_policy(8,"balanced",true,1)
	var joined=0
	for actor in game.npcs:
		if actor.get("guild_id","")=="" and game.energy_of(actor)>=15:
			var invite=game.guild_invite(str(actor.id))
			if not invite.get("ok",false):continue
			var accept=Guild.accept_invite(game,actor,str(own.id))
			if accept.get("ok",false):joined+=1
			if joined>=7:break
	print("GROUP TEST recruited ",joined," actual members")
	if joined<2:printerr("Insufficient actual members");quit(2);return
	game.advance_minutes(35,false)
	var eligible=0
	for attempt in range(10):
		eligible=1
		for a in Guild.members(game,str(own.id)):
			if a.get("id","")!="player" and a.get("online",false) and game.energy_of(a)>=15:eligible+=1
		if eligible>=3:break
		game.advance_minutes(30,false)
	print("GROUP TEST real online eligible=",eligible," world minute=",game.time_min)
	if eligible<3:printerr("Not enough real online");quit(2);return
	ui._go("guilds")
	ui.guild_ui.section="war"
	ui._render_center()
	await process_frame
	var result={}
	ui.manual_mode=true
	for rival in game.guilds:
		if str(rival.id)==str(own.id):continue
		result=game.guild_war(str(rival.id),[],true)
		if result.get("ok",false):break
	if not result.get("ok",false):printerr("No real eligible rival ",result);quit(3);return
	await process_frame
	var snapshot=game.manual_state()
	print("GROUP actual manual units=",snapshot.get("units",[]).size()," team_mode=",snapshot.get("team_mode",false)," UI=",ui.current_tab)
	if not snapshot.get("team_mode",false) or snapshot.get("units",[]).size()<6 or ui.current_tab!="manual":printerr("invalid formation");quit(4);return
	var ch=snapshot.get("choice",{})
	if ch.get("waiting",false):
		var step=game.manual_step(int(ch.get("recommended_target",1)),str(ch.get("recommended_skill","basic")))
		if not step.get("ok",false):printerr("invalid step ",step);quit(5);return
		await process_frame
	if not game.manual_pending.is_empty():result=game.manual_auto()
	await process_frame
	print("GROUP RESULT ",result.get("winner",-1)," pending=",game.manual_pending.is_empty()," battle tab=",ui.current_tab)
	if not game.manual_pending.is_empty() or ui.current_tab!="battle":printerr("invalid finalize");quit(6);return
	ui._go("guilds")
	ui.guild_ui.section="log"
	ui._render_center()
	await process_frame
	print("GROUP UI PASS; last war=",own.get("last_war",{}).get("summary",""))
	quit()
