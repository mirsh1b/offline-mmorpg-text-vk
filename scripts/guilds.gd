extends RefCounted
## Persistent guilds. Membership is owned by actual actor IDs, the bank holds actual
## Economy items, and raid/war results are real gauntlets through Combat.
const Combat = preload("res://scripts/combat.gd")
const Tactics=preload("res://scripts/guild_tactics.gd")
const Authority=preload("res://scripts/guild_authority.gd")
const TacticExperience=preload("res://scripts/tactics_experience.gd")
const Economy = preload("res://scripts/economy.gd")
const Seasons = preload("res://scripts/world_seasons.gd")
const Relations = preload("res://scripts/world_relations.gd")
const Career = preload("res://scripts/guild_career.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const World=preload("res://scripts/world.gd")
const COMBAT_KINDS=["guild_raid","guild_war","guild_mass_war"]
const ACTION_KINDS=["guild_create","guild_apply","guild_join","guild_leave","guild_invite","guild_decide_application","guild_kick","guild_rank","guild_deputy","guild_contribute","guild_invest","guild_grant_treasury","guild_allocate_loot","guild_policy","guild_attendance","guild_loot_policy"]

static func _timed(game)->bool:return game.has_method("activity_scheduler_enabled") and bool(game.activity_scheduler_enabled())
static func _actor_busy(game,a:Dictionary)->bool:return _timed(game) and Scheduler.is_busy(game,str(a.get("id","")))
static func _team_conflict(game,a:Dictionary,at:float)->bool:
	if not _timed(game):return false
	var module:Variant=load("res://scripts/team_arena.gd")
	return module!=null and module.has_method("attendance_conflict") and bool(module.attendance_conflict(game,str(a["id"]),at-15.0,at+15.0))

static func _team_window_denied(game,guild:Dictionary,at:float)->Array:
	var denied:Array=[]
	if not _timed(game):return denied
	for a in members(game,str(guild.get("id",""))):
		if _team_conflict(game,a,at):denied.append(str(a["id"]))
	return denied

static func _rival_window_conflict(guild:Dictionary,at:float,now:float)->bool:
	# Same nearby-window rule used when initially scheduling a war,
	# rechecked immediately before the actual reservation.
	return _plan_valid(guild,now) and absf(float(guild["activity_plan"]["at"])-at)<25.0
static func _team_energy(game,a:Dictionary)->int:
	if not _timed(game):return 0
	var module:Variant=load("res://scripts/team_arena.gd")
	return int(module.reserved_energy(game,a)) if module!=null and module.has_method("reserved_energy") else 0


const CREATE_COST: int = 200
const FOUNDING_TREASURY: int = 150
const MAX_GUILD_LEVEL: int = 20
const MAX_GUILDS: int = 40
const RANKS = ["leader","officer","veteran","member","recruit"]
const RANK_NAMES = {"leader":"Глава","deputy":"Заместитель","officer":"Офицер","veteran":"Ветеран","member":"Участник","recruit":"Новичок","":"Без гильдии"}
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
	{"id":4,"name":"Чертоги Железной Клятвы","description":"Фиксированный элитный рейд: щиты и ярость требуют подготовленной группы; трофеи уровня 50.","min_level":40,"min_guild_level":8,"min_members":4,"max_members":5,"energy":20,"cooldown":160.0,
	"boss_name":"Каменный регент","boss_class":"warrior","boss_level":50,"boss_hp_scale":10.0,"boss_attack_scale":1.68,"boss_traits":["bulwark","tenacity","thorns"],"art_variant":"fire_boss","gold":1250,"xp":1800,"treasury":1600,"guild_xp":1050,"loot_tier":50,"loot_count":4,"set_chance":0.18,"set_family":"raid","loot_weights":[0,5,43,41,10.5,0.5]},
	{"id":5,"name":"Звёздный Некрополь","description":"Высокоуровневый рейд: мощное иссушение и барьеры; награда за реальную победу.","min_level":65,"min_guild_level":12,"min_members":4,"max_members":5,"energy":20,"cooldown":190.0,
	"boss_name":"Лич без звёзд","boss_class":"mage","boss_level":75,"boss_hp_scale":10.6,"boss_attack_scale":1.76,"boss_traits":["withering","phase","precision"],"art_variant":"lich","gold":2200,"xp":2900,"treasury":2400,"guild_xp":1500,"loot_tier":75,"loot_count":4,"set_chance":0.22,"set_family":"raid","loot_weights":[0,3,38,44,14.4,0.6]},
	{"id":6,"name":"Последняя Завеса","description":"Вершина поздних рейдов: фиксированный босс, полноценная командная проверка и трофеи уровня 95.","min_level":85,"min_guild_level":16,"min_members":5,"max_members":5,"energy":20,"cooldown":230.0,
	"boss_name":"Азартес, Изгнанный Трон","boss_class":"mage","boss_level":95,"boss_hp_scale":11.6,"boss_attack_scale":1.85,"boss_traits":["phase","fury","tenacity","precision"],"art_variant":"dragon_boss","gold":3500,"xp":4200,"treasury":3200,"guild_xp":2200,"loot_tier":95,"loot_count":5,"set_chance":0.25,"set_family":"raid","loot_weights":[0,1,33,48,17.2,0.8]},
]

static func _bad(error: String) -> Dictionary:
	return {"ok":false,"error":error}

static func _ok(data: Dictionary = {}) -> Dictionary:
	data["ok"] = true
	data["error"] = ""
	return data

static func rank_name(rank: String) -> String:
	return str(RANK_NAMES.get(rank,"Без гильдии"))

static func rank_rights(rank:String)->Dictionary:
	var leader:bool=rank in ["leader","deputy"];var officer:bool=rank=="officer"
	return {"can_recruit":leader or officer,"can_schedule":leader or officer,"can_treasury":leader,"can_allocate_loot":leader,"can_change_policy":leader,"can_set_rank":leader,"can_transfer_leadership":rank=="leader","can_appoint_deputy":rank=="leader","can_kick":leader or officer,"kick_scope":"Все кроме главы и себя" if leader else ("Новички и участники, кроме заместителя" if officer else "Нет"),"veteran_priority":rank=="veteran","can_participate":rank in RANKS or rank=="deputy"}

static func member_role(guild:Dictionary,actor:Dictionary)->String:
	if Authority.is_leader(guild,actor):return "leader"
	if Authority.is_deputy(guild,actor):return "deputy"
	return _rank(actor) if _rank(actor) in Authority.MEMBER_RANKS else ""

static func member_rights(guild:Dictionary,actor:Dictionary)->Dictionary:
	return rank_rights(member_role(guild,actor)) if Authority.member(guild,actor) else rank_rights("")

static func role_order(guild:Dictionary,actor:Dictionary)->int:
	var role:String=member_role(guild,actor)
	var order:Array=["leader","deputy","officer","veteran","member","recruit"]
	var index:int=order.find(role)
	return index if index>=0 else order.size()

static func leadership_style(leader:Dictionary,human:bool=false)->String:
	if human or str(leader.get("id",""))=="player":return "player_choice"
	var p:Dictionary=leader.get("profile",{});var identity:Dictionary=leader.get("identity",{})
	var generosity:float=float(p.get("sociability",0.5))*0.55+(1.0-float(p.get("risk",0.5)))*0.20+(1.0-float(identity.get("frugality",0.5)))*0.25
	return "generous" if generosity>=0.62 else ("selfish" if generosity<0.39 else "balanced")

static func _treasury_entry(game,guild:Dictionary,kind:String,actor_id:String,target_id:String,amount:int,before:int,receipt:String="")->String:
	var seq:int=int(guild.get("treasury_seq",0))+1
	guild["treasury_seq"]=seq
	var id:String=receipt if not receipt.is_empty() else "%s:treasury:%d"%[guild["id"],seq]
	var ledger:Array=guild.get("treasury_ledger",[])
	ledger.append({"seq":seq,"receipt":id,"time":float(game.time_min),"kind":kind,"actor_id":actor_id,"target_id":target_id,"amount":amount,"before":before,"after":int(guild.get("treasury",0))})
	while ledger.size()>100:ledger.pop_front()
	guild["treasury_ledger"]=ledger
	return id

static func treasury_snapshot(game,guild_id:String,viewer:Dictionary={})->Dictionary:
	var guild:Dictionary=get_guild(game,guild_id)
	var member:Dictionary=game.player if viewer.is_empty() else viewer
	if guild.is_empty() or member.is_empty() or guild_of(game,member)!=guild:return {}
	var leader:Dictionary=_actor(game,str(guild["leader_id"]))
	var policy:String=str(guild.get("loot_policy","need_contribution"))
	return {"balance":int(guild.get("treasury",0)),"ledger":guild.get("treasury_ledger",[]).duplicate(true),"style":leadership_style(leader,_human_actor(game,str(leader.get("id","")))),"loot_policy":policy,"loot_policy_name":loot_policy_name(policy),"reserve_target":300,"reserve_rule":"Сберегать резерв 300; глава и заместитель вправе расходовать казну, решения видны участникам."}

static func xp_needed(level: int) -> int:
	var n: int = maxi(0,level-1)
	return 160 + n*100 + roundi(24.0*pow(float(n),1.25))

static func capacity(guild: Dictionary) -> int:
	return mini(60,8+maxi(0,int(guild.get("level",1))-1)*3)

static func _recruit_limit(guild: Dictionary) -> int:
	return mini(capacity(guild),maxi(3,int(guild.get("recruit_target",capacity(guild)))))

static func _room(guild: Dictionary) -> bool:
	return guild["members"].size()<_recruit_limit(guild)

static func _strategy(founder: Dictionary, rng: RandomNumberGenerator,human:bool=false) -> String:
	var p: Dictionary=founder.get("profile",{})
	if human or founder.get("id","")=="player":return "balanced"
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

static func set_recruit_policy(game,actor: Dictionary,target: int,strategy: String,open_guild: Variant=null,min_level: int=-1,settling_job_id:String="")->Dictionary:
	if not _real_actor(game,actor):return _bad("Герой недоступен.")
	if _timed(game) and settling_job_id.is_empty():return start_scheduled_action(game,actor,"guild_policy",{"target":target,"strategy":strategy,"open_guild":open_guild,"min_level":min_level})
	if not settling_job_id.is_empty() and not _action_execution_allowed(game,actor,settling_job_id,"guild_policy"):return _bad("Нет подтверждённого завершения гильдейского действия.")
	var guild: Dictionary=guild_of(game,actor)
	if not leader_operations(guild,actor):
		return _bad("Политику набора задаёт глава или заместитель.")
	if not strategy in ["elite","balanced","mass"] or target<3 or target>capacity(guild):
		return _bad("Целевой состав должен быть от 3 до %d." % capacity(guild))
	guild["recruit_target"]=target
	guild["strategy"]=strategy
	if open_guild!=null:guild["open"]=bool(open_guild)
	if min_level>=1:guild["min_level"]=clampi(min_level,1,100)
	_log(game,guild,"Набор","%s установил цель состава: %d из %d." % [_nick(actor),target,capacity(guild)])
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

# Mutable guild authority and custody require the actual live actor,
# never a copied dictionary with the same ID. External tester guard
# applies to both legacy and canonical starts.
static func _real_actor(game,actor:Dictionary)->bool:
	var id:String=str(actor.get("id",""))
	return not id.is_empty() and is_same(_actor(game,id),actor)

static func _human_actor(_game,id:String)->bool:
	return id=="player"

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
	return Authority.is_leader(guild,actor)

static func leader_operations(guild:Dictionary,actor:Dictionary)->bool:
	return Authority.operational(guild,actor)

static func _can_manage(guild: Dictionary, actor: Dictionary) -> bool:
	return leader_operations(guild,actor) or (Authority.member(guild,actor) and _rank(actor)=="officer")

static func _can_rank(guild:Dictionary,actor:Dictionary,target:Dictionary,rank:String)->bool:
	return leader_operations(guild,actor) and Authority.member(guild,target) and target.get("id")!=actor.get("id") and target.get("id")!=guild.get("leader_id") and rank in RANKS and (rank!="leader" or (_is_leader(guild,actor) and target.get("id")!="player"))

static func _can_kick(guild:Dictionary,actor:Dictionary,target:Dictionary)->bool:
	if not _can_manage(guild,actor) or not Authority.member(guild,target) or target.get("id") in [actor.get("id"),guild.get("leader_id")]:return false
	return leader_operations(guild,actor) or (_rank(target) in ["recruit","member"] and not Authority.is_deputy(guild,target))

static func _clear_deputy(game,guild:Dictionary)->bool:
	var id:String=str(guild.get("deputy_id",""))
	if not Authority.clear(guild,float(game.time_min)):return false
	Tactics.deputy_revoked(guild,id,float(game.time_min))
	_log(game,guild,"Ранги","Полномочия заместителя %s прекращены."%_nick(_actor(game,id)))
	return true

static func set_deputy(game,actor:Dictionary,target_id:String,appoint:bool,settling_job_id:String="")->Dictionary:
	if not _real_actor(game,actor):return _bad("Герой недоступен.")
	if _timed(game) and settling_job_id.is_empty():
		var clock_error:Variant=game.get("_activity_clock_error")
		if clock_error is String and not clock_error.is_empty():return _bad("Игровые часы остановлены из-за ошибки.")
		return start_scheduled_action(game,actor,"guild_deputy",{"target_id":target_id,"appoint":appoint})
	if not settling_job_id.is_empty() and not _action_execution_allowed(game,actor,settling_job_id,"guild_deputy"):return _bad("Нет подтверждённого завершения назначения.")
	var guild:Dictionary=guild_of(game,actor)
	if not _is_leader(guild,actor):return _bad("Только глава назначает и отзывает заместителя.")
	var target:Dictionary=_actor(game,target_id)
	if not Authority.eligible(guild,target,float(game.time_min)):return _bad("Нужен действующий участник, не глава.")
	if appoint:
		# An NPC chief can propose the same office to a real established
		# member, but the player alone accepts the exact current invitation.
		if actor["id"]!="player" and target_id=="player":
			var pending:Dictionary=Authority.offer_player(guild,target,float(game.time_min))
			if pending.is_empty():return _bad("Предложение должности пока недоступно.")
			_log(game,guild,"Ранги","%s предложил вам должность заместителя."%_nick(actor))
			game.add_event("Гильдии","%s предлагает вам стать заместителем в «%s»."%[_nick(actor),guild["name"]])
			return _ok({"deputy_changed":true,"deputy_offered":true,"message":"Отправлено предложение должности."})
		if guild.get("deputy_id","")==target_id or not Authority.can_appoint(guild):return _bad("Назначение недоступно.")
		Authority.clear_offer(guild)
		_clear_deputy(game,guild)
		Authority.appoint(guild,target,float(game.time_min))
		_log(game,guild,"Ранги","%s назначил %s заместителем."%[_nick(actor),_nick(target)])
	else:
		if not Authority.is_deputy(guild,target):return _bad("Этот герой не действующий заместитель.")
		_clear_deputy(game,guild)
	return _ok({"deputy_changed":true,"deputy_id":str(guild.get("deputy_id","")),"message":"Заместитель назначен." if appoint else "Полномочия заместителя отозваны."})

static func deputy_offer_status(game,actor:Dictionary)->Dictionary:
	if not _real_actor(game,actor) or actor.get("id")!="player":return {}
	var guild:Dictionary=guild_of(game,actor)
	return Authority.current_offer(guild,actor,float(game.time_min))

static func respond_deputy(game,actor:Dictionary,offer_id:String,accept:bool)->Dictionary:
	if not _real_actor(game,actor) or actor.get("id")!="player" or game.offline_catchup_active or _actor_busy(game,actor) or not game.manual_pending.is_empty():return _bad("Ответ даёт сам свободный игрок.")
	var guild:Dictionary=guild_of(game,actor)
	var offer:Dictionary=deputy_offer_status(game,actor)
	if offer.is_empty() or offer.get("id")!=offer_id or not Authority.is_leader(guild,_actor(game,str(offer.get("leader_id","")))) or not str(guild.get("pending_action","")).is_empty() or not str(guild.get("pending_raid","")).is_empty() or not str(guild.get("pending_war","")).is_empty():return _bad("Предложение истекло или состав изменился.")
	if accept:
		if not Authority.can_appoint(guild) or not str(guild.get("deputy_id","")).is_empty():return _bad("Должность уже недоступна.")
		Authority.appoint(guild,actor,float(game.time_min))
	Authority.clear_offer(guild)
	_log(game,guild,"Ранги","%s %s предложение должности заместителя."%[_nick(actor),"принимает" if accept else "отклоняет"])
	return _ok({"deputy_changed":true,"message":"Вы стали заместителем." if accept else "Предложение отклонено."})

static func resign_deputy(game,actor:Dictionary,expected_revision:int)->Dictionary:
	if not _real_actor(game,actor) or actor.get("id")!="player" or game.offline_catchup_active or _actor_busy(game,actor) or not game.manual_pending.is_empty():return _bad("Отказаться от должности может сам свободный заместитель.")
	var guild:Dictionary=guild_of(game,actor)
	if not Authority.is_deputy(guild,actor) or Authority.state(guild)["revision"]!=expected_revision or not str(guild.get("pending_action","")).is_empty():return _bad("Полномочия изменились или заняты.")
	if not _clear_deputy(game,guild):return _bad("Нет действующей должности.")
	return _ok({"deputy_changed":true,"message":"Вы сложили полномочия заместителя, сохранив гильдию и свой карьерный ранг."})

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
		if not _human_actor(game,str(guild.get("leader_id",""))):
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

static func _new_guild(game, founder: Dictionary, name: String, open_guild: bool,local_rng:RandomNumberGenerator=null) -> Dictionary:
	var rng:RandomNumberGenerator=local_rng if local_rng!=null else game.rng
	var id: String = "guild_%08x%08x" % [rng.randi(),rng.randi()]
	founder["gold"] -= CREATE_COST
	_membership(founder,id,"leader",float(game.time_min))
	_contrib(founder,FOUNDING_TREASURY)
	founder["guild_gold_contrib"]=FOUNDING_TREASURY
	var human:bool=_human_actor(game,str(founder["id"]))
	var policy: String=_strategy(founder,rng,human)
	var initial:Dictionary={
		"id":id,"name":name,"leader_id":str(founder["id"]),"members":[str(founder["id"])],
		"level":1,"xp":0,"treasury":FOUNDING_TREASURY,"rating":1000,"wins":0,"losses":0,
		"mass_rating":1000,"mass_wins":0,"mass_losses":0,"mass_war_count":0,"next_mass_war_at":float(game.time_min)+120.0,"last_mass_war":{},
		"open":open_guild and (policy!="elite" or human),"min_level":1,
		"strategy":policy,"recruit_target":_desired_size(policy,8),"applications":[],"invitations":[],"bank":[],"item_seq":0,"reward_receipts":{},"log":[],
		"created_min":float(game.time_min),"policy_update_at":float(game.time_min)+90.0,"investment_total":0,"next_raid_at":float(game.time_min)+10.0,
		"next_war_at":float(game.time_min)+25.0,"last_raid":{},"last_war":{},
		"raid_count":0,"raid_wins":0,"war_count":0,"pending_raid":"","pending_war":"","next_action":float(game.time_min)+rng.randf_range(3.0,12.0),
		"loot_policy":"leader_share" if leadership_style(founder,human)=="selfish" else ("need" if leadership_style(founder,human)=="generous" else "need_contribution"),
	}
	_treasury_entry(game,initial,"founding",str(founder["id"]),"",FOUNDING_TREASURY,0)
	return initial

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

static func create(game, actor: Dictionary, name: String, open_guild: bool = true,settling_job_id:String="") -> Dictionary:
	if not _real_actor(game,actor):return _bad("Герой недоступен.")
	if _timed(game) and settling_job_id.is_empty():return start_scheduled_action(game,actor,"guild_create",{"name":name,"open":open_guild})
	if not settling_job_id.is_empty() and not _action_execution_allowed(game,actor,settling_job_id,"guild_create"):return _bad("Нет подтверждённого завершения гильдейского действия.")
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
	var rng:RandomNumberGenerator=null
	if not settling_job_id.is_empty():
		rng=RandomNumberGenerator.new();rng.seed=int(Scheduler.job(game,settling_job_id)["reward_seed"])
	var guild: Dictionary = _new_guild(game,actor,clean,open_guild,rng)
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

static func _active_invitation_index(game,guild:Dictionary,actor_id:String)->int:
	var rows:Array=guild.get("invitations",[])
	var index:int=_find_request(rows,actor_id)
	if index<0:return -1
	var row:Dictionary=rows[index]
	return index if float(game.time_min)<=float(row.get("expires",float(row.get("time",0.0))+1440.0)) else -1

