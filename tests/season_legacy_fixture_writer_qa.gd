extends SceneTree
## Run only under immutable recovered beta.2 source (pre-tournament).
## This writes a dedicated QA save, not a reconstruction of user data.
var game:Node
func _initialize()->void:_run.call_deferred()
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false;game.activity_worker_count=1
	if game.has_method("tournament_view") or int(game.season_days)!=7:
		push_error("Not the genuine pre-tournament 7-day Game.");quit(1);return
	var path:String=""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fixture-path="):path=arg.trim_prefix("--fixture-path=")
	if path.is_empty():quit(1);return
	game.save_path=path
	if not game.create_character("Legacy QA",0,"warrior","QA legacy7","f2p",991736).get("ok",false):quit(1);return
	var advanced:Dictionary=game.activity_process_due_until(360*60000)
	if not advanced.get("ok",false):quit(1);return
	game.save_enabled=true
	if not game.save_game():quit(1);return
	var saved:Dictionary=game._read_save_data(path)
	var ok:bool=saved["season_days"]==7 and int(saved["season_state"]["end"])==7*1440 and not saved.has("season_tournaments") and not saved["season_state"].has("calendar_epoch") and saved["npcs"].size()==1000
	print("GENUINE LEGACY7 QA fixture_ok=",ok," season_days=",saved["season_days"]," actors=",saved["npcs"].size())
	quit(0 if ok else 1)
