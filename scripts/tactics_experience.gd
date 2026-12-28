extends RefCounted
## Pure sealed command provenance and experience projection. Does not read
## equipment, currency, donations, character level, stats or combat RNG.
const Authority=preload("res://scripts/guild_authority.gd")
const SharedAuthority=preload("res://scripts/coop_tactic_authority.gd")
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

static func profile(actor:Dictionary)->Dictionary:
	var identity:String=str(actor.get("id",""))+"|"+str(actor.get("nick",actor.get("name","")))
	var hash_bytes:PackedByteArray=("rubezh/tactics/v1/"+identity).sha256_buffer()
	var quality:float=float(hash_bytes.decode_u16(0))/65535.0
	var tempo:float=float(hash_bytes.decode_u16(10))/65535.0
	return {"skill":quality,"decision_speed":tempo,
		"skill_label":"Опытный тактик" if quality>=0.72 else ("Непостоянные решения" if quality<0.30 else "Уверенные решения"),
		"decision_label":"Быстрый анализ" if tempo>=0.72 else ("Ограниченный анализ" if tempo<0.30 else "Размеренный анализ")}

static func threshold(level:int,scale:float=XP_SCALE,exponent:float=XP_EXPONENT)->int:
	return roundi(scale*pow(float(clampi(level,1,MAX_LEVEL)-1),exponent))

static func view(actor:Dictionary)->Dictionary:
	var state:Dictionary=actor.get("tactics_experience",{}) if actor.get("tactics_experience",{}) is Dictionary else {}
	var xp:int=clampi(int(state.get("xp",0)),0,MAX_XP)
	var level:int=1
	while level<MAX_LEVEL and xp>=threshold(level+1):level+=1
	return {"level":level,"xp":xp,"next_xp":MAX_XP if level>=MAX_LEVEL else threshold(level+1),"since_level":xp-threshold(level),"level_span":threshold(level+1)-threshold(level),"qualified_battles":int(state.get("battles",0)),"recent":state.get("receipts",[]).duplicate(true)}

static func _ids(rows:Array)->Array:
	var ids:Array=[]
	for row in rows:
		if not row is Dictionary or not row.get("id") is String:return []
		ids.append(row["id"])
	return ids

static func binding(context:Dictionary,left:Array,right:Array,manual:bool)->String:
	# Booking clock and cooldown rollback are transaction metadata. The existing
	# stable encounter nonce prevents reusing the same consent in a later battle.
	# not preparation choices. Snapshot every immutable combat input, target,
	# exact ordered team and selected manual mode. Changed gear/rosters invalidate.
	var fields:Dictionary={}
	for k in ["kind","nonce","guild_id","actor_id","raid_id","enemy_guild_id","left_ids","right_ids","reserved_energy","loot_policy","mass_mode"]:
		if context.has(k):fields[k]=context[k]
	return digest([fields,left,right,manual])

static func seal(context:Dictionary,left:Array,right:Array,manual:bool,issuer:String,mode:String,revision:int,consents:Dictionary,profile:Dictionary,authorization:Dictionary={})->Dictionary:
	if mode=="human":authorization={"source":"human_explicit","guild_id":context.get("guild_id",""),"authorized_by":issuer}
	var plan:Dictionary={"version":VERSION,"binding":binding(context,left,right,manual),"snapshot":digest([left,right]),"left_ids":_ids(left),"right_ids":_ids(right),"issuer_id":issuer,"mode":mode,"revision":revision,"consents":consents.duplicate(true),"profile":profile.duplicate(true),"manual":manual,"authorization":authorization.duplicate(true)}
	plan["seal"]=digest(plan)
	return plan