# Open recruitment is not a bypass of a mature NPC guild's demonstrated
# career expectations. Use the existing career strength (same 0.35 band as
# NPC transfers) rather than leaderboard position, VIP or a fixed winner.
# Human-owned recruitment remains their explicit policy. A closed NPC guild
# has always assessed career evidence, whether or not its current rank is high.
static func admission_status(game,actor:Dictionary,guild:Dictionary,allow_transfer:bool=false)->Dictionary:
	var out:Dictionary={"eligible":false,"requires_career":false,"reason":"","career":{}}
	if not _real_actor(game,actor) or guild.is_empty():
		out["reason"]="Гильдия или герой не найдены.";return out
	var current:Dictionary=guild_of(game,actor)
	if (not allow_transfer and not current.is_empty()) or current==guild:
		out["reason"]="Герой уже состоит в гильдии.";return out
	if not _room(guild):
		out["reason"]="В гильдии нет свободных мест.";return out
	if int(actor.get("level",1))<int(guild.get("min_level",1)):
		out["reason"]="Требуется уровень %d."%int(guild.get("min_level",1));return out
	var human_owner:bool=_human_actor(game,str(guild.get("leader_id","")))
	var young:bool=int(guild.get("level",1))<=3 and int(guild.get("raid_count",0))<2
	var requires_career:bool=not human_owner and not bool(guild.get("open",true))
	if not human_owner and (requires_career or not young):
		var roster:Array=members(game,str(guild["id"]))
		var ctx:Dictionary=Career.context(game,guild,roster)
		requires_career=requires_career or (not young and (str(guild.get("strategy","balanced"))=="elite" or float(ctx["strength"])>=0.35))
		if requires_career:
			var career:Dictionary=Career.profile(game,actor,guild,roster,ctx)
			out["career"]=career;out["requires_career"]=true
			if not bool(career["eligible"]):
				out["reason"]="Нужно подтверждённое соответствие составу: %.1f / %.1f (вклад, надёжность, доверие и роль)." % [100.0*float(career["score_raw"]),100.0*float(career["threshold_raw"])]
				return out
	out["eligible"]=true
	return out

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

static func apply(game, actor: Dictionary, guild_id: String,settling_job_id:String="") -> Dictionary:
	if not _real_actor(game,actor):return _bad("Герой недоступен.")
	if _timed(game) and settling_job_id.is_empty():return start_scheduled_action(game,actor,"guild_apply",{"guild_id":guild_id})
	if not settling_job_id.is_empty() and not _action_execution_allowed(game,actor,settling_job_id,"guild_apply"):return _bad("Нет подтверждённого завершения гильдейского действия.")
	var guild: Dictionary=get_guild(game,guild_id)
	if actor.is_empty() or guild.is_empty():
		return _bad("Гильдия не найдена.")
	if not guild_of(game,actor).is_empty():
		return _bad("Сначала выйдите из своей гильдии.")
	var admission:Dictionary=admission_status(game,actor,guild)
	if not admission["eligible"]:return _bad(str(admission["reason"]))
	if bool(guild.get("open",true)):
		return _join(game,actor,guild)
	if _find_request(guild["applications"],str(actor["id"]))>=0:
		return _bad("Заявка уже ожидает рассмотрения.")
	guild["applications"].append({"actor_id":str(actor["id"]),"time":float(game.time_min)})
	_log(game,guild,"Набор","%s подал заявку в «%s»." % [_nick(actor),guild["name"]])
	return _ok({"joined":false,"pending":true,"message":"Заявка отправлена."})

static func _can_receive_offer(game,target:Dictionary,guild:Dictionary)->bool:
	if target.is_empty() or guild.is_empty() or not _room(guild) or int(target.get("level",1))<int(guild.get("min_level",1)):return false
	var current:Dictionary=guild_of(game,target)
	if current.is_empty():return true
	if current==guild or _is_leader(current,target):return false
	if not str(current.get("pending_war","")).is_empty() or not str(current.get("pending_raid","")).is_empty():return false
	return not game.has_method("actor_in_manual_battle") or not game.actor_in_manual_battle(str(target["id"]))

static func invite(game, actor: Dictionary, target_id: String,settling_job_id:String="") -> Dictionary:
	if not _real_actor(game,actor):return _bad("Герой недоступен.")
	if _timed(game) and settling_job_id.is_empty():return start_scheduled_action(game,actor,"guild_invite",{"target_id":target_id})
	if not settling_job_id.is_empty() and not _action_execution_allowed(game,actor,settling_job_id,"guild_invite"):return _bad("Нет подтверждённого завершения гильдейского действия.")
	var guild: Dictionary=guild_of(game,actor)
	var target: Dictionary=_actor(game,target_id)
	if not _can_manage(guild,actor):
		return _bad("Приглашать могут глава и офицеры.")
	if target_id==str(actor["id"]) or not _can_receive_offer(game,target,guild):
		return _bad("Этот герой недоступен для набора или перехода.")
	var admission:Dictionary=admission_status(game,target,guild,true)
	if not admission["eligible"]:return _bad(str(admission["reason"]))
	if _find_request(guild["invitations"],target_id)>=0:
		return _bad("Приглашение уже отправлено.")
	guild["invitations"].append({"actor_id":target_id,"by":str(actor["id"]),"time":float(game.time_min),"expires":float(game.time_min)+(1440.0 if _human_actor(game,str(actor["id"])) else 240.0)})
	_log(game,guild,"Набор","%s пригласил %s." % [_nick(actor),_nick(target)])
	if target_id=="player":
		game.add_event("Гильдии","%s приглашает вас в гильдию «%s»." % [_nick(actor),guild["name"]])
	return _ok({"pending":true,"message":"Герой получил приглашение и примет решение сам."})

static func accept_invite(game, actor: Dictionary, guild_id: String,settling_job_id:String="") -> Dictionary:
	if not _real_actor(game,actor):return _bad("Герой недоступен.")
	if _timed(game) and settling_job_id.is_empty():return start_scheduled_action(game,actor,"guild_join",{"guild_id":guild_id})
	if not settling_job_id.is_empty() and not _action_execution_allowed(game,actor,settling_job_id,"guild_join"):return _bad("Нет подтверждённого завершения гильдейского действия.")
	var guild: Dictionary=get_guild(game,guild_id)
	if guild.is_empty() or _active_invitation_index(game,guild,str(actor.get("id","")))<0:
		return _bad("Активное приглашение не найдено.")
	if not _can_receive_offer(game,actor,guild):return _bad("Условия приглашения больше не выполнены.")
	var admission:Dictionary=admission_status(game,actor,guild,true)
	if not admission["eligible"]:return _bad(str(admission["reason"]))
	var current:Dictionary=guild_of(game,actor)
	var deputy_changed:bool=false
	if not current.is_empty():
		# An explicit acceptance authorizes a transfer; validate the destination
		# first. No bank, treasury, XP, gear or old guild points move with it.
		var left:Dictionary=leave(game,actor,settling_job_id)
		if not left["ok"]:return left
		deputy_changed=bool(left.get("deputy_changed",false))
	var joined:Dictionary=_join(game,actor,guild)
	if deputy_changed:joined["deputy_changed"]=true
	return joined

static func decide_application(game, actor: Dictionary, applicant_id: String, accept: bool,settling_job_id:String="") -> Dictionary:
	if not _real_actor(game,actor):return _bad("Герой недоступен.")
	if _timed(game) and settling_job_id.is_empty():return start_scheduled_action(game,actor,"guild_decide_application",{"applicant_id":applicant_id,"accept":accept})
	if not settling_job_id.is_empty() and not _action_execution_allowed(game,actor,settling_job_id,"guild_decide_application"):return _bad("Нет подтверждённого завершения гильдейского действия.")
	var guild: Dictionary=guild_of(game,actor)
	if not _can_manage(guild,actor):
		return _bad("Рассматривать заявки могут глава и офицеры.")
	var i: int=_find_request(guild["applications"],applicant_id)
	if i<0:
		return _bad("Заявка уже не существует.")
	var applicant: Dictionary=_actor(game,applicant_id)
	if accept and not applicant.is_empty() and guild_of(game,applicant).is_empty():
		var admission:Dictionary=admission_status(game,applicant,guild)
		if not admission["eligible"]:return _bad(str(admission["reason"]))
		return _join(game,applicant,guild)
	guild["applications"].remove_at(i)
	_log(game,guild,"Набор","%s отклонил заявку %s." % [_nick(actor),_nick(applicant)])
	return _ok({"accepted":false,"message":"Заявка отклонена."})

static func set_rank(game, actor: Dictionary, target_id: String, rank: String,settling_job_id:String="") -> Dictionary:
	if not _real_actor(game,actor):return _bad("Герой недоступен.")
	if _timed(game) and settling_job_id.is_empty():return start_scheduled_action(game,actor,"guild_rank",{"target_id":target_id,"rank":rank})
	if not settling_job_id.is_empty() and not _action_execution_allowed(game,actor,settling_job_id,"guild_rank"):return _bad("Нет подтверждённого завершения гильдейского действия.")
	var guild: Dictionary=guild_of(game,actor)
	var target: Dictionary=_actor(game,target_id)
	if not _can_rank(guild,actor,target,rank):
		return _bad("Неверное назначение. Передать руководство может только глава.")
	var deputy_changed:bool=false
	if rank=="leader":
		deputy_changed=_clear_deputy(game,guild)
		deputy_changed=Authority.clear_offer(guild) or deputy_changed
		Tactics.member_departed(guild,str(actor["id"]),float(game.time_min))
		actor["guild_rank"]="officer"
		guild["leader_id"]=target_id
	target["guild_rank"]=rank
	_log(game,guild,"Ранги","%s получает ранг «%s»." % [_nick(target),rank_name(rank)])
	var out:Dictionary=_ok({"message":"Ранг изменён."})
	if deputy_changed:out["deputy_changed"]=true
	return out

static func _clear_activity_plan(game,guild:Dictionary)->void:
	var plan:Dictionary=guild.get("activity_plan",{})
	if plan.is_empty():return
	var key:String=str(plan.get("id",""))
	if _timed(game) and not key.is_empty():
		for aid in plan.get("reserved_ids",[])+[str(plan.get("manager_id",""))]:
			var member:Dictionary=_actor(game,str(aid))
			if not member.is_empty():World.clear_attendance_override(member,key)
	guild["activity_plan"]={}

static func _depart_activity_plan(game,guild:Dictionary,actor:Dictionary)->void:
	if not Authority.member(guild,actor):return
	var plan:Dictionary=guild.get("activity_plan",{})
	if plan.is_empty():return
	var id:String=str(actor["id"]);var key:String=str(plan.get("id",""))
	if id==str(plan.get("manager_id","")):
		# A tentative future event has no combat receipt. Never substitute a
		# new manager for another member's already promised lineup. Replan normally.
		_clear_activity_plan(game,guild)
		_log(game,guild,"Календарь","Организатор покинул состав; окно отменено без штрафов.")
	else:
		for field in ["expected_ids","reserved_ids"]:
			var ids:Array=plan.get(field,[])
			while id in ids:ids.erase(id)
			plan[field]=ids
	if _timed(game) and not key.is_empty():World.clear_attendance_override(actor,key)
	if not key.is_empty() and actor.get("last_guild_rsvp_decision")==key:actor.erase("last_guild_rsvp_decision")

static func leave(game, actor: Dictionary,settling_job_id:String="") -> Dictionary:
	if not _real_actor(game,actor):return _bad("Герой недоступен.")
	if _timed(game) and settling_job_id.is_empty():return start_scheduled_action(game,actor,"guild_leave",{})
	if not settling_job_id.is_empty() and not _action_execution_allowed(game,actor,settling_job_id,"guild_leave"):return _bad("Нет подтверждённого завершения гильдейского действия.")
	var guild: Dictionary=guild_of(game,actor)
	if guild.is_empty():
		return _bad("Вы не состоите в гильдии.")
	if not str(guild.get("pending_war","")).is_empty() or not str(guild.get("pending_raid","")).is_empty():
		return _bad("Закончите текущий групповой бой перед выходом.")
	var id: String=str(actor["id"])
	var deputy_changed:bool=false
	if _is_leader(guild,actor):
		if guild["members"].size()==1:
			if not guild["bank"].is_empty():
				return _bad("Распределите трофеи из банка перед расформированием.")
			if int(actor.get("gold",0))>Economy.MAX_BALANCE-int(guild["treasury"]):
				return _bad("Недостаточно места в кошельке для казны.")
			actor["gold"]+=int(guild["treasury"])
			guild["treasury"]=0
			_clear_activity_plan(game,guild)
			game.guilds.erase(guild)
			_membership(actor,"","",0.0)
			return _ok({"disbanded":true,"message":"Гильдия распущена; казна возвращена основателю."})
		var candidates: Array=members(game,str(guild["id"]))
		candidates.erase(actor)
		# An NPC chief cannot assign the player a titular job without
		# their own choice. Prefer the actual deputy among eligible NPCs.
		if id!="player":candidates=candidates.filter(func(a):return a.get("id")!="player")
		var roster:Array=members(game,str(guild["id"]))
		var career_ctx:Dictionary=Career.context(game,guild,roster)
		var scores:Dictionary={}
		for candidate in candidates:
			var profile_data:Dictionary=Career.profile(game,candidate,guild,roster,career_ctx)
			# Same receipt-backed merit/service as career promotion; a deposit
			# is not a leadership credential. Preserve deputy/rank precedence.
			scores[str(candidate["id"])]=float(profile_data["merit"])+minf(20.0,float(profile_data["service"])/15.0)
		candidates.sort_custom(func(a,b):
			var ra: int=role_order(guild,a)
			var rb: int=role_order(guild,b)
			if ra!=rb:return ra<rb
			var ma:float=scores[str(a["id"])];var mb:float=scores[str(b["id"])]
			if not is_equal_approx(ma,mb):return ma>mb
			var ta:float=Relations.friendship(actor,a);var tb:float=Relations.friendship(actor,b)
			if not is_equal_approx(ta,tb):return ta>tb
			return str(a["id"])<str(b["id"]))
		if candidates.is_empty():
			return _bad("Нет преемника, который может принять руководство без принуждения игрока.")
		var successor: Dictionary=candidates[0]
		deputy_changed=_clear_deputy(game,guild)
		deputy_changed=Authority.clear_offer(guild) or deputy_changed
		guild["leader_id"]=str(successor["id"])
		successor["guild_rank"]="leader"
		_log(game,guild,"Ранги","%s становится главой после ухода %s." % [_nick(successor),_nick(actor)])
	if Authority.is_deputy(guild,actor):deputy_changed=_clear_deputy(game,guild) or deputy_changed
	deputy_changed=Authority.clear_offer(guild,id) or deputy_changed
	Tactics.member_departed(guild,id,float(game.time_min))
	_depart_activity_plan(game,guild,actor)
	guild["members"].erase(id)
	_membership(actor,"","",0.0)
	_log(game,guild,"Состав","%s покинул «%s»." % [_nick(actor),guild["name"]])
	var out:Dictionary=_ok({"message":"Вы вышли из гильдии."})
	if deputy_changed:out["deputy_changed"]=true
	return out

static func kick(game,actor: Dictionary,target_id: String,settling_job_id:String="")->Dictionary:
	if not _real_actor(game,actor):return _bad("Герой недоступен.")
	if _timed(game) and settling_job_id.is_empty():return start_scheduled_action(game,actor,"guild_kick",{"target_id":target_id})
	if not settling_job_id.is_empty() and not _action_execution_allowed(game,actor,settling_job_id,"guild_kick"):return _bad("Нет подтверждённого завершения гильдейского действия.")
	var guild: Dictionary=guild_of(game,actor)
	var target: Dictionary=_actor(game,target_id)
	if not _can_kick(guild,actor,target):
		return _bad("Исключение недоступно: глава и заместитель защищены от обычного офицера.")
	if not str(guild.get("pending_war","")).is_empty() or not str(guild.get("pending_raid","")).is_empty():
		return _bad("Групповой бой ещё не завершён.")
	var deputy_changed:bool=_clear_deputy(game,guild) if Authority.is_deputy(guild,target) else false
	deputy_changed=Authority.clear_offer(guild,target_id) or deputy_changed
	Tactics.member_departed(guild,target_id,float(game.time_min))
	_depart_activity_plan(game,guild,target)
	guild["members"].erase(target_id)
	_membership(target,"","",0.0)
	_log(game,guild,"Состав","%s исключил %s из «%s»." % [_nick(actor),_nick(target),guild["name"]])
	var out:Dictionary=_ok({"message":"Участник исключён."})
	if deputy_changed:out["deputy_changed"]=true
	return out

static func contribute(game, actor: Dictionary, gold: int,settling_job_id:String="") -> Dictionary:
	if not _real_actor(game,actor):return _bad("Герой недоступен.")
	if _timed(game) and settling_job_id.is_empty():return start_scheduled_action(game,actor,"guild_contribute",{"gold":gold})
	if not settling_job_id.is_empty() and not _action_execution_allowed(game,actor,settling_job_id,"guild_contribute"):return _bad("Нет подтверждённого завершения гильдейского действия.")
	var guild: Dictionary=guild_of(game,actor)
	if guild.is_empty() or gold<=0 or int(actor.get("gold",0))<gold:
		return _bad("Нет такой суммы или гильдии.")
	if int(guild["treasury"])>Economy.MAX_BALANCE-gold:
		return _bad("Казна переполнена.")
	var before:int=int(guild["treasury"])
	actor["gold"]-=gold
	guild["treasury"]+=gold
	_treasury_entry(game,guild,"deposit",str(actor["id"]),"",gold,before)
	# A treasury deposit is reversible, so it never mints guild XP.
	_contrib(actor,gold)
	actor["guild_gold_contrib"] = mini(Economy.MAX_BALANCE,int(actor.get("guild_gold_contrib",0))+gold)
	_log(game,guild,"Казна","%s внёс %d золота." % [_nick(actor),gold])
	return _ok({"gold":gold,"message":"Вклад принят."})

static func invest(game,actor: Dictionary,amount: int,settling_job_id:String="")->Dictionary:
	if not _real_actor(game,actor):return _bad("Герой недоступен.")
	if _timed(game) and settling_job_id.is_empty():return start_scheduled_action(game,actor,"guild_invest",{"amount":amount})
	if not settling_job_id.is_empty() and not _action_execution_allowed(game,actor,settling_job_id,"guild_invest"):return _bad("Нет подтверждённого завершения гильдейского действия.")
	var guild: Dictionary=guild_of(game,actor)
	if not leader_operations(guild,actor):
		return _bad("Развитие гильдии оплачивает глава или заместитель.")
	if amount<100 or amount>5000 or int(guild["treasury"])<amount:
		return _bad("Вложение от 100 до 5000 золота из наличной казны.")
	if int(guild["level"])>=MAX_GUILD_LEVEL:
		return _bad("Достигнут максимальный уровень гильдии.")
	# Unlike a deposit, development consumes gold permanently. It cannot be
	# withdrawn or cycled to create XP twice.
	var before:int=int(guild["treasury"])
	guild["treasury"]-=amount
	_treasury_entry(game,guild,"investment",str(actor["id"]),"",amount,before)
	guild["investment_total"]=mini(Economy.MAX_BALANCE,int(guild.get("investment_total",0))+amount)
	var earned: int=maxi(1,floori(float(amount)/8.0))
	_guild_xp(game,guild,earned)
	_log(game,guild,"Развитие","%s вложил %d золота из казны в развитие: +%d опыта гильдии." % [_nick(actor),amount,earned])
	return _ok({"spent":amount,"guild_xp":earned,"message":"Гильдия получила опыт за реальное вложение."})

static func grant_treasury(game, actor: Dictionary, target_id: String, gold: int,settling_job_id:String="") -> Dictionary:
	if not _real_actor(game,actor):return _bad("Герой недоступен.")
	if _timed(game) and settling_job_id.is_empty():return start_scheduled_action(game,actor,"guild_grant_treasury",{"target_id":target_id,"gold":gold})
	if not settling_job_id.is_empty() and not _action_execution_allowed(game,actor,settling_job_id,"guild_grant_treasury"):return _bad("Нет подтверждённого завершения гильдейского действия.")
	var guild: Dictionary=guild_of(game,actor)
	var target: Dictionary=_actor(game,target_id)
	if not leader_operations(guild,actor):
		return _bad("Казной распоряжается глава или заместитель.")
	if target.is_empty() or guild_of(game,target)!=guild or gold<=0 or int(guild["treasury"])<gold or int(target.get("gold",0))>Economy.MAX_BALANCE-gold:
		return _bad("Некорректная выдача золота.")
	var before:int=int(guild["treasury"])
	var own_deposit:int=int(target.get("guild_gold_contrib",0))
	guild["treasury"]-=gold
	target["gold"]+=gold
	var self_withdraw:bool=str(actor["id"])==str(target["id"])
	var receipt:String=_treasury_entry(game,guild,"withdrawal" if self_withdraw else "grant",str(actor["id"]),target_id,gold,before)
	if self_withdraw and gold-own_deposit>=100 and (gold>=roundi(float(before)*0.28) or int(guild["treasury"])<300):
		var roster:Array=members(game,str(guild["id"]))
		var ctx:Dictionary=Career.context(game,guild,roster)
		var productive:Array=[]
		for member in roster:
			if str(member["id"])==str(actor["id"]):continue
			var career_data:Dictionary=Career.profile(game,member,guild,roster,ctx)
			if int(career_data["service"])>=40 and int(career_data["guild_battles"])>=1 and int(career_data["components"]["gear"])<85:
				productive.append({"actor":member,"merit":float(career_data["merit"])+minf(20.0,float(career_data["service"])/10.0)})
		productive.sort_custom(func(a,b):return float(a["merit"])>float(b["merit"]))
		for i in mini(2,productive.size()):Relations.record_treasury_abuse(game,guild,actor,productive[i]["actor"],receipt,gold-own_deposit,before)
	var reversed:int=mini(gold,own_deposit)
	target["guild_gold_contrib"]=int(target.get("guild_gold_contrib",0))-reversed
	target["guild_contrib"]=maxi(0,int(target.get("guild_contrib",0))-reversed)
	Relations.record_loot_compensation(game,guild,actor,target,gold)
	_log(game,guild,"Казна","%s выдал %s %d золота из казны." % [_nick(actor),_nick(target),gold])
	return _ok({"gold":gold,"message":"Золото выдано."})

