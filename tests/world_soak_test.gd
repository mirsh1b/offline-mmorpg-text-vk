extends SceneTree

const GameScript=preload("res://scripts/game.gd")
const World=preload("res://scripts/world.gd")
const Combat=preload("res://scripts/combat.gd")
const Economy=preload("res://scripts/economy.gd")
const Guild=preload("res://scripts/guilds.gd")
var failures:Array=[]
var initial_identity:Dictionary={}
var initial_player:Dictionary={}
var last_sessions:Dictionary={}
var last_playtime:Dictionary={}
var ever_active:Dictionary={}
var ever_day_off:Dictionary={}
var returned_after_off:Dictionary={}
var prior_day_active:Dictionary={}
var sample_times:Array[float]=[]
var online_by_hour:Dictionary={}
var started=0

func check(ok:bool,msg:String)->void:
	if not ok:
		failures.append(msg)
		print("FAIL ",msg)

func _initialize()->void:
	var args=OS.get_cmdline_user_args()
	var seed_value=int(args[0]) if args.size()>0 else 20261225
	var horizon=int(args[1]) if args.size()>1 else 20220
	var game=GameScript.new()
	game.save_enabled=false
	game.season_days=7
	game.save_path="user://world_soak_%d.save"%seed_value
	game.create_character("Отсутствующий герой",0,"warrior","Рубеж","f2p",seed_value)
	game.offline_catchup_active=true
	for actor in game.npcs:
		initial_identity[actor["id"]]=JSON.stringify({"nick":actor["nick"],"identity":actor.get("identity",{}),"profile":actor.get("profile",{}),"class_id":actor["class_id"]})
		last_sessions[actor["id"]]=int(actor.get("metrics",{}).get("sessions",0))
		last_playtime[actor["id"]]=0.0
	initial_player=game.player.duplicate(true)
	check(game.npcs.size()==1000,"initial roster count")
	started=Time.get_ticks_msec()
	var days_distribution:Dictionary={}
	var weekdays:Array[int]=[0,0,0,0,0,0,0]
	for actor in game.npcs:
		var days=int(actor.get("schedule",{}).get("active_days",7))
		days_distribution[days]=int(days_distribution.get(days,0))+1
		var mask=int(actor.get("schedule",{}).get("week_mask",127))
		for d in 7:
			if (mask & (1<<d))!=0:weekdays[d]+=1
	check(int(weekdays.max())-int(weekdays.min())<120,"independent weekly days avoid synchronized population")
	print("SOAK_START seed=",seed_value," horizon=",horizon," season_days=",game.season_days," initial_online=",World.online_count(game)," weekly_days=",days_distribution," weekday_available=",weekdays)
	while game.time_min<float(horizon):
		var t=Time.get_ticks_usec()
		game.advance_minutes(1,false)
		sample_times.append(float(Time.get_ticks_usec()-t)/1000.0)
		var minute=int(game.time_min)
		if minute%60==0:
			var hour=int(game.calendar_minutes()/60.0)%24
			if not online_by_hour.has(hour):online_by_hour[hour]=[]
			online_by_hour[hour].append(World.online_count(game))
		if minute%360==0:
			print("SOAK_PROGRESS min=",minute," online=",World.online_count(game)," season=",game.season_state.get("index",-1)," wall_s=",float(Time.get_ticks_msec()-started)/1000.0)
		if minute%1440==0 or minute==horizon:
			_audit(game,minute)
			_report(game,minute)
			if minute==1440 or minute%10080==0 or minute==horizon:
				_save_check(game,minute,minute%10080==0 or minute==horizon)
	# Audit after deterministic cloned continuation at final checkpoint.
	_audit(game,int(game.time_min))
	var hours:Dictionary={}
	for hour in online_by_hour:
		var arr:Array=online_by_hour[hour]
		var sum=0.0
		for value in arr:sum+=float(value)
		hours[hour]=sum/arr.size()
	var night=0.0
	var evening=0.0
	for hour in [2,3,4,5]:night+=float(hours.get(hour,0))/4.0
	for hour in [17,18,19,20,21,22]:evening+=float(hours.get(hour,0))/6.0
	check(evening>night+50.0,"natural night/evening activity")
	sample_times.sort()
	var sum_ms=0.0
	for value in sample_times:sum_ms+=value
	print("SOAK_PERF ticks=",sample_times.size()," elapsed_s=",float(Time.get_ticks_msec()-started)/1000.0," mean_ms=",sum_ms/sample_times.size()," p50=",sample_times[int(sample_times.size()*0.5)]," p95=",sample_times[int(sample_times.size()*0.95)]," p99=",sample_times[int(sample_times.size()*0.99)]," max=",sample_times[-1]," estimated_x20_cpu_percent=",sum_ms/sample_times.size()/30.0," evening_avg=",evening," overnight_avg=",night)
	print("SOAK_SEASONS ",game.season_state.get("history",[]).map(func(h):return {"index":h["index"],"matches":h["matches"],"pve":h["pve_attempts"],"spent":h["spent"],"champion":h["leaders"][0]["nick"],"rating":h["leaders"][0]["rating"]}))
	if horizon>=4320:
		check(ever_day_off.size()>50 and returned_after_off.size()>20,"real multi-day absence and returns")
		print("SOAK_CHURN inactive_actors=",ever_day_off.size()," returned_after_day_off=",returned_after_off.size())
	print("SOAK_RESULT ","PASS" if failures.is_empty() else "FAIL"," failures=",failures.size())
	if args.size()<3 or str(args[2])!="keep":DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	game.free()
	quit(0 if failures.is_empty() else 1)

