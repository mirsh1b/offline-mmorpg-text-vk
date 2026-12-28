extends RefCounted
## Human-authored co-op messages are separate from NPC/world simulation chat.
## Pure staged transactions: no Game.player swap, Scheduler/RNG/reward or clock
## mutation. The host owns authentication, its actual clock and atomic save.
## A prepared/staged row is NOT a durable receipt and must never be published.
const Worker=preload("res://scripts/activity_combat_worker.gd")
const VERSION=1
const LIMIT=512
const MAX_CHARS=250
const MAX_BYTES=1000
const MIN_WALL_GAP_MS=750
const MAX_SEQ=1000000000
const CHANNELS=["world","direct","guild","party"]

static func _bad(message:String)->Dictionary:
	return {"ok":false,"error":message}

static func _keys(v:Variant,fields:Array)->bool:
	if not v is Dictionary or v.size()!=fields.size():return false
	for k in fields:
		if not v.has(k):return false
	return true

static func _peer_id(v:Variant)->bool:
	if not v is String or not v.begins_with("peer_") or v.length()!=37:return false
	for c in v.substr(5):
		if not c in "0123456789abcdef":return false
	return true

static func _humans(snapshot:Dictionary)->Dictionary:
	var out:Dictionary={}
	var host:Variant=snapshot.get("player",{})
	var peers:Variant=snapshot.get("peer_actors",[])
	var accounts:Variant=snapshot.get("coop_accounts",{})
	if not host is Dictionary or host.get("id")!="player" or not host.get("nick") is String or not peers is Array or not accounts is Dictionary or peers.size()!=accounts.size():return {}
	out["player"]=host
	for a in peers:
		if not a is Dictionary or not _peer_id(a.get("id")) or not a.get("nick") is String or out.has(a["id"]):return {}
		var account:Variant=accounts.get(a["id"])
		if not account is Dictionary or account.get("actor_id")!=a["id"]:return {}
		out[a["id"]]=a
	return out

# Save only the domain records required to prove chat scope, never game
# inventories, token hashes or NPC histories. This structure stays host-only.
static func compact(snapshot:Dictionary)->Dictionary:
	var humans:Dictionary=_humans(snapshot)
	if humans.is_empty():return {}
	var out:Dictionary={"world_nonce":snapshot.get("world_nonce",""),"time_min":snapshot.get("time_min",-1.0),"player":{},"peer_actors":[],"coop_accounts":{},"guilds":[],"parties":[]}
	for aid in humans:
		var actor:Dictionary=humans[aid]
		var row:Dictionary={}
		for key in ["id","nick","online","guild_id","guild_joined_at","party_id","party_tenure"]:
			if actor.has(key):row[key]=actor[key]
		if aid=="player":out["player"]=row
		else:
			out["peer_actors"].append(row);out["coop_accounts"][aid]={"actor_id":aid}
	for which in ["guild","party"]:
		var ids:Array=[]
		for actor in humans.values():
			var id:String=str(actor.get(which+"_id",""))
			if not id.is_empty() and not id in ids:ids.append(id)
		var field:String="guilds" if which=="guild" else "parties"
		for group in snapshot.get(field,[]):
			if group is Dictionary and group.get("id") in ids and group.get("members") is Array:
				out[field].append({"id":group["id"],"members":group["members"].duplicate(true)})
	return out

static func frozen(snapshot:Dictionary)->Dictionary:
	var state:Dictionary=compact(snapshot)
	var ledger:Variant=snapshot.get("coop_human_chat",{})
	if state.is_empty() or not validate(state,ledger):return {}
	return {"state":state,"ledger":ledger.duplicate(true),"proof":proof(ledger)}

static func valid_command(action:String,args:Dictionary)->bool:
	if action!="human_chat_send" or not args.get("channel") in CHANNELS or not args.get("view_revision") is int or int(args["view_revision"])<0 or clean_text(args.get("text")).is_empty():return false
	if args["channel"]=="direct":
		return _keys(args,["channel","text","view_revision","recipient_id"]) and (args.get("recipient_id")=="player" or _peer_id(args.get("recipient_id")))
	return _keys(args,["channel","text","view_revision"])

static func own_receipt(ledger:Dictionary,aid:String)->Dictionary:
	# Called with already-validated frozen ledger only. Never return another
	# human's latest message or any text/stamp in the public receipt.
	var rows:Array=ledger.get("messages",[])
	for idx in range(rows.size()-1,-1,-1):
		var row:Dictionary=rows[idx]
		if row.get("author_id")==aid:
			return {"id":row["id"],"seq":row["seq"],"author_id":row["author_id"],"channel":row["channel"],"world_ms":row["world_ms"],"digest":row["digest"],"durable":true}
	return {}

