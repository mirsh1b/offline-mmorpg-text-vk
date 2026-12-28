extends RefCounted
## Pure sealed shared-battle contract. Offer alone is not authority: only
## actual affirmative human decisions and the exact domain-prepared combat
## request may become a canonical reservation. Never a replacement for the
## mode's ordinary eligibility, energy, locks, worker or reward settlement.
const Worker=preload("res://scripts/activity_combat_worker.gd")
const KEY="coop_battle"
const KINDS=["party_dungeon","guild_raid","guild_war","guild_mass_war","arena"]
static func hex(v:Variant,n:int)->bool:
	if not v is String or v.length()!=n:return false
	for c in v:
		if not c in "0123456789abcdef":return false
	return true
static func peer(id:Variant)->bool:return id is String and id.begins_with("peer_") and hex(id.trim_prefix("peer_"),32)
static func human_ids(ids:Array)->Array:
	var out:Array=[]
	for id in ids:
		if id=="player" or peer(id):out.append(id)
	return out
static func ids(rows:Array)->Array:
	var out:Array=[]
	for row in rows:
		if not row is Dictionary or not row.get("id") is String or row["id"] in out:return []
		out.append(row["id"])
	return out
static func _scope_valid(v:Variant)->bool:
	return v is Dictionary and v.size()==4 and v.get("guild_id") is String and v.get("party_id") is String and v.get("guild_joined_ms") is int and int(v["guild_joined_ms"])>=0 and v.get("party_tenure") is int and int(v["party_tenure"])>=0 and (str(v["party_id"]).is_empty() or int(v["party_tenure"])>0)
static func actor_scope(a:Dictionary)->Dictionary:
	var guild:String=str(a.get("guild_id",""))
	return {"guild_id":guild,"party_id":str(a.get("party_id","")),"guild_joined_ms":0 if guild.is_empty() else roundi(float(a.get("guild_joined_at",0.0))*60000.0),"party_tenure":int(a.get("party_tenure",0))}
static func options(v:Dictionary)->Dictionary:
	return {"controlled_ids":v.get("controlled_ids",[]),"detailed":v.get("detailed",true),"rule":v.get("rule","normal"),"starting_hp":v.get("starting_hp",[])}
static func plan_digest(ctx:Dictionary,left:Array,right:Array,costs:Dictionary,opts:Dictionary)->String:
	var c:Dictionary=ctx.duplicate(true);c.erase(KEY)
	# Waiting for real assent may advance world time. Actual booking captures
	# new rollback bookkeeping; the target and actual combat request must match.
	c.erase("started_at")
	for k in ["rollback_party_last_active","rollback_pending_activity_present","rollback_pending_activity","rollback_guilds"]:c.erase(k)
	return Worker.digest({"context":c,"left":left,"right":right,"costs":costs,"options":options(opts)})
static func offer_digest(offer_id:String,world:String,kind:String,actor:String,plan_hash:String,expires_ms:int,humans:Array,scopes:Dictionary)->String:
	return Worker.digest({"offer_id":offer_id,"world":world,"kind":kind,"actor":actor,"plan_digest":plan_hash,"expires_ms":expires_ms,"humans":humans,"scopes":scopes})
static func seal(core:Dictionary,decisions:Dictionary,booked_ms:int)->Dictionary:
	var v:Dictionary=core.duplicate(true);v["version"]=1;v["decisions"]=decisions.duplicate(true);v["booked_ms"]=booked_ms
	v["seal"]=Worker.digest(v);return v
static func valid_bound(kind:String,ctx:Dictionary,left:Array,right:Array,real_ids:Array,passive:Array,costs:Dictionary,opts:Dictionary,start_ms:int)->bool:
	var v:Variant=ctx.get(KEY)
	if not v is Dictionary or v.size()!=13 or v.get("version")!=1 or not kind in KINDS or ctx.get("kind")!=kind or v.get("kind")!=kind or ctx.get("actor_id")!=v.get("actor") or not hex(v.get("offer_id"),32) or not v.get("world") is String or v["world"].is_empty() or not hex(v.get("plan_digest"),64) or not hex(v.get("offer_digest"),64) or not hex(v.get("seal"),64):return false
	if not v.get("expires_ms") is int or not v.get("booked_ms") is int or v["booked_ms"]!=start_ms or start_ms<0 or int(v["expires_ms"])<start_ms:return false
	if not passive.is_empty() or not opts.get("controlled_ids",[]) is Array or ctx.has("tournament") or ctx.has("tournament_joined_ms") or ctx.has("tactic_plan") or ctx.has("tactic_seal"):return false
	var l:Array=ids(left);var r:Array=ids(right)
	if l.size()!=left.size() or r.size()!=right.size() or l.is_empty() or r.is_empty() or not v.get("actor") in l:return false
	var both:Array=l+r;var actual:Array=[]
	for id in both:
		if both.count(id)!=1:return false
		if id in real_ids:actual.append(id)
	if actual!=real_ids:return false
	var humans:Array=human_ids(real_ids);var has_peer:bool=false
	for id in humans:
		if peer(id):has_peer=true
	if not has_peer or not v.get("actor") in humans or v.get("humans")!=humans or not v.get("scopes") is Dictionary or v["scopes"].size()!=humans.size() or not v.get("decisions") is Dictionary or v["decisions"].size()!=humans.size():return false
	if not options(opts)["controlled_ids"].is_empty() and options(opts)["controlled_ids"]!=humans:return false
	for id in humans:
		if not _scope_valid(v["scopes"].get(id)):return false
		var d:Variant=v["decisions"].get(id)
		if not d is Dictionary or d.size()!=2 or d.get("accept")!=true or not d.get("request_seq") is int or (int(d["request_seq"])!=0 if id=="player" else int(d["request_seq"])<1):return false
	if v["plan_digest"]!=plan_digest(ctx,left,right,costs,opts) or v["offer_digest"]!=offer_digest(v["offer_id"],v["world"],kind,v["actor"],v["plan_digest"],v["expires_ms"],humans,v["scopes"]):return false
	var copy:Dictionary=v.duplicate(true);copy.erase("seal")
	return v["seal"]==Worker.digest(copy)
