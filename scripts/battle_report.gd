extends RefCounted
## Pure optional battle reporting. This module NEVER runs combat, reserves,
## settles, grants rewards, writes saves, or adds fields to Game/actor state.
## Future trusted main-thread caller stages during the real settlement and
## only archives the projection after Scheduler records the actual receipt.
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const VERSION=1
const MAX_REPORTS=24
const MAX_REPLAYS=4
const MAX_ARCHIVE_BYTES=3*1024*1024
const MAX_REPORT_BYTES=1024*1024
const MAX_TIMELINE_BYTES=768*1024
const MAX_TIMELINE_EVENTS=10000
const MAX_ROUNDS=2160 # actual current 72 * 30; not a new combat rule.
const METRICS=["damage","damage_taken","shield_absorbed","shield_damage","shield_granted","armor_prevented","overkill","healing","lifesteal_healed","heals","attacks","hits","misses","dodges","crits","crit_damage","cc_applied","cc_turns","cc_received","bleeds","burns","withers","turns","turns_skipped","actions","kills","deaths","rage_gained","rage_spent","cleave_hits","cleave_damage","marks_applied","marks_consumed","volley_hits","volley_damage"]
# Class-specific fields are NOT synthesized for other classes. Team metrics
# are reported only if each participant's actual aggregate supplies them.
const EVENT_METRICS=["damage","damage_taken","shield_absorbed","shield_damage","healing","lifesteal_healed","heals","attacks","hits","misses","dodges","crits","crit_damage","turns_skipped"]
const IDENTITY=["id","nick","class_id","level","gear_score","power","group_size","boss","is_enemy"]
const STATE_FIELDS=["hp","max_hp","shield","alive","alive_count","formation_row","formation_col","effects","rage","rage_max","exposed","aim_active","aim_target_id","aim_target_name","aim_actions_left"]
const EVENT_KINDS=["attack","dot","reflect","heal","shield","status","miss","stun","forfeit"]
const ROLES=["active","passive","encounter"]
static func _bad(message:String)->Dictionary:return {"ok":false,"error":message}
static func _ok(data:Dictionary={})->Dictionary:
	data["ok"]=true;return data
static func _count(v:Variant)->bool:return v is int and int(v)>=0
static func _num(v:Variant)->bool:return (v is int or v is float) and is_finite(float(v)) and float(v)>=0.0
static func _str(v:Variant,max_len:int=256)->bool:return v is String and str(v).length()<=max_len
static func _sha(v:Variant)->bool:
	if not _str(v,64) or str(v).length()!=64:return false
	for c in str(v):
		if not c in "0123456789abcdef":return false
	return true
static func _receipt_id(v:Variant)->int:
	if not _str(v,48):return -1
	var id:String=str(v)
	if not id.begins_with("activity_job:"):return -1
	var seq_text:String=id.trim_prefix("activity_job:")
	if not seq_text.is_valid_int():return -1
	var seq:int=int(seq_text)
	return seq if seq>0 and id=="activity_job:%d"%seq else -1
static func _ids(v:Variant)->bool:
	if not v is Array or v.size()>60:return false
	var seen:Dictionary={}
	for id in v:
		if not _str(id) or str(id).is_empty() or seen.has(id):return false
		seen[id]=true
	return true
static func _short_strings(v:Variant)->bool:
	if not v is Array or v.size()>32:return false
	for e in v:
		if not _str(e,512):return false
	return true

static func _state(row:Dictionary)->Dictionary:
	# Projection of fields ACTUALLY present. Current combat always emits
	# HP/max/shield/alive; optional old/class-specific metadata stays absent.
	for k in ["hp","max_hp","shield","alive_count","formation_row","formation_col"]:
		if row.has(k) and not _count(row[k]):return {}
	if not _count(row.get("hp")) or not _count(row.get("max_hp")) or int(row["hp"])>int(row["max_hp"]) or not _count(row.get("shield")):return {}
	if row.has("alive") and (not row["alive"] is bool or bool(row["alive"])!=(int(row["hp"])>0)):return {}
	if row.has("effects") and not _short_strings(row["effects"]):return {}
	for k in ["rage","rage_max","aim_actions_left"]:
		if row.has(k) and not _count(row[k]):return {}
	for k in ["exposed","aim_active"]:
		if row.has(k) and not row[k] is bool:return {}
	for k in ["aim_target_id","aim_target_name"]:
		if row.has(k) and not _str(row[k]):return {}
	var out:Dictionary={}
	for k in STATE_FIELDS:
		if row.has(k):out[k]=row[k].duplicate(true) if row[k] is Array else row[k]
	return out

