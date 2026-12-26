extends RefCounted
## Persistent guilds. Membership is owned by actual actor IDs, the bank holds actual
## Economy items, and raid/war results are real gauntlets through Combat.
const Combat = preload("res://scripts/combat.gd")
const Economy = preload("res://scripts/economy.gd")
const Seasons = preload("res://scripts/world_seasons.gd")
const Relations = preload("res://scripts/world_relations.gd")
const CREATE_COST: int = 200
const FOUNDING_TREASURY: int = 150
const MAX_GUILD_LEVEL: int = 20
const MAX_GUILDS: int = 40
const RANKS = ["leader","officer","veteran","member","recruit"]
const RANK_NAMES = {"leader":"Глава","officer":"Офицер","veteran":"Ветеран","member":"Участник","recruit":"Новичок","":"Без гильдии"}
const NAMES = [
	"Клятва рассвета","Стражи полуночи","Алый дозор","Северный легион","Пламя Единства","Лунная тропа","Последний рубеж",
	"Каменный круг","Братья клинка","Серебряный феникс","Рыцари сумрака","Око бури","Дети заката","Волчья стая",
	"Орден Факела","Сыны гор","Пепельные вороны","Тихая гавань","Золотой грифон","Ледяное пламя","Хроники вечности",
	"Стальная воля","Гильдия странников","Искра надежды","Кровь дракона","Старая гвардия","Песнь ветра","Щит мира",
	"Дорога звёзд","Дом обсидиана","Свет в тумане","Дозор Разлома","Союз охотников","Легенда леса","Буря над морем",
]
const RAIDS = [
	{"id":0,"name":"Цитадель Вепря","description":"Отряд сражается одновременно: здоровье и навыки каждого героя влияют на общий бой.","min_level":2,"min_guild_level":1,"min_members":3,"max_members":5,"energy":20,"cooldown":40.0,
	"boss_name":"Крушитель Бастионов","boss_class":"warrior","boss_level":3,"boss_hp_scale":6.4,"boss_attack_scale":1.55,"boss_traits":["tenacity"],"art_variant":"goblin_boss","gold":85,"xp":75,"treasury":125,"guild_xp":110,"loot_tier":3,"loot_count":2,"set_chance":0.04,"set_family":"raid","loot_weights":[5,40,50,4.8,0.195,0.005]},
	{"id":1,"name":"Печать Склепа","description":"Хранитель мёртвых истощает отряд магией и восстанавливает барьер.","min_level":8,"min_guild_level":2,"min_members":3,"max_members":5,"energy":20,"cooldown":65.0,
	"boss_name":"Страж Вечной Ночи","boss_class":"mage","boss_level":10,"boss_hp_scale":7.1,"boss_attack_scale":1.42,"boss_traits":["tenacity","phase"],"art_variant":"lich","gold":180,"xp":170,"treasury":270,"guild_xp":240,"loot_tier":10,"loot_count":2,"set_chance":0.08,"set_family":"raid","loot_weights":[0,26,60,13,0.98,0.02]},
	{"id":2,"name":"Кузница Пепла","description":"Гигантский страж обороняет сокровища крепости. Сильные бойцы нужны на каждом этапе.","min_level":16,"min_guild_level":4,"min_members":4,"max_members":5,"energy":20,"cooldown":100.0,
	"boss_name":"Кованный Титан","boss_class":"warrior","boss_level":20,"boss_hp_scale":9.0,"boss_attack_scale":1.65,"boss_traits":["tenacity","fury","thorns"],"art_variant":"fire_boss","gold":380,"xp":340,"treasury":550,"guild_xp":475,"loot_tier":20,"loot_count":3,"set_chance":0.12,"set_family":"raid","loot_weights":[0,10,58,27,4.9,0.1]},
	{"id":3,"name":"Трон Азартеса","description":"Высший рейд к древнему дракону. Требует развитой гильдии и сильных бойцов.","min_level":23,"min_guild_level":6,"min_members":4,"max_members":5,"energy":20,"cooldown":140.0,
	"boss_name":"Азартес, Владыка Трона","boss_class":"mage","boss_level":28,"boss_hp_scale":9.8,"boss_attack_scale":1.68,"boss_traits":["tenacity","phase","fury","precision"],"art_variant":"dragon_boss","gold":700,"xp":580,"treasury":1000,"guild_xp":750,"loot_tier":28,"loot_count":3,"set_chance":0.15,"set_family":"raid","loot_weights":[0,5,45,39,10.5,0.5]},
]

static func _bad(error: String) -> Dictionary:
	return {"ok":false,"error":error}

static func _ok(data: Dictionary = {}) -> Dictionary:
	data["ok"] = true
	data["error"] = ""
	return data

static func rank_name(rank: String) -> String:
	return str(RANK_NAMES.get(rank,"Без гильдии"))

static func xp_needed(level: int) -> int:
	var n: int = maxi(0,level-1)
	return 160 + n*100 + roundi(24.0*pow(float(n),1.25))

static func capacity(guild: Dictionary) -> int:
	return mini(60,8+maxi(0,int(guild.get("level",1))-1)*3)

static func _recruit_limit(guild: Dictionary) -> int:
	return mini(capacity(guild),maxi(3,int(guild.get("recruit_target",capacity(guild)))))

static func _room(guild: Dictionary) -> bool:
	return guild["members"].size()<_recruit_limit(guild)

static func _strategy(founder: Dictionary, rng: RandomNumberGenerator) -> String:
	var p: Dictionary=founder.get("profile",{})
	if founder.get("id","")=="player":return "balanced"
	var elite: float=float(p.get("builds",0.5))*0.55+float(p.get("aggression",0.5))*0.25+float(p.get("risk",0.5))*0.20+rng.randf_range(-0.15,0.15)
	var mass: float=float(p.get("sociability",0.5))*0.75+float(p.get("activity",0.5))*0.25+rng.randf_range(-0.15,0.15)
	if elite>0.67 and elite>mass:return "elite"
	if mass>0.66:return "mass"
	return "balanced"

static func _desired_size(strategy: String, cap: int) -> int:
	match strategy:
		"elite":return clampi(roundi(float(cap)*0.55),4,cap)
		"mass":return cap
		_:return clampi(roundi(float(cap)*0.80),5,cap)

static func set_recruit_policy(game,actor: Dictionary,target: int,strategy: String,open_guild: Variant=null,min_level: int=-1)->Dictionary:
	var guild: Dictionary=guild_of(game,actor)
	if not _is_leader(guild,actor):
		return _bad("Политику набора задаёт глава.")
	if not strategy in ["elite","balanced","mass"] or target<3 or target>capacity(guild):
		return _bad("Целевой состав должен быть от 3 до %d." % capacity(guild))
	guild["recruit_target"]=target
	guild["strategy"]=strategy
	if open_guild!=null:guild["open"]=bool(open_guild)
	if min_level>=1:guild["min_level"]=clampi(min_level,1,100)
	_log(game,guild,"Набор","Глава установил цель состава: %d из %d." % [target,capacity(guild)])
	return _ok({"message":"Политика набора обновлена."})

static func raid_catalog() -> Array:
	var result: Array=RAIDS.duplicate(true)
	for cfg in result:
		cfg["trait_description"]=Combat.trait_description(cfg.get("boss_traits",[]))
		cfg["boss_power"]=Combat.power(Combat.raid_boss(cfg))
	return result

static func get_guild(game, id: String) -> Dictionary:
	if id.is_empty():
		return {}
	for g in game.guilds:
		if str(g.get("id","")) == id:
			return g
	return {}

static func _actor(game, id: String) -> Dictionary:
	if id.is_empty():
		return {}
	return game.get_actor(id)

static func guild_of(game, actor: Dictionary) -> Dictionary:
	var guild: Dictionary = get_guild(game,str(actor.get("guild_id","")))
	if not guild.is_empty() and str(actor.get("id","")) in guild.get("members",[]):
		return guild
	return {}

static func members(game, id: String) -> Array:
	var result: Array = []
	var guild: Dictionary = get_guild(game,id)
	if guild.is_empty():
		return result
	for actor_id in guild.get("members",[]):
		var actor: Dictionary = _actor(game,str(actor_id))
		if not actor.is_empty() and str(actor.get("guild_id","")) == id:
			result.append(actor)
	return result

static func _nick(actor: Dictionary) -> String:
	return str(actor.get("nick",actor.get("name","Герой")))

static func _rank(actor: Dictionary) -> String:
	return str(actor.get("guild_rank",""))

static func _is_leader(guild: Dictionary, actor: Dictionary) -> bool:
	return not guild.is_empty() and str(guild.get("leader_id",""))==str(actor.get("id","")) and _rank(actor)=="leader"

static func _can_manage(guild: Dictionary, actor: Dictionary) -> bool:
	return _is_leader(guild,actor) or (not guild.is_empty() and _rank(actor)=="officer")

static func _log(game, guild: Dictionary, category: String, message: String, public_event: bool = false) -> void:
	guild["log"].append({"time":float(game.time_min),"category":category,"text":message})
	while guild["log"].size()>60:
		guild["log"].pop_front()
	if public_event:
		game.add_event("Гильдии",message)

