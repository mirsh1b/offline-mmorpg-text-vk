extends SceneTree
## Source-only compatibility regression preserves exact legacy pack rollback.
var game:Node
var opened:Array=[]
var notes:Array=[]
var failures=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	if not ok:failures+=1;push_error("FAIL "+msg)
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false
	check(not game.activity_scheduler_enabled(),"explicit source-only legacy compatibility gate")
	game.pack_opened.connect(func(items):opened.append(items.duplicate(true)))
	game.notice.connect(func(msg):notes.append(msg))
	game.save_enabled=false
	game.save_path="user://activity_legacy_pack_%d.save"%OS.get_process_id()
	game.reset_game()
	check(game.create_character("Legacy",0,"warrior","QA","f2p",927431).get("ok",false),"actual legacy-compatible world")
	game.save_enabled=true
	check(game.buy_pack("normal",1).get("ok",false),"real legacy paid key")
	var legacy_actor:Dictionary=game.player.duplicate(true);var legacy_rng:int=game.rng.state;var legacy_events:Array=game.events.duplicate(true);var legacy_drops:Array=game.rare_drops.duplicate(true)
	opened.clear();notes.clear();game.save_path="user://missing-legacy-pack-%d/fail.save"%OS.get_process_id()
	check(not game.open_pack("normal",1).get("ok",false) and opened.is_empty() and game.player==legacy_actor and game.rng.state==legacy_rng and game.events==legacy_events and game.rare_drops==legacy_drops,"legacy paid pack write failure rolls back actor RNG and notices exactly")
	game.save_enabled=false
	print("LEGACY PACK SAVE QA failures=",failures)
	quit(failures)