static func _ident(row:Dictionary,index:int)->Dictionary:
	if row.get("index")!=index or not row.get("side") is int or not int(row["side"]) in [0,1] or not _str(row.get("id")) or str(row["id"]).is_empty():return {}
	var out:Dictionary={"index":index,"side":row["side"]}
	for k in IDENTITY:
		if not row.has(k):continue
		if k in ["id","nick","class_id"] and not _str(row[k]):return {}
		if k in ["boss","is_enemy"] and not row[k] is bool:return {}
		if k in ["level","gear_score","power","group_size"] and not _count(row[k]):return {}
		out[k]=row[k]
	return out
static func _same_identity(row:Dictionary,expected:Dictionary)->bool:
	if row.get("index")!=expected["index"] or row.get("side")!=expected["side"]:return false
	# Mass snapshots omit identity; if a row carries it, it must agree.
	return not row.has("id") or row["id"]==expected["id"]
static func _sum_complete(rows:Array)->Dictionary:
	var out:Dictionary={}
	for key in METRICS:
		var total:int=0;var valid:bool=not rows.is_empty()
		for row in rows:
			var metrics:Dictionary=row["metrics"]
			if not metrics.has(key):valid=false;break
			total+=int(metrics[key])
		if valid:out[key]=total
	return out
static func _all_have(rows:Array,metric:String)->bool:
	for a in rows:
		if not a["metrics"].has(metric):return false
	return not rows.is_empty()
static func _sum_metric(rows:Array,metric:String)->int:
	var total:int=0
	for a in rows:total+=int(a["metrics"][metric])
	return total

# Independent aggregate projection used only by the authenticated capture.
# Tests can directly exercise missing source fields without labeling that
# artificial structural test as a canonical completed report.
static func _aggregate(result:Dictionary,real_ids:Array,passive_ids:Array)->Dictionary:
	if not result.get("ok") is bool or not result["ok"] or not result.get("winner") is int or int(result["winner"]) not in [0,1] or not result.get("forfeit") is bool:return _bad("Нет завершённого боевого результата.")
	if not _count(result.get("rounds")) or int(result["rounds"])>MAX_ROUNDS or not _num(result.get("canonical_duration",result.get("duration"))) or Scheduler.duration_ms(result)<=0:return _bad("Неверное боевое время.")
	if not result.get("initial_units") is Array or not result.get("units") is Array or not result.get("contributions") is Dictionary:return _bad("Нет фактических участников боя.")
	var initial:Array=result["initial_units"];var final:Array=result["units"];var contrib:Dictionary=result["contributions"]
	if initial.size()<2 or initial.size()>60 or final.size()!=initial.size() or contrib.size()!=initial.size() or not _ids(real_ids) or not _ids(passive_ids):return _bad("Некорректный состав боя.")
	for id in passive_ids:
		if not id in real_ids:return _bad("Некорректный пассивный участник.")
	var actors:Array=[];var seen:Dictionary={};var lanes:Array=[[],[]]
	for i in initial.size():
		if not initial[i] is Dictionary or not final[i] is Dictionary:return _bad("Повреждён снимок бойца.")
		var ident:Dictionary=_ident(initial[i],i)
		if ident.is_empty() or seen.has(ident["id"]) or not _same_identity(final[i],ident):return _bad("Не совпадают участники снимков.")
		seen[ident["id"]]=true
		var start:Dictionary=_state(initial[i]);var end:Dictionary=_state(final[i])
		if start.is_empty() or end.is_empty() or start["max_hp"]!=end["max_hp"]:return _bad("Не совпадают состояния бойца.")
		var source:Variant=contrib.get(ident["id"])
		if not source is Dictionary or source.get("id")!=ident["id"] or source.get("index")!=i or source.get("side")!=ident["side"]:return _bad("Нет фактической статистики бойца.")
		if source.has("final_hp") and source["final_hp"]!=end["hp"] or source.has("max_hp") and source["max_hp"]!=end["max_hp"]:return _bad("Не совпадает итоговое здоровье.")
		if source.has("wins") and source["wins"]!=(1 if ident["side"]==result["winner"] else 0):return _bad("Не совпадает итог боя.")
		var metrics:Dictionary={}
		for key in METRICS:
			if not source.has(key):continue
			if not _count(source[key]):return _bad("Некорректный боевой счётчик.")
			metrics[key]=source[key]
		if metrics.has("damage_taken") and metrics.has("healing") and int(start["hp"])-int(metrics["damage_taken"])+int(metrics["healing"])!=int(end["hp"]):return _bad("Нарушена фактическая сумма здоровья.")
		if metrics.has("attacks") and metrics.has("hits") and metrics.has("misses") and int(metrics["attacks"])!=int(metrics["hits"])+int(metrics["misses"]):return _bad("Нарушена сумма попыток атак.")
		var role:String="passive" if ident["id"] in passive_ids else ("active" if ident["id"] in real_ids else "encounter")
		var actor:Dictionary=ident.duplicate()
		actor.merge({"role":role,"won":ident["side"]==result["winner"],"initial":start,"final":end,"metrics":metrics})
		actors.append(actor);lanes[int(ident["side"])].append(actor)
	for id in real_ids:
		if not seen.has(id):return _bad("Реальный участник отсутствует в результате.")
	if lanes[0].is_empty() or lanes[1].is_empty() or lanes[0].size()>30 or lanes[1].size()>30:return _bad("Неверные стороны боя.")
	if result.get("left_size")!=lanes[0].size() or result.get("right_size")!=lanes[1].size():return _bad("Неверная численность отрядов.")
	for pair in [["damage","damage_taken"],["shield_damage","shield_absorbed"],["misses","dodges"]]:
		if _all_have(actors,pair[0]) and _all_have(actors,pair[1]) and _sum_metric(actors,pair[0])!=_sum_metric(actors,pair[1]):return _bad("Боевые счётчики не согласованы.")
	if _all_have(actors,"turns") and _sum_metric(actors,"turns")!=int(result["rounds"]):return _bad("Не совпадает число фактических ходов.")
	var teams:Array=[]
	for i in 2:
		var team:Dictionary={"side":i,"won":int(result["winner"])==i,"units":lanes[i].size(),"metrics":_sum_complete(lanes[i])}
		for phase in ["initial","final"]:
			var sum:Dictionary={"hp":0,"max_hp":0,"shield":0}
			for row in lanes[i]:
				for key in sum:sum[key]+=int(row[phase][key])
			team[phase]=sum
		teams.append(team)
	return _ok({"actors":actors,"teams":teams,"winner":result["winner"],"forfeit":result["forfeit"],"reason":str(result.get("reason","")),"rounds":result["rounds"],"initiative_duration":float(result.get("canonical_duration",result.get("duration"))),"duration_unit":"initiative"})

