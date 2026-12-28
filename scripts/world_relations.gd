extends RefCounted
const GuildAuthority=preload("res://scripts/guild_authority.gd")
## Social evidence belongs to the actual persistent actor pair. Repeated
## dialogue has diminishing daily returns; co-operative combat has verifiable
## receipts and a separate, bounded trust contribution.
const Combat=preload("res://scripts/combat.gd")
const MAX_LINKS=48
const DAY_CAP=0.10
const PARTY_DAY_CAP=0.19

# Every social and arena writer uses the same bounded relation book. Protect
# genuine long-term ties and unresolved directional disputes ahead of casual
# single encounters, without making the book unbounded.
static func _retention(e:Dictionary,now:float)->float:
	var trust:float=clampf(float(e.get("trust",0.0)),0.0,1.0)
	var grievance:float=maxf(float(e.get("loot_grievance",0.0)),float(e.get("treasury_grievance",0.0)))
	var journey:int=int(e.get("shared_wins",0))+int(e.get("shared_losses",0))
	var lasting:float=1.5 if float(e.get("friend_since",-1.0))>=0.0 and trust>=0.45 else 0.0
	return trust+float(e.get("rivalry",0.0))*0.5+minf(1.0,float(journey)*0.035)+grievance*2.0+lasting-maxf(0.0,now-float(e.get("last_time",now)))/144000.0

static func _evict_one(links:Dictionary,now:float)->void:
	var weakest:Variant=null;var low:float=INF
	for key in links:
		var score:float=_retention(links[key],now)
		if weakest==null or score<low:low=score;weakest=key
	if weakest!=null:links.erase(weakest)

static func _relation_slot(a:Dictionary,b:Dictionary,now:float)->Dictionary:
	if not a.has("relations"):a["relations"]={}
	var id=str(b.get("id",""))
	var links:Dictionary=a["relations"]
	if not links.has(id):
		while links.size()>=MAX_LINKS:
			_evict_one(links,now)
		links[id]={"nick":str(b.get("nick","")),"kind":"Знакомый","trust":0.0,"rivalry":0.0,"matches":0,"wins":0,"losses":0,"last_time":now}
	return links[id]

static func _link(a:Dictionary,b:Dictionary,now:float)->Dictionary:
	var e:Dictionary=_relation_slot(a,b,now)
	# Preserve old genuine raid alliances when the expanded schema is first
	# opened; no artificial interaction day or shared-win receipt is added.
	if not e.has("interaction_days") and float(e.get("trust",0.0))>=0.45 and str(e.get("kind","")) in ["Соратник","Рейдовый союзник","Соратник пати","Друг"]:e["legacy_confirmed"]=true
	var defaults={"interaction_days":[],"conversation_intents":{},"social_day":-1,"social_trust_today":0.0,"social_rivalry_today":0.0,"meaningful_interactions":0,"conversations":0,"shared_wins":0,"shared_losses":0,"help_given":0,"help_received":0,"party_day":-1,"party_trust_today":0.0,"party_receipts":[],"friend_since":-1.0,"last_help":-1.0,"journey_first_levels":[],"joint_milestones":[],"loot_grievance":0.0,"loot_unfair_count":0,"loot_receipts":[],"last_loot_time":-10000.0,"last_loot_discussion":-10000.0,"treasury_grievance":0.0,"treasury_unfair_count":0,"treasury_receipts":[]}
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
	var grievance:float=maxf(guild_grievance(a,b),guild_grievance(b,a))
	return clampf(mutual-grievance*0.20,0.0,1.0)

# Called by actual arena settlement, once per active direction. A passive
# defense does not create an invented interaction for its absent defender.
static func record_arena(game,a:Dictionary,b:Dictionary,won:bool)->void:
	if not _is_real(game,a) or not _is_real(game,b) or a["id"]==b["id"]:return
	var now:float=float(game.time_min)
	var known:bool=a.get("relations",{}).has(str(b["id"]))
	var e:Dictionary=_relation_slot(a,b,now)
	if not known:e["kind"]="Арена"
	e["matches"]=int(e.get("matches",0))+1
	var key:String="wins" if won else "losses"
	e[key]=int(e.get(key,0))+1
	e["rivalry"]=clampf(float(e.get("rivalry",0.0))+(0.10 if won else 0.18),0.0,1.0)
	e["last_time"]=now
	if float(e["rivalry"])>0.45 and float(e.get("trust",0.0))<0.45:e["kind"]="Соперник"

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