static func _guild_xp(game, guild: Dictionary, amount: int) -> void:
	if amount<=0:
		return
	guild["xp"] = mini(Economy.MAX_BALANCE,int(guild.get("xp",0))+amount)
	while int(guild["level"])<MAX_GUILD_LEVEL and int(guild["xp"])>=xp_needed(int(guild["level"])):
		guild["xp"] -= xp_needed(int(guild["level"]))
		guild["level"] += 1
		if str(guild.get("leader_id",""))!="player":
			guild["recruit_target"] = _desired_size(str(guild.get("strategy","balanced")),capacity(guild))
		_log(game,guild,"Уровень","Гильдия «%s» достигла %d уровня!" % [guild["name"],guild["level"]],true)
	if int(guild["level"])>=MAX_GUILD_LEVEL:
		guild["xp"] = mini(int(guild["xp"]),xp_needed(MAX_GUILD_LEVEL))

static func _credit_treasury(guild: Dictionary, amount: int) -> int:
	var before: int = int(guild.get("treasury",0))
	guild["treasury"] = mini(Economy.MAX_BALANCE,before+maxi(0,amount))
	return int(guild["treasury"])-before

static func _contrib(actor: Dictionary, amount: int) -> void:
	actor["guild_contrib"] = mini(Economy.MAX_BALANCE,int(actor.get("guild_contrib",0))+maxi(0,amount))

static func _membership(actor: Dictionary, guild_id: String, rank: String, now: float) -> void:
	actor["guild_id"] = guild_id
	actor["guild_rank"] = rank
	actor["guild_contrib"] = 0
	actor["guild_gold_contrib"] = 0
	actor["guild_joined_at"] = now

static func _new_guild(game, founder: Dictionary, name: String, open_guild: bool) -> Dictionary:
	var id: String = "guild_%08x%08x" % [game.rng.randi(),game.rng.randi()]
	founder["gold"] -= CREATE_COST
	_membership(founder,id,"leader",float(game.time_min))
	_contrib(founder,FOUNDING_TREASURY)
	founder["guild_gold_contrib"]=FOUNDING_TREASURY
	var policy: String=_strategy(founder,game.rng)
	return {
		"id":id,"name":name,"leader_id":str(founder["id"]),"members":[str(founder["id"])],
		"level":1,"xp":0,"treasury":FOUNDING_TREASURY,"rating":1000,"wins":0,"losses":0,
		"mass_rating":1000,"mass_wins":0,"mass_losses":0,"mass_war_count":0,"next_mass_war_at":float(game.time_min)+120.0,"last_mass_war":{},
		"open":open_guild and (policy!="elite" or founder["id"]=="player"),"min_level":1,
		"strategy":policy,"recruit_target":_desired_size(policy,8),"applications":[],"invitations":[],"bank":[],"item_seq":0,"reward_receipts":{},"log":[],
		"created_min":float(game.time_min),"policy_update_at":float(game.time_min)+90.0,"investment_total":0,"next_raid_at":float(game.time_min)+10.0,
		"next_war_at":float(game.time_min)+25.0,"last_raid":{},"last_war":{},
		"raid_count":0,"raid_wins":0,"war_count":0,"pending_raid":"","pending_war":"","next_action":float(game.time_min)+game.rng.randf_range(3.0,12.0),
	}

static func _unique_name(game, extra: Array = []) -> String:
	var occupied: Dictionary = {}
	for g in game.guilds:
		occupied[str(g["name"]).to_lower()]=true
	for g in extra:
		occupied[str(g["name"]).to_lower()]=true
	var pool: Array=[]
	for candidate in NAMES:
		if not occupied.has(str(candidate).to_lower()):
			pool.append(candidate)
	if not pool.is_empty():
		return str(pool[game.rng.randi_range(0,pool.size()-1)])
	var fallback: String="Союз %04d" % game.rng.randi_range(1000,9999)
	while occupied.has(fallback.to_lower()):
		fallback="Союз %04d" % game.rng.randi_range(1000,9999)
	return fallback

static func make_guilds(game) -> Array[Dictionary]:
	var founders: Array = []
	var result: Array[Dictionary] = []
	# Social, competitive NPCs can found a group using their real starting gold.
	# No preassigned membership, no particular nickname, and zero pre-earned loot/Elo.
	for a in game.npcs:
		if not str(a.get("guild_id","")).is_empty() or int(a.get("gold",0))<CREATE_COST:
			continue
		var p: Dictionary = a.get("profile",{})
		var score: float = float(p.get("sociability",0.5))*0.6 + float(p.get("activity",0.5))*0.25 + float(p.get("builds",0.5))*0.15
		score += game.rng.randf_range(0.0,0.65)
		founders.append({"actor":a,"score":score})
	founders.sort_custom(func(x,y):return float(x["score"])>float(y["score"]))
	var count: int = mini(founders.size(),clampi(roundi(float(game.npcs.size())/42.0),5,24))
	for i in range(count):
		var founder: Dictionary = founders[i]["actor"]
		var guild: Dictionary = _new_guild(game,founder,_unique_name(game,result),game.rng.randf()<0.72)
		_log(game,guild,"Основание","%s основал гильдию «%s» и внёс %d золота в казну." % [_nick(founder),guild["name"],FOUNDING_TREASURY])
		result.append(guild)
	return result

static func create(game, actor: Dictionary, name: String, open_guild: bool = true) -> Dictionary:
	if actor.is_empty():
		return _bad("Герой не найден.")
	if not guild_of(game,actor).is_empty():
		return _bad("Сначала выйдите из своей гильдии.")
	if game.guilds.size()>=MAX_GUILDS:
		return _bad("На сервере достигнут предел гильдий.")
	var clean: String=name.strip_edges().left(32)
	if clean.length()<3:
		return _bad("Введите название от 3 символов.")
	for g in game.guilds:
		if str(g["name"]).to_lower()==clean.to_lower():
			return _bad("Это название уже занято.")
	if int(actor.get("gold",0))<CREATE_COST:
		return _bad("Для основания нужно %d золота." % CREATE_COST)
	var guild: Dictionary = _new_guild(game,actor,clean,open_guild)
	game.guilds.append(guild)
	_remove_requests(game,str(actor["id"]))
	_log(game,guild,"Основание","%s основал гильдию «%s»." % [_nick(actor),guild["name"]],true)
	return _ok({"guild":guild,"message":"Гильдия основана."})

static func _remove_requests(game, actor_id: String) -> void:
	for g in game.guilds:
		for key in ["applications","invitations"]:
			var records: Array=g.get(key,[])
			for i in range(records.size()-1,-1,-1):
				if str(records[i].get("actor_id",""))==actor_id:
					records.remove_at(i)

static func _find_request(records: Array, actor_id: String) -> int:
	for i in range(records.size()):
		if str(records[i].get("actor_id",""))==actor_id:
			return i
	return -1

static func _join(game, actor: Dictionary, guild: Dictionary) -> Dictionary:
	if not guild_of(game,actor).is_empty():
		return _bad("Герой уже состоит в гильдии.")
	if not _room(guild):
		return _bad("В гильдии нет свободных мест.")
	if int(actor.get("level",1))<int(guild.get("min_level",1)):
		return _bad("Недостаточно уровня для вступления.")
	guild["members"].append(str(actor["id"]))
	_membership(actor,str(guild["id"]),"recruit",float(game.time_min))
	_remove_requests(game,str(actor["id"]))
	_log(game,guild,"Набор","%s вступил в «%s»." % [_nick(actor),guild["name"]])
	return _ok({"guild":guild,"joined":true,"message":"Вы вступили в гильдию."})

static func apply(game, actor: Dictionary, guild_id: String) -> Dictionary:
	var guild: Dictionary=get_guild(game,guild_id)
	if actor.is_empty() or guild.is_empty():
		return _bad("Гильдия не найдена.")
	if not guild_of(game,actor).is_empty():
		return _bad("Сначала выйдите из своей гильдии.")
	if int(actor.get("level",1))<int(guild.get("min_level",1)) or not _room(guild):
		return _bad("Условия вступления не выполнены.")
	if bool(guild.get("open",true)):
		return _join(game,actor,guild)
	if _find_request(guild["applications"],str(actor["id"]))>=0:
		return _bad("Заявка уже ожидает рассмотрения.")
	guild["applications"].append({"actor_id":str(actor["id"]),"time":float(game.time_min)})
	_log(game,guild,"Набор","%s подал заявку в «%s»." % [_nick(actor),guild["name"]])
	return _ok({"joined":false,"pending":true,"message":"Заявка отправлена."})

static func invite(game, actor: Dictionary, target_id: String) -> Dictionary:
	var guild: Dictionary=guild_of(game,actor)
	var target: Dictionary=_actor(game,target_id)
	if not _can_manage(guild,actor):
		return _bad("Приглашать могут глава и офицеры.")
	if target.is_empty() or not guild_of(game,target).is_empty() or target_id==str(actor["id"]):
		return _bad("Этот герой недоступен для набора.")
	if not _room(guild) or int(target.get("level",1))<int(guild.get("min_level",1)):
		return _bad("Условия набора не выполнены.")
	if _find_request(guild["invitations"],target_id)>=0:
		return _bad("Приглашение уже отправлено.")
	guild["invitations"].append({"actor_id":target_id,"by":str(actor["id"]),"time":float(game.time_min)})
	_log(game,guild,"Набор","%s пригласил %s." % [_nick(actor),_nick(target)])
	if target_id=="player":
		game.add_event("Гильдии","%s приглашает вас в гильдию «%s»." % [_nick(actor),guild["name"]])
	return _ok({"pending":true,"message":"Герой получил приглашение и примет решение сам."})