static func _bank_owner(guild: Dictionary) -> Dictionary:
	return {"id":guild["id"],"inventory":guild["bank"],"item_seq":int(guild.get("item_seq",0)),"reward_receipts":guild.get("reward_receipts",{})}

static func loot_policy_name(policy:String)->String:
	return str({"need_contribution":"Потребность, вклад и заслуженный ранг","need":"Приоритет потребности","contribution":"Приоритет вклада","leader_share":"Потребность и вклад + доля главы"}.get(policy,"Потребность и вклад"))

static func set_loot_policy(game,actor:Dictionary,policy:String,settling_job_id:String="")->Dictionary:
	if not _real_actor(game,actor):return _bad("Герой недоступен.")
	if _timed(game) and settling_job_id.is_empty():return start_scheduled_action(game,actor,"guild_loot_policy",{"policy":policy})
	if not settling_job_id.is_empty() and not _action_execution_allowed(game,actor,settling_job_id,"guild_loot_policy"):return _bad("Нет подтверждённого завершения гильдейского действия.")
	var guild:Dictionary=guild_of(game,actor)
	if not leader_operations(guild,actor) or not policy in ["need_contribution","need","contribution","leader_share"]:return _bad("Политику трофеев задаёт глава или заместитель.")
	if not str(guild.get("pending_raid","" )).is_empty() or not str(guild.get("pending_war","" )).is_empty():return _bad("Правило нельзя менять посреди группового боя.")
	guild["loot_policy"]=policy
	_log(game,guild,"Трофеи","Объявлено правило трофеев: %s."%loot_policy_name(policy))
	return _ok({"message":"Правило трофеев обновлено."})

static func loot_candidates(game,guild_id:String,item_id:String,settling_job_id:String="")->Array:
	var guild:Dictionary=get_guild(game,guild_id)
	if guild.is_empty():return []
	var item:Dictionary={}
	for candidate in guild.get("bank",[]):
		if str(candidate.get("id",""))==item_id:item=candidate;break
	if item.is_empty():return []
	# The allocator was available when its own one-second action was
	# reserved. During this exact authenticated settlement, that active lock
	# must not erase its real score; every other lock remains authoritative.
	var allocator_id:String=""
	if _timed(game) and not settling_job_id.is_empty():
		var job:Dictionary=Scheduler.job(game,settling_job_id)
		var ctx:Dictionary=job.get("context",{})
		var id:String=str(ctx.get("actor_id",""))
		var distributor:Dictionary=_actor(game,id)
		if not distributor.is_empty() and guild_of(game,distributor)==guild and ctx.get("args",{}).get("item_id")==item_id and job.get("real_ids")==[id] and _action_execution_allowed(game,distributor,settling_job_id,"guild_allocate_loot") and Scheduler.active_busy(game,id) and Scheduler.busy_job(game,id)==settling_job_id:
			allocator_id=id
	var c:Dictionary=item.get("guild_contributors",{})
	var total:float=0.0
	for value in c.values():total+=Career.combat_value(value)
	# A raid captures the policy at earning time. Changing policy later cannot
	# make an old allocation retrospectively fair or unfair.
	var policy:String=str(item.get("guild_loot_policy",guild.get("loot_policy","need_contribution")))
	var rows:Array=[]
	for id in c:
		var a:Dictionary=_actor(game,str(id))
		if a.is_empty():continue
		var member:bool=guild_of(game,a)==guild
		var eligible:bool=member and Economy.can_equip_item(a,item) and Career.combat_value(c[id])>0.0
		var busy:bool=(game.has_method("actor_in_manual_battle") and game.actor_in_manual_battle(str(id))) or (_timed(game) and (Scheduler.is_defense_busy(game,str(id)) or (Scheduler.active_busy(game,str(id)) and str(id)!=allocator_id)))
		var absent:bool=str(id)=="player" and (game.offline_catchup_active or game.player_resting)
		var available:bool=eligible and not busy and not absent
		var value:float=0.0;var need:float=0.0
		var share:float=Career.combat_value(c[id])/maxf(1.0,total)
		var service:int=maxi(0,int(a.get("guild_contrib",0))-int(a.get("guild_gold_contrib",0)))
		if eligible:
			var cls:String=str(a.get("class_id","warrior"))
			var current:Dictionary=a.get("equipment",{}).get(str(item.get("slot","")),{})
			var gain:float=float(Economy.compare_items(a,item).get("score_delta",0.0))
			need=clampf(gain/maxf(1.0,Economy.item_score(current,cls)),-0.5,2.0)
			match policy:
				"need":value=maxf(0.0,need)*2.0+share*0.35
				"contribution":value=share*2.4+maxf(0.0,need)*0.35
				"leader_share":value=maxf(0.0,need)*1.35+share*1.75+minf(0.18,float(service)/1000.0)+(0.25 if str(id)==str(guild["leader_id"]) else 0.0)
				_:value=maxf(0.0,need)*1.35+share*1.75+minf(0.18,float(service)/1000.0)+(0.07 if _rank(a)=="veteran" and need>0.0 else 0.0)
		var reason:String=""
		if not member:reason="Вне гильдии"
		elif not Economy.can_equip_item(a,item):reason=Economy.equip_rejection(a,item)
		elif Career.combat_value(c[id])<=0.0:reason="Нет подтверждённого вклада в этот бой"
		elif busy or absent:reason="Участник сейчас недоступен"
		rows.append({"actor_id":str(id),"nick":_nick(a),"eligible":eligible,"available":available,"need":need,"contribution":share,"service":service,"score":value,"policy":policy,"reason":reason})
	rows.sort_custom(func(x,y):
		if bool(x["available"])!=bool(y["available"]):return bool(x["available"])
		if not is_equal_approx(float(x["score"]),float(y["score"])):return float(x["score"])>float(y["score"])
		return str(x["actor_id"])<str(y["actor_id"]))
	return rows

static func allocate_loot(game, actor: Dictionary, item_id: String, target_id: String,settling_job_id:String="") -> Dictionary:
	if not _real_actor(game,actor):return _bad("Герой недоступен.")
	if _timed(game) and settling_job_id.is_empty():return start_scheduled_action(game,actor,"guild_allocate_loot",{"item_id":item_id,"target_id":target_id})
	if not settling_job_id.is_empty() and not _action_execution_allowed(game,actor,settling_job_id,"guild_allocate_loot"):return _bad("Нет подтверждённого завершения гильдейского действия.")
	var guild: Dictionary=guild_of(game,actor)
	var target: Dictionary=_actor(game,target_id)
	if not leader_operations(guild,actor):
		return _bad("Трофеи распределяет глава или заместитель.")
	if target.is_empty() or guild_of(game,target)!=guild:
		return _bad("Получатель не состоит в гильдии.")
	var considered:Array=loot_candidates(game,str(guild["id"]),item_id,settling_job_id)
	var owner: Dictionary=_bank_owner(guild)
	var moved: Dictionary=Economy.transfer_owned_item(owner,target,item_id)
	if not bool(moved.get("ok",false)):
		return moved
	guild["bank"]=owner["inventory"]
	var item: Dictionary=moved["item"]
	Relations.record_loot_decision(game,guild,actor,target,item,considered)
	_log(game,guild,"Трофеи","%s передал %s предмет «%s»." % [_nick(actor),_nick(target),item.get("name","Предмет")],int(item.get("rarity",0))>=4)
	game.notify_reward(target,{"items":[item]})
	if not _human_actor(game,target_id):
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
		if not _timed(game):Economy.quick_equip(target)
	return _ok({"item":item,"items":[item],"message":"Трофей передан."})

static func _npc_manager(game, guild: Dictionary) -> Dictionary:
	var leader: Dictionary=_actor(game,str(guild["leader_id"]))
	if not leader.is_empty() and not _human_actor(game,str(leader["id"])) and bool(leader.get("online",false)) and not _actor_busy(game,leader):
		return leader
	var deputy:Dictionary=_actor(game,str(guild.get("deputy_id","")))
	if Authority.is_deputy(guild,deputy) and not _human_actor(game,str(deputy["id"])) and bool(deputy.get("online",false)) and not _actor_busy(game,deputy):
		return deputy
	for a in members(game,str(guild["id"])):
		if not _human_actor(game,str(a["id"])) and _rank(a)=="officer" and bool(a.get("online",false)) and not _actor_busy(game,a):
			return a
	return {}

static func _available(game, actor: Dictionary, min_level: int, energy: int, allow_human: bool) -> bool:
	if actor.is_empty() or int(actor.get("level",1))<min_level or game.energy_of(actor)-_team_energy(game,actor)<energy or _actor_busy(game,actor):
		return false
	if _timed(game) and game.has_method("activity_physiology_enabled") and game.activity_physiology_enabled() and not Scheduler.physiology_view(game,str(actor["id"])).get("can_active",true):return false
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

# deny_ids is evaluated before ranking/truncation, never after creating a
# potentially incomplete roster. Other callers retain their existing policy.
static func _team(game, guild: Dictionary, initiator: Dictionary, preferred: Array, minimum: int, maximum: int, min_level: int, energy: int, allow_human: bool, deny_ids:Array=[]) -> Array:
	var result: Array=[]
	var ids: Dictionary={}
	if not initiator.is_empty():
		if str(initiator.get("id","")) in deny_ids or not _available(game,initiator,min_level,energy,allow_human):
			return []
		result.append(initiator)
		ids[str(initiator["id"])]=true
	if not preferred.is_empty():
		for actor_id in preferred:
			var id: String=str(actor_id)
			if ids.has(id):
				continue
			var a: Dictionary=_actor(game,id)
			if id in deny_ids or a.is_empty() or guild_of(game,a)!=guild or not _available(game,a,min_level,energy,allow_human):
				return []
			ids[id]=true
			result.append(a)
		if result.size()<minimum or result.size()>maximum:
			return []
		return result
	var eligible:Array=[]
	for a in members(game,str(guild["id"])):
		if ids.has(str(a["id"])) or str(a["id"]) in deny_ids or not _available(game,a,min_level,energy,allow_human):
			continue
		eligible.append(a)
	result=_ranked_roster(game,eligible,result,maximum)
	return result if result.size()>=minimum else []

# Same read-only quality/role policy for ordinary guild and tournament
# rosters. Caller supplies already validated eligible distinct real members;
# deterministic ties retain the original guild roster order, not actor ID.
static func _ranked_roster(game,eligible:Array,initial:Array,maximum:int)->Array:
	var result:Array=initial.duplicate()
	var candidates:Array=[]
	for a in eligible:
		var evidence_data:Dictionary=Career.evidence(a,float(game.time_min))
		var proven:float=0.16*float(evidence_data["skill"])+0.20*float(evidence_data["team"])+0.14*float(evidence_data["reliability"])
		var score:float=float(Combat.power(a))*(1.0+0.03*float(4-maxi(0,RANKS.find(_rank(a))))+proven)
		candidates.append({"actor":a,"score":score})
	# Prefer complementary real classes at comparable power. A heavy melee
	# fighter fills an offensive role distinct from the tank; no forced quotas.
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
	return result

static func _ids(team: Array) -> Array:
	var result: Array=[]
	for a in team:
		result.append(str(a["id"]))
	return result

static func _reward_fighter(game, actor: Dictionary, gold: int, xp: int, activity_kind: String="",receipt_id: String="",rng:RandomNumberGenerator=null) -> Dictionary:
	var reward: Dictionary=Economy.grant_rewards(actor,gold,xp,{},rng if rng!=null else game.rng)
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

static func _raid_reward_bank(game, guild: Dictionary, cfg: Dictionary, contribution: Dictionary,rng:RandomNumberGenerator=null,loot_policy:String="") -> Array:
	var generated: Array=[]
	var owner: Dictionary=_bank_owner(guild)
	for i in range(int(cfg["loot_count"])):
		var item: Dictionary=Economy.generate_item(int(cfg["loot_tier"]),cfg["loot_weights"],rng if rng!=null else game.rng,"Рейд · "+str(cfg["name"]),"","",str(cfg.get("set_family","raid")),float(cfg.get("set_chance",0.0)))
		item["guild_raid_id"]=int(cfg["id"])
		item["guild_source"]=str(guild["id"])
		item["guild_loot_policy"]=loot_policy if not loot_policy.is_empty() else str(guild.get("loot_policy","need_contribution"))
		item["guild_contributors"]=_summary_contributions(contribution)
		var receipt: String="%s:raid:%d:%d" % [guild["id"],guild["raid_count"],i]
		var assignment: Dictionary=Economy.assign_reward_item(owner,item,receipt)
		if bool(assignment.get("ok",false)):
			generated.append(item)
	guild["bank"]=owner["inventory"]
	guild["item_seq"]=owner["item_seq"]
	guild["reward_receipts"]=owner.get("reward_receipts",{})
	return generated

static func _prepare_raid(game, actor: Dictionary, raid_id: int, member_ids: Array,attend_human:bool=false,plan_only:bool=false) -> Dictionary:
	if not _real_actor(game,actor):return _bad("Герой недоступен.")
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
	var human: bool=str(actor["id"])=="player" or attend_human
	var denied:Array=_team_window_denied(game,guild,float(game.time_min))
	if str(actor["id"]) in denied:return _bad("Сначала завершите подтверждённое окно команды.")
	var team: Array=_team(game,guild,actor,member_ids,int(cfg["min_members"]),int(cfg["max_members"]),int(cfg["min_level"]),int(cfg["energy"]),human,denied)
	if team.is_empty():
		return _bad("Нужны %d–%d онлайн-бойцов от %d уровня с энергией %d." % [cfg["min_members"],cfg["max_members"],cfg["min_level"],cfg["energy"]])
	# Group members all enter the actual arena simultaneously, so each reserves
	# energy now, even if an opponent defeats one before their first action.
	for a in team:
		if game.energy_of(a)<int(cfg["energy"]):return _bad("Участнику не хватает энергии.")
	var nonce:String="%s:raid:%d"%[guild["id"],int(guild["raid_count"])+1]
	if not plan_only:
		for a in team:game._consume_energy(a,"guild_raid")
		nonce+=":%08x"%game.rng.randi()
		guild["pending_raid"]=nonce
		guild["next_raid_at"]=float(game.time_min)+float(cfg["cooldown"])
	var boss: Dictionary=Combat.raid_boss(cfg)
	var context: Dictionary={"kind":"guild_raid","nonce":nonce,"guild_id":guild["id"],"actor_id":actor["id"],"raid_id":raid_id,"title":"Рейд · "+str(cfg["name"]),"participants":_ids(team),"reserved_energy":int(cfg["energy"]),"left_ids":_ids(team),"right_ids":[str(boss["id"])],"started_at":float(game.time_min)}
	if plan_only:context["loot_policy"]=str(guild.get("loot_policy","need_contribution"))
	return _ok({"context":context,"left":team,"right":[boss]})

static func raid(game,actor: Dictionary,raid_id: int,member_ids: Array=[],attend_human:bool=false)->Dictionary:
	if _timed(game):return start_scheduled(game,actor,"guild_raid",{"raid_id":raid_id,"member_ids":member_ids,"attend_human":attend_human})
	var prepared: Dictionary=_prepare_raid(game,actor,raid_id,member_ids,attend_human)
	if not bool(prepared["ok"]):return prepared
	var human: bool=str(actor["id"])=="player" or attend_human
	var result: Dictionary=Combat.raid_fight(prepared["left"],prepared["right"][0],game.rng,human)
	return finish_manual(game,prepared["context"],result)

static func begin_manual_raid(game,actor: Dictionary,raid_id: int,member_ids: Array=[])->Dictionary:
	if _timed(game):return start_scheduled(game,actor,"guild_raid",{"raid_id":raid_id,"member_ids":member_ids},true)
	var prepared: Dictionary=_prepare_raid(game,actor,raid_id,member_ids)
	if not bool(prepared["ok"]):return prepared
	var rng:=RandomNumberGenerator.new()
	rng.seed=game.rng.randi()
	var session: Dictionary=Combat.begin_battle(prepared["left"],prepared["right"],rng,[str(actor["id"])],true,"raid")
	return _ok({"context":prepared["context"],"session":session})

static func _finish_raid(game,context: Dictionary,result: Dictionary,reward_rng:RandomNumberGenerator=null)->Dictionary:
	var guild: Dictionary=get_guild(game,str(context["guild_id"]))
	var actor: Dictionary=_actor(game,str(context["actor_id"]))
	var raid_id: int=int(context["raid_id"])
	var cfg: Dictionary=RAIDS[raid_id]
	guild["pending_raid"]=""
	guild.erase("pending_activity");guild.erase("pending_activity_digest")
	guild["last_raid_receipt"]=str(context["nonce"])
	var team: Array=[]
	for id in context["left_ids"]:
		var a: Dictionary=_actor(game,str(id))
		if not a.is_empty():team.append(a)
	var won: bool=bool(result["won"])
	var c: Dictionary=result["contributions"]
	var rewards: Dictionary={}
	var fought: Array=[]
	var total_utility:float=0.0
	for member in team:total_utility+=Career.combat_value(c.get(str(member["id"]),{}))
	for a in team:
		var id: String=str(a["id"])
		if not c.has(id):continue
		fought.append(id)
		var utility:float=Career.combat_value(c[id])
		var points:int=maxi(0,roundi(utility/maxf(1.0,total_utility)*120.0))
		if utility>0.0 and not bool(result.get("forfeit",false)):_contrib(a,points+(20 if won else 0))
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
			rewards[id]=_reward_fighter(game,a,int(cfg["gold"]),int(cfg["xp"]),"raid",str(context["nonce"]),reward_rng)
	guild["raid_count"]+=1
	guild["next_raid_at"]=maxf(float(guild["next_raid_at"]),float(game.time_min)+float(cfg["cooldown"]))
	var generated: Array=[]
	if won:
		guild["raid_wins"]+=1
		var before_treasury:int=int(guild["treasury"])
		var credited:int=_credit_treasury(guild,int(cfg["treasury"]))
		if credited>0:_treasury_entry(game,guild,"raid_reward","","",credited,before_treasury,str(context["nonce"]))
		_guild_xp(game,guild,int(cfg["guild_xp"]))
		generated=_raid_reward_bank(game,guild,cfg,c,reward_rng,str(context.get("loot_policy","")))
	var text: String="«%s»: рейд «%s» — %s. Босс %d/%d HP; бойцов %d, трофеев %d." % [guild["name"],cfg["name"],"победа" if won else "поражение",result["boss_hp"],result["boss_max_hp"],fought.size(),generated.size()]
	var record: Dictionary={"time":float(game.time_min),"raid_id":raid_id,"title":cfg["name"],"won":won,"participants":fought,"contributions":_summary_contributions(c),"boss_hp":result["boss_hp"],"boss_max_hp":result["boss_max_hp"],"loot_count":generated.size(),"summary":text}
	guild["last_raid"]=record
	record["scoreboard"]=result.get("scoreboard",[])
	record["mvp"]=result.get("mvp",{})
	if not bool(result.get("forfeit",false)):
		Relations.record_party(game,team,won,"Рейд гильдии",str(context["nonce"]),Relations.initial_levels(result))
	_log(game,guild,"Рейд",text,true)
	# If the real leader is an online NPC, allocate earned items using real needs.
	var chief: Dictionary=_actor(game,str(guild["leader_id"]))
	if not _timed(game) and won and not chief.is_empty() and chief["id"]!="player" and bool(chief.get("online",false)):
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