static func _now_ms(snapshot:Dictionary)->int:
	var t:Variant=snapshot.get("time_min")
	if not (t is float or t is int) or not is_finite(float(t)) or float(t)<0.0:return -1
	return roundi(float(t)*60000.0)

static func new_ledger(world_nonce:String)->Dictionary:
	if world_nonce.is_empty():return {}
	return {"version":VERSION,"world_nonce":world_nonce,"seq":0,"messages":[],"last_sent_wall":{},"wall_highwater_ms":0}

static func clean_text(v:Variant)->String:
	if not v is String:return ""
	var s:String=v.replace("\r\n"," ").replace("\r"," ").replace("\n"," ").replace("\t"," ").strip_edges()
	if s.is_empty() or s.length()>MAX_CHARS or s.to_utf8_buffer().size()>MAX_BYTES:return ""
	for i in range(s.length()):
		var c:int=s.unicode_at(i)
		if c<32 or (c>=127 and c<=159) or (c>=0x202a and c<=0x202e) or (c>=0x2066 and c<=0x2069):return ""
	return s

static func _scope(snapshot:Dictionary,actor:Dictionary,channel:String)->Dictionary:
	if not channel in ["guild","party"]:return {}
	var group_id:Variant=actor.get(channel+"_id","")
	var groups:Variant=snapshot.get("guilds" if channel=="guild" else "parties",[])
	if not group_id is String or group_id.is_empty() or not groups is Array:return {}
	var found:bool=false
	for g in groups:
		if g is Dictionary and g.get("id")==group_id and g.get("members") is Array and actor.get("id") in g["members"]:
			if found:return {}
			found=true
	if not found:return {}
	if channel=="guild":
		# Exact continuous canonical guild tenure, not a rounded display value.
		var joined:Variant=actor.get("guild_joined_at")
		if not (joined is float or joined is int) or not is_finite(float(joined)) or float(joined)<0.0 or float(joined)>float(snapshot.get("time_min",-1.0)):return {}
		return {"scope_id":group_id,"joined_min":float(joined)}
	# Shared-battle persistent canonical party tenure (not an independent
	# chat epoch). Missing legacy stamp cannot authorize private history.
	var tenure:Variant=actor.get("party_tenure")
	if not tenure is int or tenure<=0:return {}
	return {"scope_id":group_id,"tenure":tenure}

static func _group_audience(snapshot:Dictionary,humans:Dictionary,aid:String,channel:String)->Dictionary:
	var own:Dictionary=_scope(snapshot,humans.get(aid,{}),channel)
	if own.is_empty():return {}
	var audience:Dictionary={}
	var keys:Array=humans.keys();keys.sort()
	for id in keys:
		var s:Dictionary=_scope(snapshot,humans[id],channel)
		if not s.is_empty() and s["scope_id"]==own["scope_id"]:audience[id]=s
	return audience

static func authority(snapshot:Dictionary,aid:String)->Dictionary:
	# Internal only. Includes real current human audience/tenure, never sent
	# as raw private stamps to the other peer.
	var humans:Dictionary=_humans(snapshot)
	if not humans.has(aid):return {}
	var keys:Array=humans.keys();keys.sort()
	return {"world_nonce":snapshot.get("world_nonce",""),"actor_id":aid,"humans":keys,"guild":_group_audience(snapshot,humans,aid,"guild"),"party":_group_audience(snapshot,humans,aid,"party")}

static func proof(ledger:Dictionary)->Dictionary:
	if not _keys(ledger,["version","world_nonce","seq","messages","last_sent_wall","wall_highwater_ms"]) or ledger.get("version")!=VERSION or not ledger.get("world_nonce") is String or not ledger.get("seq") is int or not ledger.get("messages") is Array:return {}
	var digest:String=Worker.digest(ledger)
	if digest.is_empty():return {}
	var tail:Dictionary={}
	if not ledger["messages"].is_empty():
		if not ledger["messages"][-1] is Dictionary:return {}
		tail=ledger["messages"][-1]
	return {"world_nonce":ledger["world_nonce"],"seq":ledger["seq"],"digest":digest,"last_id":tail.get("id",""),"last_digest":tail.get("digest","")}

