extends RefCounted
## Pure presentation arithmetic over recorded combat counters; no current actor
## state, animation duration, or imputed historic values.
const Report=preload("res://scripts/battle_report.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const ALIASES={"damage_taken":"damage_received","shield_absorbed":"absorbed","crits":"crit_hits"}
const CLASSES={"warrior":"Воин","assassin":"Убийца","mage":"Маг","berserker":"Берсерк","archer":"Лучник"}

static func counter(row:Dictionary,key:String)->Variant:
	var m:Dictionary=row.get("metrics",row)
	var v:Variant=m.get(key)
	if not m.has(key) and ALIASES.has(key):v=m.get(ALIASES[key])
	return v if v is int and v>=0 else null

static func metric(row:Dictionary,key:String,ms:int=-1,side_damage:Variant=null)->Variant:
	if key=="dps":
		var d:Variant=counter(row,"damage")
		return float(d)*1000.0/float(ms) if d!=null and ms>0 else null
	if key=="tanking":
		var hp:Variant=counter(row,"damage_taken");var shield:Variant=counter(row,"shield_absorbed")
		return int(hp)+int(shield) if hp!=null and shield!=null else null
	if key=="share":
		var d:Variant=counter(row,"damage")
		return float(d)*100.0/float(side_damage) if d!=null and side_damage is int and side_damage>0 else null
	if key in ["gear_score","level"]:
		var v:Variant=row.get(key)
		return v if v is int and v>=0 else null
	return counter(row,key)

static func formatted(v:Variant,key:String)->String:
	if v==null:return "—"
	if key=="dps":return ("%.1f"%float(v)).replace(".",",")
	if key=="share":return ("%.1f%%"%float(v)).replace(".",",")
	var s:String=str(int(v));var out:String=""
	for i in s.length():
		if i>0 and (s.length()-i)%3==0:out+=" "
		out+=s[i]
	return out

static func side_total(rows:Array,side:int,key:String)->Variant:
	var total:int=0;var seen:bool=false
	for row in rows:
		if row.get("side")!=side:continue
		seen=true
		var value:Variant=metric(row,key)
		if value==null:return null
		total+=int(value)
	return total if seen else null

static func positive_leader(rows:Array,side:int,key:String)->Dictionary:
	# A completely observed, positive contribution only; ties stay ties.
	var high:int=0;var winners:Array=[]
	for row in rows:
		if row.get("side")!=side:continue
		var v:Variant=metric(row,key)
		if v==null:return {}
		if int(v)<=0:continue
		if int(v)>high:high=int(v);winners.clear()
		if int(v)==high:winners.append(row)
	return {"value":high,"rows":winners} if not winners.is_empty() else {}

static func identity(row:Dictionary)->String:
	return str(row.get("nick",row.get("id","?")))+" · "+str(CLASSES.get(row.get("class_id",""),"—"))

static func receipt(record:Dictionary)->String:
	var id:String=str(record.get("canonical_job_id",record.get("receipt","")))
	if Report._receipt_id(id)>0:return id
	var kind:String=str(record.get("kind",""));var suffix:String=":"+kind
	if not kind.is_empty() and id.ends_with(suffix):
		var prefix:String=id.trim_suffix(suffix)
		if Report._receipt_id(prefix)>0:return prefix
	return ""

static func matched_report(record:Dictionary,rows:Array,archive:Dictionary,viewer_id:String)->Dictionary:
	var id:String=receipt(record)
	if id.is_empty() or archive.is_empty() or rows.is_empty():return {}
	var found:Dictionary=Report.report_for_receipt(archive,id)
	if not found.get("ok",false):return {}
	var report:Dictionary=found["report"];var a:Dictionary=report["aggregate"]
	if record.get("kind")!=report["kind"] or record.get("winner")!=a["winner"] or rows.size()!=a["actors"].size():return {}
	var ids:Dictionary={};var own:bool=false
	for row in a["actors"]:
		ids[row["id"]]=row
		if row["id"]==viewer_id and row["role"] in ["active","passive"]:own=true
	if not own:return {}
	for row in rows:
		var actual:Dictionary=ids.get(row.get("id"),{})
		if actual.is_empty() or row.get("index")!=actual["index"] or row.get("side")!=actual["side"]:return {}
		for key in Report.METRICS:
			var expected:Variant=counter(actual,key);var v:Variant=counter(row,key)
			if v!=null and expected!=null and v!=expected:return {}
		ids.erase(row["id"])
	return report if ids.is_empty() else {}

static func duration_ms(record:Dictionary,matched:Dictionary={})->int:
	var ms:Variant=record.get("canonical_duration_ms")
	if ms is int and ms>0 and record.get("duration_unit")=="initiative" and Scheduler.duration_ms(record)==ms:return ms
	if not matched.is_empty():return int(matched.get("duration_ms",-1))
	return -1

## Summary cards use the same actual counters as the detailed scoreboard.
## Legacy records can have no report, only contribution points or unknown time.
static func group_contribution(record:Dictionary,actor_id:String,elapsed_ms:int=-1)->String:
	var row:Dictionary={};var matches:int=0
	var rows:Variant=record.get("scoreboard",record.get("rows",[]))
	if rows is Array:
		for candidate in rows:
			if candidate is Dictionary and candidate.get("id")==actor_id:
				matches+=1;row=candidate
	var recorded:Variant=record.get("contributions",{})
	var legacy:Variant=recorded.get(actor_id) if recorded is Dictionary else null
	if matches!=1:
		row={}
		if matches==0 and legacy is Dictionary and legacy.get("id",actor_id)==actor_id:row=legacy
	var parts:PackedStringArray=[]
	for pair in [["damage","Урон HP"],["dps","DPS"],["damage_taken","Получено HP"],["shield_absorbed","Щит"],["cc_applied","Контроль"]]:
		parts.append(str(pair[1])+" "+formatted(metric(row,pair[0],elapsed_ms),pair[0]))
	# Preserve an actual historical numeric contribution without pretending
	# it is HP damage or displaying missing values as known zeros.
	if row.is_empty() and matches==0 and legacy is int and legacy>=0:parts.append("Старый вклад "+formatted(legacy,"damage"))
	return " · ".join(parts)

static func group_duration_ms(record:Dictionary,archive_provider:Callable,viewer_id:String)->int:
	var direct:int=duration_ms(record)
	if direct>0:return direct
	var rows:Variant=record.get("scoreboard",record.get("rows",[]))
	if not receipt(record).is_empty() and rows is Array and not rows.is_empty() and archive_provider.is_valid():
		var archive:Variant=archive_provider.call()
		if archive is Dictionary:return duration_ms(record,matched_report(record,rows,archive,viewer_id))
	return -1
