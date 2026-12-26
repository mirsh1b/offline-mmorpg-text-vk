extends SceneTree
# Owner-authorized external canonical actor guard; copied references must
# not spend, transfer, create privileges, or supply fake combat gear.
const World=preload("res://scripts/world.gd")
const Guild=preload("res://scripts/guilds.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
var game:Node
var failures:int=0
var checks:int=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL: ",label)
func _digest()->String:return Worker.digest([game.player,game.npcs,game.guilds,game.activity_data,game.rng.state])
func _check_rejected(result:Dictionary,before:String,label:String)->void:check(not result.get("ok",false) and _digest()==before,label)
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false;game.activity_timing_test_enabled=false
	game.save_path="user://guild_canonical_actor_guard_%d.save"%OS.get_process_id()
	game.reset_game();game.rng.seed=417341;game.time_min=0.0;game.world_nonce="guild-actor-guard-qa"
	game.player=game.make_actor("Canonical leader","warrior",0,"f2p","player");game.npcs.assign(World.make_npcs(game,10));game._rebuild_actor_index();game._ensure_season()
	game.player["gold"]=5000;var copy:Dictionary=game.player.duplicate(true);copy["gold"]=1000000000
	var before:String=_digest()
	_check_rejected(Guild.create(game,copy,"Phantom guild",true),before,"legacy copied founder rejected")
	check(Guild.create(game,game.player,"Actual guild",true).get("ok",false),"actual founder")
	var g:Dictionary=Guild.guild_of(game,game.player)
	var ids:Array=["player"]
	for i in 3:
		var npc:Dictionary=game.npcs[i];check(Guild.apply(game,npc,str(g["id"])).get("joined",false),"actual member");ids.append(str(npc["id"]))
	game.time_min=20.0
	for id in ids:
		var a:Dictionary=game.get_actor(id);a["online"]=true;a["level"]=3;a["energy"]=100.0;a["energy_time"]=game.time_min
	copy=game.player.duplicate(true);copy["gold"]=1000000000
	before=_digest()
	_check_rejected(Guild.leave(game,copy),before,"legacy copied member cannot leave")
	_check_rejected(Guild.contribute(game,copy,50),before,"legacy copied cash cannot create treasury money")
	_check_rejected(Guild.invest(game,copy,100),before,"legacy copied authority cannot spend treasury")
	_check_rejected(Guild.grant_treasury(game,copy,ids[1],50),before,"legacy copied authority cannot grant")
	_check_rejected(Guild.allocate_loot(game,copy,"ghost_item",ids[1]),before,"legacy copied authority cannot allocate")
	_check_rejected(Guild.set_rank(game,copy,ids[1],"officer"),before,"legacy copied authority cannot assign role")
	_check_rejected(Guild.raid(game,copy,0,ids),before,"legacy copied gear cannot start raid")
	game.activity_timing_test_enabled=true;before=_digest()
	_check_rejected(Guild._quote_action(game,copy,"guild_contribute",{"gold":50}),before,"timed copied quote rejected")
	_check_rejected(Guild.start_scheduled_action(game,copy,"guild_contribute",{"gold":50}),before,"timed copied wallet rejected before reservation")
	_check_rejected(Guild.contribute(game,copy,50),before,"timed copied public mutation rejected atomically")
	_check_rejected(Guild.prepare_scheduled(game,copy,"guild_raid",{"raid_id":0,"member_ids":ids}),before,"timed copied combat preparation rejected")
	_check_rejected(Guild.start_scheduled(game,copy,"guild_raid",{"raid_id":0,"member_ids":ids}),before,"timed copied combat start rejected without charge")
	var real:Dictionary=Guild.contribute(game,game.player,50)
	check(real.get("ok",false) and real.get("pending",false),"actual same ID/reference shared timed action accepted")
	print("GUILD CANONICAL ACTOR GUARD ", "PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures)
	game.save_enabled=false;quit(0 if failures==0 else 1)