static func _event_counter(rows:Array,index:int,key:String,amount:int)->void:
	var counters:Dictionary=rows[index];counters[key]=int(counters.get(key,0))+amount

# Detailed replay uses ONLY recorded events, never reconstructs an attack
# roll or a hidden per-turn actor. Observed full rows vs partial mass rows
# are preserved, with changes encoded against last observation (not current
# truth where the event was only partial). Initial/final snapshots exact.
static func _timeline(result:Dictionary,aggregate:Dictionary,retain:bool,detailed:bool)->Dictionary:
	var input:Variant=result.get("events")
	if not input is Array:return _ok({"status":"unavailable","event_count":-1})
	var n:int=input.size()
	if not retain:return _ok({"status":"not_retained","event_count":n})
	if not detailed:
		if n!=0:return _bad("Неверный режим детализации.")
		return _ok({"status":"silent","event_count":0})
	if n>MAX_TIMELINE_EVENTS:return _ok({"status":"storage_limit","event_count":n})
	var actors:Array=aggregate["actors"];var states:Array=[];var counters:Array=[];var frames:Array=[]
	for a in actors:states.append(a["initial"].duplicate(true));counters.append({})
	var previous_round:int=0;var previous_time:float=0.0;var encoded:int=32
	for e in input:
		if not e is Dictionary or not e.get("round") is int or int(e["round"])<previous_round or int(e["round"])>int(aggregate["rounds"]) or not _num(e.get("time")) or float(e["time"])<previous_time or float(e["time"])>float(aggregate["initiative_duration"]):return _bad("Неверный порядок событий боя.")
		if not e.get("actor") is int or not e.get("target") is int or not int(e["actor"]) in range(actors.size()) or not int(e["target"]) in range(actors.size()):return _bad("Неизвестный участник события.")
		var ai:int=e["actor"];var ti:int=e["target"]
		if e.get("actor_side")!=actors[ai]["side"] or e.get("target_side")!=actors[ti]["side"] or not e.get("kind") in EVENT_KINDS or not _str(e.get("skill")) or not _str(e.get("text"),1024) or not _count(e.get("amount")) or not _count(e.get("damage")) or not _count(e.get("absorbed")) or not e.get("crit") is bool:return _bad("Некорректное событие боя.")
		var kind:String=e["kind"];var amount:int=e["amount"];var absorbed:int=e["absorbed"]
		if e["damage"]!=(amount if kind in ["attack","dot","reflect"] else 0):return _bad("Не совпадает урон события.")
		if kind not in ["attack","dot","reflect"] and absorbed!=0:return _bad("Неверное поглощение события.")
		if kind in ["attack","dot","reflect"]:
			_event_counter(counters,ai,"damage",amount);_event_counter(counters,ti,"damage_taken",amount)
			_event_counter(counters,ai,"shield_damage",absorbed);_event_counter(counters,ti,"shield_absorbed",absorbed)
		match kind:
			"attack":
				_event_counter(counters,ai,"attacks",1);_event_counter(counters,ai,"hits",1)
				if e["crit"]:_event_counter(counters,ai,"crits",1);_event_counter(counters,ai,"crit_damage",amount)
			"miss":
				_event_counter(counters,ai,"attacks",1);_event_counter(counters,ai,"misses",1);_event_counter(counters,ti,"dodges",1)
			"heal":
				_event_counter(counters,ai,"healing",amount);_event_counter(counters,ai,"heals",1)
				if e["skill"]=="Вампиризм":_event_counter(counters,ai,"lifesteal_healed",amount)
			"stun":_event_counter(counters,ai,"turns_skipped",1)
		if not e.get("units") is Array or not e.get("full_snapshot") is bool or not e.get("compact") is bool:return _bad("Нет записанного снимка события.")
		var full:bool=e["full_snapshot"];var actual:Array=e["units"]
		if actual.is_empty() or actual.size()>actors.size() or (full and actual.size()!=actors.size()):return _bad("Неполный полный снимок.")
		var observed:Array=[];var changes:Array=[]
		for row in actual:
			if not row is Dictionary or not row.get("index") is int or not int(row["index"]) in range(actors.size()) or row["index"] in observed:return _bad("Неверный индекс снимка.")
			var index:int=row["index"]
			if not _same_identity(row,actors[index]):return _bad("Не совпадает идентичность снимка.")
			var state:Dictionary=_state(row)
			if state.is_empty() or state["max_hp"]!=actors[index]["initial"]["max_hp"]:return _bad("Неверное состояние снимка.")
			observed.append(index)
			if state!=states[index]:changes.append([index,state]);states[index]=state
		if not ai in observed or not ti in observed:return _bad("Не записан источник или цель события.")
		var frame:Dictionary={"round":e["round"],"time":e["time"],"actor":ai,"target":ti,"kind":kind,"skill":e["skill"],"amount":amount,"damage":e["damage"],"absorbed":absorbed,"crit":e["crit"],"text":e["text"],"full":full,"observed":[] if full else observed,"changes":changes}
		for k in ["a_hp","b_hp","a_shield","b_shield","a_alive","b_alive"]:
			if not _count(e.get(k)):return _bad("Нет записанного состояния отрядов.")
			frame[k]=e[k]
		for k in ["a_effects","b_effects"]:
			if not _short_strings(e.get(k)):return _bad("Нет записанных эффектов отрядов.")
			frame[k]=e[k].duplicate()
		if full:
			var hp:Array=[0,0];var shield:Array=[0,0]
			for i in states.size():hp[int(actors[i]["side"])]+=int(states[i]["hp"]);shield[int(actors[i]["side"])]+=int(states[i]["shield"])
			if hp!=[frame["a_hp"],frame["b_hp"]] or shield!=[frame["a_shield"],frame["b_shield"]]:return _bad("Снимок события не совпадает с отрядом.")
		frames.append(frame);encoded+=var_to_bytes(frame).size()+8
		if encoded>MAX_TIMELINE_BYTES:return _ok({"status":"storage_limit","event_count":n})
		previous_round=int(e["round"]);previous_time=float(e["time"])
	for i in actors.size():
		for key in EVENT_METRICS:
			if actors[i]["metrics"].has(key) and int(actors[i]["metrics"][key])!=int(counters[i].get(key,0)):return _bad("Записанные события не совпадают со счётчиком "+key+".")
	if var_to_bytes(frames).size()>MAX_TIMELINE_BYTES:return _ok({"status":"storage_limit","event_count":n})
	return _ok({"status":"recorded","event_count":n,"frames":frames})

