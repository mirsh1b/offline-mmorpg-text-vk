extends RefCounted
## Command title is a separate guild relationship, never a rank or grant of
## treasury, recruitment, kick, scheduling, logistics or loot privileges.
const Experience=preload("res://scripts/tactics_experience.gd")
const Combat=preload("res://scripts/combat.gd")
const Authority=preload("res://scripts/guild_authority.gd")

static func _bad(message:String)->Dictionary:return {"ok":false,"error":message}
static func _ok(data:Dictionary={})->Dictionary:return {"ok":true,"error":""} if data.is_empty() else data.merged({"ok":true,"error":""})

static func _member(game,g:Dictionary,a:Dictionary)->bool:
	return not a.is_empty() and not g.is_empty() and is_same(game.get_actor(str(a.get("id",""))),a) and a.get("guild_id")==g.get("id") and a.get("id") in g.get("members",[])

static func _leader(game,g:Dictionary,a:Dictionary)->bool:
	return _member(game,g,a) and Authority.is_leader(g,a)

static func _manager(game,g:Dictionary,a:Dictionary)->bool:
	return _member(game,g,a) and Authority.operational(g,a)

static func _peer_human(game,id:String)->bool:
	return game.has_method("coop_real_human") and game.coop_real_human(id)

static func _eligible(game,g:Dictionary,a:Dictionary)->bool:
	return _member(game,g,a) and a.get("id")!="player" and not _peer_human(game,str(a["id"])) and a.get("id")!=g.get("leader_id")

static func _state(g:Dictionary)->Dictionary:return g.get("tactics_appointment",{})
static func _matching(game,g:Dictionary,record:Dictionary)->bool:
	if record.is_empty() or record.get("leader_id")!=g.get("leader_id"):return false
	if record.has("deputy_authority"):
		var delegated:Variant=record["deputy_authority"]
		if not Authority.valid_snapshot(delegated) or Authority.state(g)!=delegated:return false
		var deputy:Dictionary=game.get_actor(str(delegated["id"]))
		if not _member(game,g,deputy) or not Authority.is_deputy(g,deputy):return false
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
	if not _manager(game,g,leader):return _bad("Отдельную роль командира предлагает глава или заместитель.")
	var npc:Dictionary=game.get_actor(id)
	if not _eligible(game,g,npc) or id==leader["id"]:return _bad("Нужен другой настоящий участник-NPC, не глава.")
	var state:Dictionary=_state(g)
	if active(game,g).get("npc_id")==id or status(game,g)["offer"].get("npc_id")==id:return _bad("Это предложение или назначение уже существует.")
	state["offer"]={"npc_id":id,"leader_id":g["leader_id"],"joined_at":npc.get("guild_joined_at",0.0),"revision":int(state.get("revision",0))+1,"time":float(game.time_min)}
	if Authority.is_deputy(g,leader):state["offer"]["deputy_authority"]=Authority.state(g)
	_change(g,state,"offered",id,float(game.time_min))
	return _ok()

static func respond(game,g:Dictionary,npc:Dictionary,accept:bool)->Dictionary:
	if not _eligible(game,g,npc) or not bool(npc.get("online",false)):return _bad("Ответ даёт сам приглашённый NPC, когда он в сети.")
	var state:Dictionary=_state(g);var pending:Dictionary=state.get("offer",{})
	if not _matching(game,g,pending) or pending.get("npc_id")!=npc.get("id"):return _bad("Нет действительного личного предложения.")
	if accept:
		state["active"]=pending.duplicate(true)
		state["active"]["revision"]=int(state.get("revision",0))+1
		state["active"]["accepted_at"]=float(game.time_min)
	state.erase("offer")
	_change(g,state,"accepted" if accept else "declined",str(npc["id"]),float(game.time_min))
	return _ok()

static func revoke(game,g:Dictionary,leader:Dictionary)->Dictionary:
	if not _manager(game,g,leader):return _bad("Назначение отзывает глава или заместитель.")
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

# A canonical NPC leader considers the same role between genuine activities.
static func consider_leader_offer(game,g:Dictionary,leader:Dictionary)->bool:
	if not _leader(game,g,leader) or leader["id"]=="player" or _peer_human(game,str(leader["id"])) or not bool(leader.get("online",false)) or g["members"].size()<3:return false
	if not active(game,g).is_empty() or not status(game,g)["offer"].is_empty():return false
	var now:float=float(game.time_min)
	if now<float(g.get("next_tactics_offer",float(g.get("created_min",0.0))+45.0)):return false
	g["next_tactics_offer"]=now+180.0
	for candidate in candidates(game,g):
		if not candidate["online"]:continue
		return offer(game,g,leader,str(candidate["id"])).get("ok",false)
	return false

