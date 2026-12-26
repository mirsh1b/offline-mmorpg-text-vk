extends SceneTree
# Actual canonical actors, shared Economy, Combat and scheduler. Fixture
# establishes roster and clock; production state/reward transitions are real.
const Guild=preload("res://scripts/guilds.gd")
const World=preload("res://scripts/world.gd")
const Availability=preload("res://scripts/world_availability.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Combat=preload("res://scripts/combat.gd")
const Career=preload("res://scripts/guild_career.gd")
const Seasons=preload("res://scripts/world_seasons.gd")
var checks:int=0
var failures:int=0
var game:Node
func _initialize()->void:call_deferred("_run")
func check(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;push_error(label)
func actor_ids()->Dictionary:
	var out:Dictionary={"player":true}
	for a in game.npcs:out[str(a["id"])]=true
	return out
func actors()->Dictionary:
	var out:Dictionary={"player":game.player}
	for a in game.npcs:out[str(a["id"])]=a
	return out
func valid()->bool:return Guild.validate_scheduled(game.guilds,game.activity_data,actor_ids(),game.manual_pending,actors())
func free_npc(excluded:Array=[])->Dictionary:
	for a in game.npcs:
		if str(a.get("guild_id","")).is_empty() and not str(a["id"]) in excluded:return a
	return {}
func _settle(packet:Dictionary)->Dictionary:
	var kind:String=packet["kind"]
	return Guild.settle_scheduled(game,packet) if kind in Guild.COMBAT_KINDS else Guild.settle_scheduled_action(game,packet)
func _finish(id:String)->Dictionary:
	var job:Dictionary=Scheduler.job(game,id)
	if job.get("status")=="reserved":
		var computed:Dictionary=Scheduler.resolve_batch(game,[id],1)
		check(computed.get("ok",false),"actual Combat worker solved canonical guild job: "+str(computed))
		job=Scheduler.job(game,id)
	game.time_min=Scheduler.to_minutes(int(job.get("end_ms",-1)))
	return Scheduler.complete(game,id,_settle)
func _availability()->void:
	var high:int=0;var low:int=0;var free_hi:float=0;var free_lo:float=0
	var work:Dictionary={};var class_counts:Dictionary={}
	for a in game.npcs:
		var p:Dictionary=World.availability_profile(a)
		check(Availability.valid(p),"actual independent availability profile")
		var toggled:Dictionary=a.duplicate(false);toggled["mode"]="whale" if a["mode"]=="f2p" else "f2p";toggled["budget"]=9999999; toggled["donated"]=123456
		check(Availability.build(a)==Availability.build(toggled),"budget cannot alter personal time/work tendencies")
		work[p["work_kind"]]=int(work.get(p["work_kind"],0))+1
		class_counts[a["class_id"]]=int(class_counts.get(a["class_id"],0))+1
		if a["mode"]=="whale":high+=1;free_hi+=float(p["free_time"])
		else:low+=1;free_lo+=float(p["free_time"])
		var window:Dictionary=World._next_window(game,a,0.0)
		check(float(window["end"])>float(window["start"]) and not Availability.work_conflict(a,float(game.clock_origin_min)+float(window["start"]),float(game.clock_origin_min)+float(window["end"])),"actual future leisure does not overlap hard work")
	var exact:Dictionary={"id":"precision","nick":"precision","time_profile":{"version":1,"free_time":0.65,"flexibility":0.5,"work_kind":"night","work_start_min":1380,"work_duration_min":420,"work_week_mask":127,"sleep_minutes":420}}
	var day:float=1440.0*10000.0
	check(Availability.work_conflict(exact,day+10.0,day+20.0),"overnight shift crosses calendar midnight")
	check(not Availability.work_conflict(exact,day+500.00001,day+500.00002),"milliseconds retained far beyond day one")
	var legacy:Dictionary=game.npcs[0].duplicate(true);legacy.erase("time_profile")
	var before:String=Worker.digest(legacy);var inferred:Dictionary=World.availability_profile(legacy)
	check(inferred.get("legacy_schedule",false) and Worker.digest(legacy)==before,"old actor schedule/identity untouched by read")
	print("AVAILABILITY actual=",game.npcs.size()," work=",work," classes=",class_counts," high/other free=",[free_hi/maxi(1,high),free_lo/maxi(1,low)])
func _passive()->void:
	var a:Dictionary=game.player;var b:Dictionary=game.npcs[-1]
	# Actual equal-level combat; use real RNG/Combat, never fabricated outcome.
	var pre:Dictionary={}
	for key in ["gold","crystals","xp","level","inventory","equipment","keys","collections","activity_reward_data","metrics","relations","memory","last_attack","last_loss","last_arena"]:
		if b.has(key):pre[key]=b[key].duplicate(true) if b[key] is Dictionary or b[key] is Array else b[key]
	var rng:=RandomNumberGenerator.new();rng.seed=61209
	var result:Dictionary=Combat.fight(a,b,rng,false)
	result["a_power_before"]=Combat.power(a);result["b_power_before"]=Combat.power(b)
	result["passive_defense"]=true;result["passive_ids"]=[str(b["id"])];result["reward_seed"]=291101
	var elo_total:int=int(a["rating"])+int(b["rating"]);var b_games:int=int(b["wins"])+int(b["losses"]);var active:int=int(b["season"]["wins"])
	var old_game_rng:int=game.rng.state
	var actual:Dictionary=World.apply_arena_result(game,a,b,result)
	check(actual.get("ok",false) and actual["opponent_reward"]["gold"]==0 and actual["opponent_reward"]["xp"]==0 and actual["opponent_reward"]["crystals"]==0 and actual["opponent_reward"]["items"].is_empty(),"passive earns zero assets")
	check(int(b["wins"])+int(b["losses"])==b_games+1 and int(a["rating"])+int(b["rating"])==elo_total and b["history"][-1].get("passive_defense",false),"actual passive Elo and record only")
	for key in pre:check(b.get(key)==pre[key],"passive unchanged "+key)
	check(b["season"]["active_arena_wins"]==active,"no passive seasonal active victory evidence")
	check(Career.evidence({"combat_stats_history":[{"time":game.time_min,"kind":"arena","turns":8,"damage":500,"won":true,"passive_defense":true}]},game.time_min)["recent_battles"]==0,"passive row not active career")
	check(actual["reward"].get("gold",0)>0,"actual attacker retains ordinary reward")
	var repeat:Dictionary=World.apply_arena_result(game,a,b,result)
	check(repeat.get("ok",false) and int(b["wins"])+int(b["losses"])==b_games+1,"same result cannot double settle")
func _passive_milestone()->void:
	# Controlled threshold fixture only. Gear/level earned in actual dungeon
	# bouts; actual arena Combat decides the passive/active win.
	var strong:Dictionary=game.npcs[-2];var weak:Dictionary=game.npcs[-3]
	for i in 36:
		if int(strong["level"])>=5:break
		strong["energy"]=100.0;strong["energy_time"]=game.time_min
		game.do_dungeon(strong,0,1,false)
	check(int(strong["level"])>=4,"real stronger defender progression")
	strong["rating"]=1099;strong["best_league"]=0;strong["wins"]=5;strong["losses"]=0;strong["rank_rewards"]=[]
	weak["rating"]=1100
	var old_gold:int=int(strong["gold"]);var old_crystals:int=int(strong["crystals"]);var old_xp:int=int(strong["xp"])
	var rng:=RandomNumberGenerator.new();rng.seed=612571
	var fight:Dictionary=Combat.fight(weak,strong,rng,false)
	fight["passive_defense"]=true;fight["passive_ids"]=[str(strong["id"])];fight["reward_seed"]=710231
	fight["a_power_before"]=Combat.power(weak);fight["b_power_before"]=Combat.power(strong)
	var result:Dictionary=World.apply_arena_result(game,weak,strong,fight)
	check(result.get("ok",false) and int(result["winner"])==1 and int(strong["rating"])>=1100,"real passive win crossed league threshold")
	check(int(strong["gold"])==old_gold and int(strong["crystals"])==old_crystals and int(strong["xp"])==old_xp and int(strong["best_league"])>=1 and strong.get("rank_rewards",[]).is_empty() and not strong.get("passive_rank_milestones",[]).is_empty(),"passive milestone consumed without any payout")
	var next:Dictionary=Combat.fight(strong,weak,rng,false)
	next["a_power_before"]=Combat.power(strong);next["b_power_before"]=Combat.power(weak);next["reward_seed"]=710232
	next["passive_defense"]=true;next["passive_ids"]=[str(weak["id"])]
	result=World.apply_arena_result(game,strong,weak,next)
	check(result.get("ok",false) and int(result["winner"])==0 and int(result["reward"].get("gold",0))>0,"real later active win gives ordinary reward")
	check(not result["reward"].has("league_bonus_gold") and not result["reward"].has("league_bonus_crystals") and not result["reward"].has("rank_bonus_crystals"),"no delayed payout from passive milestone")

func _war_and_action(player:Dictionary,guild:Dictionary,roster:Array)->void:
	var chief:Dictionary=free_npc(roster);chief["online"]=true
	chief["energy"]=100.0;chief["energy_time"]=game.time_min
	# Actual earned fixture funding through shared Economy-combat rewards.
	for i in 12:
		if int(chief["gold"])>=Guild.CREATE_COST:break
		game.activity_timing_test_enabled=false
		game.do_dungeon(chief,0,1,false)
		game.activity_timing_test_enabled=true
	var old_gold:int=int(chief["gold"]);var count:int=game.guilds.size()
	var create:Dictionary=Guild.create(game,chief,"Рубеж соперников",true)
	check(create.get("ok",false) and int(chief["gold"])==old_gold and game.guilds.size()==count and valid(),"guild creation held without early membership or treasury")
	if not create.get("ok",false):return
	var result:Dictionary=_finish(str(create["job_id"]))
	check(result.get("ok",false) and int(chief["gold"])==old_gold-Guild.CREATE_COST and game.guilds.size()==count+1,"actual creation at canonical second")
	var enemy:Dictionary=Guild.guild_of(game,chief);var right:Array=[str(chief["id"])]
	var policy:Dictionary=Guild.set_recruit_policy(game,chief,5,str(enemy["strategy"]),true)
	check(policy.get("ok",false) and _finish(str(policy["job_id"])).get("ok",false),"actual leader policy change")
	for i in 4:
		var a:Dictionary=free_npc(roster+right)
		a["online"]=true;a["energy"]=100.0;a["energy_time"]=game.time_min
		var request:Dictionary=Guild.apply(game,a,str(enemy["id"]))
		check(request.get("ok",false) and str(a.get("guild_id","")).is_empty(),"join starts without early membership")
		if request.get("ok",false):
			result=_finish(str(request["job_id"]))
			check(result.get("ok",false) and Guild.guild_of(game,a)==enemy,"actual membership at due")
		right.append(str(a["id"]))
	game.time_min=maxf(float(game.time_min),float(enemy["next_war_at"])+1.0)
	for id in roster+right:
		var a:Dictionary=game.get_actor(id);a["online"]=true;a["energy"]=100.0;a["energy_time"]=game.time_min
	var elo:int=int(guild["rating"])+int(enemy["rating"]);var old_count:int=int(guild["war_count"])
	var war:Dictionary=Guild.war(game,player,str(enemy["id"]),roster)
	check(war.get("ok",false) and valid(),"actual bilateral canonical guild war lock "+str(war))
	if not war.get("ok",false):return
	var wid:String=war["job_id"]
	check(game.energy_of(player)==85 and game.energy_of(chief)==85 and int(guild["war_count"])==old_count,"both real rosters charged once but no early war outcome")
	check(not Guild.leave(game,chief).get("ok",false),"occupied enemy leader cannot change membership")
	result=_finish(wid)
	check(result.get("ok",false) and int(guild["war_count"])==old_count+1 and int(guild["rating"])+int(enemy["rating"])==elo and valid(),"actual canonical guild war result zero-sum Elo, locks released")
	check(not Scheduler.complete(game,wid,_settle).get("ok",false),"real war exactly once")
	# Genuine actual reserved plan fixture, without requiring the NPC to change
	# work/sleep; the actual one-second RSVP and energy reserve settle normally.
	var attendee:Dictionary=game.get_actor(roster[1])
	var at:float=float(game.time_min)+5.0
	# Use player RSVP (always explicit) rather than invent a work window.
	guild["activity_plan"]={"id":"qa-real-plan","kind":"war","at":at,"expires":at+24.0,"manager_id":str(attendee["id"]),"min_members":3,"max_members":5,"min_level":1,"energy":15,"raid_id":-1,"enemy_id":enemy["id"],"expected_ids":roster,"reserved_ids":[]}
	var rsvp:Dictionary=Guild.set_attendance(game,player,"qa-real-plan",true)
	check(rsvp.get("ok",false) and Guild.reserved_energy(game,player)==0,"RSVP pending before actual reserve")
	if rsvp.get("ok",false):
		result=_finish(str(rsvp["job_id"]))
		check(result.get("ok",false) and Guild.reserved_energy(game,player)==15,"actual completed RSVP reserves only required energy")
		var withdraw:Dictionary=Guild.set_attendance(game,player,"qa-real-plan",false)
		check(withdraw.get("ok",false) and _finish(str(withdraw["job_id"])).get("ok",false) and Guild.reserved_energy(game,player)==0,"explicit withdrawal frees reserve without punishment")

func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.save_enabled=false
	game.save_path="user://world_guild_timing_06_qa.save"
	game.reset_game()
	check(game.create_character("Таймер",0,"warrior","QA","f2p",61344421).get("ok",false),"fresh actual world")
	_availability()
	_passive()
	_passive_milestone()
	# Legacy setup for real joined members and actual two-level raid eligibility.
	var player:Dictionary=game.player
	var owned:Dictionary=Guild.create(game,player,"Точный рубеж",true)
	check(owned.get("ok",false),"actual leader and initial treasury")
	var guild:Dictionary=Guild.guild_of(game,player)
	var roster:Array=["player"]
	for i in 4:
		var a:Dictionary=free_npc(roster)
		check(Guild.apply(game,a,str(guild["id"])).get("joined",false),"actual joined member")
		roster.append(str(a["id"]))
	game.time_min=12.0
	for id in roster:
		var a:Dictionary=game.get_actor(id)
		a["online"]=true
		for i in 12:
			if int(a["level"])>=2:break
			a["energy"]=100.0;a["energy_time"]=game.time_min
			game.do_dungeon(a,0,1,false)
		check(int(a["level"])>=2,"real raid eligibility earned")
		a["energy"]=100.0;a["energy_time"]=game.time_min
	game.activity_timing_test_enabled=true
	Scheduler.ensure_data(game)
	var treasury:int=int(guild["treasury"]);var cash:int=int(player["gold"]);var ledger:int=guild["treasury_ledger"].size()
	var start:Dictionary=Guild.contribute(game,player,mini(20,cash))
	check(start.get("pending",false) and int(player["gold"])==cash and int(guild["treasury"])==treasury and guild["treasury_ledger"].size()==ledger,"timed contribution holds exact existing funds, no early debit/ledger")
	if not start.get("ok",false):print("START ERROR ",start);quit(1);return
	var id:String=start["job_id"]
	check(valid(),"actual saved guild action cross-reference valid")
	var bad:Dictionary=game.activity_data.duplicate(true);bad["jobs"][id]["context"]["hold"]["actor_gold"]+=1
	check(not Guild.validate_scheduled(game.guilds,bad,actor_ids(),{},actors()),"tampered contribution quote rejected")
	check(not Guild.invest(game,player,100).get("ok",false),"same actor/guild cannot bypass held action")
	var completed:Dictionary=_finish(id)
	check(completed.get("ok",false) and int(player["gold"])==cash-mini(20,cash) and int(guild["treasury"])==treasury+mini(20,cash) and guild["treasury_ledger"].size()==ledger+1,"actual exact due contribution")
	check(not Scheduler.complete(game,id,_settle).get("ok",false) and valid(),"contribution receipt exactly once")
	# Rollback unpublished start, no custody changes.
	var member:Dictionary=game.get_actor(roster[1]);var before:Dictionary=member.duplicate(true)
	var role:Dictionary=Guild.set_rank(game,player,str(member["id"]),"member")
	check(role.get("ok",false) and member==before and valid(),"rank held but no early authority")
	check(Guild.rollback_scheduled_action_start(game,str(role.get("job_id",""))) and member==before and valid(),"unpublished role rollback exact authority")
	# Actual timed raid uses canonical immutable worker results and no early loot.
	var bank_before:int=guild["bank"].size();var count_before:int=int(guild["raid_count"]);var energy_before:int=game.energy_of(player)
	var raid:Dictionary=Guild.raid(game,player,0,roster)
	check(raid.get("ok",false) and raid.get("scheduled",false),"actual raid reserved "+str(raid))
	if not raid.get("ok",false):quit(1);return
	id=raid["job_id"]
	check(game.energy_of(player)==energy_before-20 and int(guild["raid_count"])==count_before and guild["bank"].size()==bank_before and valid(),"single raid charge; no early reward; real loaded lock")
	var corrupt:Dictionary=game.activity_data.duplicate(true);corrupt["jobs"][id]["context"]["left_ids"][0]="ghost"
	check(not Guild.validate_scheduled(game.guilds,corrupt,actor_ids(),{},actors()),"tampered raid roster rejected")
	completed=_finish(id)
	check(completed.get("ok",false) and int(guild["raid_count"])==count_before+1 and str(guild.get("pending_raid","")).is_empty() and valid(),"real raid settlement and released guild lock")
	check(not Scheduler.complete(game,id,_settle).get("ok",false),"raid exactly once")
	if not guild["bank"].is_empty():
		var item:Dictionary=guild["bank"][0];var target:Dictionary=player;var bag_before:int=target["inventory"].size()
		var allocation:Dictionary=Guild.allocate_loot(game,player,str(item["id"]),str(target["id"]))
		check(allocation.get("ok",false) and target["inventory"].size()==bag_before and Guild._find_bank_item(guild,str(item["id"]))==item,"raid loot remains actual bank custody until due")
		if allocation.get("ok",false):
			completed=_finish(str(allocation["job_id"]))
			check(completed.get("ok",false) and target["inventory"].size()==bag_before+1 and Guild._find_bank_item(guild,str(item["id"])).is_empty(),"actual one-item bank transfer")
	_war_and_action(player,guild,roster)
	print("WORLD GUILD TIMING QA ", "PASS" if failures==0 else "FAIL", " checks=",checks," failures=",failures)
	game.save_enabled=false;quit(0 if failures==0 else 1)
