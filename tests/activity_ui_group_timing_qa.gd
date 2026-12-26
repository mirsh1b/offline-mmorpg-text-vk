extends SceneTree
# Real main.tscn and Game public methods, isolated user save. The staged QA
# flag enables canonical scheduling but does not enable the production gate.
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Timing=preload("res://scripts/ui_group_timing.gd")
const Arena=preload("res://scripts/team_arena.gd")
const Party=preload("res://scripts/parties.gd")
const Guild=preload("res://scripts/guilds.gd")
var game:Node
var ui:Control
var checks=0
var failures=0
var outcomes:Array=[]
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg)
func frames()->void:
	for i in 3:await process_frame
func marked(node:Node,key:String)->Node:
	if node.has_meta(key):return node
	for child in node.get_children():
		var found=marked(child,key)
		if found!=null:return found
	return null
func button(node:Node,title:String)->Button:
	if node is Button and node.text==title:return node
	for child in node.get_children():
		var found=button(child,title)
		if found!=null:return found
	return null
func press_title(title:String)->bool:
	var found=button(ui.center,title)
	check(found!=null and not found.disabled,"enabled actual UI control "+title)
	if found==null or found.disabled:return false
	found.pressed.emit();return true
func advance(ms:int)->void:
	check(game.activity_process_due_until(ms).get("ok",false),"actual canonical boundary "+str(ms))
func settle_active()->void:
	var job:Dictionary=game.activity_status().get("active",{})
	check(not job.is_empty(),"real pending job")
	if not job.is_empty():advance(int(job["due_ms"]))
