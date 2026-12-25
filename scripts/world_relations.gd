extends RefCounted
## Social evidence belongs to the actual persistent actor pair. Repeated
## dialogue has diminishing daily returns; co-operative combat has verifiable
## receipts and a separate, bounded trust contribution.
const Combat=preload("res://scripts/combat.gd")
const MAX_LINKS=48
const DAY_CAP=0.10
const PARTY_DAY_CAP=0.19

static func _link(a:Dictionary,b:Dictionary,now:float)->Dictionary:
	if not a.has("relations"):a["relations"]={}
	var id=str(b.get("id",""))
	var links:Dictionary=a["relations"]
	if not links.has(id):
		if links.size()>=MAX_LINKS:
			var weakest="";var low=INF
			for key in links:
				var e:Dictionary=links[key]
				var score=float(e.get("trust",0))+float(e.get("rivalry",0))*0.5+float(e.get("shared_wins",0))*0.03+(float(e.get("last_time",now))-now)/144000.0
				if score<low:low=score;weakest=str(key)
			if not weakest.is_empty():links.erase(weakest)
		links[id]={"nick":str(b.get("nick","")),"kind":"Знакомый","trust":0.0,"rivalry":0.0,"matches":0,"wins":0,"losses":0,"last_time":now}
	var e:Dictionary=links[id]
	# Preserve old genuine raid alliances when the expanded schema is first
	# opened; no artificial interaction day or shared-win receipt is added.
	if not e.has("interaction_days") and float(e.get("trust",0.0))>=0.45 and str(e.get("kind","")) in ["Соратник","Рейдовый союзник","Соратник пати","Друг"]:e["legacy_confirmed"]=true
	var defaults={"interaction_days":[],"conversation_intents":{},"social_day":-1,"social_trust_today":0.0,"social_rivalry_today":0.0,"meaningful_interactions":0,"conversations":0,"shared_wins":0,"shared_losses":0,"help_given":0,"help_received":0,"party_day":-1,"party_trust_today":0.0,"party_receipts":[],"friend_since":-1.0,"last_help":-1.0}
	for key in defaults:
		if not e.has(key):e[key]=defaults[key]
	return e

static func friendship(a:Dictionary,b:Dictionary)->float:
	if a.is_empty() or b.is_empty():return 0.0
	var ab:Dictionary=a.get("relations",{}).get(str(b.get("id","")),{})
	var ba:Dictionary=b.get("relations",{}).get(str(a.get("id","")),{})
	if ab.is_empty() or ba.is_empty():return 0.0
	var mutual=minf(float(ab.get("trust",0)),float(ba.get("trust",0)))
	# Old real raid relations may predate the richer schema; shared trust still
	# matters, but fresh conversations alone require evidence across days.
	var days=mini(ab.get("interaction_days",[]).size(),ba.get("interaction_days",[]).size())
	var joint=mini(int(ab.get("shared_wins",0))+int(ab.get("shared_losses",0)),int(ba.get("shared_wins",0))+int(ba.get("shared_losses",0)))
	var legacy_ab=bool(ab.get("legacy_confirmed",false)) or (not ab.has("interaction_days") and str(ab.get("kind","")) in ["Соратник","Рейдовый союзник","Соратник пати"])
	var legacy_ba=bool(ba.get("legacy_confirmed",false)) or (not ba.has("interaction_days") and str(ba.get("kind","")) in ["Соратник","Рейдовый союзник","Соратник пати"])
	var legacy=legacy_ab and legacy_ba
	if days<2 and joint<2 and not legacy:mutual=minf(mutual,0.44)
	return clampf(mutual,0.0,1.0)

static func _day(e:Dictionary,day:int)->void:
	var days:Array=e["interaction_days"]
	if not days.has(day):days.append(day)
	while days.size()>32:days.pop_front()

static func _labels(a:Dictionary,b:Dictionary,now:float)->void:
	var score=friendship(a,b)
	for pair in [[a,b],[b,a]]:
		var actor:Dictionary=pair[0];var other:Dictionary=pair[1]
		var e:Dictionary=actor["relations"][str(other["id"])]
		if score>=0.58:
			e["kind"]="Друг"
			if float(e.get("friend_since",-1))<0.0:e["friend_since"]=now
		elif score>=0.45:e["kind"]="Соратник"
		elif float(e.get("rivalry",0.0))>=0.45:e["kind"]="Соперник"
		elif str(e.get("kind","")) not in ["Рейдовый союзник","Соратник пати","Боевой союзник","Согильдиец"]:e["kind"]="Знакомый"

