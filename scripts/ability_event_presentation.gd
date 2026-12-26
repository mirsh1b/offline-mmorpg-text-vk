extends RefCounted
## The render-only contract for a single actual Combat event. Never infer a proc,
## target, HP loss or status from a skill name, art, timing, prediction or outcome.
const Worker=preload("res://scripts/activity_combat_worker.gd")
const DIRECT={
	"Удар":["warrior","steel_slice","bcd8e4",1.0],
	"Щитовой удар":["warrior","shield_bash","a8e3ff",.62],
	"Стальная стойка":["warrior","guard_cut","8fe2e9",.46],
	"Быстрый клинок":["assassin","quick_blade","bdcbff",1.30],
	"Скрытый клинок":["assassin","hidden_blade","d68cff",1.18],
	"Шаг в тень":["assassin","shadow_cut","8e79d8",1.10],
	"Магический снаряд":["mage","arcane_orb","a9dcff",.0],
	"Огненная волна":["mage","fire_wave","ff974e",.0],
	"Чародейский щит":["mage","arcane_bolt","69f1e4",.0],
	"Размашистый удар":["berserker","great_swing","ffc582",1.08],
	"Рассекающий удар":["berserker","cleave","ff8059",1.20],
	"Кровавый натиск":["berserker","blood_rush","ef4968",1.38],
	"Выстрел из лука":["archer","arrow","f5d28a",.0],
	"Прицельный выстрел":["archer","aim_arrow","fff1b1",.0],
	"Град стрел":["archer","volley_arrow","9de0c9",.0]
}
const STATUS={
	"Стальная стойка":"guard_on","Стойка завершена":"guard_off",
	"Шаг в тень":"shadow_on","Выход из тени":"shadow_off",
	"Кровавый натиск":"rage_on","Уязвимость прошла":"rage_off",
	"Прицел":"mark","Оглушение":"stun","Кровотечение":"bleed",
	"Горение":"burn","Угли":"burn","Ослабление":"wither",
	"Ослабление спало":"fade","Щит рассеялся":"shield_off"
}
const STATUS_CLASS={"Стальная стойка":"warrior","Стойка завершена":"warrior","Шаг в тень":"assassin","Выход из тени":"assassin","Кровавый натиск":"berserker","Уязвимость прошла":"berserker","Прицел":"archer"}
const COLORS={"guard_on":"a7e4f2","guard_off":"a7e4f2","shadow_on":"a58ef2","shadow_off":"b5a2eb","rage_on":"f36a78","rage_off":"e99fa8","mark":"ffeaa3","stun":"f7da7a","bleed":"e77a82","burn":"ffab50","wither":"bc91e4","fade":"b6a1cb","shield_off":"89cfed","shield_on":"83e4f6","phase_shield":"d9a8f5","heal":"9ff8af","reflect":"ffd48e","miss":"d5e0ed","forfeit":"bdc7da","hit":"eca88b","dot":"e7a19a","status":"c2aaf0"}
const DAMAGE_KINDS=["attack","dot","reflect"]
const KINDS=["attack","miss","dot","reflect","heal","shield","status","stun","forfeit"]

static func _row_matches(event:Dictionary,row:Dictionary,key:String)->bool:
	return not row.is_empty() and event.get(key) is int and int(event[key])>=0 and (not row.has("index") or int(row["index"])==int(event[key])) and (not event.has(key+"_side") or not row.has("side") or event[key+"_side"]==row["side"])

