extends RefCounted
## Transactional, one canonical game second for roster/social interactions.
## Actor energy/occupation and settlement clock belong to ActivityScheduler;
## shared group/membership leases prevent two actual roster decisions racing.
## No mutation or game RNG draw before a successful reservation. A genuine
## domain rejection at completion is recorded as such, not an engine failure.
const Party=preload("res://scripts/parties.gd")
const Arena=preload("res://scripts/team_arena.gd")
const Locks=preload("res://scripts/group_activity_lock.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const SCHEMA={
	"party_create":{"name":TYPE_STRING,"open_party":TYPE_BOOL,"target_size":TYPE_INT},
	"party_set_goal":{"dungeon_id":TYPE_INT,"stage":TYPE_INT,"difficulty":TYPE_STRING,"target_size":TYPE_INT,"open_party":TYPE_BOOL},
	"party_join":{"party_id":TYPE_STRING},"party_invite":{"target_id":TYPE_STRING},"party_kick":{"target_id":TYPE_STRING},
	"party_respond_invite":{"party_id":TYPE_STRING,"accept":TYPE_BOOL},"party_decide_application":{"applicant_id":TYPE_STRING,"accept":TYPE_BOOL},
	"party_leave":{},"party_disband":{},"party_offer_help":{"target_id":TYPE_STRING},"party_friend_offer":{"target_id":TYPE_STRING},
	"team_create":{"size":TYPE_INT,"name":TYPE_STRING},"team_recruit":{"size":TYPE_INT,"target_id":TYPE_STRING},
	"team_apply":{"size":TYPE_INT,"target_team_id":TYPE_STRING},"team_decide_application":{"size":TYPE_INT,"target_id":TYPE_STRING,"accept":TYPE_BOOL},
	"team_leave":{"size":TYPE_INT},"team_disband":{"size":TYPE_INT},"team_schedule":{"size":TYPE_INT,"start_hour":TYPE_INT,"end_hour":TYPE_INT},
	"team_defense":{"size":TYPE_INT,"member_ids":TYPE_ARRAY,"formation":TYPE_ARRAY},"team_attendance":{"window_key":TYPE_STRING,"attend":TYPE_BOOL}}
static func _bad(error:String)->Dictionary:return {"ok":false,"error":error}
static func _ok(data:Dictionary={})->Dictionary:
	data["ok"]=true;data["error"]="";return data
static func handles(kind:String)->bool:return SCHEMA.has(kind)
static func _valid_args(kind:String,args:Variant)->bool:
	if not handles(kind) or not args is Dictionary:return false
	var schema:Dictionary=SCHEMA[kind]
	if args.size()!=schema.size():return false
	for key in schema:
		if not args.has(key) or typeof(args[key])!=int(schema[key]):return false
		if args[key] is String and str(args[key]).length()>256:return false
	if args.has("size") and not args["size"] in [2,5]:return false
	if args.has("target_size") and (int(args["target_size"])<2 or int(args["target_size"])>5):return false
	if args.has("member_ids"):
		if args["member_ids"].size()!=int(args["size"]) or args["formation"].size() not in [0,int(args["size"])]:return false
		var seen={}
		for id in args["member_ids"]:
			if not id is String or str(id).is_empty() or str(id).length()>128 or seen.has(id):return false
			seen[id]=true
		for row in args["formation"]:
			if not row in ["auto","front","back"]:return false
	return true
static func _party_of(parties:Array,id:String)->Dictionary:
	for party in parties:
		if party is Dictionary and id in party.get("members",[]):return party
	return {}
static func _party_id(parties:Array,id:String)->Dictionary:
	for party in parties:
		if party is Dictionary and party.get("id")==id:return party
	return {}
static func _team_of(arena:Dictionary,size:int,id:String)->Dictionary:
	var key=str(size)
	return _team_id(arena,size,str(arena.get("membership",{}).get(key,{}).get(id,"")))
static func _team_id(arena:Dictionary,size:int,id:String)->Dictionary:
	var team:Dictionary=arena.get("teams",{}).get(str(size),{}).get(id,{})
	return team if bool(team.get("active",false)) else {}