static func _report_seal(report:Dictionary)->String:
	var payload:Dictionary=report.duplicate()
	payload.erase("report_digest")
	return Worker.digest(payload)
static func _seal(report:Dictionary)->void:report["report_digest"]=_report_seal(report)
static func _activity_data(game)->Dictionary:
	# Unlike Scheduler.ensure_data/job this read does not create missing state.
	var data:Variant=game.get("activity_data")
	return data if data is Dictionary else {}
static func capture_pending(game,packet:Dictionary,keep_timeline:bool=true)->Dictionary:
	var id:String=str(packet.get("job_id",""));var seq:int=_receipt_id(id)
	if seq<1 or packet.get("receipt")!=id:return _bad("Неверная квитанция боя.")
	var data:Dictionary=_activity_data(game);var job:Variant=data.get("jobs",{}).get(id)
	if not job is Dictionary or job.get("status")!="settling" or job.get("category")!="combat" or job.get("seq")!=seq or job.get("id")!=id:return _bad("Нет фактического завершения боя.")
	if not job.get("kind") in Scheduler.MODES or packet.get("kind")!=job["kind"] or packet.get("context")!=job.get("context") or packet.get("real_ids")!=job.get("real_ids") or packet.get("passive_ids")!=job.get("passive_ids",[]):return _bad("Не совпадает канонический состав боя.")
	for pair in [["start_ms","start_ms"],["ended_ms","end_ms"],["duration_ms","duration_ms"],["manual_wait_ms","manual_wait_ms"]]:
		if not _count(packet.get(pair[0])) or packet[pair[0]]!=job.get(pair[1]):return _bad("Не совпадает время боя.")
	if Scheduler.now_ms(game)!=int(packet["ended_ms"]) or int(packet["ended_ms"])<int(packet["start_ms"]) or not packet.get("manual") is bool or packet["manual"]!=job.get("manual") or packet.get("legacy")!=job.get("legacy"):return _bad("Не совпадает момент завершения боя.")
	var raw:Variant=job.get("result")
	if not raw is Dictionary or not _sha(job.get("digest")) or packet.get("result")!=raw or Worker.digest(raw)!=job["digest"]:return _bad("Не совпадает фактический результат боя.")
	if Scheduler.duration_ms(raw)!=int(packet["duration_ms"]):return _bad("Не совпадает фактическая длительность боя.")
	var aggregate:Dictionary=_aggregate(raw,packet["real_ids"],packet["passive_ids"])
	if not aggregate.get("ok",false):return aggregate
	var detailed:bool=bool(job.get("options",{}).get("detailed",false))
	var timeline:Dictionary=_timeline(raw,aggregate,keep_timeline,detailed)
	if not timeline.get("ok",false):return timeline
	aggregate.erase("ok");timeline.erase("ok")
	var report:Dictionary={"version":VERSION,"receipt":id,"seq":seq,"kind":packet["kind"],"source_digest":job["digest"],"start_ms":packet["start_ms"],"end_ms":packet["ended_ms"],"duration_ms":packet["duration_ms"],"manual_wait_ms":packet["manual_wait_ms"],"manual":packet["manual"],"legacy":packet["legacy"],"aggregate":aggregate,"timeline":timeline}
	_seal(report)
	if var_to_bytes(report).size()>MAX_REPORT_BYTES:
		report["timeline"]={"status":"storage_limit","event_count":timeline["event_count"]};_seal(report)
	if var_to_bytes(report).size()>MAX_REPORT_BYTES:return _bad("Отчёт превышает безопасный размер.")
	return _ok({"report":report})

