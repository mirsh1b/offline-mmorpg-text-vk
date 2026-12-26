extends SceneTree
# Real 1000 NPC world audit. Start from fresh seed or a prior QA-only snapshot;
# no special items, forced wins, gold or paid-pack rewards are granted here.
const GameScript=preload("res://scripts/game.gd")
const Economy=preload("res://scripts/economy.gd")
const EconomyTiming=preload("res://scripts/economy_timing.gd")
const Telemetry=preload("res://tests/economy_rarity_telemetry.gd")
var failures:int=0
var ownership:Dictionary={}
var sources:Dictionary={}
var previous_player:Dictionary={}
var start_ms:int=0
var groups:Dictionary={}
var custody:Dictionary={}

func check(ok:bool,msg:String)->void:
	if not ok:
		failures+=1
		if failures<=30:printerr("FAIL: ",msg)

func bump(map:Dictionary,key:String,n:int=1)->void:
	map[key]=int(map.get(key,0))+n

func counts(n:int)->Array:
	var result:Array=[]
	result.resize(n)
	result.fill(0)
	return result

func group(key:String)->Dictionary:
	if not groups.has(key):
		groups[key]={"npcs":0,"levels":[],"wallets":[],"earned_gold":0,"spending":0,"donated":0,"gold":0,
			"worn_rarity":counts(6),"held_rarity":counts(6),"worn_upgrades":counts(11),"held_upgrades":counts(11),
			"rare_worn_upgrades":counts(11),"rare_held_upgrades":counts(11),
			"actors_mythic":0,"actors_legendary":0,"actors_rank8":0,"actors_rank9":0,"actors_rank10":0,
			"actors_mythic_worn":0,"actors_legendary_worn":0,"actors_rank9_worn":0,"actors_rank10_worn":0,
			"mythic_metric":0,"legendary_metric":0,"heroic_wins":0}
	return groups[key]

func observe(item:Dictionary,where:String,owner:Dictionary,g:Dictionary,worn:bool)->void:
	if item.is_empty():return
	var id:String=str(item.get("id",""))
	check(not id.is_empty() and not ownership.has(id),"unique owned/escrow ID "+id+" in "+where)
	if id.is_empty() or ownership.has(id):return
	ownership[id]=where
	var rarity:int=clampi(int(item.get("rarity",0)),0,5)
	var rank:int=clampi(int(item.get("upgrade",0)),0,10)
	if not g.is_empty():
		g["held_rarity"][rarity]+=1
		g["held_upgrades"][rank]+=1
		if rarity>=4:
			g["rare_held_upgrades"][rank]+=1
		if worn:
			g["worn_rarity"][rarity]+=1
			g["worn_upgrades"][rank]+=1
			if rarity>=4:g["rare_worn_upgrades"][rank]+=1
	if rarity>=4:
		var funding:String=Telemetry.funding(owner)
		var source:String=str(item.get("source","unknown"))
		bump(sources,"%s|%s|%s|r%d"%[funding,where.get_slice("/",0),source,rarity])

func measures(g:Dictionary,a:Dictionary,worn:Array,held:Array)->void:
	g["npcs"]+=1
	g["levels"].append(int(a.get("level",1)))
	g["wallets"].append(int(a.get("gold",0)))
	g["gold"]+=int(a.get("gold",0))
	g["earned_gold"]+=int(a.get("gold_earned",0))
	g["donated"]+=int(a.get("donated",0))
	var metrics:Dictionary=a.get("metrics",{})
	g["mythic_metric"]+=int(metrics.get("mythic_drops",0))
	g["legendary_metric"]+=int(metrics.get("legendary_drops",0))
	g["heroic_wins"]+=int(metrics.get("heroic_wins",0))
	var max_rarity:int=0;var max_rank:int=0;var w_rarity:int=0;var w_rank:int=0
	for item in held:
		var r:int=clampi(int(item.get("rarity",0)),0,5)
		var level:int=clampi(int(item.get("upgrade",0)),0,10)
		g["held_rarity"][r]+=1;g["held_upgrades"][level]+=1
		if r>=4:g["rare_held_upgrades"][level]+=1
		max_rarity=maxi(max_rarity,r);max_rank=maxi(max_rank,level)
	for item in worn:
		var r:int=clampi(int(item.get("rarity",0)),0,5)
		var level:int=clampi(int(item.get("upgrade",0)),0,10)
		g["worn_rarity"][r]+=1;g["worn_upgrades"][level]+=1
		if r>=4:g["rare_worn_upgrades"][level]+=1
		w_rarity=maxi(w_rarity,r);w_rank=maxi(w_rank,level)
	if max_rarity>=4:g["actors_legendary"]+=1
	if max_rarity>=5:g["actors_mythic"]+=1
	if max_rank>=8:g["actors_rank8"]+=1
	if max_rank>=9:g["actors_rank9"]+=1
	if max_rank==10:g["actors_rank10"]+=1
	if w_rarity>=4:g["actors_legendary_worn"]+=1
	if w_rarity>=5:g["actors_mythic_worn"]+=1
	if w_rank>=9:g["actors_rank9_worn"]+=1
	if w_rank==10:g["actors_rank10_worn"]+=1

