extends SceneTree

func _initialize()->void:
	call_deferred("run")

func run()->void:
	var game=root.get_node("Game")
	game.save_enabled=false
	var ui=load("res://scenes/main.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	game.create_character("Герой Отряда",0,"warrior","Пати QA","f2p",7103)
	game.set_speed(0)
	await process_frame
	if ui.party_ui==null:printerr("Party UI missing");quit(1);return
	ui._go("party")
	await process_frame
	if not game.party_create("Отряд Стражей",true,3).get("ok",false):printerr("Party create failed");quit(2);return
	game.party_set_goal(0,1,"normal",3,true)
	var Party=load("res://scripts/parties.gd")
	var party=Party.party_of(game,game.player)
	game.advance_minutes(10,false)
	var joined=0
	for a in Party.lfg_candidates(game,game.player,"normal",0,1,20):
		var actor=a.get("actor",{})
		if game.party_invite(str(actor.id)).get("ok",false) and Party.respond_invite(game,actor,str(party.id),true).get("ok",false):joined+=1
		if joined>=2:break
	if party.get("members",[]).size()<2:printerr("No real eligible party members");quit(3);return
	ui._go("party")
	await process_frame
	var start=game.party_dungeon(0,1,true,"normal",[])
	if not start.get("ok",false):printerr("Party dungeon rejected ",start);quit(4);return
	await process_frame
	var snapshot=game.manual_state()
	print("PARTY actual participants ",party.get("members",[])," units=",snapshot.get("units",[]).size()," team=",snapshot.get("team_mode",false)," tab=",ui.current_tab)
	if ui.current_tab!="manual" or not snapshot.get("team_mode",false):printerr("Party manual UI failed");quit(5);return
	var c=snapshot.get("choice",{})
	if c.get("waiting",false):game.manual_step(int(c.get("recommended_target",1)),str(c.get("recommended_skill","basic")))
	if not game.manual_pending.is_empty():game.manual_auto()
	await process_frame
	if ui.current_tab!="battle" or not game.manual_pending.is_empty():printerr("Party battle finish failed");quit(6);return
	ui._go("party")
	await process_frame
	print("PARTY UI PASS actual battle winner=",game.last_battle.get("winner",-1)," fights=",party.get("fights",0)," wins=",party.get("wins",0))
	quit()
