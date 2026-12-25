extends SceneTree
const Party=preload("res://scripts/parties.gd")
var failures:=0
func _initialize()->void:call_deferred("_run")
func check(condition:bool,label:String)->void:
	if condition:print("PASS ",label)
	else:push_error("FAIL "+label);failures+=1
func _run()->void:
	var game:Node=root.get_node("Game")
	game.set_process(false);game.save_path="user://party_game_transaction.save"
	for suffix in ["",".manual"]:
		if FileAccess.file_exists(game.save_path+suffix):DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path+suffix))
	game.reset_game()
	check(game.create_character("Ратник",0,"warrior","Тест группы","f2p",883723).get("ok",false),"new world")
	check(game.set_combat_formation("back").get("ok",false) and game.player.get("combat_formation") == "back", "valid real formation preference")
	check(not game.set_combat_formation("not-a-position").get("ok",false), "invalid position rejected")
	check(game.party_create("Искатели",true,3).get("ok",false),"actual open party")
	check(game.party_set_goal(0,1,"normal",3,true).get("ok",false),"actual goal")
	var pid:=str(game.player.get("party_id",""));var ids:Array=["player"]
	for npc in game.npcs:
		if ids.size()==3:break
		npc["online"]=true;npc["energy"]=100.0;npc["energy_time"]=game.time_min
		if game.party_invite(str(npc["id"])).get("ok",false) and Party.respond_invite(game,npc,pid,true).get("ok",false):ids.append(str(npc["id"]))
	check(ids.size()==3 and Party.members(game,pid).size()==3,"two real invited NPCs accepted roster")
	if ids.size()!=3:quit(1);return
	check(not game.party_invite(ids[1]).get("ok",false),"no duplicate member")
	var before:Dictionary={}
	for id in ids:
		var a:Dictionary=game.get_actor(id);before[id]={"gold":a["gold"],"xp":a["xp"],"crystals":a["crystals"]}
	var started:Dictionary=game.party_dungeon(0,1,true,"normal",ids)
	check(started.get("ok",false) and not game.manual_pending.is_empty(),"true group manual battle starts")
	if game.manual_pending.is_empty():print(started);quit(1);return
	var ctx:Dictionary=game.manual_pending["context"].duplicate(true)
	var state:Dictionary=game.manual_state()
	check(state["units"].size()>=5,"real multiunit encounter")
	check(not game.party_leave().get("ok",false) and not game.player_dungeon(0,1).get("ok",false),"no concurrent actions")
	check(not game.set_combat_formation("front").get("ok",false) and game.player.get("combat_formation") == "back", "pending battle formation locked")
	for id in ids:
		var a:Dictionary=game.get_actor(id)
		check(game.energy_of(a)==85 and a["gold"]==before[id]["gold"],"one energy reservation, no early rewards")
	var choice:Dictionary=state.get("choice",{})
	if choice.get("waiting",false):game.manual_step(int(choice["recommended_target"]),str(choice["recommended_skill"]))
	if not game.manual_pending.is_empty():
		var pending:Dictionary=game.manual_pending.duplicate(true)
		check(game.load_game(false),"reload durable world and step journal")
		check(game.manual_pending==pending and Party.get_party(game,pid)["pending_battle"]==ctx["nonce"],"actual group session and receipt preserved")
	var result:Dictionary=game.manual_auto() if not game.manual_pending.is_empty() else game.last_battle
	check(result.get("ok",false) and result.get("kind","")=="party_dungeon" and game.manual_pending.is_empty(),"actual settled fight")
	var p:Dictionary=Party.get_party(game,pid)
	check(p.get("fights",0)==1 and p.get("pending_battle","")=="","one group receipt")
	check(result.get("individual_rewards",{}).size()==3,"independent member reward ledgers")
	var won:bool=result.get("won",false)
	for id in ids:
		var a:Dictionary=game.get_actor(id);var reward:Dictionary=result.get("individual_rewards",{}).get(id,{})
		if won:
			check(int(a["gold"])==int(before[id]["gold"])+int(reward.get("gold",0)) and int(a["progress"].get("0",0))>=1,"real member gold and shared progress")
			check(int(a["crystals"])==int(before[id]["crystals"])+int(reward.get("crystals",0)),"real member crystals")
		else:check(a["gold"]==before[id]["gold"],"loss no reward")
		check(a.get("combat_stats_totals",{}).get("battles",0)==1,"exact one group report per member")
	check(not Party.finish_manual(game,ctx,result).get("ok",false),"double group settlement rejected")
	check(game.save_game() and game.load_game(false),"settled roster and save persisted")
	check(Party.get_party(game,pid)["fights"]==1,"no duplicate after reload")
	check(game.player.get("combat_formation") == "back", "formation saved and restored")
	game.save_enabled=false
	print("PARTY GAME TRANSACTION failures=",failures," won=",won)
	quit(0 if failures==0 else 1)
