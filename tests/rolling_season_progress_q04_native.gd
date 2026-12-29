extends "res://tests/beta11_native_visual_qa.gd"
## Same untouched parent / candidate, real seeded solo world and real Main.
## No manufactured leaderboard rank, match, season boundary or reward.
var baseline:bool=false

func exercise(size:Vector2i)->void:
	await _resize(size)
	if not await _nav("seasons"):return
	if not await press(find_button(ui.center,"Личный сезон"),"actual personal season"):return
	var state:Dictionary=game.season_state
	var actor:Dictionary=game.player
	var own:Dictionary=actor["season"]
	var board:Array=game.leaderboard("season_rating",1001)
	var rank:int=0
	for index in board.size():
		if board[index]["id"]==actor["id"]:rank=index+1;break
	if not check(board.size()==1001 and rank>0 and state.get("index")==own.get("index") and state.get("start")<=game.time_min and game.time_min<state.get("end"),"actual current season data and exact full-board own rank #"+str(rank)):return
	print("SEASON_NATIVE rank=",rank," Elo=",own.get("rating")," career=",actor.get("rating")," start=",state.get("start")," end=",state.get("end")," now=",game.time_min)
	if not baseline:
		var places:Array=metanodes(ui.center,"season_own_place")
		var timeline:Array=metanodes(ui.center,"season_calendar_caption")
		var clocks:Array=metanodes(ui.center,"season_calendar_progress")
		var leaders:Array=metanodes(ui.center,"season_leader_actor_id")
		var duration:float=float(state["end"])-float(state["start"])
		var elapsed:float=game.time_min-float(state["start"])
		var left:int=ceili(float(state["end"])-game.time_min)
		var expected_caption:String="День %d из %d · до конца: %d д. %d ч. %d мин."%[floori(elapsed/1440.0)+1,ceili(duration/1440.0),left/1440,(left%1440)/60,left%60]
		check(places.size()==1 and int(places[0].get_meta("season_own_place"))==rank and places[0].text=="#%d из %d"%[rank,board.size()] and places[0].tooltip_text.contains("Не итог сезона"),"visible exact current place, not claimed final result")
		check(timeline.size()==1 and timeline[0].text==expected_caption,"actual time-derived season day and remaining duration")
		check(clocks.size()==1 and clocks[0] is ProgressBar and clocks[0].max_value==duration and clocks[0].value==elapsed and not clocks[0].show_percentage,"actual clock fraction without invented progress")
		var values:Dictionary={"СЕЗОННЫЙ ELO":str(own["rating"]),"ПОБЕД":str(own["wins"]),"ПОРАЖЕНИЙ":str(own["losses"]),"КАРЬЕРНЫЙ ELO":str(actor["rating"])}
		for node in metanodes(ui.center,"social_metric"):
			var key:String=str(node.get_meta("social_metric"))
			if values.has(key):
				check(exact_label(node,values[key])!=null,"exact unchanged "+key);values.erase(key)
		check(values.is_empty(),"all four actual prior metrics retained")
		check(leaders.size()==4 and leaders.map(func(node):return node.get_meta("season_leader_actor_id"))==board.slice(0,4).map(func(a):return str(a["id"])),"actual same four leaders, no fabricated podium")
		for item in places+timeline+clocks:
			check(ui.center_scroll.get_global_rect().encloses(item.get_global_rect()),"visible season dashboard control")
	await _raw("01-personal-season")
	if not await press(find_button(ui.center,"Рейтинг текущего сезона"),"actual full season ranking"):return
	check(ui.current_tab=="ranking" and ui.ranking_by=="season_rating" and ui.ranking_page==0 and ui.ranking_query.is_empty(),"existing full season rank route unchanged")
	var own_meta:Array=metanodes(ui.center,"ranking_own_place")
	check(own_meta.size()==1 and int(own_meta[0].get_meta("ranking_own_place"))==rank,"same exact rank on canonical full seasonal board")
	await _raw("02-full-season-board")
	if baseline:return
	check(metanodes(ui.center,"rank_jump_anchor").is_empty(),"full leaderboard route has no stale prior anchor")
	if not await _nav("seasons"):return
	if not await press(find_button(ui.center,"Моё место в сезоне"),"actual direct season place"):return
	var anchors:Array=metanodes(ui.center,"rank_jump_anchor")
	if not check(ui.current_tab=="ranking" and ui.ranking_by=="season_rating" and ui.ranking_page==(rank-1)/ui.RANK_PAGE_SIZE and ui.ranking_query.is_empty() and anchors.size()==1,"direct own exact seasonal page"):return
	var row:Control=anchors[0]
	check(row.get_meta("rank_actor_id")==actor["id"] and row.get_meta("rank_place")==rank and row.get_meta("rank_jump_anchor")==actor["id"] and ui.center_scroll.get_global_rect().encloses(row.get_global_rect()),"actual own exact seasonal row already visible")
	var metrics:Array=metanodes(row,"rank_metric_key")
	check(metrics.size()==1 and metrics[0].get_meta("rank_metric_key")=="season_rating" and metrics[0].text==ui._fmt(own["rating"]) and find_button(row,"История")!=null and find_button(row,"Профиль")!=null,"actual Elo/history/profile presentation preserved")
	await _raw("03-own-season-board")
	if not await _nav("seasons"):return
	if not await press(find_button(ui.center,"Рейтинг текущего сезона"),"actual full leaderboard again"):return
	check(ui.current_tab=="ranking" and ui.ranking_page==0 and metanodes(ui.center,"rank_jump_anchor").is_empty(),"top route deliberately clears prior own anchor")

func _run()->void:
	Engine.max_fps=60
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
		if arg=="--baseline":baseline=true
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/") and capture_dir.is_absolute_path() and DisplayServer.get_name()!="headless" and DirAccess.make_dir_recursive_absolute(capture_dir)==OK,"isolated native display/profile"):
		quit(2);return
	game=root.get_node("Game")
	if not check(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null,"fresh standalone world"):
		quit(2);return
	game.save_enabled=false;game.set_process(false);game.activity_worker_count=1;game.save_path="user://q04_season_isolated.save"
	if not check(game.create_character("QA Дозорный",0,"warrior","QA Рубеж","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual new solo NPC world"):
		quit(2);return
	game.set_speed(0);game.advance_minutes(30,false)
	root.borderless=true;root.position=Vector2i.ZERO;root.size=Vector2i(1920,1080)
	if not check(change_scene_to_file("res://scenes/main.tscn")==OK,"actual current Main"):
		quit(2);return
	await frames(8);ui=current_scene
	if is_instance_valid(ui.modal):ui._close_modal()
	var before:String=W.digest([game.player,game.npcs,game.season_state,game.season_tournaments,game.activity_data,game.rng.state])
	for size in [Vector2i(1920,1080),Vector2i(1600,900)]:await exercise(size)
	check(before==W.digest([game.player,game.npcs,game.season_state,game.season_tournaments,game.activity_data,game.rng.state]) and not FileAccess.file_exists(game.save_path),"navigation never alters ranks/season history/NPCs/RNG/resources")
	check(image_count==(4 if baseline else 6),"matching native originals and actual direct season places")
	print("SEASON_PROGRESS_Q04_NATIVE ","PASS" if failures==0 else "FAIL"," baseline=",baseline," checks=",checks," clicks=",clicks," failures=",failures," images=",image_count)
	quit(0 if failures==0 else 1)