static func accept_invite(game, actor: Dictionary, guild_id: String) -> Dictionary:
	var guild: Dictionary=get_guild(game,guild_id)
	if guild.is_empty() or _find_request(guild["invitations"],str(actor.get("id","")))<0:
		return _bad("Активное приглашение не найдено.")
	return _join(game,actor,guild)

static func decide_application(game, actor: Dictionary, applicant_id: String, accept: bool) -> Dictionary:
	var guild: Dictionary=guild_of(game,actor)
	if not _can_manage(guild,actor):
		return _bad("Рассматривать заявки могут глава и офицеры.")
	var i: int=_find_request(guild["applications"],applicant_id)
	if i<0:
		return _bad("Заявка уже не существует.")
	var applicant: Dictionary=_actor(game,applicant_id)
	if accept and not applicant.is_empty() and guild_of(game,applicant).is_empty():
		return _join(game,applicant,guild)
	guild["applications"].remove_at(i)
	_log(game,guild,"Набор","%s отклонил заявку %s." % [_nick(actor),_nick(applicant)])
	return _ok({"accepted":false,"message":"Заявка отклонена."})

static func set_rank(game, actor: Dictionary, target_id: String, rank: String) -> Dictionary:
	var guild: Dictionary=guild_of(game,actor)
	if not _is_leader(guild,actor):
		return _bad("Назначения доступны только главе.")
	var target: Dictionary=_actor(game,target_id)
	if target.is_empty() or str(target.get("guild_id",""))!=str(guild["id"]) or not rank in RANKS or target_id==str(actor["id"]):
		return _bad("Неверное назначение.")
	if rank=="leader":
		actor["guild_rank"]="officer"
		guild["leader_id"]=target_id
	target["guild_rank"]=rank
	_log(game,guild,"Ранги","%s получает ранг «%s»." % [_nick(target),rank_name(rank)])
	return _ok({"message":"Ранг изменён."})

static func leave(game, actor: Dictionary) -> Dictionary:
	var guild: Dictionary=guild_of(game,actor)
	if guild.is_empty():
		return _bad("Вы не состоите в гильдии.")
	if not str(guild.get("pending_war","")).is_empty() or not str(guild.get("pending_raid","")).is_empty():
		return _bad("Закончите текущий групповой бой перед выходом.")
	var id: String=str(actor["id"])
	if _is_leader(guild,actor):
		if guild["members"].size()==1:
			if not guild["bank"].is_empty():
				return _bad("Распределите трофеи из банка перед расформированием.")
			if int(actor.get("gold",0))>Economy.MAX_BALANCE-int(guild["treasury"]):
				return _bad("Недостаточно места в кошельке для казны.")
			actor["gold"]+=int(guild["treasury"])
			guild["treasury"]=0
			game.guilds.erase(guild)
			_membership(actor,"","",0.0)
			return _ok({"disbanded":true,"message":"Гильдия распущена; казна возвращена основателю."})
		var candidates: Array=members(game,str(guild["id"]))
		candidates.erase(actor)
		candidates.sort_custom(func(a,b):
			var ra: int=RANKS.find(_rank(a))
			var rb: int=RANKS.find(_rank(b))
			if ra!=rb:return ra<rb
			return int(a.get("guild_contrib",0))>int(b.get("guild_contrib",0)))
		if candidates.is_empty():
			return _bad("Не найден преемник главы.")
		var successor: Dictionary=candidates[0]
		guild["leader_id"]=str(successor["id"])
		successor["guild_rank"]="leader"
		_log(game,guild,"Ранги","%s становится главой после ухода %s." % [_nick(successor),_nick(actor)])
	guild["members"].erase(id)
	_membership(actor,"","",0.0)
	_log(game,guild,"Состав","%s покинул «%s»." % [_nick(actor),guild["name"]])
	return _ok({"message":"Вы вышли из гильдии."})

static func kick(game,actor: Dictionary,target_id: String)->Dictionary:
	var guild: Dictionary=guild_of(game,actor)
	var target: Dictionary=_actor(game,target_id)
	if not _can_manage(guild,actor):
		return _bad("Исключать участников могут глава и офицеры.")
	if target.is_empty() or guild_of(game,target)!=guild or target_id==str(actor["id"]) or target_id==str(guild["leader_id"]):
		return _bad("Нельзя исключить этого героя.")
	if not _is_leader(guild,actor) and not _rank(target) in ["recruit","member"]:
		return _bad("Офицер может исключить только новичка или участника.")
	if not str(guild.get("pending_war","")).is_empty() or not str(guild.get("pending_raid","")).is_empty():
		return _bad("Групповой бой ещё не завершён.")
	guild["members"].erase(target_id)
	_membership(target,"","",0.0)
	_log(game,guild,"Состав","%s исключил %s из «%s»." % [_nick(actor),_nick(target),guild["name"]])
	return _ok({"message":"Участник исключён."})

static func contribute(game, actor: Dictionary, gold: int) -> Dictionary:
	var guild: Dictionary=guild_of(game,actor)
	if guild.is_empty() or gold<=0 or int(actor.get("gold",0))<gold:
		return _bad("Нет такой суммы или гильдии.")
	if int(guild["treasury"])>Economy.MAX_BALANCE-gold:
		return _bad("Казна переполнена.")
	actor["gold"]-=gold
	guild["treasury"]+=gold
	# A treasury deposit is reversible, so it never mints guild XP.
	_contrib(actor,gold)
	actor["guild_gold_contrib"] = mini(Economy.MAX_BALANCE,int(actor.get("guild_gold_contrib",0))+gold)
	_log(game,guild,"Казна","%s внёс %d золота." % [_nick(actor),gold])
	return _ok({"gold":gold,"message":"Вклад принят."})

static func invest(game,actor: Dictionary,amount: int)->Dictionary:
	var guild: Dictionary=guild_of(game,actor)
	if not _is_leader(guild,actor):
		return _bad("Развитие гильдии оплачивает глава.")
	if amount<100 or amount>5000 or int(guild["treasury"])<amount:
		return _bad("Вложение от 100 до 5000 золота из наличной казны.")
	if int(guild["level"])>=MAX_GUILD_LEVEL:
		return _bad("Достигнут максимальный уровень гильдии.")
	# Unlike a deposit, development consumes gold permanently. It cannot be
	# withdrawn or cycled to create XP twice.
	guild["treasury"]-=amount
	guild["investment_total"]=mini(Economy.MAX_BALANCE,int(guild.get("investment_total",0))+amount)
	var earned: int=maxi(1,floori(float(amount)/8.0))
	_guild_xp(game,guild,earned)
	_log(game,guild,"Развитие","%s вложил %d золота из казны в развитие: +%d опыта гильдии." % [_nick(actor),amount,earned])
	return _ok({"spent":amount,"guild_xp":earned,"message":"Гильдия получила опыт за реальное вложение."})

static func grant_treasury(game, actor: Dictionary, target_id: String, gold: int) -> Dictionary:
	var guild: Dictionary=guild_of(game,actor)
	var target: Dictionary=_actor(game,target_id)
	if not _is_leader(guild,actor):
		return _bad("Казной распоряжается глава.")
	if target.is_empty() or guild_of(game,target)!=guild or gold<=0 or int(guild["treasury"])<gold or int(target.get("gold",0))>Economy.MAX_BALANCE-gold:
		return _bad("Некорректная выдача золота.")
	guild["treasury"]-=gold
	target["gold"]+=gold
	var reversed: int=mini(gold,int(target.get("guild_gold_contrib",0)))
	target["guild_gold_contrib"]=int(target.get("guild_gold_contrib",0))-reversed
	target["guild_contrib"]=maxi(0,int(target.get("guild_contrib",0))-reversed)
	_log(game,guild,"Казна","%s выдал %s %d золота из казны." % [_nick(actor),_nick(target),gold])
	return _ok({"gold":gold,"message":"Золото выдано."})

static func _bank_owner(guild: Dictionary) -> Dictionary:
	return {"id":guild["id"],"inventory":guild["bank"],"item_seq":int(guild.get("item_seq",0)),"reward_receipts":guild.get("reward_receipts",{})}

