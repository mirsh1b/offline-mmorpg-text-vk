extends SceneTree
# Durable compressed format and backwards-compatible raw migration. Isolated XDG.
var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, message: String) -> void:
	if ok:
		print("PASS ",message)
	else:
		push_error("FAIL "+message)
		failures += 1

func _magic(path: String) -> String:
	var f := FileAccess.open(path,FileAccess.READ)
	return "" if f==null else f.get_buffer(4).get_string_from_ascii()

func _run() -> void:
	var game: Node=root.get_node("Game")
	game.set_process(false)
	game.save_path="user://format_test.save"
	if FileAccess.file_exists(game.save_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	game.reset_game()
	check(bool(game.create_character("Дозорный",0,"mage","Формат", "f2p", 374821).get("saved",false)),"first durable compressed save")
	check(_magic(game.save_path)=="GCPF","ZSTD container magic")
	game.advance_minutes(20,false)
	check(game.save_game(),"replace existing compressed file")
	var saved: Dictionary=game._read_save_data(game.save_path)
	var expected: Array=game.npcs.duplicate(true)
	var expected_rng: int=game.rng.state
	check(game.load_game(false) and game.npcs==expected and game.rng.state==expected_rng,"round-trip compressed world and RNG")
	var raw_path: String="user://format_raw_legacy.save"
	var raw:=FileAccess.open(raw_path,FileAccess.WRITE)
	raw.store_var(saved,false)
	raw=null
	game.save_path=raw_path
	check(game.load_game(false) and game.npcs==expected and game.rng.state==expected_rng,"legacy raw variant read compatible")
	check(game.save_game() and _magic(raw_path)=="GCPF","raw save migrates atomically to compressed")
	var damaged_path: String="user://format_damaged_test.save"
	var damaged: Dictionary=saved.duplicate(true)
	damaged["npcs"][0]["id"]=damaged["npcs"][1]["id"]
	raw=FileAccess.open(damaged_path,FileAccess.WRITE)
	raw.store_var(damaged,false)
	raw=null
	game.save_path=damaged_path
	check(not game.load_game(false) and game.npcs==expected,"duplicate NPC identity rejected before replacing live state")
	game.player={}
	check(not bool(game.create_character("Новый",0,"mage","Нельзя перезаписать","f2p").get("ok",false)),"existing unreadable save cannot be overwritten")
	check(_magic(damaged_path)!="GCPF","damaged original left untouched")
	game.save_enabled=false
	print("SAVE FORMAT FAILURES=",failures)
	quit(0 if failures==0 else 1)