func quantiles(values:Array)->Dictionary:
	if values.is_empty():return {}
	values.sort()
	return {"p50":values[values.size()/2],"p95":values[mini(values.size()-1,floori(values.size()*.95))],"max":values[-1]}

func report(game,minute:int)->void:
	groups={};ownership={};sources={};custody={}
	for a in game.npcs:
		var funding:String=Telemetry.funding(a)
		var band:String=Telemetry.band(a)
		var worn:Array=a.get("equipment",{}).values()
		var held:Array=worn.duplicate()
		held.append_array(a.get("inventory",[]))
		check(worn.size()==7,"valid seven equipped pieces")
		check(int(a.get("gold",0))>=0 and int(a.get("crystals",0))>=0 and int(a.get("budget",0))>=0,"nonnegative actual wallet")
		for item in worn:
			check(Economy.can_equip_item(a,item),"class eligible equipped item")
			observe(item,"equipment/"+str(a["id"]),a,{},true)
		for item in a.get("inventory",[]):
			observe(item,"inventory/"+str(a["id"]),a,{},false)
		var spending: String = Telemetry.actual_funding(a)
		for key in ["all",funding,band,funding+"/"+band,"archetype/"+str(a.get("archetype","")),"spending/"+spending,"spending/"+spending+"/"+band]:
			measures(group(key),a,worn,held)
	for item in game.player.get("equipment",{}).values():observe(item,"player/equipment",game.player,{},true)
	for item in game.player.get("inventory",[]):observe(item,"player/inventory",game.player,{},false)
	for guild in game.guilds:
		for item in guild.get("bank",[]):
			if item is Dictionary:
				observe(item,"guild/"+str(guild.get("id","")),{}, {},false)
				bump(custody,"guild/r"+str(item.get("rarity",0)))
	for lot in game.auction_state.get("listings",[]):
		var item:Dictionary=lot.get("item",{})
		observe(item,"auction/"+str(lot["id"]),{}, {},false)
		bump(custody,"auction/r"+str(item.get("rarity",0)))
	var recent_sales:Dictionary={}
	for sale in game.auction_state.get("history",[]):
		if str(sale.get("status",""))=="sold":
			bump(recent_sales,"r"+str(sale.get("rarity",0)))
	# Timed inputs are still real escrow, not spent rewards or missing gold.
	# Held item IDs remain in their physical owner/auction custody above.
	var timed_holds:Dictionary={"count":0,"gold":0,"crystals":0,"budget":0,"keys":{},"pending_claim_gold":0}
	var actors_by_id:Dictionary={}
	for actor in [game.player]+game.npcs:
		actors_by_id[str(actor["id"])]=actor
		var marker:Dictionary=actor.get(EconomyTiming.MARKER,{})
		if marker.is_empty():continue
		timed_holds["count"]+=1
		var reserve:Dictionary=marker.get("reserve",{})
		for key in ["gold","crystals","budget"]:timed_holds[key]+=int(reserve.get(key,0))
		for key in reserve.get("keys",{}):bump(timed_holds["keys"],str(key),int(reserve["keys"][key]))
		var job:Dictionary=game.activity_data.get("jobs",{}).get(str(marker.get("job_id","")),{})
		timed_holds["pending_claim_gold"]+=int(job.get("context",{}).get("claim",0))
	check(EconomyTiming.validate_loaded(game.activity_data,actors_by_id,game.auction_state),"actual timed economy holds and physical custody validate")
	check(game.npcs.size()==1000,"persistent 1000 roster")
	check(game.player==previous_player or _same_player(game.player,previous_player),"absent player not awarded economy while auditing")
	for g in groups.values():
		g["level_quantiles"]=quantiles(g["levels"])
		g["gold_quantiles"]=quantiles(g["wallets"])
		g.erase("levels");g.erase("wallets")
	print("RARITY_AUDIT ",JSON.stringify({"minute":minute,"wall_s":float(Time.get_ticks_msec()-start_ms)/1000.0,
		"groups":groups,"owned_rare_sources":sources,"actual_escrow":custody,"ownership_ids":ownership.size(),
		"recent_auction_sales":recent_sales,"timed_input_escrow":timed_holds,"auction_lots_created":int(game.auction_state.get("next_id",1))-1,
		"fees":int(game.auction_state.get("fees_collected",0)),"actual_transaction_observer":Telemetry.snapshot()}))
	# Keep retained and acquired ledgers separate. Acquired records come from
	# actual initial ownership assignments; held source counts are snapshots.