static func prepare(snapshot:Dictionary,ledger:Dictionary,authenticated_author:String,args:Dictionary,revision:int,confirmed_authority:Dictionary)->Dictionary:
	# authenticated_author, revision and confirmed_authority are supplied by
	# the host, never untrusted RPC arguments. Both sides use this same route.
	if not args.get("channel") is String or not args["channel"] in CHANNELS:return _bad("Неизвестный канал.")
	var channel:String=args["channel"]
	var fields:Array=["channel","text","view_revision"]
	if channel=="direct":fields.append("recipient_id")
	if not _keys(args,fields) or not args.get("view_revision") is int or args["view_revision"]!=revision:return _bad("Чат изменился. Обновите окно.")
	var cleaned:String=clean_text(args.get("text"))
	if cleaned.is_empty():return _bad("Введите сообщение до 250 символов.")
	var humans:Dictionary=_humans(snapshot)
	var current:Dictionary=authority(snapshot,authenticated_author)
	if current.is_empty() or current!=confirmed_authority or not humans.has(authenticated_author):return _bad("Доступ к каналу изменился.")
	var p:Dictionary=proof(ledger)
	if p.is_empty() or p["world_nonce"]!=snapshot.get("world_nonce","") or p["seq"]<0 or p["seq"]>=MAX_SEQ:return _bad("Журнал чата недоступен.")
	var now:int=_now_ms(snapshot)
	if now<0:return _bad("Часы мира недоступны.")
	var audience:Dictionary={}
	var scope_id:String=""
	var recipient_id:String=""
	if channel=="direct":
		if not args.get("recipient_id") is String or args["recipient_id"]==authenticated_author or not humans.has(args["recipient_id"]):return _bad("Выберите реального игрока.")
		recipient_id=args["recipient_id"]
		audience={authenticated_author:{"kind":"direct"},recipient_id:{"kind":"direct"}}
	elif channel in ["guild","party"]:
		audience=current[channel]
		if not audience.has(authenticated_author) or audience.size()<2:return _bad("В этом канале нет другого реального игрока.")
		scope_id=audience[authenticated_author]["scope_id"]
	elif humans.size()<2:return _bad("В мире пока нет другого реального игрока.")
	var normalized:Dictionary={"channel":channel,"text":cleaned,"view_revision":revision}
	if channel=="direct":normalized["recipient_id"]=recipient_id
	var ctx:Dictionary={"author_id":authenticated_author,"args":normalized,"authority":current,"audience":audience,"scope_id":scope_id,"recipient_id":recipient_id,"world_ms":now,"before":p}
	ctx["digest"]=Worker.digest(ctx)
	if ctx["digest"].is_empty():return _bad("Не удалось подготовить сообщение.")
	return {"ok":true,"context":ctx}

static func stage(snapshot:Dictionary,ledger:Dictionary,context:Dictionary,revision:int)->Dictionary:
	if not _keys(context,["author_id","args","authority","audience","scope_id","recipient_id","world_ms","before","digest"]) or not context.get("author_id") is String or not context.get("args") is Dictionary or not context.get("authority") is Dictionary:return _bad("Неверное сообщение.")
	var again:Dictionary=prepare(snapshot,ledger,context["author_id"],context["args"],revision,context["authority"])
	if not again.get("ok",false) or again.get("context")!=context:return _bad("Чат или состав изменился. Повторите отправку.")
	if not validate(snapshot,ledger):return _bad("Журнал чата поврежден.")
	var aid:String=context["author_id"]
	var wall:int=floori(Time.get_unix_time_from_system()*1000.0)
	if wall<=0 or wall<int(ledger["wall_highwater_ms"]) or wall-int(ledger["last_sent_wall"].get(aid,0))<MIN_WALL_GAP_MS:return _bad("Подождите немного перед отправкой.")
	var actor:Dictionary=_humans(snapshot)[aid]
	var seq:int=int(ledger["seq"])+1
	var row:Dictionary={"id":"human_chat:%d"%seq,"seq":seq,"world_nonce":ledger["world_nonce"],"author_id":aid,"author_nick":actor["nick"],"channel":context["args"]["channel"],"recipient_id":context["recipient_id"],"scope_id":context["scope_id"],"audience":context["audience"].duplicate(true),"text":context["args"]["text"],"world_ms":context["world_ms"],"wall_ms":wall}
	row["digest"]=Worker.digest(row)
	if row["digest"].is_empty():return _bad("Не удалось записать сообщение.")
	var next:Dictionary=ledger.duplicate(true)
	next["seq"]=seq;next["messages"].append(row)
	if next["messages"].size()>LIMIT:next["messages"].pop_front()
	next["last_sent_wall"][aid]=wall;next["wall_highwater_ms"]=wall
	if not validate(snapshot,next):return _bad("Не удалось проверить сообщение.")
	var frozen_proof:Dictionary=proof(next)
	if frozen_proof.is_empty():return _bad("Не удалось зафиксировать сообщение.")
	return {"ok":true,"ledger":next,"token":{"proof":frozen_proof,"id":row["id"],"author_id":aid,"digest":row["digest"]}}

