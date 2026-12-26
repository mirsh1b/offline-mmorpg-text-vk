extends SceneTree
## Linux headless multi-process regression; run ONLY in fresh isolated XDG.
## Orchestrator launches phases, uses marker files, and kills only its own
## test process after a published journal, or edits an isolated copy's bytes.
var failures:=0

func _initialize()->void:call_deferred("_run")
func check(ok:bool,label:String)->void:
	if ok:print("PASS ",label)
	else:push_error("FAIL "+label);failures+=1
func finish()->void:
	print("LEASE PROCESS FAILURES=",failures)
	quit(0 if failures==0 else 1)
func put(path:String,value:Variant)->bool:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f==null:return false
	f.store_var(value,false);f.flush();return f.get_error()==OK
func get_value(path:String)->Variant:
	var f:=FileAccess.open(path,FileAccess.READ)
	return null if f==null else f.get_var(false)
func await_file(path:String)->bool:
	var deadline:=Time.get_ticks_msec()+30000
	while not FileAccess.file_exists(path) and Time.get_ticks_msec()<deadline:
		await create_timer(.05).timeout
	return FileAccess.file_exists(path)

func _run()->void:
	var xdg:=OS.get_environment("XDG_DATA_HOME")
	if DisplayServer.get_name()!="headless" or xdg.is_empty() or not OS.get_user_data_dir().simplify_path().begins_with(xdg.simplify_path()+"/"):
		push_error("Explicit Linux isolated XDG is required.");quit(2);return
	var game:Node=root.get_node("Game");game.set_process(false)
	var args:=OS.get_cmdline_user_args()
	var phase:=str(args[0]) if not args.is_empty() else ""
	print("LEASE_PHASE ",phase," data=",OS.get_user_data_dir()," pid=",OS.get_process_id())
	if phase=="host":
		check(game.player.is_empty(),"clean host fixture")
		check(game.create_character("Lease host",0,"warrior","QA06 lease","f2p",5193781).get("saved",false),"host creates durable world")
		game.set_speed(0)
		check(game.save_game(),"host confirms initial save")
		var digest:=FileAccess.get_sha256(game.save_path)
		check(put("user://host.ready",digest),"publish host ready")
		if not await await_file("user://peer.done"):check(false,"peer completed");finish();return
		check(FileAccess.get_sha256(game.save_path)==digest,"blocked peer did not change disk")
		check(bool(get_value("user://peer.done")),"peer correctly refused")
		check(game.claim_daily().get("ok",false),"host can perform durable economy action")
		check(game._read_save_data(game.save_path)["player"]==game.player,"host reward actually committed")
		check(put("user://host.final",game.player.duplicate(true)),"host final evidence")
		finish();return
	if phase=="peer":
		var digest:=FileAccess.get_sha256(game.save_path)
		check(game.player.is_empty() and not game.save_load_error.is_empty(),"ordinary second process cannot load writable world")
		check(not bool(game.claim_daily().get("ok",false)) and not bool(game.open_pack("free",1).get("ok",false)),"second process cannot claim economy reward")
		game.reset_game(game.server_name)
		check(not game.save_game() and not game.request_save() and FileAccess.get_sha256(game.save_path)==digest,"reset/sync/async refused without altering writer's disk")
		check(not bool(game.create_character("Other",0,"mage","Other","f2p").get("ok",false)),"second process cannot recreate existing slot")
		put("user://peer.done",failures==0)
		finish();return
	if phase=="verify":
		check(game.player==get_value("user://host.final"),"next process opens exact host commit after lease release")
		check(not bool(game.claim_daily().get("ok",false)),"saved daily reward cannot replay")
		finish();return
	if phase=="crash":
		check(not game.player.is_empty(),"open existing clean fixture")
		check(game.player_dungeon(0,1,true).get("ok",false),"start genuine manual encounter")
		if game.manual_pending.is_empty():finish();return
		var choice:Dictionary=game.manual_state()["choice"]
		check(game.manual_step(int(choice["recommended_target"]),str(choice["recommended_skill"])).get("ok",false) and not game.manual_pending.is_empty(),"commit first real journal turn")
		check(put("user://crash.expected",{"player":game.player.duplicate(true),"pending":game.manual_pending.duplicate(true),"rng":game.rng.state}),"save test evidence only")
		check(put("user://crash.ready",failures==0),"publish crash-ready marker")
		# The external harness deliberately kills this exact test-owned process.
		await create_timer(30).timeout
		check(false,"orchestrator did not interrupt process");finish();return
	if phase=="crash-resume":
		var expected:Variant=get_value("user://crash.expected")
		check(expected is Dictionary and game.player==expected.get("player") and game.manual_pending==expected.get("pending") and game.rng.state==expected.get("rng"),"dead owner recovery resumes exact journal and world RNG")
		check(game.manual_auto().get("ok",false) and game.manual_pending.is_empty(),"recovered encounter settles once")
		check(not game.manual_auto().get("ok",false),"recovered reward cannot replay")
		finish();return
	if phase in ["tamper-sync","tamper-async"]:
		check(not game.player.is_empty(),"load isolated valid starting save")
		var old_digest:=FileAccess.get_sha256(game.save_path);var stamp:Array=game._file_stamp(game.save_path)
		if phase=="tamper-async":check(game.request_save(),"older async job began")
		check(put("user://tamper.ready",{"hash":old_digest,"stamp":stamp}),"publish external-change barrier")
		if not await await_file("user://tamper.done"):check(false,"tamper finished");finish();return
		var modified:=FileAccess.get_sha256(game.save_path)
		check(modified!=old_digest and game._file_stamp(game.save_path)==stamp,"external bytes changed with exact same size and mtime")
		if phase=="tamper-sync":check(not game.save_game(),"full synchronous commit rejects SHA mismatch despite same metadata")
		else:
			var deadline:=Time.get_ticks_msec()+30000
			while game._autosave_thread!=null and Time.get_ticks_msec()<deadline:
				game._poll_autosave();await process_frame
			check(game._autosave_thread==null and not game._save_conflict_path.is_empty(),"async commit joined and detects changed disk bytes")
		check(not game.save_game() and not game.request_save(),"subsequent commits fail closed")
		game.reset_game(game.server_name)
		check(FileAccess.get_sha256(game.save_path)==modified,"conflict/reset protected externally changed disk bytes")
		finish();return
	check(false,"unknown phase");finish()
