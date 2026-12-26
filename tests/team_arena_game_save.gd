extends SceneTree
## Production Game transaction, actual 2v2 defense and 5v5 manual journal.
## Fixtures set time/schedule only to reach the intended legitimate match.
const Arena=preload("res://scripts/team_arena.gd")
const Combat=preload("res://scripts/combat.gd")
const SaveWorker=preload("res://scripts/save_worker.gd")
var game:Node
var checks:=0
var failures:=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg)
func _fixture(a:Dictionary)->void:
	a["online"]=true;a["break_until"]=0.0;a["energy"]=100.0;a["energy_time"]=game.time_min
	a["session_end"]=game.time_min+1000
	var schedule:Dictionary=a.get("schedule",{}).duplicate(true)
	schedule["windows"]=[{"start":0.0,"duration":1440.0}];schedule["week_mask"]=127;schedule["week_version"]=2;schedule["active_days"]=7
	a["schedule"]=schedule
func _pair(size:int)->Array:
	var a:Dictionary=game.team_arena_create(size,"Game QA left %d"%size)
	check(a.get("ok",false),"actual player creates team")
	for i in range(size-1):check(game.team_arena_recruit(size,str(game.npcs[i]["id"])).get("ok",false),"actual player recruits member")
	var leader:Dictionary=game.npcs[size*2-2]
	var b:Dictionary=Arena.create(game,leader,size,"Game QA right %d"%size)
	check(b.get("ok",false),"real NPC rival creates team")
	for i in range(size-1,size*2-2):check(Arena.recruit(game,leader,size,str(game.npcs[i]["id"])).get("ok",false),"real NPC recruits member")
	return [str(a.get("team_id","")),str(b.get("team_id",""))]
func _rows(size:int,id:String)->Dictionary:return game.team_arena_data["teams"][str(size)][id]
func _receipts(actor:Dictionary,receipt:String)->int:
	var n:=0
	for row in actor.get("combat_stats_history",[]):
		if row.get("receipt","")==receipt:n+=1
	return n