static func describe(event:Dictionary,actor:Dictionary,target:Dictionary)->Dictionary:
	if not _row_matches(event,actor,"actor") or not _row_matches(event,target,"target"):return {}
	var kind:String=str(event.get("kind",""));var skill:String=str(event.get("skill",""))
	if not kind in KINDS:return {}
	for k in ["amount","damage","absorbed"]:
		if not event.get(k) is int or int(event[k])<0:return {}
	if not event.get("crit") is bool or int(event.damage)!=(int(event.amount) if kind in DAMAGE_KINDS else 0) or (kind not in DAMAGE_KINDS and int(event.absorbed)>0):return {}
	var amount:int=int(event.amount);var damage:int=int(event.damage);var absorbed:int=int(event.absorbed)
	var crit:bool=event.crit and kind in DAMAGE_KINDS and damage>0
	var style:String="hit";var color:Color=Color(COLORS["hit"])
	var direct:bool=kind in ["attack","miss"] and event["actor"]!=event["target"]
	var motion:float=1.0 if direct else 0.0
	if direct and DIRECT.has(skill) and str(actor.get("class_id",""))==DIRECT[skill][0]:
		var entry:Array=DIRECT[skill];style=entry[1];color=Color(entry[2]);motion=entry[3]
	elif kind=="status" or kind=="stun":
		style=str(STATUS.get(skill,"status"))
		if STATUS_CLASS.has(skill) and str(actor.get("class_id",""))!=STATUS_CLASS[skill]:style="status"
		color=Color(COLORS.get(style,COLORS["status"]))
	elif kind=="dot":
		style="bleed" if skill=="Кровотечение" else ("burn" if skill in ["Горение","Угли"] else "dot")
		color=Color(COLORS[style])
	elif kind=="shield":
		style="phase_shield" if skill=="Вторая фаза" else "shield_on";color=Color(COLORS[style])
	elif kind in ["reflect","heal","forfeit"]:
		style=kind;color=Color(COLORS[style])
	var label:String=""
	match kind:
		"attack","dot","reflect":
			if damage>0:label=("КРИТ! " if crit else "")+"−%d"%damage
			elif absorbed>0:label="БЛОК %d"%absorbed
			else:label="БЕЗ УРОНА"
		"miss":label="ПРОМАХ"
		"heal":label="+%d"%amount if amount>0 else ""
		"shield":
			# Event amount is NOMINAL shield; actual shield is in the recorded
			# post-event unit row. Never present amount as newly granted HP.
			var shield:int=-1
			for row in event.get("units",[]):
				if row is Dictionary and row.get("index")==event["target"] and row.has("shield"):
					shield=maxi(0,int(row["shield"]));break
			label="ЩИТ %d"%shield if shield>=0 else "ЩИТ"
		"status","stun":label=skill
		"forfeit":label="СДАЧА"
	var label_color:Color=Color(COLORS["miss"]) if kind=="miss" else (Color(COLORS["shield_on"]) if damage==0 and absorbed>0 else (Color("ffdf91") if crit else color))
	var passives:Array=confirmed_passive_accents(event,actor,target)
	return {"style":style,"color":color,"label_color":label_color,"passives":passives,"label":label,"direct":direct,"kind":kind,"skill":skill,"damage":damage,"absorbed":absorbed,"crit":crit,"motion":motion,"contact":kind in DAMAGE_KINDS and (damage>0 or absorbed>0),"actor":event["actor"],"target":event["target"]}

