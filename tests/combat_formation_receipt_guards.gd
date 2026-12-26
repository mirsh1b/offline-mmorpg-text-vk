extends SceneTree
## Fast production Game/Guild/TeamArena regression. No world tick, no main save.
const Combat=preload("res://scripts/combat.gd")
const Arena=preload("res://scripts/team_arena.gd")
const Guild=preload("res://scripts/guilds.gd")
const World=preload("res://scripts/world.gd")
var game:Node
var checks:int=0
var failures:int=0
var notices:Array[String]=[]
func _initialize()->void:call_deferred("_run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+label)
	else:print("PASS ",label)
func _rested(a:Dictionary)->void:
	a["online"]=true;a["break_until"]=0.0;a["energy"]=100.0;a["energy_time"]=game.time_min;a["session_end"]=game.time_min+1000
	var schedule:Dictionary=a.get("schedule",{}).duplicate(true)
	schedule["windows"]=[{"start":0.0,"duration":1440.0}];schedule["week_mask"]=127;schedule["week_version"]=2;schedule["active_days"]=7;a["schedule"]=schedule
func _rest_all(at:float)->void:
	game.time_min=at
	_rested(game.player)
	for a in game.npcs:_rested(a)
func _row(result:Dictionary,id:String)->Dictionary:
	for a in result.get("initial_units",[]):
		if a.get("id","")==id:return a
	return {}
func _formation()->void:
	var left:Dictionary=game.team_arena_create(2,"Guard QA left")
	var right:Dictionary=Arena.create(game,game.npcs[2],2,"Guard QA right")
	check(left.get("ok",false) and right.get("ok",false),"real duo teams")
	check(game.team_arena_recruit(2,game.npcs[0]["id"]).get("ok",false) and Arena.recruit(game,game.npcs[2],2,game.npcs[1]["id"]).get("ok",false),"real members")
	var l:Dictionary=game.team_arena_data["teams"]["2"][left["team_id"]]
	var r:Dictionary=game.team_arena_data["teams"]["2"][right["team_id"]]
	check(game.set_combat_formation("back").get("ok",false),"personal back selected")
	var preview:Dictionary=Arena.view(game,game.player,2).get("formation_preference",{})
	check(preview=={"personal":"back","effective":"back","agreed":false},"no approved formation: effective personal setting")
	check(game.team_arena_approve_defense(2,l["members"],["front","back"]).get("ok",false),"approved team snapshot")
	var defense:Dictionary=l["defense"].duplicate(true)
	check(game.set_combat_formation("back").get("ok",false) and l["defense"]==defense,"personal edit does not alter approved snapshot")
	check(not notices.is_empty() and "согласованная расстановка имеет приоритет" in notices[-1] and not "в следующем групповом бою изменена" in notices[-1],"accurate preference announcement")
	preview=Arena.view(game,game.player,2).get("formation_preference",{})
	check(preview=={"personal":"back","effective":"front","agreed":true},"preview distinguishes personal back versus effective approved front")
	var result:Dictionary=game.team_arena_match(2,right["team_id"],false,false)
	check(result.get("ok",false) and _row(result,"player").get("formation_row",-1)==0,"active match respects approved snapshot")
	check(game.player["combat_formation"]=="back" and l["defense"]==defense,"active match preserves personal setting and approval")
	_rest_all(1500.0)
	check(Arena.approve_defense(game,game.npcs[2],2,r["members"],["front","back"]).get("ok",false),"real opponent approves defense")
	for id in r["members"]:game.get_actor(id)["online"]=false
	var defender:Dictionary=game.get_actor(r["members"][0]);var economic_before:Array=[defender["gold"],game.energy_of(defender)]
	result=game.team_arena_match(2,right["team_id"],false,true)
	check(result.get("ok",false) and _row(result,"player").get("formation_row",-1)==0,"asynchronous attack also respects agreed attacking formation")
	check(result.get("ok",false) and _row(result,r["members"][0]).get("formation_row",-1)==0 and _row(result,r["members"][1]).get("formation_row",-1)==2,"asynchronous approved defending formation untouched")
	check(economic_before==[defender["gold"],game.energy_of(defender)],"offline defense unchanged gold and energy")
func _rewards()->void:
	_rest_all(1600.0);game.player["gold"]=10000
	check(game.guild_create("Guard QA guild",true).get("ok",false),"real guild founded")
	var guild:Dictionary=Guild.get_guild(game,game.player["guild_id"])
	var ids:Array=["player"]
	for i in [3,4,5]:
		check(Guild.apply(game,game.npcs[i],guild["id"]).get("ok",false),"joins real roster");ids.append(game.npcs[i]["id"])
	_rest_all(1620.0)
	for id in ids:game.get_actor(id)["level"]=3
	var start:Dictionary=game.guild_raid(0,ids,true)
	check(start.get("ok",false) and not game.manual_pending.is_empty(),"manual raid reserved")
	if game.manual_pending.is_empty():return
	var context:Dictionary=game.manual_pending["context"].duplicate(true)
	var actual:Dictionary=Combat.battle_forfeit(game.manual_pending["session"].duplicate(true))
	check(actual["winner"]==1 and not actual["won"] and actual["boss_hp"]>0,"genuine losing forfeit with live boss")
	var state:PackedByteArray=var_to_bytes([game.player,game.npcs,game.guilds,game.manual_pending,game.rng.state])
	var ghost:Dictionary=actual.duplicate(true);ghost["initial_units"][0]["id"]="ghost"
	check(not Guild.finish_manual(game,context,ghost).get("ok",false) and state==var_to_bytes([game.player,game.npcs,game.guilds,game.manual_pending,game.rng.state]),"ghost roster cannot consume receipt")
	var fake:Dictionary=actual.duplicate(true);fake["won"]=true;fake["forfeit"]=false
	var forged:Dictionary=Guild.finish_manual(game,context,fake)
	check(not forged.get("ok",false) and state==var_to_bytes([game.player,game.npcs,game.guilds,game.manual_pending,game.rng.state]),"B2 contradictory receipt rejected atomically")
	if forged.get("ok",false):return # Baseline reproduction: it consumes the receipt.
	check(not Guild.finish_manual(game,context,actual).get("ok",false) and state==var_to_bytes([game.player,game.npcs,game.guilds,game.manual_pending,game.rng.state]),"coherent result of a copied session cannot settle unfinished trusted session")
	var gold:int=game.player["gold"]
	var result:Dictionary=game.manual_forfeit()
	check(result.get("ok",false) and result.get("winner",0)==1 and game.manual_pending.is_empty(),"genuine pending session forfeit settles")
	check(game.player["gold"]==gold and guild["bank"].is_empty() and guild["raid_count"]==1 and guild["raid_wins"]==0,"forfeit ordinary no-victory rewards unchanged")
	check(not Guild.finish_manual(game,context,result).get("ok",false),"duplicate receipt rejected")
	# Reaching this level is a test fixture; actual combat and loot use production APIs.
	_rest_all(1700.0)
	for id in ids:game.get_actor(id)["level"]=20
	var treasury:int=guild["treasury"]
	result=game.guild_raid(0,ids,false)
	check(result.get("ok",false) and result.get("won",false) and result.get("boss_hp",-1)==0,"normal auto raid still settles real win")
	check(guild["treasury"]==treasury+125 and guild["bank"].size()==2 and guild["raid_count"]==2 and guild["raid_wins"]==1 and result.get("reward",{}).get("gold",0)==85,"auto victory rewards unchanged")
	# Established direct Guild module callers have no Game.manual_pending.
	_rest_all(1800.0)
	var prep:Dictionary=Guild.begin_manual_raid(game,game.player,0,ids)
	check(prep.get("ok",false) and game.manual_pending.is_empty(),"direct module raid prep remains valid")
	if not prep.get("ok",false):return
	result=Combat.battle_auto(prep["session"])
	var incomplete:Dictionary=result.duplicate(true);incomplete["scoreboard"].pop_back()
	state=var_to_bytes([game.player,game.npcs,game.guilds,game.rng.state])
	check(not Guild.finish_manual(game,prep["context"],incomplete).get("ok",false) and state==var_to_bytes([game.player,game.npcs,game.guilds,game.rng.state]),"direct module partial ledger rejected")
	var final:Dictionary=Guild.finish_manual(game,prep["context"],result)
	check(final.get("ok",false) and final.get("won",false) and guild["raid_count"]==3 and guild["raid_wins"]==2 and guild["bank"].size()==4,"direct real result remains compatible")
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false;game.save_path="user://combat_formation_receipt_guards.save"
	game.rng.seed=549813;game.time_min=0.0;game.clock_origin_min=1080.0;game.world_nonce="combat-guards-qa"
	game.player=game.make_actor("Arena Game QA","warrior",0,"f2p","player");game.npcs.assign(World.make_npcs(game,10));game._rebuild_actor_index();game._ensure_season();game.team_arena_data=Arena.new_state(game.rng.seed)
	game.notice.connect(func(message:String):notices.append(message))
	_rest_all(1440.0)
	_formation()
	_rewards()
	print("FORMATION/RECEIPT GUARDS checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