static func allocate_loot(game, actor: Dictionary, item_id: String, target_id: String) -> Dictionary:
	var guild: Dictionary=guild_of(game,actor)
	var target: Dictionary=_actor(game,target_id)
	if not _is_leader(guild,actor):
		return _bad("Трофеи распределяет глава.")
	if target.is_empty() or guild_of(game,target)!=guild:
		return _bad("Получатель не состоит в гильдии.")
	var owner: Dictionary=_bank_owner(guild)
	var moved: Dictionary=Economy.transfer_owned_item(owner,target,item_id)
	if not bool(moved.get("ok",false)):
		return moved
	guild["bank"]=owner["inventory"]
	var item: Dictionary=moved["item"]
	_log(game,guild,"Трофеи","%s передал %s предмет «%s»." % [_nick(actor),_nick(target),item.get("name","Предмет")],int(item.get("rarity",0))>=4)
	game.notify_reward(target,{"items":[item]})
	if target_id!="player":
		if target.has("metrics"):
			var metrics: Dictionary=target["metrics"]
			metrics["items_won"]=int(metrics.get("items_won",0))+1
			if int(item["rarity"])>=2:metrics["rare_drops"]=int(metrics.get("rare_drops",0))+1
			if int(item["rarity"])==4:
				metrics["legendary_drops"]=int(metrics.get("legendary_drops",0))+1
				Seasons.metric(target,"legendary_drops")
			if int(item["rarity"])==5:
				metrics["mythic_drops"]=int(metrics.get("mythic_drops",0))+1
				Seasons.metric(target,"mythic_drops")
				if str(item["slot"])=="weapon":metrics["mythic_weapon_drops"]=int(metrics.get("mythic_weapon_drops",0))+1
		Economy.quick_equip(target)
	return _ok({"item":item,"items":[item],"message":"Трофей передан."})

static func _npc_manager(game, guild: Dictionary) -> Dictionary:
	var leader: Dictionary=_actor(game,str(guild["leader_id"]))
	if not leader.is_empty() and leader["id"]!="player" and bool(leader.get("online",false)):
		return leader
	for a in members(game,str(guild["id"])):
		if a["id"]!="player" and _rank(a)=="officer" and bool(a.get("online",false)):
			return a
	return {}

static func _available(game, actor: Dictionary, min_level: int, energy: int, allow_human: bool) -> bool:
	if actor.is_empty() or int(actor.get("level",1))<min_level or game.energy_of(actor)<energy:
		return false
	if not game.manual_pending.is_empty():
		var id:String=str(actor.get("id",""))
		var pending_ctx:Dictionary=game.manual_pending.get("context",{})
		if id in pending_ctx.get("left_ids",[]) or id in pending_ctx.get("right_ids",[]) or id==str(pending_ctx.get("npc_id","")):return false
	if str(actor.get("id",""))=="player":
		return allow_human and not game.offline_catchup_active and not game.player_resting and game.manual_pending.is_empty()
	return bool(actor.get("online",false))

static func _role_counts(roster:Array)->Dictionary:
	var counts:Dictionary={}
	for a in roster:
		var cls:String=str(a.get("class_id","warrior"))
		counts[cls]=int(counts.get(cls,0))+1
	return counts

static func _team(game, guild: Dictionary, initiator: Dictionary, preferred: Array, minimum: int, maximum: int, min_level: int, energy: int, allow_human: bool) -> Array:
	var result: Array=[]
	var ids: Dictionary={}
	if not initiator.is_empty():
		if not _available(game,initiator,min_level,energy,allow_human):
			return []
		result.append(initiator)
		ids[str(initiator["id"])]=true
	if not preferred.is_empty():
		for actor_id in preferred:
			var id: String=str(actor_id)
			if ids.has(id):
				continue
			var a: Dictionary=_actor(game,id)
			if a.is_empty() or guild_of(game,a)!=guild or not _available(game,a,min_level,energy,allow_human):
				return []
			ids[id]=true
			result.append(a)
		if result.size()<minimum or result.size()>maximum:
			return []
		return result
	var candidates: Array=[]
	for a in members(game,str(guild["id"])):
		if ids.has(str(a["id"])) or not _available(game,a,min_level,energy,allow_human):
			continue
		var score: float=float(Combat.power(a))*(1.0+0.03*float(4-maxi(0,RANKS.find(_rank(a)))))
		candidates.append({"actor":a,"score":score})
	# Prefer complementary real classes at comparable power. A heavy melee
	# fighter fills an offensive role distinct from the tank; no forced quotas.
	# Explicit manual rosters are untouched above. Stable ties retain roster order.
	var counts:Dictionary=_role_counts(result)
	while result.size()<maximum and not candidates.is_empty():
		var best:int=-1
		var best_score:float=-INF
		for i in candidates.size():
			var row:Dictionary=candidates[i]
			var cls:String=str(row["actor"].get("class_id","warrior"))
			var boost:float=0.10/(1.0+float(counts.get(cls,0)))
			var score:float=float(row["score"])*(1.0+boost)
			if score>best_score:
				best_score=score
				best=i
		var selected:Dictionary=candidates[best]["actor"]
		var selected_class:String=str(selected.get("class_id","warrior"))
		counts[selected_class]=int(counts.get(selected_class,0))+1
		result.append(selected)
		candidates.remove_at(best)
	return result if result.size()>=minimum else []

static func _ids(team: Array) -> Array:
	var result: Array=[]
	for a in team:
		result.append(str(a["id"]))
	return result

static func _reward_fighter(game, actor: Dictionary, gold: int, xp: int, activity_kind: String="",receipt_id: String="") -> Dictionary:
	var reward: Dictionary=Economy.grant_rewards(actor,gold,xp,{},game.rng)
	if not activity_kind.is_empty() and not receipt_id.is_empty():
		var activity:Dictionary=Economy.grant_activity_crystals(actor,game.calendar_minutes(),activity_kind,receipt_id)
		if bool(activity.get("ok",false)):
			reward["crystals"]=int(reward.get("crystals",0))+int(activity.get("crystals",0))
			reward["activity_crystals"]=int(activity.get("crystals",0))
	if actor.has("metrics"):
		var metrics: Dictionary=actor["metrics"]
		metrics["gold_earned"]=int(metrics.get("gold_earned",0))+int(reward.get("gold",0))
		metrics["xp_earned"]=int(metrics.get("xp_earned",0))+int(reward.get("xp",0))
	Seasons.metric(actor,"gold_earned",int(reward.get("gold",0)))
	Seasons.metric(actor,"xp_earned",int(reward.get("xp",0)))
	game.notify_reward(actor,reward)
	return reward

static func _summary_contributions(contributions: Dictionary) -> Dictionary:
	return contributions.duplicate(true)

static func _raid_reward_bank(game, guild: Dictionary, cfg: Dictionary, contribution: Dictionary) -> Array:
	var generated: Array=[]
	var owner: Dictionary=_bank_owner(guild)
	for i in range(int(cfg["loot_count"])):
		var item: Dictionary=Economy.generate_item(int(cfg["loot_tier"]),cfg["loot_weights"],game.rng,"Рейд · "+str(cfg["name"]),"","",str(cfg.get("set_family","raid")),float(cfg.get("set_chance",0.0)))
		item["guild_raid_id"]=int(cfg["id"])
		item["guild_source"]=str(guild["id"])
		item["guild_contributors"]=_summary_contributions(contribution)
		var receipt: String="%s:raid:%d:%d" % [guild["id"],guild["raid_count"],i]
		var assignment: Dictionary=Economy.assign_reward_item(owner,item,receipt)
		if bool(assignment.get("ok",false)):
			generated.append(item)
	guild["bank"]=owner["inventory"]
	guild["item_seq"]=owner["item_seq"]
	guild["reward_receipts"]=owner.get("reward_receipts",{})
	return generated

static func _prepare_raid(game, actor: Dictionary, raid_id: int, member_ids: Array) -> Dictionary:
	var guild: Dictionary=guild_of(game,actor)
	if not _can_manage(guild,actor):
		return _bad("Рейд назначают глава или офицер.")
	if not str(guild.get("pending_raid","")).is_empty() or not str(guild.get("pending_war","")).is_empty():
		return _bad("Гильдейский отряд уже участвует в незавершённом бою.")
	if raid_id<0 or raid_id>=RAIDS.size():
		return _bad("Неизвестный рейд.")
	var cfg: Dictionary=RAIDS[raid_id]
	if int(guild["level"])<int(cfg["min_guild_level"]):
		return _bad("Требуется %d уровень гильдии." % cfg["min_guild_level"])
	if float(game.time_min)<float(guild["next_raid_at"]):
		return _bad("Рейдовый отряд отдыхает ещё %d мин." % ceili(float(guild["next_raid_at"])-float(game.time_min)))
	var human: bool=str(actor["id"])=="player"
	var team: Array=_team(game,guild,actor,member_ids,int(cfg["min_members"]),int(cfg["max_members"]),int(cfg["min_level"]),int(cfg["energy"]),human)
	if team.is_empty():
		return _bad("Нужны %d–%d онлайн-бойцов от %d уровня с энергией %d." % [cfg["min_members"],cfg["max_members"],cfg["min_level"],cfg["energy"]])
	# Group members all enter the actual arena simultaneously, so each reserves
	# energy now, even if an opponent defeats one before their first action.
	for a in team:
		if game.energy_of(a)<int(cfg["energy"]):return _bad("Участнику не хватает энергии.")
	for a in team:
		game._consume_energy(a,"guild_raid")
	var nonce: String="%s:raid:%d:%08x" % [guild["id"],int(guild["raid_count"])+1,game.rng.randi()]
	guild["pending_raid"]=nonce
	guild["next_raid_at"]=float(game.time_min)+float(cfg["cooldown"])
	var boss: Dictionary=Combat.raid_boss(cfg)
	var context: Dictionary={"kind":"guild_raid","nonce":nonce,"guild_id":guild["id"],"actor_id":actor["id"],"raid_id":raid_id,"title":"Рейд · "+str(cfg["name"]),"participants":_ids(team),"reserved_energy":int(cfg["energy"]),"left_ids":_ids(team),"right_ids":[str(boss["id"])],"started_at":float(game.time_min)}
	return _ok({"context":context,"left":team,"right":[boss]})

