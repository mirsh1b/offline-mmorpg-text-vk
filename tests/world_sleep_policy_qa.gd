extends SceneTree
# Controlled actual canonical sleep/real RSVP and small natural 48h
# chronological world parity. No live save; actual work windows, jobs,
# elapsed physiology and existing shared Game APIs; no fake recovery.
const World=preload("res://scripts/world.gd")
const Availability=preload("res://scripts/world_availability.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Phys=preload("res://scripts/rest_physiology.gd")
const Guild=preload("res://scripts/guilds.gd")
const Arena=preload("res://scripts/team_arena.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
var game:Node
var checks:int=0
var failures:int=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL: ",label)
func _setup(n:int,seed:int,timed:bool)->void:
	game.activity_timing_test_enabled=timed;game.save_enabled=false
	game.reset_game();game.rng.seed=seed;game.time_min=0.0;game.clock_origin_min=0.0;game.world_nonce="sleep-policy-qa"
	game.player=game.make_actor("Sleep policy QA","warrior",0,"f2p","player")
	game.npcs.assign(World.make_npcs(game,n));game._rebuild_actor_index();game._ensure_season()
	game.team_arena_data=Arena.new_state(game.rng.seed)
	game.activity_worker_count=1;game.set_speed(0)
func _profile(a:Dictionary,work:bool=false,start:int=60,length:int=420)->void:
	a["time_profile"]={"version":1,"free_time":0.55,"flexibility":0.45,"work_kind":"day" if work else "none","work_start_min":start if work else 0,"work_duration_min":length if work else 0,"work_week_mask":127 if work else 0,"sleep_minutes":420}
	a["schedule"]["windows"]=[{"start":1200.0,"duration":120.0}];a["schedule"]["week_mask"]=127
	a["base_schedule"]=a["schedule"].duplicate(true)
	a["online"]=false;a["next_action"]=1800.0;a["session_end"]=0.0;a["break_until"]=0.0
func _advance(ms:int)->bool:
	var result:Dictionary=game.activity_process_due_until(ms)
	check(result.get("ok",false),"actual canonical dispatcher "+str(ms)+" "+str(result.get("error","")))
	return bool(result.get("ok",false))
func _legacy_and_work()->void:
	_setup(8,613123,false)
	var a:Dictionary=game.npcs[0];var worker:Dictionary=game.npcs[1];var committed:Dictionary=game.npcs[2];var team_member:Dictionary=game.npcs[3];var team_partner:Dictionary=game.npcs[4]
	for p in [a,worker,committed,team_member,team_partner]:_profile(p,p==worker)
	# Exact actual legacy completion marker, no fabricated prior start.
	var old:Dictionary=a.duplicate(true);old["last_sleep_completed"]=420.0
	check(World.voluntary_sleep_earliest(old,500.0)==1500.0 and not old.has("last_sleep_started"),"legacy completion conservative and not retconned")
	# Actual guild membership and consented planned window fixture; true
	# set_attendance action creates the reservation. No invented outcomes.
	game.player["gold"]=500
	check(Guild.create(game,game.player,"Sleep schedule guild",true).get("ok",false),"actual guild")
	var guild:Dictionary=Guild.guild_of(game,game.player)
	check(Guild.apply(game,committed,str(guild["id"])).get("joined",false),"actual member")
	guild["activity_plan"]={"id":"sleep-qa-rsvp","kind":"war","at":120.0,"expires":144.0,"manager_id":"player","min_members":3,"max_members":5,"min_level":1,"energy":15,"raid_id":-1,"enemy_id":"","expected_ids":[str(committed["id"])],"reserved_ids":[]}
	check(Guild.set_attendance(game,committed,"sleep-qa-rsvp",true).get("ok",false),"actual confirmed guild RSVP")
	# Actual two-NPC team and agreed window, then real attendance selection.
	team_member["online"]=true;team_partner["online"]=true
	for p in [team_member,team_partner]:
		p["schedule"]["windows"]=[{"start":120.0,"duration":120.0},{"start":1200.0,"duration":120.0}]
		p["base_schedule"]=p["schedule"].duplicate(true)
	var created:Dictionary=Arena.create(game,team_member,2,"Sleep RSVP team")
	check(created.get("ok",false),"actual ranked team")
	check(Arena.recruit(game,team_member,2,str(team_partner["id"])).get("ok",false),"actual team member")
	check(Arena.schedule(game,team_member,2,2,4).get("ok",false),"actual common window")
	check(Arena.schedule(game,team_partner,2,2,4).get("ok",false),"actual independent same window approval")
	var windows:Array=Arena.attendance_windows(game,str(team_member["id"]),720.0)
	check(not windows.is_empty(),"actual approved window exposed")
	if not windows.is_empty():
		check(Arena.set_attendance(game,team_member,str(windows[0]["window_key"]),true).get("ok",false),"actual team attendance recorded")
	team_member["online"]=false
	game.activity_timing_test_enabled=true
	var start:Dictionary=World.sleep_opportunity(game,worker,1300.0)
	check(float(start.get("start",-1))==480.0 and int(start.get("minutes",0))==420,"real work shift 60–480 prohibits sleep; defers to 480")
	var gslot:Dictionary=World.sleep_opportunity(game,committed,1200.0)
	check(float(gslot.get("start",-1))>=144.0,"actual guild RSVP blocked until plan expiry")
	var tslot:Dictionary=World.sleep_opportunity(game,team_member,1200.0)
	check(float(tslot.get("start",-1))>=240.0,"actual team RSVP blocks full window")
	check(not World._try_sleep(game,worker,1300.0) and not Scheduler.active_busy(game,str(worker["id"])) and float(worker["next_action"])==480.0 and not worker.has("last_sleep_started"),"future true free slot is only a check, never fake sleep")
	check(World._try_sleep(game,a,1800.0),"actual first sleep accepted")
	check(float(a["last_sleep_started"])==0.0 and Scheduler.active_busy(game,str(a["id"])),"persisted actual reservation start")
	check(_advance(Scheduler.to_ms(420.0)), "actual first six-to-eight-hour sleep completed")
	check(float(a["last_sleep_completed"])==420.0 and not bool(a["online"]) and not Scheduler.active_busy(game,str(a["id"])),"actual completion leaves offline")
	a["online"]=true;Scheduler.transition_presence(game,str(a["id"]),true)
	_advance(Scheduler.to_ms(450.0));a["online"]=false;Scheduler.transition_presence(game,str(a["id"]),false)
	a["next_action"]=1800.0
	check(Scheduler.physiology_view(game,str(a["id"]))["fatigue_percent"]>1.0,"actual 30m awake after prior sleep")
	check(not World._try_sleep(game,a,1800.0) and float(a["last_sleep_started"])==0.0 and not Scheduler.active_busy(game,str(a["id"])),"voluntary duplicate prohibited despite actual nonzero fatigue")
	# Cannot bypass 24h through pretending emergency while not debt exhausted.
	check(not World._try_sleep(game,a,2100.0,true) and not Scheduler.active_busy(game,str(a["id"])),"false emergency denied actual debt exception")
	_advance(Scheduler.to_ms(480.0))
	check(World._try_sleep(game,worker,1300.0),"actual free window begins after work shift")
	var j:Dictionary=Scheduler.job(game,Scheduler.busy_job(game,str(worker["id"])))
	check(not Availability.work_conflict(worker,float(game.clock_origin_min)+Scheduler.to_minutes(int(j["start_ms"])),float(game.clock_origin_min)+Scheduler.to_minutes(int(j["end_ms"]))),"real actual sleep job does not cross work")
	_advance(Scheduler.to_ms(900.0))
	_advance(Scheduler.to_ms(1440.0))
	check(World._try_sleep(game,a,2100.0) and float(a["last_sleep_started"])==1440.0,"exact 24h from preceding actual start allows next voluntary sleep")
	_advance(Scheduler.to_ms(1860.0))
	check(int(Scheduler.physiology_view(game,str(a["id"]))["sleep_completions"])==2,"two actual complete jobs, dates separated correctly")

func _forced()->void:
	_setup(4,981231,true);var a:Dictionary=game.npcs[0];_profile(a)
	check(World._try_sleep(game,a,1700.0),"genuine first sleep")
	_advance(Scheduler.to_ms(420.0));a["online"]=true;Scheduler.transition_presence(game,str(a["id"]),true)
	# Exactly 16h actually awake, not a fabricated fatigue flag.
	_advance(Scheduler.to_ms(1380.0))
	var phys:Dictionary=Scheduler.physiology_view(game,str(a["id"]))
	check(not bool(phys["can_active"]) and float(phys["fatigue_percent"])==100.0,"actual 16h elapsed awake debt")
	a["online"]=false;Scheduler.transition_presence(game,str(a["id"]),false)
	check(not World._try_sleep(game,a,2100.0,false),"voluntary second start still blocked before 24h")
	check(World._try_sleep(game,a,2100.0,true) and float(a["last_sleep_started"])==1380.0,"genuine exhausted emergency exception")
	_advance(Scheduler.to_ms(1800.0))
	check(Scheduler.physiology_view(game,str(a["id"]))["can_active"],"elapsed true sleep restores actual active ability")

func _natural(q:float)->Dictionary:
	_setup(12,447991,true)
	game.guilds.assign(Guild.make_guilds(game))
	var reports:Array=[]
	for day in [1,2]:
		var end:float=1440.0*day
		while float(game.time_min)<end-0.000001:
			var before:float=float(game.time_min)
			game._advance_world(minf(q,end-before),false)
			if float(game.time_min)<=before:check(false,"actual natural clock failed to advance");return {}
		var hist:Dictionary={};var total_sleep:float=0.0;var emergency_possible:int=0
		for a in game.npcs:
			var phys:Dictionary=Scheduler.physiology_view(game,str(a["id"]))
			var count:int=int(phys["sleep_completions"]);hist[str(count)]=int(hist.get(str(count),0))+1
			var hours:float=float(phys["total_sleep_ms"])/3600000.0;total_sleep+=hours
			if float(phys["total_awake_ms"])>=16.0*3600000.0:emergency_possible+=1
			else:check(count<=day and hours<=8.0*day+0.001,"natural NPC no double voluntary daily sleep")
			var job:Dictionary=Scheduler.job(game,Scheduler.busy_job(game,str(a["id"])))
			if job.get("kind")=="sleep":
				check(not Availability.work_conflict(a,float(game.clock_origin_min)+Scheduler.to_minutes(int(job["start_ms"])),float(game.clock_origin_min)+Scheduler.to_minutes(int(job["end_ms"]))),"natural actual running sleep obeys work")
		reports.append({"day":day,"hist":hist,"total_sleep_hours":snappedf(total_sleep,0.001),"possible_true_emergency":emergency_possible})
	var digest:String=Worker.digest([game.player,game.npcs,game.guilds,game.parties,game.team_arena_data,game.activity_data,game.season_state,game.rng.state])
	print("SMALL ACTUAL 48H sleep profile step=",q," ",reports," digest=",digest)
	return {"reports":reports,"digest":digest}
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false
	game.save_path="user://world_sleep_policy_06_%d.save"%OS.get_process_id()
	_legacy_and_work();_forced()
	var coarse:Dictionary=_natural(1.0);var fine:Dictionary=_natural(0.25)
	check(not coarse.is_empty() and coarse==fine,"actual 12 NPC 48h coarse/fine exact full domain parity")
	print("WORLD SLEEP POLICY QA ", "PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures)
	game.save_enabled=false;quit(0 if failures==0 else 1)
