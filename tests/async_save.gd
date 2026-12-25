extends SceneTree
# Background save coalescing, sync transaction precedence, stale-worker cleanup.
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if ok:
		print("PASS ",message)
	else:
		push_error("FAIL "+message)
		failures += 1

func _wait_for_save(game: Node) -> void:
	var deadline := Time.get_ticks_msec()+30000
	while game._autosave_thread!=null and Time.get_ticks_msec()<deadline:
		game._poll_autosave()
		await process_frame
	check(game._autosave_thread==null,"worker completed and joined")

func _run() -> void:
	var game:Node=root.get_node("Game")
	game.set_process(false)
	game.save_path="user://async_save_test.save"
	if FileAccess.file_exists(game.save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	game.reset_game()
	check(bool(game.create_character("Дозорный",0,"mage","Тест потока","f2p",347219).get("saved",false)),"baseline durable save")
	game.advance_minutes(1,false)
	check(game.request_save(),"first immutable background snapshot")
	game.advance_minutes(1,false)
	check(game.request_save(),"coalesce newer dirty world while worker active")
	var latest_time:float=game.time_min
	var latest_state: Array=game.npcs.duplicate(true)
	var latest_rng:int=game.rng.state
	await _wait_for_save(game)
	var saved:Dictionary=game._read_save_data(game.save_path)
	check(float(saved["time_min"])==latest_time and saved["npcs"]==latest_state and int(saved["rng_state"])==latest_rng,"latest coalesced world and RNG persisted")
	game.advance_minutes(1,false)
	check(game.request_save(),"older async snapshot running")
	game.advance_minutes(1,false)
	check(game.save_game(),"newer synchronous transaction committed")
	var committed_time:float=game.time_min
	var committed_rng:int=game.rng.state
	await _wait_for_save(game)
	saved=game._read_save_data(game.save_path)
	check(float(saved["time_min"])==committed_time and int(saved["rng_state"])==committed_rng,"stale worker cannot overwrite newer synchronous world")
	check(game.load_game(false),"load after background save and sync race")
	game.advance_minutes(1,false)
	check(game.request_save(),"worker active during explicit reset")
	var old_path:String=game.save_path
	game.reset_game()
	check(game._autosave_thread==null and not FileAccess.file_exists(old_path) and game.player.is_empty(),"reset joined worker without resurrecting deleted world")
	game.save_enabled=false
	print("ASYNC SAVE FAILURES=",failures)
	quit(0 if failures==0 else 1)
