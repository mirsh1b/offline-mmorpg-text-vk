extends SceneTree
# Test-only scenario readiness for the Windows battle screenshot; real actors,
# guild membership and team engine, no invented battle result.
func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var game:Node = root.get_node("Game")
	game.set_process(false)
	game.save_enabled=false
	game.save_path="user://qa_team_fixture.save"
	game.reset_game()
	game.create_character("Странник",2,"warrior","Рубеж · тестовый мир","f2p",5193781)
	game.claim_daily()
	for i in range(3):game.do_dungeon(game.player,0,1,false)
	game.advance_minutes(30,false)
	var result:Dictionary=game._qa_find_team_match(false)
	var initial: Array=result.get("initial_units",[])
	print("QA_REAL_TEAM ok=",result.get("ok")," kind=",result.get("kind")," units=",initial.size()," time=",game.time_min," error=",result.get("error",""))
	quit(0 if bool(result.get("ok",false)) and str(result.get("kind",""))=="guild_war" and initial.size()>=6 else 1)