static func record_pair_party(game,a:Dictionary,b:Dictionary,won:bool,kind:String,receipt_id:String,starting_levels:Dictionary={})->bool:
	if a.is_empty() or b.is_empty() or str(a.get("id",""))==str(b.get("id","")) or receipt_id.is_empty():return false
	var now=float(game.time_min);var day=floori(float(game.calendar_minutes())/1440.0)
	var ea=_link(a,b,now);var eb=_link(b,a,now)
	if ea["party_receipts"].has(receipt_id) or eb["party_receipts"].has(receipt_id):return false
	var pa=maxf(1.0,float(Combat.power(a)));var pb=maxf(1.0,float(Combat.power(b)))
	var gap_a=pa>=pb*1.50 or (pa>=pb*1.15 and int(a.get("level",1))>=int(b.get("level",1))+5)
	var gap_b=pb>=pa*1.50 or (pb>=pa*1.15 and int(b.get("level",1))>=int(a.get("level",1))+5)
	for pair in [[a,b,ea,gap_a,gap_b],[b,a,eb,gap_b,gap_a]]:
		var actor:Dictionary=pair[0];var other:Dictionary=pair[1];var e:Dictionary=pair[2]
		var helps=bool(pair[3]);var helped=bool(pair[4])
		var actor_level:int=int(actor.get("level",1));var other_level:int=int(other.get("level",1))
		if e["journey_first_levels"].is_empty():e["journey_first_levels"]=[int(starting_levels.get(str(actor["id"]),actor_level)),int(starting_levels.get(str(other["id"]),other_level))]
		var start_max:int=maxi(int(e["journey_first_levels"][0]),int(e["journey_first_levels"][1]))
		for milestone in [5,10,20,40,60,80,100]:
			if milestone>start_max and actor_level>=milestone and other_level>=milestone and not milestone in e["joint_milestones"]:e["joint_milestones"].append(milestone)
		if won and float(e.get("loot_grievance",0.0))>0.0:_reduce_grievance(actor,other,e,0.055)
		if won and float(e.get("treasury_grievance",0.0))>0.0:_reduce_treasury_grievance(actor,other,e,0.040)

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

static func initial_levels(result:Dictionary)->Dictionary:
	var levels:Dictionary={}
	for row in result.get("initial_units",[]):
		var id:String=str(row.get("id",""))
		if not id.is_empty() and row.has("level"):levels[id]=int(row["level"])
	return levels

static func record_party(game,participants:Array,won:bool,kind:String,receipt_id:String="",starting_levels:Dictionary={})->void:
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
		for j in range(i+1,real.size()):record_pair_party(game,real[i],real[j],won,kind,receipt_id,starting_levels)


static func loot_grievance(a:Dictionary,b:Dictionary)->float:
	return clampf(float(a.get("relations",{}).get(str(b.get("id","")),{}).get("loot_grievance",0.0)),0.0,1.0)

static func treasury_grievance(a:Dictionary,b:Dictionary)->float:
	return clampf(float(a.get("relations",{}).get(str(b.get("id","")),{}).get("treasury_grievance",0.0)),0.0,1.0)

static func guild_grievance(a:Dictionary,b:Dictionary)->float:return maxf(loot_grievance(a,b),treasury_grievance(a,b))

# Keep counts and severity tied to the SAME actual directional ledger and
# distributor. Two different managers or two different types of dispute do
# not fabricate three offenses or turn the innocent recipient into a culprit.
static func repeated_grievance(a:Dictionary,b:Dictionary,minimum:int=3)->Dictionary:
	var e:Dictionary=a.get("relations",{}).get(str(b.get("id","")),{})
	var result:Dictionary={"count":0,"severity":0.0,"kind":""}
	for key in ["loot","treasury"]:
		var count:int=int(e.get(key+"_unfair_count",0))
		var severity:float=clampf(float(e.get(key+"_grievance",0.0)),0.0,1.0)
		if count>=minimum and severity>float(result["severity"]):result={"count":count,"severity":severity,"kind":key}
	return result