static func _prepare_war(game,actor:Dictionary,target_guild_id:String,member_ids:Array,mass:bool=false,attend_human:bool=false,plan_only:bool=false,tournament_enemy_ids:Variant=null)->Dictionary:
	if not _real_actor(game,actor):return _bad("Герой недоступен.")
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
	var human:bool=str(actor["id"])=="player" or attend_human
	var minimum:int=30 if mass else 3
	var maximum:int=30 if mass else 5
	var min_level:int=20 if mass else 1
	var energy:int=25 if mass else 15
	var exact:bool=tournament_enemy_ids is Array
	var now:float=float(game.time_min)
	# A sealed tournament owns its explicit opposing lineup. Otherwise a
	# new war cannot commandeer a rival's already scheduled nearby event.
	if not exact and _rival_window_conflict(enemy,now,now):return _bad("У соперника назначено другое ближайшее окно гильдии.")
	var deny_left:Array=_team_window_denied(game,guild,now)
	var deny_right:Array=_team_window_denied(game,enemy,now)
	if str(actor["id"]) in deny_left:return _bad("Сначала завершите подтверждённое окно команды.")
	var right:Array=_team(game,enemy,{},tournament_enemy_ids if exact else [],maximum if exact else minimum,maximum,min_level,energy,exact and attend_human,deny_right)
	if right.is_empty():
		return _bad("У противника нет 30 готовых онлайн-бойцов ур.20+ с энергией 25." if mass else "У противника недостаточно онлайн-бойцов с энергией.")
	var left:Array=_team(game,guild,actor,member_ids,maximum if exact else minimum,right.size(),min_level,energy,human,deny_left)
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
	var count_key:String="mass_war_count" if mass else "war_count"
	var nonce:String="%s:%s:%d"%[guild["id"],kind,int(guild.get(count_key,0))+1]
	if not plan_only:
		for a in left+right:game._consume_energy(a,kind)
		nonce+=":%08x"%game.rng.randi()
		for g in [guild,enemy]:
			g["pending_war"]=nonce
			g[cooldown_key]=float(game.time_min)+cooldown
	var title:String="Война 30×30 · " if mass else "Война гильдий · "
	var context:Dictionary={"kind":kind,"mass_mode":mass,"nonce":nonce,"guild_id":guild["id"],"enemy_guild_id":enemy["id"],"actor_id":actor["id"],"title":title+str(enemy["name"]),
		"participants":_ids(left),"reserved_energy":energy,"left_ids":_ids(left),"right_ids":_ids(right),"started_at":float(game.time_min)}
	return _ok({"context":context,"left":left,"right":right})

static func war(game,actor:Dictionary,target_guild_id:String,member_ids:Array=[],attend_human:bool=false)->Dictionary:
	if _timed(game):return start_scheduled(game,actor,"guild_war",{"target_guild_id":target_guild_id,"member_ids":member_ids,"attend_human":attend_human})
	var prepared:Dictionary=_prepare_war(game,actor,target_guild_id,member_ids,false,attend_human)
	if not bool(prepared["ok"]):return prepared
	var result:Dictionary=Combat.team_fight(prepared["left"],prepared["right"],game.rng,str(actor["id"])=="player" or attend_human)
	return finish_manual(game,prepared["context"],result)

static func mass_war(game,actor:Dictionary,target_guild_id:String,member_ids:Array=[],attend_human:bool=false)->Dictionary:
	if _timed(game):return start_scheduled(game,actor,"guild_mass_war",{"target_guild_id":target_guild_id,"member_ids":member_ids,"attend_human":attend_human})
	var prepared:Dictionary=_prepare_war(game,actor,target_guild_id,member_ids,true,attend_human)
	if not bool(prepared["ok"]):return prepared
	var result:Dictionary=Combat.team_fight(prepared["left"],prepared["right"],game.rng,str(actor["id"])=="player" or attend_human)
	return finish_manual(game,prepared["context"],result)

static func _begin_manual_war(game,actor:Dictionary,target_guild_id:String,member_ids:Array,mass:bool)->Dictionary:
	if _timed(game):return start_scheduled(game,actor,"guild_mass_war" if mass else "guild_war",{"target_guild_id":target_guild_id,"member_ids":member_ids},true)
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

static func _finish_war(game,context: Dictionary,result: Dictionary,reward_rng:RandomNumberGenerator=null)->Dictionary:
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
		g.erase("pending_activity");g.erase("pending_activity_digest")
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
		var side_utility:float=0.0
		for member in participants:side_utility+=Career.combat_value(c.get(str(member["id"]),{}))
		for a in participants:
			var id: String=str(a["id"])
			if not c.has(id):continue
			(left_fought if side==0 else right_fought).append(id)
			var utility:float=Career.combat_value(c[id])
			var pts:int=maxi(0,roundi(utility/maxf(1.0,side_utility)*float(participants.size())*14.0))
			if utility>0.0 and not bool(result.get("forfeit",false)):_contrib(a,pts+(15 if side_won else 5))
			var lv: int=int(a["level"])
			if side_won or not bool(result.get("forfeit",false)):
				var gold:int=(55+lv*7) if side_won else (12+lv*2)
				var xp:int=(42+lv*5) if side_won else (10+lv)
				if mass:gold=roundi(float(gold)*1.8);xp=roundi(float(xp)*1.8)
				fighter_rewards[id]=_reward_fighter(game,a,gold,xp,"war" if side_won else "",str(context["nonce"]),reward_rng)
	var winner: Dictionary=guild if won else enemy
	var loser: Dictionary=enemy if won else guild
	var guild_multiplier:int=4 if mass else 1
	var before_treasury:int=int(winner["treasury"])
	var credited:int=_credit_treasury(winner,(140+int(winner["level"])*15)*guild_multiplier)
	if credited>0:_treasury_entry(game,winner,"war_reward","","",credited,before_treasury,str(context["nonce"]))
	_guild_xp(game,winner,(95+int(winner["level"])*10)*guild_multiplier)
	if not bool(result.get("forfeit",false)):_guild_xp(game,loser,25*guild_multiplier)
	for g in [guild,enemy]:
		g[count_key]=int(g.get(count_key,0))+1
		g[cooldown_key]=maxf(float(g.get(cooldown_key,0.0)),float(game.time_min)+(360.0 if mass else 65.0))
	if not bool(result.get("forfeit",false)):
		Relations.record_party(game,left,won,"Война 30×30" if mass else "Война гильдий",str(context["nonce"])+":left",Relations.initial_levels(result))
		Relations.record_party(game,right,not won,"Война 30×30" if mass else "Война гильдий",str(context["nonce"])+":right",Relations.initial_levels(result))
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

# Settlement receives genuine engine output. Reject contradictory or partial
# receipts before mutating guild, career, treasury, actors or consuming the nonce.
# Direct module battle callers have no Game.manual_pending; for them validate
# the result itself. A reserved Game manual battle additionally requires the
# exact result of its completed, persisted session.
static func _result_consistent(context:Dictionary,result:Dictionary)->bool:
	var winner:Variant=result.get("winner")
	var won:Variant=result.get("won")
	var forfeited:Variant=result.get("forfeit")
	var reason:String=str(result.get("reason",""))
	if not winner is int or not winner in [0,1] or not won is bool or won!=(winner==0):return false
	if not forfeited is bool or not reason in ["knockout","decision","forfeit"] or forfeited!=(reason=="forfeit"):return false
	var kind:String=str(context.get("kind",""))
	var raid:bool=kind=="guild_raid"
	if not kind in ["guild_raid","guild_war","guild_mass_war"]:return false
	var left:Variant=context.get("left_ids")
	var right:Variant=context.get("right_ids")
	if not left is Array or not right is Array or left.is_empty() or right.is_empty():return false
	if raid:
		var raid_id:Variant=context.get("raid_id")
		if not raid_id is int or raid_id<0 or raid_id>=RAIDS.size() or right!=["raid_%s"%raid_id]:return false
	elif bool(context.get("mass_mode",false))!=(kind=="guild_mass_war"):return false
	var ids:Array=left+right
	var initial:Variant=result.get("initial_units")
	var units:Variant=result.get("units")
	var reports:Variant=result.get("contributions")
	var board:Variant=result.get("scoreboard")
	if not initial is Array or not units is Array or not reports is Dictionary or not board is Array:return false
	if initial.size()!=ids.size() or units.size()!=ids.size() or reports.size()!=ids.size() or board.size()!=ids.size():return false
	if result.get("left_size")!=left.size() or result.get("right_size")!=right.size():return false
	var hp:Array[int]=[0,0]
	var max_hp:Array[int]=[0,0]
	var seen:Dictionary={}
	for i in ids.size():
		var id:String=str(ids[i])
		var side:int=0 if i<left.size() else 1
		if id.is_empty() or seen.has(id):return false
		seen[id]=true
		var first:Variant=initial[i]
		var last:Variant=units[i]
		var row:Variant=reports.get(id)
		if not first is Dictionary or not last is Dictionary or not row is Dictionary:return false
		for unit in [first,last,row]:
			if str(unit.get("id",""))!=id or unit.get("index")!=i or unit.get("side")!=side:return false
		if board[i]!=row or last.get("report")!=row:return false
		var remaining:Variant=last.get("hp")
		var capacity:Variant=last.get("max_hp")
		if not remaining is int or not capacity is int or capacity<1 or remaining<0 or remaining>capacity:return false
		if first.get("max_hp")!=capacity or row.get("final_hp")!=remaining or row.get("max_hp")!=capacity:return false
		if row.get("wins")!=(1 if side==winner else 0) or row.get("losses")!=(0 if side==winner else 1):return false
		hp[side]+=remaining
		max_hp[side]+=capacity
	if result.get("a_hp")!=hp[0] or result.get("b_hp")!=hp[1] or result.get("a_max_hp")!=max_hp[0] or result.get("b_max_hp")!=max_hp[1]:return false
	if raid and (result.get("boss_hp")!=hp[1] or result.get("boss_max_hp")!=max_hp[1]):return false
	if reason=="knockout":return winner==(1 if hp[0]==0 else (0 if hp[1]==0 else -1))
	if hp[0]<=0 or hp[1]<=0:return false
	if forfeited or raid:return winner==1
	var left_ratio:float=float(hp[0])/float(max_hp[0])
	var right_ratio:float=float(hp[1])/float(max_hp[1])
	return is_equal_approx(left_ratio,right_ratio) or winner==(0 if left_ratio>right_ratio else 1)

static func finish_manual(game,context: Dictionary,result: Dictionary)->Dictionary:
	return _settle_combat(game,context,result)

static func _settle_combat(game,context:Dictionary,result:Dictionary,job_id:String="",reward_seed:int=-1,legacy:bool=false)->Dictionary:
	if not bool(result.get("ok",false)) or str(context.get("nonce","")).is_empty() or not _result_consistent(context,result):
		return _bad("Результат не соответствует завершённому гильдейскому бою.")
	# Legacy/direct Game manual calls must use the exact completed persisted
	# session, not a forged/copy-forfeited result. A canonical job already
	# validates its exact engine result and context digest inside
	# settle_scheduled; it may have a separate presentation manual journal.
	if job_id.is_empty():
		var pending:Dictionary=game.manual_pending
		if not pending.is_empty() and str(pending.get("context",{}).get("nonce",""))==str(context["nonce"]):
			if pending.get("context",{})!=context:return _bad("Контекст ручного боя не совпадает.")
			var recorded:Dictionary=Combat.battle_result(pending.get("session",{}))
			if recorded.is_empty() or recorded!=result:return _bad("Результат не соответствует завершённому бою движка.")
	var guild: Dictionary=get_guild(game,str(context.get("guild_id","")))
	if guild.is_empty():return _bad("Гильдия боя не найдена.")
	var rng:RandomNumberGenerator=null
	if not job_id.is_empty() and not legacy:
		if (guild.get("pending_activity","")!=job_id or guild.get("pending_activity_digest")!=Worker.digest(context)):return _bad("Нет канонической блокировки гильдии.")
		rng=RandomNumberGenerator.new();rng.seed=reward_seed
	elif not str(guild.get("pending_activity","")).is_empty():return _bad("Канонический бой завершается только по расписанию.")
	# Validate against exactly the reserved real roster, not a reconstructed result.
	var actual_left: Array=[]
	var actual_right: Array=[]
	for row in result.get("initial_units",[]):
		(actual_left if int(row.get("side",-1))==0 else actual_right).append(str(row.get("id","")))
	if actual_left!=context.get("left_ids",[]) or actual_right!=context.get("right_ids",[]):
		return _bad("Состав завершённого боя не соответствует зарезервированному.")
	var roster:Dictionary={}
	for i in actual_left.size():
		var id:String=str(actual_left[i]);var a:Dictionary=_actor(game,id);var c:Variant=result.get("contributions",{}).get(id)
		if a.is_empty() or guild_of(game,a)!=guild or roster.has(id) or not c is Dictionary or str(c.get("id",""))!=id or int(c.get("side",-1))!=0:return _bad("Неверный участник гильдии.")
		roster[id]=true
	var kind: String=str(context.get("kind",""))
	var nonce: String=str(context["nonce"])
	if kind=="guild_raid":
		if str(guild.get("pending_raid",""))!=nonce:return _bad("Результат рейда уже учтён.")
		if int(context.get("raid_id",-1))<0 or int(context.get("raid_id",-1))>=RAIDS.size():return _bad("Неизвестный рейд.")
		return _finish_raid(game,context,result,rng)
	if kind in ["guild_war","guild_mass_war"]:
		var enemy: Dictionary=get_guild(game,str(context.get("enemy_guild_id","")))
		if enemy.is_empty() or str(guild.get("pending_war",""))!=nonce or str(enemy.get("pending_war",""))!=nonce:
			return _bad("Результат войны уже учтён.")
		if not job_id.is_empty() and not legacy and (str(enemy.get("pending_activity",""))!=job_id or enemy.get("pending_activity_digest")!=Worker.digest(context)):return _bad("Нет канонической блокировки противника.")
		for id in actual_right:
			var a:Dictionary=_actor(game,str(id));var c:Variant=result.get("contributions",{}).get(id)
			if a.is_empty() or guild_of(game,a)!=enemy or roster.has(id) or not c is Dictionary or str(c.get("id",""))!=id or int(c.get("side",-1))!=1:return _bad("Неверный противник гильдии.")
			roster[id]=true
		return _finish_war(game,context,result,rng)
	return _bad("Неизвестный вид боя.")

static func _auto_allocate(game,guild:Dictionary,leader:Dictionary)->bool:
	if guild["bank"].is_empty() or not leader_operations(guild,leader) or _human_actor(game,str(leader["id"])):return false
	for item in guild["bank"].duplicate():
		var candidates:Array=loot_candidates(game,str(guild["id"]),str(item["id"]))
		# A selfish leader may actually hoard an eligible trophy; if this
		# violates the declared rule the same factual grievance path runs.
		if leadership_style(leader)=="selfish" and game.rng.randf()<0.23:
			for row in candidates:
				if row["available"] and str(row["actor_id"])==str(leader["id"]) and float(row["need"])>0.0:return bool(allocate_loot(game,leader,str(item["id"]),str(leader["id"])).get("ok",false))
		for row in candidates:
			if not row["available"]:continue
			return bool(allocate_loot(game,leader,str(item["id"]),str(row["actor_id"])).get("ok",false))
	return false

static func _officer_count(roster:Array)->int:
	var officers:int=0
	for actor in roster:
		if _rank(actor)=="officer":officers+=1
	return officers

static func career_snapshot(game,actor:Dictionary,guild_id:String="")->Dictionary:
	var guild:Dictionary=guild_of(game,actor) if guild_id.is_empty() else get_guild(game,guild_id)
	var roster:Array=members(game,str(guild.get("id",""))) if not guild.is_empty() else []
	var result:Dictionary=Career.profile(game,actor,guild,roster)
	var same:bool=not guild.is_empty() and guild_of(game,actor)==guild
	var next:String=Career.promotion_target(result,_officer_count(roster)) if same else ""
	result["promotion_ready"]=not next.is_empty()
	var target_rank:String=""
	match _rank(actor):
		"recruit":target_rank="member"
		"member":target_rank="veteran"
		"veteran":target_rank="officer"
	result["next_rank"]=target_rank if same else ""
	var score_passes:bool=bool(result["eligible"])
	var open_recruit:bool=bool(guild.get("open",false))
	var can_offer:bool=not guild.is_empty() and _can_receive_offer(game,actor,guild)
	var pending:bool=not guild.is_empty() and _active_invitation_index(game,guild,str(actor.get("id","")))>=0
	var admission:Dictionary=admission_status(game,actor,guild,true)
	result["score_passes"]=score_passes
	result["admission_mode"]="open" if open_recruit and not admission["requires_career"] else "selective"
	result["eligible"]=same or (can_offer and bool(admission["eligible"]))
	result["can_accept_invite"]=pending and can_offer and bool(admission["eligible"])
	result["invite_reason"]="" if result["can_accept_invite"] else ("Активного приглашения нет." if not pending else (str(admission["reason"]) if not admission["eligible"] else "Условия приглашения больше не выполнены."))
	var unlocks:Array=[]
	for cfg in RAIDS:
		unlocks.append({"id":int(cfg["id"]),"name":str(cfg["name"]),"unlocked":same and int(guild.get("level",0))>=int(cfg["min_guild_level"]) and int(actor.get("level",1))>=int(cfg["min_level"])})
	result["raid_unlocks"]=unlocks
	return result

static func deputy_candidate(game,guild:Dictionary,leader:Dictionary)->Dictionary:
	# A real NPC leader may delegate to a trusted, established member.
	# Existing career rank, mutual relationship and actual service/merit
	# inform this deterministic choice. No seed hunt or protagonist bonus.
	if not _real_actor(game,leader) or not _is_leader(guild,leader) or _human_actor(game,str(leader["id"])) or not game.npcs.has(leader) or not bool(leader.get("online",false)) or not str(guild.get("deputy_id","")).is_empty():return {}
	if not Authority.current_offer(guild,game.player,float(game.time_min)).is_empty():return {}
	var roster:Array=members(game,str(guild["id"]))
	if not roster.any(func(a):return _rank(a) in ["officer","veteran"]):return {}
	var context:Dictionary=Career.context(game,guild,roster)
	var sociability:float=clampf(float(leader.get("profile",{}).get("sociability",0.5)),0.0,1.0)
	var candidates:Array=[]
	for a in roster:
		if not _real_actor(game,a) or not Authority.eligible(guild,a,float(game.time_min)) or not _rank(a) in ["officer","veteran"] or _actor_busy(game,a):continue
		if a["id"]=="player":
			if game.offline_catchup_active or game.player_resting or not Authority.can_offer(guild,a,float(game.time_min)):continue
		elif not game.npcs.has(a):continue
		var trust:float=Relations.friendship(leader,a)
		if trust<=0.0:continue
		var evidence:Dictionary=Career.profile(game,a,guild,roster,context)
		var loyalty:float=float(evidence["components"]["loyalty"])/100.0
		var merit:float=float(evidence["merit"])/100.0
		if float(evidence["tenure_minutes"])<180.0 or int(evidence["components"]["reliability"])<45:continue
		var score:float=trust*(0.35+0.20*sociability)+merit*(0.35-0.15*sociability)+loyalty*0.20+(0.10 if _rank(a)=="officer" else 0.0)
		candidates.append({"actor":a,"score":score})
	candidates.sort_custom(func(a,b):
		if not is_equal_approx(float(a["score"]),float(b["score"])):return float(a["score"])>float(b["score"])
		return str(a["actor"]["id"])<str(b["actor"]["id"]))
	return candidates[0]["actor"] if not candidates.is_empty() else {}

static func _auto_deputy(game,guild:Dictionary,leader:Dictionary)->bool:
	if _actor_busy(game,leader):return false
	var chosen:Dictionary=deputy_candidate(game,guild,leader)
	return not chosen.is_empty() and bool(set_deputy(game,leader,str(chosen["id"]),true).get("ok",false))

static func _auto_promote(game, guild: Dictionary, leader: Dictionary) -> bool:
	if not leader_operations(guild,leader) or _human_actor(game,str(leader["id"])):return false
	var roster:Array=members(game,str(guild["id"]))
	var officers:int=_officer_count(roster)
	var ctx:Dictionary=Career.context(game,guild,roster)
	var best:float=-INF;var chosen:Dictionary={};var next_rank:String=""
	for a in roster:
		if a["id"]==leader["id"]:continue
		var profile_data:Dictionary=Career.profile(game,a,guild,roster,ctx)
		var next:String=Career.promotion_target(profile_data,officers)
		if next.is_empty():continue
		var value:float=float(profile_data["merit"])+minf(20.0,float(profile_data["service"])/15.0)
		if value>best:best=value;chosen=a;next_rank=next
	return not chosen.is_empty() and bool(set_rank(game,leader,str(chosen["id"]),next_rank).get("ok",false))

static func _admission_score(game,guild:Dictionary,_leader:Dictionary,applicant:Dictionary)->float:
	var roster:Array=members(game,str(guild["id"]))
	return float(Career.profile(game,applicant,guild,roster)["score_raw"])

static func _admit(game,guild:Dictionary,_manager:Dictionary,applicant_id:String)->bool:
	var applicant:Dictionary=_actor(game,applicant_id)
	if applicant.is_empty() or not guild_of(game,applicant).is_empty() or not _can_receive_offer(game,applicant,guild):return false
	if not bool(admission_status(game,applicant,guild)["eligible"]):return false
	var roster:Array=members(game,str(guild["id"]))
	return bool(Career.profile(game,applicant,guild,roster)["eligible"])

