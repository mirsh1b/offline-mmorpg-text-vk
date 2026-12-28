extends SceneTree
# Isolated actual 1000 NPC saved game; exercise production async _process callback
# and compare every canonical save section to synchronous catch-up from same
# pending world. Reuse an immutable baseline for before/after measurements.
const S=preload("res://scripts/activity_scheduler.gd")
const W=preload("res://scripts/activity_combat_worker.gd")
var game:Node
var failures:int=0
var checks:int=0
func _initialize()->void:_run.call_deferred()
func ck(ok:bool,msg:String)->bool:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",msg)
	return ok
func stop()->void:
	if game!=null:game.save_enabled=false
	print("BETA12_OFFLINE_FRAME_C06 checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
func digests()->Dictionary:
	var state:Dictionary=game._capture_save_state(0.0);var out:Dictionary={}
	for k in state:
		if k in ["saved_at_unix","carry"]:continue
		out[k]=W.digest(state[k])
	return out
func timing(samples:Array[float])->Dictionary:
	if samples.is_empty():return {}
	samples.sort()
	return {"count":samples.size(),"mean_ms":samples.reduce(func(a,b):return a+b,0.0)/samples.size(),"p50_ms":samples[floori((samples.size()-1)*0.50)],"p95_ms":samples[floori((samples.size()-1)*0.95)],"p99_ms":samples[floori((samples.size()-1)*0.99)],"max_ms":samples[-1]}
func _run()->void:
	var isolated:String=OS.get_environment("RUBEZH_SOLO_QA_XDG").simplify_path()
	if not ck(isolated.is_absolute_path() and OS.get_environment("XDG_DATA_HOME").simplify_path()==isolated and ProjectSettings.globalize_path("user://").simplify_path().begins_with(isolated.trim_suffix("/")+"/"),"isolated test data"):stop();return
	var tag:String="baseline";var minutes:int=30
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--tag="):tag=arg.trim_prefix("--tag=")
		if arg.begins_with("--minutes="):minutes=int(arg.trim_prefix("--minutes="))
	if not ck(tag in ["baseline","candidate","integrated"] and minutes>=1 and minutes<=720,"explicit bounded QA parameters"):stop();return
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false;game.activity_worker_count=0
	var base:String="user://beta12_offline_c06_base.save"
	game.save_path=base
	if not FileAccess.file_exists(base):
		if not ck(game.player.is_empty() and game.create_character("QA Rubezh",0,"warrior","QA Offline 1000","f2p",927431).get("ok",false),"new actual 1000 NPC world"):stop();return
		# Deliberately fractional start + one actual public dungeon reservation.
		game._advance_world(0.05,false)
		var ticket:Dictionary=game.player_dungeon(0,1,false)
		if not ck(ticket.get("ok",false) and ticket.get("pending",false) and game.activity_busy("player"),"actual human combat reserved"):stop();return
		game.save_enabled=true
		if not ck(game.save_game(),"save actual pending base exactly once"):stop();return
		game.save_enabled=false
	if not ck(game.load_game(false) and game.npcs.size()==1000 and game.activity_busy("player"),"reload actual pending immutable base"):stop();return
	var base_hash:String=FileAccess.get_sha256(ProjectSettings.globalize_path(base))
	var base_state:Dictionary=digests();var begin:int=S.now_ms(game)
	var pending:Dictionary=game.activity_status().get("active",{})
	var human_job:String=pending["job_id"]
	var start_seq:int=int(game.activity_data["seq"])
	var before:Dictionary=game._world_metrics()
	var summaries:Array=[];var expected:Dictionary={}
	for mode in ["sync","async"]:
		game.save_enabled=false;game.save_path=base
		if not ck(game.load_game(false) and digests()==base_state,"restore identical frozen base "+mode):stop();return
		game.save_path="user://beta12_offline_c06_"+tag+"_"+mode+".save"
		if not ck(not FileAccess.file_exists(game.save_path),"fresh destination "+mode):stop();return
		game.save_enabled=true
		if not ck(game.save_game(Time.get_unix_time_from_system()-float(minutes*60+1)),"actual aged save "+mode):stop();return
		var loaded_start:int=Time.get_ticks_usec()
		if not ck(game.load_game(true,mode=="async"),"actual elapsed load "+mode):stop();return
		var load_ms:float=float(Time.get_ticks_usec()-loaded_start)/1000.0
		var samples:Array[float]=[];var final_ms:float=0.0
		if mode=="async":
			if not ck(game.offline_catchup_active and int(game.offline_summary["simulated_minutes"])==minutes,"actual pending asynchronous elapsed target"):stop();return
			var aged_hash:String=FileAccess.get_sha256(ProjectSettings.globalize_path(game.save_path))
			var prev:int=begin
			var legal:bool=true
			var durable:bool=true
			var progress:bool=true
			while game.offline_catchup_active and not game.offline_summary.has("error") and samples.size()<minutes*20+10:
				var at:int=Time.get_ticks_usec()
				game._process(0.0)
				var ms:float=float(Time.get_ticks_usec()-at)/1000.0
				if game.offline_catchup_active:samples.append(ms)
				else:final_ms=ms
				var now:int=S.now_ms(game)
				legal=legal and now>prev and now<=begin+minutes*60000
				progress=progress and int(game.offline_summary["completed_minutes"])==floori(float(now-begin)/60000.0) and int(game.offline_summary["remaining_minutes"])==minutes-int(game.offline_summary["completed_minutes"])
				# Check the actual disk remained untouched after one frame and
				# each full five-minute checkpoint, never an intermediate save.
				if game.offline_catchup_active and (samples.size()==1 or (now-begin)%300000==0):
					durable=durable and FileAccess.get_sha256(ProjectSettings.globalize_path(game.save_path))==aged_hash
				prev=now
			ck(legal,"chronological non-skipped target across actual frames")
			ck(progress,"truthful actual elapsed progress at each frame")
			ck(durable,"old durable save untouched before final commit")
		var summary:Dictionary=game.offline_summary.duplicate(true)
		ck(not game.offline_catchup_active and summary.get("done",false) and summary.get("saved",false) and S.now_ms(game)==begin+minutes*60000 and game._activity_clock_error.is_empty(),"exact successful durable aged catchup "+mode)
		ck(FileAccess.get_sha256(ProjectSettings.globalize_path(base))==base_hash,"immutable original save unchanged "+mode)
		var delta:Dictionary=game._world_metrics()
		ck(int(summary["npc_fights"])==int(delta["fights"])-int(before["fights"]),"actual NPC participation summary "+mode)
		var active_receipts:Array=game.player.get("career_active_history",[]).filter(func(r):return r.get("receipt")==human_job+":dungeon" and r.get("kind")=="dungeon")
		ck(active_receipts.size()==1 and int(game.player.get("active_combat_totals",{}).get("battles",0))==1,"one exact active human combat receipt "+mode)
		ck(not game.activity_busy("player") and S.job(game,human_job).is_empty() and int(game.player.get("combat_stats_totals",{}).get("battles",0))>=1,"no duplicate or uncompleted player combat "+mode)
		print("HUMAN_RECEIPT ",JSON.stringify(active_receipts))

		var state:Dictionary=digests()
		if mode=="sync":expected=state
		else:
			for k in expected:ck(expected[k]==state.get(k),"canonical binary section parity "+str(k))
			ck(summary==summaries[0],"identical actual offline receipt/activity summary")
		summaries.append(summary)
		ck(game.load_game(false) and digests()==state,"exact canonical final durable reload "+mode)
		print("OFFLINE_FRAME ",JSON.stringify({"mode":mode,"tag":tag,"start_ms":begin,"end_ms":S.now_ms(game),"seq":game.activity_data["seq"],"pending":game.activity_data["jobs"].size(),"retained_receipts":game.activity_data["receipts"].size(),"metrics":delta,"summary":summary,"load_ms":load_ms,"frames":timing(samples),"final_commit_frame_ms":final_ms}))
		print("STATE ",JSON.stringify(state))
	stop()
