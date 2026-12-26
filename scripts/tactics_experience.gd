extends RefCounted
## Pure sealed command provenance and experience projection. Does not read
## equipment, currency, donations, character level, stats or combat RNG.
const VERSION:=1
const XP_SCALE:=20.0
const XP_EXPONENT:=1.5
const BATTLE_CAP:=18
const MAX_LEVEL:=100
const MAX_XP:=20000
const RECEIPT_LIMIT:=80
const REPEAT_MINUTES:=180.0

static func digest(value:Variant)->String:
	var h:=HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(var_to_bytes(value))
	return h.finish().hex_encode()

static func threshold(level:int,scale:float=XP_SCALE,exponent:float=XP_EXPONENT)->int:
	return roundi(scale*pow(float(clampi(level,1,MAX_LEVEL)-1),exponent))

static func view(actor:Dictionary)->Dictionary:
	var state:Dictionary=actor.get("tactics_experience",{}) if actor.get("tactics_experience",{}) is Dictionary else {}
	var xp:int=clampi(int(state.get("xp",0)),0,MAX_XP)
	var level:int=1
	while level<MAX_LEVEL and xp>=threshold(level+1):level+=1
	return {"level":level,"xp":xp,"next_xp":threshold(level+1),"since_level":xp-threshold(level),"level_span":threshold(level+1)-threshold(level),"qualified_battles":int(state.get("battles",0)),"recent":state.get("receipts",[]).duplicate(true)}

static func _ids(rows:Array)->Array:
	var ids:Array=[]
	for row in rows:
		if not row is Dictionary or not row.get("id") is String:return []
		ids.append(row["id"])
	return ids

static func binding(context:Dictionary,left:Array,right:Array,manual:bool)->String:
	# Booked start/nonce, cooldown rollback and clock are transaction metadata,
	# not preparation choices. Snapshot every immutable combat input, target,
	# exact ordered team and selected manual mode. Changed gear/rosters invalidate.
	var fields:Dictionary={}
	for k in ["kind","guild_id","actor_id","raid_id","enemy_guild_id","left_ids","right_ids","reserved_energy","loot_policy","mass_mode"]:
		if context.has(k):fields[k]=context[k]
	return digest([fields,left,right,manual])

static func seal(context:Dictionary,left:Array,right:Array,manual:bool,issuer:String,mode:String,revision:int,consents:Dictionary,profile:Dictionary)->Dictionary:
	var plan:Dictionary={"version":VERSION,"binding":binding(context,left,right,manual),"snapshot":digest([left,right]),"left_ids":_ids(left),"right_ids":_ids(right),"issuer_id":issuer,"mode":mode,"revision":revision,"consents":consents.duplicate(true),"profile":profile.duplicate(true),"manual":manual}
	plan["seal"]=digest(plan)
	return plan

static func valid(plan:Variant,left:Array,right:Array)->bool:
	if not plan is Dictionary:return false
	if plan.is_empty():return true
	if plan.get("version")!=VERSION or not plan.get("seal") is String or not plan.get("binding") is String or not plan.get("manual") is bool:return false
	if not plan.get("issuer_id") is String or not plan.get("revision") is int or not plan.get("consents") is Dictionary or not plan.get("profile") is Dictionary:return false
	var body:Dictionary=plan.duplicate(true);body.erase("seal")
	if digest(body)!=plan["seal"] or plan.get("snapshot")!=digest([left,right]) or plan.get("left_ids")!=_ids(left) or plan.get("right_ids")!=_ids(right):return false
	var ids:Array=plan["left_ids"]
	if ids.size()<2 or not plan["issuer_id"] in ids:return false
	if plan["mode"]=="human":
		if plan["issuer_id"]!="player" or not plan["manual"] or plan["consents"]!={"player":true} or not plan["profile"].is_empty():return false
	elif plan["mode"]=="npc":
		if plan["issuer_id"]=="player" or int(plan["revision"])<1 or plan["consents"].size()!=ids.size() or plan["consents"].get(plan["issuer_id"])!=true:return false
		for id in ids:
			if not plan["consents"].get(id) is bool:return false
		# The player explicitly approves joining an auto command, but manual
		# control always prevails. Other members may independently decline.
		if "player" in ids and plan["consents"]["player"]==bool(plan["manual"]):return false
		for k in ["skill","decision_speed"]:
			var n:Variant=plan["profile"].get(k)
			if not (n is float or n is int) or not is_finite(float(n)) or float(n)<0.0 or float(n)>1.0:return false
	else:return false
	return true

static func valid_bound(plan:Variant,context:Dictionary,left:Array,right:Array,manual:bool)->bool:
	return valid(plan,left,right) and (plan.is_empty() or (plan["manual"]==manual and plan["binding"]==binding(context,left,right,manual)))

