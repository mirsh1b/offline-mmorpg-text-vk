extends SceneTree
# One actual Main UI journey in fresh isolated QA data. Controlled NPC work
# and leisure fixture is explicit; membership, consent, sleep are real jobs.
const Arena=preload("res://scripts/team_arena.gd")
const S=preload("res://scripts/activity_scheduler.gd")
const World=preload("res://scripts/world.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Calendar=preload("res://scripts/ui_calendar.gd")
var game:Node
var ui:Control
var checks:int=0
var failures:int=0
var clicks:int=0
func _initialize()->void:_run.call_deferred()
func ck(ok:bool,label:String,detail:Variant="")->bool:
	checks+=1
	if not ok:failures+=1
	print("CHECK ", "PASS" if ok else "FAIL"," ",label," | ",detail)
	return ok
func stop()->void:
	if game!=null:game.save_enabled=false
	print("BETA9_SLEEP_CALENDAR_C06 ",checks-failures,"/",checks," failures=",failures," pointer_clicks=",clicks)
	quit(0 if failures==0 else 1)
func frames(count:int=3)->void:
	for i in count:await process_frame
func marked(node:Node,key:String,wanted:Variant=null)->Node:
	if node.has_meta(key) and (wanted==null or node.get_meta(key)==wanted):return node
	for c in node.get_children():
		var found=marked(c,key,wanted)
		if found!=null:return found
	return null
func button(node:Node,title:String)->Button:
	if node is Button and node.text==title and node.is_visible_in_tree():return node
	for c in node.get_children():
		var found=button(c,title)
		if found!=null:return found
	return null
func press(b:Button,label:String)->bool:
	if not ck(is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled,"actionable "+label):return false
	if ui.center.is_ancestor_of(b):
		ui.center_scroll.ensure_control_visible(b);await frames(2)
	if not ck(is_instance_valid(b),"live "+label):return false
	var observed=[0];b.pressed.connect(func():observed[0]+=1,CONNECT_ONE_SHOT)
	var pos:Vector2=b.get_global_rect().get_center()
	var motion=InputEventMouseMotion.new();motion.position=pos;motion.global_position=pos;root.push_input(motion,true)
	await frames(1)
	for down in [true,false]:
		var event=InputEventMouseButton.new()
		event.button_index=MOUSE_BUTTON_LEFT;event.pressed=down;event.position=pos;event.global_position=pos;root.push_input(event,true)
		await frames(1)
	await frames(2)
	if observed[0]==1:clicks+=1
	print("POINTER ",label," pos=",pos," dispatched=",observed[0])
	return ck(observed[0]==1,"one actual GUI dispatch "+label)
func finish(ticket:Dictionary,kind:String)->bool:
	if not ck(ticket.get("ok",false) and ticket.get("pending",false) and ticket.has("job_id"),"genuine queued "+kind,ticket.get("error","")):return false
	var jid:String=str(ticket["job_id"])
	for i in 12:
		if S.job(game,jid).is_empty():break
		if not game.activity_process_due_until(S.next_due_ms(game)).get("ok",false):return ck(false,"canonical settlement "+kind)
	return ck(S.job(game,jid).is_empty() and game.activity_data.get("receipts",[]).filter(func(r):return r.get("id")==jid and r.get("kind")==kind).size()==1,"one actual receipt "+kind,jid)
func text_at(n:Node,key:String,value:Variant=null)->String:
	var node=marked(n,key,value)
	return node.text if node is Label else ""
func no_mutation_digest()->String:
	return Worker.digest([game.time_min,game.rng.state,game.player,game.npcs,game.team_arena_data,game.guilds,game.activity_data])
func fixture_profile(npc:Dictionary,work:bool)->void:
	npc["time_profile"]={"version":1,"free_time":1.0,"flexibility":1.0,"work_kind":"day" if work else "none","work_start_min":480 if work else 0,"work_duration_min":480 if work else 0,"work_week_mask":127 if work else 0,"sleep_minutes":420}
	npc["schedule"]["windows"]=[{"start":120.0,"duration":90.0}] if work else [{"start":90.0,"duration":30.0}]
	npc["schedule"]["week_mask"]=127;npc["schedule"]["active_days"]=7
func _run()->void:
	var isolated:String=OS.get_environment("RUBEZH_SOLO_QA_XDG").simplify_path()
	if not ck(isolated.is_absolute_path() and OS.get_environment("XDG_DATA_HOME").simplify_path()==isolated and ProjectSettings.globalize_path("user://").simplify_path().begins_with(isolated.trim_suffix("/")+"/"),"isolated test data"):stop();return
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false;game.activity_worker_count=1
	game.save_path="user://beta9_sleep_calendar_c06.save"
	if not ck(game.player.is_empty() and not FileAccess.file_exists(game.save_path),"fresh real autoload and isolated empty save"):stop();return
	root.size=Vector2i(1920,1080)
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames()
	if not ck(game.create_character("QA СОН",0,"warrior","QA Время","f2p",5193781).get("ok",false) and game.npcs.size()==1000,"actual 1000 NPC seeded world"):stop();return
	game.set_speed(0);game.save_enabled=true;await frames()
	if not ck(game.save_game(),"initial isolated save"):stop();return
	if not finish(game.team_arena_create(2,"QA Ночная"),"team_create"):stop();return
	var candidate:Dictionary={}
	for row in game.team_arena_state(2).get("candidates",[]):
		if row.get("eligible",false):candidate=row;break
	if not ck(not candidate.is_empty(),"actual eligible NPC teammate"):stop();return
	var npc:Dictionary=game.get_actor(str(candidate["id"]))
	fixture_profile(npc,false)
	if not finish(game.team_arena_recruit(2,str(npc["id"])),"team_recruit"):stop();return
	if not finish(game.team_arena_schedule(2,1,2),"team_schedule"):stop();return
	if not finish(Arena.schedule(game,npc,2,1,2),"team_schedule"):stop();return
	var rows:Array=Arena.attendance_windows(game,"player",480.0)
	var window:Dictionary={}
	for row in rows:
		if float(row["calendar_min"])-game.calendar_minutes()>420.0 and float(row["calendar_min"])-game.calendar_minutes()<480.0:window=row;break
	if not ck(not window.is_empty(),"real mutually approved window 7–8 hours away",rows):stop();return
	if not finish(game.team_arena_set_attendance(str(window["window_key"]),true),"team_attendance"):stop();return
	var exact:Array=Calendar.committed_windows(game,game.player,game.calendar_minutes()+480.0)
	if not ck(exact.size()==1 and exact[0]["id"]==window["window_key"] and float(exact[0]["start"])==float(window["start_slot"])*30.0 and float(exact[0]["end"])==float(window["end_slot"])*30.0,"exact genuine RSVP half-open interval",exact):stop();return
	ck(Calendar.sleep_overlaps(exact,game.calendar_minutes(),float(exact[0]["start"])).is_empty(),"ends precisely at RSVP start: not an overlap")
	var before=no_mutation_digest()
	ui._go("city");await frames()
	if not await press(ui.header_labels.get("rest_button"),"real rest menu"):stop();return
	var modal:Control=ui.modal
	if not ck(is_instance_valid(modal) and modal.has_meta("activity_rest_menu"),"rendered actual sleep menu"):stop();return
	for duration in [360,420,480]:
		ck(text_at(modal,"sleep_wake_preview",duration).contains(ui._time_string(game.calendar_minutes()+float(duration))),"exact projected wake %d"%duration,text_at(modal,"sleep_wake_preview",duration))
		var warning=text_at(modal,"sleep_overlap_preview",duration)
		ck(warning.contains("Пересечение:")==(duration==480),"real duration-sensitive warning %d"%duration,warning)
	ck(no_mutation_digest()==before,"preview did not change world RNG actors receipts or clock")
	if not await press(marked(modal,"activity_sleep_minutes",480),"8h actual sleep"):stop();return
	var job:Dictionary=game.activity_status().get("active",{})
	if not ck(job.get("kind")=="sleep" and int(job["due_ms"])-int(job["start_ms"])==480*60000,"actual 8h canonical sleep accepted despite warning",job):stop();return
	var sleep_id:String=str(job["job_id"])
	if not await press(button(ui.center,"Календарь"),"city calendar"):stop();return
	if not ck(ui.current_tab=="calendar" and ui.calendar_ui.horizon==360,"actual six-hour calendar"):stop();return
	var calendar:Array=ui.calendar_ui._collect()
	var sleep_row:Dictionary={}
	for row in calendar:
		if row.get("id")==sleep_id+":active":sleep_row=row;break
	ck(not sleep_row.is_empty() and sleep_row.get("title")=="Пробуждение" and float(sleep_row["calendar_min"])==float(game.clock_origin_min)+float(job["due_ms"])/60000.0 and sleep_row["sleep_conflicts"].size()==1 and sleep_row["sleep_conflicts"][0]["id"]==window["window_key"],"real wake row beyond 6h and exact marked conflict",sleep_row)
	if not await press(button(ui.center,"Герой"),"calendar hero filter"):stop();return
	ck(marked(ui.center,"calendar_event",sleep_id+":active")!=null,"real wake row rendered beyond 6h")
	ui.calendar_ui.horizon=1440;ui.calendar_ui.filter="all";ui._render_center();await frames()
	ck(ui.calendar_ui._collect().any(func(row):return row.get("id")==window["window_key"] and row.get("sleep_conflict",false)),"24h calendar event itself truthfully warns about actual sleep")
	var sleeper:Dictionary={}
	for a in game.npcs:
		if a["id"]!=npc["id"] and not bool(a.get("online",false)) and not game.activity_busy(str(a["id"])):sleeper=a;break
	if not ck(not sleeper.is_empty(),"actual offline NPC available"):stop();return
	fixture_profile(sleeper,true);sleeper["break_until"]=0.0;sleeper["next_action"]=game.time_min+480.0
	S.transition_presence(game,str(sleeper["id"]),false)
	if not ck(World._try_sleep(game,sleeper,float(game.time_min)+480.0),"actual NPC sleep in stored free interval"):stop();return
	var npc_job:Dictionary=game.activity_status(str(sleeper["id"])).get("active",{})
	ui._profile(str(sleeper["id"]));await frames()
	if not await press(button(ui.center,"Личность и активность"),"NPC identity actual subtab"):stop();return
	var due_text=text_at(ui.center,"npc_job_lane","active")
	ck(due_text=="Спит до "+ui._time_string(float(game.clock_origin_min)+float(npc_job["due_ms"])/60000.0) and marked(ui.center,"npc_next_check")==null,"NPC actual sleep due rather than predicted login",due_text)
	ck(text_at(ui.center,"npc_work_schedule").contains("08:00–16:00") and text_at(ui.center,"npc_play_schedule").contains("02:00–03:30"),"validated stored work and play windows rendered",text_at(ui.center,"npc_work_schedule")+" | "+text_at(ui.center,"npc_play_schedule"))
	var legacy:Dictionary={}
	for a in game.npcs:
		if a["id"]!=npc["id"] and a["id"]!=sleeper["id"] and not bool(a.get("online",false)) and not game.activity_busy(str(a["id"])):legacy=a;break
	if not ck(not legacy.is_empty(),"actual legacy profile fixture target"):stop();return
	legacy.erase("time_profile");legacy["next_action"]=game.time_min+45.0;legacy["break_until"]=0.0
	ui._profile(str(legacy["id"]));await frames()
	if ui.profile_section!="identity":
		if not await press(button(ui.center,"Личность и активность"),"legacy identity actual subtab"):stop();return
	ck(marked(ui.center,"npc_work_schedule")==null and text_at(ui.center,"npc_next_check").contains("не обещание входа"),"legacy no fabricated work; next check not promised login",text_at(ui.center,"npc_next_check"))
	ck(game.save_game(),"save real pending sleep and explicit fixture")
	var saved:Dictionary=game._read_save_data(game._save_absolute())
	ck(saved.get("activity_data",{}).get("jobs",{}).has(sleep_id),"durable actual pending sleep kept")
	ck(game.load_game(false) and game.activity_status().get("active",{}).get("job_id")==sleep_id,"exact real sleep survives reload without fake receipt")
	stop()