static func _best_application(game,guild:Dictionary,manager:Dictionary)->String:
	var best:float=-INF;var chosen:String=""
	var roster:Array=members(game,str(guild["id"]))
	var ctx:Dictionary=Career.context(game,guild,roster)
	for entry in guild.get("applications",[]):
		var a:Dictionary=_actor(game,str(entry.get("actor_id","")))
		if a.is_empty():continue
		var score:float=float(Career.profile(game,a,guild,roster,ctx)["score_raw"])
		if score>best:best=score;chosen=str(a["id"])
	return chosen if not chosen.is_empty() else str(guild.get("applications",[])[0].get("actor_id",""))

static func _guild_fit(game,actor:Dictionary,guild:Dictionary)->Dictionary:
	var roster:Array=members(game,str(guild["id"]))
	return Career.profile(game,actor,guild,roster)

static func _open_to_move(game,target:Dictionary,guild:Dictionary,new_strength:float)->bool:
	var current:Dictionary=guild_of(game,target)
	if current.is_empty():return true
	if current==guild or float(game.time_min)-float(target.get("guild_joined_at",0.0))<180.0 or new_strength<0.35:return false
	var current_profile:Dictionary=_guild_fit(game,target,current)
	var loyalty:float=float(current_profile["components"]["loyalty"])/100.0
	return new_strength-float(current_profile["guild_strength"])/100.0 >= 0.13+0.16*loyalty

static func _best_recruit(game,guild:Dictionary,manager:Dictionary)->Dictionary:
	var roster:Array=members(game,str(guild["id"]))
	var ctx:Dictionary=Career.context(game,guild,roster)
	var pool:Array=game.npcs.duplicate()
	if not game.player.is_empty() and not game.offline_catchup_active and not game.player_resting and game.manual_pending.is_empty():pool.append(game.player)
	var chosen:Dictionary={};var best:float=-INF;var ties:int=0
	for target in pool:
		if target.is_empty() or str(target["id"])==str(manager["id"]):continue
		if str(target["id"])!="player" and not bool(target.get("online",false)):continue
		if not _can_receive_offer(game,target,guild) or _find_request(guild["invitations"],str(target["id"]))>=0:continue
		if not guild_of(game,target).is_empty() and not _open_to_move(game,target,guild,float(ctx["strength"])):continue
		var evidence_data:Dictionary=Career.profile(game,target,guild,roster,ctx)
		if not evidence_data["eligible"]:continue
		var score:float=float(evidence_data["score_raw"])
		if chosen.is_empty() or (score>best and not is_equal_approx(score,best)):best=score;chosen=target;ties=1
		elif is_equal_approx(score,best):
			ties+=1
			if game.rng.randi_range(1,ties)==1:chosen=target
	return chosen

static func _recruit(game,guild:Dictionary,manager:Dictionary)->bool:
	if not _room(guild) or float(game.time_min)<float(guild.get("next_recruit_at",0.0)):return false
	guild["next_recruit_at"]=float(game.time_min)+18.0+game.rng.randf_range(0.0,10.0)
	if guild["invitations"].size()>=mini(3,maxi(1,_recruit_limit(guild)-guild["members"].size())):return false
	var target:Dictionary=_best_recruit(game,guild,manager)
	if target.is_empty():return false
	var offered:Dictionary=invite(game,manager,str(target["id"]))
	if offered["ok"]:
		var index:int=_find_request(guild["invitations"],str(target["id"]))
		if index>=0:guild["invitations"][index]["expires"]=float(game.time_min)+240.0
	return bool(offered["ok"])

static func _choose_offer(game,actor:Dictionary,current:Dictionary)->Dictionary:
	var chosen:Dictionary={};var best:float=-INF
	for candidate in game.guilds:
		if _active_invitation_index(game,candidate,str(actor["id"]))<0 or not _can_receive_offer(game,actor,candidate):continue
		if not bool(admission_status(game,actor,candidate,true)["eligible"]):continue
		var profile_data:Dictionary=_guild_fit(game,actor,candidate)
		if not current.is_empty() and not _open_to_move(game,actor,candidate,float(profile_data["guild_strength"])/100.0):continue
		var score:float=float(profile_data["guild_strength"])*0.7+float(profile_data["components"]["trust"])*0.3
		if score>best:best=score;chosen=candidate
	return chosen

# Read-only decision predicate: real repeated current-guild grievances,
# enough tenure and non-leader status are required even to risk departure.
static func _dispute_exit_chance(game,actor:Dictionary,guild:Dictionary)->float:
	if guild.is_empty() or _is_leader(guild,actor) or float(game.time_min)-float(actor.get("guild_joined_at",0.0))<120.0:return 0.0
	var severe:bool=false
	# A later dispute against a deputy used to overwrite the actor's shortcut
	# for the chief (or vice versa), hiding an unresolved genuine grievance.
	# Read the actual relationship toward each current managing member.
	for manager_id in [str(guild.get("leader_id","")),str(guild.get("deputy_id",""))]:
		var manager:Dictionary=_actor(game,manager_id)
		if not Authority.operational(guild,manager):continue
		if float(Relations.repeated_grievance(actor,manager)["severity"])>=0.60:severe=true;break
	if not severe:return 0.0
	var loyalty:int=int(_guild_fit(game,actor,guild)["components"]["loyalty"])
	return 0.018+0.022*clampf(float(actor.get("profile",{}).get("aggression",0.5)),0.0,1.0) if loyalty<75 else 0.0

static func tactics_status(game,actor:Dictionary)->Dictionary:
	var g:Dictionary=guild_of(game,actor)
	return Tactics.status(game,g) if _real_actor(game,actor) and not g.is_empty() else {}
static func tactics_candidates(game,actor:Dictionary)->Array:
	var g:Dictionary=guild_of(game,actor)
	return Tactics.candidates(game,g).filter(func(row):return row["id"]!=actor["id"]) if _real_actor(game,actor) and leader_operations(g,actor) else []
static func tactics_offer(game,actor:Dictionary,id:String)->Dictionary:
	var g:Dictionary=guild_of(game,actor)
	if _actor_busy(game,actor) or not str(g.get("pending_action","")).is_empty():return _bad("Дождитесь свободного решения гильдии.")
	return Tactics.offer(game,g,actor,id)
static func tactics_respond(game,actor:Dictionary,accept:bool,revision:int=-1)->Dictionary:
	return Tactics.respond_player(game,guild_of(game,actor),actor,accept,revision) if actor.get("id")=="player" else Tactics.respond(game,guild_of(game,actor),actor,accept)
static func tactics_revoke(game,actor:Dictionary)->Dictionary:
	var g:Dictionary=guild_of(game,actor)
	if _actor_busy(game,actor) or not str(g.get("pending_action","")).is_empty():return _bad("Дождитесь свободного решения гильдии.")
	return Tactics.revoke(game,g,actor)
static func tactics_resign(game,actor:Dictionary,revision:int=-1)->Dictionary:
	return Tactics.resign_player(game,guild_of(game,actor),actor,revision) if actor.get("id")=="player" else Tactics.resign(game,guild_of(game,actor),actor)

static func actor_action(game, actor: Dictionary) -> bool:
	var clock_error:Variant=game.get("_activity_clock_error")
	if _timed(game) and clock_error is String and not clock_error.is_empty():return false
	if not _real_actor(game,actor) or game.guilds.is_empty() or _human_actor(game,str(actor["id"])) or not bool(actor.get("online",false)) or _actor_busy(game,actor):
		return false
	var profile: Dictionary=actor.get("profile",{})
	var guild: Dictionary=guild_of(game,actor)
	var id: String=str(actor["id"])
	if _timed(game) and not guild.is_empty():
		if Tactics.consider_offer(game,guild,actor) or Tactics.consider_resignation(game,guild,actor) or Tactics.consider_leader_offer(game,guild,actor):
			return true
		clock_error=game.get("_activity_clock_error")
		if clock_error is String and not clock_error.is_empty():return true
	var offer:Dictionary=_choose_offer(game,actor,guild)
	if not offer.is_empty():
		var accept_chance:float=0.45+0.45*float(profile.get("sociability",0.5))
		if not guild.is_empty():accept_chance*=0.70
		if game.rng.randf()<accept_chance:
			if bool(accept_invite(game,actor,str(offer["id"])).get("ok",false)):
				actor["activity"]="Принимает приглашение" if _timed(game) else ("Вступил в гильдию" if guild.is_empty() else "Перешёл в более сильную гильдию")
				return true
		elif not _timed(game):
			var i:int=_find_request(offer["invitations"],id)
			if i>=0:offer["invitations"].remove_at(i)
			_log(game,offer,"Набор","%s отказался от приглашения."%_nick(actor))
			actor["activity"]="Рассмотрел приглашение";return true
	if guild.is_empty():
		if game.rng.randf()<0.025 and game.guilds.size()<MAX_GUILDS and float(game.time_min)>90.0 and int(actor.get("gold",0))>=450 and float(profile.get("sociability",0.0))>0.6:
			if bool(create(game,actor,_unique_name(game),game.rng.randf()<0.7).get("ok",false)):
				actor["activity"]="Основывает гильдию" if _timed(game) else "Основал гильдию"
				return true
		for g in game.guilds:
			if _find_request(g["applications"],id)>=0:return false
		var pool: Array=[]
		for g in game.guilds:
			if not _room(g) or int(actor["level"])<int(g["min_level"]):continue
			var size_ratio: float=float(g["members"].size())/capacity(g)
			var policy: String=str(g.get("strategy","balanced"))
			var fit: float=float(profile.get("builds",0.5))*0.32 if policy=="elite" else (float(profile.get("sociability",0.5))*0.32 if policy=="mass" else 0.18)
			var score:float=float(g["level"])*0.10+minf(0.7,float(g.get("raid_wins",0))*0.06)+maxf(0.0,float(g.get("rating",1000))-1000.0)/1300.0+size_ratio*0.12+fit+(0.14 if g["open"] else 0.0)+game.rng.randf_range(0.0,0.40)
			pool.append({"guild":g,"score":score})
		pool.sort_custom(func(x,y):return float(x["score"])>float(y["score"]))
		if not pool.is_empty() and game.rng.randf()<0.35+0.55*float(profile.get("sociability",0.5)):
			# Full evidence for a small opportunity shortlist, instead of rescoring
			# every roster and every NPC every simulated tick.
			for i in mini(5,pool.size()):
				var candidate:Dictionary=pool[i]["guild"]
				if not bool(admission_status(game,actor,candidate)["eligible"]):continue
				var result:Dictionary=apply(game,actor,str(candidate["id"]))
				if bool(result.get("ok",false)):
					actor["activity"]="Рассматривает вступление" if _timed(game) else ("Вступил в гильдию" if result.get("joined",false) else "Подал заявку в гильдию")
					return true
		return false
	# Repeated evidenced unfair allocation can matter, but never one missing
	# item, an innocent recipient, or an absent/offline participant. Loyalty
	# and a chance check make departures rare rather than automatic.
	var exit_chance:float=_dispute_exit_chance(game,actor,guild)
	if exit_chance>0.0 and game.rng.randf()<exit_chance:
		if bool(leave(game,actor).get("ok",false)):
			actor["activity"]="Решает уйти из гильдии" if _timed(game) else "Покинул гильдию после повторных споров о ресурсах";return true
	# A disgruntled low-ranked NPC may leave a stagnant guild on their own,
	# after real tenure and failed/no raids; leadership always remains persistent.
	if _rank(actor) in ["recruit","member"] and float(game.time_min)-float(actor.get("guild_joined_at",0.0))>360.0:
		var poor_activity: bool=int(guild.get("raid_count",0))==0 or (int(guild.get("raid_count",0))>=3 and float(guild.get("raid_wins",0))/maxi(1,int(guild["raid_count"]))<0.25)
		if poor_activity and float(profile.get("activity",0.0))>0.72 and game.rng.randf()<0.025:
			if bool(leave(game,actor).get("ok",false)):
				actor["activity"]="Решает уйти из гильдии" if _timed(game) else "Покинул неактивную гильдию"
				return true
	if _can_manage(guild,actor):
		if not guild["applications"].is_empty() and _room(guild):
			var applicant:String=_best_application(game,guild,actor)
			var accept: bool=_admit(game,guild,actor,applicant)
			if bool(decide_application(game,actor,applicant,accept).get("ok",false)):
				actor["activity"]="Рассмотрел заявки гильдии"
				return true
		if _room(guild) and game.rng.randf()<0.35 and _recruit(game,guild,actor):
			actor["activity"]="Пригласил в гильдию";return true
	if int(actor.get("gold",0))>400 and game.rng.randf()<0.18+0.20*float(profile.get("sociability",0.5)):
		var amount: int=mini(180,maxi(20,roundi(float(actor["gold"])*0.07)))
		if bool(contribute(game,actor,amount).get("ok",false)):
			actor["activity"]="Вносит вклад в гильдию" if _timed(game) else "Внёс вклад в гильдию"
			return true
	return false

static func _auto_develop(game,guild: Dictionary,chief: Dictionary)->void:
	if not leader_operations(guild,chief) or _human_actor(game,str(chief["id"])):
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
		if _timed(game):
			set_recruit_policy(game,chief,mini(cap,target+1),strategy);return
		guild["recruit_target"]=mini(cap,target+1)
		_log(game,guild,"Набор","%s после неудачных рейдов расширил цель состава до %d." % [_nick(chief),guild["recruit_target"]])
	elif strategy=="mass" and int(guild["recruit_target"])!=cap:
		if _timed(game):
			set_recruit_policy(game,chief,cap,strategy);return
		guild["recruit_target"]=cap
	var treasury:int=int(guild["treasury"])
	var style:String=leadership_style(chief)
	if style=="selfish" and treasury>=500 and game.rng.randf()<0.23:
		var own_grant:int=mini(450,roundi(float(treasury)*0.33))
		if own_grant>0 and bool(grant_treasury(game,chief,str(chief["id"]),own_grant).get("ok",false)):return
	var threshold:int=500 if strategy=="mass" else (700 if strategy=="balanced" else 900)
	if treasury>=threshold and int(guild["level"])<MAX_GUILD_LEVEL:
		var ratio: float=0.36 if strategy=="mass" else (0.25 if strategy=="balanced" else 0.16)
		var investment: int=clampi(roundi(float(treasury)*ratio),100,900)
		invest(game,chief,investment)
	elif treasury>=550 and game.rng.randf()< (0.70 if style=="generous" else (0.15 if style=="selfish" else (0.55 if strategy=="elite" else 0.35))):
		# Elite guilds sometimes help an actual productive member replace weak gear.
		var chosen: Dictionary={}
		var best: float=-1.0
		var roster:Array=members(game,str(guild["id"]))
		var ctx:Dictionary=Career.context(game,guild,roster)
		for a in roster:
			if a["id"]==chief["id"] or (a["id"]=="player" and (game.offline_catchup_active or game.player_resting)):continue
			var career_data:Dictionary=Career.profile(game,a,guild,roster,ctx)
			if int(career_data["service"])<25 or int(career_data["guild_battles"])<1 or int(career_data["components"]["reliability"])<20:continue
			var gap:float=1.0-float(career_data["components"]["gear"])/100.0
			var score:float=float(career_data["merit"])*0.6+minf(25.0,float(career_data["service"])/10.0)+gap*28.0
			if score>best:best=score;chosen=a
		if not chosen.is_empty():
			var amount:int=mini(250,mini(treasury-300,roundi(float(treasury)*0.15)))
			if amount>0:grant_treasury(game,chief,str(chosen["id"]),amount)

static func _plan_title(plan:Dictionary)->String:
	match str(plan.get("kind","")):
		"raid":
			var id:int=int(plan.get("raid_id",-1))
			return "Рейд · "+str(RAIDS[id]["name"]) if id>=0 and id<RAIDS.size() else "Рейд"
		"mass_war":return "Война 30×30"
	return "Война гильдий"

static func _plan_valid(guild:Dictionary,now:float)->bool:
	var plan:Dictionary=guild.get("activity_plan",{})
	return not plan.is_empty() and not str(plan.get("id","" )).is_empty() and float(plan.get("expires",-1.0))>=now

static func _ready_count(game,guild:Dictionary,min_level:int,energy:int)->int:
	var count:int=0
	for actor in members(game,str(guild["id"])):
		if _available(game,actor,min_level,energy,true):count+=1
	return count

static func upcoming_activities(game,actor:Dictionary,horizon_minutes:float=360.0)->Array:
	var guild:Dictionary=guild_of(game,actor)
	if guild.is_empty():return []
	var rows:Array=[];var now:float=float(game.time_min);var horizon:float=clampf(horizon_minutes,0.0,1440.0)
	var current_kind:String=""
	if _plan_valid(guild,now):
		var plan:Dictionary=guild["activity_plan"]
		var at:float=float(plan["at"])
		if at<=now+horizon:
			current_kind=str(plan["kind"])
			var reserved:bool=str(actor["id"]) in plan.get("reserved_ids",[]) or (_timed(game) and str(actor["id"])==str(plan.get("manager_id","")))
			var can_reserve:bool=int(actor.get("level",1))>=int(plan["min_level"]) and str(actor["id"])!=str(plan.get("manager_id","")) and (reserved or plan.get("reserved_ids",[]).size()<maxi(1,int(plan["max_members"])-1))
			rows.append({"id":plan["id"],"kind":current_kind,"title":_plan_title(plan),"time_min":at,"calendar_min":float(game.calendar_minutes())+at-now,"state":"planned","ready":_ready_count(game,guild,int(plan["min_level"]),int(plan["energy"])) ,"required":int(plan["min_members"]),"optional":true,"can_reserve":can_reserve,"reserved":reserved,"detail":"Запланированное окно. Если состав изменится, событие переносится. Пропуск без штрафа; запись — участие автобоем при доступности."})
	var options:Array=[]
	for i in range(RAIDS.size()-1,-1,-1):
		var cfg:Dictionary=RAIDS[i]
		if int(guild.get("level",1))>=int(cfg["min_guild_level"]) and int(actor.get("level",1))>=int(cfg["min_level"]):
			options.append({"kind":"raid","raid_id":i,"at":maxf(now,float(guild.get("next_raid_at",now))),"min_level":cfg["min_level"],"energy":cfg["energy"],"required":cfg["min_members"]});break
	options.append({"kind":"war","at":maxf(now,float(guild.get("next_war_at",now))),"min_level":1,"energy":15,"required":3})
	if int(guild.get("level",1))>=9 and int(actor.get("level",1))>=20:
		options.append({"kind":"mass_war","at":maxf(now,float(guild.get("next_mass_war_at",now))),"min_level":20,"energy":25,"required":30})
	for option in options:
		if option["kind"]==current_kind or float(option["at"])>now+horizon:continue
		rows.append({"id":"available:"+str(option["kind"]),"kind":option["kind"],"title":_plan_title(option),"time_min":option["at"],"calendar_min":float(game.calendar_minutes())+float(option["at"])-now,"state":"available","ready":_ready_count(game,guild,int(option["min_level"]),int(option["energy"])) ,"required":option["required"],"optional":true,"can_reserve":false,"reserved":false,"detail":"Самое раннее возможное время после отдыха, а не назначенное событие."})
	rows.sort_custom(func(x,y):return float(x["time_min"])<float(y["time_min"]))
	return rows

static func set_attendance(game,actor:Dictionary,plan_id:String,attend:bool,settling_job_id:String="")->Dictionary:
	if not _real_actor(game,actor):return _bad("Герой недоступен.")
	if _timed(game) and settling_job_id.is_empty():return start_scheduled_action(game,actor,"guild_attendance",{"plan_id":plan_id,"attend":attend})
	if not settling_job_id.is_empty() and not _action_execution_allowed(game,actor,settling_job_id,"guild_attendance"):return _bad("Нет подтверждённого завершения гильдейского действия.")
	var guild:Dictionary=guild_of(game,actor)
	if guild.is_empty() or not _plan_valid(guild,float(game.time_min)):return _bad("Гильдейское окно уже неактуально.")
	var plan:Dictionary=guild["activity_plan"]
	if str(plan["id"])!=plan_id:return _bad("Гильдейское окно изменилось.")
	var id:String=str(actor["id"]);var reserved:Array=plan.get("reserved_ids",[])
	if attend:
		if id==str(plan.get("manager_id","")) or int(actor.get("level",1))<int(plan["min_level"]):return _bad("Условия участия пока не выполнены.")
		if _team_conflict(game,actor,float(plan["at"])):return _bad("Это время уже занято подтверждённым окном команды.")
		if id in reserved:return _ok({"message":"Участие уже записано."})
		if reserved.size()>=maxi(1,int(plan["max_members"])-1):return _bad("Все места предварительной записи заняты.")
		reserved.append(id)
	else:reserved.erase(id)
	plan["reserved_ids"]=reserved
	if _timed(game) and str(actor["id"])!="player":
		if attend:World.install_attendance_override(game,actor,plan_id,float(plan["at"]),5.0)
		else:World.clear_attendance_override(actor,plan_id)
	return _ok({"message":"Запись на добровольное участие автобоем." if attend else "Запись снята без штрафа."})