static func valid(plan:Variant,left:Array,right:Array)->bool:
	if not plan is Dictionary:return false
	if plan.is_empty():return true
	var fields:Array=["version","binding","snapshot","left_ids","right_ids","issuer_id","mode","revision","consents","profile","manual","authorization","seal"]
	if plan.size()!=fields.size():return false
	for field in fields:
		if not plan.has(field):return false
	if not plan.get("authorization") is Dictionary or not plan.get("mode") is String or not plan.get("left_ids") is Array or not plan.get("right_ids") is Array:return false
	if plan.get("version")!=VERSION or not plan.get("seal") is String or not plan.get("binding") is String or not plan.get("manual") is bool:return false
	if not plan.get("issuer_id") is String or not plan.get("revision") is int or not plan.get("consents") is Dictionary or not plan.get("profile") is Dictionary:return false
	var body:Dictionary=plan.duplicate(true);body.erase("seal")
	if digest(body)!=plan["seal"] or plan.get("snapshot")!=digest([left,right]) or plan.get("left_ids")!=_ids(left) or plan.get("right_ids")!=_ids(right):return false
	var ids:Array=plan["left_ids"];var auth:Dictionary=plan["authorization"]
	if not auth.get("guild_id") is String or str(auth["guild_id"]).is_empty() or not auth.get("authorized_by") is String or not auth["authorized_by"] in ids:return false
	if ids.size()<2 or not plan["issuer_id"] in ids:return false
	if plan["mode"]=="human":
		if plan["issuer_id"]!="player" or not plan["manual"] or plan["consents"]!={"player":true} or not plan["profile"].is_empty() or auth.size()!=3 or auth.get("source")!="human_explicit" or auth["authorized_by"]!="player" or int(plan["revision"])!=0:return false
	elif plan["mode"]=="npc":
		if plan["issuer_id"]=="player" or int(plan["revision"])<1 or plan["consents"].size()!=ids.size() or plan["consents"].get(plan["issuer_id"])!=true:return false
		for id in ids:
			if not plan["consents"].get(id) is bool:return false
		if plan["consents"].values().count(true)<2:return false
		if not auth.get("appointment") is Dictionary:return false
		var appointment:Dictionary=auth["appointment"]
		if appointment.get("npc_id")!=plan["issuer_id"] or not appointment.get("leader_id") is String or str(appointment["leader_id"]).is_empty() or appointment.get("revision")!=plan["revision"]:return false
		if auth.get("source") in SharedAuthority.SOURCES:
			if not SharedAuthority.valid_shape(auth,ids,plan["right_ids"],plan["issuer_id"],bool(plan["manual"])):return false
			for id in auth["shared_humans"]:
				if id in ids and plan["consents"].get(id)!=true:return false
		else:
			var deputy:bool=auth.has("deputy")
			if deputy:
				var delegated:Variant=auth["deputy"]
				if auth.size()!=5 or not auth.get("source") in ["player_deputy_confirmation","npc_deputy"] or (auth["source"]=="player_deputy_confirmation")!=(auth["authorized_by"]=="player") or not Authority.valid_snapshot(delegated) or delegated["id"]!=auth["authorized_by"] or appointment["leader_id"]==auth["authorized_by"]:return false
			elif auth.size()!=4 or not auth.get("source") in ["player_confirmation","npc_leader"] or (auth["source"]=="player_confirmation")!=(auth["authorized_by"]=="player") or appointment["leader_id"]!=auth["authorized_by"]:return false
			for k in ["joined_at","time","accepted_at"]:
				if not (appointment.get(k) is float or appointment.get(k) is int) or not is_finite(float(appointment[k])):return false
			if float(appointment["accepted_at"])<float(appointment["time"]):return false
			if appointment.has("deputy_authority"):
				var issuing:Variant=appointment["deputy_authority"]
				if not Authority.valid_snapshot(issuing) or issuing["id"] in [appointment["npc_id"],appointment["leader_id"]] or float(issuing["updated_at"])>float(appointment["time"]):return false
			# An NPC manager cannot accept on behalf of the actual player.
			if "player" in ids and plan["consents"]["player"]!=(auth["source"] in ["player_confirmation","player_deputy_confirmation"] and not plan["manual"]):return false
		var commander:Dictionary=left[ids.find(plan["issuer_id"])]
		if plan["profile"]!=profile(commander):return false
	else:return false
	return true

static func has_tournament_metadata(value:Dictionary)->bool:
	return value.has("tournament") or value.has("tournament_joined_ms") or value.has("tournament_enemy_ids")

static func has_tactical_metadata(value:Dictionary)->bool:
	for key in ["tactic_plan","tactic_seal","tactic_events","tactic_ended_by","tactic_disabled","tactic_command","tactics_receipt","tactics"]:
		if value.has(key):return true
	return false

static func has_mode_metadata(value:Dictionary)->bool:
	return has_tournament_metadata(value) or has_tactical_metadata(value)

