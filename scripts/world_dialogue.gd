extends RefCounted
## Pure, local fixed-intent dialogue candidate. Never sends external text,
## fabricates chat activity, accepts an invitation, changes relations, spends
## resources or generates rewards. The future Game adapter owns consent,
## Scheduler reserve, authoritative settlement and atomic save/publication.
const Proof=preload("res://scripts/receipt_provenance.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Report=preload("res://scripts/battle_report.gd")
const MAX_ENTRIES:=4096
const MAX_BYTES:=8388608
const REPLY_GAP_MS:=15000 # Existing WorldChat.REPLY_GAP (0.25 game minutes).
const INTENTS=["ask_lot","recognize_loot","review_battle","ask_guild_plan"]
static func _bad(message:String)->Dictionary:return {"ok":false,"error":message}
static func _text(v:Variant)->bool:return v is String and not v.is_empty() and v.length()<=256
static func _number(v:Variant)->bool:return (v is int or v is float) and is_finite(float(v)) and float(v)>=0.0
static func new_state()->Dictionary:return {"version":1,"entries":[]}
static func _actor(game,id:String)->Dictionary:
	var actor:Dictionary=game.get_actor(id)
	return actor if actor.get("id")==id else {}
static func _guild(game,id:String)->Dictionary:
	var all:Variant=game.get("guilds")
	if not all is Array:return {}
	for guild in all:
		if guild is Dictionary and guild.get("id")==id:return guild
	return {}
static func _members(game,guild:Dictionary)->Array:
	var members:Variant=guild.get("members")
	if not members is Array:return []
	var seen:Dictionary={}
	for id in members:
		if not _text(id) or seen.has(id) or _actor(game,id).get("guild_id")!=guild.get("id"):return []
		seen[id]=true
	var result:Array=members.duplicate();result.sort()
	return result
static func _audience(game,speaker:String,target:String,kind:String)->Dictionary:
	var a:Dictionary=_actor(game,speaker);var b:Dictionary=_actor(game,target)
	if a.is_empty() or b.is_empty() or speaker==target:return {}
	if kind=="direct":
		var members:Array=[speaker,target];members.sort()
		return {"kind":"direct","guild_id":"","members":members}
	if kind in ["trade","world"]:return {"kind":kind,"guild_id":"","members":[]}
	if kind!="guild" or not _text(a.get("guild_id")) or a.get("guild_id")!=b.get("guild_id"):return {}
	var g:Dictionary=_guild(game,str(a["guild_id"]))
	var members:Array=_members(game,g)
	if not speaker in members or not target in members:return {}
	var tenures:Dictionary={}
	for id in members:
		var joined:Variant=_actor(game,id).get("guild_joined_at")
		if not _number(joined) or float(joined)>float(game.time_min):return {}
		tenures[id]=float(joined)
	return {"kind":"guild","guild_id":g["id"],"members":members,"tenures":tenures}
static func _valid_audience(a:Variant,speaker:String,target:String)->bool:
	if not a is Dictionary or not a.get("kind") in ["direct","world","trade","guild"] or not a.get("members") is Array or not a.get("guild_id") is String:return false
	if a.get("kind")!="guild" and a.size()!=3:return false
	if a.get("kind")=="guild" and not a.size() in [3,4]:return false
	var seen:Dictionary={}
	for id in a["members"]:
		if not _text(id) or seen.has(id):return false
		seen[id]=true
	match a["kind"]:
		"direct":return a["guild_id"]=="" and a["members"].size()==2 and speaker in a["members"] and target in a["members"]
		"guild":
			if not _text(a["guild_id"]) or not speaker in a["members"] or not target in a["members"]:return false
			# Old candidate typed rows without tenure remain structurally
			# readable but cannot disclose historical private messages.
			if a.size()==3:return true
			if not a.get("tenures") is Dictionary or a["tenures"].size()!=a["members"].size():return false
			for member_id in a["members"]:
				if not _number(a["tenures"].get(member_id)):return false
			return true
		_:return a["guild_id"]=="" and a["members"].is_empty()
static func allowed(game,viewer:String,audience:Dictionary,speaker:String,target:String)->bool:
	if _actor(game,viewer).is_empty() or not _valid_audience(audience,speaker,target):return false
	match audience["kind"]:
		"direct":return viewer in audience["members"]
		"guild":
			if not viewer in audience["members"]:return false
			var guild:Dictionary=_guild(game,audience["guild_id"])
			if not viewer in _members(game,guild) or not audience.get("tenures") is Dictionary:return false
			var recorded:Variant=audience["tenures"].get(viewer)
			var actual:Variant=_actor(game,viewer).get("guild_joined_at")
			return _number(recorded) and _number(actual) and float(recorded)==float(actual)
		_:return true
static func _source(game,intent_id:String,speaker:String,target:String,source_id:String,scope:Dictionary)->Dictionary:
	# Actual peer actors are human, never automated contextual respondents.
	# Both reservation preview and canonical settlement revalidate this.
	if game.has_method("coop_real_human") and game.coop_real_human(target):return {}
	var actor:Dictionary=_actor(game,target);var now:float=float(game.time_min)
	if actor.is_empty() or not _text(source_id) or not bool(actor.get("online",false)):return {}
	match intent_id:
		"ask_lot":
			if not scope["kind"] in ["direct","trade"]:return {}
			var state:Variant=game.get("auction_state")
			if not state is Dictionary or not state.get("listings",[]) is Array:return {}
			for lot in state.get("listings",[]):
				if not lot is Dictionary or lot.get("id")!=source_id or lot.get("status","active")!="active" or lot.get("seller_id")!=target:continue
				var item:Variant=lot.get("item")
				if not item is Dictionary or item.get("owner_id")!="auction_escrow:"+source_id or not _text(item.get("id")) or not _text(item.get("name")) or not _number(lot.get("expires_at")) or float(lot["expires_at"])<=now:return {}
				if not lot.get("start_price") is int or int(lot["start_price"])<=0 or not lot.get("buy_now") is int or int(lot["buy_now"])<0 or not lot.get("highest_bid") is int or int(lot["highest_bid"])<0:return {}
				return {"item_id":item["id"],"name":item["name"],"start_price":lot["start_price"],"buy_now":lot["buy_now"],"highest_bid":lot["highest_bid"],"expires_at":lot["expires_at"]}
		"recognize_loot":
			if not scope["kind"] in ["world","direct"]:return {}
			var drops:Variant=game.get("rare_drops")
			if not drops is Array:return {}
			for row in drops:
				if not row is Dictionary or row.get("actor_id")!=target or not _number(row.get("time")) or float(row["time"])>now:continue
				if not row.get("items") is Array:continue
				for item in row["items"]:
					if not item is Dictionary or item.get("id")!=source_id:continue
					if not item.get("rarity") in [4,5] or not _text(item.get("name")) or item.get("origin_owner")!=target:return {}
					# It was a real recorded acquisition, not current ownership.
					return {"name":item["name"],"rarity":item["rarity"],"time":row["time"]}
		"review_battle":
			if scope["kind"]!="direct" or not game.has_method("battle_report_archive"):return {}
			var found:Dictionary=Report.report_for_receipt(game.battle_report_archive(),source_id)
			if not found["ok"]:return {}
			var report:Dictionary=found["report"];var player_active:bool=false;var participant:Dictionary={}
			if report["aggregate"]["forfeit"] or int(report["end_ms"])>Scheduler.now_ms(game):return {}
			for row in report["aggregate"]["actors"]:
				if row["id"]==speaker and row["role"]=="active":player_active=true
				if row["id"]==target and row["role"]=="active":participant=row
			if not player_active or participant.is_empty():return {}
			var metrics:Dictionary={}
			for field in ["damage","healing","shield_absorbed","damage_taken"]:
				if participant["metrics"].has(field):metrics[field]=participant["metrics"][field]
			if metrics.is_empty():return {}
			return {"end_ms":report["end_ms"],"won":participant["won"],"metrics":metrics,"source_digest":report["source_digest"]}
		"ask_guild_plan":
			if scope["kind"]!="guild":return {}
			var guild:Dictionary=_guild(game,scope["guild_id"])
			var plan:Variant=guild.get("activity_plan")
			if not plan is Dictionary or plan.get("id")!=source_id or not plan.get("kind") in ["raid","war","mass_war"] or not _number(plan.get("at")) or not _number(plan.get("expires")) or float(plan["expires"])<=now:return {}
			if not plan.get("min_members") is int or int(plan["min_members"])<1 or not plan.get("max_members") is int or int(plan["max_members"])<int(plan["min_members"]):return {}
			return {"kind":plan["kind"],"at":plan["at"],"expires":plan["expires"],"min_members":plan["min_members"],"max_members":plan["max_members"]}
	return {}
static func _render(id:String,source:Dictionary)->Dictionary:
	# Output is a fixed factual response, never a generic chat generator,
	# invitation, commitment or claim to know another actor's private plans.
	match id:
		"ask_lot":
			if source.size()!=6 or not _text(source.get("name")) or not _text(source.get("item_id")) or not source.get("start_price") is int or not source.get("buy_now") is int or not source.get("highest_bid") is int or not _number(source.get("expires_at")):return {}
			return {"question":"Какие условия лота «%s»?"%source["name"],"reply":"Старт %d золота; ставка %d. %s."%[source["start_price"],source["highest_bid"],"Выкуп %d"%source["buy_now"] if source["buy_now"]>0 else "Выкуп не указан"]}
		"recognize_loot":
			if source.size()!=3 or not _text(source.get("name")) or not source.get("rarity") in [4,5] or not _number(source.get("time")):return {}
			return {"question":"Поздравляю с находкой «%s»!"%source["name"],"reply":"Спасибо. В хронике действительно есть получение «%s»."%source["name"]}
		"review_battle":
			if source.size()!=4 or not source.get("end_ms") is int or not source.get("won") is bool or not Proof.sha(source.get("source_digest")) or not source.get("metrics") is Dictionary:return {}
			var lines:Array=[]
			for field in ["damage","healing","shield_absorbed","damage_taken"]:
				if not source["metrics"].has(field):continue
				if not source["metrics"][field] is int or int(source["metrics"][field])<0:return {}
				var label:String={"damage":"урон","healing":"лечение","shield_absorbed":"поглощено щитом","damage_taken":"получено урона"}[field]
				lines.append("%s %d"%[label,source["metrics"][field]])
			if lines.is_empty() or lines.size()!=source["metrics"].size():return {}
			return {"question":"Обсудим наш подтверждённый бой?","reply":"%s. Мои показатели: %s."%["Победа" if source["won"] else "Поражение",", ".join(lines)]}
		"ask_guild_plan":
			if source.size()!=5 or not source.get("kind") in ["raid","war","mass_war"] or not _number(source.get("at")) or not _number(source.get("expires")) or not source.get("min_members") is int or not source.get("max_members") is int:return {}
			return {"question":"Есть ли уже окно гильдии?","reply":"Окно в плане: %s, игровая минута %.2f, состав %d–%d. Это план, не подтверждение участия."%[{"raid":"рейд","war":"война","mass_war":"осада"}[source["kind"]],source["at"],source["min_members"],source["max_members"]]}
	return {}
static func _intent_valid(v:Variant)->bool:
	if not v is Dictionary or v.size()!=7 or not v.get("id") in INTENTS or v.get("speaker")!="player" or not _text(v.get("target")) or v["target"]=="player" or not _text(v.get("source_id")) or not v.get("source") is Dictionary or not Proof.sha(v.get("revision")) or v["revision"]!=Worker.digest(v["source"]):return false
	if not _valid_audience(v.get("audience"),v["speaker"],v["target"]):return false
	var scope:String=v["audience"]["kind"]
	if v["id"]=="ask_lot" and not scope in ["direct","trade"] or v["id"]=="recognize_loot" and not scope in ["direct","world"] or v["id"]=="review_battle" and scope!="direct" or v["id"]=="ask_guild_plan" and scope!="guild":return false
	return not _render(v["id"],v["source"]).is_empty()
static func _dedupe(intent:Dictionary)->String:
	return Worker.digest([intent["speaker"],intent["target"],intent["id"],intent["source_id"]])
static func _validate(state:Dictionary)->bool:
	if state.size()!=2 or state.get("version")!=1 or not state.get("entries") is Array or state["entries"].size()>MAX_ENTRIES or not Worker.plain(state) or var_to_bytes(state).size()>MAX_BYTES:return false
	var seen:Dictionary={};var replies:Dictionary={};var prior:String="";var last:int=-1;var last_reply:int=-REPLY_GAP_MS
	for entry in state["entries"]:
		if not entry is Dictionary or entry.size()!=6 or not _intent_valid(entry.get("intent")) or not Proof.valid(entry.get("proof")) or entry["proof"]["kind"]!="chat_reply" or entry["proof"]["real_ids"]!=[entry["intent"]["speaker"]] or not entry.get("outcome") is String or not entry.get("message") is Dictionary or entry.get("previous")!=prior or not Proof.sha(entry.get("seal")) or entry["seal"]!=Proof.seal(entry,"seal"):return false
		var proof:Dictionary=entry["proof"]
		if proof["context_digest"]!=Worker.digest(_context(entry["intent"])) or seen.has(proof["receipt"]) or proof["ended_ms"]<last:return false
		var key:String=_dedupe(entry["intent"])
		if entry["outcome"]=="accepted":
			if replies.has(key) or int(proof["ended_ms"])-last_reply<REPLY_GAP_MS or entry["message"]!=_render(entry["intent"]["id"],entry["intent"]["source"]):return false
			replies[key]=true;last_reply=proof["ended_ms"]
		elif entry["outcome"]!="refused" or not entry["message"].is_empty():return false
		seen[proof["receipt"]]=true;prior=entry["seal"];last=proof["ended_ms"]
	return true
static func _availability(state:Dictionary,intent:Dictionary,now:int)->Dictionary:
	var key:String=_dedupe(intent)
	var remaining:int=0
	for i in range(state["entries"].size()-1,-1,-1):
		var entry:Dictionary=state["entries"][i]
		if entry["outcome"]!="accepted":continue
		remaining=maxi(remaining,int(entry["proof"]["ended_ms"])+REPLY_GAP_MS-now)
		if _dedupe(entry["intent"])==key:return {"ok":false,"error":"Эта реплика об этом событии уже учтена.","cooldown_remaining_ms":remaining}
	return {"ok":remaining==0,"error":"" if remaining==0 else "Требуется пауза между репликами.","cooldown_remaining_ms":remaining}
static func _available(state:Dictionary,intent:Dictionary,now:int)->bool:
	return bool(_availability(state,intent,now)["ok"])
static func _context(intent:Dictionary)->Dictionary:
	return {"adapter":"world_dialogue_v1","kind":"chat_reply","actor_id":"player","intent":intent}
static func prepare(game,state:Dictionary,target:String,id:String,source_id:String,audience_kind:String)->Dictionary:
	# Explicit player intent only; the UI may inspect options without RNG,
	# social/financial mutation, or automatic assent to anything.
	if not _validate(state) or state["entries"].size()>=MAX_ENTRIES or not id in INTENTS or bool(game.get("offline_catchup_active")) or not _text(target):return _bad("Реплика недоступна.")
	var audience:Dictionary=_audience(game,"player",target,audience_kind)
	if audience.is_empty():return _bad("Недопустимая аудитория.")
	var source:Dictionary=_source(game,id,"player",target,source_id,audience)
	if source.is_empty():return _bad("Нет актуального основания для реплики.")
	var intent:Dictionary={"id":id,"speaker":"player","target":target,"source_id":source_id,"audience":audience,"source":source,"revision":Worker.digest(source)}
	if not _intent_valid(intent):return _bad("Некорректная контекстная реплика.")
	var availability:Dictionary=_availability(state,intent,Scheduler.now_ms(game))
	if not availability["ok"]:return availability
	return {"ok":true,"intent":intent,"context":_context(intent),"label":_render(id,source)["question"]}
static func capture_settlement(game,state:Dictionary,packet:Dictionary)->Dictionary:
	# Call within actual Scheduler settling callback. A stale but correctly
	# reserved option settles once as a domain refusal, not a blocking error.
	var captured:Dictionary=Proof.capture(game,packet)
	if not captured["ok"]:return captured
	if packet.get("kind")!="chat_reply" or not _validate(state) or not packet.get("context") is Dictionary:return _bad("Нет корректного резерва.")
	var intent:Variant=packet["context"].get("intent")
	if not _intent_valid(intent) or packet["context"]!=_context(intent) or captured["proof"]["real_ids"]!=["player"]:return _bad("Резерв реплики не совпадает.")
	var scope:Dictionary=_audience(game,"player",intent["target"],intent["audience"]["kind"])
	var valid:bool=scope==intent["audience"] and not bool(game.get("offline_catchup_active")) and _available(state,intent,Scheduler.now_ms(game))
	if valid:valid=_source(game,intent["id"],"player",intent["target"],intent["source_id"],scope)==intent["source"]
	var message:Dictionary=_render(intent["id"],intent["source"]) if valid else {}
	return {"ok":true,"action_ok":valid,"error":"" if valid else "Контекст или доступность изменились.","capture":{"intent":intent.duplicate(true),"proof":captured["proof"],"outcome":"accepted" if valid else "refused","message":message}}
static func _possible_audience(intent:Dictionary,actors:Dictionary,booked_ms:int)->bool:
	# No self-sealed audience may invent a known participant or a future
	# membership. When a current tenure strictly covers the booking, it must
	# agree. Departed historical members cannot be independently reconstructed.
	var a:Dictionary=intent["audience"]
	for id in a["members"]+[intent["speaker"],intent["target"]]:
		if not actors.has(id) or not actors[id] is Dictionary or actors[id].get("id")!=id:return false
	if a["kind"]!="guild" or not a.has("tenures"):return true
	if booked_ms<0:return false
	for id in a["members"]:
		var captured_ms:int=Scheduler.to_ms(float(a["tenures"][id]));var current:Dictionary=actors[id]
		if captured_ms>booked_ms:return false
		var joined:Variant=current.get("guild_joined_at")
		if not str(current.get("guild_id","" )).is_empty() and _number(joined) and Scheduler.to_ms(float(joined))<booked_ms:
			if current.get("guild_id")!=a["guild_id"] or float(joined)!=float(a["tenures"][id]):return false
	return true

static func validate_pending_context(ctx:Variant,actor_ids:Dictionary,booked_ms:int=-1)->bool:
	if not ctx is Dictionary or not _intent_valid(ctx.get("intent")) or ctx!=_context(ctx["intent"]):return false
	return _possible_audience(ctx["intent"],actor_ids,booked_ms)
static func preview_commit(state:Dictionary,capture:Dictionary)->Dictionary:
	# Structural candidate validation BEFORE removing a real settling job.
	# This returns no visible messages and is not an authoritative commit.
	if not _validate(state) or not capture.get("proof") is Dictionary or capture.has("previous") or capture.has("seal"):return _bad("Некорректная запись реплики.")
	var entry:Dictionary=capture.duplicate(true)
	entry["previous"]=str(state["entries"].back()["seal"]) if not state["entries"].is_empty() else ""
	entry["seal"]=Proof.seal(entry,"seal")
	var next:Dictionary=state.duplicate(true);next["entries"].append(entry)
	return {"ok":true,"state":next,"action_ok":entry.get("outcome")=="accepted"} if _validate(next) else _bad("Реплика уже учтена или повреждена.")
static func append_completed(game,state:Dictionary,capture:Dictionary)->Dictionary:
	if not capture.get("proof") is Dictionary or not Proof.latest_committed(game,capture["proof"]):return _bad("Нет завершённой квитанции реплики.")
	return preview_commit(state,capture)
static func visible(game,state:Dictionary,viewer:String)->Array:
	# Only accepted entries; exact captured audience AND current membership
	# at read. No private source, receipt payload or refusal exposed to UI.
	var out:Array=[]
	if not _validate(state):return out
	for entry in state["entries"]:
		var i:Dictionary=entry["intent"]
		if entry["outcome"]=="accepted" and allowed(game,viewer,i["audience"],i["speaker"],i["target"]):
			out.append({"receipt":entry["proof"]["receipt"],"ended_ms":entry["proof"]["ended_ms"],"speaker":i["speaker"],"target":i["target"],"audience":i["audience"]["kind"],"message":entry["message"].duplicate(true)})
	return out
static func validate_loaded(state:Dictionary,activity:Dictionary,actors:Dictionary)->bool:
	if not _validate(state):return false
	for entry in state["entries"]:
		if not Proof.valid_retained(activity,entry["proof"]):return false
		if not _possible_audience(entry["intent"],actors,int(entry["proof"]["ended_ms"])-1000):return false
	return true