static func raid(game,actor: Dictionary,raid_id: int,member_ids: Array=[])->Dictionary:
	var prepared: Dictionary=_prepare_raid(game,actor,raid_id,member_ids)
	if not bool(prepared["ok"]):return prepared
	var human: bool=str(actor["id"])=="player"
	var result: Dictionary=Combat.raid_fight(prepared["left"],prepared["right"][0],game.rng,human)
	return finish_manual(game,prepared["context"],result)

static func begin_manual_raid(game,actor: Dictionary,raid_id: int,member_ids: Array=[])->Dictionary:
	var prepared: Dictionary=_prepare_raid(game,actor,raid_id,member_ids)
	if not bool(prepared["ok"]):return prepared
	var rng:=RandomNumberGenerator.new()
	rng.seed=game.rng.randi()
	var session: Dictionary=Combat.begin_battle(prepared["left"],prepared["right"],rng,[str(actor["id"])],true,"raid")
	return _ok({"context":prepared["context"],"session":session})

static func _finish_raid(game,context: Dictionary,result: Dictionary)->Dictionary:
	var guild: Dictionary=get_guild(game,str(context["guild_id"]))
	var actor: Dictionary=_actor(game,str(context["actor_id"]))
	var raid_id: int=int(context["raid_id"])
	var cfg: Dictionary=RAIDS[raid_id]
	guild["pending_raid"]=""
	guild["last_raid_receipt"]=str(context["nonce"])
	var team: Array=[]
	for id in context["left_ids"]:
		var a: Dictionary=_actor(game,str(id))
		if not a.is_empty():team.append(a)
	var won: bool=bool(result["won"])
	var c: Dictionary=result["contributions"]
	var rewards: Dictionary={}
	var fought: Array=[]
	for a in team:
		var id: String=str(a["id"])
		if not c.has(id):continue
		fought.append(id)
		var actual_damage: int=int(c[id]["damage"])
		var points: int=maxi(0,roundi(float(actual_damage)/maxf(1.0,float(result["boss_max_hp"]))*120.0))
		_contrib(a,points+(25 if won else 0))
		if a.has("metrics"):
			var metrics: Dictionary=a["metrics"]
			metrics["raid_attempts"]=int(metrics.get("raid_attempts",0))+1
			metrics["pve_attempts"]=int(metrics.get("pve_attempts",0))+1
			metrics["raid_bouts"]=int(metrics.get("raid_bouts",0))+int(c[id].get("bouts",1))
			metrics["raid_wins"]=int(metrics.get("raid_wins",0))+(1 if won else 0)
		Seasons.metric(a,"pve_attempts")
		Seasons.metric(a,"raid_bouts",int(c[id].get("bouts",1)))
		Seasons.metric(a,"raid_wins",1 if won else 0)
		if won:
			Economy.record_raid_achievement(a,raid_id,str(context["nonce"]))
			rewards[id]=_reward_fighter(game,a,int(cfg["gold"]),int(cfg["xp"]),"raid",str(context["nonce"]))
	guild["raid_count"]+=1
	guild["next_raid_at"]=maxf(float(guild["next_raid_at"]),float(game.time_min)+float(cfg["cooldown"]))
	var generated: Array=[]
	if won:
		guild["raid_wins"]+=1
		_credit_treasury(guild,int(cfg["treasury"]))
		_guild_xp(game,guild,int(cfg["guild_xp"]))
		generated=_raid_reward_bank(game,guild,cfg,c)
	var text: String="«%s»: рейд «%s» — %s. Босс %d/%d HP; бойцов %d, трофеев %d." % [guild["name"],cfg["name"],"победа" if won else "поражение",result["boss_hp"],result["boss_max_hp"],fought.size(),generated.size()]
	var record: Dictionary={"time":float(game.time_min),"raid_id":raid_id,"title":cfg["name"],"won":won,"participants":fought,"contributions":_summary_contributions(c),"boss_hp":result["boss_hp"],"boss_max_hp":result["boss_max_hp"],"loot_count":generated.size(),"summary":text}
	guild["last_raid"]=record
	record["scoreboard"]=result.get("scoreboard",[])
	record["mvp"]=result.get("mvp",{})
	Relations.record_party(game,team,won,"Рейд гильдии",str(context["nonce"]))
	_log(game,guild,"Рейд",text,true)
	# If the real leader is an online NPC, allocate earned items using real needs.
	var chief: Dictionary=_actor(game,str(guild["leader_id"]))
	if won and not chief.is_empty() and chief["id"]!="player" and bool(chief.get("online",false)):
		for i in range(generated.size()):
			_auto_allocate(game,guild,chief)
	result["title"]="Рейд · "+str(cfg["name"])
	result["participants"]=fought
	result["summary"]=text
	result["reward"]=rewards.get(str(actor["id"]),{})
	result["loot_count"]=generated.size()
	result["guild"]=guild
	result["message"]=text
	if game.has_method("record_battle_stats"):game.record_battle_stats(result,str(context.get("kind","guild_raid")),str(context["nonce"]))
	return result

static func mass_ready(game,guild_id:String,allow_human:bool=true)->Dictionary:
	var g:Dictionary=get_guild(game,guild_id)
	if g.is_empty():return {"ready":false,"count":0,"required":30,"required_guild_level":9,"required_level":20,"energy":25,"cooldown_left":0}
	var ready_ids:Array=[]
	for a in members(game,guild_id):
		if _available(game,a,20,25,allow_human):ready_ids.append(str(a["id"]))
	var cooldown:float=maxf(0.0,float(g.get("next_mass_war_at",0.0))-float(game.time_min))
	var unlocked:bool=int(g["level"])>=9
	return {"ready":unlocked and ready_ids.size()>=30 and cooldown<=0.0 and str(g.get("pending_war","")).is_empty() and str(g.get("pending_raid","")).is_empty(),
		"count":ready_ids.size(),"eligible":ready_ids,"required":30,"required_guild_level":9,"required_level":20,"energy":25,"cooldown_left":cooldown,"unlocked":unlocked}

static func _prepare_war(game,actor:Dictionary,target_guild_id:String,member_ids:Array,mass:bool=false)->Dictionary:
	var guild:Dictionary=guild_of(game,actor)
	var enemy:Dictionary=get_guild(game,target_guild_id)
	if not _can_manage(guild,actor):return _bad("Войну назначают глава или офицер.")
	if enemy.is_empty() or str(guild["id"])==target_guild_id:return _bad("Нужна другая настоящая гильдия.")
	if not str(guild.get("pending_war","")).is_empty() or not str(enemy.get("pending_war","")).is_empty() or not str(guild.get("pending_raid","")).is_empty() or not str(enemy.get("pending_raid","")).is_empty():
		return _bad("Один из отрядов уже в незавершённом бою.")
	var cooldown_key:String="next_mass_war_at" if mass else "next_war_at"
	var cooldown:float=360.0 if mass else 65.0
	if float(game.time_min)<float(guild.get(cooldown_key,0.0)) or float(game.time_min)<float(enemy.get(cooldown_key,0.0)):
		return _bad("Один из отрядов отдыхает после войны.")
	if mass and (int(guild["level"])<9 or int(enemy["level"])<9):
		return _bad("Для войны 30×30 нужны две гильдии не ниже 9 уровня.")
	var human:bool=str(actor["id"])=="player"
	var minimum:int=30 if mass else 3
	var maximum:int=30 if mass else 5
	var min_level:int=20 if mass else 1
	var energy:int=25 if mass else 15
	var right:Array=_team(game,enemy,{},[],minimum,maximum,min_level,energy,false)
	if right.is_empty():
		return _bad("У противника нет 30 готовых онлайн-бойцов ур.20+ с энергией 25." if mass else "У противника недостаточно онлайн-бойцов с энергией.")
	var left:Array=_team(game,guild,actor,member_ids,minimum,right.size(),min_level,energy,human)
	if left.is_empty():
		return _bad("Нужны ровно 30 готовых онлайн-бойцов ур.20+ с энергией 25." if mass else "Нужны минимум три онлайн-бойца с энергией 15.")
	right.resize(left.size())
	if mass and (left.size()!=30 or right.size()!=30):return _bad("Обе реальные команды обязаны собрать 30 бойцов.")
	var ids:Dictionary={}
	for a in left+right:
		if ids.has(str(a["id"])) or game.energy_of(a)<energy:
			return _bad("Недопустимый повтор бойца или нехватка энергии.")
		ids[str(a["id"])]=true
	var kind:String="guild_mass_war" if mass else "guild_war"
	for a in left+right:game._consume_energy(a,kind)
	var count_key:String="mass_war_count" if mass else "war_count"
	var nonce:String="%s:%s:%d:%08x" % [guild["id"],kind,int(guild.get(count_key,0))+1,game.rng.randi()]
	for g in [guild,enemy]:
		g["pending_war"]=nonce
		g[cooldown_key]=float(game.time_min)+cooldown
	var title:String="Война 30×30 · " if mass else "Война гильдий · "
	var context:Dictionary={"kind":kind,"mass_mode":mass,"nonce":nonce,"guild_id":guild["id"],"enemy_guild_id":enemy["id"],"actor_id":actor["id"],"title":title+str(enemy["name"]),
		"participants":_ids(left),"reserved_energy":energy,"left_ids":_ids(left),"right_ids":_ids(right),"started_at":float(game.time_min)}
	return _ok({"context":context,"left":left,"right":right})

