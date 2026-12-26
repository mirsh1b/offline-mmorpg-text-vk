extends SceneTree
## Actual tester regressions: paid pack completion save failure, and offline
## NPC team matches counted by authoritative receipt participation.
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Arena=preload("res://scripts/team_arena.gd")
var game:Node
var checks=0
var failures=0
var opened:Array=[]
var notes:Array=[]
var completions:Array=[]
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg)
func _advance(ms:int)->bool:
	var r:Dictionary=game.activity_process_due_until(ms)
	check(r.get("ok",false),"actual due boundary %d: %s"%[ms,r.get("error","")])
	return bool(r.get("ok",false))
func _end(id:String)->int:return int(Scheduler.job(game,id).get("end_ms",-1))
func _action(ticket:Dictionary,msg:String)->bool:
	check(ticket.get("ok",false) and ticket.get("pending",false) and ticket.has("job_id"),msg+" pending")
	return ticket.get("ok",false) and ticket.has("job_id") and _advance(_end(ticket["job_id"]))
func _actual_stats()->int:
	var sum:int=0
	for actor in game.npcs:sum+=int(actor.get("combat_stats_totals",{}).get("battles",0))
	return sum
func _team_id(actor:Dictionary)->String:return str(game.team_arena_data["membership"]["2"].get(str(actor["id"]),""))
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false;game.activity_worker_count=1
	game.save_path="user://activity_offline_pack_%d.save"%OS.get_process_id()
	check(game.create_character("Резерв",0,"archer","QA","f2p",927431).get("ok",false),"actual 1000 NPC baseline")
	game.pack_opened.connect(func(items):opened.append(items.duplicate(true)))
	game.notice.connect(func(msg):notes.append(msg))
	game.activity_completed.connect(func(outcome):completions.append(outcome.duplicate(true)))
	game.save_enabled=true
	_action(game.buy_pack("normal",1),"actual paid key purchase")
	var real_path:String=game.save_path;var before:Dictionary=game.player.duplicate(true);var jobs:Dictionary=game.activity_data.duplicate(true)
	game.save_path="user://missing-pack-%d/fail.save"%OS.get_process_id()
	check(not game.open_pack("normal",1).get("ok",false) and game.player==before and game.activity_data==jobs and opened.is_empty(),"failed reservation save rolls back exact paid key")
	game.save_path=real_path
	var t:Dictionary=game.open_pack("normal",1)
	check(t.get("ok",false) and t.get("pending",false) and opened.is_empty(),"actual paid pack reserved, no early success")
	if not t.get("ok",false):quit(1);return
	var id:String=t["job_id"];var end:int=_end(id)
	game.save_path="user://missing-pack-%d/fail.save"%OS.get_process_id();notes.clear();completions.clear()
	check(_advance(end),"actual paid pack completion attempted")
	print("PACK EXPECTED UNWRITABLE SAVE opened=",opened.size()," notices=",notes)
	check(opened.is_empty() and completions.is_empty() and not notes.is_empty() and str(notes[-1]).contains("сохран"),"no pack success or success notice before durable commit")
	check(game.activity_status().get("pending_save",false) and not game.buy_gear("weapon").get("ok",false),"new active requests blocked until result is durable")
	var final:Dictionary=game.player.duplicate(true)
	game.save_path=real_path;notes.clear();opened.clear()
	check(game.load_game(false) and Scheduler.job(game,id).get("status")=="timed","durable old exact held receipt remains pending after failed completion write")
	check(_advance(end) and game.player==final and opened.size()==1 and completions.size()==1 and completions[0].get("durable",false),"restart resolves exact same paid pack only once and durable presentation")
	check(_advance(end) and opened.size()==1 and game.player==final,"no duplicate pack payout after durable save")
	# Recover within the live session too, without reopening the world.
	_action(game.buy_pack("normal",1),"second actual paid key purchase")
	var second:Dictionary=game.open_pack("normal",1)
	check(second.get("ok",false),"next real pack reserved")
	if not second.get("ok",false):quit(1);return
	check(not game.activity_status().get("active",{}).has("result"),"read-only activity status exposes no future loot")
	opened.clear();completions.clear();game.save_path="user://missing-pack-%d/fail.save"%OS.get_process_id()
	check(_advance(_end(second["job_id"])) and opened.is_empty() and completions.is_empty(),"second failed write suppresses every success signal")
	var spent:Dictionary=game.player.duplicate(true)
	game.save_path=real_path
	check(game.save_game() and opened.size()==1 and completions.size()==1 and completions[0].get("durable",false) and not game.activity_status().get("pending_save",false),"successful subsequent save emits one deferred durable outcome")
	check(game.save_game() and opened.size()==1 and game.player==spent,"no duplicate presentation or payout on another save")
	# Actual NPC-v-NPC ranked duo during real offline catch-up. Fixture actor
	# online schedule is explicit; no fantasy participants, no result grants.
	game.save_enabled=false
	for a in game.npcs:
		a["next_action"]=game.time_min+120.0
	for i in 4:
		var a:Dictionary=game.npcs[i];a["online"]=true;a["energy"]=100.0;a["energy_time"]=game.time_min;a["session_end"]=game.time_min+120.0;a["break_until"]=0.0
		Scheduler.transition_presence(game,str(a["id"]),true)
	_action(Arena.create(game,game.npcs[0],2,"QA Offline Alpha"),"actual NPC duo A")
	_action(Arena.recruit(game,game.npcs[0],2,str(game.npcs[1]["id"])),"actual NPC recruit A")
	_action(Arena.create(game,game.npcs[2],2,"QA Offline Beta"),"actual NPC duo B")
	_action(Arena.recruit(game,game.npcs[2],2,str(game.npcs[3]["id"])),"actual NPC recruit B")
	var a_id:=_team_id(game.npcs[0]);var b_id:=_team_id(game.npcs[2])
	var prior:int=_actual_stats()
	var match_start:Dictionary=Arena.run_match(game,game.npcs[0],2,b_id,false)
	check(match_start.get("ok",false) and match_start.has("job_id"),"actual NPC team battle pending before logout")
	if not match_start.get("ok",false):quit(1);return
	game.save_enabled=true
	check(game.save_game(Time.get_unix_time_from_system()-61.0) and game.load_game(true,false),"actual one-minute offline catch-up from pending save")
	var after:int=_actual_stats();var left:Dictionary=game.team_arena_data["teams"]["2"][a_id]
	print("OFFLINE SUMMARY actual_participations=",after-prior," reported=",game.offline_summary.get("npc_fights")," matches=",left.get("matches"))
	check(int(left.get("matches",0))==1 and after-prior>=4,"real actual team receipts contributed four NPC stats")
	check(int(game.offline_summary.get("npc_fights",-1))==after-prior,"offline summary counts every authoritative NPC combat participation once")
	check(int(game.offline_summary.get("npc_combat_by_mode",{}).get("team_arena_2v2",0))==4 and int(game.offline_summary.get("npc_team_fights",0))>=4,"offline receipt mode breakdown actual four ranked duo participants")
	game.save_enabled=false
	print("ACTIVITY GAME OFFLINE/PACK QA checks=",checks," failures=",failures)
	quit(failures)
