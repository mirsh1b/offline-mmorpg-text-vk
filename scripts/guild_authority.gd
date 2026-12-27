extends RefCounted
## Deputy is a tenure-bound delegated office, not a second leader or a
## career rank. Absence of all fields means the historical no-deputy state.
const MAX_REVISION:int=2147483647
const KEYS=["deputy_id","deputy_joined_at","deputy_revision","deputy_updated_at"]
const MEMBER_RANKS=["officer","veteran","member","recruit"]

static func _minute(v:Variant)->bool:
	return (v is int or v is float) and is_finite(float(v)) and float(v)>=0.0

static func member(g:Dictionary,a:Dictionary)->bool:
	return not g.is_empty() and not a.is_empty() and g.get("members",[]) is Array and a.get("guild_id")==g.get("id") and a.get("id") in g["members"]

static func is_leader(g:Dictionary,a:Dictionary)->bool:
	return member(g,a) and a.get("id")==g.get("leader_id") and a.get("guild_rank")=="leader"

static func state(g:Dictionary)->Dictionary:
	return {"id":g.get("deputy_id",""),"joined_at":g.get("deputy_joined_at",-1.0),"revision":g.get("deputy_revision",0),"updated_at":g.get("deputy_updated_at",-1.0)}

static func valid_snapshot(v:Variant)->bool:
	return v is Dictionary and v.size()==4 and v.get("id") is String and not v["id"].is_empty() and v.get("revision") is int and int(v["revision"])>0 and int(v["revision"])<MAX_REVISION and _minute(v.get("joined_at")) and _minute(v.get("updated_at")) and float(v["joined_at"])<=float(v["updated_at"])

static func is_deputy(g:Dictionary,a:Dictionary)->bool:
	var v:Dictionary=state(g)
	return member(g,a) and valid_snapshot(v) and a.get("id")==v["id"] and a.get("id")!=g.get("leader_id") and a.get("guild_rank") in MEMBER_RANKS and a.get("guild_joined_at")==v["joined_at"]

static func operational(g:Dictionary,a:Dictionary)->bool:
	return is_leader(g,a) or is_deputy(g,a)

static func eligible(g:Dictionary,a:Dictionary,now:float)->bool:
	return member(g,a) and a.get("id")!=g.get("leader_id") and a.get("guild_rank") in MEMBER_RANKS and _minute(a.get("guild_joined_at")) and float(a["guild_joined_at"])<=now

static func can_appoint(g:Dictionary)->bool:
	var v:Dictionary=state(g)
	if not v["revision"] is int or int(v["revision"])<0 or int(v["revision"])>=MAX_REVISION:return false
	return int(v["revision"])+(1 if str(v["id"]).is_empty() else 2)<MAX_REVISION

static func appoint(g:Dictionary,a:Dictionary,now:float)->void:
	g["deputy_id"]=a["id"];g["deputy_joined_at"]=a["guild_joined_at"]
	g["deputy_revision"]=int(g.get("deputy_revision",0))+1;g["deputy_updated_at"]=now

static func clear(g:Dictionary,now:float)->bool:
	if str(g.get("deputy_id","")).is_empty():return false
	g["deputy_id"]="";g["deputy_joined_at"]=-1.0
	g["deputy_revision"]=int(g.get("deputy_revision",0))+1;g["deputy_updated_at"]=now
	return true

static func valid_state(g:Dictionary,actors:Dictionary,clock:Variant)->bool:
	var present:int=0
	for key in KEYS:
		if g.has(key):present+=1
	if present==0:return true
	if present!=KEYS.size() or not _minute(clock):return false
	var v:Dictionary=state(g)
	if not v["id"] is String or not v["revision"] is int or int(v["revision"])<1 or int(v["revision"])>MAX_REVISION or not _minute(v["updated_at"]) or float(v["updated_at"])>float(clock):return false
	if v["id"].is_empty():
		return (v["joined_at"] is int or v["joined_at"] is float) and float(v["joined_at"])==-1.0
	if not valid_snapshot(v) or not actors.has(v["id"]):return false
	return is_deputy(g,actors[v["id"]])

static func frozen_valid(g:Dictionary,v:Variant,started_at:Variant)->bool:
	# A legally reserved fight retains the exact authorization snapshot.
	# Current role may be revoked/replaced at a later actual boundary.
	if not valid_snapshot(v) or not _minute(started_at) or float(v["updated_at"])>float(started_at):return false
	var now:Dictionary=state(g)
	if not now.get("revision") is int or int(now["revision"])<int(v["revision"]):return false
	if int(now["revision"])==int(v["revision"]):return now==v
	return _minute(now["updated_at"]) and float(now["updated_at"])>=float(started_at)
