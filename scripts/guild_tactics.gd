extends RefCounted
## Command title is a separate guild relationship, never a rank or grant of
## treasury, recruitment, kick, scheduling, logistics or loot privileges.
const Experience=preload("res://scripts/tactics_experience.gd")
const Combat=preload("res://scripts/combat.gd")
const Authority=preload("res://scripts/guild_authority.gd")
const SharedAuthority=preload("res://scripts/coop_tactic_authority.gd")
const HUMAN_ACTIONS=["tactic_offer_human","tactic_offer_npc","tactic_respond_human","tactic_revoke","tactic_resign_human"]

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
	# Existing automatic commander is always a genuine NPC.
	return _member(game,g,a) and a.get("id")!="player" and not _peer_human(game,str(a["id"])) and a.get("id")!=g.get("leader_id")

static func _real_human(game,a:Dictionary)->bool:
	return not a.is_empty() and is_same(game.get_actor(str(a.get("id",""))),a) and (a.get("id")=="player" or _peer_human(game,str(a.get("id",""))))

static func _explicit_human(game,a:Dictionary)->bool:
	# Guest actions require the authenticated server dispatch scope. A read
	# model, accepted appointment or copied actor ID is never authority.
	if not _real_human(game,a):return false
	var id:String=str(a["id"])
	return id=="player" or (game.coop_controls_actor(id) and game.get("_coop_dispatch_actor_id")==id and bool(a.get("online",false)))

static func _human_eligible(game,g:Dictionary,a:Dictionary)->bool:
	return _member(game,g,a) and _real_human(game,a) and a.get("id")!=g.get("leader_id")

static func _human_record(r:Dictionary)->bool:
	return r.get("commander_kind")=="human" and r.get("commander_id") is String and not r.has("npc_id")

static func commander_id(r:Dictionary)->String:
	return str(r.get("commander_id","")) if _human_record(r) else str(r.get("npc_id",""))

static func _state(g:Dictionary)->Dictionary:return g.get("tactics_appointment",{})
static func _matching(game,g:Dictionary,record:Dictionary)->bool:
	if record.is_empty() or record.get("leader_id")!=g.get("leader_id"):return false
	if record.has("deputy_authority"):
		var delegated:Variant=record["deputy_authority"]
		if not Authority.valid_snapshot(delegated) or Authority.state(g)!=delegated:return false
		var deputy:Dictionary=game.get_actor(str(delegated["id"]))
		if not _member(game,g,deputy) or not Authority.is_deputy(g,deputy):return false
	var a:Dictionary=game.get_actor(commander_id(record))
	var eligible:bool=_human_eligible(game,g,a) if _human_record(record) else _eligible(game,g,a)
	return eligible and a.get("guild_joined_at",0.0)==record.get("joined_at")

static func active(game,g:Dictionary)->Dictionary:
	var record:Dictionary=_state(g).get("active",{})
	return record.duplicate(true) if _matching(game,g,record) else {}

static func status(game,g:Dictionary)->Dictionary:
	var state:Dictionary=_state(g)
	var offer:Dictionary=state.get("offer",{})
	return {"active":active(game,g),"offer":offer.duplicate(true) if _matching(game,g,offer) else {},"last":state.get("last",{}).duplicate(true)}

static func _change(g:Dictionary,state:Dictionary,kind:String,id:String,now:float,human:bool=false)->void:
	state["revision"]=int(state.get("revision",0))+1
	state["last"]={"kind":kind,"commander_id":id,"commander_kind":"human","time":now} if human else {"kind":kind,"npc_id":id,"time":now}
	g["tactics_appointment"]=state

