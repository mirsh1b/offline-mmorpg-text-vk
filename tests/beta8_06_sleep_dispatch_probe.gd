extends SceneTree
## Single paired actual 1000-resident world, preserved identical baseline
## save, six-hour legal sleep through Game's real fast-forward implementation.
## Run once per pure source pin; compare ALL SLEEP_STATE/WORKER_STATE sections
## and receipt/worker hashes. Wall metrics are evidence, not game outcomes.
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const SCOPE_META:StringName=&"_rubezh_sleep_candidate_scope"
const MINUTES:int=360
const SLICE_MS:int=3000
var game:Node
var source_sha:String=""

func _initialize()->void:_run.call_deferred()

func _nearest_matches()->bool:
	var minimum:int=-1
	for j in game.activity_data["jobs"].values():
		var due:int=int(j["due_ms"])
		if minimum<0 or due<minimum:minimum=due
	return Scheduler.next_due_ms(game)==minimum

func _dump_state(label:String)->bool:
	var snapshot:Dictionary=game._capture_save_state(0.0);var state:Dictionary={}
	for key in snapshot:
		var digest:String=Worker.digest(snapshot[key])
		if digest.is_empty():push_error("Cannot hash canonical section: "+str(key));return false
		state[key]=digest
	var combined:String=Worker.digest(snapshot)
	if combined.is_empty():return false
	print(label," ",JSON.stringify(state))
	print(label,"_ALL ",combined)
	return true

func _exact_receipt(expected:Dictionary)->bool:
	var matches:int=0;var same_id:int=0
	for row in game.activity_data.get("receipts",[]):
		if row.get("id")==expected.get("id"):
			same_id+=1
			if row==expected:matches+=1
	return matches==1 and same_id==1 and Scheduler.job(game,str(expected["id"])).is_empty()

func _sleep_fail(reason:String,start:int,frames:int)->bool:
	print("BETA8_SLEEP_PARTIAL ",JSON.stringify({"source":source_sha,"reason":reason,"start_ms":start,"end_ms":Scheduler.now_ms(game),"frames":frames,"seq":game.activity_data.get("seq",0),"clock_error":game.activity_status().get("clock_error","")}))
	_dump_state("PARTIAL_STATE")
	return false