static func new_archive()->Dictionary:return {"version":VERSION,"reports":[],"last_end_ms":-1,"last_seq":0,"evicted_reports":0}
static func _later(end_ms:int,seq:int,last_end:int,last_seq:int)->bool:return end_ms>last_end or (end_ms==last_end and seq>last_seq)
static func _valid_metrics(v:Variant)->bool:
	if not v is Dictionary:return false
	for k in v:
		if not k in METRICS or not _count(v[k]):return false
	return true

static func _valid_aggregate(a:Variant)->bool:
	if not a is Dictionary or not a.get("actors") is Array or a["actors"].size()<2 or a["actors"].size()>60 or not a.get("teams") is Array or a["teams"].size()!=2:return false
	if not a.get("winner") is int or int(a["winner"]) not in [0,1] or not a.get("forfeit") is bool or not _str(a.get("reason"),64) or not _count(a.get("rounds")) or int(a["rounds"])>MAX_ROUNDS or not _num(a.get("initiative_duration")) or a.get("duration_unit")!="initiative":return false
	var seen:Dictionary={};var lanes:Array=[[],[]]
	for i in a["actors"].size():
		var row:Variant=a["actors"][i]
		if not row is Dictionary or not row.get("role") in ROLES or not row.get("won") is bool or not _valid_metrics(row.get("metrics")) or not row.get("initial") is Dictionary or not row.get("final") is Dictionary:return false
		var identity:Dictionary=_ident(row,i)
		if identity.is_empty() or seen.has(row["id"]) or bool(row["won"])!=(row["side"]==a["winner"]):return false
		var first:Dictionary=_state(row["initial"]);var last:Dictionary=_state(row["final"])
		if first.is_empty() or last.is_empty() or first!=row["initial"] or last!=row["final"] or first["max_hp"]!=last["max_hp"]:return false
		var metrics:Dictionary=row["metrics"]
		if metrics.has("damage_taken") and metrics.has("healing") and int(first["hp"])-int(metrics["damage_taken"])+int(metrics["healing"])!=int(last["hp"]):return false
		for k in row:
			if not k in IDENTITY+["index","side","won","role","initial","final","metrics"]:return false
		seen[row["id"]]=true;lanes[int(row["side"])].append(row)
	for side in 2:
		var team:Variant=a["teams"][side];var rows:Array=lanes[side]
		if not team is Dictionary or rows.is_empty() or rows.size()>30 or team.get("side")!=side or team.get("units")!=rows.size() or team.get("won")!=(side==a["winner"]) or team.get("metrics")!=_sum_complete(rows):return false
		for phase in ["initial","final"]:
			var sum:Dictionary={"hp":0,"max_hp":0,"shield":0}
			for row in rows:
				for k in sum:sum[k]+=int(row[phase][k])
			if team.get(phase)!=sum:return false
	return true

