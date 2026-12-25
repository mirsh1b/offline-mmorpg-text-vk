extends SceneTree

const World = preload("res://scripts/world.gd")
const GameScript = preload("res://scripts/game.gd")
const Combat = preload("res://scripts/combat.gd")
const Economy = preload("res://scripts/economy.gd")
var failures: Array = []

func _check(condition: bool, what: String) -> void:
	if not condition:
		failures.append(what)
		print("FAIL: ", what)

func _initialize() -> void:
	var args = OS.get_cmdline_user_args()
	var seed_value = int(args[0]) if args.size() > 0 else 438731
	var horizon = int(args[1]) if args.size() > 1 else 1440
	var expected_npcs = 1000
	var season_days = int(args[2]) if args.size() > 2 else 7
	var game = GameScript.new()
	game.season_days=season_days
	game.save_enabled = false
	var created: Dictionary = game.create_character("Тестировщик", 0, "warrior", "Проверка", "f2p", seed_value)
	print("WORLD_SIM seed=",seed_value," horizon=",horizon)
	_check(created.get("ok", false), "create")
	_check(game.npcs.size() == expected_npcs, "exactly 1000 NPCs")
	var ids = {}
	var nicks = {}
	var archetypes = {}
	var identities = {}
	var immutable = {}
	var preferences = {}
	var budgets: Array = []
	for a in game.npcs:
		ids[a["id"]] = true
		nicks[a["nick"]] = true
		archetypes[a["archetype"]] = int(archetypes.get(a["archetype"],0)) + 1
		identities[JSON.stringify(a.get("identity",{}))]=true
		immutable[a["id"]]=JSON.stringify({"identity":a.get("identity",{}),"profile":a.get("profile",{})})
		var pref=str(a.get("identity",{}).get("preferred_activity",""))
		preferences[pref]=int(preferences.get(pref,0))+1
		if int(a["initial_budget"])>0: budgets.append(int(a["initial_budget"]))
		_check(int(a["level"]) == 1 and int(a["donated"]) == 0 and int(a["vip"]) == 0 and int(a["rating"]) == 1000, "fresh start "+str(a["nick"]))
	_check(ids.size() == expected_npcs and nicks.size() == expected_npcs, "all identities permanent unique")
	budgets.sort()
	print("ROSTER archetypes=",archetypes," budget_count=",budgets.size()," budget_median=",budgets[budgets.size()/2] if not budgets.is_empty() else 0," budget_max=",budgets[-1] if not budgets.is_empty() else 0)
	_check(identities.size()==expected_npcs and preferences.size()>=5,"unique persistent personalities and preferences")
	print("PERSONALITIES unique=",identities.size()," preferences=",preferences)
	var start = Time.get_ticks_msec()
	var per_minute_ms: Array[float] = []
	var checkpoints = [30,120,360,1440,1800,2880,4320]
	var hourly_online: Array = []
	for minute in range(1, horizon + 1):
		var tick_start = Time.get_ticks_usec()
		game.advance_minutes(1)
		per_minute_ms.append(float(Time.get_ticks_usec() - tick_start) / 1000.0)
		if minute % 60 == 0:
			hourly_online.append({"hour":int(game.calendar_minutes()/60.0)%24,"online":World.online_count(game)})
		if minute in checkpoints or minute == horizon:
			_report(game, minute, start)
	var total_elapsed = float(Time.get_ticks_msec() - start)
	per_minute_ms.sort()
	if horizon >= 1440:
		var night = 0.0
		var evening = 0.0
		var night_count = 0
		var evening_count = 0
		for h in hourly_online:
			if int(h["hour"]) >= 2 and int(h["hour"]) <= 5:
				night += float(h["online"])
				night_count += 1
			if int(h["hour"]) >= 17 and int(h["hour"]) <= 22:
				evening += float(h["online"])
				evening_count += 1
		print("SCHEDULE hourly=",hourly_online," evening_mean=",evening/evening_count," night_mean=",night/night_count)
		_check(evening/evening_count > night/night_count + 30.0, "day/night activity waves")
	print("PERFORMANCE mean_ms_per_world_min=",total_elapsed / horizon," p50=",per_minute_ms[horizon / 2]," p95=",per_minute_ms[mini(horizon - 1, int(horizon * 0.95))]," max=",per_minute_ms[-1]," estimated_cpu_percent_x20=",total_elapsed / horizon / 30.0)
	var total_rating = int(game.player["rating"])
	var season_rating = int(game.player.get("season",{}).get("rating",1000))
	var total_wins = int(game.player["wins"])
	var total_losses = int(game.player["losses"])
	var f2p_max = 0
	var whale_8 = 0
	var mythic_whales = 0
	var donor_total = 0
	var sessions_sum = 0
	var playtime_total = 0.0
	for a in game.npcs:
		_check(ids.has(a["id"]) and nicks.has(a["nick"]), "permanent identity")
		_check(immutable[a["id"]]==JSON.stringify({"identity":a.get("identity",{}),"profile":a.get("profile",{})}),"permanent personal traits")
		season_rating += int(a.get("season",{}).get("rating",1000))
		_check(int(a["gold"]) >= 0 and int(a["crystals"]) >= 0 and int(a["budget"]) >= 0 and int(a["xp"]) >= 0, "nonnegative economy "+str(a["nick"]))
		_check(int(a["initial_budget"])+int(a.get("budget_income",0)) == int(a["budget"]) + int(a["donated"]), "budget conservation "+str(a["nick"]))
		_check(Economy.vip_for_spending(int(a["donated"])) == int(a["vip"]), "VIP buys only "+str(a["nick"]))
		total_rating += int(a["rating"])
		total_wins += int(a["wins"])
		total_losses += int(a["losses"])
		if int(a["initial_budget"]) == 0:
			f2p_max = maxi(f2p_max, int(a["level"]))
		if str(a["archetype"]) == "Кит":
			if int(a["vip"]) >= 8:
				whale_8 += 1
			if int(a["metrics"]["mythic_drops"]) > 0:
				mythic_whales += 1
		donor_total += int(a["donated"])
		sessions_sum += int(a["metrics"].get("sessions",0))
		playtime_total += float(a.get("playtime_min",0))
		_check(float(a.get("fatigue",0))>=0 and float(a.get("fatigue",0))<=1.0, "fatigue bound")
		_check(int(game.energy_of(a))>=0 and int(game.energy_of(a))<=100,"energy bound")
	_check(total_rating == (expected_npcs + 1) * 1000, "zero-sum Elo")
	_check(season_rating == (expected_npcs + 1) * 1000, "zero-sum season Elo")
	var expected_seasons=floori(float(horizon)/(season_days*1440.0))
	_check(int(game.season_state.get("index",0))==expected_seasons and game.season_state.get("history",[]).size()==expected_seasons,"season boundaries and actual archives")
	if expected_seasons>0:
		var stable=0.0
		var unstable=0.0
		var n_stable=0
		var n_unstable=0
		var changed_focus=0
		for a in game.npcs:
			var identity:Dictionary=a["identity"]
			var season:Dictionary=a["season"]
			_check(a.get("season_history",[]).size()==expected_seasons,"personal season archive")
			if float(identity["stability"])>0.8:
				stable += absf(float(season["activity_mult"])-1.0);n_stable+=1
			elif float(identity["stability"])<0.25:
				unstable+=absf(float(season["activity_mult"])-1.0);n_unstable+=1
			if str(season["focus"])!=str(identity["preferred_activity"]):changed_focus+=1
		_check(n_stable>0 and n_unstable>0 and unstable/n_unstable>stable/n_stable,"stable vs volatile seasonal rhythms")
		for archive in game.season_state["history"]:
			var index=int(archive["index"])
			var actual_matches=0
			for a in game.npcs: actual_matches+=int(a["season_history"][index]["wins"])
			actual_matches+=int(game.player["season_history"][index]["wins"])
			_check(actual_matches==int(archive["matches"]),"archive counts real matches")
		print("SEASONS count=",expected_seasons," stable_mean_shift=",stable/n_stable," volatile_mean_shift=",unstable/n_unstable," changed_focus=",changed_focus," archive=",game.season_state["history"].map(func(x):return {"index":x["index"],"matches":x["matches"],"leader":x["leaders"][0]["nick"],"elo":x["leaders"][0]["rating"]}))
	_check(total_wins == total_losses and total_wins > (5 if horizon < 360 else 100), "actual arena history balances")
	_check(f2p_max >= (2 if horizon < 360 else 10), "real non-donor progression")
	if horizon >= 120:
		_check(donor_total > 50000, "wealthy NPCs actually buy currency")
	if horizon >= 1440:
		_check(sessions_sum >= expected_npcs and playtime_total < expected_npcs * 1440.0 * 0.6, "NPC logout, rest and return")
		print("SESSIONS ",sessions_sum," mean_playtime=",playtime_total/expected_npcs)
	if not game.guilds.is_empty():
		var membership = {}
		var guild_levels = 0
		var guild_bank = 0
		var guild_wins = 0
		var guild_losses = 0
		var raid_count = 0
		var raid_wins = 0
		for guild in game.guilds:
			guild_levels += int(guild.get("level",1))
			guild_bank += guild.get("bank",[]).size()
			guild_wins += int(guild.get("wins",0))
			guild_losses += int(guild.get("losses",0))
			raid_count += int(guild.get("raid_count",0))
			raid_wins += int(guild.get("raid_wins",0))
			_check(int(guild.get("treasury",0)) >= 0,"guild treasury bound")
			_check(guild.get("members",[]).has(guild.get("leader_id","")),"guild leader member")
			for member_id in guild.get("members",[]):
				_check(not membership.has(member_id),"single guild membership")
				membership[member_id] = str(guild["id"])
				var a = game.get_actor(str(member_id))
				_check(not a.is_empty() and str(a.get("guild_id","")) == str(guild["id"]),"bidirectional guild member")
		for a in game.npcs:
			if not str(a.get("guild_id","")).is_empty():
				_check(membership.has(a["id"]) and membership[a["id"]]==str(a["guild_id"]),"bidirectional actor membership")
		print("GUILDS count=",game.guilds.size()," members=",membership.size()," avg_level=",float(guild_levels)/game.guilds.size()," bank_items=",guild_bank," war_wins=",guild_wins," war_losses=",guild_losses," raids=",raid_count," raid_wins=",raid_wins)
		if horizon >= 1440:
			_check(raid_count > 0 and raid_wins > 0,"NPC real guild raids evolve")
			_check(guild_wins == guild_losses and guild_wins > 0,"guild wars actual matched outcomes")
	var listing_count=game.auction_state.get("listings",[]).size()
	var sold=0
	for sale in game.auction_state.get("history",[]):
		if str(sale.get("status",""))=="sold":sold+=1
	print("AUCTION active=",listing_count," sold_history=",sold," fees=",game.auction_state.get("fees_collected",0))
	var relation_count=0
	var unique_speakers={}
	var unique_messages={}
	var channels={}
	for a in game.npcs: relation_count += a.get("relations",{}).size()
	for msg in game.chat:
		var id=str(msg.get("actor_id",""))
		if id.begins_with("npc_"):
			_check(ids.has(id),"chat refers to real NPC")
			unique_speakers[id]=true
			unique_messages[str(msg["text"])]=true
		var ch=str(msg.get("channel","Мир"))
		channels[ch]=int(channels.get(ch,0))+1
	print("SOCIAL relations=",relation_count," speakers=",unique_speakers.size()," unique_messages=",unique_messages.size()," channels=",channels)
	_check(relation_count>0 and unique_speakers.size()>2,"actual social connections and varied speech")
	var candidates = World.arena_opponents(game, game.player, 5)
	_check(candidates.size() == 5, "arena candidate count")
	for a in candidates:
		_check(ids.has(a["id"]), "no generated adversary")
	# Reload exact authoritative state, including RNG and pending actor schedules.
	if horizon == 120:
		game.save_path = "user://world_test_%d.save" % seed_value
		game.save_enabled = true
		_check(game.save_game(), "save complete world")
		var reloaded = GameScript.new()
		reloaded.save_path = game.save_path
		reloaded.save_enabled = false
		_check(reloaded.load_game(), "restore complete world")
		_check(game.npcs == reloaded.npcs and game.guilds == reloaded.guilds and game.auction_state == reloaded.auction_state and game.season_state == reloaded.season_state and game.rng.state == reloaded.rng.state, "NPC inventory/history/schedule/RNG roundtrip")
		game.advance_minutes(30)
		reloaded.advance_minutes(30)
		_check(game.npcs == reloaded.npcs and game.guilds == reloaded.guilds and game.auction_state == reloaded.auction_state and game.season_state == reloaded.season_state and game.player == reloaded.player and game.events == reloaded.events and game.chat == reloaded.chat and game.rng.state == reloaded.rng.state, "deterministic continuation after save")
		reloaded.free()
		# During catch-up, the human must not gain or lose PvP stats/resources.
		var player_before: Dictionary = game.player.duplicate(true)
		game.offline_catchup_active = true
		game.advance_minutes(60)
		game.offline_catchup_active = false
		_check(game.player == player_before, "offline catch-up: no player challenges or rewards")
		DirAccess.remove_absolute(ProjectSettings.globalize_path(game.save_path))
	print("WORLD_SIM ", "PASS" if failures.is_empty() else "FAIL", " failures=", failures.size(), " total_wins=",total_wins," f2p_max=",f2p_max," whale8=",whale_8," mythic_whales=",mythic_whales," total_spent=",donor_total)
	game.free()
	quit(0 if failures.is_empty() else 1)

