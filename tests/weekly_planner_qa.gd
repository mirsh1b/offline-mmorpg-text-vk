extends SceneTree
# Actual canonical game actions + actual Godot Control input at three sizes.
# QA-only clock/readiness/work/plan fixtures; no invented production schedule.
const Team=preload("res://scripts/team_arena.gd")
const Guild=preload("res://scripts/guilds.gd")
const Party=preload("res://scripts/parties.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Bracket=preload("res://scripts/season_tournament.gd")
const T=preload("res://scripts/season_tournament_adapter.gd")
var game:Node
var ui
var checks:=0
var failures:=0
var clicks:=0
var capture_dir:String=""
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String,detail:Variant="")->bool:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg+" | "+str(detail))
	return ok
func frames(n:int=3)->void:
	for i in n:await process_frame
func step(at:int)->bool:
	var r:Dictionary=game.activity_process_due_until(at)
	return check(r.get("ok",false),"actual canonical event "+str(at),r.get("error",""))
func action(r:Dictionary,label:String)->bool:
	if not check(r.get("ok",false) and r.has("job_id"),label+" canonical pending",r):return false
	var j:=Scheduler.job(game,str(r["job_id"]))
	return check(j.get("status")=="timed",label+" canonical duration") and step(int(j["end_ms"]))
func fixture(a:Dictionary)->void:
	a["online"]=true;a["break_until"]=0.0;a["energy"]=100.0;a["energy_time"]=game.time_min;a["session_end"]=game.time_min+1000
	a["schedule"]={"windows":[{"start":1320.0,"duration":240.0}],"week_mask":127,"week_version":2,"active_days":7}
	game.activity_data["physiology"].erase(a["id"])
	Scheduler.transition_presence(game,str(a["id"]),true)
func digest()->String:
	return Worker.digest([game.player,game.npcs,game.team_arena_data,game.guilds,game.parties,game.activity_data,game.season_tournaments,game.time_min,game.rng.state])
func rows(kind:String)->Array:
	return game.weekly_planner()["rows"].filter(func(r):return r["kind"]==kind)
func row_by_id(id:String)->Dictionary:
	for r in game.weekly_planner()["rows"]:
		if r["id"]==id:return r
	return {}
func find_meta(node:Node,key:String,value:Variant)->Button:
	if node is Button and node.is_visible_in_tree() and node.has_meta(key) and node.get_meta(key)==value:return node
	for child in node.get_children():
		var found:=find_meta(child,key,value)
		if found!=null:return found
	return null
func find_control(node:Node,key:String,value:Variant)->Control:
	if node is Control and node.is_visible_in_tree() and node.has_meta(key) and node.get_meta(key)==value:return node
	for child in node.get_children():
		var found:=find_control(child,key,value)
		if found!=null:return found
	return null
func find_action(node:Node,method:String)->Button:
	if node is Button and node.is_visible_in_tree() and node.has_meta("weekly_action") and node.get_meta("weekly_action").get("method")==method:return node
	for child in node.get_children():
		var found:=find_action(child,method)
		if found!=null:return found
	return null
func text_of(node:Node)->String:
	var s:String=str(node.get("text"))+"\n" if node is Label or node is Button else ""
	for c in node.get_children():s+=text_of(c)
	return s
func control_identity(b:Button)->Dictionary:
	var out:Dictionary={}
	for k in ["calendar_period","weekly_day","weekly_action","weekly_action_row","weekly_action_revision","weekly_action_epoch"]:
		if b.has_meta(k):
			var item:Variant=b.get_meta(k)
			out[k]=item.duplicate(true) if item is Dictionary or item is Array else item
	return out
func collect_exact(node:Node,identity:Dictionary,out:Array)->void:
	if node is Button and node.is_visible_in_tree() and control_identity(node)==identity:out.append(node)
	for c in node.get_children():collect_exact(c,identity,out)
