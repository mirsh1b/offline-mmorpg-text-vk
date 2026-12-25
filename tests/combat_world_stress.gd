extends SceneTree
# Independent QA on actual persistent inhabitants; uses only the existing gameplay
# APIs and read-only Combat probes. No NPC receives synthetic loot, XP or rating.
const GameScript = preload("res://scripts/game.gd")
const Combat = preload("res://scripts/combat.gd")
const Economy = preload("res://scripts/economy.gd")
const World = preload("res://scripts/world.gd")
var failures: int = 0

func _check(condition: bool, message: String) -> void:
	if not condition:
		failures += 1
		push_error(message)

func _create(seed_value: int):
	var game = GameScript.new()
	game.save_enabled = false
	var created: Dictionary = game.create_character("QA Fighter",0,"mage","QA Stress","f2p",seed_value)
	_check(bool(created.get("ok",false)), "world creation")
	_check(game.npcs.size()==GameScript.NPC_COUNT, "exact population")
	return game

func _role(actor: Dictionary) -> String:
	if actor.get("archetype","")=="Кит":
		return "whale"
	if int(actor.get("initial_budget",0)) > 0:
		return "donor"
	return "f2p"

func _metric_record() -> Dictionary:
	return {
		"count":0,"online":0,"level":0,"max_level":0,"power":0,"rating":0,"highest_elo":0,
		"spent":0,"pve_wins":0,"pve_losses":0,"pvp_wins":0,"pvp_losses":0,
		"sessions":0,"hours":0.0,"cleared_stages":0,"campaigns":0,
		"vip8":0,"mythic_equipped":0,
	}
func _check_actor(game, a: Dictionary, minute: int) -> void:
	var nick: String = str(a["nick"])
	var st: Dictionary = Combat.stats(a)
	for key in Combat.STAT_KEYS:
		_check(is_finite(float(st[key])), "finite combat stat %s %s" % [nick,key])
	_check(float(st["hp"])>=1.0 and float(st["atk"])>=1.0 and float(st["matk"])>=1.0,"positive base combat stats "+nick)
	_check(float(st["def"])>=0.0 and float(st["speed"])>=30.0 and float(st["speed"])<=320.0,"bounded armor/speed "+nick)
	_check(float(st["crit"])>=0.0 and float(st["crit"])<=0.65,"bounded crit "+nick)
	_check(float(st["dodge"])>=0.0 and float(st["dodge"])<=0.5,"bounded dodge "+nick)
	_check(float(st["lifesteal"])>=0.0 and float(st["lifesteal"])<=0.45,"bounded lifesteal "+nick)
	_check(float(st["crit_dmg"])>=1.25 and float(st["crit_dmg"])<=3.5,"bounded critical damage "+nick)
	_check(game.energy_of(a)>=0 and game.energy_of(a)<=100,"energy bounds "+nick)
	_check(float(a.get("fatigue",0.0))>=0.0 and float(a.get("fatigue",0.0))<=1.0,"fatigue bounds "+nick)
	_check(float(a.get("playtime_min",0.0))<=float(minute)+0.01,"impossible playtime "+nick)
	_check(float(a.get("next_action",minute))>=float(minute)-0.02,"stale schedule "+nick)
	if bool(a.get("online",false)):
		_check(float(a.get("session_end",minute))>=float(minute)-0.02,"online beyond session "+nick)
	for item in a["equipment"].values():
		_check(int(item.get("level",0))<=int(a["level"]),"equipped above level "+nick)
		_check(int(item.get("rarity",-1))>=0 and int(item["rarity"])<=5,"invalid equipped rarity "+nick)
	_check(int(a.get("initial_budget",0))==int(a.get("budget",0))+int(a.get("donated",0)),"budget conservation "+nick)
	_check(Economy.vip_for_spending(int(a["donated"]))==int(a["vip"]),"VIP from honest spend "+nick)