static func war(game,actor:Dictionary,target_guild_id:String,member_ids:Array=[])->Dictionary:
	var prepared:Dictionary=_prepare_war(game,actor,target_guild_id,member_ids,false)
	if not bool(prepared["ok"]):return prepared
	var result:Dictionary=Combat.team_fight(prepared["left"],prepared["right"],game.rng,str(actor["id"])=="player")
	return finish_manual(game,prepared["context"],result)

static func mass_war(game,actor:Dictionary,target_guild_id:String,member_ids:Array=[])->Dictionary:
	var prepared:Dictionary=_prepare_war(game,actor,target_guild_id,member_ids,true)
	if not bool(prepared["ok"]):return prepared
	var result:Dictionary=Combat.team_fight(prepared["left"],prepared["right"],game.rng,str(actor["id"])=="player")
	return finish_manual(game,prepared["context"],result)

static func _begin_manual_war(game,actor:Dictionary,target_guild_id:String,member_ids:Array,mass:bool)->Dictionary:
	var prepared:Dictionary=_prepare_war(game,actor,target_guild_id,member_ids,mass)
	if not bool(prepared["ok"]):return prepared
	var rng:=RandomNumberGenerator.new()
	rng.seed=game.rng.randi()
	var session:Dictionary=Combat.begin_battle(prepared["left"],prepared["right"],rng,[str(actor["id"])],true)
	return _ok({"context":prepared["context"],"session":session})

static func begin_manual_war(game,actor:Dictionary,target_guild_id:String,member_ids:Array=[])->Dictionary:
	return _begin_manual_war(game,actor,target_guild_id,member_ids,false)

static func begin_manual_mass_war(game,actor:Dictionary,target_guild_id:String,member_ids:Array=[])->Dictionary:
	return _begin_manual_war(game,actor,target_guild_id,member_ids,true)

static func _finish_war(game,context: Dictionary,result: Dictionary)->Dictionary:
	var guild: Dictionary=get_guild(game,str(context["guild_id"]))
	var enemy: Dictionary=get_guild(game,str(context["enemy_guild_id"]))
	var actor: Dictionary=_actor(game,str(context["actor_id"]))
	var target_guild_id: String=str(context["enemy_guild_id"])
	var left: Array=[]
	var right: Array=[]
	for id in context["left_ids"]:
		var a: Dictionary=_actor(game,str(id))
		if not a.is_empty():left.append(a)
	for id in context["right_ids"]:
		var a: Dictionary=_actor(game,str(id))
		if not a.is_empty():right.append(a)
	for g in [guild,enemy]:
		g["pending_war"]=""
		g["last_war_receipt"]=str(context["nonce"])
	var won:bool=bool(result["won"])
	var c:Dictionary=result["contributions"]
	var mass:bool=bool(context.get("mass_mode",false))
	var rating_key:String="mass_rating" if mass else "rating"
	var wins_key:String="mass_wins" if mass else "wins"
	var losses_key:String="mass_losses" if mass else "losses"
	var count_key:String="mass_war_count" if mass else "war_count"
	var cooldown_key:String="next_mass_war_at" if mass else "next_war_at"
	var last_key:String="last_mass_war" if mass else "last_war"
	var title:String="Война 30×30" if mass else "Война гильдий"
	var before_a:int=int(guild.get(rating_key,1000))
	var before_b:int=int(enemy.get(rating_key,1000))
	var expected: float=1.0/(1.0+pow(10.0,float(before_b-before_a)/400.0))
	var delta:int=clampi(roundi((48.0 if mass else 42.0)*((1.0 if won else 0.0)-expected)),-before_a,before_b)
	guild[rating_key]=before_a+delta
	enemy[rating_key]=before_b-delta
	var own_result_key:String=wins_key if won else losses_key
	var foe_result_key:String=losses_key if won else wins_key
	guild[own_result_key]=int(guild.get(own_result_key,0))+1
	enemy[foe_result_key]=int(enemy.get(foe_result_key,0))+1
	var fighter_rewards: Dictionary={}
	var left_fought: Array=[]
	var right_fought: Array=[]
	for side in [0,1]:
		var participants: Array=left if side==0 else right
		var side_won: bool=won if side==0 else not won
		for a in participants:
			var id: String=str(a["id"])
			if not c.has(id):continue
			(left_fought if side==0 else right_fought).append(id)
			var pts: int=maxi(1,roundi(float(c[id]["damage"])/maxf(1.0,float(Combat.stats(a)["hp"]))*18.0))
			_contrib(a,pts+(15 if side_won else (0 if bool(result.get("forfeit",false)) else 5)))
			var lv: int=int(a["level"])
			if side_won or not bool(result.get("forfeit",false)):
				var gold:int=(55+lv*7) if side_won else (12+lv*2)
				var xp:int=(42+lv*5) if side_won else (10+lv)
				if mass:gold=roundi(float(gold)*1.8);xp=roundi(float(xp)*1.8)
				fighter_rewards[id]=_reward_fighter(game,a,gold,xp,"war" if side_won else "",str(context["nonce"]))
	var winner: Dictionary=guild if won else enemy
	var loser: Dictionary=enemy if won else guild
	var guild_multiplier:int=4 if mass else 1
	_credit_treasury(winner,(140+int(winner["level"])*15)*guild_multiplier)
	_guild_xp(game,winner,(95+int(winner["level"])*10)*guild_multiplier)
	if not bool(result.get("forfeit",false)):_guild_xp(game,loser,25*guild_multiplier)
	for g in [guild,enemy]:
		g[count_key]=int(g.get(count_key,0))+1
		g[cooldown_key]=maxf(float(g.get(cooldown_key,0.0)),float(game.time_min)+(360.0 if mass else 65.0))
	Relations.record_party(game,left,won,"Война 30×30" if mass else "Война гильдий",str(context["nonce"])+":left")
	Relations.record_party(game,right,not won,"Война 30×30" if mass else "Война гильдий",str(context["nonce"])+":right")
	var text:String="%s «%s» против «%s»: победа «%s». Рейтинг %d / %d." % [title,guild["name"],enemy["name"],winner["name"],delta,-delta]
	var record: Dictionary={"time":float(game.time_min),"won":won,"opponent_id":target_guild_id,"opponent_name":enemy["name"],"rating_delta":delta,"participants":left_fought,"opponents":right_fought,"contributions":_summary_contributions(c),"scoreboard":result.get("scoreboard",[]),"mvp":result.get("mvp",{}),"mass_mode":mass,"summary":text}
	guild[last_key]=record
	var opponent_record: Dictionary=record.duplicate(true)
	opponent_record["won"]=not won
	opponent_record["opponent_id"]=guild["id"]
	opponent_record["opponent_name"]=guild["name"]
	opponent_record["rating_delta"]=-delta
	opponent_record["participants"]=right_fought
	opponent_record["opponents"]=left_fought
	enemy[last_key]=opponent_record
	_log(game,guild,title,text,true)
	_log(game,enemy,title,text)
	result["title"]=title
	result["kind"]=str(context["kind"])
	result["participants"]=left_fought
	result["opponents"]=right_fought
	result["summary"]=text
	result["rating_delta"]=delta
	result["reward"]=fighter_rewards.get(str(actor["id"]),{})
	result["guild"]=guild
	result["message"]=text
	if game.has_method("record_battle_stats"):game.record_battle_stats(result,str(context.get("kind","guild_raid")),str(context["nonce"]))
	return result

static func finish_manual(game,context: Dictionary,result: Dictionary)->Dictionary:
	if not bool(result.get("ok",false)) or int(result.get("winner",-1)) not in [0,1] or str(context.get("nonce","")).is_empty():
		return _bad("Не завершён действительный гильдейский бой.")
	var guild: Dictionary=get_guild(game,str(context.get("guild_id","")))
	if guild.is_empty():return _bad("Гильдия боя не найдена.")
	# Validate against exactly the reserved real roster, not a reconstructed result.
	var actual_left: Array=[]
	var actual_right: Array=[]
	for row in result.get("initial_units",[]):
		(actual_left if int(row.get("side",-1))==0 else actual_right).append(str(row.get("id","")))
	if actual_left!=context.get("left_ids",[]) or actual_right!=context.get("right_ids",[]):
		return _bad("Состав завершённого боя не соответствует зарезервированному.")
	var kind: String=str(context.get("kind",""))
	var nonce: String=str(context["nonce"])
	if kind=="guild_raid":
		if str(guild.get("pending_raid",""))!=nonce:return _bad("Результат рейда уже учтён.")
		return _finish_raid(game,context,result)
	if kind in ["guild_war","guild_mass_war"]:
		var enemy: Dictionary=get_guild(game,str(context.get("enemy_guild_id","")))
		if enemy.is_empty() or str(guild.get("pending_war",""))!=nonce or str(enemy.get("pending_war",""))!=nonce:
			return _bad("Результат войны уже учтён.")
		return _finish_war(game,context,result)
	return _bad("Неизвестный вид боя.")