func _verify_settlement(size:int,ids:Array,result:Dictionary)->void:
	check(result.get("ok",false) and result.get("kind","")==Arena.kind(size) and result.get("contributions",{}).size()==size*2,"same actual Combat team engine")
	if not result.get("ok",false):return
	var l:=_rows(size,ids[0]);var r:=_rows(size,ids[1]);var x:Dictionary=l["history"][-1];var y:Dictionary=r["history"][-1]
	check(int(l["rating"])+int(r["rating"])==2000 and x["receipt"]==y["receipt"] and x["won"]!=y["won"] and x["delta"]==-y["delta"],"zero sum rating and mirrored actual result")
	for id in x["members"]+x["opponents"]:check(_receipts(game.get_actor(id),str(result["receipt"]))==1,"exact one career receipt for "+str(id))
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false
	game.save_path="user://team_arena_game_%d.save"%OS.get_process_id()
	check(game.create_character("Arena Game QA",0,"warrior","QA arena","f2p",549813).get("ok",false),"new actual world")
	game.set_speed(0);game.time_min=1440.0
	_fixture(game.player)
	for i in 10:_fixture(game.npcs[i])
	var solo:Array=[game.player["rating"],game.player["wins"],game.player["losses"]]
	check(not game.team_arena_create(3,"bad").get("ok",false),"3v3 not supported")
	var ids2:=_pair(2);var l2:=_rows(2,ids2[0]);var r2:=_rows(2,ids2[1])
	check(Arena.approve_defense(game,game.npcs[2],2,r2["members"],["front","back"]).get("ok",false),"NPC approved real defense")
	for id in r2["members"]:game.get_actor(id)["online"]=false
	var defender:Dictionary=game.get_actor(r2["members"][0]);var defense_before:Array=[game.energy_of(defender),defender["gold"]]
	game.save_enabled=true
	var result2:Dictionary=game.team_arena_match(2,ids2[1],false,true)
	_verify_settlement(2,ids2,result2)
	check(game.last_action.get("kind","")=="team_arena_2v2" and game.last_battle.get("receipt","")==result2.get("receipt",""),"real active battle presentation")
	check([game.energy_of(defender),defender["gold"]]==defense_before,"offline defender no forced energy or reward")
	check(not game.repeat_battle().get("ok",false),"repeat cooldown atomically rejects")
	check([game.player["rating"],game.player["wins"],game.player["losses"]]==solo,"solo rating untouched")
	# Next legitimate common schedule window for the separate 5v5 ladder.
	game.save_enabled=false;game.time_min=1500.0;_fixture(game.player)
	for i in 10:_fixture(game.npcs[i])
	var ids5:=_pair(5);var l5:=_rows(5,ids5[0]);var r5:=_rows(5,ids5[1])
	check(game.team_arena_schedule(5,18,20).get("ok",false) and l5["schedule"]["approved"],"agreed player schedule persisted")
	check(Arena.schedule(game,game.npcs[8],5,18,20).get("ok",false) and r5["schedule"]["approved"],"agreed NPC schedule")
	check(game.team_arena_approve_defense(5,l5["members"],["auto","front","back","auto","front"]).get("ok",false),"defense approval")
	game.save_enabled=true
	var prepared:Dictionary=game.team_arena_match(5,ids5[1],true,false)
	check(prepared.get("ok",false) and prepared.get("manual",false) and not game.manual_pending.is_empty(),"real Game pending 5v5")
	if game.manual_pending.is_empty():game.save_enabled=false;quit(1);return
	var initial:Dictionary=game.manual_pending.duplicate(true);var reserved:Dictionary=game.team_arena_data.duplicate(true)
	var choice:Dictionary=game.manual_state().get("choice",{})
	check(choice.has("recommended_target") and choice.has("recommended_skill"),"manual choice actual engine")
	if choice.has("recommended_target"):
		check(game.manual_step(int(choice["recommended_target"]),str(choice["recommended_skill"])).get("ok",false),"real manual action")
	check(not game.manual_pending.is_empty() and int(game.manual_pending.get("revision",0))>int(initial.get("revision",0)),"actual unfinished revision")
	check(FileAccess.file_exists(game.save_path+".manual"),"real atomic journal file")
	var pending_after:Dictionary=game.manual_pending.duplicate(true);var player_after:Dictionary=game.player.duplicate(true);var npcs_after:Array=game.npcs.duplicate(true)
	check(game.load_game(false),"load actual main save plus journal")
	print("RESUME pending=",game.manual_pending==pending_after," arena=",game.team_arena_data==reserved," player=",game.player==player_after," npcs=",game.npcs==npcs_after)
	if game.player!=player_after:
		for k in game.player.keys():
			if game.player[k]!=player_after.get(k):print("PLAYER DIFF ",k)
	if game.npcs!=npcs_after:
		for j in game.npcs.size():
			if game.npcs[j]!=npcs_after[j]:
				for k in game.npcs[j].keys():
					if game.npcs[j][k]!=npcs_after[j].get(k):print("NPC DIFF ",j," ",k)
				break
	check(game.manual_pending==pending_after and game.team_arena_data==reserved and game.player==player_after and game.npcs==npcs_after,"exact resumed encounter/team/1000 actors")
	check(not game.team_arena_leave(5).get("ok",false),"locked roster cannot mutate during pending")
	var result5:Dictionary=game.manual_auto();_verify_settlement(5,ids5,result5)
	check(game.manual_pending.is_empty() and not FileAccess.file_exists(game.save_path+".manual"),"one settlement clears journal")
	check(not game.manual_auto().get("ok",false),"duplicate finish rejected")
	var snapshot:Dictionary=game.team_arena_data.duplicate(true);var actual_player:Dictionary=game.player.duplicate(true)
	check(game.load_game(false) and game.team_arena_data==snapshot and game.player==actual_player,"persisted ladder, receipts, schedule/defense exact after reload")
	# Corrupt only a QA-copy save; loading it must reject before mutating live state.
	var good_path:String=game.save_path;var bad_path:String=good_path+".bad"
	var corrupt:Dictionary=game._capture_save_state().duplicate(true);corrupt["team_arena_data"]["teams"]["5"][ids5[0]]["members"][0]="ghost"
	check(SaveWorker.write_blob(corrupt,ProjectSettings.globalize_path(bad_path)).get("ok",false),"write isolated corrupt fixture")
	game.save_path=bad_path;check(not game.load_game(false) and game.team_arena_data==snapshot and game.player==actual_player,"bad roster rejected atomically")
	game.save_path=good_path;game.save_enabled=false
	print("TEAM GAME SAVE QA checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
