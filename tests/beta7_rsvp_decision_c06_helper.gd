extends RefCounted
## Called by the single Beta7 social/clock acceptance on its disposable
## actual World. The only historical fixture is a legacy choice marker for
## an existing approved window. Every accepted/canceled RSVP is a real job.
const World=preload("res://scripts/world.gd")
const Team=preload("res://scripts/team_arena.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")

static func _settle_rsvp(game:Node,id:String,ctx:Dictionary,ck:Callable)->bool:
	var job:Dictionary=Scheduler.job(game,id)
	var expected:Dictionary={"id":id,"seq":job.get("seq",-1),"kind":"team_attendance","end_ms":job.get("end_ms",-1),"digest":job.get("digest","")}
	var now:int=Scheduler.now_ms(game);var due:int=int(job.get("end_ms",-1))
	if not ck.call(not job.is_empty() and job.get("kind")=="team_attendance" and job.get("context")==ctx and job.get("real_ids")==[ctx["actor_id"]] and job.get("status")=="timed" and job.get("duration_ms")==1000 and due>=now and due-now<=1000 and job.get("digest")==Worker.digest({"interaction_units":1}),"06 exact real RSVP reservation before canonical due"):return false
	var completed:Dictionary=game.activity_process_due_until(due)
	var matches:int=0
	for receipt in Scheduler.ensure_data(game).get("receipts",[]):
		if receipt==expected:matches+=1
	return ck.call(completed.get("ok",false) and Scheduler.job(game,id).is_empty() and matches==1,"06 exact one real RSVP receipt at canonical due")

static func _reserved(game:Node,id:String,key:String)->bool:
	for row in Team.attendance_windows(game,id,90.0):
		if row.get("window_key")==key:return bool(row.get("reserved",false))
	return false

static func run(game:Node,actor:Dictionary,ck:Callable)->bool:
	var id:String=str(actor.get("id",""))
	if not ck.call(not game.save_enabled and id!="player" and not id.is_empty() and is_same(actor,game.get_actor(id)) and bool(actor.get("online",false)) and str(actor.get("guild_id","")).is_empty() and not Scheduler.is_busy(game,id),"06 isolated actual eligible team NPC"):return false
	var rows:Array=[];var now:float=float(game.time_min)
	for row in Team.attendance_windows(game,id,90.0):
		var key:String=str(row.get("window_key",""));var at:float=maxf(now+0.05,float(row.get("time_min",now)))
		if not bool(row.get("available",false)) or bool(row.get("reserved",false)) or World._team_rsvp_decision_key(row).is_empty():continue
		if not Team.attendance_status(game,actor,key,true).get("ok",false) or not World.attendance_option(game,actor,at,5.0).get("possible",false):continue
		rows.append(row)
	if not ck.call(rows.size()==2 and rows[0]["window_key"]!=rows[1]["window_key"] and float(rows[0]["end_time_min"])<=float(rows[1]["window_start_min"]) and World._team_rsvp_decisions(game,actor).is_empty() and not actor.has("last_team_rsvp_decision"),"06 two distinct actual approved available windows, no previous decision"):return false
	var old_key:String=str(rows[0]["window_key"]);var new_key:String=str(rows[1]["window_key"])
	var first:String=World._team_rsvp_decision_key(rows[0]);var second:String=World._team_rsvp_decision_key(rows[1])
	# Explicit old-v4 fixture: the former single actual key is already
	# considered, not an accepted RSVP or synthetic receipt. It must migrate
	# without a draw. The other actual window receives one real draw.
	actor["last_team_rsvp_decision"]=old_key
	var before_seq:int=int(Scheduler.ensure_data(game)["seq"])
	var oracle:=RandomNumberGenerator.new();oracle.seed=game.rng.seed;oracle.state=game.rng.state
	oracle.randf()
	var accepted:bool=World._consider_attendance(game,actor)
	var book:Dictionary=World._team_rsvp_decisions(game,actor)
	var expected:Dictionary={first:int(rows[0]["end_slot"]),second:int(rows[1]["end_slot"])}
	var one_choice:bool=book==expected and not actor.has("last_team_rsvp_decision") and game.rng.state==oracle.state and int(Scheduler.ensure_data(game)["seq"])==before_seq+(1 if accepted else 0)
	if not ck.call(one_choice,"06 old actual key migrated; exactly one new genuine choice and at most one reservation"):return false
	if accepted:
		var started_id:String=Scheduler.busy_job(game,id)
		if not _settle_rsvp(game,started_id,{"actor_id":id,"window_key":new_key,"attend":true},ck):return false
		if not ck.call(_reserved(game,id,new_key) and not _reserved(game,id,old_key),"06 accepted actual second window only"):return false
		# Return the live fixture to a free roster through the same actual
		# authoritative cancellation, not a direct mutation of reservations.
		var canceled:Dictionary=game.group_start_scheduled(actor,"team_attendance",{"window_key":new_key,"attend":false})
		if not ck.call(canceled.get("ok",false),"06 ordinary actual RSVP cancellation requested"):return false
		if not _settle_rsvp(game,str(canceled["job_id"]),{"actor_id":id,"window_key":new_key,"attend":false},ck):return false
	var state:int=game.rng.state;var seq:int=int(Scheduler.ensure_data(game)["seq"]);var repeat_book:Dictionary=book.duplicate(true)
	var repeat_a:bool=World._consider_attendance(game,actor);var repeat_b:bool=World._consider_attendance(game,actor)
	var stable:bool=not repeat_a and not repeat_b and game.rng.state==state and int(Scheduler.ensure_data(game)["seq"])==seq and not Scheduler.is_busy(game,id) and World._team_rsvp_decisions(game,actor)==repeat_book and not _reserved(game,id,old_key) and not _reserved(game,id,new_key)
	print("BETA7_RSVP_ONCE actual_keys=",book.size()," one_rng_draw=",one_choice," genuine_accept=",accepted," repeated_choice_unchanged=",stable)
	return ck.call(stable,"06 neither considered live window rerolls or starts another job")