static func _auto_allocate(game, guild: Dictionary, leader: Dictionary) -> bool:
	if guild["bank"].is_empty() or not _is_leader(guild,leader) or str(leader["id"])=="player":
		return false
	# Need (equipment score delta) and recorded contribution compete; an item can
	# never be allocated if the member did not actually participate in its raid.
	var profile: Dictionary=leader.get("profile",{})
	var sociability: float=float(profile.get("sociability",0.5))
	var risk: float=float(profile.get("risk",0.5))
	for item in guild["bank"].duplicate():
		var contribution: Dictionary=item.get("guild_contributors",{})
		var chosen: Dictionary={}
		var best: float=-INF
		var total_damage: float=0.0
		for data in contribution.values():
			total_damage+=float(data.get("damage",0))
		for id in contribution:
			var a: Dictionary=_actor(game,str(id))
			if a.is_empty() or str(a.get("guild_id",""))!=str(guild["id"]):
				continue
			if a["id"]=="player" and (game.offline_catchup_active or game.player_resting):
				continue
			if not Economy.can_equip_item(a,item):
				continue
			if game.has_method("actor_in_manual_battle") and game.actor_in_manual_battle(str(a["id"])):
				continue
			var cls: String=str(a.get("class_id","warrior"))
			var old: Dictionary=a.get("equipment",{}).get(str(item.get("slot","")),{})
			var gain: float=float(Economy.compare_items(a,item).get("score_delta",0.0))
			var need: float=clampf(gain/maxf(1.0,Economy.item_score(old,cls)), -0.5,2.0)
			var contribution_ratio: float=float(contribution[id].get("damage",0))/maxf(1.0,total_damage)
			var score: float=need*(0.6+0.9*sociability)+contribution_ratio*(1.4+0.7*risk)
			score+=minf(0.25,float(a.get("guild_contrib",0))/2000.0)
			score+=0.12 if _rank(a)=="veteran" else 0.0
			score+=game.rng.randf_range(0.0,0.08)
			if score>best:
				best=score
				chosen=a
		if not chosen.is_empty():
			return bool(allocate_loot(game,leader,str(item["id"]),str(chosen["id"])).get("ok",false))
	return false

static func _auto_promote(game, guild: Dictionary, leader: Dictionary) -> bool:
	if not _is_leader(guild,leader) or leader["id"]=="player":
		return false
	var roster: Array=members(game,str(guild["id"]))
	var officers: int=0
	for a in roster:
		if _rank(a)=="officer":officers+=1
	for a in roster:
		if a["id"]==leader["id"]:continue
		var contrib: int=int(a.get("guild_contrib",0))
		var rank: String=_rank(a)
		var next: String=""
		if rank=="recruit" and contrib>=50:
			next="member"
		elif rank=="member" and contrib>=180:
			next="veteran"
		elif rank=="veteran" and contrib>=350 and officers<2 and float(a.get("profile",{}).get("sociability",0.5))>=0.45:
			next="officer"
		if not next.is_empty():
			return bool(set_rank(game,leader,str(a["id"]),next).get("ok",false))
	return false

static func _admission_score(game,guild: Dictionary,leader: Dictionary,applicant: Dictionary)->float:
	var policy: String=str(guild.get("strategy","balanced"))
	var profile: Dictionary=applicant.get("profile",{})
	var own: float=float(Combat.power(applicant))
	var total: float=0.0
	var roster: Array=members(game,str(guild["id"]))
	for a in roster:total+=Combat.power(a)
	var relative: float=clampf(own/maxf(1.0,total/maxi(1,roster.size())),0.0,1.6)
	var social: float=float(profile.get("sociability",0.5))
	var activity: float=float(profile.get("activity",0.5))
	var builds: float=float(profile.get("builds",0.5))
	# Existing actual arena encounters are weak social ties, not generated friendships.
	var familiarity: float=0.0
	var roster_ids: Array=guild["members"]
	for record in applicant.get("history",[]):
		if str(record.get("opponent_id","")) in roster_ids:
			familiarity+=0.02
	for member_id in roster_ids:
		var link: Dictionary=applicant.get("relations",{}).get(str(member_id),{})
		familiarity+=float(link.get("trust",0.0))*0.10-float(link.get("rivalry",0.0))*0.03
	familiarity=clampf(familiarity,-0.10,0.22)
	var matches: int=int(applicant.get("wins",0))+int(applicant.get("losses",0))
	var skill_evidence: float=float(applicant.get("wins",0))/matches if matches>=5 else 0.50
	var raid_evidence: float=minf(1.0,float(applicant.get("metrics",{}).get("raid_wins",0))/10.0)
	var score: float
	match policy:
		"elite":score=relative*0.45+builds*0.24+activity*0.15+skill_evidence*0.12+raid_evidence*0.08+familiarity
		"mass":score=social*0.52+activity*0.30+relative*0.12+familiarity+0.12
		_:score=relative*0.32+social*0.24+activity*0.20+builds*0.12+skill_evidence*0.08+familiarity
	# A small recruitment preference for an underrepresented combat role.
	# Does not override real level, membership or leadership requirements.
	var class_counts:Dictionary=_role_counts(roster)
	score+=0.07/(1.0+float(class_counts.get(str(applicant.get("class_id","warrior")),0)))
	return score+game.rng.randf_range(-0.08,0.08)

static func _admit(game,guild: Dictionary,manager: Dictionary,applicant_id: String)->bool:
	var applicant: Dictionary=_actor(game,applicant_id)
	if applicant.is_empty() or not guild_of(game,applicant).is_empty():return false
	var score: float=_admission_score(game,guild,manager,applicant)
	var threshold: float=0.78 if str(guild.get("strategy","balanced"))=="elite" else (0.36 if str(guild.get("strategy","balanced"))=="mass" else 0.53)
	# Early groups still need a viable roster; elite founders become selective
	# once they have enough real participants to attempt a first raid.
	if guild["members"].size()<3:threshold-=0.12
	return score>=threshold

