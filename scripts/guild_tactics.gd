extends RefCounted
## Command title is a separate guild relationship, never a rank or grant of
## treasury, recruitment, kick, scheduling, logistics or loot privileges.
const Experience=preload("res://scripts/tactics_experience.gd")
const Combat=preload("res://scripts/combat.gd")

static func _bad(message:String)->Dictionary:return {"ok":false,"error":message}
static func _ok(data:Dictionary={})->Dictionary:return {"ok":true,"error":""} if data.is_empty() else data.merged({"ok":true,"error":""})

static func _member(game,g:Dictionary,a:Dictionary)->bool:
	return not a.is_empty() and not g.is_empty() and is_same(game.get_actor(str(a.get("id",""))),a) and a.get("guild_id")==g.get("id") and a.get("id") in g.get("members",[])

static func _leader(game,g:Dictionary,a:Dictionary)->bool:
	return _member(game,g,a) and a.get("id")==g.get("leader_id") and a.get("guild_rank")=="leader"

static func _eligible(game,g:Dictionary,a:Dictionary)->bool:
	return _member(game,g,a) and a.get("id")!="player" and a.get("id")!=g.get("leader_id")

static func _state(g:Dictionary)->Dictionary:return g.get("tactics_appointment",{})
static func _matching(game,g:Dictionary,record:Dictionary)->bool:
	if record.is_empty() or record.get("leader_id")!=g.get("leader_id"):return false
	var a:Dictionary=game.get_actor(str(record.get("npc_id","")))
	return _eligible(game,g,a) and a.get("guild_joined_at",0.0)==record.get("joined_at")

static func active(game,g:Dictionary)->Dictionary:
	var record:Dictionary=_state(g).get("active",{})
	return record.duplicate(true) if _matching(game,g,record) else {}

static func status(game,g:Dictionary)->Dictionary:
	var state:Dictionary=_state(g)
	var offer:Dictionary=state.get("offer",{})
	return {"active":active(game,g),"offer":offer.duplicate(true) if _matching(game,g,offer) else {},"last":state.get("last",{}).duplicate(true)}

static func _change(g:Dictionary,state:Dictionary,kind:String,id:String,now:float)->void:
	state["revision"]=int(state.get("revision",0))+1
	state["last"]={"kind":kind,"npc_id":id,"time":now}
	g["tactics_appointment"]=state

static func offer(game,g:Dictionary,leader:Dictionary,id:String)->Dictionary:
	if not _leader(game,g,leader):return _bad("Только глава предлагает отдельную роль командира.")
	var npc:Dictionary=game.get_actor(id)
	if not _eligible(game,g,npc):return _bad("Нужен настоящий участник-NPC, не глава.")
	var state:Dictionary=_state(g)
	if active(game,g).get("npc_id")==id or status(game,g)["offer"].get("npc_id")==id:return _bad("Это предложение или назначение уже существует.")
	state["offer"]={"npc_id":id,"leader_id":leader["id"],"joined_at":npc.get("guild_joined_at",0.0),"revision":int(state.get("revision",0))+1,"time":float(game.time_min)}
	_change(g,state,"offered",id,float(game.time_min))
	return _ok()

static func respond(game,g:Dictionary,npc:Dictionary,accept:bool)->Dictionary:
	if not _eligible(game,g,npc):return _bad("Ответ даёт сам приглашённый NPC.")
	var state:Dictionary=_state(g);var pending:Dictionary=state.get("offer",{})
	if not _matching(game,g,pending) or pending.get("npc_id")!=npc.get("id"):return _bad("Нет действительного личного предложения.")
	if accept:
		state["active"]=pending.duplicate(true)
		state["active"]["revision"]=int(state.get("revision",0))+1
	state.erase("offer")
	_change(g,state,"accepted" if accept else "declined",str(npc["id"]),float(game.time_min))
	return _ok()

static func revoke(game,g:Dictionary,leader:Dictionary)->Dictionary:
	if not _leader(game,g,leader):return _bad("Только глава отзывает назначение.")
	var state:Dictionary=_state(g)
	if state.get("active",{}).is_empty() and state.get("offer",{}).is_empty():return _bad("Нет назначения или предложения.")
	var id:String=str(state.get("active",state.get("offer",{})).get("npc_id",""))
	state.erase("active");state.erase("offer");_change(g,state,"revoked",id,float(game.time_min))
	return _ok()