func _owned(item:Dictionary,owners:Dictionary,where:String)->void:
	var id=str(item.get("id",""))
	check(not id.is_empty(),"item id exists "+where)
	if id.is_empty():return
	check(not owners.has(id),"duplicate owned item "+id+" "+where)
	owners[id]=where

func _audit(game,minute:int)->void:
	var career=int(game.player["rating"])
	var season_rating=int(game.player.get("season",{}).get("rating",1000))
	var wins=int(game.player.get("wins",0))
	var losses=int(game.player.get("losses",0))
	var owners:Dictionary={}
	var seen:Dictionary={}
	var nicks:Dictionary={}
	var membership:Dictionary={}
	for actor in game.npcs:
		var id=str(actor["id"])
		check(not seen.has(id) and initial_identity.has(id),"unique permanent NPC "+id)
		seen[id]=true
		check(not nicks.has(str(actor["nick"])),"unique nickname "+str(actor["nick"]))
		nicks[str(actor["nick"])]=true
		check(JSON.stringify({"nick":actor["nick"],"identity":actor.get("identity",{}),"profile":actor.get("profile",{}),"class_id":actor["class_id"]})==initial_identity[id],"stable identity "+id)
		for key in ["gold","crystals","budget","donated","xp"]:check(int(actor.get(key,0))>=0,"wallet nonnegative "+id+":"+key)
		check(int(actor["initial_budget"])+int(actor.get("budget_income",0))==int(actor["budget"])+int(actor["donated"]),"donation budget conserved "+id)
		check(int(actor["vip"])==Economy.vip_for_spending(int(actor["donated"])),"vip follows actual spending "+id)
		check(int(actor.get("budget",0))<=int(actor.get("wallet_cap",0)),"finite allowance wallet cap "+id)
		var income=0;var period=-1
		for entry in actor.get("wallet_income_ledger",[]):
			income+=int(entry["amount"]);check(int(entry["period"])>period,"unique chronological income receipt "+id);period=int(entry["period"])
		if int(actor.get("wallet_income_entries",0))<=104:check(income==int(actor.get("budget_income",0)),"income receipts exact "+id)
		if int(actor["initial_budget"])==0:check(int(actor.get("budget_income",0))==0,"F2P never replenished "+id)
		check(float(actor.get("burnout",0))>=0.0 and float(actor.get("burnout",0))<=1.0,"burnout bounds "+id)
		check(int(actor["level"])<=Economy.MAX_LEVEL and game.energy_of(actor)>=0 and game.energy_of(actor)<=100,"level/energy cap "+id)
		if int(actor.get("metrics",{}).get("elite_wins",0))>0:check(Combat.mode_unlocked(actor,"elite"),"elite real unlock prerequisites")
		if int(actor.get("metrics",{}).get("heroic_wins",0))>0:check(Combat.mode_unlocked(actor,"heroic"),"heroic real unlock prerequisites")
		career+=int(actor["rating"])
		season_rating+=int(actor.get("season",{}).get("rating",1000))
		wins+=int(actor.get("wins",0));losses+=int(actor.get("losses",0))
		for item in actor.get("inventory",[]):_owned(item,owners,id+"/inventory")
		for item in actor.get("equipment",{}).values():
			if not item.is_empty():_owned(item,owners,id+"/equipment")
	for item in game.player.get("inventory",[]):_owned(item,owners,"player/inventory")
	for item in game.player.get("equipment",{}).values():
		if not item.is_empty():_owned(item,owners,"player/equipment")
	check(seen.size()==1000,"roster remains 1000")
	check(career==1001000 and season_rating==1001000,"career and season Elo conservation")
	check(wins==losses,"actual paired individual outcomes")
	for key in initial_player:
		if key not in ["season","season_history","cosmetic_achievements"]:check(game.player.get(key)==initial_player[key],"absent player unchanged "+key)
	check(game.player.get("cosmetic_achievements",{}).get("raid_receipts",{})==initial_player.get("cosmetic_achievements",{}).get("raid_receipts",{}),"absent player no raid cosmetic achievements")
	for guild in game.guilds:
		var gid=str(guild["id"])
		check(guild["members"].size()<=Guild.capacity(guild),"guild capacity "+gid)
		check(guild["members"].has(guild["leader_id"]),"guild leader member "+gid)
		check(int(guild["treasury"])>=0,"guild treasury bound "+gid)
		for member in guild["members"]:
			var actor=game.get_actor(str(member))
			check(not membership.has(member) and not actor.is_empty() and str(actor.get("guild_id",""))==gid,"guild membership "+str(member))
			membership[member]=gid
		for item in guild.get("bank",[]):_owned(item,owners,gid+"/bank")
	for actor in game.npcs:
		if not str(actor.get("guild_id","")).is_empty():check(membership.get(actor["id"],"")==actor["guild_id"],"actor membership pointer")
	for lot in game.auction_state.get("listings",[]):
		_owned(lot["item"],owners,str(lot["id"])+"/escrow")
		check(not game.get_actor(str(lot["seller_id"])).is_empty(),"actual seller")
		check((int(lot["highest_bid"])==0 and str(lot["bidder_id"]).is_empty()) or (int(lot["highest_bid"])>0 and not game.get_actor(str(lot["bidder_id"])).is_empty() and str(lot["bidder_id"])!=str(lot["seller_id"])),"actual bid/escrow")
		check(float(lot["expires_at"])>float(game.time_min),"expired auction removed")
	for amount in game.auction_state.get("pending_gold",{}).values():check(int(amount)>=0,"pending auction credit nonnegative")
	for h in game.auction_state.get("history",[]):
		if str(h.get("status",""))=="sold":check(int(h.get("price",0))>0 and str(h.get("buyer_id",""))!=str(h.get("seller_id","")),"actual sale result")
	var parties:Dictionary={}
	for party in game.parties:
		var pid=str(party["id"])
		check(party["members"].size()<=int(party.get("capacity",5)),"party capacity "+pid)
		check(party["members"].has(party["leader_id"]),"party leader member "+pid)
		for id in party["members"]:
			var a:Dictionary=game.get_actor(str(id))
			check(str(id)!="player" and not a.is_empty() and not parties.has(id) and str(a.get("party_id",""))==pid,"canonical offline NPC party membership "+str(id))
			parties[id]=pid
	for actor in game.npcs:
		if not str(actor.get("party_id","")).is_empty():check(parties.get(actor["id"],"")==actor["party_id"],"actor party pointer "+str(actor["id"]))
		var stats:Dictionary=actor.get("combat_stats_totals",{})
		var history:Array=actor.get("combat_stats_history",[])
		check(history.size()<=24 and int(stats.get("battles",0))>=history.size(),"bounded genuine combat history")
		check(int(stats.get("battles",0))==int(stats.get("wins",0))+int(stats.get("losses",0)),"actual stats wins + losses match battles")
		var seen_receipts:Dictionary={}
		for entry in history:
			var receipt=str(entry.get("receipt",""))
			check(not receipt.is_empty() and not seen_receipts.has(receipt),"unique battle report receipt "+str(actor["id"]))
			seen_receipts[receipt]=true
	var archives:Array=game.season_state.get("history",[])
	check(archives.size()==floori(float(minute)/10080.0),"real 7-day season boundaries")
	for h in archives:
		var idx=int(h["index"])
		var matches=int(game.player["season_history"][idx]["wins"])
		for a in game.npcs:matches+=int(a["season_history"][idx]["wins"])
		check(matches==int(h["matches"]),"actual season total matches")
		for a in game.npcs:
			var receipt:Dictionary=a.get("cosmetic_achievements",{}).get("season_receipts",{}).get(str(idx),{})
			var actual:Dictionary=a["season_history"][idx]
			check(int(receipt.get("rank",-1))==int(actual.get("rank",-2)) and int(receipt.get("wins",-1))==int(actual.get("wins",-2)),"exact season cosmetic proof")
	print("SOAK_AUDIT min=",minute," unique_owned_items=",owners.size()," guild_members=",membership.size()," failures=",failures.size())

