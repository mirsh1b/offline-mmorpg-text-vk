extends SceneTree
# Isolated actual Controls and legal Game API on one fresh QA world.
const B=preload("res://scripts/season_tournament.gd")
const T=preload("res://scripts/season_tournament_adapter.gd")
const Guild=preload("res://scripts/guilds.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
var game:Node
var ui
var checks:=0
var failures:=0
var capture_dir:String=""
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg)
func find_meta(node:Node,key:String,value:Variant)->Node:
	if node.has_meta(key) and node.get_meta(key)==value:return node
	for child in node.get_children():
		var found:=find_meta(child,key,value)
		if found!=null:return found
	return null
func labels(node:Node)->String:
	var text:String=str(node.get("text"))+"\n" if node is Label or node is Button else ""
	for child in node.get_children():text+=labels(child)
	return text
func click(node:Node)->bool:
	if not node is Button or node.disabled:return false
	node.pressed.emit()
	return true
func step(at:int)->bool:
	var r:Dictionary=game.activity_process_due_until(at)
	check(r.get("ok",false),"actual canonical boundary "+str(at)+" "+str(r.get("error","")))
	return bool(r.get("ok",false))
func ready(a:Dictionary)->void:
	a["online"]=true;a["energy"]=100.0;a["energy_time"]=game.time_min
	game.activity_data["physiology"].erase(a["id"])
	Scheduler.transition_presence(game,str(a["id"]),true)
	# Controlled real current leisure interval after the exact day-eight jump.
	# Do not leave an online fixture with its impossible day-zero session end.
	if str(a["id"])!="player":
		var now:float=float(game.time_min)
		a["break_until"]=0.0;a["session_start"]=now;a["session_end"]=now+180.0;a["last_online_update"]=now
		a["time_profile"]={"version":1,"free_time":1.0,"flexibility":1.0,"work_kind":"none","work_start_min":0,"work_duration_min":0,"work_week_mask":0,"sleep_minutes":420}
		a["schedule"]["windows"]=[{"start":fposmod(float(game.calendar_minutes()),1440.0),"duration":180.0}]
		a["schedule"]["week_mask"]=127;a["schedule"]["active_days"]=7
		a["base_schedule"]=a["schedule"].duplicate(true)
