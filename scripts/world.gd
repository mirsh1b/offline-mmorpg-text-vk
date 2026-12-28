extends RefCounted
## The server is a persistent event simulation, not a population of Nodes.
## Each actor owns all its state; the only random source is the saved game RNG.

const Combat = preload("res://scripts/combat.gd")
const Economy = preload("res://scripts/economy.gd")
const Seasons = preload("res://scripts/world_seasons.gd")
const WorldChat = preload("res://scripts/world_chat.gd")
const Finance = preload("res://scripts/world_finance.gd")
const Relations = preload("res://scripts/world_relations.gd")
const Burnout = preload("res://scripts/world_burnout.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const DecisionHeap=preload("res://scripts/world_event_queue.gd")
const Availability=preload("res://scripts/world_availability.gd")
const HISTORY_LIMIT = 120
const MEMORY_LIMIT = 60
const LEAGUES = ["Бронза", "Серебро", "Золото", "Платина", "Алмаз", "Мастер", "Легенда"]
const LEAGUE_MIN = [0, 1100, 1250, 1450, 1650, 1850, 2050]
const PROFILES = {
	"Задрот": [0.94, 0.62, 0.58, 0.81, 0.55, 0.06, 0.97, 0.43],
	"Донатер": [0.68, 0.61, 0.58, 0.63, 0.66, 0.79, 0.65, 0.66],
	"Кит": [0.86, 0.83, 0.62, 0.76, 0.78, 0.98, 0.78, 0.60],
	"Казуал": [0.34, 0.30, 0.49, 0.38, 0.25, 0.03, 0.39, 0.63],
	"Коллекционер": [0.65, 0.25, 0.68, 0.74, 0.42, 0.26, 0.78, 0.62],
	"PvP-фанат": [0.76, 0.94, 0.55, 0.79, 0.83, 0.11, 0.80, 0.64],
	"PvE-фармер": [0.82, 0.17, 0.55, 0.75, 0.34, 0.05, 0.91, 0.32],
	"Экономный": [0.59, 0.30, 0.48, 0.79, 0.17, 0.00, 0.85, 0.39],
	"Новичок": [0.37, 0.32, 0.43, 0.23, 0.55, 0.03, 0.44, 0.68],
	"Оптимизатор": [0.80, 0.52, 0.59, 0.98, 0.39, 0.04, 0.93, 0.37],
}
const TRAITS = ["activity", "aggression", "luck", "builds", "risk", "donation", "persistence", "sociability"]
const ARCHETYPE_COUNTS = {"Задрот":24, "Донатер":28, "Кит":5, "Казуал":43, "Коллекционер":17, "PvP-фанат":24, "PvE-фармер":27, "Экономный":12, "Новичок":12, "Оптимизатор":8}
const LEGAL_NAMES = ["Каратель", "Лисса", "xXКолянXx", "DarkLord", "Санёк228", "Морозко", "Ведьмак", "Медведь", "Nika", "Гремлин", "Серафим", "ZloyKot", "Kira", "Лесник", "Тихий", "Invoker", "Морриган", "Тень", "Волчара", "Zmey", "Рубин", "Варя", "Valkyrie", "Арчи", "НочнаяСова", "Капкан", "Сыч", "Лёд", "Камень", "Марфа", "Паштет", "Плюшка", "Алхимик", "Sirius", "Нубасик", "Розочка", "Мечник", "Чумной", "ПапинТанк", "Moonlight", "GreyFox", "Огненный", "БелыйШум", "Vortex", "ТихийЁж", "Пончик", "МяуМаг", "Шахтёр", "ТурбоГном", "Кустик", "Клятва", "ВолчьяКровь", "НочнойДозор", "Вечерний", "Рыжая", "Шип", "Nord", "Леденец", "Гефест", "Мурка", "Локи", "Клык", "ДедМазай", "Воробей", "Шторм", "Астра", "Eclipse", "Дымок", "RedWolf", "Витязь", "Мышь", "Вереск", "Туман", "Молот", "Норд", "Охотница", "Солнечная", "Ястреб", "Лютый", "Ратник", "Грибник", "Сокол", "Шаман", "Хрусталь", "Ведьма", "Волшебник", "Кассандра", "КотУчёный", "Буревестник", "Борей", "Оникс", "Кошмар", "Сумрак", "Химерка", "Пепел", "Ледышка", "Тайга", "Аметист", "Омут", "Серый"]
const CLASSES = ["warrior", "assassin", "mage", "berserker", "archer"]
const CLASS_SET_FAMILIES = {"warrior":"vanguard", "assassin":"shadow", "mage":"arcanum", "berserker":"berserker", "archer":"archer"}
const PACK_IDS = ["mythic", "legendary", "elite", "normal"]
static var _dungeon_cache: Dictionary = {}

static func make_npcs(game, count: int = 1000) -> Array[Dictionary]:
	var rng: RandomNumberGenerator = game.rng
	if count <= 0:
		return []
	var total_base = 0
	for kind in ARCHETYPE_COUNTS:
		total_base += int(ARCHETYPE_COUNTS[kind])
	var result: Array[Dictionary] = []
	var names: Dictionary = {str(game.player.get("nick", "")): true}
	for i in count:
		# Independently sample each personality and nickname from the seeded RNG.
		# Every run has a different roster, number of whales, and financial plans.
		var ticket = rng.randi_range(1, total_base)
		var kind = "Новичок"
		for candidate in ARCHETYPE_COUNTS:
			ticket -= int(ARCHETYPE_COUNTS[candidate])
			if ticket <= 0:
				kind = candidate
				break
		var nick = _random_nick(rng, names)
		names[nick] = true
		var profile: Dictionary = {}
		for k in TRAITS.size():
			var mean: float = PROFILES[kind][k]
			profile[TRAITS[k]] = clampf(mean + rng.randf_range(-0.15, 0.15), 0.01, 1.0)
		var mode = "f2p"
		if kind == "Кит":
			mode = "whale"
		elif kind == "Донатер":
			mode = "medium" if rng.randf() < 0.43 else "small"
		elif kind in ["Коллекционер", "PvP-фанат", "Казуал"] and rng.randf() < (0.25 if kind == "Коллекционер" else 0.12):
			mode = "small"
		if mode == "f2p":
			profile["donation"] = 0.0
		var spend_style = "Без доната"
		if mode != "f2p":
			spend_style = ["Импульсивный", "Планирующий", "Коллекция", "Конкурентный"][rng.randi_range(0,3)]
			if spend_style == "Импульсивный":
				profile["donation"] = clampf(float(profile["donation"]) + 0.12,0.01,1.0)
			elif spend_style == "Планирующий":
				profile["donation"] = clampf(float(profile["donation"]) - 0.20,0.01,1.0)
			elif spend_style == "Конкурентный":
				profile["aggression"] = clampf(float(profile["aggression"]) + 0.12,0.01,1.0)
			elif spend_style == "Коллекция":
				profile["aggression"] = clampf(float(profile["aggression"]) - 0.12,0.01,1.0)
		var class_id: String = CLASSES[rng.randi_range(0, CLASSES.size() - 1)]
		var a: Dictionary = game.make_actor(nick, class_id, rng.randi_range(0, 5), mode, "npc_%03d" % i)
		# Every NPC begins at level 1, with the same starting economy as a human.
		# Financial budgets are individualized but cannot become game resources until a real purchase.
		var budget = 0
		if mode == "whale":
			# Long-tailed budgets; most whales have tens of thousands, a small
			# random fraction can afford hundreds of thousands. No named exception.
			var wealth_roll = rng.randf()
			budget = 1000 * roundi(40000.0 / 1000.0 + 240.0 * pow(wealth_roll, 2.8))
			if rng.randf() < 0.08:
				budget += 1000 * rng.randi_range(100, 350)
		elif mode == "medium":
			budget = 100 * rng.randi_range(85, 290)
		elif mode == "small":
			budget = 100 * rng.randi_range(8, 48)
		a["budget"] = budget
		a["initial_budget"] = budget
		a["mode"] = mode
		# External recurring allowance is initialized after identity is known.
		a["spend_style"] = spend_style
		a["archetype"] = kind
		a["profile"] = profile
		a["identity"] = _generate_identity(rng,kind,class_id,profile)
		Finance.ensure(a,0.0)
		a["relations"] = {}
		a["last_seen_raid_time"] = -1.0
		a["memory"] = []
		a["metrics"] = _fresh_metrics()
		a["goals"] = []
		a["last_loss"] = -10000.0
		a["last_recharge"] = -10000.0
		a["last_arena"] = -10000.0
		a["last_combat"] = -10000.0
		a["last_pve"] = -10000.0
		a["last_pack_level"] = 0
		a["last_attack"] = -10000.0
		a["last_world_daily"] = -1
		a["last_chat"] = -10000.0
		a["last_dungeon_fail"] = -10000.0
		a["last_failed_stage"] = ""
		a["best_league"] = 0
		a["rank_rewards"] = []
		# Ambition is a budget-aware target, not a grant. Reaching it requires purchases.
		var vip_goal = 0
		var affordable = Economy.vip_for_spending(budget)
		if mode == "whale":
			var min_goal = mini(affordable, 6)
			var max_goal = affordable
			if spend_style == "Планирующий":
				max_goal = maxi(min_goal, affordable - 1)
			vip_goal = rng.randi_range(min_goal, max_goal)
		elif mode == "medium":
			vip_goal = rng.randi_range(3, maxi(3,mini(6, affordable)))
		elif mode == "small":
			vip_goal = rng.randi_range(1, maxi(1,mini(4, affordable)))
		a["vip_goal"] = mini(affordable, vip_goal)
		var activity: float = profile["activity"]
		# Independent actual leisure/work schedule, not an archetype/donation
		# entitlement. Existing loaded actors never pass this creation path.
		a["time_profile"]=Availability.build(a)
		activity=float(a["time_profile"]["free_time"])
		a["schedule"] = _generate_schedule(rng,"",float(a["time_profile"]["free_time"]))
		var weekly_mask = _weekly_mask(a)
		a["schedule"]["week_mask"] = weekly_mask
		a["schedule"]["week_version"] = 3
		a["schedule"]["active_days"] = _mask_count(weekly_mask)
		a["schedule"]=Availability.ensure_schedule(a,a["schedule"])
		a["base_schedule"] = a["schedule"].duplicate(true)
		a["break_until"] = 0.0
		a["fatigue"] = 0.0
		a["playtime_min"] = 0.0
		a["last_online_update"] = 0.0
		Burnout.ensure(a,0.0,float(game.calendar_minutes()))
		a["last_logout"] = -10000.0
		var window = _next_window(game, a, 0.0)
		var within_window = float(window["start"]) <= 0.01
		# The opening of a fresh server attracts a launch cohort even outside
		# their normal hours. They return to their own daily schedules afterwards.
		var launch = rng.randf() < 0.07 + 0.12 * activity and not Availability.work_conflict(a,float(game.clock_origin_min),float(game.clock_origin_min)+65.0+35.0*activity)
		var online = launch or (within_window and rng.randf() < lerpf(0.42, 0.92, activity))
		a["online"] = online
		a["activity"] = "Готовится к приключению" if online else "Не в сети"
		var schedule: Dictionary = a["schedule"]
		var start = 0.0 if online else float(window["start"]) + rng.randf_range(1.0, 12.0)
		schedule["start"] = start
		schedule["first_session"] = start
		a["session_start"] = start
		var max_length = float(schedule["max_session"]) * rng.randf_range(0.72, 1.0)
		if online and not within_window:
			max_length = rng.randf_range(30.0, 65.0) + 35.0 * activity
		a["session_end"] = minf(float(window["end"]), start + max_length) if within_window else start + max_length
		a["next_action"] = rng.randf_range(0.05, 1.6) if online else (minf(start,0.1+rng.randf_range(0.0,2.0)) if _timed(game) else start)
		_refresh_goals(a)
		result.append(a)
	return result

static func _generate_identity(rng: RandomNumberGenerator, kind: String, class_id: String, profile: Dictionary) -> Dictionary:
	var interests = ["Подземелья","Арена","Башня","Коллекция","Экономика","Гильдия"]
	var main_interest = interests[rng.randi_range(0,interests.size()-1)]
	if rng.randf() < 0.53:
		match kind:
			"Задрот", "PvE-фармер": main_interest = "Подземелья"
			"Кит", "PvP-фанат": main_interest = "Арена"
			"Коллекционер": main_interest = "Коллекция"
			"Экономный": main_interest = "Экономика"
			"Оптимизатор": main_interest = "Башня"
			"Казуал", "Новичок": main_interest = "Гильдия" if rng.randf()<float(profile["sociability"]) else "Подземелья"
	var focus = ["Атака","Живучесть","Скорость","Крит","Баланс","Вампиризм"][rng.randi_range(0,5)]
	if rng.randf()<0.25:
		match class_id:
			"warrior": focus="Живучесть"
			"assassin": focus="Скорость"
			"berserker": focus=["Атака","Крит","Вампиризм"][rng.randi_range(0,2)]
			"archer": focus=["Атака","Крит","Скорость"][rng.randi_range(0,2)]
			_: focus="Атака"
	var dungeon_id = rng.randi_range(0,4)
	var dungeon_names = ["Лес гоблинов","Заброшенные шахты","Склеп мёртвых","Вулканическая крепость","Логово древнего дракона"]
	return {"preferred_activity":main_interest,"favorite_dungeon":dungeon_id,"favorite_dungeon_name":dungeon_names[dungeon_id],"build_focus":focus,"favorite_slot":["weapon","helmet","chest","gloves","boots","ring","amulet"][rng.randi_range(0,6)],"chat_style":["Лаконичный","Дружелюбный","Саркастичный","Хвастливый","Спокойный","Молчаливый"][rng.randi_range(0,5)],"stability":rng.randf_range(0.06,0.98),"ambition":rng.randf_range(0.25,1.0),"novelty":rng.randf_range(0.05,0.95),"frugality":clampf(1.0-float(profile["donation"])*0.45+rng.randf_range(-0.45,0.05),0.05,1.0),"competitive_memory":rng.randf_range(0.10,1.0)}

static func _random_nick(rng: RandomNumberGenerator, taken: Dictionary) -> String:
	var base: String = LEGAL_NAMES[rng.randi_range(0,LEGAL_NAMES.size()-1)]
	var nick = base
	var roll = rng.randf()
	if roll < 0.18:
		nick = base
	elif roll < 0.62:
		nick = base + ["_", "", "x", "."][rng.randi_range(0,3)] + str(rng.randi_range(11,9999))
	elif roll < 0.83:
		nick = ["Mr_", "x", "GG_", "ТотСамый", "Neo", "Real_"][rng.randi_range(0,5)] + base
	else:
		nick = base + ["King", "Pro", "_RPG", "Max", "_ru", "_GG", "Master"][rng.randi_range(0,6)]
	nick = nick.left(24)
	while taken.has(nick):
		nick = base.left(16) + "_" + str(rng.randi_range(1,999999))
	return nick

static func _generate_schedule(rng: RandomNumberGenerator, kind: String, activity: float) -> Dictionary:
	var roll = rng.randf()
	var chronotype = "Вечерний"
	var windows: Array = []
	# A population of different daily rhythms naturally yields quiet nights,
	# a morning trickle, and a busy evening. Windows can wrap local midnight.
	if kind == "Задрот" or kind == "PvE-фармер":
		roll -= 0.10
	if kind == "Кит" or kind == "PvP-фанат":
		roll += 0.08
	if roll < 0.17:
		chronotype = "Дневной"
		windows = [{"start":rng.randf_range(460.0, 620.0),"duration":rng.randf_range(140.0, 260.0)}, {"start":rng.randf_range(1010.0, 1180.0),"duration":rng.randf_range(100.0, 220.0)}]
	elif roll < 0.70:
		chronotype = "Вечерний"
		windows = [{"start":rng.randf_range(390.0, 470.0),"duration":rng.randf_range(25.0, 65.0)}, {"start":rng.randf_range(940.0, 1160.0),"duration":rng.randf_range(130.0, 310.0)}]
	elif roll < 0.85:
		chronotype = "Ночной"
		if rng.randf() < 0.20:
			chronotype = "Поздняя ночь"
			windows = [{"start":rng.randf_range(40.0,170.0),"duration":rng.randf_range(170.0,270.0)}]
		else:
			windows = [{"start":rng.randf_range(1190.0, 1360.0),"duration":rng.randf_range(150.0, 260.0)}]
	else:
		chronotype = "Свободный график"
		windows = [{"start":rng.randf_range(600.0, 860.0),"duration":rng.randf_range(100.0, 250.0)}, {"start":rng.randf_range(1000.0, 1230.0),"duration":rng.randf_range(160.0, 300.0)}]
	# Casual and novice profiles have shorter play windows and require more
	# downtime. Dedicated players may log back in after a break within a window.
	for w in windows:
		w["duration"] = maxf(20.0, float(w["duration"]) * lerpf(0.60, 1.2, activity))
	return {"chronotype":chronotype,"windows":windows,"max_session":lerpf(45.0, 135.0, activity)*rng.randf_range(0.86,1.12),"rest":lerpf(42.0, 14.0, activity)*rng.randf_range(0.8,1.25),"period":1440.0,"jitter":12.0,"duration":float(windows[0]["duration"])}

static func _mask_count(mask:int)->int:
	var count=0
	for day in 7:
		if (mask & (1<<day))!=0:count+=1
	return count

static func _weekly_mask(a:Dictionary)->int:
	if Availability.valid(a.get("time_profile",{})):return Availability.weekly_mask(a)
	# Stable availability comes from identity/profile, not the current world
	# level, loot, or arbitrary fake logins. Cycle days are relative to the
	# server calendar; a resident may be away for several real game days.
	var profile:Dictionary=a.get("profile",{})
	var identity:Dictionary=a.get("identity",{})
	var activity=float(profile.get("activity",0.5))
	var persistence=float(profile.get("persistence",0.5))
	var variation=(float(identity.get("novelty",0.5))-0.5)*1.6
	var count=clampi(roundi(2.6+3.4*activity+1.1*persistence+variation),2,7)
	if str(a.get("archetype","")) in ["Задрот","PvE-фармер","Оптимизатор"]:count=maxi(5,count)
	# Use an actor-local seeded shuffle. Adjacent integer suffix hashes
	# correlate (and would synchronize days across the population), so don't
	# rank weekdays by the hash of an incrementing final character.
	var local_rng=RandomNumberGenerator.new()
	local_rng.seed=int(hash(str(a.get("id",""))+":"+str(a.get("nick",""))+":"+str(identity.get("stability",0.5))))
	var choices:Array=[0,1,2,3,4,5,6]
	for i in range(choices.size()-1,0,-1):
		var j=local_rng.randi_range(0,i)
		var day=choices[i]
		choices[i]=choices[j]
		choices[j]=day
	var mask=0
	for i in count:mask|=1<<int(choices[i])
	return mask

static func _next_window(game, a: Dictionary, earliest: float) -> Dictionary:
	var origin = float(game.clock_origin_min)
	var absolute = origin + maxf(earliest,float(a.get("break_until",0.0)))
	var day = floori(absolute / 1440.0)
	var best_start = INF
	var best_end = INF
	var schedule:Dictionary=a.get("schedule",{})
	var mask=int(schedule["week_mask"]) if schedule.has("week_mask") else _weekly_mask(a)
	if mask==0:mask=127
	for offset in range(-1, 9):
		if (mask & (1<<posmod(day+offset,7)))==0:continue
		for w in a["schedule"]["windows"]:
			var real_start = float(day + offset) * 1440.0 + float(w["start"])
			var real_end = real_start + float(w["duration"])
			for segment in Availability.segments(a,real_start,real_end):
				if float(segment[1])<=absolute+0.2:continue
				var start:float=maxf(absolute,float(segment[0]))
				if start<best_start or (is_equal_approx(start,best_start) and float(segment[1])>best_end):
					best_start=start;best_end=float(segment[1])
	var override:Dictionary=a.get("attendance_override",{})
	if not override.is_empty() and float(override.get("expires",-1.0))>=earliest:
		var os:float=origin+float(override.get("start",-1.0));var oe:float=origin+float(override.get("end",-1.0))
		for segment in Availability.segments(a,os,oe):
			if float(segment[1])<=absolute+0.2:continue
			var start:float=maxf(absolute,float(segment[0]))
			if start<best_start or (is_equal_approx(start,best_start) and float(segment[1])>best_end):
				best_start=start;best_end=float(segment[1])
	return {"start":best_start-origin,"end":best_end-origin}

static func availability_profile(a:Dictionary)->Dictionary:
	return Availability.profile(a)

static func _timed(game)->bool:return game.has_method("activity_scheduler_enabled") and bool(game.activity_scheduler_enabled())
static func _physiology(game)->bool:return _timed(game) and game.has_method("activity_physiology_enabled") and bool(game.activity_physiology_enabled())

# Current hard absence constraints, separate from a planned natural window.
# An old actor without a validated work profile does not acquire invented work.
static func current_hard_conflict(game,a:Dictionary,duration:float=0.0)->String:
	if str(a.get("id",""))=="player":return ""
	var now:float=float(game.time_min)
	if float(a.get("break_until",0.0))>now:return "Длительный перерыв"
	var origin:float=float(game.clock_origin_min)
	if Availability.valid(a.get("time_profile")) and Availability.work_conflict(a,origin+now,origin+now+maxf(duration,1.0/60000.0)):
		return "Рабочее время"
	return ""

# Current online session is evidence, not a promise to wake or extend it.
static func session_available_now(game,a:Dictionary,duration:float=5.0)->bool:
	if str(a.get("id",""))=="player":return true
	var until:float=float(a.get("session_end",-1.0))
	return bool(a.get("online",false)) and is_finite(until) and until>=float(game.time_min)+duration and current_hard_conflict(game,a,duration).is_empty()

# Read-only actual feasibility, not a promise or a fake attendance action.
# All times are relative game minutes; hard work and a started sleep cannot
# be overridden by willingness, VIP, or the user's own presence.
static func attendance_option(game,a:Dictionary,at_min:float,duration_min:float=5.0)->Dictionary:
	var no:Dictionary={"possible":false,"hard_conflict":true,"adjustable":false,"reason":"Событие недоступно.","start":at_min,"end":at_min+duration_min}
	if a.is_empty() or not is_finite(at_min) or not is_finite(duration_min) or duration_min<=0.0 or at_min<float(game.time_min)-0.02:return no
	var origin:float=float(game.clock_origin_min);var end:float=at_min+duration_min
	if Availability.work_conflict(a,origin+at_min,origin+end):no["reason"]="Рабочее время";return no
	if float(a.get("break_until",0.0))>at_min:no["reason"]="Настоящий длительный перерыв";return no
	if _timed(game):
		var id:String=str(a["id"])
		if Scheduler.active_busy(game,id):
			var j:Dictionary=Scheduler.job(game,Scheduler.busy_job(game,id));var due:int=int(j.get("end_ms",-1))
			if due<0 or Scheduler.to_minutes(due)>at_min:
				no["reason"]="Спит" if j.get("kind","")=="sleep" else "Занят действительным действием";return no
		if _physiology(game):
			var rest:Dictionary=Scheduler.physiology_view(game,id)
			if not bool(rest.get("can_active",true)) and str(rest.get("mode",""))=="awake":no["reason"]="Нужен настоящий отдых";return no
	var natural:Dictionary=_next_window(game,a,at_min)
	if float(natural.get("start",INF))<=at_min+0.01 and float(natural.get("end",-1.0))>=end:
		return {"possible":true,"hard_conflict":false,"adjustable":false,"reason":"В собственном игровом окне","start":at_min,"end":end}
	var p:Dictionary=Availability.profile(a);var flexibility:float=8.0+float(p["flexibility"])*32.0
	var earliest:float=maxf(float(game.time_min),at_min-flexibility)
	var nearby:Dictionary=_next_window(game,a,earliest)
	var gap:float=maxf(0.0,float(nearby.get("start",INF))-at_min)
	if float(nearby.get("end",-1.0))<at_min:gap=at_min-float(nearby.get("end",-1.0))
	if gap<=flexibility and float(p["free_time"])>=0.15 and not Availability.work_conflict(a,origin+maxf(float(game.time_min),at_min-3.0),origin+end):
		return {"possible":true,"hard_conflict":false,"adjustable":true,"reason":"Может немного сдвинуть собственное игровое окно","start":maxf(float(game.time_min),at_min-3.0),"end":end}
	no["reason"]="Вне обычного игрового времени";no["hard_conflict"]=false;return no

static func install_attendance_override(game,a:Dictionary,key:String,at_min:float,duration_min:float=5.0)->void:
	if str(a.get("id",""))=="player" or key.is_empty():return
	var option:Dictionary=attendance_option(game,a,at_min,duration_min)
	if not bool(option.get("possible",false)):return
	if not bool(option.get("adjustable",false)):
		if bool(a.get("online",false)) and at_min-float(a.get("session_end",0.0))<=20.0 and float(a.get("fatigue",0.0))<0.92:
			a["session_end"]=maxf(float(a["session_end"]),at_min+duration_min)
		return
	# Call only on actual completed RSVP. Do not edit base schedule, wake a
	# sleeper, or grant energy. This temporary window can still be missed.
	a["attendance_override"]={"key":key,"start":option["start"],"end":option["end"],"expires":at_min+duration_min+15.0}
	if bool(a.get("online",false)) and at_min-float(a.get("session_end",0.0))<=20.0 and float(a.get("fatigue",0.0))<0.92:
		a["session_end"]=maxf(float(a["session_end"]),at_min+duration_min)
	if not bool(a.get("online",false)) and (not _timed(game) or not Scheduler.active_busy(game,str(a["id"]))):
		var old:float=float(a.get("next_action",INF));var earlier:float=minf(old,float(option["start"]))
		a["next_action"]=earlier
		if earlier<old:invalidate_sleep_decision_scope(game)

static func clear_attendance_override(a:Dictionary,key:String)->void:
	if str(a.get("attendance_override",{}).get("key",""))==key:a.erase("attendance_override")

static func _auto_cosmetics(a:Dictionary)->void:
	if str(a.get("id",""))=="player":return
	var module:Variant=Economy
	if module.has_method("auto_cosmetics"):module.auto_cosmetics(a)

static func _fresh_metrics() -> Dictionary:
	return {"pve_attempts":0, "dungeon_wins":0, "dungeon_losses":0, "pack_opened":0, "rare_drops":0, "pvp_matches":0, "arena_wins":0, "recharges":0, "sessions":0, "long_returns":0, "gold_earned":0, "xp_earned":0, "mythic_drops":0, "mythic_weapon_drops":0, "legendary_drops":0, "items_won":0}

static func _metric(a: Dictionary, key: String, delta: int = 1) -> void:
	if not a.has("metrics"):
		a["metrics"] = _fresh_metrics()
	var metrics: Dictionary = a["metrics"]
	metrics[key] = int(metrics.get(key, 0)) + delta
	Seasons.metric(a,key,delta)

static func _remember(game, a: Dictionary, category: String, message: String) -> void:
	if not a.has("memory"):
		a["memory"] = []
	var mem: Array = a["memory"]
	mem.append({"time":game.time_min,"time_min":game.time_min,"category":category,"text":message})
	while mem.size() > MEMORY_LIMIT:
		mem.pop_front()

static func _say(game, a: Dictionary, message: String, chance: float = 1.0) -> void:
	WorldChat.say(game,a,message,chance)

static func chat_replies(game,channel:String="Мир",target_id:String="",context:Dictionary={})->Array:
	return WorldChat.replies(game,channel,target_id,context)

static func chat_reply(game,reply_id:String,target_id:String="",channel:String="Мир",context:Dictionary={})->Dictionary:
	return WorldChat.reply(game,reply_id,target_id,channel,context)

static func discuss_battle(game,result:Dictionary,kind:String,receipt:String)->void:
	WorldChat.discuss_battle(game,result,kind,receipt)

static func _bond(game, a: Dictionary, other: Dictionary, kind: String, won: bool = false) -> void:
	# Only the arena completion path calls this method; keep its direction and
	# shared bounded relation storage rather than another incompatible cache.
	if kind=="Арена":Relations.record_arena(game,a,other,won)

static func _refresh_goals(a: Dictionary) -> void:
	var goals: Array = []
	var level = int(a.get("level", 1))
	var kind = str(a.get("archetype", "Новичок"))
	var profile: Dictionary = a.get("profile", {})
	var identity:Dictionary=a.get("identity",{})
	var interest = str(a.get("season",{}).get("focus",identity.get("preferred_activity","Подземелья")))
	var target_level = mini(Economy.MAX_LEVEL,(int(level / 5) + 1) * 5)
	goals.append("Достичь %d-го уровня" % target_level if level < Economy.MAX_LEVEL else "Усилить экипировку на максимальном уровне")
	if kind in ["PvP-фанат", "Кит", "Оптимизатор"] or float(profile.get("aggression", 0.0)) > 0.65:
		goals.append("Подняться в лигу «%s»" % LEAGUES[mini(LEAGUES.size() - 1, _league_index(int(a.get("rating", 1000))) + 1)])
	if int(a.get("vip", 0)) < int(a.get("vip_goal", 0)) and int(a.get("budget", 0)) > 0:
		goals.append("Достичь VIP %d" % int(a["vip_goal"]))
	elif kind == "Коллекционер" or kind == "Кит":
		goals.append("Найти мифическое оружие" if kind == "Кит" and int(a.get("metrics", {}).get("mythic_weapon_drops", 0)) == 0 else "Собрать более редкую экипировку")
	elif kind == "Экономный":
		goals.append("Накопить золото на улучшения")
	else:
		goals.append("Открыть следующий этап подземелья")
	if interest=="Подземелья" or interest=="Коллекция":
		goals.append("Исследовать «%s»" % identity.get("favorite_dungeon_name","Лес гоблинов"))
	elif interest=="Башня":
		goals.append("Подняться в Башне испытаний")
	elif interest=="Экономика":
		goals.append("Сберечь золото и купить полезное улучшение")
	elif interest=="Арена":
		goals.append("Выиграть следующую честную схватку на арене")
	if not str(a.get("guild_id", "")).is_empty():
		goals.append("Участвовать в развитии гильдии и рейдах")
	elif float(profile.get("sociability",0.0)) > 0.60 and level >= 2:
		goals.append("Найти единомышленников в гильдии")
	if level>=25 and not _dungeons_complete(a):
		goals.append("Завершить все обычные подземелья для элитной сложности")
	elif _dungeons_complete(a) and not _dungeons_complete(a,"elite"):
		goals.append("Покорить элитные подземелья" if level>=30 else "Достичь 30 уровня для элитной сложности")
	elif _dungeons_complete(a,"elite") and not _dungeons_complete(a,"heroic"):
		goals.append("Покорить героические подземелья" if level>=75 else "Достичь 75 уровня для героической сложности")
	if _dungeons_complete(a) and int(a.get("tower",0)) < 100:
		goals.append("Покорить этаж %d Башни" % (int(a.get("tower",0))+1))
	if level>=75 and Economy.gear_visual_tier(a)<6:
		goals.append("Усилить настоящую экипировку и получить новые трофеи")
	a["goals"] = goals

static func ensure_season(game)->void:
	invalidate_sleep_decision_scope(game)
	# Migrate an existing durable roster without reseeding or changing identity.
	for a in game.npcs:
		var schedule:Dictionary=a.get("schedule",{})
		if not schedule.is_empty() and int(schedule.get("week_version",0))<2:
			var mask=_weekly_mask(a)
			schedule["week_mask"]=mask
			schedule["week_version"]=2
			schedule["active_days"]=_mask_count(mask)
			var base:Dictionary=a.get("base_schedule",schedule.duplicate(true))
			base["week_mask"]=mask;base["week_version"]=2;base["active_days"]=_mask_count(mask)
			a["base_schedule"]=base
		if not a.has("break_until"):a["break_until"]=0.0
		Finance.ensure(a,float(game.time_min))
		Burnout.ensure(a,float(game.time_min),float(game.calendar_minutes()))
	Seasons.ensure(game)

static func tick(game, minutes: float) -> void:
	if minutes <= 0.0 or game.npcs.is_empty():
		return
	if _timed(game):
		_tick_timed(game,minutes);return
	# Execute by chronological order, not by player level or per-frame randomness.
	# Temporarily stamp each event with the exact due time, then restore the clock.
	var end = float(game.time_min)
	if game.season_state.is_empty():Seasons.ensure(game)
	# Only due actors enter this local min-heap. Build once from the actual
	# world, then process each event with logarithmic pop/push instead of
	# sorting the full queue after every decision. Never persist the heap.
	var initial: Array = []
	for i in game.npcs.size():
		var a: Dictionary = game.npcs[i]
		var t = float(a.get("next_action", end + 1.0))
		if t <= end:
			initial.append([t,i,a,1])
		if Finance.due(a,end):initial.append([float(a["next_income_min"]),i,a,0])
	var due:=DecisionHeap.new(initial)
	var processed = 0
	while not due.is_empty() and processed < 100000:
		var entry: Array = due.pop_earliest()
		var earliest: float = entry[0]
		var selected: Dictionary = entry[2]
		Seasons.roll_to(game,earliest)
		game.time_min = earliest
		if int(entry[3])==0:
			var credited=Finance.credit(game,selected)
			if credited>0:_metric(selected,"income_received",credited)
			if Finance.due(selected,end):
				due.push([float(selected["next_income_min"]),entry[1],selected,0])
			processed+=1
			continue
		_process_actor(game, selected)
		# A guard against malformed/legacy saves creating a zero-interval loop.
		var next = float(selected.get("next_action", 0.0))
		if next <= earliest:
			next = earliest + 1.0
			selected["next_action"] = next
		if next <= end:
			due.push([next,entry[1],selected,1])
		processed += 1
	Seasons.roll_to(game,end)
	game.time_min = end

# The sleep UI advances up to twenty exact 3-second slices synchronously
# in one frame. Within that no-yield scope, cache ONLY a superset of indices
# that can be due by the current one-minute service epoch. Each slice still
# rebuilds its own original heap from the live timestamps. Never persist or
# reuse across a user frame, roster/world replacement or service epoch.
const SLEEP_CANDIDATE_SCOPE:StringName=&"_rubezh_sleep_candidate_scope"
static func begin_sleep_decision_scope(game)->void:
	if bool(game.get("_coop_v5")):return # solo-only UI fast-forward
	game.set_meta(SLEEP_CANDIDATE_SCOPE,{"epoch":-1,"builds":0,"reuses":0,"source_visits":0})

static func end_sleep_decision_scope(game)->Dictionary:
	if not game.has_meta(SLEEP_CANDIDATE_SCOPE):return {}
	var scope:Dictionary=game.get_meta(SLEEP_CANDIDATE_SCOPE)
	game.remove_meta(SLEEP_CANDIDATE_SCOPE)
	return {"builds":scope["builds"],"reuses":scope["reuses"],"source_visits":scope["source_visits"]}

static func invalidate_sleep_decision_scope(game)->void:
	# A cross-actor settlement may move a previously excluded actor earlier.
	# Invalidate for the NEXT slice; the current local heap retains the same
	# historical slice-boundary behavior as the authoritative full scan.
	if game.has_meta(SLEEP_CANDIDATE_SCOPE):
		var scope:Dictionary=game.get_meta(SLEEP_CANDIDATE_SCOPE);scope["epoch"]=-1

static func _sleep_scope_candidates(game,start:int,end:int)->Variant:
	if not game.has_meta(SLEEP_CANDIDATE_SCOPE):return null
	var scope:Dictionary=game.get_meta(SLEEP_CANDIDATE_SCOPE)
	var marker:Variant=Scheduler.ensure_data(game).get("service_next_ms")
	if not marker is int or int(marker)<end or int(marker)-start>60000:
		invalidate_sleep_decision_scope(game);return null
	var epoch:int=marker;var size:int=game.npcs.size();var nonce:Variant=game.get("world_nonce")
	if scope.get("epoch")==epoch and scope.get("world")==nonce and scope.get("count")==size and is_same(scope.get("npcs"),game.npcs):
		scope["reuses"]=int(scope["reuses"])+1
		return scope["indices"]
	var candidates:Array[int]=[];var through:float=Scheduler.to_minutes(epoch)
	for i in size:
		var a:Dictionary=game.npcs[i];var at:float=float(a.get("next_action",INF))
		# Include all live timestamps through the epoch, even if actor is
		# currently controlled/busy. Slice validation is still authoritative.
		if (is_finite(at) and maxi(start,ceili(at*60000.0-0.00001))<=epoch) or Finance.due(a,through):candidates.append(i)
	scope["epoch"]=epoch;scope["world"]=nonce;scope["npcs"]=game.npcs;scope["count"]=size;scope["indices"]=candidates
	scope["builds"]=int(scope["builds"])+1;scope["source_visits"]=int(scope["source_visits"])+size
	return candidates

# All real NPC/finance decision events share one canonical millisecond queue.
# At a timestamp settle prior jobs FIRST, then reserve disjoint new jobs in
# stable actor order; one final dispatcher pass batches that timestamp.
static func _tick_timed(game,minutes:float)->void:
	var end:int=Scheduler.to_ms(float(game.time_min))
	var start:int=Scheduler.to_ms(maxf(0.0,float(game.time_min)-minutes))
	game.time_min=Scheduler.to_minutes(start)
	var initial:Array=[];var candidates:Variant=_sleep_scope_candidates(game,start,end)
	var source_count:int=game.npcs.size() if candidates==null else candidates.size()
	if game.has_meta(SLEEP_CANDIDATE_SCOPE):
		var scope:Dictionary=game.get_meta(SLEEP_CANDIDATE_SCOPE)
		scope["source_visits"]=int(scope["source_visits"])+source_count
	for ordinal in source_count:
		var i:int=ordinal if candidates==null else int(candidates[ordinal])
		var a:Dictionary=game.npcs[i]
		var at:float=float(a.get("next_action",INF))
		# A connected guest makes its own explicit decisions. Actual finance
		# remains in the same canonical queue; do not modify NPC stats/schedule.
		if is_finite(at) and not (game.has_method("coop_controls_actor") and game.coop_controls_actor(str(a.get("id","")))):
			var due:int=maxi(start,ceili(at*60000.0-0.00001))
			if due<=end:initial.append([due,i,a,1])
		if Finance.due(a,Scheduler.to_minutes(end)):
			initial.append([maxi(start,ceili(float(a["next_income_min"])*60000.0-0.00001)),i,a,0])
	var queue:=DecisionHeap.new(initial)
	var steps:int=0;var stamp:int=-1
	while not queue.is_empty() and steps<100000:
		var entry:Array=queue.pop_earliest()
		var at:int=int(entry[0]);var a:Dictionary=entry[2]
		if at!=stamp:
			var before:Dictionary=game.activity_process_due_until(at)
			if not before.get("ok",false):push_error("World canonical dispatch: "+str(before));return
			stamp=at
		if int(entry[3])==0:
			var credited:int=Finance.credit(game,a)
			if credited>0:_metric(a,"income_received",credited)
			if Finance.due(a,Scheduler.to_minutes(end)):
				var payday:int=maxi(at+1,ceili(float(a["next_income_min"])*60000.0-0.00001))
				queue.push([payday,entry[1],a,0])
		else:
			var controlled:bool=game.has_method("coop_controls_actor") and game.coop_controls_actor(str(a.get("id","")))
			if not controlled and float(a.get("next_action",INF))<=Scheduler.to_minutes(at)+0.0000001:_process_actor(game,a)
			var next_time:float=INF if controlled else float(a.get("next_action",INF))
			if is_finite(next_time):
				var next:int=maxi(at+1,ceili(next_time*60000.0-0.00001))
				if next<=end:queue.push([next,entry[1],a,1])
		var fault:Variant=game.get("_activity_clock_error")
		if fault is String and not fault.is_empty():return
		steps+=1
	if not queue.is_empty():
		game._activity_clock_error="Превышено безопасное число решений NPC."
		push_error("World canonical decision limit exceeded.");return
	var final:Dictionary=game.activity_process_due_until(end)
	if not final.get("ok",false):push_error("World canonical dispatch: "+str(final))

static func _presence(game,a:Dictionary,online:bool)->void:
	if _physiology(game):Scheduler.transition_presence(game,str(a["id"]),online)

const VOLUNTARY_SLEEP_PERIOD_MIN:float=1440.0
const SLEEP_MIN_MINUTES:int=360
const SLEEP_MAX_MINUTES:int=480

# Actual last accepted start only. Old v4 completed sleeps retain their
# factual history; because their previous start was not stored, wait a
# conservative 18h after completion (old duration 6–8h) before another
# voluntary start. Emergency exception is exclusively true exhausted debt.
static func voluntary_sleep_earliest(a:Dictionary,now:float)->float:
	var started:Variant=a.get("last_sleep_started",-1.0)
	if (started is int or started is float) and is_finite(float(started)) and float(started)>=0.0 and float(started)<=now+0.001:
		return float(started)+VOLUNTARY_SLEEP_PERIOD_MIN
	var completed:Variant=a.get("last_sleep_completed",-1.0)
	if (completed is int or completed is float) and is_finite(float(completed)) and float(completed)>=0.0 and float(completed)<=now+0.001:
		return float(completed)+VOLUNTARY_SLEEP_PERIOD_MIN-float(SLEEP_MIN_MINUTES)
	return now

# Only genuinely committed calendar activity blocks sleep, not a bare
# hypothetical availability row. This is read-only and uses actual current
# membership/manager/RSVP, including the independent team's true interval.
static func _sleep_commitments(game,a:Dictionary,horizon:float)->Array:
	var result:Array=[];var now:float=float(game.time_min)
	var id:String=str(a["id"]);var gid:String=str(a.get("guild_id",""))
	if not gid.is_empty() and game.has_method("_guild_script"):
		var module:Variant=game._guild_script()
		if module!=null:
			var guild:Dictionary=module.guild_of(game,a);var plan:Dictionary=guild.get("activity_plan",{})
			if not plan.is_empty() and float(plan.get("expires",-1.0))>now and (id==str(plan.get("manager_id","")) or id in plan.get("reserved_ids",[])):
				result.append([float(plan["at"])-5.0,float(plan["expires"])])
	var team_data:Variant=game.get("team_arena_data")
	if team_data is Dictionary and not team_data.is_empty():
		var own_team:bool=false
		for roster in team_data.get("membership",{}).values():
			if roster is Dictionary and roster.has(id):own_team=true;break
		if own_team:
			var team:Variant=load("res://scripts/team_arena.gd")
			if team!=null and team.has_method("attendance_windows"):
				for row in team.attendance_windows(game,id,clampf(horizon-now,0.0,1440.0)):
					if bool(row.get("reserved",false)):
						result.append([float(row.get("window_start_min",row["time_min"])),float(row["end_time_min"])])
	return result

# Find the first real contiguous 6–8h block, without changing ordinary
# habits, work shifts, or a voluntary commitment. Future proposals are
# checked again at the actual start; no fake sleep or resource receipt.
static func sleep_opportunity(game,a:Dictionary,until_min:float,forced:bool=false)->Dictionary:
	var now:float=float(game.time_min)
	if not is_finite(until_min) or not _physiology(game):return {}
	var rest:Dictionary=Scheduler.physiology_view(game,str(a["id"]))
	var emergency:bool=forced and not bool(rest.get("can_active",true))
	var ready:float=now if emergency else maxf(now,voluntary_sleep_earliest(a,now))
	# A truly exhausted hero can forgo an ordinary optional play window;
	# actual work and accepted team/guild commitments remain hard constraints.
	var end:float=maxf(until_min,now+1440.0) if emergency else until_min
	end=minf(end,now+VOLUNTARY_SLEEP_PERIOD_MIN+float(SLEEP_MAX_MINUTES))
	if end-ready<float(SLEEP_MIN_MINUTES):return {}
	var origin:float=float(game.clock_origin_min)
	var available:Array=Availability.segments(a,origin+ready,origin+end)
	for blocked in _sleep_commitments(game,a,end):
		var first:float=origin+float(blocked[0]);var last:float=origin+float(blocked[1])
		var next:Array=[]
		for span in available:
			if last<=float(span[0]) or first>=float(span[1]):next.append(span);continue
			if float(span[0])<first:next.append([float(span[0]),first])
			if float(span[1])>last:next.append([last,float(span[1])])
		available=next
		if available.is_empty():return {}
	var desired:int=int(Availability.profile(a)["sleep_minutes"])
	for span in available:
		# Round start up and end down on the exact canonical ms lattice;
		# even a fractional calendar origin cannot cross a work/event edge.
		var start_ms:int=maxi(Scheduler.now_ms(game),ceili((float(span[0])-origin)*60000.0-0.000001))
		var end_ms:int=floori((float(span[1])-origin)*60000.0+0.000001)
		var gap:int=floori(float(end_ms-start_ms)/60000.0)
		if gap<SLEEP_MIN_MINUTES:continue
		return {"start":Scheduler.to_minutes(start_ms),"minutes":clampi(mini(desired,gap),SLEEP_MIN_MINUTES,SLEEP_MAX_MINUTES),"emergency":emergency}
	return {}

static func _try_sleep(game,a:Dictionary,until_min:float,forced:bool=false)->bool:
	if not _physiology(game):return false
	var now:float=float(game.time_min)
	var option:Dictionary=sleep_opportunity(game,a,until_min,forced)
	if option.is_empty():return false
	var start:float=float(option["start"])
	if start>now+0.0000001:
		# A future check is not a reservation. The actor remains genuinely
		# off duty, and the decision is revalidated at the actual timestamp.
		var old:float=float(a.get("next_action",INF))
		if old<=now+0.0000001 or start<old:a["next_action"]=start
		return false
	var duration:int=int(option["minutes"])
	var result:Dictionary=game.activity_start_rest(a,"sleep",duration) if game.has_method("activity_start_rest") else Scheduler.reserve_activity(game,"sleep",{"actor_id":str(a["id"]),"mode":"npc","planned_minutes":duration,"energy_before":int(game.energy_of(a))},[str(a["id"])],{},duration)
	if not result.get("ok",false):return false
	a["last_sleep_started"]=Scheduler.to_minutes(int(result["started_ms"]))
	a["online"]=false
	a["activity"]="Спит"
	a["next_action"]=Scheduler.to_minutes(int(result["due_ms"]))
	return true

# Same real rest job and exact 5–15 minute range as the player. A genuine
# short break is optional and fits the remaining real online leisure.
# No immediate fatigue, energy, or stat modification here.
static func _try_short_rest(game,a:Dictionary)->bool:
	if not _physiology(game) or not bool(a.get("online",false)):return false
	var now:float=float(game.time_min)
	var remaining:int=floori(float(a.get("session_end",now))-now)
	if remaining<5:return false
	var window:Dictionary=_next_window(game,a,now)
	remaining=mini(remaining,floori(float(window.get("end",now))-now))
	if float(window.get("start",INF))>now+0.01 or remaining<5:return false
	var energy:int=int(game.energy_of(a))
	var fatigue:Dictionary=Scheduler.physiology_view(game,str(a["id"]))
	if energy>=12 and float(fatigue.get("fatigue_percent",0))<85.0:return false
	var duration:int=mini(remaining,clampi(5+roundi(float(maxi(0,12-energy))*0.6+float(fatigue.get("fatigue_percent",0))/30.0),5,15))
	var result:Dictionary=game.activity_start_rest(a,"rest",duration) if game.has_method("activity_start_rest") else Scheduler.reserve_activity(game,"rest",{"actor_id":str(a["id"]),"kind":"rest","minutes":duration,"energy_before":energy},[str(a["id"])],{},duration)
	if not result.get("ok",false):return false
	a["activity"]="Короткий отдых"
	a["next_action"]=Scheduler.to_minutes(int(result["due_ms"]))
	return true

static func on_sleep_completed(game,a:Dictionary,ctx:Dictionary,result:Dictionary)->void:
	if a.is_empty() or str(a.get("id",""))=="player":return
	var now:float=float(game.time_min)
	a["online"]=false
	# Completion of a pending pre-patch sleep has exact canonical elapsed
	# evidence; record its actual historical start, not an invented one.
	var duration:float=Scheduler.to_minutes(int(result["elapsed_ms"])) if result.has("elapsed_ms") else float(result.get("interaction_units",ctx.get("minutes",ctx.get("planned_minutes",0))))
	if duration>0.0 and (not a.has("last_sleep_started") or now-float(a["last_sleep_started"])>float(SLEEP_MAX_MINUTES)+0.01):a["last_sleep_started"]=maxf(0.0,now-duration)
	if not bool(result.get("interrupted",false)):a["last_sleep_completed"]=now
	a["activity"]="Не в сети"
	var window:Dictionary=_next_window(game,a,now)
	var next:float=maxf(now+0.01,float(window.get("start",INF)))
	# A multi-day absence may include another genuine daily sleep, but
	# never a second voluntary start in the same rolling day.
	var earliest:float=voluntary_sleep_earliest(a,now)
	if next-earliest>=float(SLEEP_MIN_MINUTES):next=minf(next,maxf(now+0.01,earliest))
	var old:float=float(a.get("next_action",INF))
	a["next_action"]=next
	if next<old:invalidate_sleep_decision_scope(game)

# A first instinct about a real scheduled window is stable even if the
# same resident is in both 2x2 and 5x5, or sees several upcoming windows.
# Retain only the format + exact absolute live window key, not attendance,
# energy, or invented acceptance. The old single saved key is migrated
# only against an actual row; old v4 actors need no new field on load.
const TEAM_RSVP_DECISION_LIMIT:int=32
static func _team_rsvp_decision_key(row:Dictionary)->String:
	var size:Variant=row.get("size");var start:Variant=row.get("start_slot");var end:Variant=row.get("end_slot")
	var team_id:Variant=row.get("team_id");var key:Variant=row.get("window_key")
	if not size is int or int(size) not in [2,5] or not start is int or not end is int or end<=start or end-start>12:return ""
	if not team_id is String or str(team_id).is_empty() or not key is String or key!="%s:window:%d:%d"%[team_id,start,end]:return ""
	return "%d:%s"%[size,key]

static func _team_rsvp_decisions(game,a:Dictionary)->Dictionary:
	var raw:Variant=a.get("team_rsvp_decisions",{})
	var book:Dictionary={};var calendar:float=float(game.calendar_minutes())
	if raw is Dictionary:
		for k in raw:
			if not k is String or not raw[k] is int:continue
			var key:String=k;var cut:int=key.rfind(":window:")
			if cut<=2 or not (key.begins_with("2:") or key.begins_with("5:")):continue
			var slots:PackedStringArray=key.substr(cut+8).split(":",false)
			if slots.size()!=2 or not slots[0].is_valid_int() or not slots[1].is_valid_int():continue
			var start_slot:int=int(slots[0]);var end_slot:int=int(slots[1])
			if end_slot<=start_slot or end_slot-start_slot>12 or raw[k]!=end_slot or float(end_slot)*30.0<=calendar:continue
			book[key]=end_slot
	# Never discard a live choice to make room for a reroll. A legacy or
	# malformed oversized book can only shrink by expiration/invalid keys;
	# the runtime below never appends beyond the bounded capacity.
	if raw!=book:
		if book.is_empty():a.erase("team_rsvp_decisions")
		else:a["team_rsvp_decisions"]=book
	return book

static func _consider_attendance(game,a:Dictionary)->bool:
	var guild:Variant=game._guild_script() if game.has_method("_guild_script") else null
	if guild!=null and guild.has_method("consider_attendance") and guild.consider_attendance(game,a):return true
	if not game.has_method("group_start_scheduled"):return false
	var team:Variant=load("res://scripts/team_arena.gd")
	if team==null or not team.has_method("attendance_windows") or not team.has_method("attendance_status"):return false
	var now:float=float(game.time_min);var book:Dictionary=_team_rsvp_decisions(game,a)
	var legacy:String=str(a.get("last_team_rsvp_decision",""))
	for row in team.attendance_windows(game,str(a["id"]),90.0):
		var key:String=str(row.get("window_key",""));var decision:String=_team_rsvp_decision_key(row)
		if decision.is_empty():continue
		# Retain an old real decision for the same absolute key even if its
		# current reservation is locked; never fabricate the prior answer.
		if legacy==key:
			if book.has(decision) or book.size()<TEAM_RSVP_DECISION_LIMIT:
				book[decision]=int(row["end_slot"]);a["team_rsvp_decisions"]=book
				a.erase("last_team_rsvp_decision");legacy=""
			continue
		if book.has(decision) or book.size()>=TEAM_RSVP_DECISION_LIMIT or not bool(row.get("available",false)) or bool(row.get("reserved",false)):continue
		var at:float=maxf(now+0.05,float(row.get("time_min",now)))
		if not attendance_option(game,a,at,5.0).get("possible",false):continue
		var status:Dictionary=team.attendance_status(game,a,key,true)
		if not bool(status.get("ok",false)) or not status.get("window") is Dictionary or _team_rsvp_decision_key(status["window"])!=decision:continue
		var focus:String=_focus(a);var p:Dictionary=a.get("profile",{});var availability:Dictionary=Availability.profile(a)
		var chance:float=0.22+0.20*float(p.get("aggression",0.5))+0.22*float(p.get("sociability",0.5))+0.15*float(availability["free_time"])+(0.20 if focus=="Арена" else 0.0)
		# The genuine opportunity has been considered once. Declining or a
		# later failed reservation isn't permission to reroll willingness.
		book[decision]=int(row["end_slot"]);a["team_rsvp_decisions"]=book
		if game.rng.randf()>=clampf(chance,0.10,0.94):continue
		var result:Dictionary=game.group_start_scheduled(a,"team_attendance",{"window_key":key,"attend":true})
		if result.get("ok",false):
			a["activity"]="Записывается на командную арену";return true
	return false

static func _start_economy(game,a:Dictionary,kind:String,args:Dictionary,activity:String)->bool:
	if not game.has_method("activity_start_economy"):return false
	var result:Dictionary=game.activity_start_economy(a,kind,args)
	if not bool(result.get("ok",false)) or not bool(result.get("pending",false)):return false
	a["activity"]=activity
	return true

static func _start_solo(game,a:Dictionary,kind:String,parameters:Dictionary,activity:String)->bool:
	var result:Dictionary=game.activity_start_solo(a,kind,parameters,false,false)
	if not bool(result.get("ok",false)):return false
	a["activity"]=activity
	return true

static func _due_order(x: Array, y: Array) -> bool:
	if float(x[0]) != float(y[0]):
		return float(x[0]) > float(y[0])
	if int(x[1])!=int(y[1]):return int(x[1])>int(y[1])
	return int(x[3])>int(y[3])

static func _process_actor(game, a: Dictionary) -> void:
	if game.has_method("coop_controls_actor") and game.coop_controls_actor(str(a.get("id",""))):return
	var now = float(game.time_min)
	var rng: RandomNumberGenerator = game.rng
	var sch: Dictionary = a["schedule"]
	var timed:bool=_timed(game)
	var actor_id:String=str(a["id"])
	if timed and Scheduler.active_busy(game,actor_id):
		# Do not deep-copy a potentially 60-fighter replay just to read
		# its next timestamp. Active-busy guarantees the active job wins.
		var due:int=Scheduler.busy_until_ms(game,actor_id)
		a["next_action"]=maxf(now+0.001,Scheduler.to_minutes(due)) if due>=0 else now+1.0
		return
	if game.has_method("actor_in_manual_battle") and game.actor_in_manual_battle(str(a["id"])) and (not timed or not Scheduler.is_defense_busy(game,actor_id)):
		# Reserved fighters cannot trade, duel, join a second party or farm
		# while their real manual encounter is awaiting resolution.
		a["next_action"]=now+1.0
		return
	Burnout.update(game,a,bool(a.get("online",false)))
	if not bool(a.get("online", false)):
		var window = _next_window(game, a, now)
		if float(window["start"]) > now + 0.01:
			a["next_action"] = float(window["start"]) + rng.randf_range(0.5, 6.0)
			a["activity"] = "Длительный перерыв" if float(a.get("break_until",0.0))>now else "Не в сети"
			if timed:_try_sleep(game,a,float(window["start"]))
			return
		var rested = now - float(a.get("last_logout", -10000.0))
		a["fatigue"] = clampf(float(a.get("fatigue", 0.0)) - rested / maxf(1.0, float(sch["rest"])), 0.0, 1.0)
		if _physiology(game) and not Scheduler.physiology_view(game,actor_id).get("can_active",true):
			if _try_sleep(game,a,now+360.0,true):return
			if float(a.get("next_action",0.0))<=now+0.001:a["next_action"]=now+5.0
			return
		a["online"] = true
		_presence(game,a,true)
		a["session_start"] = now
		a["session_end"] = minf(float(window["end"]),now + float(sch["max_session"])*rng.randf_range(0.78,1.15)*(1.0-0.4*float(a["fatigue"]))*(1.0-0.28*float(a.get("burnout",0.0))))
		a["last_online_update"] = now
		a["activity"] = "Вошёл в игру"
		a["next_action"] = minf(float(a["session_end"]), now + rng.randf_range(0.05, 1.1))
		_metric(a, "sessions")
		if not timed:_auto_cosmetics(a)
		if float(a.get("last_logout",-10000.0))>=0.0 and rested>=1440.0:
			_metric(a,"long_returns")
			var days=maxi(1,floori(rested/1440.0))
			_remember(game,a,"Сервер","Вернулся после %d суток вне игры."%days)
			WorldChat.say(game,a,"Вернулся после перерыва в %d д. Снова в игре!"%days,0.70,"Мир",{"kind":"session","away_minutes":rested})
			if rested>=2880.0 and int(a.get("rating",1000))>=1300 and now-float(a.get("last_return_event",-100000))>=10080.0:
				game.add_event("Сервер","%s вернулся после %d суток отсутствия."%[a["nick"],days],{"important":true,"actor_id":a["id"],"context":"return"})
				a["last_return_event"]=now
		else:
			_say(game, a, "Всем привет, снова в игре.", 0.16)
		return
	var elapsed_online = maxf(0.0, now - float(a.get("last_online_update", now)))
	a["last_online_update"] = now
	a["playtime_min"] = float(a.get("playtime_min", 0.0)) + elapsed_online
	a["fatigue"] = clampf(float(a.get("fatigue", 0.0)) + elapsed_online / float(sch["max_session"]),0.0,1.0)
	# A season transition can assign a genuine long break while the actor
	# still has a current reserved job. That job has already finished above;
	# stop before any new decision, without rerolling burnout or adding a
	# second break metric. The next actual window still honors work and RSVP.
	var hard_conflict:String=current_hard_conflict(game,a)
	if not hard_conflict.is_empty():
		a["online"]=false
		_presence(game,a,false)
		a["last_logout"]=now
		var real_window:Dictionary=_next_window(game,a,now)
		a["next_action"]=maxf(now+0.001,float(real_window["start"]))
		a["activity"]="Длительный перерыв" if hard_conflict=="Длительный перерыв" else "Не в сети"
		if timed:_try_sleep(game,a,float(real_window["start"]))
		return
	var long_break=Burnout.should_break(game,a)
	var need_sleep:bool=_physiology(game) and not Scheduler.physiology_view(game,actor_id).get("can_active",true)
	if long_break or need_sleep or now >= float(a.get("session_end", 0.0)) or float(a["fatigue"]) >= 0.99:
		if long_break:
			_metric(a,"burnout_breaks")
			_remember(game,a,"Сервер",str(a["burnout_reason"]))
			WorldChat.say(game,a,"Последние дни слишком много игры. Возьму длинный перерыв.",0.6,"Мир",{"kind":"session","break_until":a["break_until"]})
		else:_say(game, a, "Устал, сделаю перерыв. Ещё увидимся!", 0.18)
		a["online"] = false
		_presence(game,a,false)
		a["last_logout"] = now
		var rested_at = now + float(sch["rest"]) * rng.randf_range(0.85,1.25)
		var window = _next_window(game, a, rested_at)
		a["next_action"] = float(window["start"]) + rng.randf_range(0.1, 5.0)
		a["activity"] = "Длительный перерыв" if float(a.get("break_until",0.0))>now else ("Отдыхает" if float(a["next_action"]) - now < 90.0 else "Не в сети")
		if timed:_try_sleep(game,a,float(window["start"]),need_sleep)
		return
	if timed and Scheduler.is_defense_busy(game,actor_id):
		if _try_short_rest(game,a):return
		a["next_action"]=maxf(now+0.001,Scheduler.to_minutes(Scheduler.busy_until_ms(game,actor_id)))
		return
	if timed and _consider_attendance(game,a):
		a["next_action"]=now+1.0/60.0;return
	var profile: Dictionary = a["profile"]
	var focus = _focus(a)
	# Daily claim and free pack use the same economy rules as the human actor.
	var calendar = float(game.calendar_minutes())
	var day = floori(calendar / 1440.0)
	if int(a.get("last_world_daily", -1)) != day and timed:
		if _start_economy(game,a,"daily",{},"Получает ежедневную награду"):
			a["next_action"]=now+1.0/60.0;return
		# Already claimed today (e.g. migrated daily receipt), not a new grant.
		if int(a.get("last_daily",-1))==day:a["last_world_daily"]=day
	if int(a.get("last_world_daily", -1)) != day and not timed:
		a["last_world_daily"] = day
		Economy.claim_daily(a, calendar)
		var free_result: Dictionary = Economy.open_pack(a, "free", -1, calendar, rng)
		if bool(free_result.get("ok", false)):
			_record_pack(game, a, free_result)
			_maybe_equip(game, a)
	# Desire to test genuinely worn gear and advance comes from the same
	# personal traits regardless of where the equipment was obtained.
	var combat_choice:Dictionary=combat_choice_profile(a)
	var combat_due:bool=float(combat_choice["gear_ready"])>0.0 and now-float(a.get("last_combat",-10000))>float(combat_choice["test_gap"])
	var energy = int(game.energy_of(a))
	var reserve:int=0
	if not str(a.get("guild_id","" )).is_empty() and game.has_method("_guild_script"):
		var reservation_module:Variant=game._guild_script()
		if reservation_module!=null:reserve=int(reservation_module.reserved_energy(game,a))
	if timed:
		if game.has_method("reserved_group_energy"):reserve=int(game.reserved_group_energy(a))
		else:
			var team:Variant=load("res://scripts/team_arena.gd")
			if team!=null and team.has_method("reserved_energy"):reserve+=int(team.reserved_energy(game,a))
	var solo_energy:int=maxi(0,energy-reserve)
	var test_build:bool=solo_energy>=10 and combat_due and rng.randf()<float(combat_choice["test_chance"])
	var acted = false
	var lv=int(a.get("level",1))
	var pve_gap=now-float(a.get("last_pve",-10000.0))
	# Every resident with room for level progress may prioritize PvE before
	# spending, according to their real build, persistence and activity goal.
	var progress_due:bool=lv<Economy.MAX_LEVEL and solo_energy>=12 and (pve_gap>float(combat_choice["progress_gap"]) or (lv<5 and pve_gap>14.0))
	if progress_due and rng.randf()<float(combat_choice["progress_chance"]):
		acted=_farm(game,a)
		if acted and not timed:a["last_combat"]=now
	if not acted and not test_build:
		acted = _try_recharge(game, a)
	if not acted and not test_build:
		acted = _try_pack(game, a)
	if not acted and not test_build and rng.randf()< (0.25 if focus in ["Экономика","Коллекция"] else 0.12):
		var auction_module:Variant=game._auction_script()
		if auction_module!=null:
			var gold_before=int(a.get("gold",0))
			acted=bool(auction_module.actor_action(game,a))
			if acted:
				var trade_text="Участвую в аукционе: сравниваю реальные лоты и цены."
				if int(a.get("gold",0))>gold_before:trade_text="Получил %d золота от аукционной сделки."%(int(a["gold"])-gold_before)
				WorldChat.say(game,a,trade_text,0.65,"Торговля",{"kind":"trade"})
	if not acted and not test_build:
		acted = _try_maintenance(game, a)
	var guild_priority:float=(1.65 if focus=="Гильдия" else 1.0)*(1.35 if lv>=30 else 1.0)
	if not acted and not game.guilds.is_empty() and rng.randf() < (0.07 + 0.20 * float(profile["sociability"])) * guild_priority:
		# Guild activities use the same persistent actors; actual requests,
		# contributions, and promotions are validated by the guild module.
		var guild_module: Variant = game._guild_script()
		if guild_module != null:
			var prior_guild=str(a.get("guild_id",""))
			acted = bool(guild_module.actor_action(game, a))
			if acted and not timed and not str(a.get("guild_id","")).is_empty():
				WorldChat.say(game,a,"Дела гильдии: %s."%str(a.get("activity","Помогаю группе")).to_lower(),0.55,"Гильдия",{"kind":"guild","guild_id":a["guild_id"]})
			if acted and not timed and prior_guild != str(a.get("guild_id","")) and not str(a.get("guild_id","")).is_empty():
				for g in game.guilds:
					if str(g.get("id","")) == str(a["guild_id"]):
						var leader:Dictionary=game.get_actor(str(g.get("leader_id","")))
						if not leader.is_empty():Relations.interaction(game,a,leader,"guild_join",0.035,0.0)
						break
	if not acted and solo_energy >= 10 and _want_arena(game,a,combat_choice):
		var target = _choose_target(game,a,combat_choice)
		if not target.is_empty():
			a["activity"] = "Арена против %s" % target["nick"]
			var result:Dictionary=game.activity_start_solo(a,"arena",{"npc_id":str(target["id"])},false,false) if timed else game.do_arena(a,target,false)
			acted = bool(result.get("ok", false))
			if acted and not timed:
				a["last_attack"] = now
				a["last_combat"] = now
	if not acted and solo_energy>=15 and rng.randf()<0.09+0.12*float(profile["sociability"]):
		var party_module:Variant=null
		if game.has_method("_party_script"):party_module=game._party_script()
		elif ResourceLoader.exists("res://scripts/parties.gd"):party_module=load("res://scripts/parties.gd")
		if party_module!=null:acted=bool(party_module.actor_action(game,a))
	if not acted and solo_energy >= (20 if reserve>0 else 15):
		acted = _try_special_pve(game, a)
	if not acted and solo_energy >= 12:
		acted = _farm(game, a)
		if acted and not timed:
			a["last_combat"] = now
	if not acted:
		if timed and _try_short_rest(game,a):return
		a["activity"] = "Готовится к гильдейскому окну" if reserve>0 and solo_energy<12 else ("Отдыхает" if energy<12 else "Планирует развитие")
	_refresh_goals(a)
	WorldChat.idle(game,a)
	var interval = lerpf(18.0, 3.6, float(profile["activity"])) * rng.randf_range(0.72, 1.45)
	interval *= 1.0 + 0.35 * float(a.get("fatigue", 0.0))
	interval *= 1.0+0.50*float(a.get("burnout",0.0))
	interval /= maxf(0.50,float(a.get("season",{}).get("activity_mult",1.0)))
	if not acted and energy < 12:
		interval = maxf(interval, rng.randf_range(3.0, 9.0))
	# Persistence shortens downtime after a defeat, without awarding any progress.
	if now - float(a.get("last_loss", -10000.0)) < 1.0:
		interval *= lerpf(1.35, 0.85, float(profile["persistence"]))
	a["next_action"] = minf(float(a["session_end"]), now + maxf(0.7, interval))
	if timed and Scheduler.active_busy(game,actor_id):
		var due:int=Scheduler.busy_until_ms(game,actor_id)
		# Combat duration is resolved by the canonical queue; do not make a
		# second action early. Personal thinking interval isn't combat time.
		a["next_action"]=maxf(now+0.001,maxf(Scheduler.to_minutes(due),float(a["next_action"])))

static func _gear_age(a:Dictionary)->float:
	var equipped:Dictionary=a.get("equipment",{})
	if equipped.is_empty():return float(a.get("level",1))
	var sum=0.0
	var count=0
	for item in equipped.values():
		if not item.is_empty():sum+=float(item.get("level",1));count+=1
	return maxf(0.0,float(a.get("level",1))-sum/maxi(1,count))

static func _try_recharge(game, a: Dictionary) -> bool:
	var budget = int(a.get("budget", 0))
	if budget<=0 or float(a.get("profile",{}).get("donation",0.0))<=0.0:return false
	var offers:Array=Economy.crystal_offers()
	var min_price=INF
	for x in offers:min_price=minf(min_price,float(x.get("price",INF)))
	if float(budget)<min_price:return false
	var profile: Dictionary = a["profile"]
	var donation = clampf(float(profile["donation"]) * float(a.get("season",{}).get("donation_mult",1.0)),0.0,1.0)
	if donation <= 0.0:
		return false
	var mode = str(a.get("mode", "f2p"))
	var now = float(game.time_min)
	var style = str(a.get("spend_style", "Без доната"))
	var target = int(a.get("vip_goal", 0))
	var striving = int(a.get("vip", 0)) < target
	var chasing_weapon = mode == "whale" and int(a.get("metrics", {}).get("mythic_weapon_drops", 0)) == 0 and int(a.get("vip", 0)) >= 8
	var outdated=_gear_age(a)>=5.0
	var cooldown = (3.0 if striving else (33.0 if chasing_weapon else (65.0 if outdated else 165.0))) if mode == "whale" else (75.0 if mode == "medium" else 180.0)
	if style == "Планирующий":
		cooldown *= 4.0
	elif style == "Конкурентный":
		cooldown *= 1.7
	elif style == "Коллекция":
		cooldown *= 0.9 if chasing_weapon else 1.3
	if now - float(a.get("last_recharge", -10000.0)) < cooldown:
		return false
	var recent_loss = now - float(a.get("last_loss", -10000.0)) < 80.0
	var crystals = int(a.get("crystals", 0))
	var need = crystals < (4500 if mode == "whale" else 650)
	if not need and not striving:
		return false
	var chance = donation * (0.75 if striving else (0.37 if chasing_weapon else (0.23 if outdated else 0.07)))
	if mode == "whale" and striving:
		chance = donation * (0.96 if style == "Импульсивный" else (0.52 if style == "Планирующий" else 0.77))
	if recent_loss:
		chance += (0.32 if style == "Конкурентный" else 0.12) * donation
	if not need:
		chance *= 0.77 if mode == "whale" and striving else 0.35
	if game.rng.randf() > chance:
		return false
	# Use the actual shop catalog, not nominal hardcoded 100/1000 prices.
	var target_offer="small"
	if mode=="whale":
		target_offer="whale" if striving or chasing_weapon or outdated or recent_loss or game.rng.randf()<0.55 else "large"
		if style=="Импульсивный" and striving and game.rng.randf()<0.18:target_offer="mega"
	elif mode=="medium":target_offer="large" if striving and style!="Планирующий" else "plus"
	elif style=="Импульсивный":target_offer="medium"
	elif style=="Планирующий":target_offer="standard"
	else:target_offer="mini"
	var desired_price=0
	for row in offers:
		if str(row.get("id",""))==target_offer:desired_price=int(row.get("price",0));break
	if desired_price<=0:desired_price=int(min_price)
	var offer=""
	var best_price=0
	for row in offers:
		var price=int(row.get("price",0))
		if price<=budget and price<=desired_price and price>best_price:offer=str(row["id"]);best_price=price
	if offer.is_empty():return false
	var vip_before = int(a["vip"])
	var donated_before = int(a["donated"])
	if _timed(game):return _start_economy(game,a,"buy_crystals",{"offer_id":offer,"count":1},"Пополняет кристаллы")
	var result: Dictionary = Economy.buy_crystals(a, offer)
	if not bool(result.get("ok", false)):
		return false
	_record_recharge(game,a,vip_before,donated_before)
	_try_pack(game,a,true)
	return true

static func _record_recharge(game,a:Dictionary,vip_before:int,donated_before:int)->void:
	a["last_recharge"] = float(game.time_min)
	a["activity"] = "Пополняет кристаллы"
	_metric(a, "recharges")
	var amount = int(a["donated"]) - donated_before
	var text = "%s потратил %d виртуальных ₽ на кристаллы (всего %d)." % [a["nick"], amount, a["donated"]]
	_remember(game, a, "VIP", text)
	# News for significant, actual transactions, not for incidental small payments.
	var new_vip=int(a["vip"])
	var crossed_major = false
	for milestone in [10000,50000,100000,250000]:
		if donated_before<milestone and int(a["donated"])>=milestone:crossed_major=true
	var major_vip = new_vip>vip_before and new_vip in [5,7,8,9,10]
	if crossed_major or major_vip:
		var public_text="%s пополнил кристаллы на %d виртуальных ₽; всего %d ₽, VIP %d." % [a["nick"],amount,a["donated"],new_vip]
		game.add_event("VIP",public_text,{"important":true,"actor_id":a["id"],"amount":amount,"donated":a["donated"],"vip":new_vip,"context":"vip"})
	if new_vip > vip_before:
		if not _timed(game):_auto_cosmetics(a)
		var vip_text = "%s повысил VIP до %d!" % [a["nick"], a["vip"]]
		_remember(game, a, "VIP", vip_text)
		_say(game, a, "VIP %d, теперь проверим паки." % a["vip"], 0.65)


static func _prefers_mythic_savings(a:Dictionary)->bool:
	# A patient, ambitious resident may save earned crystals for an endgame
	# pack rather than repeatedly spending them on cheaper ones. This is a
	# personal preference, not a financial class, reward, or mandatory spend.
	var identity:Dictionary=a.get("identity",{})
	var profile:Dictionary=a.get("profile",{})
	return (int(a.get("level",1))>=50 and str(a.get("spend_style",""))!="Импульсивный"
		and float(identity.get("frugality",0.5))>=0.68 and float(identity.get("ambition",0.5))>=0.60
		and float(profile.get("persistence",0.5))>=0.70 and (_focus(a)=="Коллекция" or float(profile.get("builds",0.5))>=0.75))

static func _try_pack(game, a: Dictionary, just_funded: bool = false) -> bool:
	var profile: Dictionary = a["profile"]
	var rng: RandomNumberGenerator = game.rng
	var mode = str(a.get("mode", "f2p"))
	var style=str(a.get("spend_style","Без доната"))
	var keys: Dictionary = a.get("keys", {})
	var crystals = int(a.get("crystals", 0))
	var gold = int(a.get("gold", 0))
	var mythic_price = int(Economy.pack_info("mythic").get("price",1800))
	var legendary_price = int(Economy.pack_info("legendary").get("price",650))
	var elite_price = int(Economy.pack_info("elite").get("price",180))
	var normal_price = int(Economy.pack_info("normal").get("price",110))
	if not just_funded and Economy.available_pack_count(a, "free", game.calendar_minutes()) > 0:
		if _timed(game):return _start_economy(game,a,"pack_open",{"pack_id":"free","count":-1},"Открывает бесплатный сундук")
		var free_result: Dictionary = Economy.open_pack(a, "free", -1, game.calendar_minutes(), rng)
		if bool(free_result.get("ok", false)):
			a["activity"] = "Открывает бесплатный сундук"
			_record_pack(game, a, free_result)
			_maybe_equip(game, a)
			return true
	for pack_id in PACK_IDS:
		if just_funded and pack_id in ["normal", "elite"] and crystals >= legendary_price:
			continue
		var owned = int(keys.get(pack_id, 0))
		if owned > 0:
			if _timed(game):return _start_economy(game,a,"pack_open",{"pack_id":pack_id,"count":mini(owned,10)},"Открывает паки")
			var existing: Dictionary = Economy.open_pack(a, pack_id, mini(owned, 10), game.calendar_minutes(), rng)
			if bool(existing.get("ok", false)):
				a["activity"] = "Открывает паки"
				_record_pack(game, a, existing)
				_maybe_equip(game, a)
				return true
	var desired = ""
	var amount = 0
	var pack_interest=1.35 if _focus(a)=="Коллекция" else (0.65 if _focus(a)=="Экономика" else 1.0)
	if mode in ["medium","whale"] and style!="Импульсивный" and not just_funded and int(a.get("last_pack_level",0))>=int(a.get("level",1))-1 and _gear_age(a)<3.0:
		pack_interest*=0.30 if style=="Планирующий" else 0.62
	if int(a.get("level",1))>=75:
		# Level cap is not gear cap. Budgeted pack purchases may still improve
		# the real late-game build even when the average equipped level is high.
		pack_interest=maxf(pack_interest, (1.0 if _focus(a)=="Коллекция" else 0.65)*_late_gear_need(a))
	var frugality=float(a.get("identity",{}).get("frugality",0.5))
	# All residents may choose the same pack when their actual crystal
	# wallet permits it. Bulk-purchase habits still reflect spending style,
	# never eligibility or the rarity probabilities. A saver may spend
	# surplus crystals on cheaper packs without dipping into the goal.
	var crystal_surplus:int=maxi(0,crystals-mythic_price) if _prefers_mythic_savings(a) else crystals
	if crystals >= mythic_price and (just_funded or rng.randf() < 0.66*pack_interest):
		desired = "mythic"
		var limit:int=1
		if mode=="whale":limit=rng.randi_range(4,9) if style=="Импульсивный" else (rng.randi_range(1,4) if style=="Планирующий" else rng.randi_range(2,7))
		elif mode=="medium":limit=rng.randi_range(1,3)
		amount = mini(int(crystals / mythic_price),limit)
	elif crystal_surplus >= legendary_price and (just_funded or rng.randf() < 0.48*pack_interest):
		desired = "legendary"
		amount = mini(int(crystal_surplus / legendary_price), rng.randi_range(1, 4))
	elif crystal_surplus >= elite_price and (just_funded or rng.randf() < 0.32*pack_interest):
		desired = "elite"
		amount = mini(int(crystal_surplus / elite_price), rng.randi_range(1, 3))
	elif gold >= normal_price + 70 and rng.randf() < (0.05 if str(a["archetype"]) == "Экономный" else (0.13 + float(profile["builds"]) * 0.07)*pack_interest*(1.15-0.65*frugality)):
		desired = "normal"
		amount = mini(int((gold - 50) / normal_price), rng.randi_range(1, 3))
	if desired.is_empty() or amount < 1:
		return false
	if _timed(game):return _start_economy(game,a,"pack_buy",{"pack_id":desired,"count":amount},"Покупает ключи к пакам")
	var bought: Dictionary = Economy.purchase_pack(a, desired, amount)
	if not bool(bought.get("ok", false)):
		return false
	var opened: Dictionary = Economy.open_pack(a, desired, amount, game.calendar_minutes(), rng)
	if not bool(opened.get("ok", false)):
		return true # keys are still owned, to be opened at the next decision
	a["activity"] = "Открывает паки"
	_record_pack(game, a, opened)
	_maybe_equip(game, a)
	return true

static func _record_pack(game, a: Dictionary, opened: Dictionary) -> void:
	var items: Array = opened.get("items", [])
	if str(opened.get("pack_id","")) in ["elite","legendary","mythic"]:a["last_pack_level"]=int(a.get("level",1))
	game.notify_reward(a, opened)
	_metric(a, "pack_opened", int(opened.get("count", items.size())))
	_record_loot(game, a, items, false)
	if items.size() > 0:
		var best: Dictionary = items[0]
		for item in items:
			if int(item.get("rarity", 0)) > int(best.get("rarity", 0)):
				best = item
		if int(best.get("rarity", 0)) >= 4:
			_say(game, a, "Из пака выпало «%s»!" % str(best.get("name", "")), 0.95)
		elif items.size() > 1:
			_say(game, a, "Открыл %d паков, продолжаю собирать билд." % int(opened.get("count", items.size())), 0.14)

static func _record_loot(game, a: Dictionary, items: Array, from_pack: bool = false) -> void:
	_metric(a, "items_won", items.size())
	for item in items:
		var rarity = int(item.get("rarity", 0))
		if not str(item.get("set_id","")).is_empty():_metric(a,"set_drops")
		if rarity < 3:
			continue
		_metric(a, "rare_drops")
		if rarity >= 4:
			_metric(a, "mythic_drops" if rarity == 5 else "legendary_drops")
			if rarity == 5 and str(item.get("slot", "")) == "weapon":
				_metric(a, "mythic_weapon_drops")
			# Game.notify_reward is the authoritative rare-loot news/memory path.
			if from_pack:
				game.notify_reward(a, {"items":[item]})

static func _focus(a:Dictionary)->String:
	return str(a.get("season",{}).get("focus",a.get("identity",{}).get("preferred_activity","Подземелья")))

static func wanted_set_family(a:Dictionary)->String:
	return str(CLASS_SET_FAMILIES.get(str(a.get("class_id","warrior")),"vanguard"))

static func stage_targets_set(stage:Dictionary,family:String)->bool:
	return not family.is_empty() and (str(stage.get("set_family",""))==family or family in stage.get("set_families",[]))

# Discovery is permanent collection history; current build pursuit requires
# a physical, legally wearable piece in a distinct slot. Sold and auction-
# escrowed items are not here. Legacy missing owner metadata is accepted,
# but an explicitly foreign item, future level, or wrong weapon is not.
static func _legal_held_set_piece(a:Dictionary,item:Variant,family:String,slot:String="",min_item_level:int=1)->bool:
	if not item is Dictionary or item.is_empty():return false
	var actual_slot:String=str(item.get("slot",""))
	var owner:String=str(a.get("id",""))
	return not owner.is_empty() and not str(item.get("id","")).is_empty() and str(item.get("owner_id",owner))==owner and actual_slot in Economy.SLOTS and (slot.is_empty() or actual_slot==slot) and str(item.get("set_id",""))==family and int(item.get("rarity",0))>=2 and int(item.get("level",1))>=min_item_level and Economy.can_equip_item(a,item)

static func held_target_set_slots(a:Dictionary,family:String,min_item_level:int=1)->Dictionary:
	var held:Dictionary={}
	if not Economy.SET_DEFINITIONS.has(family):return held
	var worn:Dictionary=a.get("equipment",{})
	for slot in Economy.SLOTS:
		if _legal_held_set_piece(a,worn.get(slot,{}),family,str(slot),min_item_level):held[slot]=true
	if held.size()==Economy.SLOTS.size():return held
	for item in a.get("inventory",[]):
		if _legal_held_set_piece(a,item,family,"",min_item_level):
			held[str(item["slot"])]=true
			if held.size()==Economy.SLOTS.size():break
	return held

# Current mature gear uses the existing upgrade durability window (within
# ten levels). Old physical pieces remain legal equipment and discoveries;
# only the mature resident's farming goal distinguishes them from new gear.
static func target_set_min_level(a:Dictionary)->int:
	var level:int=clampi(int(a.get("level",1)),1,Economy.MAX_LEVEL)
	return level-10 if level>=95 else 1

static func _target_set_discovery_drive(a:Dictionary,family:String)->float:
	var book:Dictionary=a.get("collections",{}).get("sets",{}).get(family,{})
	var discovered:int=0
	for slot in Economy.SLOTS:
		if book.has(slot):discovered+=1
	var history_gap:float=clampf(1.0-float(discovered)/float(maxi(1,Economy.SLOTS.size())),0.0,1.0)
	if history_gap<=0.0:return 0.0
	return (0.10+0.25*history_gap)*lerpf(0.8,1.0,clampf(float(a.get("profile",{}).get("persistence",0.5)),0.0,1.0))

# A historical collection and a physically useful held set are independent
# goals. Every distinct currently useful owned/worn slot counts just once.
static func target_set_farm_drive(a:Dictionary,family:String,collection_focus:bool)->float:
	if not Economy.SET_DEFINITIONS.has(family):return 0.0
	var count:float=float(maxi(1,Economy.SLOTS.size()))
	var held_gap:float=clampf(1.0-float(held_target_set_slots(a,family,target_set_min_level(a)).size())/count,0.0,1.0)
	var profile:Dictionary=a.get("profile",{})
	var identity:Dictionary=a.get("identity",{})
	var builder:float=0.7*clampf(float(profile.get("builds",0.5)),0.0,1.0)+0.3*clampf(float(identity.get("ambition",0.5)),0.0,1.0)
	var drive:float=(0.30+0.70*held_gap)*lerpf(0.65,1.0,builder) if held_gap>0.0 else 0.0
	if collection_focus:drive+=_target_set_discovery_drive(a,family)
	return clampf(drive,0.0,1.35)

# Exact catalog expectation only: the existing rare+ set roll happens
# inside the existing loot roll. Do not assign value to a wrong-family
# source or treat this score as an extra reward/rarity roll.
static func target_set_stage_value(stage:Dictionary,family:String,drive:float,min_item_level:int=1,discovery_drive:float=0.0)->float:
	# An underlevel source cannot fulfill a mature-gear goal, but an actual
	# missing historical discovery can still make it worthwhile for collectors.
	if int(stage.get("loot_tier",1))<min_item_level:drive=discovery_drive
	if drive<=0.0 or not Economy.SET_DEFINITIONS.has(family):return 0.0
	var family_share:float=1.0 if stage_targets_set(stage,family) else 0.0
	# Existing last-stage elite/heroic loot explicitly chooses any of
	# the five SET_IDS uniformly; credit exactly that fraction rather
	# than a fixed-family chance. Other fixed families contribute zero.
	if family_share==0.0 and str(stage.get("set_family","")) in ["elite","heroic"]:
		family_share=1.0/float(Economy.SET_IDS.size())
	if family_share<=0.0:return 0.0
	var chance:float=float(stage.get("set_chance",0.0))
	chance=clampf(chance/100.0 if chance>1.0 else chance,0.0,1.0)
	if chance<=0.0:return 0.0
	var weights:Array=stage.get("loot_weights",[])
	if weights.is_empty():weights=[65,25,9.2,0.75,0.049,0.001]
	var total:float=0.0
	var rare:float=0.0
	for r in mini(6,weights.size()):
		var weight:float=maxf(0.0,float(weights[r]))
		total+=weight
		if r>=2:rare+=weight
	if total<=0.0:return 0.0
	return 2500.0*chance*(rare/total)*family_share*clampf(drive,0.0,1.35)

static func _late_gear_need(a:Dictionary)->float:
	# Only equipped, usable pieces count; inventory and cosmetics have no value
	# towards this decision. The tier itself continues to be computed by Economy.
	var sum:float=0.0
	var equipped:Dictionary=a.get("equipment",{})
	for slot in Economy.SLOTS:
		var item:Dictionary=equipped.get(slot,{})
		if item.is_empty() or not Economy.can_equip_item(a,item):
			sum+=1.0
			continue
		var level_gap:float=clampf(float(90-int(item.get("level",1)))/60.0,0.0,1.0)
		var rarity_gap:float=clampf(float(4-int(item.get("rarity",0)))/4.0,0.0,1.0)
		sum+=maxf(level_gap,rarity_gap)
	return sum/float(Economy.SLOTS.size())

static func _build_score(a:Dictionary,item:Dictionary)->float:
	if item.is_empty() or not Economy.can_equip_item(a,item):return 0.0
	var id:Dictionary=a.get("identity",{})
	var stats:Dictionary=item.get("stats",{})
	var cls=str(a.get("class_id","warrior"))
	var base=Economy.item_score(item,cls)
	var bonus=0.0
	match str(id.get("build_focus","Баланс")):
		"Атака":bonus=float(stats.get("matk" if cls=="mage" else "atk",0))*1.6
		"Живучесть":bonus=float(stats.get("hp",0))*0.17+float(stats.get("def",0))*1.7
		"Скорость":bonus=float(stats.get("speed",0))*2.4+float(stats.get("dodge",0))*85.0
		"Крит":bonus=float(stats.get("crit",0))*125.0+float(stats.get("crit_dmg",0))*65.0
		"Вампиризм":bonus=float(stats.get("lifesteal",0))*220.0+float(stats.get("hp",0))*0.08
	if cls=="berserker":
		# A two-handed physical bruiser is not a shield tank or magic user.
		# These are shopping/equipment preferences only, never combat bonuses.
		bonus+=float(stats.get("atk",0))*0.30+float(stats.get("crit_dmg",0))*18.0+float(stats.get("lifesteal",0))*24.0
	elif cls=="archer":
		# Ranged physical build preference only, never a combat stat bonus.
		bonus+=float(stats.get("atk",0))*0.25+float(stats.get("speed",0))*0.46+float(stats.get("crit",0))*30.0
	var builds=float(a.get("profile",{}).get("builds",0.5))
	# Expert builders weight real stats highly. Other NPCs may value rarity more.
	return base + bonus*lerpf(0.9,0.50,builds) + float(item.get("rarity",0))*lerpf(3.0,0.2,builds)

static func _maybe_equip(game, a: Dictionary, force: bool = false) -> bool:
	var builds = float(a.get("profile", {}).get("builds", 0.5))
	if not force and game.rng.randf() >= 0.38 + 0.62 * builds:return false
	var candidates:Dictionary={}
	var equipped:Dictionary=a.get("equipment",{})
	var set_slots:Dictionary={}
	var set_choices:Dictionary=Economy.npc_set_choices(a)
	for item in equipped.values()+a.get("inventory",[]):
		var set_id=str(item.get("set_id",""))
		if set_id.is_empty() or not Economy.can_equip_item(a,item):continue
		if not is_same(equipped.get(str(item.get("slot","")),{}),item) and Economy.npc_loot_intent(a,item,set_choices)!="equip":continue
		if not set_slots.has(set_id):set_slots[set_id]={}
		set_slots[set_id][str(item.get("slot",""))]=true
	for slots in set_slots.values():
		if slots.size()>=2:
			# Real multi-piece synergy matters more than isolated item scoring.
			# Shared economy chooses the best valid bundle, never grants pieces.
			if _timed(game):return _start_economy(game,a,"quick_equip",{},"Подбирает комплект")
			Economy.quick_equip(a)
			return true
	for item in a.get("inventory",[]):
		if not Economy.can_equip_item(a,item):continue
		if Economy.npc_protected_loot(item) and Economy.npc_loot_intent(a,item,set_choices)!="equip":continue
		var slot=str(item.get("slot",""))
		var best:Dictionary=candidates.get(slot,equipped.get(slot,{}))
		if _build_score(a,item)>_build_score(a,best)*1.002:
			candidates[slot]=item
	for slot in candidates:
		if _timed(game):return _start_economy(game,a,"equip",{"item_id":str(candidates[slot]["id"])},"Меняет экипировку")
		Economy.equip(a,str(candidates[slot]["id"]))
	return not candidates.is_empty()

# Preserve at most one useful ordinary future-level item per equipment slot.
# Physical custody, actual class eligibility at that future level, and the
# existing set-aware weighted comparison matter; rarity or donation cannot
# fabricate an upgrade. No live actor state is changed by this inspection.
static func _future_gear_keep(a:Dictionary)->Dictionary:
	var best:Dictionary={}
	var level_now:int=int(a.get("level",1))
	var owner:String=str(a.get("id",""))
	var preview:Dictionary=a.duplicate(false)
	for item in a.get("inventory",[]):
		if not item is Dictionary or Economy.npc_protected_loot(item) or int(item.get("rarity",0)) not in [0,1]:continue
		var level:int=int(item.get("level",1))
		var id:String=str(item.get("id",""))
		var slot:String=str(item.get("slot",""))
		if owner.is_empty() or id.is_empty() or str(item.get("owner_id",owner))!=owner or level<=level_now or level>Economy.MAX_LEVEL:continue
		preview["level"]=level
		if not Economy.can_equip_item(preview,item):continue
		var gain:float=float(Economy.compare_items(preview,item).get("score_delta",0.0))
		if gain<=0.001:continue
		var prior:Dictionary=best.get(slot,{})
		if prior.is_empty() or gain>float(prior["gain"])+0.001 or (absf(gain-float(prior["gain"]))<=0.001 and (level<int(prior["level"]) or (level==int(prior["level"]) and id<str(prior["id"])))):
			best[slot]={"id":id,"gain":gain,"level":level}
	var keep:Dictionary={}
	for row in best.values():keep[row["id"]]=true
	return keep

static func _ordinary_sale_ids(a:Dictionary,rarity:int,keep:Dictionary)->Array:
	var ids:Array=[]
	for item in a.get("inventory",[]):
		if int(item.get("rarity",0))!=rarity or Economy.npc_protected_loot(item):continue
		var id:String=str(item.get("id",""))
		if not keep.has(id):ids.append(id)
	return ids

static func _sell_ordinary_npc_rarity(a:Dictionary,rarity:int,keep:Variant=null)->void:
	var ids:Array=_ordinary_sale_ids(a,rarity,keep if keep is Dictionary else _future_gear_keep(a))
	if not ids.is_empty():Economy.sell_ids(a,ids)

static func _try_maintenance(game, a: Dictionary) -> bool:
	var profile: Dictionary = a["profile"]
	var rng: RandomNumberGenerator = game.rng
	var inv: Array = a.get("inventory", [])
	var timed:bool=_timed(game)
	if timed and not inv.is_empty() and _maybe_equip(game,a):return true
	if timed and rng.randf()<0.035:
		var best:Dictionary={}
		var current:Dictionary=Economy.cosmetic_visuals(a)
		for row in Economy.COSMETIC_DEFS:
			var slot:String=str(row["slot"])
			if not Economy._cosmetic_earned(a,row):continue
			if int(row["prestige"])>int(current.get(slot,{}).get("prestige",0)) and int(row["prestige"])>int(best.get(slot,{}).get("prestige",0)):best[slot]=row
		for slot in best:
			if _start_economy(game,a,"cosmetic_equip",{"slot":slot,"cosmetic_id":str(best[slot]["id"])},"Выбирает заслуженное украшение"):return true
	if rng.randf()<(0.17 if _focus(a)=="Коллекция" else 0.035):
		for collection in Economy.collection_catalog(a):
			if not bool(collection.get("can_claim",false)):continue
			if timed:return _start_economy(game,a,"collection_claim",{"collection_id":str(collection["id"])},"Получает награду коллекции")
			var reward:Dictionary=Economy.claim_collection(a,str(collection["id"]))
			if bool(reward.get("ok",false)):
				a["activity"]="Получает награду коллекции"
				_metric(a,"collections_completed")
				_auto_cosmetics(a)
				var title=str(collection["name"])
				_remember(game,a,"Коллекция","Завершена коллекция «%s»; получено звание."%title)
				game.add_event("Коллекция","%s завершил коллекцию «%s» и получил звание!"%[a["nick"],title],{"important":true,"actor_id":a["id"],"context":"collection"})
				WorldChat.say(game,a,"Собрал коллекцию «%s»!"%title,0.65,"Мир",{"kind":"collection"})
				return true
	var late_build:bool=int(a.get("level",1))>=75
	# Late-game loot can keep the bag full indefinitely. Let residents spend
	# legitimately earned gold on long-lived pieces before vendor maintenance
	# occasionally so rank progression is not starved by constant selling.
	if late_build and rng.randf()<0.20+0.20*float(profile["builds"]):
		if _try_equipment_upgrade(game,a,true,true):return true
	if inv.size() > 25 or (inv.size() > 8 and rng.randf() < 0.13):
		if timed:
			if _maybe_equip(game,a,true):return true
			var keep:Dictionary=_future_gear_keep(a)
			for rarity in [0,1]:
				if rarity==1 and inv.size()<=25:continue
				var ids:Array=_ordinary_sale_ids(a,rarity,keep)
				if not ids.is_empty() and _start_economy(game,a,"sell_rarity",{"rarity":rarity,"item_ids":ids},"Продаёт ненужные предметы"):return true
			for item in inv:
				var equipped:Dictionary=a.get("equipment",{}).get(str(item.get("slot","")),{})
				if equipped.is_empty() or Economy.npc_protected_loot(item) or int(item.get("level",1))>int(a.get("level",1)):continue
				var score:float=_build_score(a,item);var current:float=_build_score(a,equipped)
				if score<current*0.92 and (int(item.get("level",1))+3<=int(a["level"]) or score<current*0.72):
					if _start_economy(game,a,"sell",{"item_id":str(item["id"])},"Продаёт устаревший предмет"):return true
			# Nothing can be safely sold: continue to normal shop/upgrade
			# decisions below, rather than starving an actor with protected loot.
		else:
			_maybe_equip(game, a, true)
			var before = int(a.get("gold", 0))
			# Keep protected trophies and the same bounded useful future gear.
			var keep:Dictionary=_future_gear_keep(a)
			_sell_ordinary_npc_rarity(a,0,keep)
			if inv.size() > 25:
				_sell_ordinary_npc_rarity(a,1,keep)
				# Sell only real obsolete ordinary alternatives. Rare/unique/set or
				# highly enhanced gear is held or traded through actual auction custody,
				# never silently destroyed as vendor clutter.
				var candidates: Array = a.get("inventory", []).duplicate()
				for item in candidates:
					if a.get("inventory", []).size() <= 18:
						break
					var equipped: Dictionary = a.get("equipment", {}).get(str(item.get("slot", "")), {})
					if equipped.is_empty() or Economy.npc_protected_loot(item):
						continue
					# Eligibility includes actor level. Keep future-level alternatives
					# through this score-based cleanup rather than treating them as zero value.
					if int(item.get("level",1))>int(a.get("level",1)):continue
					var old_enough = int(item.get("level", 1)) + 3 <= int(a.get("level", 1))
					var candidate_score = _build_score(a,item)
					var current_score = _build_score(a,equipped)
					if (old_enough or candidate_score < current_score*0.72) and candidate_score < current_score * 0.92:
						Economy.sell(a, str(item["id"]))
			if int(a.get("gold", 0)) > before:
				a["activity"] = "Продаёт ненужные предметы"
				return true
	var equip: Dictionary = a.get("equipment", {})
	var gold = int(a.get("gold", 0))
	if gold >= Economy.shop_gear_price(a) * 2 and rng.randf() < 0.08 * float(profile["builds"]):
		var slot = ""
		var worst = -1.0
		for candidate in ["weapon", "helmet", "chest", "gloves", "boots", "ring", "amulet"]:
			var item: Dictionary = equip.get(candidate, {})
			var age = float(int(a.get("level", 1)) - int(item.get("level", 1))) - float(item.get("rarity", 0)) * 1.7
			if age > worst:
				worst = age
				slot = candidate
		if worst >= 2.0 and not slot.is_empty():
			if timed:return _start_economy(game,a,"buy_gear",{"slot":slot},"Покупает снаряжение за золото")
			var purchased: Dictionary = Economy.buy_gear(a, slot, rng)
			if bool(purchased.get("ok", false)):
				a["activity"] = "Покупает снаряжение за золото"
				_maybe_equip(game, a, true)
				return true
	if gold >= 250 and not equip.is_empty() and rng.randf() < 0.09 + float(profile["builds"]) * 0.13 + (0.10 if late_build else 0.0):
		return _try_equipment_upgrade(game,a,late_build)
	return false

static func _try_equipment_upgrade(game,a:Dictionary,late_build:bool,stable_only:bool=false)->bool:
	var choices:Array=[]
	var gold:int=int(a.get("gold",0))
	for it in a.get("equipment",{}).values():
		if not it is Dictionary or it.is_empty() or not Economy.can_equip_item(a,it):continue
		var cost:int=Economy.upgrade_cost(it)
		if cost<=0 or cost>gold:continue
		if stable_only and (int(it.get("level",0))<70 or int(it.get("rarity",0))<3):continue
		if int(it.get("upgrade",0))>=3 and not Economy.npc_upgrade_willing(a,it):continue
		choices.append(it)
	var identity:Dictionary=a.get("identity",{})
	var fav=str(identity.get("favorite_slot",""))
	var chase:float=float(a.get("profile",{}).get("risk",0.5))*float(identity.get("ambition",0.5))
	var specialist:bool=str(a.get("archetype","")) in ["PvP-фанат","Задрот","Оптимизатор","Кит"]
	choices.sort_custom(func(x,y):
		var sx=int(x.get("upgrade",0)) - (2 if str(x.get("slot",""))==fav else 0)
		var sy=int(y.get("upgrade",0)) - (2 if str(y.get("slot",""))==fav else 0)
		if late_build:
			# Do not first sink ranks into obsolete items from act one.
			sx-=int(x.get("rarity",0))*2+int(int(x.get("level",1))/15)
			sy-=int(y.get("rarity",0))*2+int(int(y.get("level",1))/15)
			# Some ambitious specialists genuinely chase a long-lived favorite;
			# other residents balance ranks across all pieces.
			if specialist and int(x.get("level",1))>=70 and int(x.get("rarity",0))>=4 and str(x.get("slot",""))==fav:
				sx-=roundi(5.0*chase)
			if specialist and int(y.get("level",1))>=70 and int(y.get("rarity",0))>=4 and str(y.get("slot",""))==fav:
				sy-=roundi(5.0*chase)
		return sx<sy)
	if choices.is_empty():return false
	if _timed(game):return _start_economy(game,a,"upgrade",{"item_id":str(choices[0]["id"])},"Пробует заточку")
	var result:Dictionary=Economy.upgrade(a,str(choices[0]["id"]),game.rng)
	if bool(result.get("ok",false)):
		if bool(result.get("upgraded",false)):
			a["activity"]="Улучшает экипировку до +%d"%int(result["rank_after"])
		else:
			a["activity"]="Неудачная заточка: потрачено золото"
		return true
	return false

static func _try_special_pve(game, a: Dictionary) -> bool:
	var profile: Dictionary = a["profile"]
	var own_power = maxf(1.0, float(Combat.power(a)))
	var status: Dictionary = game.boss_status()
	var level = int(a.get("level", 1))
	if level >= int(status.get("min_level",3)) and int(game.energy_of(a)) >= 20 and bool(status.get("active", false)) and int(a.get("boss_cycle_attempted", -1)) != int(status.get("cycle", -1)):
		var boss = Combat.world_boss(int(status.get("level", 5)))
		if own_power / maxf(1.0, float(Combat.power(boss))) > lerpf(1.3, 0.8, float(profile["risk"])) and game.rng.randf() < 0.38:
			if _timed(game):return _start_solo(game,a,"boss",{},"Охота на древнего дракона")
			var result: Dictionary = game.do_boss(a, false)
			if bool(result.get("ok", false)):
				_metric(a, "pve_attempts")
				a["activity"] = "Охота на древнего дракона"
				a["last_combat"] = game.time_min
				a["last_pve"] = game.time_min
				if int(result.get("winner", 1)) == 0:
					_metric(a, "boss_wins")
					_record_loot(game, a, result.get("reward", {}).get("items", []), false)
					_maybe_equip(game, a)
				return true
	var tower_interest = 0.07 + float(profile["persistence"]) * 0.04
	if _focus(a)=="Башня":tower_interest += 0.15
	if _dungeons_complete(a):
		tower_interest += 0.22
	if level >= 3 and int(game.energy_of(a)) >= 15 and game.rng.randf() < tower_interest:
		var floor = int(a.get("tower", 0)) + 1
		if floor <= 100 and own_power / maxf(1.0, float(Combat.power(Combat.tower_enemy(floor)))) > 0.95:
			if _timed(game):return _start_solo(game,a,"tower",{"floor":floor},"Башня испытаний, этаж %d"%floor)
			var result: Dictionary = game.do_tower(a, floor, false)
			if bool(result.get("ok", false)):
				_metric(a, "pve_attempts")
				a["activity"] = "Башня испытаний, этаж %d" % floor
				a["last_combat"] = game.time_min
				a["last_pve"] = game.time_min
				if int(result.get("winner", 1)) == 0:
					_metric(a, "tower_wins")
					_record_loot(game, a, result.get("reward", {}).get("items", []), false)
					_maybe_equip(game, a)
				return true
	return false

static func _progress_key(difficulty:String,dungeon_id:int)->String:
	return str(dungeon_id) if difficulty=="normal" else "%s_%d"%[difficulty,dungeon_id]

static func _dungeons_complete(a:Dictionary,difficulty:String="normal")->bool:
	var progress:Dictionary=a.get("progress",{})
	for i in range(5):
		if int(progress.get(_progress_key(difficulty,i),0))<4:return false
	return true

static func _available_modes(a:Dictionary)->Array:
	var module:Variant=Combat
	return module.available_difficulties(a) if module.has_method("available_difficulties") else ["normal"]

static func _cached_dungeons(difficulty:String="normal")->Array:
	if not _dungeon_cache.has(difficulty):
		var module:Variant=Combat
		var list:Array=module.dungeons(difficulty) if module.has_method("available_difficulties") else Combat.dungeons()
		for d in list:
			var stages:Array=d["stages"]
			for i in stages.size():
				var enemy:Dictionary=module.enemy(int(d["id"]),i+1,difficulty) if module.has_method("available_difficulties") else Combat.enemy(int(d["id"]),i+1)
				stages[i]["world_enemy_power"]=maxf(1.0,float(Combat.power(enemy)))
		_dungeon_cache[difficulty]=list
	return _dungeon_cache[difficulty]

static func _mode_label(mode:String)->String:
	return "Элитный" if mode=="elite" else ("Героический" if mode=="heroic" else "Обычный")

static func _farm(game, a: Dictionary) -> bool:
	var rng:RandomNumberGenerator=game.rng
	var profile:Dictionary=a["profile"]
	var lv=int(a.get("level",1))
	var progress:Dictionary=a.get("progress",{})
	var own_power=maxf(1.0,float(Combat.power(a)))
	var mode_choices=_available_modes(a)
	var chosen:Dictionary={}
	var best_score=-INF
	var kind=str(a.get("archetype",""))
	var owned_names:Array=[]
	var collection_book:Dictionary=a.get("collections",{})
	var collection_focus:bool=kind=="Коллекционер" or _focus(a)=="Коллекция"
	if collection_focus:
		for remembered in collection_book.get("unique",{}):owned_names.append(str(remembered))
		for it in a.get("equipment",{}).values():owned_names.append(str(it.get("name","")))
		for it in a.get("inventory",[]):owned_names.append(str(it.get("name","")))
	var ambition=float(a.get("identity",{}).get("ambition",0.5))
	var desire_completion=lerpf(0.75,1.35,ambition)
	var threshold=lerpf(1.32,0.65,float(profile["risk"]))
	var decision_noise=lerpf(0.25,0.06,float(profile["luck"]))
	var wanted_family=wanted_set_family(a)
	var set_drive:float=target_set_farm_drive(a,wanted_family,collection_focus) if collection_focus or lv>=95 else 0.0
	var set_min_level:int=target_set_min_level(a)
	var discovery_drive:float=_target_set_discovery_drive(a,wanted_family) if collection_focus else 0.0
	var late_need:float=_late_gear_need(a) if lv>=75 else 0.0
	for difficulty in mode_choices:
		var complete=_dungeons_complete(a,str(difficulty))
		for dungeon in _cached_dungeons(str(difficulty)):
			var dungeon_id=int(dungeon["id"])
			if lv<int(dungeon.get("min_level",1)):continue
			var progress_key=_progress_key(str(difficulty),dungeon_id)
			var cleared=int(progress.get(progress_key,0))
			var stages:Array=dungeon["stages"]
			for index in mini(stages.size(),cleared+1):
				var stage=index+1
				var stage_cfg:Dictionary=stages[index]
				if lv<int(stage_cfg.get("min_level",1)):continue
				var ratio=own_power/float(stage_cfg["world_enemy_power"])
				var pushing=stage>cleared
				if pushing and ratio<threshold and not (difficulty=="normal" and dungeon_id==0 and cleared==0):continue
				var xp_weight=0.8 if collection_focus else 1.0
				# XP after cap has no progression value. Mature residents pursue
				# real gear/set upgrades and collections rather than useless XP.
				if lv>=95:xp_weight*=clampf(float(Economy.MAX_LEVEL-lv)/5.0,0.0,1.0)
				var gold_weight=0.8 if kind=="Экономный" else 0.25
				var score=float(stage_cfg.get("xp",1))*xp_weight+float(stage_cfg.get("gold",1))*gold_weight
				if difficulty!="normal" and (collection_focus or lv>=95):
					var set_value:float=target_set_stage_value(stage_cfg,wanted_family,set_drive,set_min_level,discovery_drive)
					score+=float(stage_cfg.get("loot_chance",0.0))*(float(stage_cfg.get("loot_tier",1))*2.5+set_value)
				if difficulty!="normal" and lv>=75:
					# Reward potential, not a grant: higher-level, better rarity pools
					# are attractive as existing gear becomes obsolete at endgame.
					var weights:Array=stage_cfg.get("loot_weights",[])
					var total:float=0.0
					var high:float=0.0
					for r in weights.size():
						total+=float(weights[r])
						if r>=3:high+=float(weights[r])*(1.0+float(r-3)*0.8)
					var loot_level=float(stage_cfg.get("loot_tier",1))
					score+=late_need*float(stage_cfg.get("loot_chance",0.0))*loot_level*loot_level*0.40*high/maxf(1.0,total)
				if collection_focus and stage_cfg.has("unique_item") and Economy.UNIQUE_BOSS_ITEMS.has(str(stage_cfg["unique_item"])):
					var wanted=str(stage_cfg["unique_item"])
					var owned=false
					for item_name in owned_names:
						if wanted in item_name:owned=true;break
					if not owned:score*=1.55
				if dungeon_id==int(a.get("identity",{}).get("favorite_dungeon",-1)):score*=1.15+0.30*ambition
				if pushing:
					score*=1.24+0.30*float(profile["risk"])
					# Prepare a real unlock, revisiting uncompleted early stages instead
					# of endlessly farming the highest available XP source.
					if not complete and difficulty=="heroic":
						# Endgame completion is itself a real long-term goal. Otherwise
						# a max-level NPC can farm its favorite boss forever, ignoring
						# a still-unbeaten but fully winnable earlier heroic stage.
						score+=6500.0*desire_completion
					elif not complete and ((difficulty=="normal" and lv>=25) or (difficulty=="elite" and lv>=65)):
						score+=(650.0 if difficulty=="normal" else 2400.0)*desire_completion
					elif not complete and _focus(a)=="Подземелья" and ambition>0.67:score+=20.0*lv
				score*=clampf(ratio/threshold,0.18,1.1)
				var fail_key="%s:%d:%d"%[difficulty,dungeon_id,stage]
				if fail_key==str(a.get("last_failed_stage","")) and game.time_min-float(a.get("last_dungeon_fail",-10000))<40.0:score*=0.14
				score*=rng.randf_range(1.0-decision_noise,1.0+decision_noise)
				if score>best_score:
					best_score=score
					chosen={"id":dungeon_id,"stage":stage,"difficulty":difficulty,"progress_key":progress_key,"name":dungeon["name"],"stage_name":stage_cfg.get("name","")}
	if chosen.is_empty():return false
	var dungeon_id=int(chosen["id"])
	var stage=int(chosen["stage"])
	var difficulty=str(chosen["difficulty"])
	var key=str(chosen["progress_key"])
	var old_lv=lv
	var old_progress=int(progress.get(key,0))
	var title="%s · %s"%[chosen["name"],_mode_label(difficulty)]
	a["activity"]="%s · этап %d"%[title,stage]
	if _timed(game):return _start_solo(game,a,"dungeon",{"dungeon_id":dungeon_id,"stage":stage,"difficulty":difficulty},str(a["activity"]))
	var result:Dictionary=game.do_dungeon(a,dungeon_id,stage,false,difficulty)
	if not bool(result.get("ok",false)):return false
	var reward:Dictionary=result.get("reward",{})
	a["last_pve"]=float(game.time_min)
	_metric(a,"pve_attempts")
	if int(result.get("winner",1))==0:
		_metric(a,"dungeon_wins")
		if difficulty!="normal":_metric(a,difficulty+"_wins")
		_metric(a,"gold_earned",int(reward.get("gold",0)))
		_metric(a,"xp_earned",int(reward.get("xp",0)))
		_record_loot(game,a,reward.get("items",[]),false)
		_maybe_equip(game,a)
		if int(a.get("level",1))>old_lv:_remember(game,a,"Мир","Достиг %d уровня."%int(a["level"]))
		if int(progress.get(key,0))>old_progress:
			_remember(game,a,"Подземелья","Пройден этап %d: %s."%[stage,title])
			_say(game,a,"Прошёл %s, этап %d!"%[title,stage],0.18)
			if difficulty=="heroic" and _dungeons_complete(a,"heroic") and not bool(a.get("heroic_completion_announced",false)):
				a["heroic_completion_announced"]=true
				_metric(a,"heroic_full_clear")
				_auto_cosmetics(a)
				var milestone="%s завершил все пять героических подземелий!"%str(a["nick"])
				game.add_event("Подземелья",milestone,{"important":true,"actor_id":a["id"],"context":"heroic_completion"})
				_remember(game,a,"Подземелья",milestone)
	else:
		_metric(a,"dungeon_losses")
		a["last_loss"]=game.time_min
		a["last_failed_stage"]="%s:%d:%d"%[difficulty,dungeon_id,stage]
		a["last_dungeon_fail"]=game.time_min
		_say(game,a,"Не прошёл этап %d в «%s», нужно усилиться."%[stage,title],0.16)
	return true

static func combat_choice_profile(a:Dictionary)->Dictionary:
	# Decision preferences, not extra actions or combat bonuses. Same actual
	# attributes and worn items give the same choices even if budget, VIP,
	# spending style or archetype labels differ. Count only real worn progress.
	var profile:Dictionary=a.get("profile",{})
	var identity:Dictionary=a.get("identity",{})
	var aggression:float=clampf(float(profile.get("aggression",0.5)),0.0,1.0)
	var builds:float=clampf(float(profile.get("builds",0.5)),0.0,1.0)
	var persistence:float=clampf(float(profile.get("persistence",0.5)),0.0,1.0)
	var risk:float=clampf(float(profile.get("risk",0.5)),0.0,1.0)
	var ambition:float=clampf(float(identity.get("ambition",0.5)),0.0,1.0)
	var focus:String=_focus(a)
	var progressed:int=0
	var equipment:Dictionary=a.get("equipment",{})
	for slot in Economy.SLOTS:
		var item:Dictionary=equipment.get(slot,{})
		if item.is_empty() or str(item.get("id","")).is_empty() or str(item.get("owner_id",a.get("id","")))!=str(a.get("id","")) or not Economy.can_equip_item(a,item):continue
		if int(item.get("level",1))>1 or int(item.get("rarity",0))>0 or int(item.get("upgrade",0))>0:
			progressed+=1
	var gear_ready:float=clampf(float(progressed)/3.0,0.0,1.0)
	var competitive:float=clampf(0.65*aggression+0.20*builds+0.15*ambition,0.0,1.0)
	var pve_preference:float=clampf(0.45*builds+0.35*persistence+0.20*ambition,0.0,1.0)
	var progress_focus:float=1.15 if focus in ["Подземелья","Башня"] else (0.65 if focus=="Экономика" else 0.95)
	return {"gear_ready":gear_ready,"test_gap":lerpf(24.0,6.0,competitive),
		"test_chance":lerpf(0.45,0.95,competitive)*gear_ready,
		"progress_gap":lerpf(58.0,24.0,pve_preference),
		"progress_chance":clampf(pve_preference*progress_focus*lerpf(0.55,1.0,gear_ready),0.0,0.9),
		"arena_gap":lerpf(9.0,4.0,competitive),
		"arena_bonus":0.32*clampf((competitive-0.60)/0.40,0.0,1.0),
		"target_ratio":lerpf(0.55,1.06,risk),"rating_distance":lerpf(180.0,145.0,builds),
		"target_weight":lerpf(2.4,1.45,risk),"strong_ratio":lerpf(1.05,1.40,risk)}

static func _want_arena(game, a: Dictionary, choice:Dictionary={}) -> bool:
	var policy:Dictionary=choice if not choice.is_empty() else combat_choice_profile(a)
	if int(a.get("level",1))<2 and float(policy["gear_ready"])<=0.0:return false
	var profile: Dictionary = a["profile"]
	if game.time_min-float(a.get("last_attack",-10000.0))<float(policy["arena_gap"]):return false
	var aggression = float(profile["aggression"])
	var chance = aggression * aggression * 0.70
	chance *= 1.45 if _focus(a)=="Арена" else (0.65 if _focus(a)=="Подземелья" else 1.0)
	if _dungeons_complete(a):
		chance += 0.10 * aggression
		if int(a.get("level",1))>=30:chance+=0.12+0.10*aggression
	chance+=float(policy["arena_bonus"])
	if game.time_min - float(a.get("last_loss", -10000.0)) < 15.0:
		chance *= 0.55 + float(profile["persistence"])
	return game.rng.randf()<clampf(chance,0.0,1.0)

static func _recent_opponent(a: Dictionary, b: Dictionary, now: float) -> bool:
	var history: Array = a.get("history", [])
	for i in range(history.size() - 1, maxi(-1, history.size() - 7), -1):
		var h: Dictionary = history[i]
		if str(h.get("opponent_id", "")) == str(b.get("id", "")) and now - float(h.get("time_min", h.get("time", 0.0))) < 45.0:
			return true
	return false

static func _player_busy(game) -> bool:
	var pending: Variant = game.get("manual_pending")
	return bool(game.offline_catchup_active) or bool(game.player_resting) or (pending is Dictionary and not pending.is_empty())

static func _class_matchup_cost(a:Dictionary,b:Dictionary)->float:
	# Soft, imperfect knowledge of the actual class kits. The AI prefers
	# targets whose armour suits its penetration and is wary of dodge/range.
	# Ratings, true power, social ties and risk remain the dominant choices.
	var own:String=str(a.get("class_id","warrior"))
	var enemy:String=str(b.get("class_id","warrior"))
	var expertise:float=clampf(float(a.get("profile",{}).get("builds",0.5)),0.0,1.0)
	var modifier:float=0.0
	if own=="berserker":
		match enemy:
			"warrior":modifier=-0.16
			"assassin":modifier=0.09
			"mage":modifier=0.12
	elif own=="archer":
		match enemy:
			"assassin":modifier=0.12
			"warrior","berserker":modifier=0.06
	elif enemy=="archer":
		match own:
			"assassin":modifier=-0.10
			"warrior":modifier=-0.04
	elif enemy=="berserker":
		match own:
			"warrior":modifier=0.10
			"assassin","mage":modifier=-0.08
	return modifier*lerpf(0.4,1.0,expertise)

static func _defender_available(game,b:Dictionary)->bool:
	if _timed(game):return Scheduler.can_passive_defend(game,str(b["id"]))
	return not (str(b["id"])=="player" and _player_busy(game)) and not (game.has_method("actor_in_manual_battle") and game.actor_in_manual_battle(str(b["id"])))

static func _choose_target(game, a: Dictionary, choice:Dictionary={}) -> Dictionary:
	var rng: RandomNumberGenerator = game.rng
	var own_power = maxf(1.0, float(Combat.power(a)))
	var profile: Dictionary = a["profile"]
	var policy:Dictionary=choice if not choice.is_empty() else combat_choice_profile(a)
	var best: Dictionary = {}
	var best_score = INF
	if float(profile["aggression"]) > 0.65 and rng.randf() < 0.18:
		var history: Array = a.get("history",[])
		for idx in range(history.size()-1,maxi(-1,history.size()-10),-1):
			var h: Dictionary = history[idx]
			if str(h.get("kind","")) != "arena" or bool(h.get("won",true)) or game.time_min - float(h.get("time_min",0.0)) < 45.0:
				continue
			var rival: Dictionary = game.get_actor(str(h.get("opponent_id","")))
			if rival.is_empty() or not _defender_available(game,rival):
				continue
			if own_power / maxf(1.0,float(Combat.power(rival))) >= 0.90 and not _recent_opponent(a,rival,game.time_min):
				return rival
	# A sample of real persistent server characters, never generated opponents.
	# Arena targeting depends on rank, expected strength, risk, and recent matches.
	for i in 28:
		var idx = rng.randi_range(0 if not _timed(game) and _player_busy(game) else -1, game.npcs.size() - 1)
		var b: Dictionary = game.player if idx < 0 else game.npcs[idx]
		if b.is_empty() or str(b.get("id", "")) == str(a.get("id", "")) or not _defender_available(game,b):
			continue
		if idx >= 0 and not bool(b.get("online", false)) and rng.randf() < 0.8:
			continue
		if _recent_opponent(a, b, game.time_min):
			continue
		# The human remains a real eligible defender, not a special matching target.
		var their_power = maxf(1.0, float(Combat.power(b)))
		var ratio = their_power / own_power
		var desired:float=float(policy["target_ratio"])
		var score = absf(float(a.get("rating",1000))-float(b.get("rating",1000)))/float(policy["rating_distance"])
		var bond:Dictionary=a.get("relations",{}).get(str(b.get("id","")),{})
		score -= float(bond.get("rivalry",0.0))*float(a.get("identity",{}).get("competitive_memory",0.5))*0.85
		score += Relations.friendship(a,b)*1.35 + float(bond.get("trust",0.0))*0.25
		score += absf(log(maxf(0.05, ratio / desired)))*float(policy["target_weight"])
		score += _class_matchup_cost(a,b)
		score += rng.randf_range(0.0, lerpf(1.1, 0.35, float(profile["luck"])))
		if ratio>float(policy["strong_ratio"]) and float(profile["risk"])<0.8:
			score += 3.0
		if score < best_score:
			best_score = score
			best = b
	return best

static func arena_opponents(game, actor: Dictionary, count: int = 5) -> Array:
	var pool: Array = []
	var self_id = str(actor.get("id", ""))
	var own_power = maxf(1.0, float(Combat.power(actor)))
	var rating = int(actor.get("rating", 1000))
	for b in _all_actors(game):
		if str(b.get("id", "")) == self_id or (game.has_method("coop_real_human") and game.coop_real_human(str(b.get("id","")))):
			continue # Peer PvP is not an implemented action in this beta.
		var their_power = maxf(1.0, float(Combat.power(b)))
		var score = absf(float(b.get("rating", 1000)) - rating) / 160.0 + absf(log(their_power / own_power)) * 2.6
		if _recent_opponent(actor, b, game.time_min):
			score += 1.5
		pool.append({"actor":b, "score":score})
	pool.sort_custom(func(x, y):
		if not is_equal_approx(float(x["score"]), float(y["score"])):
			return float(x["score"]) < float(y["score"])
		return str(x["actor"]["id"]) < str(y["actor"]["id"]))
	var result: Array = []
	for i in mini(count, pool.size()):
		result.append(pool[i]["actor"])
	return result

static func _all_actors(game) -> Array:
	var all: Array = []
	if not game.player.is_empty():
		all.append(game.player)
	all.append_array(game.npcs)
	if game.has_method("coop_real_human"):all.append_array(game.peer_actors)
	return all

static func leaderboard(game, by: String = "rating", limit: int = 20) -> Array:
	var scored: Array = []
	for a in _all_actors(game):
		var value:float=0.0
		if by=="power":value=float(Combat.power(a))
		elif by in ["gear_score","gs"]:value=float(Economy.gear_score(a))
		elif by.begins_with("season_"):value=float(a.get("season",{}).get(by.trim_prefix("season_"),1000 if by=="season_rating" else 0))
		else:value=float(a.get("rating" if by=="elo" else by,0))
		scored.append({"actor":a, "value":value})
	scored.sort_custom(func(x, y):
		if not is_equal_approx(float(x["value"]), float(y["value"])):
			return float(x["value"]) > float(y["value"])
		var a: Dictionary = x["actor"]
		var b: Dictionary = y["actor"]
		if by=="season_rating" and int(a.get("season",{}).get("wins",0))!=int(b.get("season",{}).get("wins",0)):
			return int(a.get("season",{}).get("wins",0))>int(b.get("season",{}).get("wins",0))
		if by!="season_rating" and int(a.get("level", 1)) != int(b.get("level", 1)):
			return int(a.get("level", 1)) > int(b.get("level", 1))
		return str(a.get("id", "")) < str(b.get("id", "")))
	var ranks: Array = []
	for i in mini(limit, scored.size()) if limit >= 0 else scored.size():
		ranks.append(scored[i]["actor"])
	return ranks

static func online_count(game) -> int:
	var count = 0 if game.player.is_empty() or game.offline_catchup_active else 1
	for actor in game.npcs:
		if bool(actor.get("online", false)):
			count += 1
	if game.has_method("coop_real_human"):
		for actor in game.peer_actors:
			if bool(actor.get("online",false)):count+=1
	return count

static func _league_index(rating: int) -> int:
	for i in range(LEAGUE_MIN.size() - 1, -1, -1):
		if rating >= int(LEAGUE_MIN[i]):
			return i
	return 0

static func league(rating: int) -> String:
	return LEAGUES[_league_index(rating)]

static func _rating_before(a: Dictionary, b: Dictionary) -> bool:
	if b.is_empty():
		return true
	if int(a.get("rating",1000)) != int(b.get("rating",1000)):
		return int(a.get("rating",1000)) > int(b.get("rating",1000))
	if int(a.get("level",1)) != int(b.get("level",1)):
		return int(a.get("level",1)) > int(b.get("level",1))
	return str(a.get("id","")) < str(b.get("id",""))

static func _rating_leader(game) -> Dictionary:
	var best: Dictionary = {}
	for a in _all_actors(game):
		if _rating_before(a,best):
			best = a
	return best

static func arena_fight(game, a: Dictionary, b: Dictionary, detailed: bool = false) -> Dictionary:
	if a.is_empty() or b.is_empty() or str(a.get("id", "")) == str(b.get("id", "")):
		return {"ok":false, "error":"Неверный соперник"}
	var pre_power_a = Combat.power(a)
	var pre_power_b = Combat.power(b)
	var result: Dictionary = Combat.fight(a,b,game.rng,detailed)
	result["a_power_before"] = pre_power_a
	result["b_power_before"] = pre_power_b
	return apply_arena_result(game,a,b,result)

static func apply_arena_result(game, a: Dictionary, b: Dictionary, result: Dictionary) -> Dictionary:
	if a.is_empty() or b.is_empty() or str(a.get("id", "")) == str(b.get("id", "")) or not int(result.get("winner",-1)) in [0,1]:
		return {"ok":false,"error":"Неверный результат арены"}
	if bool(result.get("arena_applied",false)):
		return result
	if result.has("a") and str(result["a"].get("id","")) != str(a["id"]):
		return {"ok":false,"error":"Участник боя не совпадает"}
	if result.has("b") and str(result["b"].get("id","")) != str(b["id"]):
		return {"ok":false,"error":"Соперник боя не совпадает"}
	var before_a = int(a.get("rating", 1000))
	var before_b = int(b.get("rating", 1000))
	var expected = 1.0 / (1.0 + pow(10.0, (before_b - before_a) / 400.0))
	var previous_leader = str(_rating_leader(game).get("id", ""))
	var pre_power_a = int(result.get("a_power_before",0))
	var pre_power_b = int(result.get("b_power_before",0))
	var a_won = int(result.get("winner", 1)) == 0
	var passive:bool=result.get("passive_defense",false)==true
	if passive and result.get("passive_ids",[str(b["id"])])!=[str(b["id"])]:return {"ok":false,"error":"Неверный пассивный защитник"}
	if passive:result["passive_ids"]=[str(b["id"])]
	var reward_rng:RandomNumberGenerator=game.rng
	if result.has("reward_seed"):
		reward_rng=RandomNumberGenerator.new()
		reward_rng.seed=int(result["reward_seed"])
	# Standard zero-sum Elo; all participants use the same K and real result.
	var delta = int(round(36.0 * ((1.0 if a_won else 0.0) - expected)))
	delta = clampi(delta, -before_a, before_b)
	a["rating"] = before_a + delta
	b["rating"] = before_b - delta
	_bond(game,a,b,"Арена",a_won)
	if not passive:_bond(game,b,a,"Арена",not a_won)
	var season_delta=Seasons.apply_match(game,a,b,a_won,passive)
	var reward_a = _arena_record(game,a,b,a_won,before_a,delta,bool(result.get("forfeit",false)),not bool(result.get("forfeit",false)),pre_power_a,pre_power_b,before_b,false,reward_rng)
	var reward_b = _arena_record(game,b,a,not a_won,before_b,-delta,false,not bool(result.get("forfeit",false)),pre_power_b,pre_power_a,before_a,passive,reward_rng)
	result["season_rating_delta"]=season_delta
	# The leader event is based on the actual standings after the match.
	var winner: Dictionary = a if a_won else b
	if str(b.get("id", "")) == "player" and str(a.get("id", "")) != "player":
		game.add_event("Арена", "%s вызвал вас на бой: %s (%d Elo)." % [a["nick"], "поражение" if a_won else "победа", -delta],{"important":true,"actor_id":a["id"],"context":"arena"})
	var loser: Dictionary = b if a_won else a
	var leader = _rating_leader(game)
	if int(leader.get("rating", 0)) >= 1050 and int(leader.get("wins",0))>=3 and str(leader.get("id", "")) != previous_leader:
		var last=float(game.season_state.get("leader_event_at",-10000.0))
		var last_rating=int(game.season_state.get("leader_event_rating",1000))
		if game.time_min-last>=12.0 or int(leader["rating"])>=last_rating+50:
			game.add_event("Арена", "%s занял первое место в рейтинге (%d)!" % [leader["nick"], leader["rating"]],{"important":true,"actor_id":leader["id"],"rating":leader["rating"]})
			game.season_state["leader_event_at"]=game.time_min
			game.season_state["leader_event_rating"]=leader["rating"]
			game.season_state["leader_event_id"]=leader["id"]
		if not passive or str(leader["id"])!=str(b["id"]):_remember(game, leader, "Арена", "Первое место рейтинга: %d." % leader["rating"])
	if pre_power_a > 0 and pre_power_b > 0 and ((a_won and pre_power_a < pre_power_b) or (not a_won and pre_power_b < pre_power_a)):
		if not passive or a_won:_say(game, winner, "Победил %s, хотя у него мощь выше!" % loser["nick"], 0.45)
	else:
		if not passive or a_won:_say(game, winner, "Хороший бой с %s, теперь рейтинг %d." % [loser["nick"], winner["rating"]], 0.19)
	if not passive or not a_won:_say(game, loser, "Проиграл %s. Нужен другой билд." % winner["nick"], 0.16)
	result["ok"] = true
	result["arena_applied"] = true
	result["kind"] = "arena"
	result["title"] = "Арена · %s" % b.get("nick", "")
	result["rating_delta"] = delta
	result["opponent_rating_delta"] = -delta
	result["rating_before"] = before_a
	result["rating_after"] = int(a["rating"])
	result["reward"] = reward_a
	result["opponent_reward"] = reward_b
	if game.has_method("record_battle_stats"):
		game.record_battle_stats(result,"arena","arena:%s:%d"%[a["id"],int(a.get("wins",0))+int(a.get("losses",0))])
	return result

static func _competitive_arena_loot(actor:Dictionary,opponent:Dictionary,now:float,own_power:float,foe_power:float,won:bool,real_match:bool)->Dictionary:
	var lv:int=int(actor.get("level",1));var other_lv:int=int(opponent.get("level",1))
	if not won or not real_match or lv<30 or own_power<=0.0 or foe_power/own_power<0.65 or other_lv<lv-12:return {}
	for h in actor.get("history",[]):
		if str(h.get("kind",""))=="arena" and str(h.get("opponent_id",""))==str(opponent.get("id","")) and now-float(h.get("time_min",h.get("time",-10000)))<60.0:return {}
	var tier:int=mini(lv,other_lv+3)
	var weights:Array=[12,36,43,8,0.98,0.02] if tier<60 else ([3,23,54,18,1.95,0.05] if tier<85 else [0,14,54,27,4.9,0.1])
	return {"chance":0.26 if tier<60 else 0.32,"tier":tier,"weights":weights,"source":"Арена · заслуженный трофей","set_family":wanted_set_family(actor) if tier>=75 else "","set_chance":0.06 if tier>=75 else 0.0}

static func _arena_record(game, actor: Dictionary, opponent: Dictionary, won: bool, old_rating: int, delta: int, forfeited:bool=false, activity_reward:bool=true,own_power:float=0.0,foe_power:float=0.0,opponent_rating:int=1000,passive:bool=false,reward_rng:RandomNumberGenerator=null) -> Dictionary:
	var key = "wins" if won else "losses"
	if passive or actor.has("active_arena_wins"):
		if not actor.has("active_arena_wins"):
			actor["active_arena_wins"]=int(actor.get("wins",0))
			actor["active_arena_losses"]=int(actor.get("losses",0))
		if not passive:actor["active_arena_"+key]=int(actor.get("active_arena_"+key,0))+1
	actor[key] = int(actor.get(key, 0)) + 1
	if not passive:
		actor["last_arena"] = game.time_min
		_metric(actor, "pvp_matches")
		if won:_metric(actor, "arena_wins")
		else:actor["last_loss"] = game.time_min
	if not actor.has("history"):
		actor["history"] = []
	var history: Array = actor["history"]
	var loot:Dictionary=_competitive_arena_loot(actor,opponent,float(game.time_min),own_power,foe_power,won,activity_reward and not forfeited and not passive)
	history.append({"time":game.time_min,"time_min":game.time_min,"kind":"arena","result":"Сдача" if forfeited else ("Победа" if won else "Поражение"),"opponent_id":str(opponent.get("id", "")),"opponent":str(opponent["nick"]),"opponent_nick":str(opponent["nick"]),"won":won,"winner":won,"rating_before":old_rating,"rating_after":int(actor["rating"]),"delta":delta,"rating_delta":delta,"own_power_before":own_power,"opponent_power_before":foe_power,"opponent_rating_before":opponent_rating,"competitive_loot":not loot.is_empty()})
	if passive:history[-1]["passive_defense"]=true
	while history.size() > HISTORY_LIMIT:
		history.pop_front()
	if passive:
		# Rating milestones reached by unsolicited passive defense are never
		# converted into assets here or on a later active match.
		actor["best_league"]=maxi(int(actor.get("best_league",0)),_league_index(int(actor["rating"])))
		_mark_passive_rank(game,actor,won)
		return {"gold":0,"xp":0,"items":[],"crystals":0,"passive_defense":true}
	# Reward both active participants by identical rules, allowing PvP-oriented F2P to progress.
	var lv = int(actor.get("level", 1))
	var gold = (24 + lv * 5) if won else (5 + lv)
	var xp = (18 + lv * 3) if won else (4 + lv)
	if not loot.is_empty():gold+=lv*2;xp+=lv
	var reward: Dictionary = {"gold":0,"xp":0,"items":[]} if forfeited else Economy.grant_rewards(actor,gold,xp,loot,reward_rng if reward_rng!=null else game.rng)
	_metric(actor, "gold_earned", int(reward.get("gold", 0)))
	_metric(actor, "xp_earned", int(reward.get("xp", 0)))
	if won and not forfeited and activity_reward:
		var receipt="arena:%s:%d"%[actor["id"],int(actor.get("wins",0))]
		var earned:Dictionary=Economy.grant_activity_crystals(actor,game.calendar_minutes(),"arena",receipt)
		if bool(earned.get("ok",false)):
			var bonus=int(earned.get("crystals",0))
			reward["crystals"]=int(reward.get("crystals",0))+bonus
			reward["activity_crystals"]=bonus
	game.notify_reward(actor,reward)
	if not reward.get("items",[]).is_empty():
		_record_loot(game,actor,reward["items"],false)
		if not _timed(game) and str(actor["id"])!="player":_maybe_equip(game,actor)
	var new_league = _league_index(int(actor["rating"]))
	var best_league = int(actor.get("best_league", 0))
	if new_league > best_league and not forfeited:
		actor["best_league"] = new_league
		if not _timed(game):_auto_cosmetics(actor)
		var extra_gold = Economy._credit(actor, "gold", 100 * new_league)
		var extra_crystals = Economy._credit(actor, "crystals", 25 * new_league)
		Economy._credit(actor,"gold_earned",extra_gold)
		_metric(actor,"gold_earned",extra_gold)
		reward["gold"] = int(reward.get("gold",0)) + extra_gold
		reward["crystals"] = int(reward.get("crystals",0)) + extra_crystals
		reward["league_bonus_gold"] = extra_gold
		reward["league_bonus_crystals"] = extra_crystals
		var message = "%s перешёл в лигу «%s»! Награда: %d золота, %d кристаллов." % [actor["nick"], LEAGUES[new_league], extra_gold, extra_crystals]
		game.add_event("Арена", message,{"important":true,"actor_id":actor["id"],"context":"league"})
		_remember(game, actor, "Арена", message)
	# Award milestones only once, and only on a real position after five wins/matches.
	if won and int(actor.get("active_arena_wins",actor.get("wins",0))) >= 5 and int(actor["rating"]) >= 1100:
		var rank = 1
		for other in _all_actors(game):
			if _rating_before(other,actor):
				rank += 1
		if not actor.has("rank_rewards"):
			actor["rank_rewards"] = []
		for target in [50, 10, 1]:
			if rank <= target and not actor["rank_rewards"].has(target) and not actor.get("passive_rank_milestones",[]).has(target):
				actor["rank_rewards"].append(target)
				var bonus = Economy._credit(actor,"crystals",25 if target == 50 else (100 if target == 10 else 250))
				reward["crystals"] = int(reward.get("crystals",0)) + bonus
				reward["rank_bonus_crystals"] = int(reward.get("rank_bonus_crystals",0)) + bonus
				_remember(game, actor, "Арена", "Вошёл в топ-%d: награда %d кристаллов." % [target, bonus])
	return reward


static func _mark_passive_rank(game,actor:Dictionary,won:bool)->void:
	if not won or int(actor.get("wins",0))<5 or int(actor.get("rating",0))<1100:return
	var rank:int=1
	for other in _all_actors(game):
		if _rating_before(other,actor):rank+=1
	for target in [50,10,1]:
		if rank<=target and not actor.get("rank_rewards",[]).has(target):
			if not actor.has("passive_rank_milestones"):actor["passive_rank_milestones"]=[]
			if not actor["passive_rank_milestones"].has(target):actor["passive_rank_milestones"].append(target)


# Called by Game after the actual canonical solo reward/progress has been
# applied. The prior snapshot is strictly actual pre-settlement state.
static func on_solo_completed(game,a:Dictionary,kind:String,ctx:Dictionary,result:Dictionary,prior:Dictionary={})->void:
	if a.is_empty() or str(a.get("id",""))=="player" or not result.get("ok",false):return
	a["last_combat"]=float(game.time_min)
	if kind=="arena":
		a["last_attack"]=float(game.time_min)
		return # World.apply_arena_result already settled all arena evidence.
	if not kind in ["dungeon","tower","boss"]:return
	a["last_pve"]=float(game.time_min)
	_metric(a,"pve_attempts")
	var won:bool=int(result.get("winner",1))==0
	if won:
		var reward:Dictionary=result.get("reward",{})
		_record_loot(game,a,reward.get("items",[]),false)
		if kind=="dungeon":
			_metric(a,"dungeon_wins")
			var difficulty:String=str(ctx.get("difficulty","normal"))
			if difficulty!="normal":_metric(a,difficulty+"_wins")
			_metric(a,"gold_earned",int(reward.get("gold",0)))
			_metric(a,"xp_earned",int(reward.get("xp",0)))
			var previous:int=int(prior.get("level",a.get("level",1)))
			if int(a.get("level",1))>previous:_remember(game,a,"Мир","Достиг %d уровня."%int(a["level"]))
			var key:String=str(ctx.get("progress_key",""))
			var prior_progress:Variant=prior.get("progress",{})
			var cleared:int=int(prior_progress.get(key,0)) if prior_progress is Dictionary else int(prior_progress)
			if not key.is_empty() and int(a.get("progress",{}).get(key,0))>cleared:
				var title:String=str(ctx.get("dungeon_name",ctx.get("title","Подземелье")))
				_remember(game,a,"Подземелья","Пройден этап %d: %s."%[int(ctx.get("stage",1)),title])
				_say(game,a,"Прошёл %s, этап %d!"%[title,int(ctx.get("stage",1))],0.18)
			if difficulty=="heroic" and _dungeons_complete(a,"heroic") and not bool(prior.get("heroic_completion_announced",false)):
				_metric(a,"heroic_full_clear")
		else:_metric(a,"tower_wins" if kind=="tower" else "boss_wins")
	elif kind=="dungeon":
		_metric(a,"dungeon_losses")
		a["last_loss"]=float(game.time_min)
		a["last_failed_stage"]="%s:%d:%d"%[str(ctx.get("difficulty","normal")),int(ctx.get("dungeon_id",0)),int(ctx.get("stage",1))]
		a["last_dungeon_fail"]=float(game.time_min)
		_say(game,a,"Не прошёл этап %d в «%s», нужно усилиться."%[int(ctx.get("stage",1)),str(ctx.get("dungeon_name","Подземелье"))],0.16)

# Called once after a successful actual EconomyTiming settlement. No direct
# follow-up spending, equipping or reward in this callback.
static func on_economy_completed(game,a:Dictionary,kind:String,args:Dictionary,result:Dictionary,prior:Dictionary={})->void:
	if a.is_empty() or str(a.get("id",""))=="player" or not result.get("ok",false):return
	match kind:
		"daily":a["last_world_daily"]=int(a.get("last_daily",Economy.day_index(float(game.calendar_minutes()))))
		"pack_open":_record_pack(game,a,result)
		"buy_crystals":_record_recharge(game,a,int(prior.get("vip",a.get("vip",0))),int(prior.get("donated",a.get("donated",0))))
		"upgrade":a["activity"]="Улучшил экипировку до +%d"%int(result.get("rank_after",0)) if result.get("upgraded",false) else "Неудачная заточка: потрачено золото"
		"collection_claim":
			_metric(a,"collections_completed")
			var title:String=str(args.get("collection_id",""))
			for row in Economy.collection_catalog(a):
				if str(row["id"])==title:title=str(row["name"]);break
			_remember(game,a,"Коллекция","Завершена коллекция «%s»; получено звание."%title)
			game.add_event("Коллекция","%s завершил коллекцию «%s» и получил звание!"%[a["nick"],title],{"important":true,"actor_id":a["id"],"context":"collection"})
		"auction_claim":
			if int(result.get("gold",0))>0:WorldChat.say(game,a,"Получил %d золота от аукционной сделки."%int(result["gold"]),0.65,"Торговля",{"kind":"trade"})
	_refresh_goals(a)


static func on_team_attendance_completed(game,a:Dictionary,result:Dictionary)->void:
	if a.is_empty() or str(a.get("id",""))=="player" or not result.get("ok",false):return
	var row:Dictionary=result.get("window",{})
	if not row.is_empty() and bool(row.get("reserved",false)):
		install_attendance_override(game,a,str(row.get("window_key","")),maxf(float(game.time_min),float(row.get("time_min",game.time_min))),5.0)