static func resign(game,g:Dictionary,npc:Dictionary)->Dictionary:
	if not _eligible(game,g,npc) or active(game,g).get("npc_id")!=npc.get("id"):return _bad("Отказаться от должности может сам командир.")
	var state:Dictionary=_state(g);state.erase("active");_change(g,state,"resigned",str(npc["id"]),float(game.time_min))
	return _ok()

static func consider_offer(game,g:Dictionary,npc:Dictionary)->bool:
	var pending:Dictionary=status(game,g)["offer"]
	if not _eligible(game,g,npc) or pending.get("npc_id")!=npc.get("id") or not bool(npc.get("online",false)):return false
	var p:Dictionary=npc.get("profile",{});var identity:Dictionary=npc.get("identity",{})
	# No game RNG draw and no financial/gear inputs. A decision is not a
	# forced acceptance; personality and interest in group activity matter.
	var willingness:float=float(p.get("sociability",0.5))*0.40+float(p.get("builds",0.5))*0.20+float(identity.get("ambition",0.5))*0.40
	return respond(game,g,npc,willingness>=0.43)["ok"]

static func candidates(game,g:Dictionary)->Array:
	var rows:Array=[]
	for id in g.get("members",[]):
		var npc:Dictionary=game.get_actor(str(id))
		if not _eligible(game,g,npc):continue
		var p:Dictionary=Combat.tactical_profile(npc);var xp:Dictionary=Experience.view(npc);var online:bool=bool(npc.get("online",false))
		rows.append({"id":id,"nick":str(npc.get("nick",id)),"online":online,"level":xp["level"],"xp":xp["xp"],"decisions":p["skill_label"],"skill":p["skill"]})
	rows.sort_custom(func(a,b):
		if a["online"]!=b["online"]:return a["online"]
		if a["xp"]!=b["xp"]:return a["xp"]>b["xp"]
		if a["skill"]!=b["skill"]:return a["skill"]>b["skill"]
		return str(a["id"])<str(b["id"]))
	return rows

static func preview(game,g:Dictionary,leader:Dictionary,prepared:Dictionary,manual:bool)->Dictionary:
	if not _leader(game,g,leader):return _bad("Командование передаёт только глава, не офицер.")
	var appointment:Dictionary=active(game,g)
	if appointment.is_empty():return _bad("Нет принятого назначения командира.")
	var context:Dictionary=prepared["context"];var left:Array=prepared["left"];var right:Array=prepared["right"]
	var issuer:String=str(appointment["npc_id"])
	if not issuer in context["left_ids"]:return _bad("Назначенный командир должен быть в точном готовом составе.")
	var npc:Dictionary=game.get_actor(issuer)
	if not bool(npc.get("online",false)):return _bad("Командир не в сети.")
	var answers:Dictionary={}
	for id in context["left_ids"]:
		var a:Dictionary=game.get_actor(str(id))
		if not _member(game,g,a):return _bad("Изменился состав.")
		if id=="player":
			answers[id]=not manual # confirmation is separately required at booking
		elif id==issuer:
			# Appointment grants the right to decide, not consent to every
			# target. The NPC separately considers this prepared battle.
			var p:Dictionary=a.get("profile",{})
			var interest:Dictionary=a.get("identity",{})
			answers[id]=float(p.get("sociability",0.5))*0.45+float(p.get("builds",0.5))*0.25+float(interest.get("ambition",0.5))*0.30>=0.35
		else:
			var p:Dictionary=a.get("profile",{});var relation:Dictionary=a.get("relations",{}).get(issuer,{})
			# Per-fighter, per-prepared-battle assent. No payment, power or RNG
			# influence. A declining fighter still plays their normal legal AI.
			var willingness:float=float(p.get("sociability",0.5))*0.60+float(relation.get("trust",0.0))*0.20+float(p.get("builds",0.5))*0.20
			answers[id]=willingness>=0.32
	if answers.get(issuer)!=true:return _bad("Командир отказался от этой конкретной битвы.")
	var plan:Dictionary=Experience.seal(context,left,right,manual,issuer,"npc",int(appointment["revision"]),answers,Combat.tactical_profile(npc))
	if not Experience.valid_bound(plan,context,left,right,manual):return _bad("Не удалось запечатать точный план.")
	if answers.values().count(true)<2:return _bad("Нужен хотя бы ещё один согласившийся боец; обычный бой доступен.")
	return _ok({"plan":plan,"title":context["title"],"commander":str(npc.get("nick",issuer))})
