extends RefCounted
## Future shared NPC command authority. Pure prospective/booking validation
## only; not wired into StageD. An offer is not an accepted command seal.
## No worker, scheduler, Game or Combat import (avoid dependency cycles).
const Authority=preload("res://scripts/guild_authority.gd")
const SOURCES=["coop_leader_confirmation","coop_deputy_confirmation"]
const KINDS=["guild_raid","guild_war","guild_mass_war"]

static func _hex(v:Variant,n:int)->bool:
	if not v is String or v.length()!=n:return false
	for c in v:
		if not c in "0123456789abcdef":return false
	return true

static func _peer_shape(id:Variant)->bool:
	# Structural worker-side shape only. Actual authority below uses the
	# canonical Game account map, never a caller-provided ID prefix.
	return id is String and id.begins_with("peer_") and _hex(id.trim_prefix("peer_"),32)

static func _ordered_human_shapes(left:Array,right:Array)->Array:
	var out:Array=[]
	for id in left+right:
		if id=="player" or _peer_shape(id):out.append(id)
	return out

static func _actor(game,id:String)->Dictionary:
	return game.get_actor(id)

static func _human(game,a:Dictionary)->bool:
	return not a.is_empty() and is_same(_actor(game,str(a.get("id",""))),a) and (a.get("id")=="player" or (game.has_method("coop_real_human") and game.coop_real_human(str(a.get("id","")))))

static func _minute(v:Variant)->bool:
	return (v is int or v is float) and is_finite(float(v)) and float(v)>=0.0

static func _appointment_shape(a:Variant,issuer:String)->bool:
	if not a is Dictionary or a.size()!=(7 if a.has("deputy_authority") else 6) or a.get("npc_id")!=issuer or not a.get("leader_id") is String or a["leader_id"]==issuer or not a.get("revision") is int or int(a["revision"])<1:return false
	for key in ["joined_at","time","accepted_at"]:
		if not _minute(a.get(key)):return false
	if float(a["joined_at"])>float(a["time"]) or float(a["time"])>float(a["accepted_at"]):return false
	if a.has("deputy_authority"):
		var d:Variant=a["deputy_authority"]
		if not Authority.valid_snapshot(d) or d["id"] in [issuer,a["leader_id"]] or float(d["updated_at"])>float(a["time"]):return false
	return true

static func valid_shape(auth:Variant,left_ids:Array,right_ids:Array,issuer:String,manual:bool)->bool:
	# The old host/NPC authorization dictionaries are intentionally NOT
	# accepted here. The future caller must branch explicitly on source.
	if manual or not auth is Dictionary or not auth.get("source") in SOURCES or not auth.get("guild_id") is String or auth["guild_id"].is_empty() or not auth.get("authorized_by") is String or not auth.get("shared_humans") is Array:return false
	var deputy:bool=auth["source"]=="coop_deputy_confirmation"
	if auth.size()!=(6 if deputy else 5) or not auth["authorized_by"] in left_ids or not issuer in left_ids or issuer=="player" or _peer_shape(issuer):return false
	var ids:Array=left_ids+right_ids
	for id in ids:
		if not id is String or id.is_empty() or ids.count(id)!=1:return false
	var humans:Array=_ordered_human_shapes(left_ids,right_ids)
	if humans.size()<1 or humans.size()>2 or auth["shared_humans"]!=humans or not auth["authorized_by"] in humans or not humans.any(func(id):return _peer_shape(id)):return false
	var appointment:Variant=auth.get("appointment")
	if not _appointment_shape(appointment,issuer):return false
	if deputy:
		var d:Variant=auth.get("deputy")
		if not Authority.valid_snapshot(d) or d["id"]!=auth["authorized_by"] or appointment["leader_id"]==auth["authorized_by"]:return false
	elif auth["authorized_by"]!=appointment["leader_id"]:return false
	return true