static func offer(game,g:Dictionary,leader:Dictionary,id:String)->Dictionary:
	if not _manager(game,g,leader):return _bad("Отдельную роль командира предлагает глава или заместитель.")
	if _peer_human(game,str(leader["id"])) and not _explicit_human(game,leader):return _bad("Требуется действие самого гостя.")
	var npc:Dictionary=game.get_actor(id)
	if not _eligible(game,g,npc) or id==leader["id"]:return _bad("Нужен другой настоящий участник-NPC, не глава.")
	var state:Dictionary=_state(g)
	if active(game,g).get("npc_id")==id or status(game,g)["offer"].get("npc_id")==id:return _bad("Это предложение или назначение уже существует.")
	state["offer"]={"npc_id":id,"leader_id":g["leader_id"],"joined_at":npc.get("guild_joined_at",0.0),"revision":int(state.get("revision",0))+1,"time":float(game.time_min)}
	if Authority.is_deputy(g,leader):state["offer"]["deputy_authority"]=Authority.state(g)
	_change(g,state,"offered",id,float(game.time_min))
	return _ok()

# New actor-aware title only. This never generates a battle seal or awards
# tactical XP. Actual humans must personally accept the exact current offer.
static func human_candidates(game,g:Dictionary,manager:Dictionary)->Array:
	var rows:Array=[]
	if not _manager(game,g,manager) or not _real_human(game,manager):return rows
	for aid in g.get("members",[]):
		var a:Dictionary=game.get_actor(str(aid))
		if not _human_eligible(game,g,a) or aid==manager["id"]:continue
		var xp:Dictionary=Experience.view(a)
		rows.append({"id":aid,"nick":str(a.get("nick",aid)),"online":bool(a.get("online",false)),"commander_kind":"human","level":xp["level"],"xp":xp["xp"],"joined_ms":roundi(float(a.get("guild_joined_at",0.0))*60000.0)})
	rows.sort_custom(func(a,b):return str(a["id"])<str(b["id"]))
	return rows

static func human_status(game,g:Dictionary,viewer:Dictionary)->Dictionary:
	if not _member(game,g,viewer) or not _real_human(game,viewer):return {}
	var view:Dictionary=status(game,g)
	view["revision"]=int(_state(g).get("revision",0))
	view["may_offer"]=_manager(game,g,viewer);view["may_revoke"]=_manager(game,g,viewer) and (not view["active"].is_empty() or not view["offer"].is_empty())
	view["may_respond"]=_human_record(view["offer"]) and commander_id(view["offer"])==viewer["id"]
	view["may_resign"]=_human_record(view["active"]) and commander_id(view["active"])==viewer["id"]
	return view

static func offer_npc_explicit(game,g:Dictionary,manager:Dictionary,target_id:String,expected_revision:int,joined_ms:int)->Dictionary:
	if not _manager(game,g,manager) or not _explicit_human(game,manager):return _bad("Предложение делает сам глава или заместитель.")
	var npc:Dictionary=game.get_actor(target_id)
	if not _eligible(game,g,npc) or roundi(float(npc.get("guild_joined_at",0.0))*60000.0)!=joined_ms or int(_state(g).get("revision",0))!=expected_revision:return _bad("Состав или назначение изменилось.")
	return offer(game,g,manager,target_id)

static func revoke_explicit(game,g:Dictionary,manager:Dictionary,expected_revision:int)->Dictionary:
	if not _manager(game,g,manager) or not _explicit_human(game,manager) or int(_state(g).get("revision",0))!=expected_revision:return _bad("Назначение или полномочия изменились.")
	return revoke(game,g,manager)

static func offer_human(game,g:Dictionary,manager:Dictionary,target_id:String,expected_revision:int,joined_ms:int)->Dictionary:
	if not _manager(game,g,manager) or not _explicit_human(game,manager):return _bad("Предложение делает сам глава или заместитель.")
	var a:Dictionary=game.get_actor(target_id)
	if not _human_eligible(game,g,a) or target_id==manager["id"] or roundi(float(a.get("guild_joined_at",0.0))*60000.0)!=joined_ms:return _bad("Состав или срок участия изменился.")
	var state:Dictionary=_state(g)
	if expected_revision!=int(state.get("revision",0)) or commander_id(active(game,g))==target_id or commander_id(status(game,g)["offer"])==target_id:return _bad("Предложение изменилось или уже существует.")
	state["offer"]={"commander_id":target_id,"commander_kind":"human","leader_id":g["leader_id"],"joined_at":a.get("guild_joined_at",0.0),"revision":int(state.get("revision",0))+1,"time":float(game.time_min)}
	if Authority.is_deputy(g,manager):state["offer"]["deputy_authority"]=Authority.state(g)
	_change(g,state,"offered",target_id,float(game.time_min),true)
	return _ok()