static func valid_evidence(plan:Dictionary,events:Variant)->bool:
	if not events is Array:return false
	if plan.is_empty():return events.is_empty()
	if events.size()>10000:return false
	var seen:Dictionary={}
	for e in events:
		if not e is Dictionary or e.get("seal")!=plan["seal"] or e.get("issuer_id")!=plan["issuer_id"] or e.get("source")!=plan["mode"]:return false
		if not e.get("round") is int or int(e["round"])<1 or seen.has(e["round"]):return false
		seen[e["round"]]=true
		if not e.get("fighter") in plan["left_ids"] or plan["consents"].get(e["fighter"])!=true or not e.get("target") in plan["right_ids"]:return false
		if not e.get("skill") in ["basic","primary","utility"] or not e.get("ordinary_skill") in ["basic","primary","utility"] or not e.get("ordinary_target") in plan["right_ids"]:return false
		if e.get("skill")==e.get("ordinary_skill") and e.get("target")==e.get("ordinary_target"):return false
		if not e.get("options") is int or int(e["options"])<2 or not e.get("target_max_hp") is int or int(e["target_max_hp"])<1:return false
		for k in ["damage","healing","shield","control"]:
			if not e.get(k) is int or int(e[k])<0:return false
	return true

static func qualified(plan:Dictionary,result:Dictionary)->Dictionary:
	if plan.is_empty() or bool(result.get("forfeit",false)) or not valid_evidence(plan,result.get("tactic_events",[])):return {}
	var rows:Dictionary=result.get("contributions",{})
	var issuer:Dictionary=rows.get(plan["issuer_id"],{})
	if int(issuer.get("actions",0))<2:return {}
	# Require genuine opposition and multiple contributing allies. A sweep
	# of a helpless weak roster brings no experience even if legal commands.
	var opposition:int=0;var contributors:int=0
	for id in plan["right_ids"]:opposition+=int(rows.get(id,{}).get("damage",0))
	for id in plan["left_ids"]:
		var r:Dictionary=rows.get(id,{})
		if int(r.get("actions",0))>0 and (int(r.get("damage",0))+int(r.get("healing",0))>0 or int(r.get("cc_applied",0))>0):contributors+=1
	if contributors<2 or opposition<maxi(1,ceili(0.08*float(result.get("a_max_hp",0)))):return {}
	var distinct:Dictionary={};var awards:Array=[];var xp:int=0
	for e in result["tactic_events"]:
		if xp>=BATTLE_CAP:break
		var r:Dictionary=rows.get(e["fighter"],{})
		if int(r.get("actions",0))<1:continue
		var score:int=int(e["damage"])+int(e["healing"])+int(e["shield"])
		var target_hp:int=int(e["target_max_hp"])
		if score<maxi(1,ceili(float(target_hp)*0.01)) and int(e["control"])==0:continue
		var key:String=digest([e["fighter"],e["target"],e["skill"]])
		if distinct.has(key):continue
		distinct[key]=true
		var points:int=1
		if score>=ceili(float(target_hp)*0.04) or int(e["control"])>0:points=2
		if score>=ceili(float(target_hp)*0.12) or (int(e["control"])>0 and score>=ceili(float(target_hp)*0.04)):points=3
		points=mini(points,BATTLE_CAP-xp);xp+=points
		awards.append({"round":e["round"],"fighter":e["fighter"],"target":e["target"],"skill":e["skill"],"xp":points})
	return {"xp":xp,"awards":awards} if xp>0 else {}

static func award(actor:Dictionary,plan:Dictionary,result:Dictionary,receipt:String,target_key:String,ended_min:float)->Dictionary:
	# Called only by the canonical guild settlement adapter after checking the
	# scheduler job context, engine digest, real roster and once-only receipt.
	if receipt.is_empty() or actor.get("id")!=plan.get("issuer_id"):return {}
	var qualified_battle:Dictionary=qualified(plan,result)
	if qualified_battle.is_empty():return {}
	var state:Dictionary=actor.get("tactics_experience",{})
	var records:Array=state.get("receipts",[])
	for r in records:
		if r.get("id")==receipt:return {}
		if r.get("target_key")==target_key and ended_min-float(r.get("time",0.0))<REPEAT_MINUTES:return {}
	var xp:int=mini(int(qualified_battle["xp"]),MAX_XP-int(state.get("xp",0)))
	if xp<=0:return {}
	var record:Dictionary={"id":receipt,"time":ended_min,"target_key":target_key,"seal":plan["seal"],"source":plan["mode"],"xp":xp,"awards":qualified_battle["awards"]}
	records.append(record)
	while records.size()>RECEIPT_LIMIT:records.pop_front()
	state["receipts"]=records;state["xp"]=int(state.get("xp",0))+xp;state["battles"]=int(state.get("battles",0))+1
	actor["tactics_experience"]=state
	return record
