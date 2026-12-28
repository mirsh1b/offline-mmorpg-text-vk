extends RefCounted
## Canonical, serialized activity reservation and completion queue.
## Game owns the chronological clock, mode-specific validation/settlement,
## save transactions and UI. No actor state or reward is changed on a worker.
const Tactics=preload("res://scripts/tactics_experience.gd")
const Combat=preload("res://scripts/combat.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Physiology=preload("res://scripts/rest_physiology.gd")
const DueIndex=preload("res://scripts/activity_due_index.gd")
const DUE_INDEX_META: StringName=&"_rubezh_activity_due_index"
const DUE_INDEX_MIN_JOBS:int=32
const VERSION=1
const MS_PER_MINUTE=60000
const MS_PER_INITIATIVE=1000 # 1 logical initiative unit = 1 simulated second.
const MANUAL_GRACE_MS=60000
const MIN_COMBAT_MS=1
const RECEIPT_LIMIT=1024
const MAX_INTERACTION_UNITS=10000
const MODES=["dungeon","tower","boss","arena","party_dungeon","team_arena_2v2","team_arena_5v5","guild_raid","guild_war","guild_mass_war"]
const NONCOMBAT=["rest","sleep","pack_open","pack_buy","equip","quick_equip","unequip","cosmetic_equip","title_equip","formation","upgrade","sell","sell_rarity","buy_gear","buy_crystals","daily","collection_claim","tower_claim","auction_list","auction_buy","auction_bid","auction_cancel","auction_claim","guild_create","guild_apply","guild_invite","guild_join","guild_leave","guild_rank","guild_deputy","guild_contribute","guild_invest","guild_allocate_loot","guild_grant_treasury","guild_policy","guild_loot_policy","guild_decide_application","guild_kick","guild_attendance","party_create","party_set_goal","party_offer_help","party_friend_offer","party_invite","party_join","party_respond_invite","party_decide_application","party_leave","party_kick","party_disband","team_create","team_apply","team_recruit","team_decide_application","team_leave","team_disband","team_schedule","team_defense","team_attendance","chat_reply"]
const STATUSES=["reserved","computing","timed","manual_turn","manual_wait"]

static func _bad(message:String)->Dictionary:return {"ok":false,"error":message}
static func _ok(data:Dictionary={})->Dictionary:
	data["ok"]=true;data["error"]="";return data
static func to_ms(minutes:float)->int:return maxi(0,roundi(minutes*MS_PER_MINUTE))
static func to_minutes(ms:int)->float:return float(ms)/MS_PER_MINUTE
static func now_ms(game)->int:return to_ms(float(game.time_min))
static func _numeric(value:Variant)->bool:return (value is int or value is float) and is_finite(float(value))
static func _initiative(value:Dictionary)->float:
	var logical:Variant=value.get("canonical_duration",value.get("duration",value.get("time",-1)))
	if not _numeric(logical) or float(logical)<0 or float(logical)>1000000.0:return -1.0
	if value.has("duration_unit") and str(value["duration_unit"])!="initiative":return -1.0
	for field in ["canonical_duration","duration","time"]:
		if value.has(field) and (not _numeric(value[field]) or not is_equal_approx(float(value[field]),float(logical))):return -1.0
	return float(logical)
static func duration_ms(value:Dictionary)->int:
	var logical=_initiative(value)
	return -1 if logical<0.0 else maxi(MIN_COMBAT_MS,ceili(logical*MS_PER_INITIATIVE))
static func noncombat_duration_ms(kind:String,units:int=1)->int:
	# One canonical interaction second, not a render animation. Multiple
	# opened/purchased packs or modified slots take one genuine interaction
	# per unit; actual rest uses the selected 5–15 game minutes.
	if not kind in NONCOMBAT:return -1
	if kind=="rest":return units*MS_PER_MINUTE if units>=5 and units<=15 else -1
	if kind=="sleep":return units*MS_PER_MINUTE if units>=360 and units<=480 else -1
	# Actual bulk count only; never silently shorten a real transaction.
	return units*1000 if units>=1 and units<=MAX_INTERACTION_UNITS else -1
static func new_state(seed:int)->Dictionary:
	var rng=RandomNumberGenerator.new();rng.seed=seed ^ 0xA710CE59
	return {"version":VERSION,"seq":0,"rng_seed":rng.seed,"rng_state":rng.state,"jobs":{},"busy":{},"defense_busy":{},"physiology":{},"receipts":[],"last_completed_ms":-1}
static func ensure_data(game)->Dictionary:
	var data:Variant=game.get("activity_data")
	if data is Dictionary and not data.is_empty():return data
	var fresh=new_state(int(game.rng.seed));game.set("activity_data",fresh);return fresh
# Per-Game metadata is private runtime state, never saved or shared with a
# pure Worker. Keep all ordering/settlement checks on the canonical job map.
static func _sync_due_index(game,data:Dictionary,id:String)->void:
	if not game.has_meta(DUE_INDEX_META):return
	var index:Variant=game.get_meta(DUE_INDEX_META)
	if not index is DueIndex or not index.sync(data["jobs"],id):game.remove_meta(DUE_INDEX_META)

static func _rng(data:Dictionary)->RandomNumberGenerator:
	var rng=RandomNumberGenerator.new();rng.seed=int(data["rng_seed"]);rng.state=int(data["rng_state"]);return rng
static func _ref(data:Dictionary,id:String)->Dictionary:return data["jobs"].get(id,{})
static func job(game,id:String)->Dictionary:return _ref(ensure_data(game),id).duplicate(true)
static func active_busy(game,id:String)->bool:return ensure_data(game)["busy"].has(id)
static func is_defense_busy(game,id:String)->bool:return ensure_data(game).get("defense_busy",{}).has(id)
static func is_busy(game,id:String)->bool:
	var data=ensure_data(game)
	return data["busy"].has(id) or data.get("defense_busy",{}).has(id)
static func busy_job(game,id:String)->String:
	var data=ensure_data(game)
	return str(data["busy"].get(id,data.get("defense_busy",{}).get(id,"")))
static func busy_until_ms(game,id:String)->int:
	var data=ensure_data(game);var j=_ref(data,str(data["busy"].get(id,data.get("defense_busy",{}).get(id,""))))
	# Sleep/rest owns active occupation; a defensive encounter may run
	# concurrently via its independent one-at-a-time passive lock.
	# Always use is_busy as the active-action guard, not a due timestamp.
	return int(j.get("due_ms",-1))
static func _rest_kind(kind:String)->bool:return kind in ["rest","sleep"]
static func _passive_allowed(data:Dictionary,id:String)->bool:
	if data.get("defense_busy",{}).has(id):return false
	var active=_ref(data,str(data["busy"].get(id,"")))
	return active.is_empty() if not data["busy"].has(id) else (not active.is_empty() and _rest_kind(str(active.get("kind",""))))
static func can_passive_defend(game,id:String)->bool:
	return not _actual(game,id).is_empty() and _passive_allowed(ensure_data(game),id)
static func _passives(j:Dictionary)->Array:return j.get("passive_ids",[])
static func _lock_for(data:Dictionary,j:Dictionary,id:String)->String:
	return str(data.get("defense_busy",{}).get(id,"")) if id in _passives(j) else str(data["busy"].get(id,""))
static func _locks_match(data:Dictionary,j:Dictionary)->bool:
	for id in j["real_ids"]:
		if _lock_for(data,j,id)!=j["id"]:return false
	return true
static func _release_locks(data:Dictionary,j:Dictionary)->void:
	for id in j["real_ids"]:
		if id in _passives(j):data["defense_busy"].erase(id)
		else:data["busy"].erase(id)
static func _actual(game,id:String)->Dictionary:
	var a:Dictionary=game.get_actor(id)
	return a if not a.is_empty() and str(a.get("id",""))==id else {}
static func _actor_energy(game,a:Dictionary)->float:
	if game.has_method("_energy_value"):return float(game._energy_value(a))
	return float(game.energy_of(a))
static func _unique(ids:Array)->bool:
	var seen:Dictionary={}
	for id in ids:
		if not id is String or str(id).is_empty() or seen.has(id):return false
		seen[id]=true
	return true
static func _plain_context(context:Dictionary)->bool:return Worker.plain(context)
static func _physiology_enabled(game)->bool:
	return game.has_method("activity_physiology_enabled") and bool(game.activity_physiology_enabled())
static func _origin_ms(game)->int:
	return maxi(0,roundi((float(game.calendar_minutes())-float(game.time_min))*MS_PER_MINUTE)) if game.has_method("calendar_minutes") else 0
static func _presence_mode(game,id:String)->String:
	if id=="player":return "off_duty" if bool(game.get("offline_catchup_active")) else "awake"
	return "awake" if bool(_actual(game,id).get("online",false)) else "off_duty"
static func physiology_view(game,id:String)->Dictionary:
	if _actual(game,id).is_empty():return _bad("Герой не найден.")
	var data=ensure_data(game);var record:Dictionary=data.get("physiology",{}).get(id,{})
	return Physiology.view(record,now_ms(game),_origin_ms(game),_presence_mode(game,id))
static func transition_presence(game,id:String,online:bool)->Dictionary:
	# Called at actual login/logout and human offline-catch-up boundaries. A
	# started active job continues to occupy its participants until due; a
	# sleep/rest job remains true rest even if the participant logs out.
	if not _physiology_enabled(game):return _ok({"disabled":true})
	if _actual(game,id).is_empty():return _bad("Герой не найден.")
	var data=ensure_data(game)
	if data["busy"].has(id):return _ok({"deferred":true})
	if not data.has("physiology"):data["physiology"]={}
	var state:Dictionary=data["physiology"].get(id,{})
	var mode:String="awake" if online else "off_duty"
	if mode!=_presence_mode(game,id):return _bad("Состояние отдыха должно совпасть с фактическим входом или выходом героя.")
	var record=Physiology.transition(state,now_ms(game),_origin_ms(game),mode,mode)
	if record.is_empty():return _bad("Некорректное состояние отдыха.")
	data["physiology"][id]=record
	return _ok({"mode":mode})
static func _prepare_physiology(game,data:Dictionary,kind:String,participants:Array,passive:Array,legacy:bool=false)->Dictionary:
	var before:Dictionary={};var after:Dictionary={}
	if not _physiology_enabled(game):return _ok({"before":before,"after":after,"applied":false})
	var origin=_origin_ms(game);var at=now_ms(game);var phys:Dictionary=data.get("physiology",{})
	for id in participants:
		if id in passive:continue # simulated defense neither wakes nor tires the owner
		var state:Variant=phys.get(id,{})
		if not state is Dictionary:return _bad("Некорректное состояние отдыха.")
		var observed=_presence_mode(game,id)
		var current=Physiology.view(state,at,origin,observed)
		if not current.get("ok",false):return _bad("Некорректное состояние отдыха.")
		if not _rest_kind(kind) and not legacy and not current.get("can_active",true):return _bad("Герой исчерпал 16 игровых часов бодрствования. Нужен отдых: "+str(_actual(game,id).get("nick",id)))
		var mode=kind if _rest_kind(kind) else "awake"
		var projected=Physiology.transition(state,at,origin,mode,observed)
		if projected.is_empty():return _bad("Не удалось подтвердить физиологическое состояние.")
		before[id]={"present":phys.has(id),"record":state.duplicate(true)};after[id]=projected
	return _ok({"before":before,"after":after,"applied":true})
static func _prepare_costs(game,data:Dictionary,participants:Array,costs:Dictionary,kind:String,passive:Array=[]) ->Dictionary:
	if participants.is_empty() or not _unique(participants) or not _unique(passive):return _bad("Нужны уникальные реальные участники.")
	var before:Dictionary={};var normalized:Dictionary={}
	for id in passive:
		if not id in participants:return _bad("Неверный пассивный защитник.")
	for id in costs:
		if not id in participants or not costs[id] is int or int(costs[id])<0 or int(costs[id])>100:return _bad("Недопустимый резерв энергии.")
	for id in participants:
		var a=_actual(game,id)
		if a.is_empty():return _bad("Участник не найден: "+id)
		var cost:int=int(costs.get(id,0))
		if id in passive:
			if cost!=0 or not _passive_allowed(data,id):return _bad("Защитник уже занят несовместимым боем: "+str(a.get("nick",id)))
			normalized[id]=0;continue
		if data["busy"].has(id) or (data.get("defense_busy",{}).has(id) and not _rest_kind(kind)):return _bad("Герой уже занят другим действием: "+str(a.get("nick",id)))
		var energy=_actor_energy(game,a)
		if not is_finite(energy) or energy+0.00001<float(cost):return _bad("Не хватает энергии: "+str(a.get("nick",id)))
		normalized[id]=cost
		if cost>0:before[id]={"had_energy":a.has("energy"),"energy":a.get("energy",100.0),"had_time":a.has("energy_time"),"energy_time":a.get("energy_time",0.0),"reserved_energy":maxf(0.0,energy-cost),"reserved_time":float(game.time_min)}
	var phys=_prepare_physiology(game,data,kind,participants,passive)
	if not phys["ok"]:return phys
	return _ok({"costs":normalized,"before":before,"physiology":phys})

static func _snapshot_lanes(game,left:Array,right:Array)->Dictionary:
	if left.is_empty() or right.is_empty() or left.size()>30 or right.size()>30:return _bad("Неполный состав боя.")
	var lanes:Array=[[],[]];var participants:Array=[];var seen:Dictionary={}
	for side in [0,1]:
		for raw in (left if side==0 else right):
			if not raw is Dictionary or not raw.get("id") is String or str(raw["id"]).is_empty() or seen.has(raw["id"]):return _bad("Повторяющийся или неизвестный боец.")
			var id:String=raw["id"];seen[id]=true
			var actual=_actual(game,id);var supplied=Worker.project_actor(raw)
			if supplied.is_empty():return _bad("Некорректный снимок бойца.")
			if actual.is_empty():
				if not bool(raw.get("is_enemy",false)):return _bad("Несуществующий герой: "+id)
				lanes[side].append(supplied);continue
			# Only the adapter's explicitly consented combat formation may differ
			# from a canonical actual actor. No client-supplied gear/stats.
			var canonical=Worker.project_actor(actual)
			if canonical.is_empty() or bool(canonical.get("is_enemy",false)):return _bad("Некорректный реальный герой.")
			var preferred=str(supplied.get("combat_formation","auto"))
			if not preferred in ["auto","front","back"]:return _bad("Неизвестная позиция боя.")
			var verify=supplied.duplicate(true);var actual_compare=canonical.duplicate(true)
			verify.erase("combat_formation");actual_compare.erase("combat_formation")
			if verify!=actual_compare:return _bad("Снимок экипировки или характеристик не совпадает с реальным героем: "+id)
			if supplied.has("combat_formation") or canonical.has("combat_formation"):canonical["combat_formation"]=preferred
			lanes[side].append(canonical);participants.append(id)
	return _ok({"left":lanes[0],"right":lanes[1],"real_ids":participants})

static func _passive_contract(kind:String,context:Dictionary,lanes:Dictionary,opts:Dictionary)->Dictionary:
	var ids:Variant=opts.get("passive_ids",[])
	if not ids is Array or not _unique(ids):return _bad("Некорректные пассивные защитники.")
	var solo=kind=="arena" and context.get("passive_defense")==true
	var team=kind in ["team_arena_2v2","team_arena_5v5"] and context.get("asynchronous")==true
	if ids.is_empty():
		if solo or team:return _bad("Нужна точная утверждённая пассивная защита.")
		return _ok({"ids":[]})
	if not solo and not team:return _bad("Пассивная защита доступна только в подтверждённом PvP.")
	var expected=_ids_from_side(lanes["right"])
	if ids!=expected or (solo and (lanes["left"].size()!=1 or ids.size()!=1)):return _bad("Защита должна совпадать с реальной правой стороной.")
	for id in ids:
		if not id in lanes["real_ids"]:return _bad("Пассивный защитник не является реальным участником.")
	if team and (context.get("right_ids")!=ids or context.get("left_ids")!=_ids_from_side(lanes["left"])):return _bad("Сохранённый состав защиты не совпадает.")
	return _ok({"ids":ids.duplicate()})
static func _make_job(data:Dictionary,kind:String,context:Dictionary,participants:Array,charge:Dictionary,start:int,existing_combat_seed:Variant=null,passive:Array=[])->Dictionary:
	var seq:int=int(data["seq"])+1;var rng=_rng(data);var old_rng:int=rng.state
	var battle_seed:int=rng.randi() if existing_combat_seed==null else int(existing_combat_seed);var reward_seed:int=rng.randi()
	var phys:Dictionary=charge.get("physiology",{})
	return {"id":"activity_job:%d"%seq,"seq":seq,"kind":kind,"context":context.duplicate(true),"real_ids":participants.duplicate(),"passive_ids":passive.duplicate(),"defense_had_map":data.has("defense_busy"),"physiology_had_map":data.has("physiology"),"physiology_applied":bool(phys.get("applied",false)),"physiology_before":phys.get("before",{}).duplicate(true),"physiology_after":phys.get("after",{}).duplicate(true),"costs":charge["costs"].duplicate(),"energy_before":charge["before"].duplicate(true),"start_ms":start,"due_ms":start,"end_ms":-1,"duration_ms":-1,"status":"reserved","combat_seed":battle_seed,"reward_seed":reward_seed,"rng_before":old_rng,"rng_after":rng.state,"manual":false,"legacy":false,"initiative_base_ms":0,"manual_wait_ms":0,"turn_ms":-1,"deadline_ms":-1,"previous_speed":1,"left":[],"right":[],"options":{},"session":{},"result":{},"digest":"","category":"combat"}
static func _commit_reservation(game,data:Dictionary,j:Dictionary)->Dictionary:
	# Everything potentially failing was validated above; writes occur in this
	# one main-thread call before any other world tick or save can run.
	for id in j["energy_before"]:
		var a=_actual(game,id);var entry:Dictionary=j["energy_before"][id]
		a["energy"]=entry["reserved_energy"];a["energy_time"]=entry["reserved_time"]
	data["seq"]=j["seq"];data["rng_state"]=j["rng_after"]
	data["jobs"][j["id"]]=j
	_sync_due_index(game,data,str(j["id"]))
	for id in j["real_ids"]:
		if id in _passives(j):
			if not data.has("defense_busy"):data["defense_busy"]={}
			data["defense_busy"][id]=j["id"]
		else:data["busy"][id]=j["id"]
	if bool(j.get("physiology_applied",false)):
		if not data.has("physiology"):data["physiology"]={}
		for id in j["physiology_after"]:data["physiology"][id]=j["physiology_after"][id].duplicate(true)
	return _ok({"job_id":j["id"],"seq":j["seq"],"kind":j["kind"],"started_ms":j["start_ms"],"due_ms":j["due_ms"],"manual":j["manual"],"previous_speed":j["previous_speed"]})
static func reserve_combat(game,kind:String,context:Dictionary,left:Array,right:Array,costs:Dictionary,opts:Dictionary={})->Dictionary:
	if game.has_method("initial_save_pending") and game.initial_save_pending():return _bad("Сначала запишите первое сохранение мира.")
	var clock_error:Variant=game.get("_activity_clock_error")
	if clock_error is String and not clock_error.is_empty():return _bad("Игровые часы остановлены из-за ошибки.")
	if not kind in MODES or not _plain_context(context) or not Worker.plain(opts):return _bad("Неизвестное или непереносимое действие.")
	if not Tactics.valid_mode_context(kind,context,false,false,opts.get("controlled_ids",[])) or Tactics.has_mode_metadata(opts) or (Tactics.has_tournament_metadata(context) and opts.has("manual")):return _bad("Турнир и тактическое командование нельзя объединять.")
	var data=ensure_data(game);var lanes=_snapshot_lanes(game,left,right)
	if not lanes["ok"]:return lanes
	var participants:Array=lanes["real_ids"]
	var defense=_passive_contract(kind,context,lanes,opts)
	if not defense["ok"]:return defense
	var passive:Array=defense["ids"]
	if game.has_method("coop_allows_reservation") and not game.coop_allows_reservation(participants,passive):return _bad("Этот герой находится под управлением гостя.")
	if not passive.is_empty():
		for aid in participants:
			if not aid in passive and costs.get(aid)!=10:return _bad("Активный вызов арены требует ровно 10 энергии участника.")
	var charge=_prepare_costs(game,data,participants,costs,kind,passive)
	if not charge["ok"]:return charge
	var controlled:Variant=opts.get("controlled_ids",[])
	if not controlled is Array or (not controlled.is_empty() and (controlled.size()!=1 or controlled[0]!="player" or not "player" in participants or not "player" in _ids_from_side(lanes["left"]))):return _bad("Ручной режим доступен одному реальному игроку.")
	if not opts.get("detailed",true) is bool or not opts.get("starting_hp",[]) is Array or str(opts.get("rule","normal")) not in ["normal","raid"]:return _bad("Некорректные параметры боевого движка.")
	if not controlled.is_empty():
		for existing in data["jobs"].values():
			if bool(existing.get("manual",false)):return _bad("Ручной бой уже начат.")
	var previous_speed:int=int(opts.get("previous_speed",game.get("time_scale") if game.get("time_scale")!=null else 1))
	var speeds:Array=game.coop_speed_choices() if game.has_method("coop_speed_choices") else [0,1,5,20]
	if not previous_speed in speeds:return _bad("Недопустимая скорость мира.")
	var j=_make_job(data,kind,context,participants,charge,now_ms(game),null,passive)
	j["left"]=lanes["left"];j["right"]=lanes["right"];j["manual"]=not controlled.is_empty();j["previous_speed"]=previous_speed
	j["options"]={"controlled_ids":controlled.duplicate(),"detailed":opts.get("detailed",true),"rule":opts.get("rule","normal"),"starting_hp":opts.get("starting_hp",[]).duplicate()}
	# Only NEW combat reservations opt into the new rules. A computing job
	# recovered from an older save keeps the exact absent field and seed.
	j["combat_ruleset"]=3
	if not Tactics.valid_bound(context.get("tactic_plan",{}),context,j["left"],j["right"],j["manual"]) or not Worker.valid_request(_worker_request(j)):return _bad("Не удалось подтвердить снимок боевого запроса.")
	return _commit_reservation(game,data,j)
static func reserve_activity(game,kind:String,context:Dictionary,participants:Array,costs:Dictionary={},units:int=1)->Dictionary:
	if game.has_method("initial_save_pending") and game.initial_save_pending():return _bad("Сначала запишите первое сохранение мира.")
	var clock_error:Variant=game.get("_activity_clock_error")
	if clock_error is String and not clock_error.is_empty():return _bad("Игровые часы остановлены из-за ошибки.")
	# Non-combat adapter validates/reserves gold/items/etc in the SAME start
	# transaction. The scheduler owns only energy, occupation and completion.
	if not kind in NONCOMBAT or not _plain_context(context) or not Tactics.valid_mode_context(kind,context,false,false):return _bad("Некорректное действие.")
	if game.has_method("coop_allows_reservation") and not game.coop_allows_reservation(participants):return _bad("Этот герой находится под управлением гостя.")
	var data=ensure_data(game);var charge=_prepare_costs(game,data,participants,costs,kind)
	if not charge["ok"]:return charge
	var duration=noncombat_duration_ms(kind,units)
	if duration<=0:return _bad("Уточните длительность: отдых 5–15 мин, сон 360–480 мин, прочее 1–10000 фактических единиц.")
	if _rest_kind(kind):
		if participants.size()!=1:return _bad("Отдых выбирается отдельно каждым героем.")
		for cost in costs.values():
			if cost!=0:return _bad("Отдых не расходует энергию.")
	var j=_make_job(data,kind,context,participants,charge,now_ms(game),0)
	j["category"]="noncombat";j["status"]="timed";j["duration_ms"]=duration;j["end_ms"]=int(j["start_ms"])+duration;j["due_ms"]=j["end_ms"]
	j["result"]={"interaction_units":units};j["digest"]=Worker.digest(j["result"])
	return _commit_reservation(game,data,j)
static func rollback_start(game,id:String)->bool:
	# Rollback ONLY an unpublished, unsaved reservation in the same main
	# transaction (mode context lock failed). Never cancel a resolved fight
	# or reroll a paid input. No later reservation or clock advance allowed.
	var data=ensure_data(game);var j=_ref(data,id)
	if j.is_empty() or bool(j.get("legacy",false)) or int(j["seq"])!=int(data["seq"]) or int(j["start_ms"])!=now_ms(game):return false
	if j["status"]!="reserved" and not (j["category"]=="noncombat" and j["status"]=="timed"):return false
	if not _locks_match(data,j):return false
	for aid in j["real_ids"]:
		if _actual(game,aid).is_empty():return false
	if bool(j.get("physiology_applied",false)):
		for aid in j["physiology_after"]:
			if data.get("physiology",{}).get(aid)!=j["physiology_after"][aid]:return false
	for aid in j["energy_before"]:
		var actor=_actual(game,aid);var entry:Dictionary=j["energy_before"][aid]
		if actor.get("energy")!=entry["reserved_energy"] or actor.get("energy_time")!=entry["reserved_time"]:return false
	for aid in j["energy_before"]:
		var actor=_actual(game,aid);var entry:Dictionary=j["energy_before"][aid]
		if entry["had_energy"]:actor["energy"]=entry["energy"]
		else:actor.erase("energy")
		if entry["had_time"]:actor["energy_time"]=entry["energy_time"]
		else:actor.erase("energy_time")
	_release_locks(data,j)
	if bool(j.get("physiology_applied",false)):
		for aid in j["physiology_before"]:
			var old:Dictionary=j["physiology_before"][aid]
			if old["present"]:data["physiology"][aid]=old["record"]
			else:data["physiology"].erase(aid)
		if not bool(j.get("physiology_had_map",false)) and data["physiology"].is_empty():data.erase("physiology")
	if not bool(j.get("defense_had_map",false)) and data.get("defense_busy",{}).is_empty():data.erase("defense_busy")
	data["jobs"].erase(id);data["seq"]=int(data["seq"])-1;data["rng_state"]=j["rng_before"]
	_sync_due_index(game,data,id)
	return true

static func _worker_request(j:Dictionary)->Dictionary:
	var request:Dictionary={"id":j["id"],"seed":j["combat_seed"],"left":j["left"],"right":j["right"],"controlled_ids":j["options"]["controlled_ids"],"detailed":j["options"]["detailed"],"rule":j["options"]["rule"],"starting_hp":j["options"]["starting_hp"],"tactic_plan":j["context"].get("tactic_plan",{})}
	if j.has("combat_ruleset"):request["combat_ruleset"]=j["combat_ruleset"]
	return request
static func start_compute(game,job_ids:Array,workers:int=0)->Dictionary:
	var data=ensure_data(game)
	if job_ids.is_empty() or not _unique(job_ids):return _bad("Некорректный пакет боёв.")
	var requests:Array=[];var reserved:Dictionary={}
	# Canonical submission order, even when caller provided reversed IDs.
	var ordered:Array=[]
	for id in job_ids:
		var j=_ref(data,id)
		if j.is_empty() or j["status"]!="reserved" or j["category"]!="combat":return _bad("Бой уже вычисляется или отсутствует.")
		for aid in j["real_ids"]:
			if reserved.has(aid) or _lock_for(data,j,aid)!=id:return _bad("Пересекающиеся отряды вычислительного пакета.")
			reserved[aid]=true
		ordered.append(j)
	ordered.sort_custom(func(a,b):return int(a["seq"])<int(b["seq"]))
	var ids:Array=[]
	for j in ordered:requests.append(_worker_request(j));ids.append(j["id"])
	var handle:Variant=Worker.start(requests,workers)
	if handle==null:return _bad("Не удалось запустить вычисление боя.")
	for j in ordered:j["status"]="computing"
	# Handle is EPHEMERAL only. Save only activity_data. On reload a job that
	# was computing becomes reserved and is recomputed from the same seed.
	return _ok({"job_ids":ids,"handle":handle})
static func _ids_from_units(units:Array,side:int)->Array:
	var out:Array=[]
	for u in units:
		if not u is Dictionary or not u.get("id") is String or not u.get("side") is int:return []
		if int(u["side"])==side:out.append(u["id"])
	return out
static func _ids_from_side(side:Array)->Array:
	var out:Array=[]
	for a in side:
		if not a is Dictionary or not a.get("id") is String:return []
		out.append(a["id"])
	return out
static func _rules_match(j:Dictionary,value:Dictionary)->bool:
	if j.has("combat_ruleset"):
		return j["combat_ruleset"] is int and j["combat_ruleset"] in [2,3] and value.get("combat_ruleset") is int and value["combat_ruleset"]==j["combat_ruleset"]
	return not value.has("combat_ruleset")
static func _session_matches(j:Dictionary,session:Dictionary)->bool:
	if not _rules_match(j,session):return false
	# Auto Worker completions also pass through this validator. Ordinary
	# tournament sessions are valid; only mixed provenance is forbidden.
	if not Tactics.valid_mode_context(str(j["kind"]),j["context"],j["manual"],j["legacy"],j["options"].get("controlled_ids",[])):return false
	var plan:Dictionary=j["context"].get("tactic_plan",{})
	if not Tactics.valid_session_metadata(plan,session):return false
	if not j["legacy"] and not Tactics.valid_bound(plan,j["context"],j["left"],j["right"],j["manual"]):return false
	if session.get("tactic_plan",{})!=plan or not Tactics.valid_evidence(plan,session.get("tactic_events",[])):return false
	if not bool(session.get("ok",false)) or session.get("rng_seed")!=j["combat_seed"] or not session.get("initial_units") is Array or not session.get("fighters") is Array:return false
	if session.get("left_size")!=j["left"].size() or session.get("right_size")!=j["right"].size() or session["fighters"].size()!=j["left"].size()+j["right"].size():return false
	if session["initial_units"].size()!=session["fighters"].size():return false
	return _ids_from_units(session["initial_units"],0)==_ids_from_side(j["left"]) and _ids_from_units(session["initial_units"],1)==_ids_from_side(j["right"]) and duration_ms(session)>0
static func _result_matches(j:Dictionary,result:Dictionary)->bool:
	if not _rules_match(j,result):return false
	if not Tactics.valid_mode_context(str(j["kind"]),j["context"],j["manual"],j["legacy"],j["options"].get("controlled_ids",[])):return false
	var plan:Dictionary=j["context"].get("tactic_plan",{})
	if not Tactics.valid_result_metadata(plan,result):return false
	if not j["legacy"] and not Tactics.valid_bound(plan,j["context"],j["left"],j["right"],j["manual"]):return false
	if result.get("tactic_seal","")!=plan.get("seal","") or not Tactics.valid_evidence(plan,result.get("tactic_events",[])):return false
	if not bool(result.get("ok",false)) or not result.get("winner") is int or not int(result["winner"]) in [0,1] or not result.get("initial_units") is Array or not result.get("contributions") is Dictionary:return false
	if result.get("left_size")!=j["left"].size() or result.get("right_size")!=j["right"].size() or result["contributions"].size()!=j["left"].size()+j["right"].size() or duration_ms(result)<=0:return false
	var left_ids=_ids_from_side(j["left"]);var right_ids=_ids_from_side(j["right"])
	if result["initial_units"].size()!=left_ids.size()+right_ids.size() or _ids_from_units(result["initial_units"],0)!=left_ids or _ids_from_units(result["initial_units"],1)!=right_ids:return false
	var both=left_ids+right_ids
	for i in both.size():
		var row:Variant=result["contributions"].get(both[i])
		if not row is Dictionary or row.get("id")!=both[i] or row.get("index")!=i or row.get("side")!=(0 if i<left_ids.size() else 1):return false
	return true
static func _boundary(j:Dictionary,logical:int)->int:
	return int(j["start_ms"])+int(j["manual_wait_ms"])+maxi(0,logical-int(j["initiative_base_ms"]))
static func _set_result(j:Dictionary,result:Dictionary)->void:
	j["result"]=result;j["session"]={};j["digest"]=Worker.digest(result);j["duration_ms"]=duration_ms(result)
	j["end_ms"]=_boundary(j,int(j["duration_ms"]));j["due_ms"]=j["end_ms"];j["status"]="timed";j["turn_ms"]=-1;j["deadline_ms"]=-1
static func finish_compute(game,bundle:Dictionary,wait:bool=false)->Dictionary:
	var handle:Variant=bundle.get("handle");var ids:Variant=bundle.get("job_ids")
	if handle==null or not ids is Array or ids.is_empty():return _bad("Нет вычислительного пакета.")
	var data=ensure_data(game);var batch:Dictionary=handle.take(wait)
	if bool(batch.get("pending",false)):return batch
	if not bool(batch.get("ok",false)):
		for id in ids:
			var j=_ref(data,str(id))
			if not j.is_empty() and j["status"]=="computing":j["status"]="reserved"
		return batch
	var outputs:Array=batch["outputs"]
	var valid:bool=outputs.size()==ids.size()
	if valid:
		for i in outputs.size():
			var row:Dictionary=outputs[i];var j=_ref(data,str(ids[i]));var session:Dictionary=row.get("session",{});var result:Dictionary=row.get("result",{})
			if j.is_empty() or j["status"]!="computing" or row.get("id")!=ids[i] or not _session_matches(j,session):valid=false;break
			if bool(session.get("finished",false)):
				if not _result_matches(j,result) or result["initial_units"]!=session["initial_units"] or result["winner"]!=session.get("winner") or duration_ms(result)!=duration_ms(session):valid=false;break
				if session.has("tactic_plan") and (result.get("tactic_events")!=session.get("tactic_events") or result.get("tactic_ended_by")!=session.get("tactic_ended_by","")):valid=false;break
			elif not bool(j["manual"]) or not result.is_empty() or not bool(Combat.battle_choice(session).get("waiting",false)):valid=false;break
	if not valid:
		for id in ids:
			var j=_ref(data,str(id))
			if not j.is_empty() and j["status"]=="computing":j["status"]="reserved"
		return _bad("Вычисленный бой не соответствует зарезервированному снимку.")
	var results:Array=[]
	for i in outputs.size():
		var j=_ref(data,str(ids[i]));var row:Dictionary=outputs[i]
		if bool(row["session"].get("finished",false)):_set_result(j,row["result"])
		else:
			j["session"]=row["session"];j["digest"]=Worker.digest(j["session"]);j["status"]="manual_turn";j["due_ms"]=_boundary(j,duration_ms(j["session"]))
		_sync_due_index(game,data,str(j["id"]))
		results.append({"job_id":j["id"],"status":j["status"],"due_ms":j["due_ms"],"end_ms":j["end_ms"],"digest":j["digest"]})
	return _ok({"jobs":results,"workers":batch.get("workers",1),"logical_processors":batch.get("logical_processors",OS.get_processor_count()),"serial_fallback":batch.get("serial_fallback",false)})
static func resolve_batch(game,job_ids:Array,workers:int=0)->Dictionary:
	var bundle=start_compute(game,job_ids,workers)
	return finish_compute(game,bundle,true) if bundle["ok"] else bundle
static func recover_computations(game)->void:
	# Called once AFTER validating/loading a save. An interrupted worker
	# never consumed another seed and no outcome was committed.
	for j in ensure_data(game)["jobs"].values():
		if j["status"]=="computing":j["status"]="reserved"

# Manual choices are available at actual initiative boundaries. The player's
# thinking time extends occupation, but unrelated NPCs progress. The Game
# switches global pace to x1 when a manual activity is accepted, restores its
# previous speed on completion/forfeit, and explicit pause stops EVERY clock.
# Once the boundary is reached, a 60-second canonical deadline starts. Offline
# catch-up sees the same deadline and auto-resolves the remaining legal fight.
static func activate_manual_turn(game,id:String)->Dictionary:
	var data:Dictionary=ensure_data(game);var j=_ref(data,id)
	if j.is_empty() or j["status"]!="manual_turn" or not bool(j["manual"]) or now_ms(game)!=int(j["due_ms"]):return _bad("Ещё не время ручного хода или пропущена точная граница.")
	j["turn_ms"]=j["due_ms"];j["deadline_ms"]=int(j["turn_ms"])+MANUAL_GRACE_MS
	j["due_ms"]=j["deadline_ms"];j["status"]="manual_wait"
	_sync_due_index(game,data,id)
	return _ok({"job_id":id,"turn_ms":j["turn_ms"],"deadline_ms":j["deadline_ms"],"choice":Combat.battle_choice(j["session"])})
static func manual_choice(game,id:String)->Dictionary:
	var j=_ref(ensure_data(game),id)
	if j.is_empty() or j["status"]!="manual_wait" or now_ms(game)>=int(j["deadline_ms"]):return {"waiting":false,"skills":[],"targets":[]}
	var choice=Combat.battle_choice(j["session"]);choice["deadline_ms"]=j["deadline_ms"];choice["remaining_ms"]=maxi(0,int(j["deadline_ms"])-now_ms(game));return choice
static func _manual_advance(game,j:Dictionary,session:Dictionary,at:int,result:Dictionary={}) ->Dictionary:
	# Cumulative quantization, not rounding every action: the exact same
	# decisions with immediate input have the same canonical combat duration
	# as auto. Only deliberate waiting adds actual occupation time.
	j["manual_wait_ms"]=int(j["manual_wait_ms"])+maxi(0,at-int(j["turn_ms"]))
	if not result.is_empty():_set_result(j,result)
	else:
		j["session"]=session;j["digest"]=Worker.digest(session);j["status"]="manual_turn";j["due_ms"]=_boundary(j,duration_ms(session));j["turn_ms"]=-1;j["deadline_ms"]=-1
	_sync_due_index(game,ensure_data(game),str(j["id"]))
	return _ok({"job_id":j["id"],"status":j["status"],"due_ms":j["due_ms"],"end_ms":j["end_ms"],"duration_ms":j["duration_ms"],"manual_wait_ms":j["manual_wait_ms"]})
# A user decision only advances one already-reserved combat session. Capture
# that exact job and its clock instead of duplicating every NPC job/receipt.
static func manual_checkpoint(game,id:String)->Dictionary:
	var data:Dictionary=ensure_data(game);var j:Dictionary=_ref(data,id);var at:int=now_ms(game)
	if j.is_empty() or j["status"]!="manual_wait" or not bool(j["manual"]) or at<int(j["turn_ms"]) or at>=int(j["deadline_ms"]) or not _locks_match(data,j) or j["digest"]!=Worker.digest(j["session"]):return {}
	return {"clock_ms":at,"job":j.duplicate(true)}

static func restore_manual_checkpoint(game,id:String,checkpoint:Dictionary)->bool:
	# Called synchronously ONLY after a verified unsuccessful atomic save.
	# Restore no other occupation, RNG, actor, job or past receipt.
	var data:Dictionary=ensure_data(game);var current:Dictionary=_ref(data,id)
	var old:Variant=checkpoint.get("job")
	if checkpoint.get("clock_ms")!=now_ms(game) or not old is Dictionary or old.get("id")!=id or old.get("status")!="manual_wait" or old.get("digest")!=Worker.digest(old.get("session",{})) or current.is_empty() or current.size()!=old.size() or not current.get("status") in ["manual_turn","timed"] or not _locks_match(data,current) or not _session_matches(old,old["session"]):return false
	var mutable:Array=["status","manual_wait_ms","due_ms","end_ms","duration_ms","turn_ms","deadline_ms","session","result","digest"]
	for key in old:
		if not current.has(key) or (not key in mutable and current[key]!=old[key]):return false
	data["jobs"][id]=old.duplicate(true)
	_sync_due_index(game,data,id)
	return true

static func manual_step(game,id:String,target_index:int,skill_id:String)->Dictionary:
	var j=_ref(ensure_data(game),id);var at=now_ms(game)
	if j.is_empty() or j["status"]!="manual_wait" or at<int(j["turn_ms"]) or at>=int(j["deadline_ms"]):return _bad("Ручное решение ещё недоступно или время хода истекло.")
	# Invalid selection must leave the canonical session, RNG and timers
	# byte-identical. Commit this independent session only after engine success.
	var session:Dictionary=j["session"].duplicate(true)
	var step=Combat.battle_step(session,target_index,skill_id)
	if not bool(step.get("ok",false)):return _bad(str(step.get("error","Недопустимый ход.")))
	if not _session_matches(j,session):return _bad("Некорректное состояние ручного боя.")
	var result:Dictionary=Combat.battle_result(session) if bool(session.get("finished",false)) else {}
	if not result.is_empty() and not _result_matches(j,result):return _bad("Некорректный результат ручного боя.")
	return _manual_advance(game,j,session,at,result)
static func manual_auto(game,id:String,timeout:bool=false)->Dictionary:
	var j=_ref(ensure_data(game),id);var at=now_ms(game)
	if j.is_empty() or j["status"]!="manual_wait" or at<int(j["turn_ms"]):return _bad("Нет ожидающего ручного хода.")
	if timeout and at!=int(j["deadline_ms"]):return _bad("Авторасчёт должен начинаться в точное время истечения решения.")
	if not timeout and at>=int(j["deadline_ms"]):return _bad("Время решения истекло; действует авторасчёт.")
	var session:Dictionary=j["session"].duplicate(true);var result=Combat.battle_auto(session,"timeout" if timeout else "auto")
	if not _session_matches(j,session) or not _result_matches(j,result):return _bad("Не удалось законно завершить бой автоматически.")
	var advanced=_manual_advance(game,j,session,at,result);advanced["timeout"]=timeout;return advanced
static func manual_forfeit(game,id:String)->Dictionary:
	var j=_ref(ensure_data(game),id);var at=now_ms(game)
	if j.is_empty() or j["status"]!="manual_wait" or at<int(j["turn_ms"]) or at>=int(j["deadline_ms"]):return _bad("Нет ожидающего ручного хода.")
	var session:Dictionary=j["session"].duplicate(true);var result=Combat.battle_forfeit(session)
	if not _session_matches(j,session) or not _result_matches(j,result):return _bad("Не удалось сохранить сдачу отряда.")
	return _manual_advance(game,j,session,at,result)

# Stable event ordering is independent of workers or external update chunks.
# Game processes completions before conflicting fresh activity at the same
# canonical timestamp; at a tie the earlier submission wins by sequence.
static func _event_kind(status:String)->String:
	match status:
		"reserved":return "compute"
		"computing":return "compute_pending"
		"timed":return "complete"
		"manual_turn":return "manual_ready"
		"manual_wait":return "manual_timeout"
	return ""
static func _due_row(j:Dictionary)->Dictionary:
	return {"job_id":j["id"],"seq":j["seq"],"kind":j["kind"],"event":_event_kind(j["status"]),"due_ms":j["due_ms"]}
static func _sort_due_rows(out:Array)->void:
	out.sort_custom(func(a,b):
		if int(a["due_ms"])!=int(b["due_ms"]):return int(a["due_ms"])<int(b["due_ms"])
		# Completions release occupied actors before new computation at a tie.
		if (a["event"]=="complete")!=(b["event"]=="complete"):return a["event"]=="complete"
		return int(a["seq"])<int(b["seq"]))
static func due_jobs(game,at_ms:int=-1)->Array:
	# Authoritative full scan: public queries and complete() retain this
	# independent coverage/order check regardless of any derived index.
	var at=now_ms(game) if at_ms<0 else at_ms;var out:Array=[]
	for j in ensure_data(game)["jobs"].values():
		if int(j["due_ms"])<=at:out.append(_due_row(j))
	_sort_due_rows(out)
	return out

static func dispatch_due_jobs(game,at_ms:int)->Array:
	# Clock calls this only after next_due_ms() selected the boundary. Use
	# a derived shortlist for completion dispatch, because complete() then
	# independently verifies first due against the full authoritative map.
	# No other event may use a shortlist to bypass exact coverage checks.
	var jobs:Dictionary=ensure_data(game)["jobs"]
	var index:Variant=game.get_meta(DUE_INDEX_META) if game.has_meta(DUE_INDEX_META) else null
	if jobs.size()>=DUE_INDEX_MIN_JOBS and index is DueIndex and index.matches(jobs):
		var candidates:Dictionary=index.candidates_through(at_ms)
		if candidates.get("ok",false):
			var out:Array=[];var valid:bool=true
			for id in candidates["ids"]:
				var j:Dictionary=jobs.get(id,{})
				if j.is_empty() or j.get("id")!=id or not j.get("due_ms") is int or int(j["due_ms"])>at_ms:
					valid=false;break
				out.append(_due_row(j))
			if valid:
				_sort_due_rows(out)
				if not out.is_empty() and out[0]["event"]=="complete":return out
			else:game.remove_meta(DUE_INDEX_META)
		else:game.remove_meta(DUE_INDEX_META)
	return due_jobs(game,at_ms)

static func next_due_ms(game)->int:
	var jobs:Dictionary=ensure_data(game)["jobs"]
	if jobs.size()>=DUE_INDEX_MIN_JOBS:
		var index:Variant=game.get_meta(DUE_INDEX_META) if game.has_meta(DUE_INDEX_META) else null
		if not index is DueIndex or not index.matches(jobs):
			index=DueIndex.new(jobs)
			if index.matches(jobs):game.set_meta(DUE_INDEX_META,index)
		if index.matches(jobs):
			var indexed_nearest:int=index.nearest_ms()
			if index.healthy():return indexed_nearest
	# Direct authoritative fallback for tiny sets, a new/replaced save, or
	# any derived index inconsistency. due_jobs() STILL scans all live jobs
	# for exact completion-first/sequence ordering and receipt validation.
	if game.has_meta(DUE_INDEX_META):game.remove_meta(DUE_INDEX_META)
	var nearest:int=-1
	for j in jobs.values():
		var due:int=int(j["due_ms"])
		if nearest<0 or due<nearest:nearest=due
	return nearest
static func interrupt_sleep(game,id:String)->Dictionary:
	# Optional explicit wake-up, not a way to receive long sleep credit early.
	# The elapsed rest is real; no full sleep completion counter is granted.
	var data:Dictionary=ensure_data(game);var j=_ref(data,id);var at=now_ms(game)
	if j.is_empty() or j["category"]!="noncombat" or j["kind"]!="sleep" or j["status"]!="timed" or bool(j["result"].get("interrupted",false)) or at>=int(j["end_ms"]):return _bad("Нет продолжающегося сна.")
	var elapsed=maxi(1,at-int(j["start_ms"]))
	if elapsed>=int(j["duration_ms"]):return _bad("Сон уже завершён.")
	j["result"]={"interaction_units":j["result"]["interaction_units"],"interrupted":true,"elapsed_ms":elapsed}
	j["duration_ms"]=elapsed;j["end_ms"]=int(j["start_ms"])+elapsed;j["due_ms"]=j["end_ms"];j["digest"]=Worker.digest(j["result"])
	_sync_due_index(game,data,id)
	return _ok({"job_id":id,"due_ms":j["due_ms"],"elapsed_ms":elapsed})
static func _completion_physiology(game,data:Dictionary,j:Dictionary)->Dictionary:
	var projected:Dictionary={}
	if not bool(j.get("physiology_applied",false)):return _ok({"records":projected})
	var phys:Dictionary=data.get("physiology",{});var at=int(j["end_ms"]);var origin=_origin_ms(game)
	for aid in j.get("physiology_after",{}):
		var state:Variant=phys.get(aid)
		if not state is Dictionary or state.is_empty():return _bad("Утеряно состояние отдыха участника.")
		var record:Dictionary
		if j["kind"]=="sleep":record=Physiology.finish_sleep(state,at,origin,not bool(j["result"].get("interrupted",false)))
		else:record=Physiology.project(state,at,origin)
		if record.is_empty():return _bad("Невозможно подтвердить состояние отдыха к завершению.")
		projected[aid]=record
	return _ok({"records":projected})
static func complete(game,id:String,settler:Callable)->Dictionary:
	var data=ensure_data(game);var j=_ref(data,id);var at=now_ms(game)
	if j.is_empty() or j["status"]!="timed" or at<int(j["end_ms"]):return _bad("Действие ещё не завершено или уже учтено.")
	# Never let results from a later instant/finish order bypass the canonical
	# timeline. The Game stamps the defined completion instant when invoking
	# the real mode handler, even in a long offline catch-up.
	if at!=int(j["end_ms"]):return _bad("Часы должны быть установлены в точное время завершения.")
	# Independently certify the same earliest-completion order against the
	# entire authoritative job map; no heap trust or sorted row allocations.
	# An earlier due time always wins; at this exact timestamp completion
	# precedes every other event, then the lower unique sequence wins.
	if j["id"]!=id or not j.get("due_ms") is int or int(j["due_ms"])!=at:return _bad("Некорректная граница завершения.")
	var sequence:int=int(j["seq"])
	for other in data["jobs"].values():
		var other_due:int=int(other["due_ms"])
		if other_due<at or (other_due==at and other["status"]=="timed" and int(other["seq"])<=sequence and not is_same(other,j)):
			return _bad("Сначала завершите более раннее действие.")
	if int(j["end_ms"])<int(data["last_completed_ms"]):return _bad("Нарушена хронология завершений.")
	if not _locks_match(data,j):return _bad("Состав или блокировка действия нарушены.")
	for aid in j["real_ids"]:
		if _actual(game,aid).is_empty():return _bad("Участник действия не найден.")
	var phys=_completion_physiology(game,data,j)
	if not phys["ok"]:return phys
	if j["digest"]!=Worker.digest(j["result"]) or str(j["digest"]).is_empty():return _bad("Целостность результата нарушена.")
	if j["category"]=="combat" and not _result_matches(j,j["result"]):return _bad("Некорректный боевой результат.")
	if not settler.is_valid():return _bad("Не найден обработчик результата.")
	# Handler MUST first validate all context/receipt/escrow/roster fields,
	# then mutate Game state once on the main thread, without yielding or
	# saving mid-transaction. It uses reserved reward_seed, never rerolls the
	# combat or consumes the energy again. A rejection must not mutate state.
	var packet={"job_id":id,"receipt":id,"kind":j["kind"],"context":j["context"].duplicate(true),"result":j["result"].duplicate(true),"reward_seed":j["reward_seed"],"start_ms":j["start_ms"],"ended_ms":j["end_ms"],"duration_ms":j["duration_ms"],"manual_wait_ms":j["manual_wait_ms"],"real_ids":j["real_ids"].duplicate(),"passive_ids":_passives(j).duplicate(),"costs":j["costs"].duplicate(),"manual":j["manual"],"legacy":j["legacy"],"restore_speed":j["previous_speed"]}
	j["status"]="settling" # Transient main-thread reentrancy guard; never serialized.
	var outcome:Variant=settler.call(packet)
	if not outcome is Dictionary or not bool(outcome.get("ok",false)):
		j["status"]="timed"
		return _bad(str(outcome.get("error","Обработчик не подтвердил результат.")) if outcome is Dictionary else "Обработчик не подтвердил результат.")
	# The main-thread handler may set actual NPC login/logout or Game's
	# offline/rest status. Project completed real time first, then transition
	# present actors to that observed state. Passive defenders are excluded.
	for aid in phys["records"]:
		var projected:Dictionary=phys["records"][aid]
		data["physiology"][aid]=Physiology.transition(projected,at,_origin_ms(game),_presence_mode(game,aid))
	_release_locks(data,j)
	data["jobs"].erase(id);data["last_completed_ms"]=j["end_ms"]
	_sync_due_index(game,data,id)
	var receipt:Dictionary={"id":id,"seq":j["seq"],"kind":j["kind"],"end_ms":j["end_ms"],"digest":j["digest"]}
	# Both direct Guild fixture settlement and Game's combat envelope return
	# the same canonical XP receipt. Bind issuer/seal/source/XP into the
	# scheduler ring after actual settlement, not into the pre-XP result.
	if j["kind"] in ["guild_raid","guild_war","guild_mass_war"] and j["context"].has("tactic_plan"):
		var inner:Variant=outcome.get("result",outcome)
		var tactics:Dictionary=inner.get("tactic_command",{}) if inner is Dictionary else {}
		if not tactics.is_empty():
			receipt["tactics"]={"issuer_id":tactics["issuer_id"],"seal":tactics["seal"],"source":tactics["source"],"xp":tactics["xp"],"target_key":tactics["target_key"],"executed_count":tactics["executed_count"],"reason":tactics["reason"],"ended_by":tactics["ended_by"]}
	data["receipts"].append(receipt)
	while data["receipts"].size()>RECEIPT_LIMIT:data["receipts"].pop_front()
	var active_ids:Array=[]
	for aid in j["real_ids"]:
		if not aid in _passives(j):active_ids.append(aid)
	return _ok({"job_id":id,"ended_ms":j["end_ms"],"restored_actor_ids":active_ids,"released_defense_ids":_passives(j).duplicate(),"manual":j["manual"],"restore_speed":j["previous_speed"],"outcome":outcome})

static func adopt_legacy_manual(game,kind:String,context:Dictionary,session:Dictionary,costs:Dictionary={}) ->Dictionary:
	# Additive old v4 journal migration. Legacy manual start already charged
	# energy and applied mode locks in the old Game; never charge again, reroll
	# or invent elapsed wall-clock time. Retain the exact old tactical session.
	if not kind in MODES or not Tactics.valid_legacy_manual(context,session) or not Worker.plain(context) or not Worker.plain(session) or not bool(session.get("ok",false)) or not session.get("rng_seed") is int or not session.get("initial_units") is Array:return _bad("Невозможно восстановить старый ручной бой.")
	var data=ensure_data(game);var participants:Array=[];var lanes:Array=[[],[]];var seen:Dictionary={}
	var logical=duration_ms(session)
	if logical<0:return _bad("Некорректное старое игровое время.")
	for row in session["initial_units"]:
		if not row is Dictionary or not row.get("id") is String or str(row["id"]).is_empty() or seen.has(row["id"]) or not row.get("side") is int or int(row["side"]) not in [0,1]:return _bad("Некорректные старые участники боя.")
		var id:String=row["id"];seen[id]=true;var side:int=int(row["side"]);var actual=_actual(game,id)
		# Do not rebuild missing equipment or re-evaluate the old encounter.
		# These identity rows are for validating only; session remains authoritative.
		var snapshot={"id":id,"nick":str(row.get("nick","")),"class_id":str(row.get("class_id","warrior")),"level":int(row.get("level",1)),"is_enemy":actual.is_empty()}
		if actual.is_empty():
			if not bool(row.get("is_enemy",false)):return _bad("Исчез реальный участник старого боя.")
		else:
			if data["busy"].has(id) or data.get("defense_busy",{}).has(id):return _bad("Участник старого боя уже занят.")
			participants.append(id)
		lanes[side].append(snapshot)
	if not "player" in participants or lanes[0].is_empty() or lanes[1].is_empty():return _bad("Нет реального старого ручного боя.")
	for id in costs:
		if not id in participants or not costs[id] is int or int(costs[id])<0 or int(costs[id])>100:return _bad("Некорректный старый резерв.")
	var normalized:Dictionary={}
	for id in participants:normalized[id]=int(costs.get(id,0))
	var passive_phys:Array=[]
	if kind=="arena" or (kind in ["team_arena_2v2","team_arena_5v5"] and bool(context.get("asynchronous",false))):
		for aid in participants:
			if int(normalized[aid])==0:passive_phys.append(aid)
	var phys=_prepare_physiology(game,data,kind,participants,passive_phys,true)
	if not phys["ok"]:return phys
	var j=_make_job(data,kind,context,participants,{"costs":normalized,"before":{},"physiology":phys},now_ms(game),session["rng_seed"])
	j["legacy"]=true;j["manual"]=true;j["combat_seed"]=session["rng_seed"];j["left"]=lanes[0];j["right"]=lanes[1];j["initiative_base_ms"]=logical
	j["previous_speed"]=int(game.get("time_scale") if game.get("time_scale")!=null else 1);j["options"]={"controlled_ids":["player"],"detailed":bool(session.get("detailed",true)),"rule":str(session.get("rule","normal")),"starting_hp":[]}
	if not _session_matches(j,session):return _bad("Старая сессия боевого движка повреждена.")
	if bool(session.get("finished",false)):
		var result=Combat.battle_result(session)
		if not _result_matches(j,result):return _bad("Старый боевой результат повреждён.")
		_set_result(j,result)
	else:
		if not bool(Combat.battle_choice(session).get("waiting",false)):return _bad("Старый ручной ход не найден.")
		j["session"]=session.duplicate(true);j["digest"]=Worker.digest(j["session"]);j["status"]="manual_wait";j["turn_ms"]=j["start_ms"];j["deadline_ms"]=int(j["turn_ms"])+MANUAL_GRACE_MS;j["due_ms"]=j["deadline_ms"]
	return _commit_reservation(game,data,j)

static func _valid_receipts(data:Dictionary)->bool:
	if data["receipts"].size()>RECEIPT_LIMIT:return false
	var seen:Dictionary={};var last:int=-1
	for row in data["receipts"]:
		if not row is Dictionary or not row.get("seq") is int or not row.get("end_ms") is int or not row.get("id") is String or not row.get("digest") is String:return false
		var seq:int=int(row["seq"]);var ended:int=int(row["end_ms"]);var id:String=row["id"]
		if seq<1 or seq>int(data["seq"]) or id!="activity_job:%d"%seq or seen.has(id) or data["jobs"].has(id) or str(row["digest"]).length()!=64 or str(row.get("kind","")) not in MODES+NONCOMBAT:return false
		if ended<0 or ended<last:return false
		if row.has("tactics"):
			var tactical:Variant=row["tactics"]
			if not tactical is Dictionary or tactical.size()!=8 or not row["kind"] in ["guild_raid","guild_war","guild_mass_war"]:return false
			if not tactical.get("issuer_id") is String or str(tactical["issuer_id"]).is_empty() or not tactical.get("seal") is String or str(tactical["seal"]).length()!=64 or not tactical.get("source") in ["human","npc"] or not tactical.get("xp") is int or int(tactical["xp"])<0 or int(tactical["xp"])>Tactics.BATTLE_CAP:return false
			if not tactical.get("target_key") is String or not str(tactical["target_key"]).begins_with(str(row["kind"])+":") or not tactical.get("executed_count") is int or int(tactical["executed_count"])<0 or not tactical.get("ended_by") in ["","auto","timeout"]:return false
			if not tactical.get("reason") in ["earned","forfeit","inactive_issuer","weak_or_passive","no_effective_distinct_choice","cap","repeat","no_credit"] or (int(tactical["xp"])>0)!=(tactical["reason"]=="earned"):return false
			if (tactical["source"]=="human")!=(tactical["issuer_id"]=="player"):return false
		# A user decision may create a completion at the current timestamp
		# AFTER already-due auto jobs were settled. Sequence orders jobs known
		# at the same event boundary, not retroactively-created completions.
		seen[id]=true;last=ended
	return int(data["last_completed_ms"])==last
static func _valid_energy(j:Dictionary)->bool:
	if not j.get("costs") is Dictionary or not j.get("energy_before") is Dictionary or j["costs"].size()!=j["real_ids"].size():return false
	for id in j["real_ids"]:
		var cost:Variant=j["costs"].get(id)
		if not cost is int or int(cost)<0 or int(cost)>100:return false
		if bool(j["legacy"]):continue
		if int(cost)==0:
			if j["energy_before"].has(id):return false
			continue
		var entry:Variant=j["energy_before"].get(id)
		if not entry is Dictionary or not entry.get("had_energy") is bool or not entry.get("had_time") is bool:return false
		for k in ["energy","energy_time","reserved_energy","reserved_time"]:
			if not _numeric(entry.get(k)):return false
		if float(entry["reserved_energy"])<0 or float(entry["reserved_energy"])>100 or to_ms(float(entry["reserved_time"]))!=int(j["start_ms"]):return false
	for id in j["energy_before"]:
		if not id in j["real_ids"] or bool(j["legacy"]) or int(j["costs"].get(id,0))<=0:return false
	return true
static func _valid_lanes(j:Dictionary,actors:Dictionary)->bool:
	var ids:Array=[];var real_ids:Array=[]
	if j["left"].is_empty() or j["right"].is_empty():return false
	for side in [j["left"],j["right"]]:
		if side.size()>30:return false
		for a in side:
			if not a is Dictionary or not a.get("id") is String or str(a["id"]).is_empty():return false
			var id:String=a["id"];ids.append(id)
			if actors.has(id):
				if bool(a.get("is_enemy",false)):return false
				real_ids.append(id)
			elif not bool(a.get("is_enemy",false)):return false
	return _unique(ids) and real_ids==j["real_ids"]
static func _valid_job_physiology(j:Dictionary,data:Dictionary)->bool:
	if not j.has("physiology_applied"):return true # older additive activity job
	if not j["physiology_applied"] is bool or not j.get("physiology_had_map") is bool or not j.get("physiology_before") is Dictionary or not j.get("physiology_after") is Dictionary:return false
	var before:Dictionary=j["physiology_before"];var after:Dictionary=j["physiology_after"]
	if not bool(j["physiology_applied"]):return before.is_empty() and after.is_empty()
	if before.size()!=after.size():return false
	var phys:Dictionary=data.get("physiology",{})
	for id in after:
		if not id in j["real_ids"] or id in _passives(j) or not before.has(id) or not phys.has(id):return false
		var old:Variant=before[id];var record:Variant=after[id];var current:Variant=phys[id]
		if not old is Dictionary or not old.get("present") is bool or not old.get("record") is Dictionary:return false
		if bool(old["present"]):
			if not Physiology.valid(old["record"],int(j["start_ms"])):return false
		elif not old["record"].is_empty():return false
		if not Physiology.valid(record,int(j["start_ms"])) or not Physiology.valid(current) or record["at_ms"]!=j["start_ms"] or int(current["at_ms"])<int(record["at_ms"]):return false
		var expected:String=j["kind"] if _rest_kind(str(j["kind"])) else "awake"
		if record["mode"]!=expected or current["mode"]!=expected:return false
	if not bool(j["legacy"]) and after.size()!=j["real_ids"].size()-_passives(j).size():return false
	return true
static func _valid_job(j:Variant,id:Variant,data:Dictionary,actor_ids:Dictionary,coop_speed:bool=false)->bool:
	if not j is Dictionary or not id is String or j.get("id")!=id:return false
	for k in ["seq","start_ms","due_ms","end_ms","duration_ms","combat_seed","reward_seed","rng_before","rng_after","initiative_base_ms","manual_wait_ms","turn_ms","deadline_ms","previous_speed"]:
		if not j.get(k) is int:return false
	if int(j["seq"])<1 or int(j["seq"])>int(data["seq"]) or id!="activity_job:%d"%int(j["seq"]) or int(j["start_ms"])<0 or int(j["due_ms"])<int(j["start_ms"]):return false
	if int(j["initiative_base_ms"])<0 or int(j["manual_wait_ms"])<0 or int(j["previous_speed"]) not in ([0,1,3,5,20] if coop_speed else [0,1,5,20]):return false
	if not j.get("manual") is bool or not j.get("legacy") is bool or not j.get("context") is Dictionary or not j.get("status") is String or str(j["status"]) not in STATUSES or not j.get("category") is String:return false
	if not j.get("real_ids") is Array or j["real_ids"].is_empty() or not _unique(j["real_ids"]):return false
	for aid in j["real_ids"]:
		if not actor_ids.has(aid):return false
	if not j.get("costs") is Dictionary:return false
	if j.has("passive_ids") and (not j["passive_ids"] is Array or not _unique(j["passive_ids"])):return false
	if j.has("defense_had_map") and not j["defense_had_map"] is bool:return false
	for aid in _passives(j):
		if not aid in j["real_ids"] or j.get("costs",{}).get(aid)!=0:return false
	if not _valid_energy(j) or not _valid_job_physiology(j,data):return false
	for field in ["left","right"]:
		if not j.get(field) is Array:return false
	for field in ["options","session","result"]:
		if not j.get(field) is Dictionary:return false
	if not j.get("digest") is String:return false
	if j.has("combat_ruleset") and (j["category"]!="combat" or j["legacy"] or not j["combat_ruleset"] is int or not j["combat_ruleset"] in [2,3]):return false
	if j["category"]=="noncombat" and (j["session"].has("combat_ruleset") or j["result"].has("combat_ruleset")):return false
	if not Tactics.valid_mode_context(str(j.get("kind","")),j["context"],j["manual"],j["legacy"],j["options"].get("controlled_ids",[])) or Tactics.has_mode_metadata(j["options"]):return false
	if Tactics.has_tournament_metadata(j["context"]) and (j["options"].has("manual") or Tactics.has_mode_metadata(j["session"]) or Tactics.has_mode_metadata(j["result"])):return false
	if j["category"]=="noncombat" and (Tactics.has_mode_metadata(j["session"]) or Tactics.has_mode_metadata(j["result"]) or Tactics.has_mode_metadata(j["options"])):return false
	if j["category"]=="noncombat":
		if str(j.get("kind","")) not in NONCOMBAT or j["status"]!="timed" or j["manual"] or j["legacy"] or not j["left"].is_empty() or not j["right"].is_empty() or not j["session"].is_empty() or not _passives(j).is_empty():return false
		if _rest_kind(j["kind"]):
			if j["real_ids"].size()!=1 or j["costs"].get(j["real_ids"][0])!=0:return false
		if not j["result"].get("interaction_units") is int:return false
		var planned=noncombat_duration_ms(j["kind"],int(j["result"]["interaction_units"]))
		if planned<=0:return false
		if j["result"].get("interrupted",false)==true:
			if j["kind"]!="sleep" or not j["result"].get("elapsed_ms") is int or j["result"]["elapsed_ms"]!=j["duration_ms"] or int(j["duration_ms"])<=0 or int(j["duration_ms"])>=planned:return false
		elif int(j["duration_ms"])!=planned:return false
		return j["digest"]==Worker.digest(j["result"]) and int(j["end_ms"])==int(j["start_ms"])+int(j["duration_ms"]) and j["due_ms"]==j["end_ms"]
	if j["category"]!="combat" or str(j.get("kind","")) not in MODES or not _valid_lanes(j,actor_ids):return false
	if j.has("passive_ids") and not bool(j["legacy"]):
		var defense=_passive_contract(j["kind"],j["context"],{"left":j["left"],"right":j["right"],"real_ids":j["real_ids"]},{"passive_ids":j["passive_ids"]})
		if not defense["ok"]:return false
		if not _passives(j).is_empty():
			for aid in j["real_ids"]:
				if not aid in _passives(j) and j["costs"].get(aid)!=10:return false
	for key in ["controlled_ids","detailed","rule","starting_hp"]:
		if not j["options"].has(key):return false
	if not j["legacy"] and (not Worker.valid_request(_worker_request(j)) or not Tactics.valid_bound(j["context"].get("tactic_plan",{}),j["context"],j["left"],j["right"],j["manual"])):return false
	if bool(j["manual"])!=(j["options"].get("controlled_ids")==["player"]) or (j["manual"] and not "player" in j["real_ids"]):return false
	match str(j["status"]):
		"reserved","computing":
			return not bool(j["legacy"]) and j["session"].is_empty() and j["result"].is_empty() and j["digest"]=="" and int(j["duration_ms"])==-1 and int(j["end_ms"])==-1 and j["due_ms"]==j["start_ms"]
		"manual_turn","manual_wait":
			if not bool(j["manual"]) or not j["result"].is_empty() or bool(j["session"].get("finished",false)) or int(j["end_ms"])!=-1 or int(j["duration_ms"])!=-1 or not _session_matches(j,j["session"]) or j["digest"]!=Worker.digest(j["session"]):return false
			if not bool(Combat.battle_choice(j["session"]).get("waiting",false)):return false
			var boundary=_boundary(j,duration_ms(j["session"]))
			if j["status"]=="manual_turn":return int(j["due_ms"])==boundary and int(j["turn_ms"])==-1 and int(j["deadline_ms"])==-1
			return int(j["turn_ms"])==boundary and int(j["deadline_ms"])==boundary+MANUAL_GRACE_MS and j["due_ms"]==j["deadline_ms"]
		"timed":
			return j["session"].is_empty() and _result_matches(j,j["result"]) and j["digest"]==Worker.digest(j["result"]) and int(j["duration_ms"])==duration_ms(j["result"]) and int(j["end_ms"])==_boundary(j,int(j["duration_ms"])) and j["due_ms"]==j["end_ms"]
	return false
static func validate_loaded(value:Variant,actor_ids:Dictionary,manual:Dictionary={},clock_ms:int=-1,coop_speed:bool=false) ->bool:
	# Old v4 saves have no activity_data field. Legacy manual journal remains
	# authoritative and is adopted once by the Game adapter after load; this
	# validator never touches actors, timers, rewards, RNG, or the save itself.
	if not value is Dictionary:return false
	if not manual.is_empty():
		if not manual.get("context") is Dictionary or Tactics.has_mode_metadata(manual):return false
		if manual.has("activity_job_id"):
			if not manual.get("session") is Dictionary or Tactics.has_tournament_metadata(manual["context"]) or Tactics.has_tournament_metadata(manual["session"]):return false
		else:
			# Keep the historical low-level context-only preflight valid.
			# Game's actual save loader separately requires a genuine session.
			# Any supplied session is typed and cannot add mode provenance.
			if not manual.has("session") and not value.is_empty():return false
			var legacy_session:Variant=manual.get("session",{})
			if not legacy_session is Dictionary or not Tactics.valid_legacy_manual(manual["context"],legacy_session):return false
	if value.is_empty():return not manual.has("activity_job_id")
	if not Worker.plain(value):return false
	var data:Dictionary=value
	for field in ["version","seq","rng_seed","rng_state","last_completed_ms"]:
		if not data.get(field) is int:return false
	if int(data["version"])!=VERSION or int(data["seq"])<0 or int(data["last_completed_ms"])<-1:return false
	if not data.get("jobs") is Dictionary or not data.get("busy") is Dictionary or not data.get("receipts") is Array:return false
	if not _valid_receipts(data) or (clock_ms>=0 and int(data["last_completed_ms"])>clock_ms):return false
	if not data.get("defense_busy",{}) is Dictionary or not Physiology.validate_loaded(data.get("physiology",{}),actor_ids,clock_ms):return false
	var derived:Dictionary={};var defensive:Dictionary={};var manual_id:String=""
	for id in data["jobs"]:
		var j:Variant=data["jobs"][id]
		if not _valid_job(j,id,data,actor_ids,coop_speed) or (clock_ms>=0 and int(j["start_ms"])>clock_ms):return false
		for aid in j["real_ids"]:
			if aid in _passives(j):
				if defensive.has(aid):return false
				defensive[aid]=id
			else:
				if derived.has(aid):return false
				derived[aid]=id
		if j["manual"]:
			if not manual_id.is_empty():return false
			manual_id=id
	if derived!=data["busy"] or defensive!=data.get("defense_busy",{}):return false
	for aid in defensive:
		if derived.has(aid) and not _rest_kind(str(data["jobs"][derived[aid]]["kind"])):return false
	for aid in data.get("physiology",{}):
		var mode:String=data["physiology"][aid]["mode"]
		if _rest_kind(mode) and (not derived.has(aid) or data["jobs"][derived[aid]]["kind"]!=mode):return false
	if manual.has("activity_job_id"):
		if str(manual["activity_job_id"])!=manual_id or manual_id.is_empty():return false
		var j:Dictionary=data["jobs"][manual_id]
		if manual["context"]!=j["context"] or not j["status"] in ["manual_turn","manual_wait"] or manual["session"]!=j["session"]:return false
	return true