func _snapshot(game, minute: int, elapsed_ms: int, seed_value: int) -> Dictionary:
	var groups: Dictionary = {"f2p":_metric_record(),"donor":_metric_record(),"whale":_metric_record()}
	var wins: int = int(game.player.get("wins",0))
	var losses: int = int(game.player.get("losses",0))
	var sum_elo: int = int(game.player.get("rating",1000))
	var current_ids: Dictionary = {}
	var chronotypes: Dictionary = {}
	var resting: int = 0
	var online: int = 0
	var peak: float = 0.0
	for a in game.npcs:
		_check_actor(game,a,minute)
		current_ids[a["id"]] = true
		var m: Dictionary = groups[_role(a)]
		var mt: Dictionary = a["metrics"]
		m["count"] += 1
		m["online"] += 1 if a.get("online",false) else 0
		online += 1 if a.get("online",false) else 0
		resting += 1 if a.get("activity","")=="Отдыхает" else 0
		m["level"] += int(a["level"])
		m["max_level"] = maxi(m["max_level"],int(a["level"]))
		m["power"] += Combat.power(a)
		m["rating"] += int(a["rating"])
		m["highest_elo"] = maxi(m["highest_elo"],int(a["rating"]))
		m["spent"] += int(a["donated"])
		m["pve_wins"] += int(mt.get("dungeon_wins",0))
		m["pve_losses"] += int(mt.get("dungeon_losses",0))
		m["pvp_wins"] += int(a.get("wins",0))
		m["pvp_losses"] += int(a.get("losses",0))
		m["sessions"] += int(mt.get("sessions",0))
		m["hours"] += float(a.get("playtime_min",0.0))/60.0
		peak = maxf(peak,float(a.get("playtime_min",0.0))/60.0)
		var stage_total: int = 0
		for d in a.get("progress",{}):
			stage_total += int(a["progress"][d])
		m["cleared_stages"] += stage_total
		m["campaigns"] += 1 if stage_total>=20 else 0
		m["vip8"] += 1 if int(a["vip"])>=8 else 0
		for item in a["equipment"].values():
			m["mythic_equipped"] += 1 if int(item["rarity"])==5 else 0
		sum_elo += int(a["rating"])
		wins += int(a["wins"])
		losses += int(a["losses"])
		var chr: String = str(a["schedule"].get("chronotype","?"))
		if not chronotypes.has(chr):
			chronotypes[chr] = [0,0]
		chronotypes[chr][0] += 1
		chronotypes[chr][1] += 1 if a.get("online",false) else 0
	_check(current_ids.size()==GameScript.NPC_COUNT,"unique persistent actor IDs")
	_check(sum_elo==(GameScript.NPC_COUNT+1)*1000,"Elo zero sum")
	_check(wins==losses,"actual match results balance")
	var top: Dictionary = {"f2p":0,"donor":0,"whale":0}
	for a in World.leaderboard(game,"rating",20):
		if a["id"]=="player":
			continue
		top[_role(a)] += 1
	var hour: float = fmod(game.calendar_minutes(),1440.0)/60.0
	print("WORLD seed=",seed_value," min=",minute," hour=",snappedf(hour,0.01)," online NPC=",online," resting=",resting," sessions_by_type=",chronotypes," top20=",top," total_arena=",wins," elapsed_ms=",elapsed_ms)
	for label in groups:
		var g: Dictionary = groups[label]
		var count: int = maxi(1,g["count"])
		print(" ",label," n=",g["count"]," lvl=",snappedf(float(g["level"])/count,0.01),"(max ",g["max_level"],")",
			" power_avg=",roundi(float(g["power"])/count)," Elo_avg=",roundi(float(g["rating"])/count)," Elo_max=",g["highest_elo"],
			" spent=",g["spent"]," PvE=",g["pve_wins"],"/",g["pve_losses"],
			" PvP=",g["pvp_wins"],"/",g["pvp_losses"]," sessions=",g["sessions"],
			" avg_playtime_hr=",snappedf(float(g["hours"])/count,0.01)," total_clear=",g["campaigns"]," VIP8=",g["vip8"]," mythic_eq=",g["mythic_equipped"])
	return {"groups":groups,"online":online,"max_playtime_hr":peak,"total_arena":wins,"top":top}