func _actual_sleep()->bool:
	var start:int=Scheduler.now_ms(game);var before_seq:int=int(game.activity_data.get("seq",0))
	var before_phys:Dictionary=game.activity_physiology_view()
	game.set_speed(0)
	var ticket:Dictionary=game.sleep_player(MINUTES,true);var id:String=str(ticket.get("job_id",""))
	if not ticket.get("ok",false) or id.is_empty() or not game.activity_status().get("fast_forward",false):return _sleep_fail("actual sleep start unavailable",start,0)
	var job:Dictionary=Scheduler.job(game,id)
	var exact_end:int=start+MINUTES*Scheduler.MS_PER_MINUTE
	if job.get("kind")!="sleep" or job.get("status")!="timed" or job.get("real_ids")!=["player"] or int(job.get("end_ms",-1))!=exact_end or int(job.get("duration_ms",-1))!=MINUTES*Scheduler.MS_PER_MINUTE:return _sleep_fail("actual sleep reservation mismatch",start,0)
	var expected:Dictionary={"id":id,"seq":job["seq"],"kind":"sleep","end_ms":exact_end,"digest":job["digest"]}
	var samples:Array[float]=[];var peak_jobs:int=game.activity_data["jobs"].size();var indexed_frames:int=0
	var scope_builds:int=0;var scope_reuses:int=0;var source_visits:int=0;var stats_frames:int=0
	var started:int=Time.get_ticks_usec()
	# Real Game method checks its own 16ms wall budget every fixed 3000ms
	# world slice. Different frame grouping may not change canonical state.
	while game.activity_status().get("fast_forward",false):
		var before:int=Scheduler.now_ms(game);var t:int=Time.get_ticks_usec()
		var stats:Variant=game.call("_process_sleep_forward")
		samples.append(float(Time.get_ticks_usec()-t)/1000.0)
		var delta:int=Scheduler.now_ms(game)-before
		if stats is Dictionary and stats.has("builds"):
			stats_frames+=1;scope_builds+=int(stats["builds"]);scope_reuses+=int(stats["reuses"]);source_visits+=int(stats["source_visits"])
		if game.has_meta(SCOPE_META):return _sleep_fail("ephemeral scope leaked beyond frame",start,samples.size())
		if game.has_meta(&"_rubezh_activity_due_index"):indexed_frames+=1
		peak_jobs=maxi(peak_jobs,game.activity_data["jobs"].size())
		if not game._activity_clock_error.is_empty() or delta<0 or delta>20*SLICE_MS:return _sleep_fail("canonical clock rejected actual slice",start,samples.size())
		if delta==0 and game.activity_status().get("fast_forward",false):return _sleep_fail("fast-forward made no canonical progress",start,samples.size())
		# Every active healthy frame advances at least one original slice;
		# this watchdog prevents a hung QA, not an NPC/time cap in gameplay.
		if samples.size()>MINUTES*20+5:return _sleep_fail("unexpected frame count",start,samples.size())
		if samples.size()%500==0:print("BETA8_SLEEP_PROGRESS source=",source_sha," frames=",samples.size()," current_ms=",Scheduler.now_ms(game)," elapsed_ms=",float(Time.get_ticks_usec()-started)/1000.0)
	var elapsed:float=float(Time.get_ticks_usec()-started)/1000.0
	var after_phys:Dictionary=game.activity_physiology_view()
	if samples.is_empty() or Scheduler.now_ms(game)!=exact_end or not _exact_receipt(expected) or Scheduler.active_busy(game,"player") or game.time_scale!=0 or game.player_resting or not _nearest_matches() or int(after_phys.get("total_sleep_ms",-1))-int(before_phys.get("total_sleep_ms",0))!=MINUTES*Scheduler.MS_PER_MINUTE or int(after_phys.get("sleep_completions",-1))!=int(before_phys.get("sleep_completions",0))+1:return _sleep_fail("actual sleep completion/physiology/receipt mismatch",start,samples.size())
	samples.sort()
	print("SLEEP_RECEIPT ",JSON.stringify({"receipt":Worker.digest(expected),"id":id,"start_ms":start,"end_ms":exact_end,"elapsed_ms":exact_end-start,"physiology":Worker.digest(after_phys),"seq_after":game.activity_data["seq"]}))
	print("BETA8_SLEEP_PERF ",JSON.stringify({"source":source_sha,"npc":game.npcs.size(),"online":game.online_count(),"start_ms":start,"end_ms":Scheduler.now_ms(game),"seq_before":before_seq,"seq_after":game.activity_data["seq"],"receipts":game.activity_data.get("receipts",[]).size(),"peak_jobs":peak_jobs,"frames":samples.size(),"indexed_frames":indexed_frames,"elapsed_ms":elapsed,"p95_frame_ms":samples[mini(samples.size()-1,floori(samples.size()*0.95))],"max_frame_ms":samples[-1],"scope_stats_frames":stats_frames,"scope_full_builds":scope_builds,"scope_reuses":scope_reuses,"actual_source_visits":source_visits,"game_minutes":MINUTES}))
	return _dump_state("SLEEP_STATE")