func click(b:Button,label:String,held_change:Callable=Callable())->bool:
	if not check(is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled,"actual enabled control "+label):return false
	var identity:=control_identity(b)
	if not check(not identity.is_empty(),"exact pre-input Control identity "+label):return false
	ui.center_scroll.ensure_control_visible(b);await frames(2)
	if not is_instance_valid(b):
		# A render may replace a Node before ANY input. Reacquire one exact
		# current visible row/action/revision, never retry an actual click or
		# substitute a changed action.
		var candidates:Array=[]
		collect_exact(ui.center,identity,candidates)
		if not check(candidates.size()==1,"one exact replacement before first pointer "+label):return false
		b=candidates[0]
		ui.center_scroll.ensure_control_visible(b);await frames(1)
	if not check(is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled and control_identity(b)==identity,"exact current Control still verified "+label):return false
	var rect:Rect2=b.get_global_rect()
	if not check(ui.center_scroll.get_global_rect().encloses(rect),"control visible inside viewport "+label,rect):return false
	var count:=[0]
	var held_ok:=true
	b.pressed.connect(func():count[0]+=1,CONNECT_ONE_SHOT)
	var at:Vector2=rect.get_center()
	var movement:=InputEventMouseMotion.new();movement.position=at;movement.global_position=at
	root.push_input(movement,true)
	for down in [true,false]:
		var ev:=InputEventMouseButton.new()
		ev.button_index=MOUSE_BUTTON_LEFT;ev.pressed=down;ev.position=at;ev.global_position=at
		root.push_input(ev,true);await process_frame
		if down and held_change.is_valid():
			var old_signature:String=ui.last_view_signature
			var old_instance:int=b.get_instance_id() if is_instance_valid(b) else -1
			check(ui.weekly_pointer_down and is_instance_valid(b),"real weekly left down observed before held change")
			held_ok=bool(held_change.call())
			check(ui._view_signature()!=old_signature,"actual canonical change while real click held")
			await create_timer(5.3).timeout
			check(is_instance_valid(b) and b.get_instance_id()==old_instance and control_identity(b)==identity and count[0]==0 and ui.weekly_pointer_down and ui.weekly_refresh_pending and ui.last_view_signature==old_signature,"real changed-state refresh deferred during held pointer >5s")
	await frames(2)
	if held_change.is_valid():check(not ui.weekly_pointer_down and not ui.weekly_refresh_pending and ui.last_view_signature==ui._view_signature(),"release resumes fresh current presentation after real GUI dispatch")
	if count[0]==1:clicks+=1
	return check(count[0]==1,"one actual GUI pointer input "+label,count[0]) and held_ok
func capture(name:String)->void:
	if capture_dir.is_empty() or DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	check(img!=null and not img.is_empty() and img.get_size()==root.size and img.save_png(capture_dir.path_join(name+".png"))==OK,"actual native screenshot exact physical extent "+name)