static func respond_human(game,g:Dictionary,a:Dictionary,accept:bool,expected_revision:int)->Dictionary:
	if not _human_eligible(game,g,a) or not _explicit_human(game,a):return _bad("Ответ даёт только сам приглашённый игрок.")
	var state:Dictionary=_state(g);var pending:Dictionary=state.get("offer",{})
	if not _human_record(pending) or not _matching(game,g,pending) or commander_id(pending)!=a.get("id") or int(pending.get("revision",-1))!=expected_revision or int(state.get("revision",-1))!=expected_revision:return _bad("Нет точного действительного предложения.")
	if accept:
		state["active"]=pending.duplicate(true)
		state["active"]["revision"]=int(state.get("revision",0))+1
		state["active"]["accepted_at"]=float(game.time_min)
	state.erase("offer")
	_change(g,state,"accepted" if accept else "declined",str(a["id"]),float(game.time_min),true)
	return _ok()

static func resign_human(game,g:Dictionary,a:Dictionary,expected_revision:int)->Dictionary:
	if not _human_eligible(game,g,a) or not _explicit_human(game,a):return _bad("Отказаться может сам действующий командир.")
	var state:Dictionary=_state(g);var current:Dictionary=active(game,g)
	if not _human_record(current) or commander_id(current)!=a.get("id") or int(state.get("revision",-1))!=expected_revision:return _bad("Назначение изменилось.")
	state.erase("active");_change(g,state,"resigned",str(a["id"]),float(game.time_min),true)
	return _ok()


static func valid_human_action(kind:String,args:Dictionary)->bool:
	if not kind in HUMAN_ACTIONS or not args.get("expected_revision") is int or int(args["expected_revision"])<0:return false
	if kind in ["tactic_offer_human","tactic_offer_npc"]:
		return args.size()==3 and args.get("target_id") is String and not args["target_id"].is_empty() and args["target_id"].length()<=128 and args.get("joined_ms") is int and int(args["joined_ms"])>=0
	if kind=="tactic_respond_human":return args.size()==2 and args.get("accept") is bool
	return args.size()==1