static func prospective(game,guild:Dictionary,manager:Dictionary,context:Dictionary,left:Array,right:Array)->Dictionary:
	# No mutation, RNG, grant, acceptance, or Scheduler reservation here.
	# Form the prospective authorization only from a real existing NPC
	# appointment and actual human manager/rosters. The battle offer will
	# visibly identify this exact command choice before any human says yes.
	if not _human(game,manager) or not Authority.operational(guild,manager) or not game.guilds.any(func(g):return is_same(g,guild)):return {}
	if manager["id"]!="player" and (not game.coop_controls_actor(str(manager["id"])) or not bool(manager.get("online",false))):return {}
	if not context.get("kind") in KINDS or context.get("guild_id")!=guild.get("id") or context.get("actor_id")!=manager["id"] or context.has("tournament") or context.has("tournament_joined_ms") or context.has("tactic_plan") or context.has("coop_battle"):return {}
	var left_ids:Array=[];var right_ids:Array=[]
	for row in left:
		if not row is Dictionary or not row.get("id") is String:return {}
		left_ids.append(row["id"])
	for row in right:
		if not row is Dictionary or not row.get("id") is String:return {}
		right_ids.append(row["id"])
	if left_ids!=context.get("left_ids") or right_ids!=context.get("right_ids"):return {}
	var appointment:Variant=guild.get("tactics_appointment",{}).get("active",{})
	if not appointment is Dictionary or not appointment.get("npc_id") is String:return {}
	var issuer:String=appointment["npc_id"]
	if not _appointment_shape(appointment,issuer) or appointment["leader_id"]!=guild.get("leader_id"):return {}
	var npc:Dictionary=_actor(game,issuer)
	if npc.is_empty() or _human(game,npc) or not game.npcs.has(npc) or not Authority.member(guild,npc) or npc.get("guild_joined_at")!=appointment["joined_at"] or not bool(npc.get("online",false)):return {}
	if appointment.has("deputy_authority"):
		var delegated:Dictionary=appointment["deputy_authority"]
		if delegated!=Authority.state(guild) or not Authority.is_deputy(guild,_actor(game,delegated["id"])):return {}
	var humans:Array=[]
	for id in left_ids+right_ids:
		var a:Dictionary=_actor(game,str(id))
		if _human(game,a):humans.append(id)
	if humans!=_ordered_human_shapes(left_ids,right_ids):return {}
	var auth:Dictionary={"source":"coop_leader_confirmation","guild_id":guild["id"],"authorized_by":manager["id"],"appointment":appointment.duplicate(true),"shared_humans":humans}
	if Authority.is_deputy(guild,manager):
		auth["source"]="coop_deputy_confirmation";auth["deputy"]=Authority.state(guild)
	return auth if valid_shape(auth,left_ids,right_ids,issuer,false) else {}

static func valid_structural_booked_link(plan:Dictionary,ctx:Dictionary)->bool:
	# REQUIRED in addition to the actual StageD valid_job/offer digest and
	# scheduler/domain validators. The command plan is inside C.plan_digest;
	# never include the C seal inside the plan (would be a circular digest).
	# This check is main-thread/staged; registered_peers is the actual map.
	if plan.get("mode")!="npc" or plan.get("manual")!=false or ctx.get("tactic_plan")!=plan or not ctx.get("kind") in KINDS or ctx.has("tournament") or ctx.has("tournament_joined_ms") or not plan.get("authorization") is Dictionary or not plan.get("left_ids") is Array or not plan.get("right_ids") is Array or not plan.get("issuer_id") is String:return false
	var auth:Dictionary=plan["authorization"];var left:Array=plan["left_ids"];var right:Array=plan["right_ids"]
	if not valid_shape(auth,left,right,plan["issuer_id"],false) or ctx.get("left_ids")!=left or ctx.get("right_ids")!=right or ctx.get("actor_id")!=auth["authorized_by"] or ctx.get("guild_id")!=auth["guild_id"]:return false
	var shared:Variant=ctx.get("coop_battle")
	if not shared is Dictionary or shared.get("version")!=1 or shared.get("actor")!=auth["authorized_by"] or shared.get("humans")!=auth["shared_humans"] or not shared.get("decisions") is Dictionary or shared["decisions"].size()!=auth["shared_humans"].size() or not shared.get("scopes") is Dictionary:return false
	if not _hex(shared.get("seal"),64) or not _hex(shared.get("plan_digest"),64) or not _hex(shared.get("offer_digest"),64):return false
	var consents:Variant=plan.get("consents")
	if not consents is Dictionary or consents.size()!=left.size() or consents.get(plan["issuer_id"])!=true:return false
	for id in left:
		if not consents.get(id) is bool:return false
	for id in auth["shared_humans"]:
		var decision:Variant=shared["decisions"].get(id)
		if not decision is Dictionary or decision.size()!=2 or decision.get("accept")!=true or not decision.get("request_seq") is int or (int(decision["request_seq"])!=0 if id=="player" else int(decision["request_seq"])<1):return false
		if not shared["scopes"].get(id) is Dictionary:return false
		# Every human sees and explicitly accepts exact offer. Only a left
		# fighter follows the command. Opposition retains its ordinary AI.
		if id in left and consents.get(id)!=true:return false
	return true

static func valid_booked_link(plan:Dictionary,ctx:Dictionary,registered_peers:Dictionary)->bool:
	if not valid_structural_booked_link(plan,ctx):return false
	for aid in plan["authorization"]["shared_humans"]:
		if aid!="player" and not registered_peers.has(aid):return false
	return not registered_peers.has(plan["issuer_id"])