func tournament_pointer_freshness(match_row:Dictionary,projected:Dictionary,rival:Dictionary)->bool:
	# Continue the existing real bracket fixture, not a second world/fight.
	# Commit the exact registered bracket before any native interaction.
	var id:String=str(match_row["id"])
	game.save_enabled=true
	if not check(game.save_game(),"actual registered bracket durable before pointer test"):return false
	var path:String=game._save_absolute()
	var original:String=FileAccess.get_sha256(path)
	if not check(not original.is_empty(),"actual nonempty durable tournament save"):return false
	root.size=Vector2i(1920,1080)
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(4)
	ui._go("calendar");await frames()
	if not await click(find_meta(ui.center,"calendar_period",10080),"actual tournament weekly view"):return false
	var day:int=floori(float(projected["start"])/1440.0)-floori(float(game.weekly_planner()["now"])/1440.0)
	if not check(day>=0 and day<7,"actual current seven-day tournament date"):return false
	if not await click(find_meta(ui.center,"weekly_day",day),"actual tournament day"):return false
	var initial_signature:String=ui.calendar_ui.weekly_signature()
	var visible_facts:Array=ui.calendar_ui._weekly_tournament_signature(game)
	if not check(visible_facts.size()==1 and visible_facts[0][1]==id and visible_facts[0][2]=="waiting" and visible_facts[0][6]=="" and find_action(ui.center,"tournament_rsvp")!=null,"only exact current own waiting fixture/action in factual signature"):return false
	# Existing independent NPC policy records real rival answers. Their
	# individual choices/counts are not displayed in this personal view.
	var before_rival:Dictionary=match_row["rsvp"].get(rival["id"],{}).duplicate(true)
	var now_before:int=Scheduler.now_ms(game)
	var seq_before:int=int(game.activity_data.get("seq",0))
	T._npc_rsvp(game,match_row,rival,"guild_war")
	if not check(match_row["rsvp"].get(rival["id"],{})!=before_rival and game.save_game() and Scheduler.now_ms(game)==now_before and int(game.activity_data.get("seq",0))==seq_before,"actual independent rival answers saved without clock or scheduler sequence change"):return false
	if not check(ui.calendar_ui.weekly_signature()==initial_signature and ui.calendar_ui._weekly_tournament_signature(game)==visible_facts and row_by_id(id)==projected,"undisplayed rival answers cannot retarget or leak into personal weekly signature"):return false
	var rival_sha:String=FileAccess.get_sha256(path)
	var before_generation:int=game._save_generation
	var other_domains:String=Worker.digest([game.player,game.npcs,game.team_arena_data,game.guilds,game.parties,game.activity_data,game.season_state,game.time_min,game.rng.state])
	if not check(not rival_sha.is_empty() and rival_sha!=original and before_generation==game._save_committed_generation and not other_domains.is_empty(),"exact independent rival save and nonempty outside-tournament baseline"):return false
	var held_proof:Dictionary={}
	var held_change:=func()->bool:
		# Explicit QA-only simulated concurrent legal player action. It changes
		# the actual displayed RSVP with no Scheduler reservation, not the
		# hidden opposing guild answers. The held accept becomes stale.
		var r:Dictionary=game.tournament_rsvp("guild_war",id,true)
		var fresh:Dictionary=row_by_id(id)
		var disk_sha:String=FileAccess.get_sha256(path)
		var facts:Array=ui.calendar_ui._weekly_tournament_signature(game)
		if not check(r.get("ok",false) and fresh.get("reserved",false) and fresh.get("action",{}).get("args",[])==["guild_war",id,false] and facts.size()==1 and facts[0][6]=="yes" and Scheduler.now_ms(game)==now_before and int(game.activity_data.get("seq",0))==seq_before and not disk_sha.is_empty() and disk_sha!=rival_sha and game._save_generation==before_generation+1 and game._save_generation==game._save_committed_generation,"actual saved own RSVP changes displayed action at identical clock/Scheduler sequence"):return false
		held_proof["digest"]=digest();held_proof["disk"]=disk_sha
		held_proof["generations"]=[game._save_generation,game._save_committed_generation]
		return check(not str(held_proof["digest"]).is_empty(),"nonempty exact post-authorized-mutation state")
	if not await click(find_action(ui.center,"tournament_rsvp"),"held old tournament accept after actual own RSVP changed",held_change):return false
	if not check(not held_proof.is_empty() and digest()==held_proof.get("digest","") and FileAccess.get_sha256(path)==held_proof.get("disk","") and [game._save_generation,game._save_committed_generation]==held_proof.get("generations",[]) and row_by_id(id).get("reserved",false) and match_row["status"]=="waiting" and match_row["winner"]=="" and match_row["job_id"]=="","one real release cannot dispatch stale accept or resave, reserve, debit or invent winner"):return false
	var withdraw:=find_action(ui.center,"tournament_rsvp")
	if not check(is_instance_valid(withdraw) and withdraw.get_meta("weekly_action").get("args",[])==["guild_war",id,false],"fresh exact legal withdrawal Control after stale rejection"):return false
	if not await click(withdraw,"actual fresh tournament withdrawal after held stale click"):return false
	var after:Dictionary=row_by_id(id)
	if not check(not after.get("reserved",true) and after.get("declined",false) and after.get("action",{}).get("args",[])==["guild_war",id,true] and Scheduler.now_ms(game)==now_before and int(game.activity_data.get("seq",0))==seq_before and game._save_generation==int(held_proof["generations"][0])+1 and game._save_generation==game._save_committed_generation and FileAccess.get_sha256(path)!=held_proof["disk"] and match_row["status"]=="waiting" and match_row["winner"]=="" and match_row["job_id"]=="","exactly one fresh legal durable withdrawal, no combat, extra receipt or booking"):return false
	if not check(Worker.digest([game.player,game.npcs,game.team_arena_data,game.guilds,game.parties,game.activity_data,game.season_state,game.time_min,game.rng.state])==other_domains,"actual tournament responses and stale pointer preserve every non-tournament canonical domain"):return false
	await capture("weekly-tournament-freshness-1920")
	ui.queue_free();await frames()
	return true