static func journey(a:Dictionary,b:Dictionary)->Dictionary:
	var e:Dictionary=a.get("relations",{}).get(str(b.get("id","")),{})
	return {"first_levels":e.get("journey_first_levels",[]).duplicate(),"milestones":e.get("joint_milestones",[]).duplicate(),"shared_receipts":int(e.get("shared_wins",0))+int(e.get("shared_losses",0))}

static func _is_real(game,a:Dictionary)->bool:
	return not a.is_empty() and not str(a.get("id","" )).is_empty() and is_same(game.get_actor(str(a["id"])),a)

static func _reduce_grievance(a:Dictionary,b:Dictionary,entry:Dictionary,amount:float)->void:
	entry["loot_grievance"]=maxf(0.0,float(entry.get("loot_grievance",0.0))-amount)
	var dispute:Dictionary=a.get("guild_loot_dispute",{})
	if str(dispute.get("against",""))==str(b.get("id","")):
		dispute["severity"]=maxf(0.0,float(dispute.get("severity",0.0))-amount)
		if float(dispute["severity"])<=0.01:dispute["count"]=0
		a["guild_loot_dispute"]=dispute

static func _remember_loot_once(entry:Dictionary,receipt:String)->bool:
	if receipt in entry.get("loot_receipts",[]):return false
	entry["loot_receipts"].append(receipt)
	while entry["loot_receipts"].size()>48:entry["loot_receipts"].pop_front()
	return true

static func record_loot_decision(game,guild:Dictionary,leader:Dictionary,recipient:Dictionary,item:Dictionary,considered:Array)->void:
	if not _is_real(game,leader) or not _is_real(game,recipient) or not GuildAuthority.operational(guild,leader) or not GuildAuthority.member(guild,recipient) or str(item.get("guild_source",""))!=str(guild.get("id","")) or str(item.get("owner_id",""))!=str(recipient["id"]):return
	var receipt:String=str(item.get("id",""))
	if receipt.is_empty():return
	var c:Dictionary=item.get("guild_contributors",{})
	if c.is_empty():return
	var actual:Dictionary={};var top:float=0.0
	for row in considered:
		if bool(row.get("available",false)):
			top=maxf(top,float(row.get("score",0.0)))
			if str(row["actor_id"])==str(recipient["id"]):actual=row
	var winner_score:float=float(actual.get("score",0.0))
	var message_actor:Dictionary={}
	for row in considered:
		var id:String=str(row.get("actor_id",""))
		if id==str(recipient["id"]) or id==str(leader["id"]) or not bool(row.get("eligible",false)) or not bool(row.get("available",false)) or not c.has(id):continue
		if float(row.get("need",0.0))<0.08 or float(row.get("contribution",0.0))<=0.0 or float(row.get("score",0.0))-winner_score<0.18:continue
		var a:Dictionary=game.get_actor(id)
		if not _is_real(game,a) or str(a.get("guild_id",""))!=str(guild["id"]):continue
		var e:Dictionary=_link(a,leader,float(game.time_min))
		if not _remember_loot_once(e,receipt):continue
		# Grievance is against the actual distributor, never the innocent
		# recipient. A single event produces only a small bounded deterioration.
		var temperament:float=clampf(float(a.get("profile",{}).get("aggression",0.5)),0.0,1.0)
		var severity:float=clampf(0.075+(float(row["score"])-winner_score)*0.10+temperament*0.055,0.08,0.24)
		e["loot_grievance"]=clampf(float(e["loot_grievance"])+severity,0.0,1.0)
		e["loot_unfair_count"]=int(e["loot_unfair_count"])+1
		e["trust"]=clampf(float(e.get("trust",0.0))-severity*0.35,0.0,1.0)
		e["last_loot_time"]=float(game.time_min);e["last_time"]=float(game.time_min)
		var dispute:Dictionary=a.get("guild_loot_dispute",{})
		if str(dispute.get("guild_id",""))!=str(guild["id"]) or str(dispute.get("against",""))!=str(leader["id"]):dispute={"guild_id":str(guild["id"]),"against":str(leader["id"]),"count":0,"severity":0.0}
		dispute["count"]=int(dispute["count"])+1;dispute["severity"]=clampf(float(dispute["severity"])+severity,0.0,1.0);dispute["last_at"]=float(game.time_min);dispute["item"]=str(item.get("name","Трофей"));a["guild_loot_dispute"]=dispute
		_reputation(a,"loot_disappointments")
		if int(dispute["count"])>=2 and float(dispute["severity"])>=0.25:message_actor=a
	if not message_actor.is_empty() and float(game.time_min)-float(guild.get("last_loot_complaint",-10000.0))>=45.0:
		guild["last_loot_complaint"]=float(game.time_min)
		_private_guild_note(game,guild,"Спор о трофеях","%s недоволен распределением «%s»: по объявленному правилу его подтверждённая оценка была выше оценки выбранного участника."%[str(message_actor["nick"]),str(item.get("name","Трофей"))])
	# A later fair actual allocation can address existing disappointment.
	if not actual.is_empty() and winner_score>=top-0.10 and str(recipient["id"])!=str(leader["id"]) and loot_grievance(recipient,leader)>0.0:
		var e:Dictionary=_link(recipient,leader,float(game.time_min))
		if _remember_loot_once(e,receipt):
			_reduce_grievance(recipient,leader,e,0.20)
			e["trust"]=clampf(float(e["trust"])+0.04,0.0,1.0)
			e["last_loot_time"]=float(game.time_min)
			_reputation(recipient,"fair_loot_recoveries")