func _same_player(now:Dictionary,before:Dictionary)->bool:
	for key in ["class_id","level","xp","gold","crystals","donated","equipment","inventory","total_items","total_packs"]:
		if now.get(key)!=before.get(key):return false
	return true

func _initialize()->void:
	var args:PackedStringArray=OS.get_cmdline_user_args()
	var seed_value:int=int(args[0]) if args.size()>0 else 20261227
	var horizon:int=int(args[1]) if args.size()>1 else 10080
	var game=GameScript.new()
	game.save_enabled=false
	game.save_path="user://rarity_audit_%d_%d.save"%[seed_value,horizon]
	var loaded:bool=false
	if args.size()>2 and not str(args[2]).is_empty():
		game.save_enabled=true
		game.save_path=str(args[2])
		loaded=game.load_game(false)
		check(loaded,"actual existing isolated audit baseline resumed")
		game.save_enabled=false
	else:
		var created:Dictionary=game.create_character("QA absent",0,"berserker","Rarity audit","f2p",seed_value)
		check(bool(created.get("ok",false)),"fresh real world")
	if failures>0:
		game.free();quit(1);return
	game.save_path="user://rarity_audit_%d_%d_%d.save"%[seed_value,horizon,OS.get_process_id()]
	previous_player=game.player.duplicate(true)
	game.offline_catchup_active=true
	start_ms=Time.get_ticks_msec()
	var start:int=int(game.time_min)
	var checkpoints:Array[int]=[360,1440,4320,10080,11520,14400,17280,20160,40320]
	report(game,start)
	while game.time_min<float(horizon):
		game.advance_minutes(1,false)
		var minute:int=int(game.time_min)
		if minute%360==0:print("RARITY_PROGRESS minute=",minute," wall_s=",float(Time.get_ticks_msec()-start_ms)/1000.0)
		if minute in checkpoints or minute==horizon:
			report(game,minute)
			if minute>=1440:
				# Actual compressed world snapshot for subsequent audit phases,
				# separate from user game paths. No offline advancement on load.
				game.offline_catchup_active=false
				game.save_enabled=true
				game.save_path="user://rarity_audit_%d_min_%d_%d.save"%[seed_value,minute,OS.get_process_id()]
				check(game.save_game(),"actual QA snapshot "+str(minute))
				game.save_enabled=false
				game.offline_catchup_active=true
				print("RARITY_SNAPSHOT ",ProjectSettings.globalize_path(game.save_path))
		if failures>0:break
	print("RARITY_AUDIT_RESULT failures=",failures," minutes=",game.time_min)
	game.free()
	quit(0 if failures==0 else 1)