static func _valid_timeline(t:Variant,a:Dictionary)->bool:
	if not t is Dictionary or not t.get("status") in ["recorded","silent","unavailable","not_retained","storage_limit","archive_retention"] or not t.get("event_count") is int:return false
	if t["status"]!="recorded":
		return not t.has("frames") and (int(t["event_count"])==-1 if t["status"]=="unavailable" else (int(t["event_count"])==0 if t["status"]=="silent" else int(t["event_count"])>=0))
	if not t.get("frames") is Array or t["frames"].size()!=t["event_count"] or t["frames"].size()>MAX_TIMELINE_EVENTS or var_to_bytes(t["frames"]).size()>MAX_TIMELINE_BYTES:return false
	var rows:Array=a["actors"];var previous_round:int=0;var previous_time:float=0.0
	for e in t["frames"]:
		if not e is Dictionary or not e.get("round") is int or int(e["round"])<previous_round or int(e["round"])>int(a["rounds"]) or not _num(e.get("time")) or float(e["time"])<previous_time or float(e["time"])>float(a["initiative_duration"]):return false
		if not e.get("actor") is int or not e.get("target") is int or not int(e["actor"]) in range(rows.size()) or not int(e["target"]) in range(rows.size()) or not e.get("kind") in EVENT_KINDS or not _str(e.get("skill")) or not _str(e.get("text"),1024) or not e.get("crit") is bool:return false
		for k in ["amount","damage","absorbed","a_hp","b_hp","a_shield","b_shield","a_alive","b_alive"]:
			if not _count(e.get(k)):return false
		var damaging:bool=e["kind"] in ["attack","dot","reflect"]
		if e["damage"]!=(e["amount"] if damaging else 0) or (not damaging and int(e["absorbed"])!=0):return false
		if not _short_strings(e.get("a_effects")) or not _short_strings(e.get("b_effects")) or not e.get("full") is bool or not e.get("observed") is Array or not e.get("changes") is Array:return false
		if e["observed"].size()>rows.size() or e["changes"].size()>rows.size():return false
		var observed:Dictionary={}
		for index in e["observed"]:
			if not index is int or not int(index) in range(rows.size()) or observed.has(index):return false
			observed[index]=true
		if (e["full"] and not observed.is_empty()) or (not e["full"] and (not observed.has(e["actor"]) or not observed.has(e["target"]))):return false
		var changed:Dictionary={}
		for delta in e["changes"]:
			if not delta is Array or delta.size()!=2 or not delta[0] is int or not int(delta[0]) in range(rows.size()) or changed.has(delta[0]) or (not e["full"] and not observed.has(delta[0])) or not delta[1] is Dictionary:return false
			var state:Dictionary=_state(delta[1])
			if state.is_empty() or state!=delta[1] or state["max_hp"]!=rows[int(delta[0])]["initial"]["max_hp"]:return false
			changed[delta[0]]=true
		previous_round=e["round"];previous_time=float(e["time"])
	return true