static func _private_guild_note(game,guild:Dictionary,category:String,text:String)->void:
	var log:Array=guild.get("log",[]);log.append({"time":float(game.time_min),"category":category,"text":text})
	while log.size()>80:log.pop_front()
	guild["log"]=log

static func _reduce_treasury_grievance(a:Dictionary,b:Dictionary,e:Dictionary,amount:float)->void:
	e["treasury_grievance"]=maxf(0.0,float(e.get("treasury_grievance",0.0))-amount)
	var dispute:Dictionary=a.get("guild_treasury_dispute",{})
	if str(dispute.get("against",""))==str(b.get("id","")):
		dispute["severity"]=maxf(0.0,float(dispute.get("severity",0.0))-amount)
		if float(dispute["severity"])<=0.01:dispute["count"]=0
		a["guild_treasury_dispute"]=dispute

static func record_treasury_abuse(game,guild:Dictionary,leader:Dictionary,member:Dictionary,receipt:String,net_withdrawal:int,before:int)->void:
	if not _is_real(game,leader) or not _is_real(game,member) or str(leader["id"])==str(member["id"]) or not GuildAuthority.operational(guild,leader) or not GuildAuthority.member(guild,member):return
	var ledger:Array=guild.get("treasury_ledger",[])
	if ledger.is_empty():return
	var tx:Dictionary=ledger[-1]
	if str(tx.get("receipt",""))!=receipt or tx.get("kind")!="withdrawal" or str(tx.get("actor_id",""))!=str(leader["id"]) or str(tx.get("target_id",""))!=str(leader["id"]) or int(tx.get("before",-1))!=before or net_withdrawal<100 or int(tx.get("amount",0))<net_withdrawal or int(tx.get("after",-1))!=int(guild.get("treasury",0)):return
	if int(tx["amount"])<roundi(float(before)*0.28) and int(tx["after"])>=300:return
	if maxi(0,int(member.get("guild_contrib",0))-int(member.get("guild_gold_contrib",0)))<40:return
	var proven:bool=false
	for row in member.get("combat_stats_history",[]):
		if not bool(row.get("forfeit",false)) and str(row.get("kind","")) in ["guild_raid","guild_war","guild_mass_war"] and float(row.get("time",-1))>=float(member.get("guild_joined_at",0)) and (int(row.get("turns",0))>0 or int(row.get("damage",0))>0):proven=true;break
	if not proven:return
	var e:Dictionary=_link(member,leader,float(game.time_min))
	if receipt in e["treasury_receipts"]:return
	e["treasury_receipts"].append(receipt)
	while e["treasury_receipts"].size()>48:e["treasury_receipts"].pop_front()
	var severity:float=clampf(0.10+float(net_withdrawal)/maxf(1.0,float(before))*0.20,0.10,0.23)
	e["treasury_grievance"]=clampf(float(e["treasury_grievance"])+severity,0.0,1.0)
	e["treasury_unfair_count"]=int(e["treasury_unfair_count"])+1;e["trust"]=clampf(float(e["trust"])-severity*0.30,0.0,1.0)
	var dispute:Dictionary=member.get("guild_treasury_dispute",{})
	if str(dispute.get("guild_id",""))!=str(guild["id"]) or str(dispute.get("against",""))!=str(leader["id"]):dispute={"guild_id":str(guild["id"]),"against":str(leader["id"]),"severity":0.0,"count":0}
	dispute["severity"]=clampf(float(dispute["severity"])+severity,0.0,1.0);dispute["count"]=int(dispute["count"])+1;dispute["last_at"]=float(game.time_min);member["guild_treasury_dispute"]=dispute
	if int(dispute["count"])>=2 and float(game.time_min)-float(guild.get("last_treasury_complaint",-10000.0))>=60.0:
		guild["last_treasury_complaint"]=float(game.time_min)
		_private_guild_note(game,guild,"Спор о казне","%s недоволен повторным расходом казны: %s выдаёт золото себе после реального боевого вклада участника."%[str(member["nick"]),str(leader["nick"])])