static func actor_action(game, actor: Dictionary) -> bool:
	if game.guilds.is_empty() or actor.is_empty() or actor["id"]=="player" or not bool(actor.get("online",false)):
		return false
	var profile: Dictionary=actor.get("profile",{})
	var guild: Dictionary=guild_of(game,actor)
	var id: String=str(actor["id"])
	if guild.is_empty():
		# Invitations are real pending requests. The recipient makes an independent choice.
		for g in game.guilds:
			var i: int=_find_request(g["invitations"],id)
			if i>=0:
				if game.rng.randf()<0.45+0.45*float(profile.get("sociability",0.5)):
					var joined: Dictionary=accept_invite(game,actor,str(g["id"]))
					if bool(joined.get("ok",false)):
						actor["activity"]="Вступил в гильдию"
						return true
				else:
					g["invitations"].remove_at(i)
					_log(game,g,"Набор","%s отказался от приглашения." % _nick(actor))
					actor["activity"]="Рассмотрел приглашение"
					return true
		if game.rng.randf()<0.025 and game.guilds.size()<MAX_GUILDS and float(game.time_min)>90.0 and int(actor.get("gold",0))>=450 and float(profile.get("sociability",0.0))>0.6:
			if bool(create(game,actor,_unique_name(game),game.rng.randf()<0.7).get("ok",false)):
				actor["activity"]="Основал гильдию"
				return true
		for g in game.guilds:
			if _find_request(g["applications"],id)>=0:return false
		var pool: Array=[]
		for g in game.guilds:
			if not _room(g) or int(actor["level"])<int(g["min_level"]):continue
			var size_ratio: float=float(g["members"].size())/capacity(g)
			var policy: String=str(g.get("strategy","balanced"))
			var fit: float=float(profile.get("builds",0.5))*0.32 if policy=="elite" else (float(profile.get("sociability",0.5))*0.32 if policy=="mass" else 0.18)
			var score: float=float(g["level"])*0.15+float(g["rating"])/1000.0*0.3+size_ratio*0.15+fit+(0.20 if g["open"] else 0.0)+game.rng.randf_range(0.0,0.8)
			pool.append({"guild":g,"score":score})
		pool.sort_custom(func(x,y):return float(x["score"])>float(y["score"]))
		if not pool.is_empty() and game.rng.randf()<0.35+0.55*float(profile.get("sociability",0.5)):
			var result: Dictionary=apply(game,actor,str(pool[0]["guild"]["id"]))
			if bool(result.get("ok",false)):
				actor["activity"]="Вступил в гильдию" if result.get("joined",false) else "Подал заявку в гильдию"
				return true
		return false
	# A disgruntled low-ranked NPC may leave a stagnant guild on their own,
	# after real tenure and failed/no raids; leadership always remains persistent.
	if _rank(actor) in ["recruit","member"] and float(game.time_min)-float(actor.get("guild_joined_at",0.0))>360.0:
		var poor_activity: bool=int(guild.get("raid_count",0))==0 or (int(guild.get("raid_count",0))>=3 and float(guild.get("raid_wins",0))/maxi(1,int(guild["raid_count"]))<0.25)
		if poor_activity and float(profile.get("activity",0.0))>0.72 and game.rng.randf()<0.025:
			if bool(leave(game,actor).get("ok",false)):
				actor["activity"]="Покинул неактивную гильдию"
				return true
	if _can_manage(guild,actor):
		if not guild["applications"].is_empty() and _room(guild):
			var applicant: String=str(guild["applications"][0]["actor_id"])
			var accept: bool=_admit(game,guild,actor,applicant)
			if bool(decide_application(game,actor,applicant,accept).get("ok",false)):
				actor["activity"]="Рассмотрел заявки гильдии"
				return true
		if _room(guild) and game.rng.randf()<0.35:
			var chosen: Dictionary={}
			var best: float=-INF
			for i in range(10):
				# The active player is a real candidate among all inhabitants, with
				# the same selection and admission rules, never a specially generated recruit.
				var human_available: bool=not game.offline_catchup_active and not game.player_resting and game.manual_pending.is_empty()
				var index: int=game.rng.randi_range(-1 if human_available else 0,game.npcs.size()-1)
				var target: Dictionary=game.player if index<0 else game.npcs[index]
				var online: bool=human_available if index<0 else bool(target.get("online",false))
				if online and not target.is_empty() and guild_of(game,target).is_empty():
					var score: float=_admission_score(game,guild,actor,target)
					if score>best:
						best=score
						chosen=target
			if not chosen.is_empty() and _admit(game,guild,actor,str(chosen["id"])):
				if bool(invite(game,actor,str(chosen["id"])).get("ok",false)):
					actor["activity"]="Пригласил в гильдию"
					return true
	if int(actor.get("gold",0))>400 and game.rng.randf()<0.18+0.20*float(profile.get("sociability",0.5)):
		var amount: int=mini(180,maxi(20,roundi(float(actor["gold"])*0.07)))
		if bool(contribute(game,actor,amount).get("ok",false)):
			actor["activity"]="Внёс вклад в гильдию"
			return true
	return false

static func _auto_develop(game,guild: Dictionary,chief: Dictionary)->void:
	if not _is_leader(guild,chief) or str(chief["id"])=="player":
		return
	var now: float=float(game.time_min)
	if now<float(guild.get("policy_update_at",0.0)):return
	guild["policy_update_at"]=now+game.rng.randf_range(70.0,125.0)
	var strategy: String=str(guild.get("strategy","balanced"))
	var cap: int=capacity(guild)
	var target: int=_recruit_limit(guild)
	# If actual group performance is poor, a selective/balanced leader may recruit
	# additional real members rather than simply minting stronger unit stats.
	if int(guild["raid_count"])>=2 and float(guild["raid_wins"])/float(guild["raid_count"])<0.5 and target<cap:
		guild["recruit_target"]=mini(cap,target+1)
		_log(game,guild,"Набор","После неудачных рейдов глава расширил цель состава до %d." % guild["recruit_target"])
	elif strategy=="mass":
		guild["recruit_target"]=cap
	var treasury: int=int(guild["treasury"])
	var threshold: int=500 if strategy=="mass" else (700 if strategy=="balanced" else 900)
	if treasury>=threshold and int(guild["level"])<MAX_GUILD_LEVEL:
		var ratio: float=0.36 if strategy=="mass" else (0.25 if strategy=="balanced" else 0.16)
		var investment: int=clampi(roundi(float(treasury)*ratio),100,900)
		invest(game,chief,investment)
	elif strategy=="elite" and treasury>=450 and game.rng.randf()<0.45:
		# Elite guilds sometimes help an actual productive member replace weak gear.
		var chosen: Dictionary={}
		var best: float=-1.0
		for a in members(game,str(guild["id"])):
			if a["id"]=="player" and (game.offline_catchup_active or game.player_resting):continue
			if int(a.get("guild_contrib",0))<30:continue
			var score: float=float(a.get("guild_contrib",0))/maxf(1.0,float(Combat.power(a)))
			if score>best:
				best=score
				chosen=a
		if not chosen.is_empty():
			grant_treasury(game,chief,str(chosen["id"]),mini(150,int(float(treasury)*0.20)))

static func tick(game, minutes: float) -> void:
	if minutes<=0.0:return
	for guild in game.guilds.duplicate():
		if float(guild.get("next_action",0.0))>float(game.time_min):continue
		guild["next_action"]=float(game.time_min)+game.rng.randf_range(7.0,14.0)
		# Expire old pending invitations and applications on the same simulated clock.
		for key in ["applications","invitations"]:
			var requests: Array=guild[key]
			for i in range(requests.size()-1,-1,-1):
				if float(game.time_min)-float(requests[i].get("time",0.0))>1440.0:
					requests.remove_at(i)
		var manager: Dictionary=_npc_manager(game,guild)
		if manager.is_empty():continue
		var chief: Dictionary=_actor(game,str(guild["leader_id"]))
		if not chief.is_empty() and chief["id"]!="player" and bool(chief.get("online",false)):
			_auto_allocate(game,guild,chief)
			_auto_promote(game,guild,chief)
			_auto_develop(game,guild,chief)
		if not guild["applications"].is_empty() and _room(guild):
			var profile: Dictionary=manager.get("profile",{})
			var accept: bool=_admit(game,guild,manager,str(guild["applications"][0]["actor_id"]))
			decide_application(game,manager,str(guild["applications"][0]["actor_id"]),accept)
		if float(game.time_min)>=float(guild["next_raid_at"]) and guild["members"].size()>=3:
			for id in range(RAIDS.size()-1,-1,-1):
				var cfg: Dictionary=RAIDS[id]
				if int(guild["level"])<int(cfg["min_guild_level"]) or int(manager.get("level",1))<int(cfg["min_level"]):continue
				var team: Array=_team(game,guild,manager,[],int(cfg["min_members"]),int(cfg["max_members"]),int(cfg["min_level"]),int(cfg["energy"]),false)
				if team.is_empty():continue
				# Decisions use actual estimates, then accept the honest result.
				var total_power: float=0.0
				for a in team:total_power+=Combat.power(a)
				if total_power < float(Combat.power(Combat.raid_boss(cfg)))*0.92:continue
				if game.rng.randf()<0.55:
					var attempt: Dictionary=raid(game,manager,id,_ids(team))
					if bool(attempt.get("ok",false)):
						manager["activity"]="Рейд гильдии"
						break
		if int(guild["level"])>=9 and guild["members"].size()>=30 and float(game.time_min)>=float(guild.get("next_mass_war_at",0.0)) and game.rng.randf()<0.18:
			var own:Dictionary=mass_ready(game,str(guild["id"]),false)
			if bool(own["ready"]):
				var candidates:Array=[]
				for rival in game.guilds:
					if rival["id"]==guild["id"] or int(rival["level"])<9 or rival["members"].size()<30:continue
					var readiness:Dictionary=mass_ready(game,str(rival["id"]),false)
					if readiness["ready"]:
						var score:float=absf(float(guild.get("mass_rating",1000))-float(rival.get("mass_rating",1000)))/200.0+game.rng.randf_range(0.0,1.0)
						candidates.append({"guild":rival,"score":score})
				candidates.sort_custom(func(x,y):return float(x["score"])<float(y["score"]))
				if not candidates.is_empty():
					var battle:Dictionary=mass_war(game,manager,str(candidates[0]["guild"]["id"]))
					if bool(battle.get("ok",false)):manager["activity"]="Массовая война 30×30"
		if float(game.time_min)>=float(guild["next_war_at"]) and guild["members"].size()>=3 and game.rng.randf()<0.32:
			var targets: Array=[]
			for enemy in game.guilds:
				if enemy["id"]==guild["id"] or enemy["members"].size()<3 or float(game.time_min)<float(enemy["next_war_at"]):continue
				var right: Array=_team(game,enemy,{},[],3,5,1,15,false)
				if right.is_empty():continue
				var left: Array=_team(game,guild,manager,[],3,right.size(),1,15,false)
				if left.is_empty():continue
				var score: float=absf(float(guild["rating"])-float(enemy["rating"]))/200.0+game.rng.randf_range(0.0,1.0)
				targets.append({"guild":enemy,"team":left,"score":score})
			targets.sort_custom(func(x,y):return float(x["score"])<float(y["score"]))
			if not targets.is_empty():
				var chosen: Dictionary=targets[0]
				var battle: Dictionary=war(game,manager,str(chosen["guild"]["id"]),_ids(chosen["team"]))
				if bool(battle.get("ok",false)):
					manager["activity"]="Война гильдий"
