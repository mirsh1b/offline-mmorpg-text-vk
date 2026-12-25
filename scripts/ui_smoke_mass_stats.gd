extends SceneTree
# QA-only endgame fixture. Real persistent actors and guild membership APIs,
# accelerated prerequisites, actual combat outcomes/statistics and UI.
var failures=0
func _initialize()->void:call_deferred("run")
func check(ok:bool,n:String)->void:
	if ok:print("PASS ",n)
	else:printerr("FAIL ",n);failures+=1
func free_actor(game,excluded:Array)->Dictionary:
	for a in game.npcs:
		if str(a.get("guild_id","")).is_empty() and not str(a.id) in excluded:return a
	return {}
func run()->void:
	root.size=Vector2i(1920,1080)
	var game=root.get_node("Game")
	game.save_enabled=false
	game.set_process(false)
	var ui=load("res://scenes/main.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	if game.player.is_empty():game.create_character("Полководец",0,"warrior","Тест UI 30×30","f2p",99173)
	game.set_speed(0)
	var Guild=load("res://scripts/guilds.gd")
	var Economy=load("res://scripts/economy.gd")
	check(game.guild_create("Стражи",true).get("ok",false),"guild create")
	var chief=free_actor(game,[])
	check(Guild.create(game,chief,"Легион",true).get("ok",false),"enemy guild")
	var own=Guild.guild_of(game,game.player);var enemy=Guild.guild_of(game,chief)
	game.time_min=135.0
	own["level"]=9;enemy["level"]=9
	game.guild_set_recruit_policy(32,"mass",true,1)
	Guild.set_recruit_policy(game,chief,32,"mass",true,1)
	var left:Array=["player"];var right:Array=[str(chief.id)]
	for i in range(29):
		var a=free_actor(game,left+right)
		if a.is_empty() or not Guild.apply(game,a,str(own.id)).get("ok",false):break
		left.append(str(a.id))
	for i in range(29):
		var a=free_actor(game,left+right)
		if a.is_empty() or not Guild.apply(game,a,str(enemy.id)).get("ok",false):break
		right.append(str(a.id))
	check(left.size()==30 and right.size()==30,"60 genuine distinct actors")
	for id in left+right:
		var actor=game.get_actor(id);actor["level"]=20;actor["online"]=true;actor["energy"]=100.0;actor["energy_time"]=game.time_min
	game.player["level"]=100
	ui._go("guilds");ui.guild_ui.section="war";ui.guild_ui.mass_mode=true;ui._render_center()
	await process_frame;await process_frame
	print("OWN ",Guild.mass_ready(game,str(own.id),true)," ENEMY ",Guild.mass_ready(game,str(enemy.id),false))
	check(Guild.mass_ready(game,str(own.id),true).ready and Guild.mass_ready(game,str(enemy.id),false).ready,"authoritative readiness")
	if not Guild.mass_ready(game,str(own.id),true).ready or not Guild.mass_ready(game,str(enemy.id),false).ready:quit(1);return
	print("MASS GUILD width ",ui.center.get_combined_minimum_size().x," / ",ui.center_scroll.size.x)
	check(ui.center.get_combined_minimum_size().x<=ui.center_scroll.size.x+4,"mass guild fits width")
	ui.manual_mode=true
	ui._battle_action("guild_mass_war",[str(enemy.id),[]])
	await process_frame;await process_frame
	var state=game.manual_state()
	print("MASS VISUAL width ",ui.center.get_combined_minimum_size().x," / ",ui.center_scroll.size.x)
	check(is_instance_valid(ui.manual_ui.visual),"graphical battle field")
	ui.manual_ui.mass_visual=false;ui._render_center();await process_frame;await process_frame
	print("MASS MANUAL width ",ui.center.get_combined_minimum_size().x," / ",ui.center_scroll.size.x)
	check(ui.current_tab=="manual" and state.get("units",[]).size()==60,"manual actual 60 units")
	check(ui.center.get_combined_minimum_size().x<=ui.center_scroll.size.x+4,"mass tactical grid fits width")
	var choice=state.get("choice",{})
	if choice.get("waiting",false):
		check(ui.manual_ui.skill_targets.size()==choice.get("skills",[]).size(),"legal target sets exposed")
		var result=game.manual_step(int(choice.recommended_target),str(choice.recommended_skill))
		check(result.get("ok",false),"actual selected turn")
		await process_frame
	if not game.manual_pending.is_empty():game.manual_auto()
	await process_frame;await process_frame
	check(ui.current_tab=="battle" and game.manual_pending.is_empty(),"battle result rendered")
	var rows=ui.battle_result.get("scoreboard",[])
	check(rows.size()==60,"60 authoritative scoreboard rows")
	if rows.size()!=60:quit(1);return
	ui._show_scoreboard(ui.battle_result)
	await process_frame;await process_frame
	print("SCOREBOARD width ",ui.center.get_combined_minimum_size().x," / ",ui.center_scroll.size.x)
	check(ui.current_tab=="scoreboard" and ui.stats_ui._rows(ui.score_record).size()==60,"scoreboard shown")
	check(ui.center.get_combined_minimum_size().x<=ui.center_scroll.size.x+4,"scoreboard fits width")
	ui.stats_ui.page=3;ui._render_center()
	ui.stats_ui.expanded=str([rows[0].id,rows[0].index]);ui.stats_ui.page=0;ui.stats_ui.sort_key="damage";ui._render_center()
	await process_frame
	ui._show_actor_stats("player")
	await process_frame;await process_frame
	check(int(game.player.get("combat_stats_totals",{}).get("battles",0))==1 and game.player.get("combat_scoreboards",[]).size()==1,"persistent career stats")
	print("CAREER width ",ui.center.get_combined_minimum_size().x," / ",ui.center_scroll.size.x)
	ui._show_actor_stats(str(left[1]));await process_frame
	check(game.get_actor(str(left[1])).get("combat_stats_history",[]).size()==1,"NPC actual contribution history")
	ui._go("ranking");ui.ranking_by="gear_score";ui._render_center()
	await process_frame
	var board=game.leaderboard("gear_score",1001);var sorted=true
	for i in range(1,board.size()):
		if Economy.gear_score(board[i-1])<Economy.gear_score(board[i]):sorted=false
	check(board.size()==1001 and sorted,"1001 actual GS leaderboard")
	print("GEAR SCORE ",Economy.gear_score(game.player)," / power ",ui._stat_power(game.player))
	print("UI MASS STATS failures=",failures)
	quit(0 if failures==0 else 1)