static func _valid_report(report:Variant)->bool:
	if not report is Dictionary or report.get("version")!=VERSION or _receipt_id(report.get("receipt"))!=report.get("seq") or not report.get("kind") in Scheduler.MODES or not _sha(report.get("source_digest")) or not _sha(report.get("report_digest")):return false
	for k in ["seq","start_ms","end_ms","duration_ms","manual_wait_ms"]:
		if not _count(report.get(k)):return false
	if int(report["seq"])<1 or int(report["start_ms"])>int(report["end_ms"]) or int(report["duration_ms"])<1 or not report.get("manual") is bool or not report.get("legacy") is bool:return false
	if not report.get("aggregate") is Dictionary or not report.get("timeline") is Dictionary or not Worker.plain(report):return false
	if var_to_bytes(report).size()>MAX_REPORT_BYTES or _report_seal(report)!=report["report_digest"]:return false
	if not _valid_aggregate(report["aggregate"]) or not _valid_timeline(report["timeline"],report["aggregate"]):return false
	return int(report["duration_ms"])==Scheduler.duration_ms({"canonical_duration":report["aggregate"]["initiative_duration"],"duration_unit":"initiative"})
static func validate_archive(archive:Variant)->bool:
	if not archive is Dictionary or archive.get("version")!=VERSION or not archive.get("reports") is Array or archive["reports"].size()>MAX_REPORTS or not archive.get("last_end_ms") is int or not _count(archive.get("last_seq")) or not _count(archive.get("evicted_reports")):return false
	if not Worker.plain(archive) or var_to_bytes(archive).size()>MAX_ARCHIVE_BYTES:return false
	var previous_end:int=-1;var previous_seq:int=0;var replays:int=0;var seen:Dictionary={}
	for report in archive["reports"]:
		if not _valid_report(report) or seen.has(report["receipt"]) or not _later(report["end_ms"],report["seq"],previous_end,previous_seq):return false
		seen[report["receipt"]]=true;previous_end=report["end_ms"];previous_seq=report["seq"]
		if report["timeline"]["status"]=="recorded":replays+=1
	return replays<=MAX_REPLAYS and archive["last_end_ms"]==previous_end and archive["last_seq"]==previous_seq

static func _receipt_matches(game,report:Dictionary)->bool:
	var data:Dictionary=_activity_data(game)
	if data.get("jobs",{}).has(report["receipt"]):return false
	for row in data.get("receipts",[]):
		if not row is Dictionary or row.get("id")!=report["receipt"]:continue
		return row.get("seq")==report["seq"] and row.get("kind")==report["kind"] and row.get("end_ms")==report["end_ms"] and row.get("digest")==report["source_digest"] and int(row["end_ms"])<=Scheduler.now_ms(game)
	return false
static func _drop_replay(report:Dictionary)->void:
	report["timeline"]={"status":"archive_retention","event_count":report["timeline"]["event_count"]};_seal(report)
