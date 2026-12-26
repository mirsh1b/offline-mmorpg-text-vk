extends SceneTree
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Economy=preload("res://scripts/economy.gd")
const ActiveCareer=preload("res://scripts/activity_career_history.gd")
var game:Node
var checks=0
var failures=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg)
func _advance(ms:int)->bool:
	var r:Dictionary=game.activity_process_due_until(ms)
	check(r.get("ok",false),"actual due boundary %d: %s"%[ms,r.get("error","")])
	return bool(r.get("ok",false))
func _end(id:String)->int:
	return int(Scheduler.job(game,id).get("end_ms",-1))
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false
	game.activity_worker_count=1
	game.save_path="user://activity_economy_rest_qa.save";game.reset_game()
	check(game.create_character("Резерв",0,"archer","Время экономики","f2p",927431).get("ok",false),"create real 1000 NPC world")
	game.save_enabled=true
	var before:Dictionary=game.player.duplicate(true);var gold=int(before["gold"])
	var started:Dictionary=game.buy_gear("weapon")
	check(started.get("ok",false) and started.get("pending",false),"real public shop request reserves canonical action")
	if not started.get("ok",false):quit(1);return
	var id:String=started["job_id"];var end:int=_end(id)
	var reserved:Dictionary=game.player.duplicate(true)
	check(int(reserved["gold"])<gold and reserved["inventory"]==before["inventory"] and game.activity_busy("player"),"prepaid gold only, no early item")
	check(not game.equip(str(before["equipment"]["weapon"].get("id",""))).get("ok",false),"busy actor cannot change gear")
	check(_advance(end-1) and game.player["inventory"]==before["inventory"],"not a single millisecond early")
	var rng_state:int=game.rng.state;var data:Dictionary=game.activity_data.duplicate(true)
	check(game.save_game() and game.load_game(false) and game.activity_data==data and game.player==reserved and game.rng.state==rng_state,"real v4 held input save/reload exact")
	check(_advance(end) and game.player["inventory"].size()==before["inventory"].size()+1 and int(game.player["gold"])==int(reserved["gold"]) and not game.activity_busy("player"),"same due purchase exact once and no second debit")
	check(game.last_battle.is_empty(),"shop completion never masquerades as battle")
	var settled:Dictionary=game.player.duplicate(true)
	check(_advance(end) and game.player==settled,"duplicate due does not recreate gear")
	# Actual player rest/sleep through public Game wrappers; game-clock only.
	game.player["energy"]=40.0;game.player["energy_time"]=game.time_min
	var rest:Dictionary=game.rest_player(5)
	check(rest.get("ok",false) and game.player_resting and game.activity_busy("player"),"short rest becomes visible occupied pending activity")
	if not rest.get("ok",false):quit(1);return
	var rest_end:int=_end(rest["job_id"])
	check(_advance(rest_end-1) and game.player_resting and game.energy_of()<50,"ordinary recovery progresses without early unlock")
	check(_advance(rest_end) and not game.player_resting and not game.activity_busy("player") and game.energy_of()==50,"rest due recovery exact")
	var sleep:Dictionary=game.sleep_player(360)
	check(sleep.get("ok",false) and game.player_resting and game.activity_physiology_view().get("mode")=="sleep","6h actual sleep reserved")
	if not sleep.get("ok",false):quit(1);return
	var sleep_id:String=sleep["job_id"];var sleep_end:int=_end(sleep_id)
	check(game.save_game() and game.load_game(false) and game.player_resting and Scheduler.active_busy(game,"player"),"sleep save restores physical occupation")
	game.set_speed(0)
	check(game.activity_advance_until_wake().get("ok",false) and game.activity_status().get("fast_forward",false) and game.time_scale==1,"explicit advance-to-wake from global pause, actual active job")
	game.activity_cancel_fast_forward()
	check(not game.activity_status().get("fast_forward",false) and game.time_scale==0 and game.player_resting,"cancel fast-forward restores explicit pause without cancelling sleeping job")
	check(not game.buy_gear("weapon").get("ok",false),"sleep blocks incompatible economic interaction")
	var sleeping_before:Dictionary=game.player.duplicate(true);var attacker:Dictionary=game.npcs[0]
	attacker["online"]=true;attacker["energy"]=100.0;attacker["energy_time"]=game.time_min
	var defense:Dictionary=game.activity_start_solo(attacker,"arena",{"npc_id":"player"},false,false)
	check(defense.get("ok",false) and game.player_resting and Scheduler.active_busy(game,"player") and Scheduler.is_defense_busy(game,"player"),"actual passive solo defense during sleeping player's active lock")
	if defense.get("ok",false):
		var other:Dictionary=game.npcs[1];other["energy"]=100.0;other["energy_time"]=game.time_min
		check(not game.activity_start_solo(other,"arena",{"npc_id":"player"}).get("ok",false),"one passive defense at a time")
		var defense_id:String=defense["job_id"];check(_advance(Scheduler.now_ms(game)),"actual passive battle compute")
		check(_advance(_end(defense_id)),"actual passive defense settled at true end")
		check(game.player_resting and Scheduler.active_busy(game,"player") and not Scheduler.is_defense_busy(game,"player"),"passive result never wakes sleeping actor")
		for key in ["gold","xp","level","inventory","equipment","crystals"]:check(game.player.get(key)==sleeping_before.get(key),"passive no extra "+key)
		var history:Array=game.player.get("combat_stats_history",[])
		check(not history.is_empty() and bool(history[-1].get("passive_defense",false)),"actual passive history marked and no active career evidence")
		check(game.player.get("active_combat_totals",{}).get("battles",-1)==0 and game.player.get("active_combat_totals",{}).get("losses",-1)==0,"sleeping defense never counts toward active workload or losses")
	check(_advance(sleep_end-1) and game.player_resting and game.activity_physiology_view().get("sleep_completions",0)==0,"sleep does not finish early")
	check(_advance(sleep_end) and not game.player_resting and game.energy_of()==100 and game.activity_physiology_view().get("sleep_completions")==1,"real six-hour sleep complete, ordinary energy100")
	# Isolated compact Career evidence: passive row cannot evict legitimate active.
	var actor:Dictionary={"history":[]};var visible:Array=[]
	var genuine:Dictionary={"receipt":"real_active","time":0.0,"kind":"dungeon","turns":3,"damage":12,"won":true}
	ActiveCareer.record(actor,visible,genuine);visible.append(genuine)
	for i in 30:
		var p:Dictionary={"receipt":"defense_%d"%i,"time":float(i),"kind":"arena","turns":3,"damage":12,"won":true,"passive_defense":true}
		ActiveCareer.record(actor,visible,p);visible.append(p)
		while visible.size()>24:visible.pop_front()
	check(actor["career_active_history"].size()==1 and actor["career_active_history"][0]["receipt"]=="real_active","passive history may never evict real active career receipt")
	game.save_enabled=false
	print("ACTIVITY GAME ECONOMY/REST QA checks=",checks," failures=",failures)
	quit(failures)