func capture(name:String)->void:
	if capture_dir.is_empty() or DisplayServer.get_name()=="headless":return
	await process_frame
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	check(img!=null and not img.is_empty() and img.save_png(capture_dir.path_join(name+".png"))==OK,"actual native screenshot "+name)
func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false;game.activity_worker_count=1
	game.save_path="user://tournament_ui_qa_%d.save"%OS.get_process_id()
	check(game.create_character("Тест Турниров",0,"warrior","QA UI","f2p",991736).get("ok",false),"1000 actual synthetic QA NPC")
	game.set_speed(0)
	var founding:Dictionary=game.guild_create("QA Турнирная Гильдия",true)
	check(founding.get("ok",false),"real player guild founding reserve")
	if not founding.get("ok",false) or not step(int(Scheduler.job(game,founding["job_id"])["end_ms"])):quit(1);return
	var mine:=Guild.guild_of(game,game.player)
	var enemy:Dictionary={}
	for g in game.guilds:
		if g["id"]!=mine["id"]:enemy=g;break
	if mine.is_empty() or enemy.is_empty():quit(1);return
	# Fixture only: actual existing NPC IDs; player is the right-side
	# defender by seed order to audit receipt access without initiator signal.
	enemy["rating"]=1200
	for g in [mine,enemy]:
		g["recruit_target"]=5
		for a in game.npcs:
			if g["members"].size()>=5:break
			if str(a.get("guild_id","")).is_empty():Guild._join(game,a,g)
		for a in Guild.members(game,str(g["id"])):ready(a)
	ui=load("res://scenes/main.tscn").instantiate()
	root.add_child(ui)
	await process_frame
	game.save_enabled=true
	var good_path:String=game.save_path
	ui._go("seasons")
	check(click(find_meta(ui.center,"season_panel","guild_war")),"actual tournament navigation tab")
	await process_frame
	var text:=labels(ui.center)
	check(text.contains("Гильдейский турнир 5×5") and text.contains("Не определён") and text.contains("Сетка ещё не сформирована"),"honest initial blank bracket and no champion")
	var register:=find_meta(ui.center,"tournament_register","guild_war")
	game.save_path="user://missing_tournament_ui_%d/fail.save"%OS.get_process_id()
	check(click(register),"registration UI button invoked with fault injection")
	await process_frame
	check(not game.tournament_status("guild_war").get("own_registered",false) and str(ui.banner.text).contains("не сохранена"),"durable failure visibly not successful")
	game.save_path=good_path
	check(click(find_meta(ui.center,"tournament_register","guild_war")),"real register UI action")
	await process_frame
	check(game.tournament_status("guild_war").get("own_registered",false) and labels(ui.center).contains("Заявка подтверждена"),"actual durable registration visible")
	await capture("01-registration")
	var c:=T._cycle(game)
	check(T._register(game,c,game.get_actor(str(enemy["leader_id"])),"guild_war"),"actual eligible rival NPC manager registration")
	if not step(B.registration_end(c)):quit(1);return
	B.advance(c,Scheduler.now_ms(game))
	var board:Dictionary=c["modes"]["guild_war"]
	if board["rounds"].is_empty():quit(1);return
	var row:Dictionary=board["rounds"][0][0]
	check(row["guild_ids"][1]==mine["id"],"player guild is right-side defender, not false initiator")
	ui._go("calendar")
	await process_frame
	check(find_meta(ui.center,"tournament_calendar",true)!=null and labels(ui.center).contains("Гильдейские турниры"),"actual tournament calendar panel")
	ui._go("seasons")
	ui.rankings_ui.season_panel="guild_war";ui._render_center()
	await process_frame
	check(find_meta(ui.center,"tournament_match_id",row["id"])!=null and labels(ui.center).contains("Начало окна"),"actual bracket fixture and known calendar window")
	check(click(find_meta(ui.center,"tournament_rsvp",true)),"real player accepts via UI")
	await process_frame
	check(B.consented(row,str(mine["id"]),"player",T._joined_ms(game.player)) and labels(ui.center).contains("Ваш ответ: участвую"),"actual committed consent visible")
	check(click(find_meta(ui.center,"tournament_rsvp",false)),"real player withdraws via UI")
	await process_frame
	check(not B.consented(row,str(mine["id"]),"player",T._joined_ms(game.player)) and labels(ui.center).contains("Ваш ответ: не участвую"),"withdrawal actually changes player consent")
	check(click(find_meta(ui.center,"tournament_rsvp",true)),"accept again")
	await process_frame
	check(B.consented(row,str(mine["id"]),"player",T._joined_ms(game.player)),"actual current membership consent restored")
	await capture("02-consent")
	if not step(int(row["open_ms"])):quit(1);return
	for gid in row["guild_ids"]:
		for a in Guild.members(game,gid):
			ready(a)
			if a["id"]!="player":T.rsvp_actor(game,row,"guild_war",gid,a,true)
	var gl:=Guild.get_guild(game,str(row["guild_ids"][0]));var gr:=Guild.get_guild(game,str(row["guild_ids"][1]))
	var left:=T._ready(game,row,gl,"guild_war");var right:=T._ready(game,row,gr,"guild_war")
	check(left.size()==5 and right.size()==5 and "player" in right,"exact real eligible defender participant")
	if left.is_empty() or right.is_empty():quit(1);return
	check(T._start(game,c,"guild_war",row,left,right),"actual tournament reserve")
	if row["status"]!="running":quit(1);return
	var id:String=row["job_id"]
	ui._render_center(true);await process_frame
	check(labels(ui.center).contains("Реальный бой идёт") and labels(ui.center).contains("Не определён"),"running actual match no early champion")
	if not step(Scheduler.now_ms(game)):quit(1);return
	var job:=Scheduler.job(game,id)
	if job.get("status")!="timed" or not step(int(job["end_ms"])):quit(1);return
	ui._render_center(true);await process_frame
	text=labels(ui.center)
	check(row["status"]=="settled" and board["champion"]==row["winner"] and text.contains("Канонический протокол: "+id) and text.contains("Победитель:"),"actual defender sees durable receipt and true result in tournament UI")
	check(not game.activity_busy("player") and ui.current_tab=="seasons","no false initiator battle navigation or stuck busy lock")
	await capture("03-completed")
	print("SEASON TOURNAMENT UI QA checks=",checks," failures=",failures)
	quit(failures)
