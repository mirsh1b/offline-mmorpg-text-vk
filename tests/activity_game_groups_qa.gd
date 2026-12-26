extends SceneTree
## Real Game public group wrappers through staged canonical scheduler. This
## test advances exact due events only; full World chronological adapter and
## all noncombat modes remain a separate production readiness gate.
const Arena=preload("res://scripts/team_arena.gd")
const Party=preload("res://scripts/parties.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
var game:Node
var checks:=0
var failures:=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg)
func _fixture(a:Dictionary)->void:
	a["online"]=true;a["break_until"]=0.0;a["energy"]=100.0;a["energy_time"]=game.time_min;a["session_end"]=game.time_min+1000
	var schedule:Dictionary=a.get("schedule",{}).duplicate(true);schedule["windows"]=[{"start":0.0,"duration":1440.0}];schedule["week_mask"]=127;schedule["week_version"]=2;schedule["active_days"]=7;a["schedule"]=schedule
func _advance(ms:int)->bool:
	var r:Dictionary=game.activity_process_due_until(ms);check(r.get("ok",false),"actual due boundary "+str(ms)+" "+str(r.get("error","")));return bool(r.get("ok",false))
func _action(ticket:Dictionary,msg:String)->bool:
	check(ticket.get("ok",false) and ticket.get("pending",false) and ticket.has("job_id"),msg+" pending")
	if not bool(ticket.get("ok",false)) or not ticket.has("job_id"):return false
	var id:String=ticket["job_id"];var job:Dictionary=Scheduler.job(game,id)
	check(job.get("status")=="timed" and int(job.get("duration_ms",0))==1000,msg+" exact one-second duration")
	if not _advance(int(job["end_ms"])):return false
	check(Scheduler.job(game,id).is_empty(),msg+" one receipt and release")
	return true
func _team_id(size:int,id:String)->String:
	return str(game.team_arena_data["membership"][str(size)].get(id,""))
func _pair(size:int)->Array:
	_action(game.team_arena_create(size,"Game timed left %d"%size),"actual player team")
	var left_id:=_team_id(size,"player")
	for i in range(size-1):_action(game.team_arena_recruit(size,str(game.npcs[i]["id"])),"actual recruit")
	var leader:Dictionary=game.npcs[size*2-2]
	_action(Arena.create(game,leader,size,"Timed right %d"%size),"actual NPC team")
	var right_id:=_team_id(size,str(leader["id"]))
	for i in range(size-1,size*2-2):_action(Arena.recruit(game,leader,size,str(game.npcs[i]["id"])),"NPC actual recruit")
	check(not left_id.is_empty() and not right_id.is_empty() and _rows(size,left_id)["members"].size()==size and _rows(size,right_id)["members"].size()==size,"actual full canonical memberships")
	return [left_id,right_id]