func durable_count(id:String)->int:
	return outcomes.filter(func(o):return o.get("job_id")==id and o.get("durable",false)).size()
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false
	game.activity_worker_count=1
	game.save_path="user://group_timing_ui_%d.save"%OS.get_process_id()
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui)
	await frames()
	check(game.create_character("Таймер UI",0,"warrior","QA","f2p",5193781).get("ok",false),"real persistent world created")
	game.set_speed(0);game.save_enabled=true;check(game.save_game(),"initial isolated save")
	game.activity_completed.connect(func(outcome):outcomes.append(outcome.duplicate(true)))
	ui._go("party");await frames()
	check(press_title("Основать группу"),"create by actual rendered button")
	var created_job:Dictionary=game.activity_status().get("active",{})
	check(created_job.get("kind")=="party_create" and Party.party_of(game,game.player).is_empty(),"no membership or false success before due")
	ui._render_center();await frames()
	check(marked(ui.center,"group_timing_status")!=null,"real party pending label rendered")
	var blocked=button(ui.center,"Основать группу")
	check(blocked!=null and blocked.disabled,"duplicate create disabled")
	ui._go("calendar");await frames()
	var rows:Array=ui.calendar_ui._collect()
	check(rows.any(func(r):return r.get("id","")==str(created_job.get("job_id",""))+":active" and r.get("state")=="due"),"calendar records exact active job due")
	ui._go("party");settle_active();ui._render_center();await frames()
	var p:Dictionary=Party.party_of(game,game.player)
	check(not p.is_empty() and durable_count(str(created_job.get("job_id","")))==1,"one durable actual party creation")
	check(press_title("Применить"),"explicit separate goal transaction")
	var goal_job:Dictionary=game.activity_status().get("active",{})
	check(goal_job.get("kind")=="party_set_goal" and goal_job.get("job_id")!=created_job.get("job_id"),"goal independently timed")
	settle_active();ui._render_center();await frames()
	check(durable_count(str(goal_job.get("job_id","")))==1,"separate goal saved")
	advance(int(goal_job.get("due_ms",0)));check(durable_count(str(goal_job.get("job_id","")))==1,"same time cannot duplicate goal")
	# Group list state and durable failure remain truthful.
	ui._go("guilds");await frames()
	var guild_job:Dictionary=game.guild_create("Гильдия UI",true)
	check(guild_job.get("pending",false),"real guild creation pending")
	ui._render_center();await frames()
	check(marked(ui.center,"group_timing_status")!=null and Guild.guild_of(game,game.player).is_empty(),"guild reserve shown without invented membership")
	settle_active();ui._render_center();await frames()
	check(not Guild.guild_of(game,game.player).is_empty() and durable_count(str(guild_job.get("job_id","")))==1,"guild durable create")
	# Real team schedule, mutual consent and voluntary calendar RSVP. The
	# selected window is the actual persisted key, not a synthesized event.
	game.set_speed(0)
	ui._go("arena");ui.arena_ui.mode=2;ui.arena_ui.sections[2]="team";ui._render_center();await frames()
	var team_job:Dictionary=game.team_arena_create(2,"Календарь UI")
	check(team_job.get("pending",false),"real arena team creation pending")
	ui._render_center();await frames()
	check(marked(ui.center,"group_timing_status")!=null,"team pending label rendered")
	settle_active()
	var team:Dictionary=game.team_arena_state(2).get("team",{})
	check(not team.is_empty() and durable_count(str(team_job.get("job_id","")))==1,"one durable team creation")
	var candidate:Dictionary={}
	for row in game.team_arena_state(2).get("candidates",[]):
		if row.get("eligible",false):candidate=row;break
	check(not candidate.is_empty(),"real eligible candidate")
	if not candidate.is_empty():
		var recruit:Dictionary=game.team_arena_recruit(2,str(candidate["id"]))
		check(recruit.get("pending",false),"real team recruitment pending");settle_active()
		var enrolled:Dictionary=game.team_arena_state(2).get("team",{})
		check(enrolled.get("members",[]).size()==2,"real full roster")
		var proposal:Dictionary=game.team_arena_schedule(2,18,20)
		check(proposal.get("pending",false),"real proposal pending");settle_active()
		var npc:Dictionary=game.get_actor(str(candidate["id"]))
		var consent:Dictionary=Arena.schedule(game,npc,2,18,20)
		check(consent.get("pending",false),"independent NPC approval queued")
		if consent.get("pending",false):
			var other:Dictionary=game.activity_status(str(candidate["id"])).get("active",{})
			check(not other.is_empty(),"real NPC occupation")
			if game.has_method("activity_group_status"):
				var actual:Dictionary=game.activity_group_status("team:"+str(enrolled.get("id","")))
				check(game.activity_status().get("active",{}).is_empty() and actual.get("job_id")==other.get("job_id"),"real nonparticipant sees the safe exact group due, not personal occupation")
				ui.arena_ui.sections[2]="calendar";ui._render_center();await frames()
				var group_label:Label=marked(ui.center,"group_timing_status")
				check(group_label!=null and group_label.text.contains("00:01"),"NPC group reservation shows actual remaining second in player's team view")
				ui._go("calendar");ui.calendar_ui.horizon=1440;ui._render_center();await frames()
				check(ui.calendar_ui._collect().any(func(row):return row.get("id")==str(other.get("job_id",""))+":group"),"unified calendar includes actual nonparticipant group due")
			advance(int(other.get("due_ms",0)))
		var windows:Array=game.team_arena_state(2).get("attendance_windows",[])
		check(not windows.is_empty(),"mutually approved exact window")
		if not windows.is_empty():
			var first:Dictionary=windows[0]
			ui.arena_ui.sections[2]="calendar";ui._render_center();await frames()
			check(press_title("Участвовать"),"real team calendar RSVP button")
			var attend:Dictionary=game.activity_status().get("active",{})
			check(attend.get("kind")=="team_attendance","RSVP queued rather than shown as done")
			check(not game.team_arena_state(2).get("attendance_windows",[])[0].get("reserved",false),"no premature consent marker")
			settle_active();ui._render_center();await frames()
			var confirmed:Array=game.team_arena_state(2).get("attendance_windows",[])
			check(confirmed.any(func(row):return row.get("window_key")==first.get("window_key") and row.get("reserved",false)),"actual reserved exact window")
			check(durable_count(str(attend.get("job_id","")))==1,"one durable attendance")
			ui._go("calendar");ui.calendar_ui.horizon=1440;ui._render_center();await frames()
			check(ui.calendar_ui._collect().any(func(row):return row.get("window_key")==first.get("window_key") and row.get("reserved",false)),"unified calendar reads actual RSVP not synthetic slot")
	# Real manual duel via Game and exact timer. Existing common UI invokes
	# actual controls rather than generating a display-only fake result.
	ui._go("dungeon");game.set_speed(20)
	var ticket:Dictionary=game.player_dungeon(0,1,true)
	check(ticket.get("pending",false) and game.time_scale==1,"manual reserves and locks global x1")
	advance(Scheduler.now_ms(game));var m:Dictionary=game.activity_status().get("active",{})
	if m.get("status","")=="manual_turn":
		advance(int(m["due_ms"]));await frames()
		check(ui.current_tab=="manual","real manual_updated opens combat UI")
		ui.manual_ui.refresh_timing()
		var timer:Label=marked(ui.center,"manual_timing_label")
		check(timer!=null and timer.text.contains("01:00"),"actual sixty-second decision shown")
		var pause:Button=marked(ui.center,"manual_world_speed")
		check(pause!=null and not pause.disabled,"global speed control reachable while shell hidden")
		if pause!=null:pause.pressed.emit()
		check(game.time_scale==0 and game.manual_state().get("choice",{}).get("remaining_ms")==60000,"actual global pause leaves canonical deadline unchanged")
		ui.manual_ui.refresh_timing();check(timer!=null and timer.text.contains("пауза"),"paused label")
		if pause!=null:pause.pressed.emit()
		check(game.time_scale==1,"unpause x1")
		advance(Scheduler.now_ms(game)+10000);ui.manual_ui.refresh_timing()
		check(timer!=null and timer.text.contains("00:50"),"timer tracks exact world delta")
		var deadline:int=game.manual_state().get("choice",{}).get("deadline_ms",0)
		advance(deadline);ui.manual_ui.refresh_timing();await frames()
		if ui.current_tab=="manual":
			check(ui.manual_ui.auto_control.disabled and ui.manual_ui.forfeit_control.disabled,"no premature manual action after timeout")
		var active:Dictionary=game.activity_status().get("active",{})
		if not active.is_empty():advance(int(active["due_ms"]))
		await frames()
		check(ui.current_tab=="battle" and game.time_scale==20 and durable_count(str(ticket.get("job_id","")))==1,"actual timeout settlement once and previous world speed restored")
	else:check(false,"real manual choice must exist")
	game.save_enabled=false
	print("ACTIVITY UI GROUP TIMING QA checks=",checks," failures=",failures)
	quit(failures)