static func _listed(records:Array,id:String)->bool:
	for record in records:
		if record is Dictionary and record.get("actor_id")==id:return true
	return false
static func _add_key(keys:Array,key:String)->void:
	if not key in keys:keys.append(key)
static func _party_lock(keys:Array,party:Dictionary)->bool:
	if party.is_empty():return false
	if not str(party.get("pending_battle","")).is_empty() or not str(party.get("pending_activity","")).is_empty():return false
	_add_key(keys,Locks.party_key(str(party["id"])));return true
static func _team_lock(keys:Array,team:Dictionary)->bool:
	if team.is_empty() or not str(team.get("pending_match","")).is_empty():return false
	_add_key(keys,Locks.team_key(str(team["id"])));return true
# Reconstruct the lock/consent scope from actual persisted memberships, both
# before reservation and during save validation. No actor, group or target ID
# supplied by a caller can acquire a foreign/missing group lock.
static func _scope(kind:String,aid:String,args:Dictionary,parties:Array,arena:Dictionary,actor_ids:Dictionary)->Dictionary:
	if not _valid_args(kind,args) or not actor_ids.has(aid):return _bad("Некорректное действие или герой.")
	var keys:Array=[];var participants:Array=[aid]
	var other:String=str(args.get("target_id",args.get("applicant_id","")))
	if args.has("target_id") or args.has("applicant_id"):
		if other==aid or not actor_ids.has(other):return _bad("Участник не найден.")
	if kind.begins_with("party_"):
		var own=_party_of(parties,aid);_add_key(keys,Locks.party_member(aid))
		if not other.is_empty():_add_key(keys,Locks.party_member(other))
		match kind:
			"party_create":
				if not own.is_empty():return _bad("Герой уже в пати.")
			"party_join","party_respond_invite":
				var target=_party_id(parties,args["party_id"])
				if not _party_lock(keys,target):return _bad("Группа недоступна или в бою.")
				if kind=="party_respond_invite" and not _listed(target.get("invitations",[]),aid):return _bad("Приглашение не найдено.")
				if kind=="party_join" or bool(args.get("accept",false)):
					if not own.is_empty() or target["members"].size()>=int(target["target_size"]):return _bad("Группа заполнена или герой уже в пати.")
			"party_offer_help","party_friend_offer":
				if kind=="party_offer_help" and aid!="player":return _bad("Нужна настоящая просьба игрока.")
				if kind=="party_friend_offer" and (aid=="player" or other!="player"):return _bad("Нужна реальная инициатива NPC.")
				var target=_party_of(parties,other)
				if kind=="party_friend_offer" and (not own.is_empty() or not target.is_empty()):return _bad("Герой уже в пати.")
				for group in [own,target]:
					if not group.is_empty() and not _party_lock(keys,group):return _bad("Группа сейчас в бою.")
				if kind=="party_offer_help":participants.append(other)
			_:
				if not _party_lock(keys,own):return _bad("Группа недоступна или в бою.")
				if kind!="party_leave" and own.get("leader_id")!=aid:return _bad("Решение доступно лидеру пати.")
				if kind=="party_invite":
					if not _party_of(parties,other).is_empty() or own["members"].size()>=int(own["target_size"]) or _listed(own.get("invitations",[]),other):return _bad("Нельзя пригласить этого героя.")
				if kind=="party_kick" and not other in own["members"]:return _bad("Герой не входит в пати.")
				if kind=="party_set_goal" and int(args["target_size"])<own["members"].size():return _bad("Размер меньше фактического состава.")
				if kind=="party_decide_application":
					if not _listed(own.get("applications",[]),other):return _bad("Заявка не найдена.")
					if bool(args["accept"]):
						if not _party_of(parties,other).is_empty() or own["members"].size()>=int(own["target_size"]):return _bad("Группа заполнена или герой уже в пати.")
						participants.append(other)
	else:
		if kind=="team_attendance":return _ok({"group_keys":[],"participants":participants})
		var size:int=args["size"];var own=_team_of(arena,size,aid);_add_key(keys,Locks.team_member(size,aid))
		if not other.is_empty():_add_key(keys,Locks.team_member(size,other))
		match kind:
			"team_create":
				if not own.is_empty():return _bad("Герой уже в команде.")
			"team_apply":
				var target=_team_id(arena,size,args["target_team_id"])
				if not own.is_empty() or not _team_lock(keys,target) or target["members"].size()>=size:return _bad("Команда недоступна.")
			_:
				if not _team_lock(keys,own):return _bad("Команда недоступна или в бою.")
				if kind in ["team_recruit","team_decide_application","team_disband"] and own.get("captain_id")!=aid:return _bad("Решение доступно капитану команды.")
				if kind=="team_defense":
					if own["members"].size()!=size:return _bad("Нужен полный состав.")
					for id in args["member_ids"]:
						if not id in own["members"] or not actor_ids.has(id):return _bad("Защита должна содержать реальных участников.")
					var old:Dictionary=own.get("defense",{})
					if own.get("captain_id")!=aid and (old.get("member_ids")!=args["member_ids"] or old.get("formation")!=args["formation"]):return _bad("Участник подтверждает только предложенную расстановку.")
				if kind=="team_schedule":
					if not Arena._hour_ok(int(args["start_hour"]),int(args["end_hour"])):return _bad("Укажите окно 1–6 часов.")
					var old:Dictionary=own.get("schedule",{})
					if own.get("captain_id")!=aid and (old.get("start_hour")!=args["start_hour"] or old.get("end_hour")!=args["end_hour"]):return _bad("Участник подтверждает только предложенное окно.")
				if kind=="team_recruit":
					if other=="player" or not _team_of(arena,size,other).is_empty() or own["members"].size()>=size:return _bad("Нужен свободный настоящий NPC; игрок подаёт заявку сам.")
					participants.append(other)
				if kind=="team_decide_application":
					if not _listed(own.get("applications",[]),other):return _bad("Заявка не найдена.")
					if bool(args["accept"]):
						if not _team_of(arena,size,other).is_empty() or own["members"].size()>=size:return _bad("Команда заполнена или герой уже в составе.")
						participants.append(other)
	keys.sort()
	return _ok({"group_keys":keys,"participants":participants})