static func _file_identity(path:String)->Array:
	return [FileAccess.file_exists(path),FileAccess.get_sha256(path) if FileAccess.file_exists(path) else ""]

# Run LAST only on the already-isolated world. A real accepted six-hour
# sleep remains pending after a deliberately invalid canonical boundary.
# This is a negative error-path test, not a simulated six-hour skip.
static func verify_sleep_fault(game:Node,ck:Callable)->bool:
	var path:String=str(game.save_path)
	if not ck.call(not game.save_enabled and not path.is_empty() and path not in ["user://rubezh_v4.save","user://rubezh_beta_v4.save"] and not Scheduler.is_busy(game,"player") and Scheduler.now_ms(game)>0 and str(game.activity_status().get("clock_error","")).is_empty(),"06 isolated healthy player before real sleep/fatal boundary"):return false
	game.set_speed(5)
	var ticket:Dictionary=game.sleep_player(360,false)
	if not ck.call(ticket.get("ok",false) and ticket.get("kind")=="sleep","06 actual six-hour sleep reservation"):return false
	var id:String=str(ticket["job_id"]);var job:Dictionary=Scheduler.job(game,id)
	var now:int=Scheduler.now_ms(game);var seq:int=int(Scheduler.ensure_data(game)["seq"])
	var job_hash:String=Worker.digest(job);var receipts_hash:String=Worker.digest(Scheduler.ensure_data(game).get("receipts",[]))
	var generation:int=int(game.get("_save_generation"));var committed:int=int(game.get("_save_committed_generation"));var file:Array=_file_identity(path);var journal:Array=_file_identity(path+".manual")
	if not ck.call(job.get("status")=="timed" and job.get("kind")=="sleep" and job.get("real_ids")==["player"] and int(job.get("duration_ms",-1))==360*60000 and int(job.get("end_ms",-1))==now+360*60000,"06 exact pending legal sleep duration"):return false
	var start:Dictionary=game.activity_advance_until_wake()
	game.activity_cancel_fast_forward()
	if not ck.call(start.get("ok",false) and game.time_scale==5 and not bool(game.activity_status().get("fast_forward",false)) and Scheduler.now_ms(game)==now,"06 healthy cancel restores actual previous speed without advancing"):return false
	var again:Dictionary=game.activity_advance_until_wake()
	if not ck.call(again.get("ok",false) and bool(game.activity_status().get("fast_forward",false)),"06 healthy real resume before deliberate clock rejection"):return false
	# This real dispatcher rejects a backwards canonical boundary. Do not
	# alter the job, fabricate a receipt, assign the clock, or reset the fault.
	var rejected:Dictionary=game.activity_process_due_until(now-1)
	var fault:String=str(game.activity_status().get("clock_error",""))
	if not ck.call(not rejected.get("ok",false) and not fault.is_empty(),"06 actual canonical invalid-boundary rejection"):return false
	game._process_sleep_forward()
	var reopened:Dictionary=game.activity_advance_until_wake()
	var unchanged:bool=not reopened.get("ok",false) and game.time_scale==0 and not bool(game.activity_status().get("fast_forward",false)) and str(game.activity_status().get("clock_error",""))==fault and Scheduler.now_ms(game)==now and int(Scheduler.ensure_data(game)["seq"])==seq and Worker.digest(Scheduler.job(game,id))==job_hash and Worker.digest(Scheduler.ensure_data(game).get("receipts",[]))==receipts_hash and int(game.get("_save_generation"))==generation and int(game.get("_save_committed_generation"))==committed and game.save_path==path and _file_identity(path)==file and _file_identity(path+".manual")==journal
	print("BETA7_SLEEP_FAIL_CLOSED actual_sleep_job=",id," canonical_fault=",fault," unchanged_pending_clock_save=",unchanged)
	return ck.call(unchanged,"06 fatal sleep skip freezes; restart refused; pending reservation/clock/save intact")