func _rows(size:int,id:String)->Dictionary:return game.team_arena_data["teams"][str(size)][id]
func _actual_result(size:int,ids:Array,job_id:String)->void:
	var r:Dictionary=game.last_battle
	check(r.get("kind","")==Arena.kind(size) and r.get("canonical_job_id","")==job_id and r.get("contributions",{}).size()==size*2,"actual team result at due with real participant stats")
	var left:=_rows(size,ids[0]);var right:=_rows(size,ids[1]);var x:Dictionary=left["history"][-1];var y:Dictionary=right["history"][-1]
	check(int(left["rating"])+int(right["rating"])==2000 and x["receipt"]==y["receipt"] and x["won"]!=y["won"] and x["delta"]==-y["delta"],"real mirrored Elo and history once")
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false;game.activity_worker_count=1
	game.save_path="user://activity_group_qa_%d.save"%OS.get_process_id()
	check(game.create_character("Timed group QA",0,"warrior","QA","f2p",549813).get("ok",false),"actual World 1000 NPC")
	game.set_speed(0);game.time_min=1440.0;_fixture(game.player)
	for i in 12:_fixture(game.npcs[i])
	var ids2:=_pair(2);var l2:=_rows(2,ids2[0]);var r2:=_rows(2,ids2[1])
	for actor_id in r2["members"]:
		_action(Arena.approve_defense(game,game.get_actor(str(actor_id)),2,r2["members"],["front","back"]),"NPC actual independent defense consent")
	check(r2["defense"].get("approved",false),"real complete defense approval")
	for i in r2["members"]:game.get_actor(i)["online"]=false
	var defender:Dictionary=game.get_actor(r2["members"][0]);var defense_before:Array=[game.energy_of(defender),defender["gold"],defender["level"],defender["xp"]]
	# Failed durable Game save must unwind actual mode lock + scheduler + inputs.
	var old_path:String=game.save_path;var before_actor:Dictionary=game.player.duplicate(true);var before_mode:Dictionary=game.team_arena_data.duplicate(true);var before_scheduler:Dictionary=game.activity_data.duplicate(true)
	game.save_enabled=true;game.save_path="user://missing-group-dir-%d/save.invalid"%OS.get_process_id()
	check(not game.team_arena_match(2,ids2[1],false,true).get("ok",false),"unwritable save rejects actual team reservation")
	check(game.player==before_actor and game.team_arena_data==before_mode and game.activity_data==before_scheduler,"group rollback exact actor/mode/scheduler")
	game.save_path=old_path
	var start:Dictionary=game.team_arena_match(2,ids2[1],false,true)
	check(start.get("ok",false) and start.get("pending",false) and game.activity_busy("player") and int(l2["matches"])==0,"actual Game async match pending")
	if not start.get("ok",false):game.save_enabled=false;quit(1);return
	var id:String=start["job_id"];check(_advance(Scheduler.now_ms(game)),"actual team compute");var j:Dictionary=Scheduler.job(game,id)
	check(j.get("status","")=="timed" and int(l2["matches"])==0 and game.energy_of()==90,"real one team reserve before actual result")
	var s:Dictionary=game.activity_data.duplicate(true);var teams:Dictionary=game.team_arena_data.duplicate(true)
	check(game.save_game() and game.load_game(false) and game.activity_data==s and game.team_arena_data==teams,"actual pending team/save cross mode")
	check(_advance(int(j["end_ms"])),"actual team end");_actual_result(2,ids2,id)
	defender=game.get_actor(str(defender["id"]))
	check([game.energy_of(defender),defender["gold"],defender["level"],defender["xp"]]==defense_before,"passive defense no energy or XP/gold")
	# Actual 5v5 consented common window, manual real turn and timeout.
	game.save_enabled=false;game.time_min=1500.0;_fixture(game.player);for i in 12:_fixture(game.npcs[i])
	var ids5:=_pair(5);var l5:=_rows(5,ids5[0]);var r5:=_rows(5,ids5[1])
	_action(game.team_arena_schedule(5,18,20),"actual player proposal")
	for actor_id in l5["members"]:
		if str(actor_id)!="player":_action(Arena.schedule(game,game.get_actor(str(actor_id)),5,18,20),"actual left independent approval")
	for actor_id in r5["members"]:_action(Arena.schedule(game,game.get_actor(str(actor_id)),5,18,20),"actual right independent approval")
	check(l5["schedule"]["approved"] and r5["schedule"]["approved"],"all actual members consented")
	game.set_speed(20);game.save_enabled=true
	var m:Dictionary=game.team_arena_match(5,ids5[1],true,false)
	check(m.get("ok",false) and m.get("pending",false) and game.time_scale==1,"actual group manual x1 and pending")
	if m.get("ok",false):
		var mid:String=m["job_id"];check(_advance(Scheduler.now_ms(game)),"manual group compute");var mj:Dictionary=Scheduler.job(game,mid)
		if mj.get("status","")=="manual_turn":
			check(_advance(int(mj["due_ms"])),"real group choice boundary")
			var choice:Dictionary=game.manual_state().get("choice",{})
			check(choice.get("waiting",false) and int(choice.get("remaining_ms",0))==60000,"actual manual group grace")
			var step:Dictionary=game.manual_step(int(choice["recommended_target"]),str(choice["recommended_skill"]))
			check(step.get("ok",false),"existing public manual wrapper uses scheduler")
			var frozen:Dictionary=game.activity_data.duplicate(true)
			check(game.load_game(false) and game.activity_data==frozen,"actual group manual whole-state resume")
			mj=Scheduler.job(game,mid)
			if mj.get("status","")=="manual_turn":
				check(_advance(int(mj["due_ms"])),"next actual manual group choice")
				mj=Scheduler.job(game,mid);check(_advance(int(mj["deadline_ms"])),"actual auto fallback at canonical deadline")
				mj=Scheduler.job(game,mid)
		if mj.get("status","")=="timed":check(_advance(int(mj["end_ms"])),"group exact end boundary")
		_actual_result(5,ids5,mid);check(game.time_scale==20 and not game.activity_busy("player"),"group manual restores x20 after completion")
	# Actual party transaction with independent per-member reward seed at due.
	game.save_enabled=false;game.time_min=1540.0;_fixture(game.player);_fixture(game.npcs[10]);_fixture(game.npcs[11])
	_action(game.party_create("Timed QA group",true,3),"real party create")
	var pid:String=str(game.player.get("party_id",""))
	for i in [10,11]:
		_action(game.party_invite(str(game.npcs[i]["id"])),"real invite")
		_action(Party.respond_invite(game,game.npcs[i],pid,true),"real party accept")
	var p:Dictionary=Party.party_of(game,game.player);var members:Array=p["members"].duplicate()
	var pg:int=game.player["gold"];var ng:int=game.npcs[10]["gold"]
	game.save_enabled=true
	var party_start:Dictionary=game.party_dungeon(0,1,false,"normal",members)
	check(party_start.get("ok",false) and party_start.get("pending",false) and game.player["gold"]==pg and game.npcs[10]["gold"]==ng,"real party pending no prior reward")
	if party_start.get("ok",false):
		var pid_job:String=party_start["job_id"];check(_advance(Scheduler.now_ms(game)),"real party compute")
		var pj:Dictionary=Scheduler.job(game,pid_job);var snap:Dictionary=game.activity_data.duplicate(true);var part: Array=game.parties.duplicate(true)
		check(game.save_game() and game.load_game(false) and game.activity_data==snap and game.parties==part,"party pending state exact saved")
		check(_advance(int(pj["end_ms"])),"party actual due settlement")
		check(game.last_battle.get("kind","")=="party_dungeon" and game.last_battle.get("canonical_job_id","")==pid_job and game.last_battle.get("individual_rewards",{}).size()==members.size(),"actual party per-member result and reward")
		check(not game.activity_busy("player") and str(Party.party_of(game,game.player).get("pending_activity","" )).is_empty(),"one canonical release clears party lock")
	game.save_enabled=false;print("ACTIVITY GAME GROUPS QA checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
