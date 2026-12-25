extends SceneTree
const Combat=preload("res://scripts/combat.gd")
const Party=preload("res://scripts/parties.gd")
var failures:=0
func _initialize()->void:call_deferred("_run")
func check(condition:bool,label:String)->void:
	if condition:print("PASS ",label)
	else:push_error("FAIL "+label);failures+=1
func _run()->void:
	var game:Node=root.get_node("Game")
	game.set_process(false)
	game.save_path="user://combat_stats_transaction.save"
	for suffix in ["",".manual"]:
		if FileAccess.file_exists(game.save_path+suffix):DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path+suffix))
	game.reset_game()
	check(game.create_character("Тактик",1,"assassin","Тест отчётов","f2p",882773).get("ok",false),"new world")
	var battle:Dictionary=game.player_dungeon(0,1,false)
	check(battle.get("ok",false),"actual auto battle")
	var report:Dictionary=battle.get("contributions",{}).get("player",{})
	check(report.has("damage_taken") and report.has("shield_absorbed") and report.has("turns") and report.has("crits"),"authoritative detailed counters")
	var totals:Dictionary=game.player.get("combat_stats_totals",{})
	var history:Array=game.player.get("combat_stats_history",[])
	check(int(totals.get("battles",0))==1 and history.size()==1,"one real settlement record")
	if history.is_empty():quit(1);return
	check(int(totals.get("damage",-1))==int(report.get("damage",-2)) and history[0].get("damage_taken",-1)==report.get("damage_taken",-2),"persistent counters exactly match actual result")
	check(game.player.get("combat_scoreboards",[]).size()==1,"full player board stored")
	var old:Dictionary=totals.duplicate(true)
	game.record_battle_stats(battle,"dungeon",str(history[0]["receipt"]))
	check(game.player["combat_stats_totals"]==old,"same result cannot duplicate stats")
	var copy:Dictionary=battle.duplicate(true);copy.erase("stats_recorded")
	game.record_battle_stats(copy,"dungeon",str(history[0]["receipt"]))
	check(game.player["combat_stats_totals"]==old,"same durable receipt cannot duplicate stats")
	# Next actual encounter, reserve/step/reload/auto (or forfeit if desired).
	var started:Dictionary=game.player_dungeon(0,1,true)
	check(started.get("ok",false),"manual battle begins")
	check(game.player["combat_stats_totals"]==old,"unfinished manual has no final stats")
	if not game.manual_pending.is_empty():
		var choice:Dictionary=game.manual_state()["choice"]
		game.manual_step(int(choice["recommended_target"]),str(choice["recommended_skill"]))
	if not game.manual_pending.is_empty():
		check(game.load_game(false),"manual journal restored")
		battle=game.manual_auto()
	else:battle=game.last_battle
	check(battle.get("ok",false),"actual manual result")
	check(int(game.player["combat_stats_totals"]["battles"])==2 and game.player["combat_stats_history"].size()==2,"exact second record")
	# Silent actual NPC encounter must produce the same real counters and history.
	var npc:Dictionary=game.npcs[0]
	var silent:Dictionary=game.do_dungeon(npc,0,1,false)
	check(silent.get("ok",false) and silent.get("events",[]).is_empty() and not silent.get("contributions",{}).is_empty(),"silent battle still authoritative")
	var npc_report:Dictionary=silent.get("contributions",{}).get(str(npc["id"]),{})
	check(npc.get("combat_stats_totals",{}).get("damage",-1)==npc_report.get("damage",-2),"silent NPC real recorded damage")
	var actual_damage:=0;var actual_taken:=0
	for row in battle.get("contributions",{}).values():
		actual_damage+=int(row.get("damage",0));actual_taken+=int(row.get("damage_taken",0))
	check(actual_damage==actual_taken,"actual HP damage conservation")
	var persisted:Dictionary=game.player["combat_stats_totals"].duplicate(true)
	var boards:Array=game.player["combat_scoreboards"].duplicate(true)
	check(game.save_game() and game.load_game(false),"actual stats FileAccess roundtrip")
	check(game.player["combat_stats_totals"]==persisted and game.player["combat_scoreboards"]==boards,"exact compact history + full board persistence")
	game.save_enabled=false
	print("COMBAT STATS TRANSACTION failures=",failures)
	quit(0 if failures==0 else 1)