static func append_completed(game,archive:Dictionary,capture:Dictionary)->Dictionary:
	# Only trusted local integration passes the capture returned from a live
	# settlement. Digest protects accidental corruption; not a signature
	# against code that can overwrite the whole game and ledger in-process.
	var report:Variant=capture.get("report")
	if not capture.get("ok",false) or not _valid_report(report) or not validate_archive(archive) or not _receipt_matches(game,report):return _bad("Нет подтверждённой завершённой квитанции отчёта.")
	if not _later(report["end_ms"],report["seq"],archive["last_end_ms"],archive["last_seq"]):return _bad("Отчёт уже учтён или нарушена хронология.")
	for old in archive["reports"]:
		if old["receipt"]==report["receipt"]:return _bad("Отчёт уже учтён.")
	var next:Dictionary=archive.duplicate(true);next["reports"].append(report.duplicate(true));next["last_end_ms"]=report["end_ms"];next["last_seq"]=report["seq"]
	var replays:int=0
	for i in range(next["reports"].size()-1,-1,-1):
		var row:Dictionary=next["reports"][i]
		if row["timeline"]["status"]=="recorded":
			replays+=1
			if replays>MAX_REPLAYS:_drop_replay(row)
	while next["reports"].size()>MAX_REPORTS:
		next["reports"].pop_front();next["evicted_reports"]+=1
	# Prefer retaining recent aggregate summaries; drop oldest replay first.
	while var_to_bytes(next).size()>MAX_ARCHIVE_BYTES:
		var dropped:bool=false
		for row in next["reports"]:
			if row["timeline"]["status"]=="recorded":_drop_replay(row);dropped=true;break
		if not dropped:
			if next["reports"].size()<=1:return _bad("Отчёт не помещается в хранилище.")
			next["reports"].pop_front();next["evicted_reports"]+=1
	if not validate_archive(next):return _bad("Не удалось подтвердить хранилище отчётов.")
	return _ok({"archive":next})

static func history(archive:Dictionary,actor_id:String)->Dictionary:
	if actor_id.is_empty() or not validate_archive(archive):return _bad("Неверный архив отчётов.")
	var out:Dictionary={"active":[],"passive":[],"evicted_reports":archive["evicted_reports"]}
	for i in range(archive["reports"].size()-1,-1,-1):
		var report:Dictionary=archive["reports"][i]
		for actor in report["aggregate"]["actors"]:
			if actor["id"]!=actor_id or not actor["role"] in ["active","passive"]:continue
			var row:Dictionary={"receipt":report["receipt"],"kind":report["kind"],"end_ms":report["end_ms"],"duration_ms":report["duration_ms"],"manual_wait_ms":report["manual_wait_ms"],"role":actor["role"],"won":actor["won"],"forfeit":report["aggregate"]["forfeit"],"metrics":actor["metrics"].duplicate(true),"replay_status":report["timeline"]["status"]}
			out[actor["role"]].append(row);break
	return _ok(out)
static func report_for_receipt(archive:Dictionary,id:String)->Dictionary:
	if not validate_archive(archive):return _bad("Неверный архив отчётов.")
	for r in archive["reports"]:
		if r["receipt"]==id:return _ok({"report":r.duplicate(true)})
	return _bad("Отчёт не сохранён.")

# Safe random access for detailed reports. At an event, only the actually
# observed indices are marked current; all other rows are last-observed.
# Index -1 is initial, index event_count is authoritative final (even if
# some status expired after the last recorded event). No animation speed,
# RNG, damage inference or hidden exact per-turn state is involved.
static func replay_frame(report:Dictionary,index:int)->Dictionary:
	if not _valid_report(report) or report["timeline"]["status"]!="recorded":return _bad("Подробная запись боя недоступна.")
	var actors:Array=report["aggregate"]["actors"];var frames:Array=report["timeline"]["frames"]
	if index< -1 or index>frames.size():return _bad("Нет такого события боя.")
	var state:Array=[];var observed:Array=[];var last_seen:Array=[]
	for i in actors.size():
		state.append(actors[i]["initial"].duplicate(true));last_seen.append(-1)
		if index==-1:observed.append(i)
	if index==frames.size():
		state.clear();last_seen.clear()
		for i in actors.size():state.append(actors[i]["final"].duplicate(true));observed.append(i);last_seen.append(index)
		return _ok({"index":index,"state":state,"observed":observed,"last_observed_event":last_seen,"authoritative_final":true})
	for i in range(index+1):
		var frame:Dictionary=frames[i];observed=[]
		if frame["full"]:
			for j in actors.size():observed.append(j)
		else:observed=frame["observed"].duplicate()
		for j in observed:last_seen[int(j)]=i
		for delta in frame["changes"]:state[int(delta[0])]=delta[1].duplicate(true)
	var event:Dictionary={} if index==-1 else frames[index].duplicate(true)
	if not event.is_empty():event.erase("changes")
	return _ok({"index":index,"state":state,"observed":observed,"last_observed_event":last_seen,"authoritative_final":false,"event":event})