static func reserved_energy(game,actor:Dictionary)->int:
	var guild:Dictionary=guild_of(game,actor)
	var now:float=float(game.time_min)
	if guild.is_empty() or not _plan_valid(guild,now):return 0
	var plan:Dictionary=guild["activity_plan"]
	if float(plan["at"])-now>15.0:return 0
	var id:String=str(actor["id"])
	return int(plan["energy"]) if id in plan.get("reserved_ids",[]) or (id!="player" and (id==str(plan.get("manager_id","")) if _timed(game) else id in plan.get("expected_ids",[]))) else 0

static func _stays_online(team:Array,at:float)->bool:
	for actor in team:
		if str(actor["id"])!="player" and float(actor.get("session_end",at+10.0))<at:return false
	return true

static func _future_team(game,guild:Dictionary,manager:Dictionary,at:float,minimum:int,maximum:int,level:int,energy:int)->Array:
	if not _timed(game):
		var team:Array=_team(game,guild,manager,[],minimum,maximum,level,energy,false)
		return team if _stays_online(team,at) else []
	var selected:Array=[];var candidates:Array=[]
	for a in members(game,str(guild["id"])):
		if _human_actor(game,str(a["id"])) or int(a["level"])<level or game.energy_of(a)-_team_energy(game,a)<energy or _team_conflict(game,a,at):continue
		var availability:Dictionary=World.attendance_option(game,a,at,5.0)
		if not availability.get("possible",false):continue
		if not manager.is_empty() and a["id"]==manager["id"]:
			selected.append(a);continue
		var score:float=Combat.power(a)*(1.12 if bool(a.get("online",false)) else 1.0)* (0.90 if availability.get("adjustable",false) else 1.0)
		candidates.append({"actor":a,"score":score})
	if not manager.is_empty() and selected.is_empty():return []
	candidates.sort_custom(func(x,y):return float(x["score"])>float(y["score"]))
	for row in candidates:
		if selected.size()>=maximum:break
		selected.append(row["actor"])
	return selected if selected.size()>=minimum else []

# Real NPC response is one canonical one-second decision, not a fictional
# reservation assigned by its chief. Repeat attempts only on actual lock
# contention, never reroll rejection or grant a missed participation.
static func consider_attendance(game,a:Dictionary)->bool:
	if not _timed(game) or a.is_empty() or _human_actor(game,str(a["id"])) or not bool(a.get("online",false)) or _actor_busy(game,a):return false
	var guild:Dictionary=guild_of(game,a);var now:float=float(game.time_min)
	if guild.is_empty() or not _plan_valid(guild,now):return false
	var plan:Dictionary=guild["activity_plan"];var key:String=str(plan["id"]);var id:String=str(a["id"])
	var at:float=float(plan["at"])
	if at<now+0.05 or at-now>90.0 or id==str(plan.get("manager_id","")) or id in plan.get("reserved_ids",[]) or int(a["level"])<int(plan["min_level"]):return false
	if str(a.get("last_guild_rsvp_decision",""))==key or not str(guild.get("pending_action","")).is_empty():return false
	if not World.attendance_option(game,a,at,5.0).get("possible",false) or _team_conflict(game,a,at):return false
	if plan.get("reserved_ids",[]).size()>=maxi(1,int(plan["max_members"])-1):return false
	var p:Dictionary=a.get("profile",{});var identity:Dictionary=a.get("identity",{});var availability:Dictionary=World.availability_profile(a)
	var leader:Dictionary=_actor(game,str(guild["leader_id"]))
	var trust:float=Relations.friendship(a,leader) if not leader.is_empty() else 0.0
	var focus:String=str(a.get("season",{}).get("focus",identity.get("preferred_activity","")))
	var chance:float=0.28+0.20*float(identity.get("ambition",0.5))+0.18*float(p.get("sociability",0.5))+0.12*float(availability["free_time"])+0.12*trust+(0.19 if focus=="Гильдия" else 0.0)+(0.10 if id in plan.get("expected_ids",[]) else 0.0)
	a["last_guild_rsvp_decision"]=key
	if game.rng.randf()>=clampf(chance,0.10,0.95):return false
	var result:Dictionary=set_attendance(game,a,key,true)
	if not result.get("ok",false):return false
	a["activity"]="Записывается на окно гильдии";return true

static func _plan_row(game,guild:Dictionary,manager:Dictionary,kind:String,at:float,team:Array,minimum:int,maximum:int,level:int,energy:int,raid_id:int=-1,enemy_id:String="")->Dictionary:
	return {"id":"%s:plan:%08x"%[guild["id"],game.rng.randi()],"kind":kind,"at":at,"expires":at+24.0,"manager_id":str(manager["id"]),"min_members":minimum,"max_members":maximum,"min_level":level,"energy":energy,"raid_id":raid_id,"enemy_id":enemy_id,"expected_ids":_ids(team),"reserved_ids":[]}

static func _schedule_plan(game,guild:Dictionary,manager:Dictionary)->bool:
	var now:float=float(game.time_min)
	if _plan_valid(guild,now) or float(guild.get("next_plan_at",0.0))>now or guild["members"].size()<3:return false
	if not str(guild.get("pending_war","" )).is_empty() or not str(guild.get("pending_raid","" )).is_empty():return false
	var candidates:Array=[]
	var raid_at:float=maxf(now+5.0,float(guild.get("next_raid_at",now)))
	if raid_at<=now+(45.0 if _timed(game) else 16.0):
		for id in range(RAIDS.size()-1,-1,-1):
			var cfg:Dictionary=RAIDS[id]
			if int(guild["level"])<int(cfg["min_guild_level"]):continue
			var team:Array=_future_team(game,guild,manager,raid_at,int(cfg["min_members"]),int(cfg["max_members"]),int(cfg["min_level"]),int(cfg["energy"]))
			if team.is_empty():continue
			var power:float=0.0
			for member in team:power+=Combat.power(member)
			if power<float(Combat.power(Combat.raid_boss(cfg)))*0.92:continue
			candidates.append({"row":_plan_row(game,guild,manager,"raid",raid_at,team,int(cfg["min_members"]),int(cfg["max_members"]),int(cfg["min_level"]),int(cfg["energy"]),id),"score":1.0+game.rng.randf_range(0.0,0.7)});break
	for kind in ["mass_war","war"]:
		var mass:bool=kind=="mass_war"
		if mass and (int(guild["level"])<9 or guild["members"].size()<30):continue
		var minimum:int=30 if mass else 3;var maximum:int=30 if mass else 5
		var level:int=20 if mass else 1;var energy:int=25 if mass else 15
		var key:String="next_mass_war_at" if mass else "next_war_at"
		var at:float=maxf(now+5.0,float(guild.get(key,now)))
		if at>now+(30.0 if _timed(game) else 16.0):continue
		var left:Array=_future_team(game,guild,manager,at,minimum,maximum,level,energy)
		if left.is_empty():continue
		var chosen:Dictionary={};var best:float=INF;var right_count:int=0
		for rival in game.guilds:
			if rival["id"]==guild["id"] or (mass and int(rival["level"])<9) or float(rival.get(key,now))>at:continue
			if _rival_window_conflict(rival,at,now):continue
			if not str(rival.get("pending_war","" )).is_empty() or not str(rival.get("pending_raid","" )).is_empty():continue
			var right:Array=_future_team(game,rival,{},at,minimum,maximum,level,energy)
			if right.is_empty():continue
			var rating_key:String="mass_rating" if mass else "rating"
			var score:float=absf(float(guild.get(rating_key,1000))-float(rival.get(rating_key,1000)))/200.0+game.rng.randf_range(0.0,0.7)
			if score<best:best=score;chosen=rival;right_count=right.size()
		if chosen.is_empty():continue
		var cap:int=mini(maximum,right_count)
		if left.size()>cap:left.resize(cap)
		candidates.append({"row":_plan_row(game,guild,manager,kind,at,left,minimum,cap,level,energy,-1,str(chosen["id"])),"score":(1.35 if mass else 0.9)+game.rng.randf_range(0.0,0.9)})
	if candidates.is_empty():return false
	candidates.sort_custom(func(a,b):return float(a["score"])>float(b["score"]))
	var plan:Dictionary=candidates[0]["row"]
	guild["activity_plan"]=plan
	if _timed(game):World.install_attendance_override(game,manager,str(plan["id"]),float(plan["at"]),5.0)
	guild["next_action"]=minf(float(guild.get("next_action",plan["at"])),float(plan["at"]))
	_log(game,guild,"Календарь","%s: назначено окно через %d мин. Участие добровольное."%[_plan_title(plan),ceili(float(plan["at"])-now)])
	return true

static func _plan_team(game,guild:Dictionary,manager:Dictionary,plan:Dictionary,maximum:int)->Array:
	var min_level:int=int(plan["min_level"]);var energy:int=int(plan["energy"])
	var denied:Array=_team_window_denied(game,guild,float(game.time_min))
	# Drop genuine refusals before _team's power/role ranking allocates
	# limited slots; lower-ranked but eligible online replacements remain.
	var reserved:Array=plan.get("reserved_ids",[])
	if _timed(game):
		for a in members(game,str(guild["id"])):
			var id:String=str(a["id"])
			if id!=str(manager["id"]) and str(a.get("last_guild_rsvp_decision",""))==str(plan["id"]) and not id in reserved and not id in denied:denied.append(id)
	if str(manager["id"]) in denied or not _available(game,manager,min_level,energy,false):return []
	var chosen:Array=[manager];var chosen_ids:Array=[str(manager["id"])]
	# Explicit opt-ins fill limited seats; identical rules apply to any member.
	# Missing/offline reservations never charge energy or penalize career.
	for id in plan.get("reserved_ids",[]):
		if chosen.size()>=maximum:break
		var a:Dictionary=_actor(game,str(id))
		if str(id) in chosen_ids or str(id) in denied or a.is_empty() or guild_of(game,a)!=guild or not _available(game,a,min_level,energy,true):continue
		chosen.append(a);chosen_ids.append(str(id))
	# A ready commander may fill an unreserved automatic slot; never
	# displace an explicit RSVP or override a refusal.
	if _timed(game) and leader_operations(guild,manager) and chosen.size()<maximum:
		var appointed:Dictionary=Tactics.active(game,guild)
		var commander:Dictionary=_actor(game,str(appointed.get("npc_id","")))
		if not commander.is_empty() and guild_of(game,commander)==guild and not commander["id"] in chosen_ids and not str(commander["id"]) in denied and _available(game,commander,min_level,energy,false):
			chosen.append(commander);chosen_ids.append(str(commander["id"]))
	var automatic:Array=_team(game,guild,manager,[],1,maximum,min_level,energy,false,denied)
	for a in automatic:
		if chosen.size()>=maximum:break
		if str(a["id"]) in chosen_ids:continue
		chosen.append(a);chosen_ids.append(str(a["id"]))
	return chosen if chosen.size()>=int(plan["min_members"]) else []

# A planned window belongs to its actual organizer, not whoever happens
# to be the next online chief/deputy/officer. Management authority is live.
static func _plan_organizer(game,guild:Dictionary,plan:Dictionary)->Dictionary:
	var manager:Dictionary=_actor(game,str(plan.get("manager_id","")))
	if not _real_actor(game,manager) or _human_actor(game,str(manager.get("id",""))) or not _can_manage(guild,manager):return {}
	return manager

static func _maintain_activity_plan(game,guild:Dictionary,now:float)->Dictionary:
	var plan:Dictionary=guild.get("activity_plan",{})
	if plan.is_empty():return {}
	if not _plan_valid(guild,now):
		_clear_activity_plan(game,guild);return {}
	if _plan_organizer(game,guild,plan).is_empty():
		# The original organizer no longer has the right to initiate. Cancel
		# this tentative window; no reserved combat/energy/penalty is created.
		_clear_activity_plan(game,guild)
		_log(game,guild,"Календарь","Организатор больше не может назначать бой; окно отменено без штрафов.")
		return {}
	return plan

static func _execute_plan(game,guild:Dictionary,_current_manager:Dictionary={})->bool:
	var now:float=float(game.time_min)
	var plan:Dictionary=_maintain_activity_plan(game,guild,now)
	if plan.is_empty():return false
	if now<float(plan["at"]):
		guild["next_action"]=minf(float(guild.get("next_action",plan["at"])),float(plan["at"]))
		return true
	# Keep both the organizer seat and voluntary refusals tied to the exact
	# saved manager_id. A temporarily busy/offline organizer may return during
	# this window; no other actor is substituted and no battle is reserved.
	var manager:Dictionary=_plan_organizer(game,guild,plan)
	guild["next_action"]=minf(float(guild.get("next_action",plan["expires"])),float(plan["expires"])+0.01)
	if manager.is_empty() or not _available(game,manager,int(plan["min_level"]),int(plan["energy"]),false) or _team_conflict(game,manager,now):return true
	var kind:String=str(plan["kind"])
	var maximum:int=int(plan["max_members"])
	if kind!="raid":
		var rival:Dictionary=get_guild(game,str(plan.get("enemy_id","")))
		if rival.is_empty():_clear_activity_plan(game,guild);return false
		if _rival_window_conflict(rival,now,now):return true # wait or expire; no charges.
		var denied:Array=_team_window_denied(game,rival,now)
		var defenders:Array=_team(game,rival,{},[],int(plan["min_members"]),maximum,int(plan["min_level"]),int(plan["energy"]),false,denied)
		if defenders.is_empty():return true
		maximum=defenders.size()
	var chosen:Array=_plan_team(game,guild,manager,plan,maximum)
	if chosen.is_empty():return true
	var ids:Array=_ids(chosen);var human:bool="player" in ids
	var result:Dictionary={}
	if _timed(game) and leader_operations(guild,manager) and manager["id"]!="player" and not Tactics.active(game,guild).is_empty():
		var battle_kind:String="guild_"+kind
		var params:Dictionary={"member_ids":ids,"attend_human":human}
		if kind=="raid":params["raid_id"]=int(plan["raid_id"])
		else:params["target_guild_id"]=str(plan["enemy_id"])
		var quote:Dictionary=tactics_preview(game,manager,battle_kind,params,false)
		if quote.get("ok",false):
			params["tactic_seal"]=quote["plan"]["seal"]
			result=start_scheduled(game,manager,battle_kind,params,false)
	# If assent or the exact roster does not hold, ordinary battle remains
	# available without commander credit.
	if not result.get("ok",false):
		match kind:
			"raid":result=raid(game,manager,int(plan["raid_id"]),ids,human)
			"war":result=war(game,manager,str(plan["enemy_id"]),ids,human)
			"mass_war":result=mass_war(game,manager,str(plan["enemy_id"]),ids,human)
	if bool(result.get("ok",false)):
		manager["activity"]=_plan_title(plan)
		_clear_activity_plan(game,guild);guild["next_plan_at"]=now+30.0
	return true

static func tick(game, minutes: float) -> void:
	if minutes<=0.0:return
	for guild in game.guilds.duplicate():
		var clock_error:Variant=game.get("_activity_clock_error")
		if _timed(game) and clock_error is String and not clock_error.is_empty():return
		var now:float=float(game.time_min)
		# Expiry/role-loss cleanup is independent of online officers or the
		# guild AI's next management tick. Only this plan's own overrides clear.
		var plan:Dictionary=_maintain_activity_plan(game,guild,now)
		if not plan.is_empty() and float(plan["at"])>now:
			guild["next_action"]=minf(float(guild.get("next_action",plan["at"])),float(plan["at"]))
		if float(guild.get("next_action",0.0))>now:continue
		guild["next_action"]=now+game.rng.randf_range(7.0,14.0)
		# Expire old pending invitations and applications on the same simulated clock.
		for key in ["applications","invitations"]:
			var requests: Array=guild[key]
			for i in range(requests.size()-1,-1,-1):
				if float(game.time_min)>float(requests[i].get("expires",float(requests[i].get("time",0.0))+1440.0)):
					requests.remove_at(i)
		# During a due window the frozen organizer gets the opportunity even
		# if another manager has become online/busy. Ordinary guild decisions
		# resume after the window settles, is cancelled, or expires.
		if _timed(game) and not plan.is_empty() and float(plan["at"])<=now+1.0:
			_execute_plan(game,guild);continue
		var manager: Dictionary=_npc_manager(game,guild)
		if manager.is_empty():continue
		var chief: Dictionary=_actor(game,str(guild["leader_id"]))
		if not chief.is_empty() and not _human_actor(game,str(chief["id"])) and bool(chief.get("online",false)) and not _actor_busy(game,chief):
			_auto_allocate(game,guild,chief)
			if not _actor_busy(game,chief):_auto_deputy(game,guild,chief)
			if not _actor_busy(game,chief):_auto_promote(game,guild,chief)
			if not _actor_busy(game,chief):_auto_develop(game,guild,chief)
		elif not chief.is_empty() and chief["id"]!="player" and Authority.is_deputy(guild,manager):
			# The actual NPC deputy substitutes an absent NPC chief, and has
			# the same operating permissions, never titular succession.
			_auto_allocate(game,guild,manager)
			if not _actor_busy(game,manager):_auto_promote(game,guild,manager)
			if not _actor_busy(game,manager):_auto_develop(game,guild,manager)
		if _actor_busy(game,manager):continue
		if not guild["applications"].is_empty() and _room(guild):
			var profile: Dictionary=manager.get("profile",{})
			var applicant:String=_best_application(game,guild,manager)
			var accept:bool=_admit(game,guild,manager,applicant)
			decide_application(game,manager,applicant,accept)
		if _actor_busy(game,manager):continue
		_recruit(game,guild,manager)
		if _actor_busy(game,manager):continue
		if not _execute_plan(game,guild):_schedule_plan(game,guild,manager)


static func _combat_guild_ids(ctx:Dictionary)->Array:
	var ids:Array=[str(ctx.get("guild_id",""))]
	if ctx.get("kind")!="guild_raid":ids.append(str(ctx.get("enemy_guild_id","")))
	return ids

static func _combat_pending_key(kind:String)->String:return "pending_raid" if kind=="guild_raid" else "pending_war"
static func _combat_cooldown_key(kind:String)->String:return "next_raid_at" if kind=="guild_raid" else ("next_mass_war_at" if kind=="guild_mass_war" else "next_war_at")

static func prepare_scheduled(game,actor:Dictionary,kind:String,parameters:Dictionary={},manual:bool=false)->Dictionary:
	if not _real_actor(game,actor):return _bad("Герой недоступен.")
	if not kind in COMBAT_KINDS or actor.is_empty() or (manual and str(actor.get("id",""))!="player"):return _bad("Неверный режим гильдейского боя.")
	var member_ids:Variant=parameters.get("member_ids",[])
	if not member_ids is Array:return _bad("Неверный состав.")
	var human:bool=bool(parameters.get("attend_human",false)) or str(actor["id"])=="player"
	var tournament:Variant=parameters.get("tournament")
	var exact_enemy:Variant=parameters.get("tournament_enemy_ids")
	var approved:Dictionary={}
	var is_tournament:bool=TacticExperience.has_tournament_metadata(parameters)
	if is_tournament:
		if kind=="guild_raid" or manual or parameters.has("manual") or parameters.has("controlled_ids") or parameters.has("tournament_joined_ms") or TacticExperience.has_tactical_metadata(parameters) or not parameters.has("tournament") or not parameters.has("tournament_enemy_ids") or not tournament is Dictionary or not tournament.get("epoch") is String or not tournament.get("match_id") is String or not exact_enemy is Array:return _bad("Турнир доступен только в обычном автоматическом режиме с двумя точными составами.")
		var size:int=30 if kind=="guild_mass_war" else 5
		if member_ids.size()!=size or exact_enemy.size()!=size:return _bad("В турнире нужны два полных состава.")
		if not game.has_method("tournament_authorize_reservation"):return _bad("Нет разрешённого турнира.")
		approved=game.tournament_authorize_reservation(actor,kind,parameters)
		if not approved.get("ok",false):return approved
	for key in ["tactic_plan","tactic_events","tactic_ended_by","tactic_disabled","tactic_command","tactics_receipt","tactics"]:
		if parameters.has(key):return _bad("Некорректное происхождение плана.")
	var plan:Dictionary=_prepare_raid(game,actor,int(parameters.get("raid_id",-1)),member_ids,human,true) if kind=="guild_raid" else _prepare_war(game,actor,str(parameters.get("target_guild_id","")),member_ids,kind=="guild_mass_war",human,true,exact_enemy)
	if not plan.get("ok",false):return plan
	var ctx:Dictionary=plan["context"];var rollback:Dictionary={}
	if is_tournament:
		ctx["tournament"]=tournament.duplicate(true)
		ctx["tournament_joined_ms"]=approved["joined_ms"].duplicate(true)
		if ctx["left_ids"]!=member_ids or ctx["right_ids"]!=exact_enemy:return _bad("Реальный состав турнира изменился.")
	for gid in _combat_guild_ids(ctx):
		var g:Dictionary=get_guild(game,gid)
		if g.is_empty() or not str(g.get("pending_activity","")).is_empty() or g.has("pending_activity_digest") or not str(g.get("pending_action","")).is_empty():return _bad("Гильдия уже занята.")
		var key:String=_combat_cooldown_key(kind)
		rollback[gid]={"cooldown":float(g.get(key,0.0)),"pending_activity_present":g.has("pending_activity"),"pending_activity":str(g.get("pending_activity",""))}
	ctx["rollback_guilds"]=rollback
	var ids:Array=ctx["left_ids"].duplicate()
	if kind!="guild_raid":ids.append_array(ctx["right_ids"])
	var costs:Dictionary={}
	for aid in ids:costs[aid]=int(ctx["reserved_energy"])
	plan["left"]=plan["left"].map(func(a):return Worker.project_actor(a))
	plan["right"]=plan["right"].map(func(a):return Worker.project_actor(a))
	plan["costs"]=costs
	plan["options"]={"controlled_ids":[str(actor["id"])] if manual else [],"detailed":human,"rule":"raid" if kind=="guild_raid" else "normal","starting_hp":[]}
	if not is_tournament and parameters.has("tactic_seal"):
		var quoted:Dictionary=Tactics.preview(game,guild_of(game,actor),actor,plan,manual)
		if not quoted.get("ok",false):return quoted
		if not parameters["tactic_seal"] is String or parameters["tactic_seal"]!=quoted["plan"]["seal"]:return _bad("Состав, цель, согласия или подготовка изменились. Запросите новый план.")
		ctx["tactic_plan"]=quoted["plan"].duplicate(true)
	elif not is_tournament and manual and str(actor["id"])=="player":
		# A human explicitly controls only their own turns; no claim to the
		# other fighters' ordinary AI. The canonical booking seals that right.
		ctx["tactic_plan"]=TacticExperience.seal(ctx,plan["left"],plan["right"],true,"player","human",0,{"player":true},{})
	return plan