func _report(game,minute:int)->void:
	var total_spent=0
	var whales=0
	var vip8=0
	var f2p_count=0
	var f2p_level=0
	var f2p_max=0
	var f2p_power=0.0
	var whale_power=0.0
	var pve=0
	var pvp=0
	var mythics=0
	var sets=0
	var collections=0
	var elite=0
	var heroic=0
	var hero_cleared=0
	var relations=0
	var memories=0
	var inv_count=0
	var sessions=0
	var returned=0
	var daily_active=0
	var stable=0.0
	var volatile=0.0
	var stable_n=0
	var volatile_n=0
	var changed_focus=0
	var long_returns=0
	var seasonal_breaks=0
	var burnout_breaks=0;var burnout_high=0;var burnout_peak=0.0;var wallet_income=0;var party_fights=0;var shared_wins=0;var friends=0;var battle_reports=0
	for a in game.npcs:
		var metrics:Dictionary=a.get("metrics",{})
		total_spent+=int(a["donated"])
		wallet_income+=int(a.get("budget_income",0));burnout_breaks+=int(a.get("burnout_breaks",0));burnout_peak=maxf(burnout_peak,float(a.get("burnout_peak",0.0)))
		if float(a.get("burnout",0.0))>0.6:burnout_high+=1
		party_fights+=int(metrics.get("party_fights",0));shared_wins+=int(a.get("social_reputation",{}).get("shared_wins",0))
		for bond in a.get("relations",{}).values():
			if str(bond.get("kind",""))=="Друг":friends+=1
		if int(a["initial_budget"])==0:
			f2p_count+=1;f2p_level+=int(a["level"]);f2p_max=maxi(f2p_max,int(a["level"]));f2p_power+=Combat.power(a)
		if str(a.get("archetype",""))=="Кит":
			whales+=1;whale_power+=Combat.power(a)
			if int(a["vip"])>=8:vip8+=1
		pve+=int(metrics.get("pve_attempts",0));pvp+=int(a.get("wins",0));mythics+=int(metrics.get("mythic_drops",0))
		sets+=int(metrics.get("set_drops",0));collections+=int(metrics.get("collections_completed",0))
		if int(metrics.get("elite_wins",0))>0:elite+=1
		if int(metrics.get("heroic_wins",0))>0:heroic+=1
		if World._dungeons_complete(a,"heroic"):hero_cleared+=1
		relations+=a.get("relations",{}).size();memories+=a.get("memory",[]).size();inv_count+=a.get("inventory",[]).size()
		var current_sessions=int(metrics.get("sessions",0));sessions+=current_sessions
		if current_sessions>int(last_sessions[a["id"]]):returned+=1
		var active=float(a.get("playtime_min",0))>float(last_playtime[a["id"]])+1.0
		var id=str(a["id"])
		if active:
			daily_active+=1
			if ever_active.has(id) and prior_day_active.has(id) and not bool(prior_day_active[id]):returned_after_off[id]=true
			ever_active[id]=true
		else:ever_day_off[id]=true
		prior_day_active[id]=active
		long_returns+=int(metrics.get("long_returns",0))
		if float(a.get("break_until",0.0))>float(game.time_min):seasonal_breaks+=1
		last_sessions[a["id"]]=current_sessions;last_playtime[a["id"]]=float(a.get("playtime_min",0))
		var ident:Dictionary=a.get("identity",{})
		var season:Dictionary=a.get("season",{})
		if float(ident.get("stability",0.5))>0.8:stable+=absf(float(season.get("activity_mult",1.0))-1.0);stable_n+=1
		elif float(ident.get("stability",0.5))<0.25:volatile+=absf(float(season.get("activity_mult",1.0))-1.0);volatile_n+=1
		if str(season.get("focus",""))!=str(ident.get("preferred_activity","")):changed_focus+=1
	var raids=0;var raid_wins=0;var guild_wins=0;var guild_members=0;var guild_level=0;var mass_wins=0
	for g in game.guilds:
		raids+=int(g.get("raid_count",0));raid_wins+=int(g.get("raid_wins",0));guild_wins+=int(g.get("wins",0));guild_members+=g["members"].size();guild_level+=int(g["level"]);mass_wins+=int(g.get("mass_wins",0))
	var chat_speakers:Dictionary={};var chat_messages:Dictionary={};var channels:Dictionary={}
	for msg in game.chat:
		var id=str(msg.get("actor_id",""))
		if id.begins_with("npc_"):
			check(initial_identity.has(id),"chat actual NPC")
			chat_speakers[id]=true;chat_messages[str(msg["text"])]=true
		var channel=str(msg.get("channel","Мир"));channels[channel]=int(channels.get(channel,0))+1
		var ctx:Variant=msg.get("context",{})
		if ctx is Dictionary and str(ctx.get("kind",""))=="combat_report":battle_reports+=1
	var top:Array=[]
	for a in World.leaderboard(game,"rating",5):top.append({"nick":a["nick"],"elo":a["rating"],"level":a["level"],"spent":a["donated"],"vip":a["vip"]})
	var sold=0
	for h in game.auction_state.get("history",[]):
		if str(h.get("status",""))=="sold":sold+=1
	print("SOAK_DAY min=",minute," season=",game.season_state["index"]," online=",World.online_count(game)," active_since_checkpoint=",daily_active," inactive_since_checkpoint=",1000-daily_active," returned=",returned," multi_day_returns=",long_returns," seasonal_breaks=",seasonal_breaks," sessions=",sessions," pve=",pve," pvp=",pvp," myths=",mythics," sets=",sets," collections=",collections," elite_players=",elite," heroic_players=",heroic," heroic_cleared=",hero_cleared," spent=",total_spent," whales=",whales," vip8+=",vip8," f2p_avg_lv=",float(f2p_level)/maxi(1,f2p_count)," f2p_max=",f2p_max," f2p_avg_power=",f2p_power/maxi(1,f2p_count)," whale_avg_power=",whale_power/maxi(1,whales)," guilds=",game.guilds.size()," guild_members=",guild_members," guild_avg_lv=",float(guild_level)/maxi(1,game.guilds.size())," raids=",raids," raid_wins=",raid_wins," guild_wars=",guild_wins," mass_wars=",mass_wins," auction_posted=",int(game.auction_state.get("next_id",1))-1," auction_active=",game.auction_state.get("listings",[]).size()," sold_retained=",sold," fees=",game.auction_state.get("fees_collected",0)," unique_speakers=",chat_speakers.size()," unique_chat=",chat_messages.size()," channels=",channels," relations=",relations," memories=",memories," inventory_items=",inv_count," stable_shift=",stable/maxi(1,stable_n)," volatile_shift=",volatile/maxi(1,volatile_n)," focus_changed=",changed_focus," top=",top)

	print("SOAK_LIFE min=",minute," burnout_breaks=",burnout_breaks," burnout_high=",burnout_high," burnout_peak=",burnout_peak," income=",wallet_income," party_participations=",party_fights," shared_wins=",shared_wins," friend_links=",friends," visible_combat_reports=",battle_reports)