static func valid_mode_context(kind:String,context:Dictionary,manual:bool,legacy:bool,controlled:Variant=[])->bool:
	# Caller-only parameter keys must never be persisted in an engine context.
	# Presence matters even for null/empty values; a hybrid cannot silently
	# fall back to ordinary AI or the legacy path.
	if context.has("tournament_enemy_ids") or context.has("tactic_seal"):return false
	if has_tournament_metadata(context):
		if not kind in ["guild_war","guild_mass_war"] or context.get("kind")!=kind or manual or legacy or not controlled is Array or not controlled.is_empty() or context.has("manual") or context.has("controlled_ids") or has_tactical_metadata(context):return false
		var tag:Variant=context.get("tournament")
		var joins:Variant=context.get("tournament_joined_ms")
		if not tag is Dictionary or tag.size()!=2 or not tag.get("epoch") is String or str(tag["epoch"]).is_empty() or not tag.get("match_id") is String or str(tag["match_id"]).is_empty() or not joins is Dictionary:return false
		var left:Variant=context.get("left_ids");var right:Variant=context.get("right_ids")
		var size:int=30 if kind=="guild_mass_war" else 5
		if not left is Array or not right is Array or left.size()!=size or right.size()!=size or joins.size()!=size*2:return false
		var seen:Dictionary={}
		for id in left+right:
			if not id is String or str(id).is_empty() or seen.has(id) or not joins.get(id) is int or int(joins[id])<0:return false
			seen[id]=true
		return true
	for key in ["tactic_events","tactic_ended_by","tactic_disabled","tactic_command","tactics_receipt","tactics"]:
		if context.has(key):return false
	if context.has("tactic_plan"):
		return kind in ["guild_raid","guild_war","guild_mass_war"] and not legacy and context["tactic_plan"] is Dictionary and not context["tactic_plan"].is_empty()
	return true

static func valid_session_metadata(plan:Dictionary,session:Dictionary)->bool:
	# Actual unsealed Combat never emits top-level command provenance. For
	# sealed ordinary sessions only the fields generated by Combat are legal.
	if plan.is_empty():return not has_mode_metadata(session)
	if has_tournament_metadata(session) or session.get("tactic_plan")!=plan or not session.get("tactic_events") is Array:return false
	for key in ["tactic_seal","tactic_command","tactics_receipt","tactics"]:
		if session.has(key):return false
	if session.has("tactic_disabled") or session.has("tactic_ended_by"):
		return session.get("tactic_disabled")==true and session.get("tactic_ended_by") in ["auto","timeout"]
	return true

static func valid_result_metadata(plan:Dictionary,result:Dictionary)->bool:
	if plan.is_empty():return not has_mode_metadata(result)
	if has_tournament_metadata(result) or result.get("tactic_seal")!=plan.get("seal") or not result.get("tactic_events") is Array or not result.get("tactic_ended_by") in ["","auto","timeout"]:return false
	for key in ["tactic_plan","tactic_disabled","tactic_command","tactics_receipt","tactics"]:
		if result.has(key):return false
	return true

static func valid_legacy_manual(context:Dictionary,session:Dictionary)->bool:
	# No older source had a tournament or tactical XP contract. Preserve
	# the actual old combat without inventing retrospective provenance.
	return not has_mode_metadata(context) and not has_mode_metadata(session)

static func valid_bound(plan:Variant,context:Dictionary,left:Array,right:Array,manual:bool)->bool:
	if not valid(plan,left,right):return false
	if plan.is_empty():return true
	if has_tournament_metadata(context):return false
	if not context.get("nonce") is String or str(context["nonce"]).is_empty() or not context.get("kind") in ["guild_raid","guild_war","guild_mass_war"] or context.get("left_ids")!=_ids(left) or context.get("right_ids")!=_ids(right):return false
	if context.get("guild_id")!=plan["authorization"]["guild_id"] or context.get("actor_id")!=plan["authorization"]["authorized_by"]:return false
	if context["kind"]=="guild_raid":
		if not context.get("raid_id") is int or context["right_ids"]!=["raid_%d"%context["raid_id"]]:return false
	elif not context.get("enemy_guild_id") is String or str(context["enemy_guild_id"]).is_empty() or context["enemy_guild_id"]==context["guild_id"]:return false
	if plan["mode"]=="npc":
		var auth:Dictionary=plan["authorization"]
		if auth.get("source") in SharedAuthority.SOURCES and not SharedAuthority.valid_structural_booked_link(plan,context):return false
		if context.has("started_at") and float(auth["appointment"]["accepted_at"])>float(context["started_at"]):return false
		if auth.has("deputy") or auth["appointment"].has("deputy_authority"):
			if not (context.get("started_at") is int or context.get("started_at") is float) or not is_finite(float(context["started_at"])):return false
			if auth.has("deputy") and float(auth["deputy"]["updated_at"])>float(context["started_at"]):return false
			if auth["appointment"].has("deputy_authority") and float(auth["appointment"]["deputy_authority"]["updated_at"])>float(context["started_at"]):return false
	return plan["manual"]==manual and plan["binding"]==binding(context,left,right,manual)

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
		if not e.get("options") is int or int(e["options"])<1 or not e.get("target_max_hp") is int or int(e["target_max_hp"])<1:return false
		for k in ["damage","healing","shield_granted","control"]:
			if not e.get(k) is int or int(e[k])<0:return false
	return true