static func human_action(game,g:Dictionary,a:Dictionary,kind:String,args:Dictionary)->Dictionary:
	# Future authenticated direct actor handler; no Scheduler receipt is
	# fabricated for an existing noncombat direct appointment. The real
	# canonical slot and exact saved generation are the authority.
	if not valid_human_action(kind,args) or not _explicit_human(game,a) or not _member(game,g,a) or not game.guilds.any(func(row):return is_same(row,g)) or not game.save_enabled or game.offline_catchup_active or not game._activity_unsaved.is_empty() or not game._activity_clock_error.is_empty() or not game.manual_pending.is_empty() or game.activity_busy(str(a["id"])):return _bad("Дождитесь безопасного сохранения и своего действия.")
	var present:bool=g.has("tactics_appointment");var before:Dictionary=_state(g).duplicate(true)
	var result:Dictionary={}
	match kind:
		"tactic_offer_human":result=offer_human(game,g,a,args["target_id"],args["expected_revision"],args["joined_ms"])
		"tactic_offer_npc":result=offer_npc_explicit(game,g,a,args["target_id"],args["expected_revision"],args["joined_ms"])
		"tactic_respond_human":result=respond_human(game,g,a,args["accept"],args["expected_revision"])
		"tactic_revoke":result=revoke_explicit(game,g,a,args["expected_revision"])
		"tactic_resign_human":result=resign_human(game,g,a,args["expected_revision"])
	if not result.get("ok",false):return result
	var prior:int=int(game._save_committed_generation);var prior_hash:String=str(game._save_expected_hash);var expected:int=int(game._save_generation)+1
	if not game.save_game():
		# Roll back only if the previous actual durable file is unchanged.
		if int(game._save_committed_generation)!=prior or str(game._save_expected_hash)!=prior_hash or game._file_identity(game._save_absolute())!=prior_hash:
			game._activity_clock_error="Не подтверждено атомарное назначение командира.";return _bad(game._activity_clock_error)
		if present:g["tactics_appointment"]=before
		else:g.erase("tactics_appointment")
		return _bad("Назначение не сохранено. Изменения отменены.")
	if int(game._save_committed_generation)!=expected or str(game._save_expected_hash).is_empty() or game._file_identity(game._save_absolute())!=str(game._save_expected_hash):
		game._activity_clock_error="Не подтверждено сохранённое назначение командира.";return _bad(game._activity_clock_error)
	game.changed.emit()
	return _ok({"durable":true,"revision":int(_state(g).get("revision",0))})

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
	if _peer_human(game,str(leader["id"])) and not _explicit_human(game,leader):return _bad("Требуется действие самого гостя.")
	var state:Dictionary=_state(g)
	if state.get("active",{}).is_empty() and state.get("offer",{}).is_empty():return _bad("Нет назначения или предложения.")
	var record:Dictionary=state.get("active",state.get("offer",{}))
	var id:String=commander_id(record)
	state.erase("active");state.erase("offer");_change(g,state,"revoked",id,float(game.time_min),_human_record(record))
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
	if _human_record(appointment):return _bad("Реальный командир должен сам отдавать команды; обычный автобой не даёт ему опыт командования.")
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

static func preview_shared(game,g:Dictionary,leader:Dictionary,prepared:Dictionary)->Dictionary:
	if not _manager(game,g,leader):return _bad("Командование передаёт глава или заместитель, не обычный офицер.")
	var appointment:Dictionary=active(game,g)
	if appointment.is_empty():return _bad("Нет принятого назначения командира.")
	if _human_record(appointment):return _bad("Реальный командир должен сам отдавать команды; обычный автобой не даёт ему опыт командования.")
	var context:Dictionary=prepared["context"];var left:Array=prepared["left"];var right:Array=prepared["right"]
	var auth:Dictionary=SharedAuthority.prospective(game,g,leader,context,left,right)
	if auth.is_empty():return _bad("Не подтверждены настоящий состав и полномочия командира.")
	if Experience.has_tournament_metadata(context):return _bad("Турнир нельзя использовать для нового командования.")
	var issuer:String=str(appointment["npc_id"])
	if not issuer in context["left_ids"]:return _bad("Назначенный командир должен быть в точном готовом составе.")
	var npc:Dictionary=game.get_actor(issuer)
	if not bool(npc.get("online",false)):return _bad("Командир не в сети.")
	var answers:Dictionary={}
	for id in context["left_ids"]:
		var a:Dictionary=game.get_actor(str(id))
		if not _member(game,g,a):return _bad("Изменился состав.")
		if _real_human(game,a):
			# Prospective plan: true is the exact proposed command mode, not a received response.
			# Every actual human must explicitly assent to the digest before booking.
			answers[id]=true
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
	var plan:Dictionary=Experience.seal(context,left,right,false,issuer,"npc",int(appointment["revision"]),answers,Combat.tactical_profile(npc),auth)
	if not Experience.valid(plan,left,right) or plan["binding"]!=Experience.binding(context,left,right,false):return _bad("Не удалось запечатать точный план.")
	if answers.values().count(true)<2:return _bad("Нужен хотя бы ещё один согласившийся боец; обычный бой доступен.")
	return _ok({"plan":plan,"title":context["title"],"commander":str(npc.get("nick",issuer))})