func _controlled_matches(game, seed_value: int, minute: int) -> void:
	var free: Array = []
	var paying: Array = []
	var whales: Array = []
	for a in game.npcs:
		if int(a.get("initial_budget",0))==0:
			free.append({"actor":a,"power":Combat.power(a)})
		elif int(a["donated"])>0:
			var row: Dictionary = {"actor":a,"power":Combat.power(a)}
			paying.append(row)
			if _role(a)=="whale":
				whales.append(row)
	if paying.is_empty() or free.is_empty():
		return
	var before_rng: int = game.rng.state
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + minute*7919
	var whale_wins: int = 0
	var whale_count: int = 0
	var whale_ratio: float = 0.0
	var whale_pairs: int = 0
	for w in whales:
		var choice: Dictionary = {}
		var best: float = INF
		var wa: Dictionary = w["actor"]
		for row in free:
			var f: Dictionary = row["actor"]
			if absi(int(wa["level"])-int(f["level"]))>1:
				continue
			var score: float = float(absi(int(wa["level"])-int(f["level"]))) + (0.25 if str(wa["class_id"])!=str(f["class_id"]) else 0.0)
			score += rng.randf_range(0.0,0.2)
			if score<best:
				best=score
				choice=row
		if choice.is_empty():
			continue
		whale_pairs+=1
		whale_ratio += float(w["power"])/maxf(1.0,float(choice["power"]))
		var fa: Dictionary = choice["actor"]
		var before_wa: int = hash(wa)
		var before_fa: int = hash(fa)
		for j in range(24):
			whale_wins += 1 if Combat.fight(wa,fa,rng,false)["winner"]==0 else 0
			whale_count += 1
		_check(hash(wa)==before_wa and hash(fa)==before_fa,"nonmutating combat probe")
	var f2p_wins: int = 0
	var matched: int = 0
	var probe_pairs: int = 0
	var ratio: float = 0.0
	for row in free:
		if probe_pairs>=40:
			break
		var chosen: Dictionary = {}
		var best: float = INF
		var fa: Dictionary = row["actor"]
		for d in paying:
			var p_ratio: float = float(row["power"])/maxf(1.0,float(d["power"]))
			if p_ratio<0.82 or p_ratio>1.22:
				continue
			var score: float = absf(log(p_ratio)) + rng.randf_range(0.0,0.02)
			if score<best:
				best=score
				chosen=d
		if chosen.is_empty():
			continue
		probe_pairs+=1
		ratio+=float(row["power"])/maxf(1.0,float(chosen["power"]))
		var pa: Dictionary = chosen["actor"]
		var before_fa: int = hash(fa)
		var before_pa: int = hash(pa)
		for i in range(16):
			f2p_wins += 1 if Combat.fight(fa,pa,rng,false)["winner"]==0 else 0
			matched+=1
		_check(hash(fa)==before_fa and hash(pa)==before_pa,"nonmutating similar-power probe")
	_check(game.rng.state==before_rng,"control probe contaminated world RNG")
	print("CONTROL same-level actual whales pairs=",whale_pairs," power_ratio=",whale_ratio/maxi(1,whale_pairs)," wins=",whale_wins,"/",whale_count,
		" F2P vs similar-power paid pairs=",probe_pairs," ratio=",ratio/maxi(1,probe_pairs)," F2P wins=",f2p_wins,"/",matched)
	if matched>=160:
		_check(float(f2p_wins)/matched>0.15,"similar-power F2P should have genuine chance against donors")

func _run_seed(seed_value: int, horizon: int, offline: bool) -> void:
	var game = _create(seed_value)
	var initial: Dictionary = {}
	for a in game.npcs:
		initial[a["id"]]=a["nick"]
		_check(a["level"]==1 and a["vip"]==0 and a["donated"]==0,"fresh NPC without artificial power")
	var human_snapshot: Dictionary = game.player.duplicate(true)
	game.offline_catchup_active=offline
	var start: int=Time.get_ticks_msec()
	var reports: Dictionary={}
	for minute in range(1,horizon+1):
		game.advance_minutes(1,false)
		if minute in [30,120,360,600,900,1200,1440,2880,4320] or minute==horizon:
			reports[minute]=_snapshot(game,minute,Time.get_ticks_msec()-start,seed_value)
			if minute in [120,1440] or minute==horizon:
				_controlled_matches(game,seed_value,minute)
	_check(is_equal_approx(game.time_min,float(horizon)),"world elapsed horizon")
	for a in game.npcs:
		_check(initial.get(a["id"],"")==a["nick"],"NPC original identity changed")
	if offline:
		_check(game.player==human_snapshot,"offline player should not be attacked or get fabricated progress")
	var final: Dictionary=reports[horizon]
	_check(final["total_arena"]>0,"actual PvP during simulation")
	var groups: Dictionary=final["groups"]
	_check(int(groups["f2p"]["pve_wins"])>0 and int(groups["f2p"]["max_level"])>=2,"real F2P PvE progression")
	_check(int(groups["whale"]["spent"])>0 and int(groups["whale"]["power"])>0,"real paid economy at world scale")
	if horizon>=1440:
		_check(reports[600]["online"] < reports[120]["online"],"quiet pre-dawn vs evening")
		_check(float(final["max_playtime_hr"])<16.0,"extreme all-day online NPC")
		_check(int(groups["f2p"]["sessions"])>0 and int(groups["whale"]["sessions"])>0,"actual logins/rest cycles")
	print("LONG QA seed=",seed_value," offline=",offline," horizon=",horizon," max_playtime_hr=",final["max_playtime_hr"]," duration_ms=",Time.get_ticks_msec()-start)
	game.free()

func _init() -> void:
	var args: PackedStringArray=OS.get_cmdline_user_args()
	var seed_value: int=int(args[0]) if args.size()>0 else 934321
	var horizon: int=int(args[1]) if args.size()>1 else 1440
	var offline: bool=bool(int(args[2])) if args.size()>2 else true
	_run_seed(seed_value,horizon,offline)
	print("COMBAT WORLD STRESS ", "PASS" if failures==0 else "FAIL", " failures=",failures)
	quit(0 if failures==0 else 1)
