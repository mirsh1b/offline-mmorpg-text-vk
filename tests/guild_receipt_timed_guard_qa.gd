extends SceneTree
# External tester receipt regression plus canonical timed proof. Uses only
# disposable real actor records and genuine Combat results; no live saves.
const Combat=preload("res://scripts/combat.gd")
const Guild=preload("res://scripts/guilds.gd")
const World=preload("res://scripts/world.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
var game:Node
var checks:int=0
var failures:int=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL ",label)
func _rest_all(at:float)->void:
	game.time_min=at
	for a in [game.player]+game.npcs:
		a["online"]=true;a["energy"]=100.0;a["energy_time"]=at;a["session_end"]=at+60.0
func _digest()->String:return Worker.digest([game.player,game.npcs,game.guilds,game.manual_pending,game.activity_data,game.rng.state])
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false;game.activity_timing_test_enabled=false
	game.save_path="user://guild_receipt_guard_06_%d.save"%OS.get_process_id()
	game.reset_game();game.rng.seed=549813;game.time_min=0.0;game.clock_origin_min=1080.0;game.world_nonce="guild-receipt-guard-qa"
	game.player=game.make_actor("Guild receipt QA","warrior",0,"f2p","player")
	game.npcs.assign(World.make_npcs(game,10));game._rebuild_actor_index();game._ensure_season()
	_rest_all(1600.0);game.player["gold"]=10000
	check(game.guild_create("Guard QA guild",true).get("ok",false),"actual founded guild")
	var guild:Dictionary=Guild.guild_of(game,game.player);var ids:Array=["player"]
	for i in [3,4,5]:
		check(Guild.apply(game,game.npcs[i],str(guild["id"])).get("joined",false),"actual member")
		ids.append(str(game.npcs[i]["id"]))
	_rest_all(1620.0)
	for id in ids:game.get_actor(id)["level"]=3
	var start:Dictionary=game.guild_raid(0,ids,true)
	check(start.get("ok",false) and not game.manual_pending.is_empty(),"actual legacy manual reservation")
	if game.manual_pending.is_empty():quit(1);return
	var ctx:Dictionary=game.manual_pending["context"].duplicate(true)
	var actual:Dictionary=Combat.battle_forfeit(game.manual_pending["session"].duplicate(true))
	check(actual["winner"]==1 and not actual["won"] and actual["boss_hp"]>0,"actual copied-session forfeit result")
	var state:String=_digest()
	var ghost:Dictionary=actual.duplicate(true);ghost["initial_units"][0]["id"]="ghost"
	check(not Guild.finish_manual(game,ctx,ghost).get("ok",false) and _digest()==state,"ghost roster rejected atomically")
	var fake:Dictionary=actual.duplicate(true);fake["won"]=true;fake["forfeit"]=false
	check(not Guild.finish_manual(game,ctx,fake).get("ok",false) and _digest()==state,"contradictory receipt rejected atomically")
	check(not Guild.finish_manual(game,ctx,actual).get("ok",false) and _digest()==state,"coherent copied-session result cannot settle unfinished trusted session")
	var gold:int=int(game.player["gold"])
	var result:Dictionary=game.manual_forfeit()
	check(result.get("ok",false) and result.get("winner",0)==1 and game.manual_pending.is_empty(),"actual trusted manual forfeit")
	check(int(game.player["gold"])==gold and guild["bank"].is_empty() and int(guild["raid_count"])==1 and int(guild["raid_wins"])==0,"forfeit has no victory assets")
	check(not Guild.finish_manual(game,ctx,result).get("ok",false),"duplicate rejected")
	_rest_all(1700.0)
	for id in ids:game.get_actor(id)["level"]=20
	var before:int=int(guild["treasury"])
	result=game.guild_raid(0,ids,false)
	check(result.get("ok",false) and result.get("won",false) and result.get("boss_hp",-1)==0,"ordinary real auto raid still settles")
	check(int(guild["treasury"])==before+125 and guild["bank"].size()==2 and int(guild["raid_wins"])==1 and int(result.get("reward",{}).get("gold",0))==85,"actual existing raid reward unchanged")
	_rest_all(1800.0)
	var prep:Dictionary=Guild.begin_manual_raid(game,game.player,0,ids)
	check(prep.get("ok",false) and game.manual_pending.is_empty(),"direct module call still valid")
	if not prep.get("ok",false):quit(1);return
	result=Combat.battle_auto(prep["session"]);var partial:Dictionary=result.duplicate(true);partial["scoreboard"].pop_back()
	state=_digest()
	check(not Guild.finish_manual(game,prep["context"],partial).get("ok",false) and _digest()==state,"direct module incomplete ledger rejected atomically")
	check(Guild.finish_manual(game,prep["context"],result).get("ok",false) and int(guild["raid_count"])==3 and int(guild["raid_wins"])==2 and guild["bank"].size()==4,"direct actual completed receipt accepted")
	# Same external consistency predicate now protects canonical worker
	# result too; canonical packet/digest/nonce/clock guards remain required.
	_rest_all(1900.0);game.activity_timing_test_enabled=true
	var pending:Dictionary=Guild.raid(game,game.player,0,ids)
	check(pending.get("ok",false) and pending.get("pending",false),"actual timed raid starts")
	if not pending.get("ok",false):quit(1);return
	var job_id:String=pending["job_id"]
	check(game.activity_process_due_until(Scheduler.now_ms(game)).get("ok",false),"actual pure compute")
	var job:Dictionary=Scheduler.job(game,job_id)
	var real:Dictionary=job["result"].duplicate(true);ctx=job["context"]
	check(Guild._result_consistent(ctx,real),"canonical genuine result structurally consistent")
	state=_digest()
	check(not Guild.finish_manual(game,ctx,real).get("ok",false) and _digest()==state,"direct legacy finish cannot bypass canonical lock")
	var corrupt:Dictionary=real.duplicate(true);corrupt["scoreboard"].pop_back()
	check(not Guild._result_consistent(ctx,corrupt),"canonical partial board rejected")
	check(game.activity_process_due_until(int(job["end_ms"])-1).get("ok",false) and Scheduler.active_busy(game,"player") and int(guild["raid_count"])==3,"no receipt before due")
	check(game.activity_process_due_until(int(job["end_ms"])).get("ok",false) and int(guild["raid_count"])==4 and not Scheduler.active_busy(game,"player") and Scheduler.job(game,job_id).is_empty(),"actual canonical exact due result accepted")
	print("GUILD RECEIPT TIMED GUARD ", "PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures)
	game.save_enabled=false;quit(0 if failures==0 else 1)