static func deputy_revoked(g:Dictionary,id:String,now:float)->void:
	var state:Dictionary=_state(g);var removed:bool=false;var human_id:String=""
	for key in ["active","offer"]:
		var r:Dictionary=state.get(key,{})
		if r.get("deputy_authority",{}).get("id")==id:
			if _human_record(r):human_id=commander_id(r)
			state.erase(key);removed=true
	if removed:_change(g,state,"revoked",human_id if not human_id.is_empty() else id,now,not human_id.is_empty())

static func member_departed(g:Dictionary,id:String,now:float)->void:
	var state:Dictionary=_state(g)
	var removed:bool=false;var human_id:String=""
	for key in ["active","offer"]:
		var r:Dictionary=state.get(key,{})
		if commander_id(r)==id or r.get("leader_id")==id or r.get("deputy_authority",{}).get("id")==id:
			if _human_record(r):human_id=commander_id(r)
			state.erase(key);removed=true
	if removed:_change(g,state,"revoked",human_id if not human_id.is_empty() else id,now,not human_id.is_empty())

static func valid_state(g:Dictionary,actors_by_id:Dictionary={},peer_ids:Dictionary={})->bool:
	var v:Variant=g.get("tactics_appointment",{})
	if not v is Dictionary:return false
	if v.is_empty():return true
	if not g.get("members") is Array:return false
	if not v.get("revision") is int or int(v["revision"])<1 or not v.get("last") is Dictionary:return false
	var last:Dictionary=v["last"]
	if not last.get("kind") in ["offered","accepted","declined","resigned","revoked"] or not (last.get("time") is int or last.get("time") is float) or not is_finite(float(last["time"])):return false
	if _human_record(last):
		if last.size()!=4 or (commander_id(last)!="player" and not peer_ids.has(commander_id(last))):return false
	elif not last.get("npc_id") is String:return false
	for key in ["active","offer"]:
		if not v.has(key):continue
		var r:Variant=v[key]
		if not r is Dictionary or not r.get("leader_id") is String or not r.get("revision") is int or int(r["revision"])<1 or int(r["revision"])>int(v["revision"]):return false
		var human:bool=_human_record(r);var cid:String=commander_id(r)
		if human:
			var size:int=6+(1 if key=="active" else 0)+(1 if r.has("deputy_authority") else 0)
			if r.size()!=size or (cid!="player" and not peer_ids.has(cid)):return false
		elif not r.get("npc_id") is String or cid=="player" or peer_ids.has(cid) or r.has("commander_id") or r.has("commander_kind"):return false
		if r["leader_id"]!=g.get("leader_id") or cid==r["leader_id"] or not cid in g.get("members",[]):return false
		for field in (["joined_at","time","accepted_at"] if key=="active" else ["joined_at","time"]):
			if not (r.get(field) is int or r.get(field) is float) or not is_finite(float(r[field])):return false
		if key=="active" and float(r["accepted_at"])<float(r["time"]):return false
		if r.has("deputy_authority"):
			var delegated:Variant=r["deputy_authority"]
			if not Authority.valid_snapshot(delegated) or Authority.state(g)!=delegated or float(delegated["updated_at"])>float(r["time"]) or delegated["id"]==cid or delegated["id"]==r["leader_id"]:return false
			if not actors_by_id.is_empty() and not Authority.is_deputy(g,actors_by_id.get(delegated["id"],{})):return false
		if not actors_by_id.is_empty():
			var npc:Dictionary=actors_by_id.get(cid,{});var leader:Dictionary=actors_by_id.get(r["leader_id"],{})
			if npc.get("guild_id")!=g.get("id") or npc.get("guild_joined_at")!=r["joined_at"] or leader.get("guild_id")!=g.get("id") or leader.get("guild_rank")!="leader":return false
	return true