static func consider_resignation(game,g:Dictionary,npc:Dictionary)->bool:
	if active(game,g).get("npc_id")!=npc.get("id"):return false
	var relation:Dictionary=npc.get("relations",{}).get(str(g.get("leader_id","")),{})
	if float(relation.get("trust",0.0))<=-0.65 or float(npc.get("burnout",0.0))>0.90:
		return resign(game,g,npc).get("ok",false)
	return false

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
	if not _manager(game,g,leader):return _bad("Командование передаёт глава или заместитель, не обычный офицер.")
	var appointment:Dictionary=active(game,g)
	if appointment.is_empty():return _bad("Нет принятого назначения командира.")
	var context:Dictionary=prepared["context"];var left:Array=prepared["left"];var right:Array=prepared["right"]
	# Peer offer/revoke uses real operational authority. A sealed battle
	# needs a separate explicit peer consent proof; never label it NPC AI.
	if _peer_human(game,str(leader["id"])):return _bad("Командование реального гостя требует отдельного подтверждения.")
	for id in context["left_ids"]+context["right_ids"]:
		if _peer_human(game,str(id)):return _bad("Для реального гостя требуется отдельное подтверждение командования.")
	if Experience.has_tournament_metadata(context):return _bad("Турнир нельзя использовать для нового командования.")
	var issuer:String=str(appointment["npc_id"])
	if not issuer in context["left_ids"]:return _bad("Назначенный командир должен быть в точном готовом составе.")
	var npc:Dictionary=game.get_actor(issuer)
	if not bool(npc.get("online",false)):return _bad("Командир не в сети.")
	var answers:Dictionary={}
	for id in context["left_ids"]:
		var a:Dictionary=game.get_actor(str(id))
		if not _member(game,g,a):return _bad("Изменился состав.")
		if id=="player":
			answers[id]=leader["id"]=="player" and not manual # player must separately confirm; NPC leader cannot grant consent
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
	var auth:Dictionary={"source":"player_confirmation" if leader["id"]=="player" else "npc_leader","guild_id":g["id"],"authorized_by":leader["id"],"appointment":appointment.duplicate(true)}
	if Authority.is_deputy(g,leader):
		auth["source"]="player_deputy_confirmation" if leader["id"]=="player" else "npc_deputy"
		auth["deputy"]=Authority.state(g)
	var plan:Dictionary=Experience.seal(context,left,right,manual,issuer,"npc",int(appointment["revision"]),answers,Combat.tactical_profile(npc),auth)
	if not Experience.valid_bound(plan,context,left,right,manual):return _bad("Не удалось запечатать точный план.")
	if answers.values().count(true)<2:return _bad("Нужен хотя бы ещё один согласившийся боец; обычный бой доступен.")
	return _ok({"plan":plan,"title":context["title"],"commander":str(npc.get("nick",issuer))})

static func deputy_revoked(g:Dictionary,id:String,now:float)->void:
	var state:Dictionary=_state(g);var removed:bool=false
	for key in ["active","offer"]:
		var r:Dictionary=state.get(key,{})
		if r.get("deputy_authority",{}).get("id")==id:
			state.erase(key);removed=true
	if removed:_change(g,state,"revoked",id,now)

static func member_departed(g:Dictionary,id:String,now:float)->void:
	var state:Dictionary=_state(g)
	var removed:bool=false
	for key in ["active","offer"]:
		var r:Dictionary=state.get(key,{})
		if r.get("npc_id")==id or r.get("leader_id")==id or r.get("deputy_authority",{}).get("id")==id:
			state.erase(key);removed=true
	if removed:_change(g,state,"revoked",id,now)

static func valid_state(g:Dictionary,actors_by_id:Dictionary={},peer_ids:Dictionary={})->bool:
	var v:Variant=g.get("tactics_appointment",{})
	if not v is Dictionary:return false
	if v.is_empty():return true
	if not g.get("members") is Array:return false
	if not v.get("revision") is int or int(v["revision"])<1 or not v.get("last") is Dictionary:return false
	var last:Dictionary=v["last"]
	if not last.get("kind") in ["offered","accepted","declined","resigned","revoked"] or not last.get("npc_id") is String or not (last.get("time") is int or last.get("time") is float) or not is_finite(float(last["time"])):return false
	for key in ["active","offer"]:
		if not v.has(key):continue
		var r:Variant=v[key]
		if not r is Dictionary or not r.get("npc_id") is String or r["npc_id"]=="player" or not r.get("leader_id") is String or not r.get("revision") is int or int(r["revision"])<1 or int(r["revision"])>int(v["revision"]):return false
		if r["leader_id"]!=g.get("leader_id") or r["npc_id"]==r["leader_id"] or not r["npc_id"] in g.get("members",[]) or peer_ids.has(r["npc_id"]):return false
		for field in (["joined_at","time","accepted_at"] if key=="active" else ["joined_at","time"]):
			if not (r.get(field) is int or r.get(field) is float) or not is_finite(float(r[field])):return false
		if key=="active" and float(r["accepted_at"])<float(r["time"]):return false
		if r.has("deputy_authority"):
			var delegated:Variant=r["deputy_authority"]
			if not Authority.valid_snapshot(delegated) or Authority.state(g)!=delegated or float(delegated["updated_at"])>float(r["time"]) or delegated["id"]==r["npc_id"] or delegated["id"]==r["leader_id"]:return false
			if not actors_by_id.is_empty() and not Authority.is_deputy(g,actors_by_id.get(delegated["id"],{})):return false
		if not actors_by_id.is_empty():
			var npc:Dictionary=actors_by_id.get(r["npc_id"],{});var leader:Dictionary=actors_by_id.get(r["leader_id"],{})
			if npc.get("guild_id")!=g.get("id") or npc.get("guild_joined_at")!=r["joined_at"] or leader.get("guild_id")!=g.get("id") or leader.get("guild_rank")!="leader":return false
	return true