func _worker_fixture()->bool:
	# Separate controlled concurrency proof after the timed sleep, with only
	# actual current online, free residents and the legal normal stage-one
	# domain request. No fabricated actor, result or concurrent world advance.
	var logical:int=maxi(1,OS.get_processor_count());var target:int=mini(12,logical)
	var start:int=Scheduler.now_ms(game);var ids:Array=[];var actors:Array=[]
	for a in game.npcs:
		if ids.size()>=target:break
		var aid:String=str(a["id"])
		if not bool(a.get("online",false)) or game.activity_busy(aid) or game.energy_of(a)-game.reserved_group_energy(a)<12 or not game.activity_physiology_view(aid).get("can_active",false):continue
		var ticket:Dictionary=game.activity_start_solo(a,"dungeon",{"dungeon_id":0,"stage":1,"difficulty":"normal"},false,false)
		if not ticket.get("ok",false):continue
		var id:String=str(ticket["job_id"]);var job:Dictionary=Scheduler.job(game,id)
		if job.get("status")!="reserved" or job.get("real_ids")!=[aid] or int(job["start_ms"])!=start:return false
		ids.append(id);actors.append(aid)
	if ids.size()<mini(2,logical):return false
	var batch:Dictionary=Scheduler.resolve_batch(game,ids,0)
	if not batch.get("ok",false) or batch.get("jobs",[]).size()!=ids.size() or int(batch.get("logical_processors",0))!=logical:return false
	var workers:int=int(batch.get("workers",0));var fallback:bool=bool(batch.get("serial_fallback",false))
	if workers!=(1 if fallback else mini(logical,ids.size())):return false
	var jobs:Array=[];var expected_receipts:Array=[];var deadline:int=start
	for id in ids:
		var j:Dictionary=Scheduler.job(game,id)
		if j.get("status")!="timed" or j.get("kind")!="dungeon" or int(j["start_ms"])!=start or j.get("digest")!=Worker.digest(j.get("result",{})):return false
		jobs.append(j)
		deadline=maxi(deadline,int(j["end_ms"]))
		expected_receipts.append({"id":id,"seq":j["seq"],"kind":j["kind"],"end_ms":j["end_ms"],"digest":j["digest"]})
	if deadline<=start:return false
	game._advance_world(Scheduler.to_minutes(deadline-start),false)
	if Scheduler.now_ms(game)!=deadline or not game._activity_clock_error.is_empty() or not _nearest_matches():return false
	for receipt in expected_receipts:
		if not _exact_receipt(receipt):return false
	print("WORKER_CANONICAL ",JSON.stringify({"workers":workers,"logical_processors":logical,"serial_fallback":fallback,"actual_disjoint_jobs":ids.size(),"actors":Worker.digest(actors),"jobs":Worker.digest(jobs),"receipts":Worker.digest(expected_receipts),"start_ms":start,"end_ms":deadline}))
	return _dump_state("WORKER_STATE")

func _run()->void:
	var create:bool=false;var path:String="user://beta8_06_paired_sleep_baseline.save"
	for arg in OS.get_cmdline_user_args():
		if arg=="--create-baseline":create=true
		elif arg.begins_with("--source-sha="):source_sha=arg.trim_prefix("--source-sha=")
	if source_sha.length()!=40:push_error("Exact checked-out source SHA required.");quit(1);return
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false
	game.save_path=path;game.activity_worker_count=0
	if create:
		if FileAccess.file_exists(path):push_error("Preserve the existing isolated paired baseline.");quit(1);return
		game.save_enabled=true
		var generated:Dictionary=game.create_character("QA часы",0,"warrior","QA 1000","f2p",927431)
		if not generated.get("ok",false) or not FileAccess.file_exists(path):push_error("Actual isolated baseline save unavailable.");quit(1);return
	game.save_enabled=false
	if not FileAccess.file_exists(path) or not game.load_game(false) or game.npcs.size()!=1000 or FileAccess.file_exists(path+".manual"):push_error("Preserved actual baseline unavailable.");quit(1);return
	var before_hash:String=FileAccess.get_sha256(path);var generation:int=int(game.get("_save_generation"));var committed:int=int(game.get("_save_committed_generation"))
	if before_hash.is_empty():quit(1);return
	print("BASELINE_FILE ",before_hash," npc=",game.npcs.size()," source=",source_sha)
	if not _actual_sleep():push_error("Actual sleep parity gate failed.");quit(1);return
	if not _worker_fixture():push_error("Actual independent worker/receipt fixture failed.");quit(1);return
	var custody:bool=not game.save_enabled and game.save_path==path and not FileAccess.file_exists(path+".manual") and FileAccess.get_sha256(path)==before_hash and int(game.get("_save_generation"))==generation and int(game.get("_save_committed_generation"))==committed
	print("BETA8_BASELINE_UNCHANGED ",custody," sha=",before_hash)
	quit(0 if custody else 1)