static func _actor_ids(game,aid:String,args:Dictionary)->Dictionary:
	var ids:Dictionary={}
	for id in [aid,str(args.get("target_id",args.get("applicant_id","")))]+args.get("member_ids",[]):
		if id is String and not id.is_empty() and not game.get_actor(id).is_empty():ids[id]=true
	return ids
static func _online(game,actor:Dictionary,kind:String)->bool:
	return Party._online(game,actor) if kind.begins_with("party_") else Arena._online(game,actor)
static func start_scheduled(game,actor:Dictionary,kind:String,args:Dictionary)->Dictionary:
	if not _valid_args(kind,args):return _bad("Некорректные параметры группового действия.")
	var aid:String=str(actor.get("id",""))
	if aid.is_empty() or not is_same(game.get_actor(aid),actor) or not _online(game,actor,kind):return _bad("Герой не в сети или занят.")
	if kind=="team_attendance":
		# Do not reserve an actual action for an impossible work-shift slot,
		# stale consent or real conflicting commitment. Settlement rechecks.
		var status:Dictionary=Arena.attendance_status(game,actor,args["window_key"],args["attend"])
		if not status.get("ok",false):return _bad(str(status.get("reason","Согласованное окно недоступно.")))
		var ctx={"actor_id":aid,"window_key":args["window_key"],"attend":args["attend"]}
		var ticket=Scheduler.reserve_activity(game,kind,ctx,[aid],{},1)
		if ticket["ok"]:ticket["scheduled"]=true;ticket["context"]=ctx
		return ticket
	var scope=_scope(kind,aid,args,game.parties,game.team_arena_data,_actor_ids(game,aid,args))
	if not scope["ok"]:return scope
	for id in scope["participants"]:
		if not _online(game,game.get_actor(id),kind):return _bad("Участник занят или не в сети.")
	if kind in ["party_invite","party_friend_offer"] and not _online(game,game.get_actor(args["target_id"]),kind):return _bad("Получатель приглашения не в сети или занят.")
	for key in scope["group_keys"]:
		if Locks.occupied(game,key):return _bad("Другая групповая операция ещё выполняется.")
	var data=Scheduler.ensure_data(game)
	var ctx={"actor_id":aid,"args":args.duplicate(true),"group_keys":scope["group_keys"],"had_group_locks":data.has("group_locks")}
	var reserved=Scheduler.reserve_activity(game,kind,ctx,scope["participants"],{},1)
	if not reserved["ok"]:return reserved
	if not data.has("group_locks"):data["group_locks"]={}
	for key in scope["group_keys"]:data["group_locks"][key]=reserved["job_id"]
	reserved["context"]=ctx.duplicate(true);reserved["scheduled"]=true
	return reserved