# Silent class modifiers are NOT additional procs or damage; show only a
# restrained passive accent when its exact real source predicate is available.
# For rage, compare the actual before/after unit rows. Legacy missing fields
# stay unknown, never guessed from a damage number or end result.
static func confirmed_passive_accents(ev:Dictionary,actor:Dictionary,target:Dictionary)->Array:
	var out:Array=[];var kind:String=str(ev.get("kind",""));var cls:String=str(actor.get("class_id",""))
	if kind=="attack" and int(ev.get("damage",0))>0:
		if cls=="assassin" and target.get("hp") is int and target.get("max_hp") is int and int(target["max_hp"])>0 and float(target["hp"])/float(target["max_hp"])<.30:out.append({"style":"cold_focus","at":"actor"})
		if cls=="mage":out.append({"style":"arcane_pen","at":"actor"})
	if kind in ["attack","miss"] and cls=="archer":out.append({"style":"keen_eye","at":"actor"})
	for pair in [[actor,"actor",ev.get("actor",-1)],[target,"target",ev.get("target",-2)]]:
		var pre:Dictionary=pair[0]
		if str(pre.get("class_id",""))!="berserker" or not pre.get("rage") is int:continue
		if pair[1]=="actor" and (kind not in ["attack","miss"] or ev.get("skill")!="Размашистый удар"):continue
		if pair[1]=="target" and (kind!="attack" or int(ev.get("damage",0))<=0):continue
		for post in ev.get("units",[]):
			if post is Dictionary and post.get("index")==pair[2] and post.get("rage") is int and int(post["rage"])>int(pre["rage"]):
				out.append({"style":"rage_gain","at":pair[1],"rage":int(post["rage"]),"delta":int(post["rage"])-int(pre["rage"])});break
	return out

static func initial_rows(result:Dictionary)->Dictionary:
	var rows:Dictionary={}
	for row in result.get("initial_units",[]):
		if row is Dictionary and row.get("index") is int:rows[row["index"]]=row.duplicate(true)
	return rows

static func observe(rows:Dictionary,ev:Dictionary)->void:
	for row in ev.get("units",[]):
		if row is Dictionary and rows.has(row.get("index")):
			rows[row["index"]].merge(row.duplicate(true),true)

static func prefix_cues(snapshot:Dictionary,start:int)->Array:
	# Only the already-present manual snapshot is inspected; no future source.
	var rows:Dictionary=initial_rows(snapshot);var es:Array=snapshot.get("events",[]);var out:Array=[]
	for i in es.size():
		var ev:Dictionary=es[i]
		if i>=start and rows.has(ev.get("actor")) and rows.has(ev.get("target")):
			out.append({"event":ev,"cue":describe(ev,rows[ev["actor"]],rows[ev["target"]]),"index":i})
		observe(rows,ev)
	return out

static func initial_unit(result:Dictionary,index:int)->Dictionary:
	for row in result.get("initial_units",[]):
		if row is Dictionary and row.get("index")==index:return row.duplicate(true)
	return {}

# One cursor per manual surface. No new saved fields and never any Game access.
# A first/changed/rewound/unknown snapshot establishes a boundary without
# replaying history. Repeated rebuild returns an empty suffix. New genuine
# appended events only pass once (for stable canonical job/legacy session nonce).
var _token:String=""
var _initial:String=""
var _context:String=""
var _prefix:String=""
var _count:int=-1
func reset()->void:
	_token="";_initial="";_context="";_prefix="";_count=-1
func advance(snapshot:Dictionary,session_token:String,initial_latest:bool=false)->int:
	var events:Variant=snapshot.get("events",[])
	if not events is Array:reset();return 0
	var count:int=events.size()
	if session_token.is_empty() or not snapshot.get("ok",false) or not snapshot.get("initial_units") is Array:
		reset();return count
	var initial:String=Worker.digest(snapshot["initial_units"]);var context:String=Worker.digest(snapshot.get("context",{}));var prefix:String=Worker.digest(events)
	if initial.is_empty() or context.is_empty() or prefix.is_empty():reset();return count
	var same:bool=session_token==_token and initial==_initial and context==_context and _count>=0 and count>=_count
	if same:same=(prefix==_prefix if count==_count else Worker.digest(events.slice(0,_count))==_prefix)
	var start:int=_count if same else count
	if not same and initial_latest and _token.is_empty() and count>0:
		# A new standalone view may show only its last actual round once.
		# Production manual UI establishes a quiet boundary on restore.
		var last_round:int=int(events.back().get("round",-1));start=count-1
		while start>0 and count-start<6 and int(events[start-1].get("round",-2))==last_round:start-=1
	_token=session_token;_initial=initial;_context=context;_prefix=prefix;_count=count
	return start