static func tactics_preview(game,actor:Dictionary,kind:String,parameters:Dictionary={},manual:bool=false)->Dictionary:
	if not _timed(game):return _bad("План командования доступен только в каноническом расписании боёв.")
	if TacticExperience.has_tournament_metadata(parameters) or TacticExperience.has_tactical_metadata(parameters):return _bad("Нужен отдельный предварительный план обычного боя.")
	var prepared:Dictionary=prepare_scheduled(game,actor,kind,parameters,manual)
	if not prepared.get("ok",false):return prepared
	return Tactics.preview(game,guild_of(game,actor),actor,prepared,manual)

static func start_scheduled(game,actor:Dictionary,kind:String,parameters:Dictionary={},manual:bool=false)->Dictionary:
	if not _real_actor(game,actor):return _bad("Герой недоступен.")
	var plan:Dictionary=prepare_scheduled(game,actor,kind,parameters,manual)
	if not plan.get("ok",false):return plan
	var ctx:Dictionary=plan["context"]
	var result:Dictionary=Scheduler.reserve_combat(game,kind,ctx,plan["left"],plan["right"],plan["costs"],plan["options"])
	if not result.get("ok",false):return result
	var cooldown:float=float(RAIDS[int(ctx["raid_id"])]["cooldown"]) if kind=="guild_raid" else (360.0 if kind=="guild_mass_war" else 65.0)
	for gid in _combat_guild_ids(ctx):
		var g:Dictionary=get_guild(game,gid)
		g[_combat_pending_key(kind)]=ctx["nonce"];g["pending_activity"]=result["job_id"];g["pending_activity_digest"]=Worker.digest(ctx)
		g[_combat_cooldown_key(kind)]=float(game.time_min)+cooldown
	if ctx.has("tournament"):
		if not game.has_method("tournament_bind_reservation") or not game.tournament_bind_reservation(str(result["job_id"])):
			if not rollback_scheduled_start(game,str(result["job_id"])):push_error("Не удалось безопасно отменить неподтверждённый турнирный резерв.")
			return _bad("Резерв турнира не подтверждён сеткой.")
	result["pending"]=true;result["scheduled"]=true;result["title"]=ctx["title"]
	return result

static func rollback_scheduled_start(game,job_id:String)->bool:
	var job:Dictionary=Scheduler.job(game,job_id)
	var kind:String=str(job.get("kind",""));var ctx:Dictionary=job.get("context",{})
	if not kind in COMBAT_KINDS or bool(job.get("legacy",false)) or job.get("status")!="reserved":return false
	if ctx.has("tournament") and (not game.has_method("tournament_can_unbind_reservation") or not game.tournament_can_unbind_reservation(job_id,ctx)):return false
	for gid in _combat_guild_ids(ctx):
		var g:Dictionary=get_guild(game,gid)
		if g.is_empty() or g.get("pending_activity")!=job_id or g.get("pending_activity_digest")!=Worker.digest(ctx) or g.get(_combat_pending_key(kind))!=ctx.get("nonce") or not ctx.get("rollback_guilds",{}).has(gid):return false
	if not Scheduler.rollback_start(game,job_id):return false
	for gid in _combat_guild_ids(ctx):
		var g:Dictionary=get_guild(game,gid);var old:Dictionary=ctx["rollback_guilds"][gid]
		g[_combat_pending_key(kind)]="";g[_combat_cooldown_key(kind)]=old["cooldown"]
		if old["pending_activity_present"]:g["pending_activity"]=old["pending_activity"]
		else:g.erase("pending_activity")
		g.erase("pending_activity_digest")
	if ctx.has("tournament") and not game.tournament_unbind_reservation(job_id,ctx):return false
	return true

static func settle_scheduled(game,packet:Dictionary)->Dictionary:
	var id:String=str(packet.get("job_id",""));var j:Dictionary=Scheduler.job(game,id)
	var ctx:Dictionary=j.get("context",{});var kind:String=str(j.get("kind",""))
	if not kind in COMBAT_KINDS or j.get("status")!="settling" or packet.get("receipt")!=id or packet.get("kind")!=kind or packet.get("context")!=ctx or packet.get("reward_seed")!=j.get("reward_seed") or packet.get("ended_ms")!=j.get("end_ms") or int(j.get("end_ms",-1))!=Scheduler.now_ms(game) or packet.get("result")!=j.get("result") or Worker.digest(packet.get("result",{}))!=j.get("digest"):return _bad("Нет подтверждённого завершения гильдейского боя.")
	var expected:Array=ctx.get("left_ids",[]).duplicate()
	if kind!="guild_raid":expected.append_array(ctx.get("right_ids",[]))
	if j.get("real_ids")!=expected:return _bad("Неверный резерв гильдии.")
	for aid in expected:
		if int(j.get("costs",{}).get(aid,-1))!=int(ctx.get("reserved_energy",-2)):return _bad("Неверная энергия участника.")
	var original:Dictionary=packet["result"]
	if not TacticExperience.valid_mode_context(kind,ctx,bool(j.get("manual",false)),bool(j.get("legacy",false)),j.get("options",{}).get("controlled_ids",[])) or (TacticExperience.has_tournament_metadata(ctx) and TacticExperience.has_mode_metadata(original)):return _bad("Турнирный и тактический результат нельзя объединять.")
	var plan:Dictionary=ctx.get("tactic_plan",{})
	var legacy:bool=bool(j.get("legacy",false))
	if not TacticExperience.valid_result_metadata(plan,original):return _bad("Неверные поля происхождения боевого результата.")
	if not legacy and (not TacticExperience.valid_bound(plan,ctx,j["left"],j["right"],bool(j["manual"])) or original.get("tactic_seal","")!=plan.get("seal","") or not TacticExperience.valid_evidence(plan,original.get("tactic_events",[]))):return _bad("Неверное происхождение тактических решений.")
	var settled:Dictionary=_settle_combat(game,ctx,original.duplicate(true),id,int(j["reward_seed"]),legacy)
	if settled.get("ok",false) and not legacy and not plan.is_empty():
		var issuer:Dictionary=_actor(game,str(plan["issuer_id"]))
		if not issuer.is_empty():
			var target_key:String=kind+":"+str(ctx.get("raid_id",ctx.get("enemy_guild_id","")))
			var diagnostic:Dictionary=TacticExperience.diagnostics(plan,original)
			var receipt:Dictionary=TacticExperience.award(issuer,plan,original,id,target_key,float(game.time_min))
			var reason:String=str(diagnostic["qualification"])
			if not receipt.is_empty():reason="earned"
			elif reason=="qualified":
				if int(TacticExperience.view(issuer)["xp"])>=TacticExperience.MAX_XP:reason="cap"
				else:
					reason="no_credit"
					for prior in issuer.get("tactics_experience",{}).get("receipts",[]):
						if prior.get("target_key")==target_key and float(game.time_min)-float(prior.get("time",0.0))<TacticExperience.REPEAT_MINUTES:
							reason="repeat";break
			var summary:Dictionary={"issuer_id":plan["issuer_id"],"source":plan["mode"],"seal":plan["seal"],"result_digest":j["digest"],"receipt_id":id,"xp":int(receipt.get("xp",0)),"target_key":target_key,"reason":reason,"executed_count":int(diagnostic["executed_count"]),"ended_by":diagnostic["ended_by"],"diagnostic":diagnostic}
			var g:Dictionary=get_guild(game,str(ctx["guild_id"]))
			var record_key:String="last_raid" if kind=="guild_raid" else ("last_mass_war" if kind=="guild_mass_war" else "last_war")
			var record:Dictionary=g.get(record_key,{})
			# Actual zero-XP commands remain visible and auditable; no claim of
			# experience solely from the appointment or matching ordinary AI.
			settled["tactic_command"]=summary
			record["tactic_command"]=summary.duplicate(true)
			if not receipt.is_empty():
				settled["tactics_receipt"]=receipt
				record["tactics_receipt"]=receipt.duplicate(true)
	return settled

# Strictly typed, immutable noncombat quotes. Actor and affected guild locks
# hold the actual spend/custody inputs; no membership, currency, ledger, item
# or reward changes occur until the confirmed one-second job settles.
static func _args_valid(kind:String,args:Dictionary)->bool:
	var schemas:Dictionary={
		"guild_create":{"name":TYPE_STRING,"open":TYPE_BOOL},
		"guild_apply":{"guild_id":TYPE_STRING},"guild_join":{"guild_id":TYPE_STRING},"guild_leave":{},
		"guild_invite":{"target_id":TYPE_STRING},"guild_kick":{"target_id":TYPE_STRING},
		"guild_decide_application":{"applicant_id":TYPE_STRING,"accept":TYPE_BOOL},
		"guild_rank":{"target_id":TYPE_STRING,"rank":TYPE_STRING},
		"guild_deputy":{"target_id":TYPE_STRING,"appoint":TYPE_BOOL},
		"guild_contribute":{"gold":TYPE_INT},"guild_invest":{"amount":TYPE_INT},
		"guild_grant_treasury":{"target_id":TYPE_STRING,"gold":TYPE_INT},
		"guild_allocate_loot":{"item_id":TYPE_STRING,"target_id":TYPE_STRING},
		"guild_policy":{"target":TYPE_INT,"strategy":TYPE_STRING,"open_guild":TYPE_NIL,"min_level":TYPE_INT},
		"guild_attendance":{"plan_id":TYPE_STRING,"attend":TYPE_BOOL},"guild_loot_policy":{"policy":TYPE_STRING}}
	if not schemas.has(kind):return false
	var schema:Dictionary=schemas[kind]
	if schema.size()!=args.size():return false
	for key in schema:
		if not args.has(key):return false
		if key=="open_guild":
			if args[key]!=null and not args[key] is bool:return false
		elif typeof(args[key])!=int(schema[key]):return false
		if args[key] is String and (str(args[key]).is_empty() or str(args[key]).length()>180):return false
	return true

static func _action_guild_ids(game,actor:Dictionary,kind:String,args:Dictionary)->Array:
	var ids:Array=[]
	var current:Dictionary=guild_of(game,actor)
	if not current.is_empty():ids.append(str(current["id"]))
	if kind in ["guild_apply","guild_join"] and not str(args.get("guild_id","")) in ids:ids.append(str(args["guild_id"]))
	ids.sort()
	return ids

static func _find_bank_item(guild:Dictionary,id:String)->Dictionary:
	for item in guild.get("bank",[]):
		if str(item.get("id",""))==id:return item
	return {}

static func _quote_action(game,actor:Dictionary,kind:String,args:Dictionary,settling:String="")->Dictionary:
	if not _real_actor(game,actor) or not _args_valid(kind,args):return _bad("Некорректное гильдейское действие.")
	var guild:Dictionary=guild_of(game,actor);var id:String=str(actor["id"]);var target:Dictionary=_actor(game,str(args.get("target_id",args.get("applicant_id",""))))
	var ids:Array=_action_guild_ids(game,actor,kind,args)
	var hold:Dictionary={"actor_gold":0,"treasury_gold":0,"item_id":"","name":""}
	for gid in ids:
		var g:Dictionary=get_guild(game,gid)
		if g.is_empty() or (not str(g.get("pending_action","")).is_empty() and str(g.get("pending_action",""))!=settling):return _bad("Гильдия уже занята другим решением.")
	var fighting:bool=not guild.is_empty() and (not str(guild.get("pending_raid","")).is_empty() or not str(guild.get("pending_war","")).is_empty())
	var other_busy:bool=not target.is_empty() and str(target["id"])!=id and _actor_busy(game,target)
	match kind:
		"guild_create":
			var clean:String=str(args["name"]).strip_edges().left(32)
			if not guild.is_empty() or clean.length()<3 or game.guilds.size()>=MAX_GUILDS or int(actor.get("gold",0))<CREATE_COST:return _bad("Условия основания не выполнены.")
			for g in game.guilds:
				if str(g["name"]).to_lower()==clean.to_lower():return _bad("Это название уже занято.")
			var pending_count:int=0
			for j in Scheduler.ensure_data(game).get("jobs",{}).values():
				if j.get("kind")=="guild_create" and j.get("id")!=settling:
					pending_count+=1
					if str(j.get("context",{}).get("hold",{}).get("name","")).to_lower()==clean.to_lower():return _bad("Название уже зарезервировано.")
			if game.guilds.size()+pending_count>=MAX_GUILDS:return _bad("Предел гильдий.")
			hold["actor_gold"]=CREATE_COST;hold["name"]=clean
		"guild_apply":
			var dest:Dictionary=get_guild(game,str(args["guild_id"]))
			var admission:Dictionary=admission_status(game,actor,dest)
			if not admission["eligible"]:return _bad(str(admission["reason"]))
			if _find_request(dest["applications"],id)>=0:return _bad("Заявка уже ожидает рассмотрения.")
		"guild_join":
			var dest:Dictionary=get_guild(game,str(args["guild_id"]))
			if dest.is_empty() or _active_invitation_index(game,dest,id)<0 or not _can_receive_offer(game,actor,dest) or fighting:return _bad("Приглашение уже недоступно.")
			var admission:Dictionary=admission_status(game,actor,dest,true)
			if not admission["eligible"]:return _bad(str(admission["reason"]))
		"guild_leave":
			if guild.is_empty() or fighting:return _bad("Сначала завершите бой.")
			if _is_leader(guild,actor) and guild["members"].size()==1:
				if not guild["bank"].is_empty() or int(actor["gold"])>Economy.MAX_BALANCE-int(guild["treasury"]):return _bad("Казна или трофеи ещё не распределены.")
				hold["treasury_gold"]=int(guild["treasury"])
		"guild_invite":
			if not _can_manage(guild,actor) or target.is_empty() or str(target["id"])==id or not _can_receive_offer(game,target,guild) or _find_request(guild["invitations"],str(target["id"]))>=0:return _bad("Герой недоступен для приглашения.")
			var admission:Dictionary=admission_status(game,target,guild,true)
			if not admission["eligible"]:return _bad(str(admission["reason"]))
		"guild_decide_application":
			if not _can_manage(guild,actor) or _find_request(guild["applications"],str(args["applicant_id"]))<0:return _bad("Заявка недоступна.")
			if bool(args["accept"]):
				if target.is_empty() or other_busy:return _bad("Участник сейчас недоступен.")
				var admission:Dictionary=admission_status(game,target,guild)
				if not admission["eligible"]:return _bad(str(admission["reason"]))
		"guild_rank":
			if not _can_rank(guild,actor,target,str(args["rank"])) or other_busy:return _bad("Неверное назначение.")
		"guild_deputy":
			if not _is_leader(guild,actor) or not Authority.eligible(guild,target,float(game.time_min)):return _bad("Только глава назначает и отзывает заместителя.")
			if bool(args["appoint"]):
				if id!="player" and args["target_id"]=="player" and not Authority.can_offer(guild,target,float(game.time_min)):return _bad("Предложение должности недоступно.")
				if (other_busy and not (id!="player" and args["target_id"]=="player")) or guild.get("deputy_id","")==str(args["target_id"]) or not Authority.can_appoint(guild):return _bad("Назначение недоступно.")
			elif not Authority.is_deputy(guild,target):return _bad("Нет действительного назначения.")
		"guild_kick":
			if not _can_kick(guild,actor,target) or fighting or other_busy:return _bad("Исключение недоступно.")
		"guild_contribute":
			var gold:int=int(args["gold"])
			if guild.is_empty() or gold<=0 or int(actor["gold"])<gold or int(guild["treasury"])>Economy.MAX_BALANCE-gold:return _bad("Нет такой суммы или места в казне.")
			hold["actor_gold"]=gold
		"guild_invest":
			var amount:int=int(args["amount"])
			if not leader_operations(guild,actor) or amount<100 or amount>5000 or int(guild["treasury"])<amount or int(guild["level"])>=MAX_GUILD_LEVEL:return _bad("Вложение недоступно.")
			hold["treasury_gold"]=amount
		"guild_grant_treasury":
			var gold:int=int(args["gold"])
			if not leader_operations(guild,actor) or target.is_empty() or guild_of(game,target)!=guild or gold<=0 or int(guild["treasury"])<gold or int(target["gold"])>Economy.MAX_BALANCE-gold or other_busy:return _bad("Выдача золота недоступна.")
			hold["treasury_gold"]=gold
		"guild_allocate_loot":
			if not leader_operations(guild,actor) or target.is_empty() or guild_of(game,target)!=guild or other_busy or _find_bank_item(guild,str(args["item_id"])).is_empty() or not Economy.find_item(target,str(args["item_id"])).is_empty():return _bad("Трофей или получатель недоступен.")
			hold["item_id"]=str(args["item_id"])
		"guild_policy":
			var count:int=int(args["target"])
			if not leader_operations(guild,actor) or count<3 or count>capacity(guild) or not args["strategy"] in ["elite","balanced","mass"]:return _bad("Политика набора недоступна.")
		"guild_loot_policy":
			if not leader_operations(guild,actor) or fighting or not args["policy"] in ["need_contribution","need","contribution","leader_share"]:return _bad("Правило трофеев недоступно.")
		"guild_attendance":
			if guild.is_empty() or not _plan_valid(guild,float(game.time_min)):return _bad("Гильдейское окно недоступно.")
			var plan:Dictionary=guild["activity_plan"]
			if str(plan["id"])!=str(args["plan_id"]):return _bad("Гильдейское окно изменилось.")
			if bool(args["attend"]):
				var reserved:Array=plan.get("reserved_ids",[])
				if id==str(plan.get("manager_id","")) or int(actor["level"])<int(plan["min_level"]) or (not id in reserved and reserved.size()>=maxi(1,int(plan["max_members"])-1)):return _bad("Место участия недоступно.")
				if _team_conflict(game,actor,float(plan["at"])):return _bad("Уже есть добровольная запись команды в это время.")
				if id!="player" and not World.attendance_option(game,actor,float(plan["at"]),5.0).get("possible",false):return _bad("Действительное окно героя не совпадает.")
		_:return _bad("Неизвестное действие.")
	return _ok({"guild_ids":ids,"hold":hold})

static func _action_marker(id:String,ctx:Dictionary)->Dictionary:return {"job_id":id,"digest":Worker.digest(ctx)}

static func start_scheduled_action(game,actor:Dictionary,kind:String,args:Dictionary={})->Dictionary:
	if not _real_actor(game,actor):return _bad("Герой недоступен.")
	if not _timed(game) or actor.is_empty() or (actor["id"]!="player" and not bool(actor.get("online",false))) or _actor_busy(game,actor):return _bad("Герой сейчас недоступен.")
	var quote:Dictionary=_quote_action(game,actor,kind,args)
	if not quote.get("ok",false):return quote
	var ctx:Dictionary={"kind":kind,"actor_id":str(actor["id"]),"args":args.duplicate(true),"guild_ids":quote["guild_ids"],"hold":quote["hold"]}
	var result:Dictionary=Scheduler.reserve_activity(game,kind,ctx,[str(actor["id"])],{},1)
	if not result.get("ok",false):return result
	for gid in ctx["guild_ids"]:get_guild(game,gid)["pending_action"]=result["job_id"]
	actor["guild_pending_action"]=_action_marker(str(result["job_id"]),ctx)
	result["pending"]=true;result["scheduled"]=true;return result