func _run()->void:
	Engine.max_fps=120
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false;game.activity_worker_count=1
	game.save_path="user://weekly_planner_qa_%d.save"%OS.get_process_id()
	if not check(game.create_character("Недельный план QA",0,"warrior","QA","f2p",549813).get("ok",false),"fresh real 1000 NPC world"):quit(1);return
	game.set_speed(0);fixture(game.player)
	for i in 12:fixture(game.npcs[i])
	check(not game.weekly_planner()["work_known"] and rows("work").is_empty(),"unknown player work does not generate shifts")
	if not action(game.team_arena_create(5,"QA Команда"),"actual team creation"):quit(1);return
	for i in 4:
		if not action(game.team_arena_recruit(5,str(game.npcs[i]["id"])),"actual team recruit"):quit(1);return
	var team_id:String=game.team_arena_data["membership"]["5"]["player"]
	var team:Dictionary=game.team_arena_data["teams"]["5"][team_id]
	check(team["members"].size()==5,"actual full team roster")
	if not action(game.team_arena_schedule(5,22,2),"captain proposes overnight window"):quit(1);return
	check(not team["schedule"]["approved"] and rows("team_arena_5v5").is_empty(),"partial approval never appears in weekly planner")
	for id in team["members"]:
		if id!="player" and not action(Team.schedule(game,game.get_actor(id),5,22,2),"independent actual NPC agreement"):quit(1);return
	check(team["schedule"]["approved"] and team["schedule"]["approved_by"].size()==5,"actual full independent approval")
	var snapshot:=digest()
	var all:Dictionary=game.weekly_planner()
	check(digest()==snapshot and all["days"].size()==7,"read-only seven calendar days exact Game state")
	var recurring:Array=rows("team_arena_5v5")
	check(recurring.size()>=6,"actual seven-day recurring spans")
	var key_by_span:Dictionary={}
	for r in Team.attendance_windows(game,"player",1440.0):
		key_by_span["%d:%d"%[int(r["start_slot"]),int(r["end_slot"])]]=r["window_key"]
	var first:Dictionary={};var future:=0;var crossing:=0
	for r in recurring:
		var token:String="%d:%d"%[roundi(float(r["start"])/30.0),roundi(float(r["end"])/30.0)]
		if float(r["start"])<=float(all["now"])+1440.0:
			check(key_by_span.get(token,"")==r["action"].get("args",[""])[0],"exact concrete 24h action key from real TeamArena API")
			if first.is_empty():first=r
		else:
			future+=1;check(r["action"].is_empty() and r["state"]=="recurring","future recurring span strictly no action")
		if floori(float(r["start"])/1440.0)!=floori(float(r["end"]-1)/1440.0):crossing+=1
	check(future>=5 and crossing>=5 and not first.is_empty(),"overnight continuity, future read-only")
	if first.is_empty():quit(1);return
	# Explicit test-only stored work schedule; legacy inferred profile is not factual.
	var profile:Dictionary={"version":1,"free_time":0.5,"flexibility":0.5,"work_kind":"night","work_start_min":1380,"work_duration_min":120,"work_week_mask":127,"sleep_minutes":420}
	game.player["time_profile"]=profile.duplicate();game.player["time_profile"]["legacy_schedule"]=true
	check(not game.weekly_planner()["work_known"] and rows("work").is_empty(),"legacy inferred profile cannot manufacture work")
	game.player["time_profile"]=profile.duplicate()
	check(game.weekly_planner()["work_known"] and not rows("work").is_empty(),"actual stored work projected")
	check(row_by_id(first["id"])["conflicts"].has("Пересечение с сохранённой рабочей сменой."),"actual stored work overlap across midnight")
	var original_end:float=float(game.season_state["end"])
	game.season_state["end"]=float(first["start"])-float(game.clock_origin_min)+60.0
	var boundary:=row_by_id("season_end")
	check(not boundary.is_empty() and not boundary["personal"] and boundary["conflicts"].is_empty(),"QA boundary instant inside stored work is not a personal conflict")
	game.season_state["end"]=original_end
	# Fixture makes an actual guild roster and a real existing plan row; no
	# automatic event or result generated by reading planner.
	var g:Dictionary=game.guilds[0]
	g["open"]=true;g["recruit_target"]=5
	if not action(game.guild_apply(str(g["id"])),"actual player joins guild"):quit(1);return
	var chief:Dictionary=game.get_actor(str(g["leader_id"]));fixture(chief)
	for a in game.npcs:
		if g["members"].size()>=5:break
		if str(a.get("guild_id","")).is_empty():fixture(a);Guild._join(game,a,g)
	for a in Guild.members(game,str(g["id"])):a["level"]=2;fixture(a)
	var npcs:Array=Guild.members(game,str(g["id"])).filter(func(a):return a["id"]!="player")
	var plan:Dictionary=Guild._plan_row(game,g,chief,"raid",float(first["start"])-float(game.clock_origin_min)+15.0,npcs,3,5,2,20,0)
	g["activity_plan"]=plan
	var gr:=row_by_id(str(plan["id"]))
	check(gr.get("state")=="guild_plan" and gr["action"].get("args",[])[0]==plan["id"] and is_equal_approx(float(gr["end"]),float(game.clock_origin_min)+float(plan["expires"])),"real stored guild raid window exact time and legal RSVP")
	if not action(Guild.set_rank(game,chief,"player","officer"),"actual officer assignment"):quit(1);return
	if not action(game.party_create("QA Группа",true,3),"actual party created"):quit(1);return
	var party:Dictionary=Party.party_of(game,game.player)
	check(not game.weekly_planner()["party"].is_empty() and not game.weekly_planner()["party"]["scheduled"],"party actual goal, no promised trip time")
	# Actual GUI navigation & measured physical root at 1280/1920/2560.
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames()
	ui._go("calendar");await frames()
	snapshot=digest()
	for size in [Vector2i(1280,720),Vector2i(1920,1080),Vector2i(2560,1440)]:
		root.size=size;await frames(4)
		check(root.size==size,"actual physical window resolution",root.size)
		if not await click(find_meta(ui.center,"calendar_period",10080),"7-day calendar "+str(size)):quit(1);return
		var prev:=Rect2()
		for i in 7:
			var b:=find_meta(ui.center,"weekly_day",i)
			if not check(is_instance_valid(b),"actual weekday selector "+str(i)):continue
			var rect:Rect2=b.get_global_rect()
			check(ui.center_scroll.get_global_rect().encloses(rect),"weekday inside actual viewport",rect)
			check(prev.size==Vector2.ZERO or rect.position.x>=prev.end.x-0.1,"weekday controls do not overlap")
			prev=rect
		if not await click(find_meta(ui.center,"weekly_day",6),"future day "+str(size)):quit(1);return
		check(find_action(ui.center,"team_arena_set_attendance")==null,"future day no concrete RSVP button")
		if not await click(find_meta(ui.center,"weekly_day",0),"today "+str(size)):quit(1);return
		var actual_action:=find_action(ui.center,"team_arena_set_attendance")
		check(actual_action!=null,"today actual exact RSVP control")
		var clip:Rect2=ui.center_scroll.get_global_rect()
		var heading:=find_control(ui.center,"weekly_day_heading",true)
		var last_day:=find_meta(ui.center,"weekly_day",6)
		check(is_instance_valid(heading) and is_instance_valid(last_day),"actual compact day heading")
		if is_instance_valid(heading) and is_instance_valid(last_day):
			var hr:Rect2=heading.get_global_rect()
			var nr:Rect2=last_day.get_global_rect()
			check(hr.size.y<=44.0 and hr.position.y>=nr.end.y-0.1 and hr.position.y-nr.end.y<=18.0 and clip.encloses(hr),"day heading directly follows tabs without vertical blank",hr)
			var today:Dictionary=game.weekly_planner()["days"][0]
			for i in today["ids"].size():
				var actual:=find_control(ui.center,"weekly_row",today["ids"][i])
				check(is_instance_valid(actual),"actual agenda row "+str(i))
				if is_instance_valid(actual):
					var rr:Rect2=actual.get_global_rect()
					check(rr.size.y>=30.0 and rr.size.y<=160.0 and clip.encloses(rr),"actual compact agenda row fully visible without scroll",rr)
					if i==0:check(rr.position.y>=hr.end.y-0.1 and rr.position.y-hr.end.y<=18.0,"first agenda row directly beneath header",rr)
			check(is_instance_valid(actual_action) and clip.encloses(actual_action.get_global_rect()),"real RSVP control visible in first-screen list")
		check(digest()==snapshot,"navigation and read model never change actual Game state")
		if size==Vector2i(1280,720):
			var stable:=find_meta(ui.center,"weekly_day",0)
			var signature:String=ui.calendar_ui.weekly_signature()
			# Real elapsed wall time while Game is paused: no fabricated clock
			# advancement and no periodic Control churn under a user pointer.
			await create_timer(5.3).timeout
			check(is_instance_valid(stable) and find_meta(ui.center,"weekly_day",0)==stable and ui.calendar_ui.weekly_signature()==signature and digest()==snapshot,"paused unchanged planner retains exact Control across >5s real time")
		print("WEEKLY_GEOMETRY window=",root.size," logical=",ui.size," clip=",ui.center_scroll.get_global_rect())
		await capture("weekly-"+str(size.x))
	# UI exact action with intentionally failed durable reservation.
	game.save_enabled=true;var good_path:String=game.save_path
	game.save_path="user://missing_weekly_%d/fail.save"%OS.get_process_id()
	snapshot=digest()
	if not await click(find_action(ui.center,"team_arena_set_attendance"),"fault RSVP"):quit(1);return
	check(digest()==snapshot and not row_by_id(first["id"])["reserved"],"actual durable failure no optimistic booking")
	game.save_path=good_path
	# Actual NPC independently marks the same legal window while the real
	# player pointer is down. Its canonical settlement changes the factual
	# signature, but not the player's still-valid exact action identity.
	var teammate:Dictionary=game.get_actor(str(team["members"].filter(func(id):return id!="player")[0]))
	fixture(teammate)
	var held_key:String=str(first["action"]["args"][0])
	var during_hold:=func()->bool:
		if not action(Team.set_attendance(game,teammate,held_key,true),"independent NPC RSVP while actual pointer held"):return false
		return check(team["rsvp"].get(teammate["id"],{}).get("window_key")==held_key,"actual NPC RSVP committed before release")
	if not await click(find_action(ui.center,"team_arena_set_attendance"),"accept exact arena window after held change",during_hold):quit(1);return
	var active:Dictionary=game.activity_status("player")["active"]
	check(active.get("kind")=="team_attendance" and not row_by_id(first["id"])["reserved"],"accepted request not yet committed")
	if active.is_empty() or not step(int(active["due_ms"])):quit(1);return
	ui._render_center(true);await frames()
	check(row_by_id(first["id"])["reserved"] and team["rsvp"].get("player",{}).get("window_key")==key_by_span["%d:%d"%[roundi(float(first["start"])/30.0),roundi(float(first["end"])/30.0)]],"canonical actual RSVP after due")
	# A second independently approved real team with the same window cannot
	# offer a positive RSVP while the first actual consent overlaps.
	game.save_enabled=false
	fixture(game.npcs[4])
	if not action(game.team_arena_create(2,"QA вторая команда"),"actual second team"):quit(1);return
	if not action(game.team_arena_recruit(2,str(game.npcs[4]["id"])),"actual second roster"):quit(1);return
	if not action(game.team_arena_schedule(2,22,2),"second proposed window"):quit(1);return
	if not action(Team.schedule(game,game.npcs[4],2,22,2),"second independently approved"):quit(1);return
	var overlap:Dictionary={}
	for r in rows("team_arena_2v2"):
		if is_equal_approx(float(r["start"]),float(first["start"])):overlap=r;break
	check(not overlap.is_empty() and overlap["action"].is_empty() and overlap["conflicts"].has("Уже записано пересекающееся окно другой команды."),"only proven impossible competing positive RSVP suppressed")
	check(row_by_id(first["id"])["action"].get("args",[])[1]==false,"withdrawal remains legal")
	game.save_enabled=true;ui._render_center(true);await frames()
	if not await click(find_action(ui.center,"team_arena_set_attendance"),"withdraw exact arena window"):quit(1);return
	active=game.activity_status("player")["active"]
	check(row_by_id(first["id"])["reserved"],"withdrawal also pending until real second")
	if active.is_empty() or not step(int(active["due_ms"])):quit(1);return
	ui._render_center(true);await frames()
	check(not row_by_id(first["id"])["reserved"],"actual attendance withdrawal completed")
	if not await click(find_action(ui.center,"guild_set_attendance"),"actual guild window RSVP"):quit(1);return
	active=game.activity_status("player")["active"]
	check(active.get("kind")=="guild_attendance" and not row_by_id(plan["id"])["reserved"],"guild RSVP pending not committed")
	if active.is_empty() or not step(int(active["due_ms"])):quit(1);return
	check(row_by_id(plan["id"])["reserved"],"guild existing RSVP after canonical due")
	var blocked_arena:=row_by_id(first["id"])
	check(blocked_arena["action"].is_empty() and blocked_arena["conflicts"].has("Уже отмечено пересекающееся событие гильдии."),"known existing Guild overlap suppresses impossible arena accept")
	# Real pending sleep only, work shift already stored. Planner must not
	# reserve another action or create future sleep pattern.
	var sleep:Dictionary=game.sleep_player(360,false)
	if not check(sleep.get("ok",false),"actual sleep reserved"):quit(1);return
	var job:=Scheduler.job(game,str(sleep["job_id"]))
	var sleep_row:=row_by_id(str(sleep["job_id"]))
	check(sleep_row.get("blocks_active",false) and is_equal_approx(float(sleep_row["end"]),float(game.clock_origin_min)+float(job["end_ms"])/60000.0),"actual sleep end, no guessed time")
	check(not game.weekly_planner()["action_available"] and row_by_id(first["id"])["action"].is_empty(),"sleeping player cannot reserve from plan")
	check(row_by_id(first["id"])["conflicts"].any(func(x):return str(x).contains("фактически начатым")),"actual sleep conflict on existing window")
	game.season_state["end"]=float(game.time_min)+60.0
	boundary=row_by_id("season_end")
	check(not boundary.is_empty() and boundary["conflicts"].is_empty(),"QA season instant inside actual sleep still not personal conflict")
	game.season_state["end"]=original_end
	if not step(int(job["end_ms"])):quit(1);return
	check(rows("sleep").is_empty(),"completed sleep not projected as recurring habit")
	# Actual member leave invalidates fully approved schedule. A stale
	# UI press from before revision must not create even a pending action.
	game.save_enabled=false
	var departed:Dictionary=game.get_actor(str(team["members"][-1]))
	fixture(departed)
	if not action(Team.leave(game,departed,5),"actual roster revision"):quit(1);return
	check(int(team["revision"])>int(first["revision"]) and rows("team_arena_5v5").is_empty(),"real roster revision removes old approved recurrence")
	snapshot=digest()
	check(not ui.calendar_ui.weekly_ui._submit(first["id"],first["action"],int(first["revision"]),-1) and digest()==snapshot and not game.activity_busy("player"),"stale previous roster click rejected with no timer or booking")
	# Backend-only actual pending actions after the Control audit. Free the
	# UI so a completed human fight does not start a concurrent replay.
	ui.queue_free();await frames()
	# Real raid pending, compute boundary and actual due (not forecast).
	game.save_enabled=false
	for a in Guild.members(game,str(g["id"])):fixture(a);a["level"]=2
	var participants:Array=["player",str(npcs[0]["id"]),str(npcs[1]["id"])]
	var raid:Dictionary=game.guild_raid(0,participants,false)
	if check(raid.get("ok",false),"actual RAID reservation"):
		var rid:String=raid["job_id"]
		check(game.weekly_planner()["unscheduled"].any(func(r):return r["id"]==rid and r["state"]=="calculating" and float(r["end"])<0.0),"pending raid calculation no fake end")
		if step(Scheduler.now_ms(game)):
			var raid_job:=Scheduler.job(game,rid)
			check(row_by_id(rid).get("state")=="active" and is_equal_approx(float(row_by_id(rid)["end"]),float(game.clock_origin_min)+float(raid_job["end_ms"])/60000.0),"actual raid due only after canonical compute")
			step(int(raid_job["end_ms"]))
		check(row_by_id(rid).is_empty(),"completed raid no false future appointment")
	# Real party membership and pending canonical dungeon; no projected
	# future appointment and no duplicate row through player/group lane.
	for i in [10,11]:
		fixture(game.npcs[i])
		if not action(game.party_invite(str(game.npcs[i]["id"])),"actual party invitation"):quit(1);return
		if not action(Party.respond_invite(game,game.npcs[i],str(party["id"]),true),"actual party consent"):quit(1);return
	var party_members:Array=Party.party_of(game,game.player)["members"].duplicate()
	fixture(game.player)
	for id in party_members:
		if id!="player":fixture(game.get_actor(id))
	var trip:Dictionary=game.party_dungeon(0,1,false,"normal",party_members)
	if check(trip.get("ok",false),"actual party dungeon reservation"):
		var pid:String=trip["job_id"]
		check(game.weekly_planner()["unscheduled"].filter(func(r):return r["id"]==pid and float(r["end"])<0.0).size()==1,"single actual party pending row, no guessed end")
		if step(Scheduler.now_ms(game)):
			var trip_job:=Scheduler.job(game,pid)
			check(row_by_id(pid).get("state")=="active" and is_equal_approx(float(row_by_id(pid)["end"]),float(game.clock_origin_min)+float(trip_job["end_ms"])/60000.0),"actual party due only after compute")
			step(int(trip_job["end_ms"]))
		check(row_by_id(pid).is_empty(),"completed party encounter not an invented future event")
	# A real 5x5 bracket, no auto booking from weekly view.
	for a in Guild.members(game,str(g["id"])):fixture(a)
	check(game.tournament_register("guild_war").get("ok",false),"actual tournament manager registration")
	var rival:Dictionary={}
	for q in game.guilds:
		if q["id"]!=g["id"]:rival=q;break
	rival["recruit_target"]=5
	for a in game.npcs:
		if rival["members"].size()>=5:break
		if str(a.get("guild_id","")).is_empty():fixture(a);Guild._join(game,a,rival)
	for a in Guild.members(game,str(rival["id"])):fixture(a)
	var cycle:=T._cycle(game)
	check(T._register(game,cycle,game.get_actor(str(rival["leader_id"])),"guild_war"),"actual rival tournament registration")
	if step(Bracket.registration_end(cycle)):
		Bracket.advance(cycle,Scheduler.now_ms(game))
		var brd:Dictionary=cycle["modes"]["guild_war"]
		check(not brd["rounds"].is_empty(),"actual bracket after registration close")
		if not brd["rounds"].is_empty():
			var match_row:Dictionary=brd["rounds"][0][0]
			var projected:=row_by_id(match_row["id"])
			check(projected.get("state")=="tournament_window" and is_equal_approx(float(projected["start"]),float(game.clock_origin_min)+float(match_row["open_ms"])/60000.0) and not projected["reserved"] and projected["action"].get("method")=="tournament_rsvp","actual existing tournament fixture within next24h, not guaranteed match")
			snapshot=digest();game.weekly_planner();check(digest()==snapshot and match_row["winner"]=="","planner does not invent winner or reserve fixture")
			if not await tournament_pointer_freshness(match_row,projected,rival):quit(1);return
	print("WEEKLY PLANNER QA checks=",checks," failures=",failures," pointer_clicks=",clicks)
	quit(failures)