func _report(game, target: int, start: int) -> void:
	var levels = 0
	var f2p_levels = 0
	var f2p_count = 0
	var f2p_max = 0
	var donor_count = 0
	var spent = 0
	var matches = 0
	var mythics = 0
	var rich: Array = []
	var pve = 0
	var vip_counts = {}
	for a in game.npcs:
		levels += int(a["level"])
		spent += int(a["donated"])
		matches += int(a["wins"])
		mythics += int(a["metrics"]["mythic_drops"])
		pve += int(a["metrics"]["dungeon_wins"])
		var vip = str(a["vip"])
		vip_counts[vip] = int(vip_counts.get(vip, 0)) + 1
		if int(a["initial_budget"]) == 0:
			f2p_count += 1
			f2p_levels += int(a["level"])
			f2p_max = maxi(f2p_max,int(a["level"]))
		else:
			donor_count += 1
		if a["archetype"] == "Кит":
			rich.append({"nick":a["nick"],"vip":a["vip"],"spent":a["donated"],"budget":a["budget"],"level":a["level"],"mythics":a["metrics"]["mythic_drops"],"weapon":a["equipment"].get("weapon",{}).get("rarity",-1),"elo":a["rating"],"power":Combat.power(a)})
	var top: Array = []
	for a in World.leaderboard(game,"rating",5):
		top.append({"nick":a["nick"],"elo":a["rating"],"level":a["level"],"vip":a["vip"],"spent":a["donated"]})
	print("SNAPSHOT min=",target," online=",World.online_count(game)," avg_level=",float(levels)/game.npcs.size()," f2p_avg=",float(f2p_levels)/f2p_count," f2p_max=",f2p_max," total_spent=",spent," pve_wins=",pve," arena_wins=",matches," mythic_drops=",mythics," ms=",Time.get_ticks_msec()-start)
	print("VIP ", vip_counts, " WHALES ", rich, " TOP ",top)