static func qualified(plan:Dictionary,result:Dictionary)->Dictionary:
	if plan.is_empty() or bool(result.get("forfeit",false)) or not valid_evidence(plan,result.get("tactic_events",[])):return {}
	var rows:Dictionary=result.get("contributions",{})
	var issuer:Dictionary=rows.get(plan["issuer_id"],{})
	if int(issuer.get("actions",0))<2 or int(issuer.get("damage",0))+int(issuer.get("healing",0))+int(issuer.get("cc_applied",0))<=0:return {}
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
		if int(e["options"])<2 or (e["skill"]==e["ordinary_skill"] and e["target"]==e["ordinary_target"]):continue
		var r:Dictionary=rows.get(e["fighter"],{})
		if int(r.get("actions",0))<1:continue
		var score:int=int(e["damage"])+int(e["healing"])
		# Grants are recorded but not credited without per-cast absorption provenance.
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

# Read-only diagnostic of the exact accepted result. This explicitly
# separates actual issuer provenance from qualification for experience.
static func diagnostics(plan:Dictionary,result:Dictionary)->Dictionary:
	var rows:Dictionary=result.get("contributions",{})
	var events:Array=result.get("tactic_events",[]) if result.get("tactic_events",[]) is Array else []
	var issuer:Dictionary=rows.get(plan.get("issuer_id",""),{})
	var d:Dictionary={"executed_count":events.size(),"matching_count":0,"single_option_count":0,"ineffective_count":0,"duplicate_count":0,"eligible_count":0,"issuer_actions":int(issuer.get("actions",0)),"contributors":0,"opposition_damage":0,"opposition_min":maxi(1,ceili(0.08*float(result.get("a_max_hp",0)))),"ended_by":str(result.get("tactic_ended_by","")),"qualification":"no_plan"}
	if plan.is_empty():return d
	if not valid_evidence(plan,events):d["qualification"]="invalid_evidence";return d
	for id in plan["right_ids"]:d["opposition_damage"]+=int(rows.get(id,{}).get("damage",0))
	for id in plan["left_ids"]:
		var r:Dictionary=rows.get(id,{})
		if int(r.get("actions",0))>0 and (int(r.get("damage",0))+int(r.get("healing",0))>0 or int(r.get("cc_applied",0))>0):d["contributors"]+=1
	var distinct:Dictionary={}
	for e in events:
		if int(e["options"])<2:d["single_option_count"]+=1;continue
		if e["skill"]==e["ordinary_skill"] and e["target"]==e["ordinary_target"]:d["matching_count"]+=1;continue
		var r:Dictionary=rows.get(e["fighter"],{})
		var score:int=int(e["damage"])+int(e["healing"])
		if int(r.get("actions",0))<1 or (score<maxi(1,ceili(float(e["target_max_hp"])*0.01)) and int(e["control"])==0):
			d["ineffective_count"]+=1;continue
		var key:String=digest([e["fighter"],e["target"],e["skill"]])
		if distinct.has(key):d["duplicate_count"]+=1;continue
		distinct[key]=true;d["eligible_count"]+=1
	if bool(result.get("forfeit",false)):d["qualification"]="forfeit"
	elif int(d["issuer_actions"])<2 or int(issuer.get("damage",0))+int(issuer.get("healing",0))+int(issuer.get("cc_applied",0))<=0:d["qualification"]="inactive_issuer"
	elif int(d["contributors"])<2 or int(d["opposition_damage"])<int(d["opposition_min"]):d["qualification"]="weak_or_passive"
	elif int(d["eligible_count"])==0:d["qualification"]="no_effective_distinct_choice"
	else:d["qualification"]="qualified"
	return d

# Pure arithmetic helper; does not award XP or mutate input rows.
static func trim_awards(rows:Array,limit:int)->Array:
	var awards:Array=[];var remaining:int=maxi(0,limit)
	for original in rows:
		if remaining<=0:break
		var row:Dictionary=original.duplicate(true)
		row["xp"]=mini(remaining,int(row["xp"]));remaining-=row["xp"];awards.append(row)
	return awards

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
	var awards:Array=trim_awards(qualified_battle["awards"],xp)
	var record:Dictionary={"id":receipt,"time":ended_min,"target_key":target_key,"seal":plan["seal"],"source":plan["mode"],"issuer_id":actor["id"],"result_digest":digest(result),"xp":xp,"awards":awards}
	records.append(record)
	while records.size()>RECEIPT_LIMIT:records.pop_front()
	state["receipts"]=records;state["xp"]=int(state.get("xp",0))+xp;state["battles"]=int(state.get("battles",0))+1
	actor["tactics_experience"]=state
	return record