static func confirm_receipt(frozen_ledger:Dictionary,token:Dictionary)->Dictionary:
	# Caller supplies the exact verified durable save generation, never a
	# mutable live ledger. A failed atomic commit must restore old ledger.
	if not _keys(token,["proof","id","author_id","digest"]) or not token.get("proof") is Dictionary or token["proof"].is_empty() or proof(frozen_ledger)!=token["proof"]:return {}
	if frozen_ledger["messages"].is_empty():return {}
	var row:Dictionary=frozen_ledger["messages"][-1]
	if row.get("id")!=token["id"] or row.get("author_id")!=token["author_id"] or row.get("digest")!=token["digest"]:return {}
	return {"id":row["id"],"seq":row["seq"],"author_id":row["author_id"],"channel":row["channel"],"world_ms":row["world_ms"],"digest":row["digest"],"durable":true}

static func _valid_stamp(stamp:Variant,channel:String,scope_id:String,world_ms:int)->bool:
	if channel=="guild":
		if not _keys(stamp,["scope_id","joined_min"]) or stamp["scope_id"]!=scope_id or not stamp["joined_min"] is float:return false
		return is_finite(stamp["joined_min"]) and stamp["joined_min"]>=0.0 and roundi(stamp["joined_min"]*60000.0)<=world_ms
	if channel=="party":
		return _keys(stamp,["scope_id","tenure"]) and stamp["scope_id"]==scope_id and stamp["tenure"] is int and stamp["tenure"]>0
	return false

static func _valid_audience(row:Dictionary,snapshot:Dictionary,humans:Dictionary)->bool:
	var channel:String=row["channel"]
	var audience:Dictionary=row["audience"]
	var aid:String=row["author_id"]
	if channel=="world":return audience.is_empty() and row["recipient_id"].is_empty() and row["scope_id"].is_empty()
	if channel=="direct":
		var rid:String=row["recipient_id"]
		return rid!=aid and humans.has(rid) and row["scope_id"].is_empty() and audience.size()==2 and audience.get(aid)=={"kind":"direct"} and audience.get(rid)=={"kind":"direct"}
	if not row["recipient_id"].is_empty() or row["scope_id"].is_empty() or audience.size()<2 or not audience.has(aid):return false
	for id in audience:
		if not humans.has(id) or not _valid_stamp(audience[id],channel,row["scope_id"],row["world_ms"]):return false
		var current:Dictionary=_scope(snapshot,humans[id],channel)
		if channel=="party":
			# Monotonic per-human actual party tenure. Historic records cannot
			# assert a future tenure; old tenure is never visible after rejoin.
			var actual:Variant=humans[id].get("party_tenure",0)
			if not actual is int or audience[id]["tenure"]>actual:return false
			if audience[id]["tenure"]==actual and not current.is_empty() and audience[id]!=current:return false
		elif not current.is_empty() and roundi(current["joined_min"]*60000.0)<row["world_ms"] and audience[id]!=current:
			return false
	return true

