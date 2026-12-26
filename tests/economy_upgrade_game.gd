extends SceneTree
## Actual game transaction with risky paid failure, persisted RNG, and atomic
## rollback if the dedicated test save destination is unwritable.
const Economy=preload("res://scripts/economy.gd")
var checks:=0
var failures:=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg)
func _run()->void:
	var game:Node=root.get_node("Game");game.set_process(false);game.save_enabled=false
	game.save_path="user://upgrade_game_qa_%d.save"%OS.get_process_id()
	check(game.create_character("QA заточка",0,"warrior","QA","f2p",473829).get("ok",false),"actual world")
	game.set_speed(0);game.player["gold"]=10000000 # explicit QA treasury fixture
	var id:String=str(game.player["equipment"]["weapon"]["id"])
	for n in range(1,4):
		var state:int=game.rng.state;var cost:=Economy.upgrade_cost(game.player["equipment"]["weapon"]);var gold:int=game.player["gold"]
		var actual:Dictionary=game.upgrade(id)
		check(actual.get("ok",false) and actual.get("upgraded",false) and int(actual["rank_after"])==n and int(game.player["gold"])==gold-cost and game.rng.state==state,"safe real paid +%d no RNG"%n)
	# Select an actual random state with predicted failed +4 draw for this
	# deterministic QA fixture only. The production transaction consumes it.
	var probe:=RandomNumberGenerator.new();probe.seed=game.rng.seed;probe.state=game.rng.state
	var found:=false;var fail_state:=0;var after_state:=0
	for _i in 10000:
		var before:=probe.state
		if probe.randf()>=Economy.upgrade_chance(game.player["equipment"]["weapon"]):
			fail_state=before;after_state=probe.state;found=true;break
	check(found,"actual failing random draw chosen for QA")
	if not found:quit(1);return
	game.rng.state=fail_state;game.save_enabled=true
	check(game.save_game(),"durable baseline")
	var weapon:Dictionary=game.player["equipment"]["weapon"].duplicate(true);var gold_before:int=game.player["gold"];var price:=Economy.upgrade_cost(weapon)
	var res:Dictionary=game.upgrade(id)
	check(res.get("ok",false) and not res.get("upgraded",true) and int(res["rank_before"])==3 and int(res["rank_after"])==3 and int(res["cost"])==price,"paid failure completed with accurate receipt")
	check(game.player["equipment"]["weapon"]==weapon and int(game.player["gold"])==gold_before-price and game.rng.state==after_state,"exact retained item, one debit, one RNG draw")
	var player_after:Dictionary=game.player.duplicate(true)
	check(game.load_game(false) and game.player==player_after and game.rng.state==after_state,"reload cannot reroll paid failed attempt")
	var old_path:String=game.save_path;var before_rollback:Dictionary=game.player.duplicate(true);var rollback_rng:int=game.rng.state
	# A nonexistent parent in this isolated data dir cannot accept the atomic temp.
	game.save_path="user://missing-dir-%d/save.invalid"%OS.get_process_id()
	check(not game.upgrade(id).get("ok",false),"unwritable save rejects paid attempt")
	check(game.player==before_rollback and game.rng.state==rollback_rng,"save failure atomically restores actor and RNG")
	game.save_path=old_path;check(game.load_game(false) and game.player==before_rollback and game.rng.state==rollback_rng,"prior durable record unaffected")
	var old:Dictionary=game.player.duplicate(true);var state:int=game.rng.state
	check(not game.upgrade("foreign-id").get("ok",false) and game.player==old and game.rng.state==state,"invalid item not charged")
	game.save_enabled=false
	print("UPGRADE GAME QA checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