static func interaction(game,a:Dictionary,b:Dictionary,kind:String,trust:float,rivalry:float)->bool:
	if a.is_empty() or b.is_empty() or str(a.get("id",""))==str(b.get("id","")):return false
	var now=float(game.time_min)
	var day=floori(float(game.calendar_minutes())/1440.0)
	var changed=false
	for pair in [[a,b],[b,a]]:
		var actor:Dictionary=pair[0];var other:Dictionary=pair[1]
		var e=_link(actor,other,now)
		if int(e["social_day"])!=day:
			e["social_day"]=day;e["social_trust_today"]=0.0;e["social_rivalry_today"]=0.0;e["conversation_intents"]={}
		# One meaningful instance of each intent per pair per day; greetings
		# and repeated compliments cannot farm a friend in a single afternoon.
		if e["conversation_intents"].has(kind):continue
		e["conversation_intents"][kind]=true
		var delta=minf(clampf(trust,-0.05,0.06),maxf(0.0,DAY_CAP-float(e["social_trust_today"])))
		var rival=minf(maxf(0.0,rivalry),maxf(0.0,0.09-float(e["social_rivalry_today"])))
		e["trust"]=clampf(float(e["trust"])+delta,0.0,1.0)
		e["rivalry"]=clampf(float(e["rivalry"])+rival,0.0,1.0)
		e["social_trust_today"]=float(e["social_trust_today"])+maxf(0.0,delta)
		e["social_rivalry_today"]=float(e["social_rivalry_today"])+rival
		e["last_time"]=now
		e["conversations"]=int(e["conversations"])+1
		if absf(delta)>0.0 or rival>0.0:
			e["meaningful_interactions"]=int(e["meaningful_interactions"])+1
			_day(e,day);changed=true
	_labels(a,b,now)
	return changed

static func _reputation(a:Dictionary,key:String,delta:int=1)->void:
	if not a.has("social_reputation"):a["social_reputation"]={}
	var rep:Dictionary=a["social_reputation"]
	rep[key]=int(rep.get(key,0))+delta

static func record_pair_party(game,a:Dictionary,b:Dictionary,won:bool,kind:String,receipt_id:String)->bool:
	if a.is_empty() or b.is_empty() or str(a.get("id",""))==str(b.get("id","")) or receipt_id.is_empty():return false
	var now=float(game.time_min);var day=floori(float(game.calendar_minutes())/1440.0)
	var ea=_link(a,b,now);var eb=_link(b,a,now)
	if ea["party_receipts"].has(receipt_id) or eb["party_receipts"].has(receipt_id):return false
	var pa=maxf(1.0,float(Combat.power(a)));var pb=maxf(1.0,float(Combat.power(b)))
	var gap_a=pa>=pb*1.50 or (pa>=pb*1.15 and int(a.get("level",1))>=int(b.get("level",1))+5)
	var gap_b=pb>=pa*1.50 or (pb>=pa*1.15 and int(b.get("level",1))>=int(a.get("level",1))+5)
	for pair in [[a,b,ea,gap_a,gap_b],[b,a,eb,gap_b,gap_a]]:
		var actor:Dictionary=pair[0];var e:Dictionary=pair[2]
		var helps=bool(pair[3]);var helped=bool(pair[4])
		e["party_receipts"].append(receipt_id)
		while e["party_receipts"].size()>36:e["party_receipts"].pop_front()
		if int(e["party_day"])!=day:e["party_day"]=day;e["party_trust_today"]=0.0
		var gain=0.085 if won else 0.035
		if helps or helped:gain+=0.025
		gain=minf(gain,maxf(0.0,PARTY_DAY_CAP-float(e["party_trust_today"])))
		e["trust"]=clampf(float(e["trust"])+gain,0.0,1.0)
		e["party_trust_today"]=float(e["party_trust_today"])+gain
		var key="shared_wins" if won else "shared_losses"
		e[key]=int(e[key])+1;e["last_time"]=now
		_reputation(actor,key)
		if won and helps:
			e["help_given"]=int(e["help_given"])+1;e["last_help"]=now
			_reputation(actor,"help_given")
		if won and helped:
			e["help_received"]=int(e["help_received"])+1;e["last_help"]=now
			_reputation(actor,"help_received")
		_day(e,day)
		if gain>0.0:e["meaningful_interactions"]=int(e["meaningful_interactions"])+1
		if str(e.get("kind",""))=="Знакомый":
			var label=kind.to_lower()
			e["kind"]="Рейдовый союзник" if label in ["raid","рейд"] else ("Боевой союзник" if label in ["war","война","mass_war","массовая война"] else "Соратник пати")
	_labels(a,b,now)
	return true

static func record_party(game,participants:Array,won:bool,kind:String,receipt_id:String="")->void:
	var real:Array=[];var ids:Array=[]
	for value in participants:
		var actor:Dictionary=value if value is Dictionary else game.get_actor(str(value))
		if actor.is_empty() or ids.has(str(actor.get("id",""))):continue
		if not is_same(game.get_actor(str(actor["id"])),actor):continue
		ids.append(str(actor["id"]));real.append(actor)
	if real.size()<2:return
	if receipt_id.is_empty():
		ids.sort();receipt_id="party_%s_%d_%s"%[kind,roundi(float(game.time_min)*1000.0),"_".join(ids)]
	for i in real.size():
		for j in range(i+1,real.size()):record_pair_party(game,real[i],real[j],won,kind,receipt_id)