static func validate(snapshot:Dictionary,ledger:Variant)->bool:
	# Strict staged-load validation. The surrounding Game loader validates the
	# actual actor/account membership and monotonic party tenure invariants.
	if not _keys(ledger,["version","world_nonce","seq","messages","last_sent_wall","wall_highwater_ms"]) or ledger["version"]!=VERSION or not ledger["world_nonce"] is String or ledger["world_nonce"].is_empty() or ledger["world_nonce"]!=snapshot.get("world_nonce") or not ledger["seq"] is int or ledger["seq"]<0 or ledger["seq"]>MAX_SEQ or not ledger["messages"] is Array or not ledger["last_sent_wall"] is Dictionary or not ledger["wall_highwater_ms"] is int or ledger["wall_highwater_ms"]<0:return false
	var now:int=_now_ms(snapshot)
	var humans:Dictionary=_humans(snapshot)
	var rows:Array=ledger["messages"]
	if now<0 or humans.is_empty() or rows.size()!=mini(ledger["seq"],LIMIT):return false
	if rows.is_empty():return ledger["last_sent_wall"].is_empty() and ledger["wall_highwater_ms"]==0
	var last:Dictionary={}
	var last_world:int=-1
	var last_wall:int=0
	var seq:int=ledger["seq"]-rows.size()
	for row in rows:
		seq+=1
		if not _keys(row,["id","seq","world_nonce","author_id","author_nick","channel","recipient_id","scope_id","audience","text","world_ms","wall_ms","digest"]):return false
		if row["id"]!="human_chat:%d"%seq or not row["seq"] is int or row["seq"]!=seq or row["world_nonce"]!=ledger["world_nonce"] or not row["author_id"] is String or not humans.has(row["author_id"]) or not row["author_nick"] is String or row["author_nick"].is_empty() or row["author_nick"].length()>24 or not row["channel"] is String or not row["channel"] in CHANNELS or not row["recipient_id"] is String or not row["scope_id"] is String or not row["audience"] is Dictionary or not row["text"] is String or clean_text(row["text"])!=row["text"] or row["text"].is_empty():return false
		if not row["world_ms"] is int or row["world_ms"]<0 or row["world_ms"]<last_world or row["world_ms"]>now or not row["wall_ms"] is int or row["wall_ms"]<=0 or row["wall_ms"]<last_wall:return false
		if last.has(row["author_id"]) and row["wall_ms"]-last[row["author_id"]]<MIN_WALL_GAP_MS:return false
		if not _valid_audience(row,snapshot,humans):return false
		var raw:Dictionary=row.duplicate(true);raw.erase("digest")
		var hash:String=Worker.digest(raw)
		if hash.is_empty() or row["digest"]!=hash:return false
		last[row["author_id"]]=row["wall_ms"];last_world=row["world_ms"];last_wall=row["wall_ms"]
	if ledger["wall_highwater_ms"]!=last_wall:return false
	for id in ledger["last_sent_wall"]:
		var stamp:Variant=ledger["last_sent_wall"][id]
		if not humans.has(id) or not stamp is int or stamp<=0 or stamp>last_wall:return false
		if last.has(id):
			if stamp!=last[id]:return false
		elif rows.size()!=LIMIT or stamp>rows[0]["wall_ms"]:return false
	for id in last:
		if ledger["last_sent_wall"].get(id)!=last[id]:return false
	return true

static func project(live_snapshot:Dictionary,confirmed_snapshot:Dictionary,frozen_ledger:Dictionary,viewer_id:String,revision:int)->Dictionary:
	# Only verified frozen records; live exact private scope must still match.
	# The integration must clear this cached view immediately on pending save
	# or authority change, not wait for a periodic tick or another network RPC.
	var current:Dictionary=authority(live_snapshot,viewer_id)
	if current.is_empty() or current!=authority(confirmed_snapshot,viewer_id) or not validate(confirmed_snapshot,frozen_ledger):return {}
	var humans:Dictionary=_humans(live_snapshot)
	var contacts:Array=[]
	var ids:Array=humans.keys();ids.sort()
	for id in ids:
		if id!=viewer_id:contacts.append({"id":id,"nick":humans[id]["nick"],"online":bool(humans[id].get("online",false))})
	var channels:Dictionary={}
	for channel in CHANNELS:
		var allowed:bool=not contacts.is_empty() if channel in ["world","direct"] else current[channel].size()>1
		# Binding a draft to the current exact own audience (and epoch in
		# the Session transport) prevents reusing it for a different tenure.
		var scope_key:String=Worker.digest([current["world_nonce"],viewer_id,channel,current[channel] if channel in ["guild","party"] else current["humans"]])
		if scope_key.is_empty():return {}
		channels[channel]={"can_send":allowed,"scope_key":scope_key,"rows":[]}
	for row in frozen_ledger["messages"]:
		var channel:String=row["channel"]
		if channel=="direct" and not row["audience"].has(viewer_id):continue
		if channel in ["guild","party"]:
			var own:Dictionary=current[channel].get(viewer_id,{})
			if own.is_empty() or row["audience"].get(viewer_id)!=own:continue
		var projected:Dictionary={"id":row["id"],"seq":row["seq"],"author_id":row["author_id"],"author_nick":row["author_nick"],"channel":channel,"text":row["text"],"world_ms":row["world_ms"],"own":row["author_id"]==viewer_id}
		if channel=="direct":projected["recipient_id"]=row["recipient_id"]
		channels[channel]["rows"].append(projected)
	return {"actor_id":viewer_id,"revision":revision,"seq":frozen_ledger["seq"],"contacts":contacts,"channels":channels}