static func _action_execution_allowed(game,actor:Dictionary,id:String,kind:String)->bool:
	var j:Dictionary=Scheduler.job(game,id)
	var ctx:Dictionary=j.get("context",{})
	# Actual accept-invite transfer may internally execute the source leave.
	return j.get("status")=="settling" and ctx.get("actor_id")==actor.get("id") and actor.get("guild_pending_action")==_action_marker(id,ctx) and (ctx.get("kind")==kind or (ctx.get("kind")=="guild_join" and kind=="guild_leave"))

static func _release_action(game,actor:Dictionary,id:String,ctx:Dictionary)->void:
	for gid in ctx["guild_ids"]:
		var guild:Dictionary=get_guild(game,str(gid))
		if not guild.is_empty() and str(guild.get("pending_action",""))==id:guild.erase("pending_action")
	if actor.get("guild_pending_action")==_action_marker(id,ctx):actor.erase("guild_pending_action")

static func rollback_scheduled_action_start(game,job_id:String)->bool:
	var job:Dictionary=Scheduler.job(game,job_id);var ctx:Dictionary=job.get("context",{})
	var actor:Dictionary=_actor(game,str(ctx.get("actor_id","")))
	if not job.get("kind") in ACTION_KINDS or actor.is_empty() or actor.get("guild_pending_action")!=_action_marker(job_id,ctx):return false
	for gid in ctx.get("guild_ids",[]):
		if get_guild(game,str(gid)).get("pending_action")!=job_id:return false
	if not Scheduler.rollback_start(game,job_id):return false
	_release_action(game,actor,job_id,ctx);return true

static func _execute_action(game,a:Dictionary,kind:String,args:Dictionary,id:String)->Dictionary:
	match kind:
		"guild_create":return create(game,a,args["name"],args["open"],id)
		"guild_apply":return apply(game,a,args["guild_id"],id)
		"guild_join":return accept_invite(game,a,args["guild_id"],id)
		"guild_leave":return leave(game,a,id)
		"guild_invite":return invite(game,a,args["target_id"],id)
		"guild_decide_application":return decide_application(game,a,args["applicant_id"],args["accept"],id)
		"guild_kick":return kick(game,a,args["target_id"],id)
		"guild_rank":return set_rank(game,a,args["target_id"],args["rank"],id)
		"guild_deputy":return set_deputy(game,a,args["target_id"],args["appoint"],id)
		"guild_contribute":return contribute(game,a,args["gold"],id)
		"guild_invest":return invest(game,a,args["amount"],id)
		"guild_grant_treasury":return grant_treasury(game,a,args["target_id"],args["gold"],id)
		"guild_allocate_loot":return allocate_loot(game,a,args["item_id"],args["target_id"],id)
		"guild_policy":return set_recruit_policy(game,a,args["target"],args["strategy"],args["open_guild"],args["min_level"],id)
		"guild_attendance":return set_attendance(game,a,args["plan_id"],args["attend"],id)
		"guild_loot_policy":return set_loot_policy(game,a,args["policy"],id)
	return _bad("Неизвестное гильдейское действие.")

static func _player_guild_mutation_scope(game,ctx:Dictionary)->Array:
	if game.player.is_empty() or str(ctx["actor_id"])=="player" or not str(ctx["kind"]) in ["guild_create","guild_apply","guild_join","guild_leave","guild_invite","guild_decide_application","guild_rank","guild_kick"]:return []
	var ids:Array=ctx["guild_ids"].duplicate()
	# Joining/founding anywhere also removes the actor's requests in other guilds.
	# Include the player's own guild only if that specific request was present.
	var own:Dictionary=guild_of(game,game.player)
	if not own.is_empty() and not str(own["id"]) in ids and str(ctx["kind"]) in ["guild_create","guild_apply","guild_join","guild_decide_application"]:
		var applicant:String=str(ctx["args"].get("applicant_id",ctx["actor_id"]))
		if _find_request(own["applications"],applicant)>=0 or _find_request(own["invitations"],applicant)>=0:ids.append(str(own["id"]))
	return ids

static func _player_guild_mutation_view(game,ids:Array)->Dictionary:
	var actor:Dictionary=game.player;var own:Dictionary=guild_of(game,actor)
	var state:Dictionary={"membership":[str(own.get("id","")),_rank(actor),actor.get("guild_joined_at",0.0)]}
	for gid in ids:
		var g:Dictionary=get_guild(game,str(gid))
		if g.is_empty():continue
		if str(gid)==str(own.get("id","")):
			var roster:Array=[]
			for member in members(game,str(gid)):roster.append([str(member["id"]),_rank(member)])
			state[str(gid)]=[roster,g.get("applications",[]).duplicate(true),g.get("invitations",[]).duplicate(true),str(g.get("leader_id",""))]
		else:
			var requests:Dictionary={}
			for key in ["applications","invitations"]:
				var rows:Array=g.get(key,[]);var index:int=_find_request(rows,"player")
				if index>=0:requests[key]=rows[index].duplicate(true)
			if not requests.is_empty():state[str(gid)]=requests
	return state

static func settle_scheduled_action(game,packet:Dictionary)->Dictionary:
	var id:String=str(packet.get("job_id",""));var j:Dictionary=Scheduler.job(game,id)
	var kind:String=str(j.get("kind",""));var ctx:Dictionary=j.get("context",{})
	var a:Dictionary=_actor(game,str(ctx.get("actor_id","")))
	if a.is_empty() or not kind in ACTION_KINDS or j.get("status")!="settling" or packet.get("receipt")!=id or packet.get("context")!=ctx or packet.get("kind")!=kind or packet.get("reward_seed")!=j.get("reward_seed") or packet.get("result")!=j.get("result") or int(j.get("end_ms",-1))!=Scheduler.now_ms(game) or a.get("guild_pending_action")!=_action_marker(id,ctx) or j.get("real_ids")!=[str(a["id"])] or not _args_valid(kind,ctx.get("args",{})):return _bad("Неверное подтверждение гильдейского действия.")
	for gid in ctx.get("guild_ids",[]):
		if get_guild(game,str(gid)).get("pending_action")!=id:return _bad("Резерв гильдии нарушен.")
	var quote:Dictionary=_quote_action(game,a,kind,ctx["args"],id)
	var prior_gid:String=str(a.get("guild_id",""))
	# Legitimate changes in availability during the second (other actor
	# accepted a different offer, e.g.) finish as a failed action, no reward.
	var result:Dictionary=_bad(str(quote.get("error","Условия решения изменились.")) if not quote.get("ok",false) else "Условия решения изменились.")
	if quote.get("ok",false) and quote["guild_ids"]==ctx["guild_ids"] and quote["hold"]==ctx["hold"]:
		var observed:Array=_player_guild_mutation_scope(game,ctx)
		var before:Dictionary=_player_guild_mutation_view(game,observed) if not observed.is_empty() else {}
		result=_execute_action(game,a,kind,ctx["args"],id)
		if result.get("ok",false) and not observed.is_empty() and before!=_player_guild_mutation_view(game,observed):
			result["player_guild_changed"]=true
	_release_action(game,a,id,ctx)
	if result.get("ok",false) and prior_gid!=str(a.get("guild_id","")) and not str(a.get("guild_id","")).is_empty():
		var g:Dictionary=guild_of(game,a);var chief:Dictionary=_actor(game,str(g.get("leader_id","")))
		if not chief.is_empty() and chief["id"]!=a["id"]:Relations.interaction(game,a,chief,"guild_join",0.035,0.0)
	result["canonical_job_id"]=id;result["start_ms"]=int(packet["start_ms"]);result["ended_ms"]=int(packet["ended_ms"]);result["canonical_duration_ms"]=int(packet["duration_ms"])
	return _ok({"result":result,"actor_id":str(a["id"]),"action":{"kind":kind,"args":ctx["args"].duplicate(true)}})

# Strict loader cross-check: every new guild reservation has exactly its
# own scheduler job and canonical member/custody markers. A legacy manual
# journal is still valid, with no manufactured timing or reward receipt.
static func _valid_combat_context(by_id:Dictionary,ctx:Variant,actor_ids:Dictionary,job:Dictionary={},legacy:bool=false)->bool:
	if not ctx is Dictionary or not ctx.get("kind") in COMBAT_KINDS or not ctx.get("nonce") is String or str(ctx["nonce"]).is_empty() or not ctx.get("left_ids") is Array or not ctx.get("right_ids") is Array:return false
	var kind:String=ctx["kind"];var guild:Dictionary=by_id.get(str(ctx.get("guild_id","")),{})
	if not TacticExperience.valid_mode_context(kind,ctx,bool(job.get("manual",false)),legacy or job.is_empty(),job.get("options",{}).get("controlled_ids",[])):return false
	if guild.is_empty() or guild.get(_combat_pending_key(kind))!=ctx["nonce"] or not ctx.get("actor_id") in ctx["left_ids"] or ctx.get("participants")!=ctx["left_ids"]:return false
	var minimum:int=3;var maximum:int=5;var energy:int=15
	var rival:Dictionary={}
	if kind=="guild_raid":
		if not ctx.get("raid_id") is int or int(ctx["raid_id"])<0 or int(ctx["raid_id"])>=RAIDS.size():return false
		var cfg:Dictionary=RAIDS[int(ctx["raid_id"])]
		minimum=int(cfg["min_members"]);maximum=int(cfg["max_members"]);energy=int(cfg["energy"])
		if ctx["right_ids"]!=[str(Combat.raid_boss(cfg)["id"])]:return false
	else:
		rival=by_id.get(str(ctx.get("enemy_guild_id","")),{})
		if rival.is_empty() or rival==guild or rival.get("pending_war")!=ctx["nonce"]:return false
		if kind=="guild_mass_war":minimum=30;maximum=30;energy=25
		if bool(ctx.get("mass_mode",false))!=(kind=="guild_mass_war") or ctx["right_ids"].size()!=ctx["left_ids"].size():return false
	if ctx["left_ids"].size()<minimum or ctx["left_ids"].size()>maximum or ctx.get("reserved_energy")!=energy:return false
	var seen:Dictionary={}
	for id in ctx["left_ids"]:
		if not id is String or seen.has(id) or not actor_ids.has(id) or not id in guild.get("members",[]):return false
		seen[id]=true
	for id in ctx["right_ids"]:
		if not id is String or seen.has(id):return false
		if kind!="guild_raid":
			if not actor_ids.has(id) or not id in rival.get("members",[]):return false
		elif actor_ids.has(id):return false
		seen[id]=true
	if job.is_empty():
		for gid in _combat_guild_ids(ctx):
			if not str(by_id[gid].get("pending_activity","")).is_empty():return false
		return true
	var ids:Array=ctx["left_ids"].duplicate()
	if kind!="guild_raid":ids.append_array(ctx["right_ids"])
	if job.get("kind")!=kind or job.get("real_ids")!=ids or job.get("context")!=ctx or bool(job.get("legacy",false))!=legacy or not job.get("costs") is Dictionary:return false
	for aid in ids:
		if job["costs"].get(aid)!=energy:return false
	for gid in _combat_guild_ids(ctx):
		var g:Dictionary=by_id[gid]
		if legacy:
			if not str(g.get("pending_activity","")).is_empty():return false
		else:
			if g.get("pending_activity")!=job.get("id") or g.get("pending_activity_digest")!=Worker.digest(ctx) or not ctx.get("rollback_guilds") is Dictionary:return false
			var old:Variant=ctx["rollback_guilds"].get(gid)
			if not old is Dictionary or not old.get("pending_activity_present") is bool or old.get("pending_activity")!="" or not (old.get("cooldown") is float or old.get("cooldown") is int) or not is_finite(float(old["cooldown"])):return false
	if not legacy and kind=="guild_raid" and not ctx.get("loot_policy") in ["need_contribution","need","contribution","leader_share"]:return false
	var plan:Variant=ctx.get("tactic_plan",{})
	if not legacy and not TacticExperience.valid_bound(plan,ctx,job.get("left",[]),job.get("right",[]),bool(job.get("manual",false))):return false
	if not legacy and not plan.is_empty() and plan["mode"]=="npc":
		# Loaded custody must not assert a future/nonexistent appointment.
		# Later revocation or replacement is legal; retain frozen authority.
		var authorization:Dictionary=plan["authorization"]
		if authorization.has("deputy") and not Authority.frozen_valid(guild,authorization["deputy"],ctx.get("started_at")):return false
		var appointment:Dictionary=authorization["appointment"]
		if appointment.has("deputy_authority") and not Authority.frozen_valid(guild,appointment["deputy_authority"],ctx.get("started_at")):return false
		var state:Dictionary=guild.get("tactics_appointment",{})
		if int(state.get("revision",0))<int(plan["revision"]):return false
		var active:Dictionary=state.get("active",{})
		if int(state.get("revision",0))==int(plan["revision"]) and active!=plan["authorization"]["appointment"]:return false
		if active.get("revision")==plan["revision"] and active!=plan["authorization"]["appointment"]:return false
		var last:Dictionary=state.get("last",{})
		if last.get("kind") in ["revoked","resigned"] and last.get("npc_id") in [plan["issuer_id"],ctx["actor_id"]] and float(last.get("time",0.0))<float(ctx.get("started_at",0.0)) and int(state.get("revision",0))>int(plan["revision"]):return false
	return true

static func _valid_action_job(by_id:Dictionary,job:Dictionary,actor_ids:Dictionary,actors_by_id:Dictionary)->bool:
	var kind:String=str(job.get("kind",""));var ctx:Variant=job.get("context",{})
	if not kind in ACTION_KINDS or not ctx is Dictionary or ctx.get("kind")!=kind or not ctx.get("actor_id") is String or not actor_ids.has(ctx["actor_id"]) or not ctx.get("args") is Dictionary or not _args_valid(kind,ctx["args"]) or not ctx.get("guild_ids") is Array or not ctx.get("hold") is Dictionary:return false
	var actor_id:String=ctx["actor_id"];var args:Dictionary=ctx["args"];var hold:Dictionary=ctx["hold"]
	if job.get("real_ids")!=[actor_id] or job.get("category")!="noncombat" or int(job.get("duration_ms",-1))!=1000 or job.get("result")!={"interaction_units":1} or not job.get("costs") is Dictionary:return false
	for amount in job["costs"].values():
		if amount!=0:return false
	if hold.size()!=4 or not hold.get("actor_gold") is int or int(hold["actor_gold"])<0 or not hold.get("treasury_gold") is int or int(hold["treasury_gold"])<0 or not hold.get("item_id") is String or not hold.get("name") is String:return false
	var actor:Dictionary=actors_by_id.get(actor_id,{})
	var source:Dictionary={}
	for g in by_id.values():
		if actor_id in g.get("members",[]):source=g;break
	var ids:Array=[]
	if not source.is_empty():ids.append(str(source["id"]))
	if kind in ["guild_apply","guild_join"] and not str(args["guild_id"]) in ids:ids.append(str(args["guild_id"]))
	ids.sort()
	if ids!=ctx["guild_ids"]:return false
	for gid in ids:
		if not by_id.has(gid) or by_id[gid].get("pending_action")!=job.get("id"):return false
	var expected:Dictionary={"actor_gold":0,"treasury_gold":0,"item_id":"","name":""}
	match kind:
		"guild_create":
			if not source.is_empty():return false
			expected["actor_gold"]=CREATE_COST;expected["name"]=str(args["name"]).strip_edges().left(32)
			if str(expected["name"]).length()<3:return false
			for g in by_id.values():
				if str(g["name"]).to_lower()==str(expected["name"]).to_lower():return false
		"guild_deputy":
			if source.is_empty() or source.get("leader_id")!=actor_id or not args["target_id"] in source.get("members",[]) or args["target_id"]==actor_id:return false
			if bool(args["appoint"])==(source.get("deputy_id","")==args["target_id"]):return false
			if not actors_by_id.is_empty():
				if not Authority.is_leader(source,actor):return false
				var target:Dictionary=actors_by_id.get(args["target_id"],{})
				if not Authority.eligible(source,target,Scheduler.to_minutes(int(job.get("start_ms",-1)))):return false
				if bool(args["appoint"]) and not Authority.can_appoint(source):return false
				if bool(args["appoint"]) and actor_id!="player" and args["target_id"]=="player" and not Authority.can_offer(source,target,Scheduler.to_minutes(int(job.get("start_ms",-1)))):return false
				if not bool(args["appoint"]) and not Authority.is_deputy(source,target):return false
		"guild_contribute":expected["actor_gold"]=args["gold"]
		"guild_invest":expected["treasury_gold"]=args["amount"]
		"guild_grant_treasury":expected["treasury_gold"]=args["gold"]
		"guild_allocate_loot":expected["item_id"]=args["item_id"]
		"guild_leave":
			if source.is_empty():return false
			if source["leader_id"]==actor_id and source["members"].size()==1:expected["treasury_gold"]=int(source["treasury"])
	if expected!=hold:return false
	if int(hold["treasury_gold"])>int(source.get("treasury",0)):return false
	if not str(hold["item_id"]).is_empty() and _find_bank_item(source,str(hold["item_id"])).is_empty():return false
	if not actors_by_id.is_empty() and (actor.is_empty() or actor.get("guild_pending_action")!=_action_marker(str(job.get("id","")),ctx) or int(actor.get("gold",0))<int(hold["actor_gold"])):return false
	return true

static func validate_scheduled(guilds:Array,activity_data:Dictionary,actor_ids:Dictionary,manual:Dictionary={},actors_by_id:Dictionary={})->bool:
	var jobs:Variant=activity_data.get("jobs",{})
	if not jobs is Dictionary:return false
	var by_id:Dictionary={};var matched:Dictionary={};var actor_actions:Dictionary={};var names:Dictionary={}
	for g in guilds:
		if not g is Dictionary or not g.get("id") is String or by_id.has(g["id"]):return false
		by_id[g["id"]]=g
	var legacy_ctx:Variant=manual.get("context",{})
	if not legacy_ctx is Dictionary:return false
	var manual_legacy:bool=false
	for jid in jobs:
		var j:Variant=jobs[jid]
		if not j is Dictionary:return false
		var kind:String=str(j.get("kind",""))
		if kind in COMBAT_KINDS:
			if not _valid_combat_context(by_id,j.get("context"),actor_ids,j,bool(j.get("legacy",false))):return false
			for gid in _combat_guild_ids(j["context"]):
				var tag:String=str(gid)+":combat"
				if matched.has(tag):return false
				matched[tag]=jid
		elif kind in ACTION_KINDS:
			if not _valid_action_job(by_id,j,actor_ids,actors_by_id):return false
			var ctx:Dictionary=j["context"];var aid:String=ctx["actor_id"]
			if actor_actions.has(aid):return false
			actor_actions[aid]=jid
			var name:String=str(ctx["hold"]["name"]).to_lower()
			if not name.is_empty():
				if names.has(name):return false
				names[name]=true
			for gid in ctx["guild_ids"]:
				var tag:String=str(gid)+":action"
				if matched.has(tag):return false
				matched[tag]=jid
	if by_id.size()+names.size()>MAX_GUILDS:return false
	for gid in by_id:
		var g:Dictionary=by_id[gid]
		var pending_action:String=str(g.get("pending_action",""))
		if pending_action!=str(matched.get(str(gid)+":action","")):return false
		var raid:String=str(g.get("pending_raid",""));var war:String=str(g.get("pending_war",""));var pending:String=str(g.get("pending_activity",""))
		if not raid.is_empty() and not war.is_empty():return false
		var tag:String=str(gid)+":combat"
		if matched.has(tag):
			var job:Dictionary=jobs[matched[tag]]
			if bool(job.get("legacy",false)):
				if not pending.is_empty():return false
			elif pending!=str(matched[tag]):return false
		elif not pending.is_empty() or g.has("pending_activity_digest"):return false
		elif not raid.is_empty() or not war.is_empty():
			if not _valid_combat_context(by_id,legacy_ctx,actor_ids) or not gid in _combat_guild_ids(legacy_ctx):return false
			var session:Variant=manual.get("session",{})
			if not session is Dictionary or not session.get("initial_units") is Array:return false
			var left:Array=[];var right:Array=[]
			for row in session["initial_units"]:
				if not row is Dictionary or not row.get("id") is String or not row.get("side") is int:return false
				(left if row["side"]==0 else right).append(row["id"])
			if left!=legacy_ctx["left_ids"] or right!=legacy_ctx["right_ids"]:return false
			manual_legacy=true
	if legacy_ctx.get("kind") in COMBAT_KINDS and not manual_legacy:
		var jid:String=str(manual.get("activity_job_id",""))
		# Adopted old manual context can still retain the original nonce.
		var found:bool=false
		for j in jobs.values():
			if j.get("kind")==legacy_ctx.get("kind") and j.get("context",{}).get("nonce")==legacy_ctx.get("nonce") and bool(j.get("manual",false)) and (bool(j.get("legacy",false)) or jid==j.get("id")):found=true;break
		if not found:return false
	for aid in actors_by_id:
		var a:Dictionary=actors_by_id[aid]
		if actor_actions.has(aid):
			var jid:String=str(actor_actions[aid])
			if a.get("guild_pending_action")!=_action_marker(jid,jobs[jid]["context"]):return false
		elif a.has("guild_pending_action"):return false
	return true