static func valid_job(j:Dictionary)->bool:
	if not j.get("context") is Dictionary or not j.get("left") is Array or not j.get("right") is Array or not j.get("real_ids") is Array or not j.get("passive_ids",[]) is Array or not j.get("costs") is Dictionary or not j.get("options") is Dictionary or not j.get("start_ms") is int or j.get("legacy",true) or not j.get("manual") is bool or j["manual"]!=(not j["options"].get("controlled_ids",[]).is_empty()):return false
	return valid_bound(str(j.get("kind","")),j["context"],j["left"],j["right"],j["real_ids"],j.get("passive_ids",[]),j["costs"],j["options"],j["start_ms"])
static func binding(j:Dictionary,aid:String)->Dictionary:
	if not valid_job(j):return {}
	var v:Dictionary=j["context"][KEY]
	if not peer(aid) or not aid in v["humans"]:return {}
	return {"actor_id":aid,"request_seq":v["decisions"][aid]["request_seq"],"kind":j["kind"],"battle_seal":v["seal"]}
static func completed_link(v:Dictionary,kind:String)->Dictionary:
	# Ring and each actual participant's stored receipt share this exact
	# nonsecret authority summary. No raw roster gear, recovery token or RNG.
	if not v.get("actor") is String or not v.get("humans") is Array:return {}
	var seqs:Dictionary={}
	for id in v["humans"]:seqs[id]=v.get("decisions",{}).get(id,{}).get("request_seq",-1)
	return {"offer_id":v.get("offer_id",""),"seal":v.get("seal",""),"initiator_id":v["actor"],"kind":kind,"humans":v["humans"].duplicate(),"request_seqs":seqs}
static func valid_completed_link(v:Variant,kind:String)->bool:
	if not v is Dictionary or v.size()!=6 or not hex(v.get("offer_id"),32) or not hex(v.get("seal"),64) or v.get("kind")!=kind or not kind in KINDS or not v.get("humans") is Array or not v.get("request_seqs") is Dictionary:return false
	var hs:Array=v["humans"]
	if hs.is_empty() or hs.size()>2 or human_ids(hs)!=hs or not v.get("initiator_id") in hs or v["request_seqs"].size()!=hs.size():return false
	var seen:Dictionary={};var has_peer:bool=false
	for id in hs:
		if seen.has(id) or not v["request_seqs"].get(id) is int:return false
		seen[id]=true
		if id=="player" and int(v["request_seqs"][id])!=0:return false
		if peer(id):
			has_peer=true
			if int(v["request_seqs"][id])<1:return false
	return has_peer
static func validate_loaded(activity:Dictionary,actors:Dictionary,accounts:Dictionary,world:String)->bool:
	for row in activity.get("receipts",[]):
		if not row is Dictionary:return false
		if not row.has(KEY):continue
		var link:Dictionary=row[KEY] if row[KEY] is Dictionary else {}
		if not valid_completed_link(link,str(row.get("kind",""))):return false
		for aid in link["humans"]:
			if not actors.has(aid) or (aid!="player" and not accounts.has(aid)):return false
	for j in activity.get("jobs",{}).values():
		if not j is Dictionary or not j.get("context") is Dictionary:return false
		if not j["context"].has(KEY):continue
		if not valid_job(j):return false
		var seal:Dictionary=j["context"][KEY]
		if seal["world"]!=world:return false
		for aid in seal["humans"]:
			if not actors.has(aid) or seal["scopes"][aid]!=actor_scope(actors[aid]):return false
			if aid!="player":
				if not accounts.has(aid) or accounts[aid].get("jobs",{}).get(j["id"])!=binding(j,aid):return false
	return true