static func _owned(data:Dictionary,j:Dictionary)->bool:
	var ctx:Dictionary=j.get("context",{})
	if not ctx.get("group_keys") is Array or not ctx.get("had_group_locks") is bool or ctx["group_keys"].is_empty():return false
	for key in ctx["group_keys"]:
		if data.get("group_locks",{}).get(key)!=j.get("id"):return false
	return true
static func _release(data:Dictionary,j:Dictionary,rollback:bool=false)->void:
	for key in j["context"]["group_keys"]:data["group_locks"].erase(key)
	if rollback and not bool(j["context"]["had_group_locks"]) and data["group_locks"].is_empty():data.erase("group_locks")
static func rollback_scheduled_start(game,job_id:String)->bool:
	var data=Scheduler.ensure_data(game);var j=Scheduler.job(game,job_id)
	if j.is_empty() or not handles(str(j.get("kind",""))):return false
	if j["kind"]=="team_attendance":return Scheduler.rollback_start(game,job_id)
	if not _owned(data,j) or not Scheduler.rollback_start(game,job_id):return false
	_release(data,j,true);return true
static func _execute(game,actor:Dictionary,kind:String,a:Dictionary,jid:String)->Dictionary:
	match kind:
		"party_create":return Party.create(game,actor,a["name"],a["open_party"],a["target_size"],jid)
		"party_set_goal":return Party.set_goal(game,actor,a["dungeon_id"],a["stage"],a["difficulty"],a["target_size"],a["open_party"],jid)
		"party_join":return Party.join(game,actor,a["party_id"],jid)
		"party_invite":return Party.invite(game,actor,a["target_id"],jid)
		"party_respond_invite":return Party.respond_invite(game,actor,a["party_id"],a["accept"],jid)
		"party_decide_application":return Party.decide_application(game,actor,a["applicant_id"],a["accept"],jid)
		"party_leave":return Party.leave(game,actor,jid)
		"party_kick":return Party.kick(game,actor,a["target_id"],jid)
		"party_disband":return Party.disband(game,actor,jid)
		"party_offer_help":return Party.offer_help(game,game.get_actor(a["target_id"]),actor,jid)
		"party_friend_offer":return Party.finish_friend_offer(game,actor,jid)
		"team_create":return Arena.create(game,actor,a["size"],a["name"],jid)
		"team_recruit":return Arena.recruit(game,actor,a["size"],a["target_id"],jid)
		"team_apply":return Arena.apply(game,actor,a["size"],a["target_team_id"],jid)
		"team_decide_application":return Arena.decide_application(game,actor,a["size"],a["target_id"],a["accept"],jid)
		"team_leave":return Arena.leave(game,actor,a["size"],jid)
		"team_disband":return Arena.disband(game,actor,a["size"],jid)
		"team_schedule":return Arena.schedule(game,actor,a["size"],a["start_hour"],a["end_hour"],jid)
		"team_defense":return Arena.approve_defense(game,actor,a["size"],a["member_ids"],a["formation"],jid)
		"team_attendance":return Arena.set_attendance(game,actor,a["window_key"],a["attend"],jid)
	return _bad("Неизвестное групповое действие.")
