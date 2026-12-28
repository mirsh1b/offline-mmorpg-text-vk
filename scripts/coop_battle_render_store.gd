extends RefCounted
## Host-private durable last replay per real guest. This is separate from the
## rolling action receipt and never enters a heartbeat as raw packet/record.
## No reserve/resolve/save, clock, reward, actor, network or scene mutations.
const Render=preload("res://scripts/coop_battle_render.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Battle=preload("res://scripts/coop_battle_contract.gd")
const Guild=preload("res://scripts/guilds.gd")
const Party=preload("res://scripts/parties.gd")
const FIELD="last_battle_render"
const RECORD_FIELDS=["receipt","canonical","scope","attachment"]
const SCOPE_FIELDS=["world","kind","group_id","tenure","generation"]
const GUILD_KINDS=["guild_raid","guild_war","guild_mass_war"]
const TEAM_KINDS=["team_arena_2v2","team_arena_5v5"]
const OWN_KINDS=["dungeon","tower","boss","arena"]

static func _bad()->Dictionary:return {"ok":false,"error":"Подтверждённая запись боя недоступна."}
static func _clock(v:Variant)->bool:return v is int and v>=0
static func _exact(v:Variant,fields:Array)->bool:
	if not v is Dictionary or v.size()!=fields.size():return false
	for field in fields:
		if not v.has(field):return false
	return true

# Stable actual group tenure, not display names or current line-up defaults.
# For Team arena, departures protects a leave/rejoin even at the same clock
# tick; a team membership is NOT a normal party membership.
static func _live_scope(game,aid:String,kind:String)->Dictionary:
	if not is_instance_valid(game) or not game.coop_real_human(aid):return {}
	var a:Dictionary=game.get_actor(aid)
	if a.get("id")!=aid:return {}
	var s:Dictionary={"world":str(game.world_nonce),"kind":kind,"group_id":"","tenure":0,"generation":0}
	if s["world"].is_empty():return {}
	if kind in GUILD_KINDS:
		var g:Dictionary=Guild.guild_of(game,a)
		if g.is_empty() or not aid in g.get("members",[]) or a.get("guild_id")!=g.get("id"):return {}
		s["group_id"]=str(g["id"]);s["tenure"]=roundi(float(a.get("guild_joined_at",0.0))*60000.0)
	elif kind=="party_dungeon":
		var p:Dictionary=Party.party_of(game,a)
		if p.is_empty() or not aid in p.get("members",[]) or a.get("party_id")!=p.get("id") or int(a.get("party_tenure",0))<1:return {}
		s["group_id"]=str(p["id"]);s["tenure"]=int(a["party_tenure"])
	elif kind in TEAM_KINDS:
		var size:String="2" if kind=="team_arena_2v2" else "5"
		var d:Variant=game.get("team_arena_data")
		if not d is Dictionary:return {}
		var group:Variant=d.get("membership",{}).get(size,{}).get(aid,"")
		if not group is String or group.is_empty():return {}
		var t:Variant=d.get("teams",{}).get(size,{}).get(group,{})
		if not t is Dictionary or t.get("active")!=true or not aid in t.get("members",[]):return {}
		var member:Variant=t.get("member_stats",{}).get(aid,{})
		var career:Variant=d.get("career",{}).get(size,{}).get(aid,{})
		if not member is Dictionary or not (member.get("joined_at") is int or member.get("joined_at") is float) or not is_finite(float(member["joined_at"])) or not career is Dictionary or not _clock(career.get("departures")):return {}
		s["group_id"]=group;s["tenure"]=roundi(float(member["joined_at"])*60000.0);s["generation"]=career["departures"]
	elif not kind in OWN_KINDS:return {}
	return s if _scope_valid(s,kind,s["world"]) else {}

static func _scope_valid(s:Variant,kind:String,world:String)->bool:
	if not _exact(s,SCOPE_FIELDS) or s.get("kind")!=kind or s.get("world")!=world or world.is_empty() or not s.get("group_id") is String or s["group_id"].length()>128 or not _clock(s.get("tenure")) or not _clock(s.get("generation")):return false
	if kind in OWN_KINDS:return s["group_id"].is_empty() and s["tenure"]==0 and s["generation"]==0
	if s["group_id"].is_empty():return false
	if kind=="party_dungeon":return s["tenure"]>0 and s["generation"]==0
	if kind in GUILD_KINDS:return s["generation"]==0
	return kind in TEAM_KINDS

# Before the canonical job is removed. Compare the actual current scopes and
# frozen actual consent with group side/context; never infer a member from
# the roster label, never authorize a passive real human.
static func capture_at_settlement(game,packet:Dictionary,aid:String)->Dictionary:
	var job:Dictionary=Scheduler.job(game,str(packet.get("job_id","")))
	if job.get("status")!="settling" or job.get("category")!="combat":return _bad()
	var kind:String=str(job.get("kind",""))
	var scope:Dictionary=_live_scope(game,aid,kind)
	if scope.is_empty():return _bad()
	var ctx:Dictionary=job.get("context",{})
	if ctx.has(Battle.KEY):
		var seal:Variant=ctx[Battle.KEY]
		if not seal is Dictionary or not Battle.valid_job(job) or seal.get("world")!=scope["world"] or not aid in seal.get("humans",[]) or seal.get("scopes",{}).get(aid)!=Battle.actor_scope(game.get_actor(aid)):return _bad()
		if kind=="party_dungeon" and scope["group_id"]!=ctx.get("party_id"):return _bad()
		if kind in GUILD_KINDS:
			var lane_id:String=str(ctx.get("guild_id","")) if Battle.ids(job.get("left",[])).has(aid) else str(ctx.get("enemy_guild_id",""))
			if scope["group_id"]!=lane_id:return _bad()
		if kind in TEAM_KINDS:
			var lane_team:String=str(ctx.get("left_team_id","")) if Battle.ids(job.get("left",[])).has(aid) else str(ctx.get("right_team_id",""))
			if scope["group_id"]!=lane_team:return _bad()
	elif not kind in OWN_KINDS:return _bad()
	var captured:Dictionary=Render.capture_pending(game,packet,aid)
	if captured.get("ok")!=true:return captured
	return {"ok":true,"pending":{"render":captured["pending"],"scope":scope}}

# Actual scheduler row and guest receipt must describe the same durable
# completion, including sanctioned optional shared/tactics proof. The public
# wire response below excludes these private account/group links.
static func canonical_row(receipt:Dictionary)->Dictionary:
	var r:Dictionary={}
	for k in ["id","seq","kind","end_ms","digest","tactics"]:
		if receipt.has(k):r[k]=receipt[k]
	if receipt.has("battle"):r[Battle.KEY]=receipt["battle"]
	elif receipt.has(Battle.KEY):r[Battle.KEY]=receipt[Battle.KEY]
	return r

# After receipt append (while the guest reservation still exists). The
# receipt must be the exact projected actual guest receipt about to be stored
# durably; return full record and refined receipt to the caller, no mutation.
# Caller clears FIELD first for any newer combat, and leaves it unchanged for
# noncombat receipts. An unavailable replay does not invalidate real rewards.
static func retain_completed(game,pending:Dictionary,canonical:Dictionary,guest_receipt:Dictionary,aid:String)->Dictionary:
	if not _exact(pending,["render","scope"]) or not pending.get("render") is Dictionary or not _scope_valid(pending["scope"],str(canonical.get("kind","")),str(game.world_nonce)):return _bad()
	if canonical_row(guest_receipt)!=canonical or guest_receipt.get("actor_id")!=aid or guest_receipt.get("durable")!=true or not guest_receipt.get("result") is Dictionary:return _bad()
	var result:Dictionary=guest_receipt["result"]
	if result.has("events") or result.has("events_digest") or result.has("render_ref") or result.get("events_omitted")!=true:return _bad()
	var bound:Dictionary=Render.bind_completed(game,pending["render"],canonical,aid)
	if bound.get("ok")!=true:return bound
	var receipt:Dictionary=guest_receipt.duplicate(true);receipt["result"]["render_ref"]=bound["render_ref"]
	var record:Dictionary={"receipt":receipt,"canonical":canonical.duplicate(true),"scope":pending["scope"].duplicate(true),"attachment":bound["attachment"]}
	return {"ok":true,"receipt":receipt,"record":record,"render_ref":bound["render_ref"]} if validate_record(record,aid,game.activity_data,Scheduler.now_ms(game),str(game.world_nonce)) else _bad()

# Retained last battle may differ from latest action (e.g. gear trade/rest).
# Require exact canonical row if present, or strict bounded ring eviction.
static func _historical(row:Dictionary,activity:Dictionary,clock_ms:int)->bool:
	if not row.get("seq") is int or row["seq"]<1 or row.get("id")!="activity_job:%d"%int(row["seq"]) or not _clock(row.get("end_ms")) or row["end_ms"]>clock_ms or not activity.get("receipts") is Array or not activity.get("jobs") is Dictionary or not activity.get("seq") is int or row["seq"]>activity["seq"] or activity["jobs"].has(row["id"]):return false
	var matches:Array=[]
	for actual in activity["receipts"]:
		if actual is Dictionary and actual.get("id")==row["id"]:matches.append(actual)
	if not matches.is_empty():return matches==[row]
	if activity["receipts"].size()!=Scheduler.RECEIPT_LIMIT:return false
	var oldest:Variant=activity["receipts"][0]
	return oldest is Dictionary and (row["end_ms"]<int(oldest.get("end_ms",-1)) or (row["end_ms"]==int(oldest.get("end_ms",-1)) and row["seq"]<int(oldest.get("seq",-1))))

# Storage validation is pure: stale visibility is not corrupt save bytes.
# Current membership is rechecked independently before every request.
static func validate_record(record:Variant,aid:String,activity:Dictionary,clock_ms:int,world:String)->bool:
	if not record is Dictionary:return false
	if record.is_empty():return true
	if not _exact(record,RECORD_FIELDS) or not record.get("receipt") is Dictionary or not record.get("canonical") is Dictionary:return false
	var receipt:Dictionary=record["receipt"];var canonical:Dictionary=record["canonical"]
	var kind:String=str(canonical.get("kind",""))
	if not kind in Scheduler.MODES or not _scope_valid(record["scope"],kind,world) or canonical_row(receipt)!=canonical or not _historical(canonical,activity,clock_ms):return false
	if not receipt.get("result") is Dictionary or receipt["result"].has("events") or receipt["result"].has("events_digest") or receipt["result"].get("events_omitted")!=true or not Render.validate_attachment(record["attachment"],receipt,aid):return false
	var packet:Dictionary=record["attachment"]["packet"]
	return receipt["result"].get("event_count")==packet["event_count"] and receipt["result"].get("winner")==packet["winner"] and receipt["result"].get("won")== (packet["initial_units"][int(packet["recipient_index"])]["side"]==packet["winner"]) and (not receipt["result"].has("viewer_side") or receipt["result"]["viewer_side"]==packet["initial_units"][int(packet["recipient_index"])]["side"])

# Called exclusively by actual Session on the verified frozen host_saved
# proof; caller also must enforce active authenticated peer, world/session/
# epoch, no custody-blocked state, and exact request reference. Never expose
# an unverified mutable live value marked "durable".
static func _frozen_record(game,frozen:Dictionary,aid:String)->Dictionary:
	if not is_instance_valid(game) or frozen.get("world_nonce")!=str(game.world_nonce) or not game.coop_real_human(aid) or not frozen.get("peer_ids") is Array or not aid in frozen["peer_ids"] or not frozen.get("accounts") is Dictionary:return {}
	var acc:Variant=frozen["accounts"].get(aid,{})
	if not acc is Dictionary or acc.get("actor_id")!=aid:return {}
	var record:Variant=acc.get(FIELD,{})
	if not _exact(record,RECORD_FIELDS) or record!=game.coop_account(aid).get(FIELD,{}) or not record.get("receipt") is Dictionary or not record["receipt"].get("result") is Dictionary:return {}
	var manifest:Variant=record["receipt"]["result"].get("render_ref")
	if not Render.valid_manifest(manifest) or record["receipt"].get("actor_id")!=aid or record["receipt"].get("durable")!=true or record["scope"]!=_live_scope(game,aid,str(record["receipt"].get("kind",""))):return {}
	return record

# Small request reference only. Do not copy attachment or private scope to a
# snapshot. Any revoked/changed/blocked reference invalidates a local replay.
static func available_reference(game,frozen:Dictionary,aid:String)->Dictionary:
	var r:Dictionary=_frozen_record(game,frozen,aid)
	return r["receipt"]["result"]["render_ref"].duplicate(true) if not r.is_empty() else {}

# Host on-demand request; full validation only after exact reference,
# current scope and frozen equality. Only recipient-specific safe attachment
# and minimal receipt travel over the authenticated reliable authority RPC.
static func confirmed_record(game,frozen:Dictionary,aid:String,manifest:Variant)->Dictionary:
	if not Render.valid_manifest(manifest):return _bad()
	var r:Dictionary=_frozen_record(game,frozen,aid)
	if r.is_empty() or r["receipt"]["result"].get("render_ref")!=manifest:return _bad()
	var activity:Dictionary={"seq":frozen.get("activity_seq"),"receipts":frozen.get("receipts"),"jobs":frozen.get("jobs")}
	if not validate_record(r,aid,activity,Scheduler.now_ms(game),str(game.world_nonce)):return _bad()
	var wire_receipt:Dictionary={}
	for key in ["id","seq","kind","end_ms","digest","actor_id","request_seq","durable"]:wire_receipt[key]=r["receipt"][key]
	wire_receipt["result"]={"render_ref":manifest.duplicate(true)}
	return {"ok":true,"receipt":wire_receipt,"attachment":r["attachment"].duplicate(true)}

# Old v5 records retain their original bytes for migration compatibility.
# Never put their unredacted historical event rows into any v6 network view.
static func receipt_wire(receipt:Dictionary,available:Dictionary={})->Dictionary:
	var r:Dictionary=receipt.duplicate(true)
	if r.get("result") is Dictionary:
		r["result"].erase("events");r["result"].erase("events_digest");r["result"]["events_omitted"]=true
		if r["result"].get("render_ref")!=available or available.is_empty():r["result"].erase("render_ref")
	return r
