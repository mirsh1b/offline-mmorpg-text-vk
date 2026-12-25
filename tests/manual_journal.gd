extends SceneTree
# Durable per-turn journal avoids rewriting all NPCs on every tactical click.
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if ok: print("PASS ",message)
	else:
		push_error("FAIL "+message)
		failures+=1

func _run() -> void:
	var game:Node = root.get_node("Game")
	game.set_process(false)
	game.save_path="user://manual_journal_test.save"
	if FileAccess.file_exists(game.save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	game.reset_game()
	check(bool(game.create_character("Дозорный",0,"warrior","Журнал хода","f2p",5193781).get("saved",false)),"durable base world")
	var base_gold:int=game.player["gold"]
	var begin:Dictionary=game.player_dungeon(0,1,true)
	check(bool(begin.get("ok",false)) and not game.manual_pending.is_empty(),"real encounter begins")
	var base:Dictionary=game._read_save_data(game.save_path)
	check(int(base["manual_pending"]["revision"])==0,"full state committed at start")
	var choice:Dictionary=game.manual_state()["choice"]
	var begin_ms:=Time.get_ticks_msec()
	var step:Dictionary=game.manual_step(int(choice["recommended_target"]),str(choice["recommended_skill"]))
	var elapsed:=Time.get_ticks_msec()-begin_ms
	check(bool(step.get("ok",false)) and not game.manual_pending.is_empty(),"real unfinished choice")
	var live:Dictionary=game.manual_pending.duplicate(true)
	var player_before:Dictionary=game.player.duplicate(true)
	base=game._read_save_data(game.save_path)
	check(int(base["manual_pending"]["revision"])==0 and int(live["revision"])==1,"full NPC checkpoint not serialized per turn")
	var journal_path:String=game.save_path+".manual"
	var f:=FileAccess.open(journal_path,FileAccess.READ)
	var journal_bytes:=f.get_buffer(f.get_length())
	var journal_size:=journal_bytes.size()
	f=null
	print("JOURNAL bytes=",journal_size," decision_ms=",elapsed)
	# Simulate a process crash immediately after the decision. No explicit
	# world save is allowed here, so only the atomic turn journal can restore it.
	game.manual_pending.clear()
	check(game.load_game(false),"load old full checkpoint")
	check(game.manual_pending==live and game.player==player_before and int(game.player["gold"])==base_gold,"newest decision/session RNG restored exactly")
	var before_invalid:Dictionary=game.manual_pending.duplicate(true)
	check(not bool(game.manual_step(99999,"bad_skill").get("ok",false)) and game.manual_pending==before_invalid,"invalid decision unchanged")
	var completed:Dictionary=game.manual_auto()
	check(bool(completed.get("ok",false)) and game.manual_pending.is_empty(),"actual final settlement")
	check(not FileAccess.file_exists(journal_path),"settled durable battle clears journal")
	var final_actor:Dictionary=game.player.duplicate(true)
	# A crash just after final commit but before journal cleanup is harmless.
	f=FileAccess.open(journal_path,FileAccess.WRITE)
	f.store_buffer(journal_bytes)
	f=null
	check(game.load_game(false) and game.manual_pending.is_empty() and game.player==final_actor,"stale journal cannot replay a settled battle")
	check(not bool(game.manual_auto().get("ok",false)) and game.player==final_actor,"no duplicate reward")
	game.save_enabled=false
	print("MANUAL JOURNAL FAILURES=",failures)
	quit(0 if failures==0 else 1)