func _save_check(game,minute:int,replay:bool)->void:
	game.offline_catchup_active=false
	game.save_enabled=true
	var start=Time.get_ticks_msec()
	check(game.save_game(),"compressed save checkpoint")
	var compressed=FileAccess.open(game.save_path,FileAccess.READ)
	var packed_size=compressed.get_length() if compressed!=null else 0
	compressed=null
	var unpacked=FileAccess.open_compressed(game.save_path,FileAccess.READ,FileAccess.COMPRESSION_ZSTD)
	var raw_size=unpacked.get_length() if unpacked!=null else 0
	unpacked=null
	var elapsed=Time.get_ticks_msec()-start
	game.offline_catchup_active=true
	game.save_enabled=false
	print("SOAK_SAVE min=",minute," compressed_bytes=",packed_size," raw_bytes=",raw_size," save_ms=",elapsed)
	if not replay:return
	var clone=GameScript.new()
	clone.save_path=game.save_path
	clone.save_enabled=false
	check(clone.load_game(false,false),"compressed load")
	check(clone.npcs==game.npcs and clone.guilds==game.guilds and clone.auction_state==game.auction_state and clone.parties==game.parties and clone.season_state==game.season_state and clone.rng.state==game.rng.state,"all state roundtrip")
	clone.offline_catchup_active=true
	game.advance_minutes(5,false);clone.advance_minutes(5,false)
	check(clone.npcs==game.npcs and clone.guilds==game.guilds and clone.auction_state==game.auction_state and clone.parties==game.parties and clone.season_state==game.season_state and clone.rng.state==game.rng.state and clone.chat==game.chat and clone.events==game.events,"deterministic continuation after compressed save")
	clone.free()
	print("SOAK_REPLAY min=",minute," +5 minutes matched")