static func record_loot_compensation(game,guild:Dictionary,leader:Dictionary,target:Dictionary,amount:int)->void:
	# Called only by actual treasury settlement after the debit/credit.
	if amount<=0 or not _is_real(game,leader) or not _is_real(game,target) or not GuildAuthority.operational(guild,leader) or not GuildAuthority.member(guild,target) or guild_grievance(target,leader)<=0.0:return
	var e:Dictionary=_link(target,leader,float(game.time_min))
	var last:float=float(e.get("last_loot_compensation",-10000.0))
	if float(game.time_min)-last<60.0:return
	e["last_loot_compensation"]=float(game.time_min)
	var relief:float=minf(0.16,float(amount)/1200.0)
	_reduce_grievance(target,leader,e,relief);_reduce_treasury_grievance(target,leader,e,relief)

static func reconcile_loot(game,a:Dictionary,b:Dictionary)->Dictionary:
	if not _is_real(game,a) or not _is_real(game,b) or str(a["id"])==str(b["id"]) or (str(b["id"])=="player" and str(a["id"])!="player"):
		return {"ok":false,"accepted":false,"message":"Нужно согласие реальных собеседников."}
	if maxf(guild_grievance(a,b),guild_grievance(b,a))<=0.0:return {"ok":false,"accepted":false,"message":"Нет реального спора о трофеях."}
	var now:float=float(game.time_min)
	var ea:Dictionary=_link(a,b,now);var eb:Dictionary=_link(b,a,now)
	if now-maxf(float(ea.get("last_loot_discussion",-10000.0)),float(eb.get("last_loot_discussion",-10000.0)))<60.0:return {"ok":false,"accepted":false,"message":"Мы уже обсуждали трофеи недавно."}
	ea["last_loot_discussion"]=now;eb["last_loot_discussion"]=now
	var temper:float=float(b.get("profile",{}).get("aggression",0.5))
	var trust:float=friendship(a,b)
	var chance:float=clampf(0.46+0.38*trust-0.25*maxf(guild_grievance(a,b),guild_grievance(b,a))-0.12*temper,0.16,0.84)
	if game.rng.randf()>chance:return {"ok":true,"accepted":false,"message":"Пока не готов это забыть. Давай посмотрим, как пойдут следующие бои."}
	_reduce_grievance(a,b,ea,0.20);_reduce_grievance(b,a,eb,0.20)
	_reduce_treasury_grievance(a,b,ea,0.20);_reduce_treasury_grievance(b,a,eb,0.20)
	interaction(game,a,b,"loot_reconcile",0.025,0.0)
	return {"ok":true,"accepted":true,"message":"Обсудили правило и вклад. Попробуем снова играть вместе."}