static func valid_state(actor:Dictionary)->bool:
	var v:Variant=actor.get("tactics_experience",{})
	if not v is Dictionary:return false
	if v.is_empty():return true
	if not v.get("xp") is int or not v.get("battles") is int or not v.get("receipts") is Array:return false
	var xp:int=v["xp"];var battles:int=v["battles"];var records:Array=v["receipts"]
	if xp<1 or xp>MAX_XP or battles<1 or battles>xp or records.size()!=mini(battles,RECEIPT_LIMIT):return false
	var seen:Dictionary={};var total:int=0;var last:float=-INF
	for r in records:
		if not r is Dictionary or not r.get("id") is String or str(r["id"]).is_empty() or seen.has(r["id"]):return false
		if r.get("issuer_id")!=actor.get("id") or not r.get("source") in ["npc","human"] or ((r["source"]=="human")!=(actor.get("id")=="player")):return false
		if not r.get("seal") is String or str(r["seal"]).length()!=64 or not r.get("result_digest") is String or str(r["result_digest"]).length()!=64 or not r.get("target_key") is String:return false
		if not (r.get("time") is float or r.get("time") is int) or not is_finite(float(r["time"])) or float(r["time"])<0.0 or float(r["time"])<last:return false
		if not r.get("xp") is int or int(r["xp"])<1 or int(r["xp"])>BATTLE_CAP or not r.get("awards") is Array:return false
		var sum:int=0;var rounds:Dictionary={}
		for e in r["awards"]:
			if not e is Dictionary or not e.get("round") is int or rounds.has(e["round"]) or not e.get("fighter") is String or not e.get("target") is String or not e.get("skill") in ["basic","primary","utility"] or not e.get("xp") is int or not int(e["xp"]) in [1,2,3]:return false
			rounds[e["round"]]=true;sum+=int(e["xp"])
		if sum!=int(r["xp"]):return false
		last=float(r["time"]);seen[r["id"]]=true;total+=sum
	var evicted:int=battles-records.size();var historical:int=xp-total
	return historical>=evicted and historical<=evicted*BATTLE_CAP

static func valid_receipt_links(actors:Array,activity:Variant)->bool:
	if not activity is Dictionary:return false
	var ring:Variant=activity.get("receipts",[])
	if not ring is Array:return false
	var by_id:Dictionary={};var by_actor:Dictionary={};var seen:Dictionary={}
	for a in actors:
		var id:String=str(a.get("id",""))
		if not id.is_empty():by_actor[id]=a
	for r in ring:
		if not r is Dictionary or not r.get("id") is String or not r.get("end_ms") is int:return false
		by_id[r["id"]]=r
	var oldest:int=int(ring[0]["end_ms"]) if not ring.is_empty() else 0
	for a in actors:
		for r in a.get("tactics_experience",{}).get("receipts",[]):
			if seen.has(r["id"]):return false
			seen[r["id"]]=true
			var stamp:int=roundi(float(r["time"])*60000.0)
			var existing:Dictionary=by_id.get(r["id"],{})
			if existing.is_empty():
				if ring.size()<1024 or stamp>oldest:return false
			else:
				if existing.get("digest")!=r["result_digest"] or existing["end_ms"]!=stamp:return false
				var t:Variant=existing.get("tactics")
				if not t is Dictionary or t.get("issuer_id")!=r["issuer_id"] or t.get("seal")!=r["seal"] or t.get("source")!=r["source"] or t.get("xp")!=r["xp"] or t.get("target_key")!=r["target_key"] or t.get("reason")!="earned":return false
	# Reverse link: a recent credited canonical receipt cannot disappear from
	# the issuer's portfolio. Only an explicitly pruned old actor row may be
	# absent from their shorter ring.
	for r in ring:
		if not r.has("tactics"):continue
		var t:Variant=r["tactics"]
		if not t is Dictionary or not by_actor.has(t.get("issuer_id","")) or not t.get("xp") is int:return false
		if int(t["xp"])==0:continue
		if seen.has(r["id"]):continue
		var holder:Dictionary=by_actor[t["issuer_id"]].get("tactics_experience",{})
		var recent:Array=holder.get("receipts",[])
		if int(holder.get("battles",0))<=RECEIPT_LIMIT or recent.size()!=RECEIPT_LIMIT or int(r["end_ms"])>=roundi(float(recent[0]["time"])*60000.0):return false
	return true
