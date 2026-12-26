extends RefCounted
## Pure raid replay presentation. A health band is descriptive; the real
## "Вторая фаза" mechanic exists only when Combat emitted its exact event.
## Never predicts unrevealed skills, targets, damage, loot or an outcome.
static func _bad(message:String)->Dictionary:
	return {"ok":false,"error":message}

static func _band(hp:int,max_hp:int)->int:
	if hp<=0:return 0
	if hp*100>max_hp*66:return 3
	if hp*100>max_hp*33:return 2
	return 1

static func _unit_index(units:Array)->Dictionary:
	var by_index:Dictionary={}
	for u in units:
		if not u is Dictionary or not u.get("index") is int or not u.get("id") is String or by_index.has(u["index"]):return {}
		by_index[u["index"]]=u
	return by_index

static func _boss(by_index:Dictionary,expected_id:String)->Dictionary:
	var chosen:Dictionary={}
	for u in by_index.values():
		if u.get("side")!=1:continue
		if not chosen.is_empty() or u.get("id")!=expected_id or not bool(u.get("boss",false)):return {}
		chosen=u
	return chosen

static func project(raid_id:int,combat:Dictionary,visible_events:int=-1)->Dictionary:
	# replay caller may supply the number of already played events, excluding
	# future canonical events; manual caller supplies its current snapshot.
	if raid_id<0 or raid_id>6 or not bool(combat.get("ok",false)) or not combat.get("initial_units") is Array or not combat.get("events") is Array:return _bad("Нет исходных данных рейда.")
	var index:=_unit_index(combat["initial_units"])
	var expected_id:String="raid_%d"%raid_id
	var boss:=_boss(index,expected_id)
	if boss.is_empty() or not boss.get("max_hp") is int or int(boss["max_hp"])<=0 or not boss.get("hp") is int:return _bad("Нет исходного босса рейда.")
	var max_hp:int=boss["max_hp"]
	var hp:int=boss["hp"]
	if hp<0 or hp>max_hp:return _bad("Некорректное здоровье босса.")
	var current_band:=_band(hp,max_hp)
	var stage_events:Array=[]
	var cues:Array=[]
	var trace:Array=combat["events"]
	var shown:int=trace.size() if visible_events<0 else clampi(visible_events,0,trace.size())
	var second_phase:=false
	for i in shown:
		var e:Variant=trace[i]
		if not e is Dictionary or not e.get("actor") is int or not e.get("target") is int or not index.has(e["actor"]) or not index.has(e["target"]) or not e.get("round") is int or not (e.get("time") is float or e.get("time") is int) or not e.get("b_hp") is int:return _bad("Некорректное событие рейда.")
		var actual_hp:int=e["b_hp"]
		if actual_hp<0 or actual_hp>max_hp:return _bad("Некорректный снимок здоровья.")
		var actor:Dictionary=index[e["actor"]];var target:Dictionary=index[e["target"]]
		var band:=_band(actual_hp,max_hp)
		if band!=current_band:
			stage_events.append({"event_index":i,"round":e["round"],"time":e["time"],"boss_hp":actual_hp,"from_band":current_band,"to_band":band,"source_id":actor["id"],"target_id":target["id"],"kind":"hp_band"})
		current_band=band;hp=actual_hp
		if actor["id"]==expected_id and target["id"]==expected_id and e.get("kind")=="shield" and e.get("skill")=="Вторая фаза":
			second_phase=true
			stage_events.append({"event_index":i,"round":e["round"],"time":e["time"],"boss_hp":actual_hp,"source_id":actor["id"],"target_id":target["id"],"kind":"engine_phase","skill":e["skill"]})
		# A replay cue may pre-render this exact recorded move immediately
		# before its impact. It is not a prediction in a live/manual fight.
		if actor["id"]==expected_id and str(e.get("kind","")) in ["attack","miss"] and actor["id"]!=target["id"]:
			cues.append({"event_index":i,"round":e["round"],"time":e["time"],"source_id":actor["id"],"target_id":target["id"],"skill":str(e.get("skill","")),"kind":str(e["kind"])})
	var full:bool=shown==trace.size() and (visible_events<0 or not trace.is_empty())
	var finished:bool=full and combat.get("winner") in [0,1] and combat.get("boss_hp") is int and combat.get("boss_max_hp")==max_hp
	# NPC non-detailed results contain no event trace; preserve final HP and
	# never create fake phase transition / telegraph history.
	if finished:
		var final_hp:int=combat["boss_hp"]
		if final_hp<0 or final_hp>max_hp:return _bad("Некорректный итоговый HP.")
		hp=final_hp;current_band=_band(hp,max_hp)
	return {"ok":true,"raid_id":raid_id,"boss_id":expected_id,"boss_name":str(boss.get("nick","")),"hp":hp,"max_hp":max_hp,"visual_band":current_band,"actual_second_phase":second_phase,"phase_evidence_available":shown>0,"stages":stage_events,"replay_cues":cues,"finished":finished,"winner":int(combat["winner"]) if finished else -1}

static func replay_cue(raid_id:int,combat:Dictionary,event_index:int)->Dictionary:
	# Presentation-only: caller uses the already computed next recorded event
	# while animating a replay, never while choosing an unresolved manual turn.
	if event_index<0 or not combat.get("winner") in [0,1] or not combat.get("events") is Array or event_index>=combat["events"].size():return {}
	var p:=project(raid_id,combat,event_index+1)
	if not p.get("ok",false):return {}
	for cue in p["replay_cues"]:
		if cue["event_index"]==event_index:return cue.duplicate(true)
	return {}