static func settle_scheduled(game,packet:Dictionary)->Dictionary:
	var data=Scheduler.ensure_data(game);var jid:String=str(packet.get("job_id",""));var j=Scheduler.job(game,jid);var kind:String=str(packet.get("kind",""))
	if not handles(kind) or j.get("status")!="settling" or j.get("kind")!=kind or j.get("context")!=packet.get("context") or j.get("real_ids")!=packet.get("real_ids") or j.get("result")!={"interaction_units":1}:return _bad("Не подтверждено завершение группового действия.")
	var ctx:Dictionary=j["context"];var aid:String=str(ctx.get("actor_id",""));var actor:Dictionary=game.get_actor(aid)
	if actor.is_empty():return _bad("Герой группового действия не найден.")
	if kind=="team_attendance":
		var args={"window_key":ctx.get("window_key"),"attend":ctx.get("attend")}
		if ctx.size()!=3 or not _valid_args(kind,args) or j["real_ids"]!=[aid]:return _bad("Некорректная запись участия.")
		var result=_execute(game,actor,kind,args,jid);return _outcome(result)
	if not _owned(data,j) or not _valid_args(kind,ctx.get("args")):return _bad("Групповые блокировки нарушены.")
	var args:Dictionary=ctx["args"]
	var scope=_scope(kind,aid,args,game.parties,game.team_arena_data,_actor_ids(game,aid,args))
	var result:Dictionary
	if not scope["ok"]:result=scope
	elif scope["participants"]!=j["real_ids"] or scope["group_keys"]!=ctx["group_keys"]:return _bad("Состав группового резервирования нарушен.")
	else:result=_execute(game,actor,kind,args,jid)
	_release(data,j)
	return _outcome(result)
static func _outcome(action:Dictionary)->Dictionary:
	# A permission/availability refusal is a completed attempt, with no
	# phantom roster/reward. Never leave a valid due job wedged forever.
	return {"ok":true,"action_ok":bool(action.get("ok",false)),"action":action,"action_error":str(action.get("error",""))}
static func validate_loaded(data:Dictionary,parties:Array,arena:Dictionary,actor_ids:Dictionary)->bool:
	if not data.get("jobs",{}) is Dictionary or not data.get("group_locks",{}) is Dictionary:return false
	for party in parties:
		if not party is Dictionary or not party.get("members") is Array or not party.get("id") is String or not party.get("leader_id") is String or not party.get("target_size") is int or not party.get("invitations") is Array or not party.get("applications") is Array:return false
	if not arena.is_empty():
		if not arena.get("membership") is Dictionary or not arena.get("teams") is Dictionary:return false
		for size in ["2","5"]:
			if not arena["membership"].get(size) is Dictionary or not arena["teams"].get(size) is Dictionary:return false
			for t in arena["teams"][size].values():
				if not t is Dictionary or not t.get("members") is Array or not t.get("id") is String or not t.get("captain_id") is String or not t.get("applications") is Array:return false
	var expected:Dictionary={}
	for jid in data.get("jobs",{}):
		var raw:Variant=data["jobs"][jid]
		if not raw is Dictionary:return false
		var j:Dictionary=raw;var kind:String=str(j.get("kind",""))
		if not handles(kind):continue
		if not j.get("context") is Dictionary or not j["context"].get("actor_id") is String or not j.get("costs") is Dictionary:return false
		var ctx:Dictionary=j["context"];var aid:String=ctx["actor_id"]
		if not actor_ids.has(aid) or j.get("id")!=jid or j.get("category")!="noncombat" or j.get("result")!={"interaction_units":1} or int(j.get("duration_ms",-1))!=1000:return false
		for cost in j.get("costs",{}).values():
			if cost!=0:return false
		if kind=="team_attendance":
			if ctx.size()!=3 or not _valid_args(kind,{"window_key":ctx.get("window_key"),"attend":ctx.get("attend")}) or j.get("real_ids")!=[aid]:return false
			continue
		if ctx.size()!=4 or not _valid_args(kind,ctx.get("args")) or not ctx.get("had_group_locks") is bool:return false
		var scope=_scope(kind,aid,ctx["args"],parties,arena,actor_ids)
		if not scope["ok"] or scope["participants"]!=j.get("real_ids") or scope["group_keys"]!=ctx.get("group_keys"):return false
		for key in scope["group_keys"]:
			if expected.has(key):return false
			expected[key]=jid
	return data.get("group_locks",{})==expected
