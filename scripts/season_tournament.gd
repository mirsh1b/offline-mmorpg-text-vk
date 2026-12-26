extends RefCounted
## Pure, serializable bracket. No combat simulation or payouts here.
## Only the Game adapter may attach a canonical scheduler job and receipt.
const DAY_MS=86400000
const DAYS=30
const VERSION=1
const MODES={"guild_war":5,"guild_mass_war":30}
const MAX_ENTRIES=40
const LIMIT=24
const TERMINAL=["settled","void"]
const Worker=preload("res://scripts/activity_combat_worker.gd")

static func fresh()->Dictionary:
	return {"version":VERSION,"cycles":[]}

static func epoch(index:int,start_ms:int)->String:
	return "season30:%d:%d"%[index,start_ms]

static func cycle(index:int,start_ms:int)->Dictionary:
	var modes:Dictionary={}
	for kind in MODES:
		modes[kind]={"entries":{},"closed":false,"seeded":[],"rounds":[],"champion":""}
	return {"id":epoch(index,start_ms),"index":index,"start_ms":start_ms,"end_ms":start_ms+DAYS*DAY_MS,"modes":modes}

static func find_cycle(state:Dictionary,id:String)->Dictionary:
	for c in state.get("cycles",[]):
		if c["id"]==id:return c
	return {}

static func active(state:Dictionary,now:int)->Dictionary:
	for c in state.get("cycles",[]):
		if now>=int(c["start_ms"]) and now<int(c["end_ms"]):return c
	return {}

static func pending(c:Dictionary)->bool:
	for board in c["modes"].values():
		for round_rows in board["rounds"]:
			for match_row in round_rows:
				if match_row["status"]=="running":return true
	return false

static func ensure_cycle(state:Dictionary,index:int,start_ms:int)->Dictionary:
	var existed:=find_cycle(state,epoch(index,start_ms))
	if not existed.is_empty():return existed
	var c:=cycle(index,start_ms)
	state["cycles"].append(c)
	while state["cycles"].size()>LIMIT:
		if pending(state["cycles"][0]):break
		state["cycles"].pop_front()
	return c

static func registration_end(c:Dictionary)->int:return int(c["start_ms"])+7*DAY_MS

static func register(c:Dictionary,kind:String,entry:Dictionary,now:int)->bool:
	if not MODES.has(kind) or now<int(c["start_ms"]) or now>=registration_end(c):return false
	var board:Dictionary=c["modes"][kind]
	var id:String=str(entry.get("guild_id",""))
	if id.is_empty() or board["closed"] or board["entries"].size()>=MAX_ENTRIES or board["entries"].has(id):return false
	board["entries"][id]=entry.duplicate(true)
	return true

static func _seeds(board:Dictionary)->Array:
	var entries:Array=board["entries"].values()
	entries.sort_custom(func(a,b):
		if a["rating"]!=b["rating"]:return int(a["rating"])>int(b["rating"])
		return str(a["guild_id"])<str(b["guild_id"]))
	var cap:int=1
	while cap*2<=mini(32,entries.size()):cap*=2
	var ids:Array=[]
	if cap>=2:
		for i in cap:ids.append(entries[i]["guild_id"])
	return ids

static func _slot(c:Dictionary,kind:String,r:int,n:int,guild_ids:Array)->Dictionary:
	var opens:int=int(c["start_ms"])+(8+4*r)*DAY_MS
	return {"id":"%s:%s:%d:%d"%[c["id"],kind,r,n],"guild_ids":guild_ids,"open_ms":opens,"close_ms":opens+3*DAY_MS,
		"status":"waiting" if not guild_ids[0].is_empty() and not guild_ids[1].is_empty() else "void","rsvp":{},"job_id":"","context":{},"result":{},"winner":""}

static func _create_round(c:Dictionary,kind:String,board:Dictionary)->Array:
	var n:int=board["rounds"].size()
	var pairs:Array=[]
	if n==0:
		var seed:Array=board["seeded"]
		for i in int(seed.size()/2):pairs.append([seed[i],seed[seed.size()-i-1]])
	else:
		var prior:Array=board["rounds"][-1]
		for row in prior:
			if not row["status"] in TERMINAL:return []
		for i in int(prior.size()/2):pairs.append([prior[i*2]["winner"],prior[i*2+1]["winner"]])
	var rows:Array=[]
	for i in pairs.size():rows.append(_slot(c,kind,n,i,pairs[i]))
	return rows

static func advance(c:Dictionary,now:int)->void:
	for kind in MODES:
		var board:Dictionary=c["modes"][kind]
		if not board["closed"] and now>=registration_end(c):
			board["closed"]=true
			board["seeded"]=_seeds(board)
		if not board["closed"] or board["seeded"].is_empty():continue
		while true:
			if board["rounds"].is_empty():
				board["rounds"].append(_create_round(c,kind,board))
			var rows:Array=board["rounds"][-1]
			var all_terminal:=true
			for row in rows:
				if row["status"]=="waiting" and now>=int(row["close_ms"]):row["status"]="void"
				if not row["status"] in TERMINAL:all_terminal=false
			if not all_terminal:break
			if rows.size()==1:
				# A final must actually have completed inside this season.
				var final_row:Dictionary=rows[0]
				if final_row["status"]=="settled" and int(final_row["result"].get("end_ms",0))<int(c["end_ms"]):
					board["champion"]=final_row["winner"]
				break
			var new_rows:=_create_round(c,kind,board)
			if new_rows.is_empty():break
			board["rounds"].append(new_rows)

static func match_by_id(c:Dictionary,kind:String,id:String)->Dictionary:
	if not MODES.has(kind):return {}
	for round_rows in c["modes"][kind]["rounds"]:
		for row in round_rows:
			if row["id"]==id:return row
	return {}

static func open_rows(c:Dictionary,kind:String,now:int)->Array:
	var out:Array=[]
	for round_rows in c["modes"][kind]["rounds"]:
		for row in round_rows:
			if row["status"]=="waiting" and now>=int(row["open_ms"]) and now<int(row["close_ms"]):out.append(row)
	return out

static func rsvp(row:Dictionary,guild_id:String,actor_id:String,yes:bool,now:int)->bool:
	# Open registration for a particular bracket fixture well before the battle
	# window. Changing one's mind is allowed until genuine reservation.
	if row.is_empty() or row.get("status")!="waiting" or now>=int(row["close_ms"]) or not guild_id in row["guild_ids"] or actor_id.is_empty():return false
	if not row["rsvp"].has(guild_id):row["rsvp"][guild_id]={}
	row["rsvp"][guild_id][actor_id]={"yes":yes,"at_ms":now}
	return true

static func consented(row:Dictionary,guild_id:String,actor_id:String)->bool:
	return bool(row.get("rsvp",{}).get(guild_id,{}).get(actor_id,{}).get("yes",false))

static func attach(row:Dictionary,job:Dictionary,context:Dictionary)->bool:
	if row["status"]!="waiting" or not job.get("id") is String or job.get("context")!=context:return false
	row["status"]="running";row["job_id"]=job["id"];row["context"]=context.duplicate(true)
	return true

static func settle(row:Dictionary,evidence:Dictionary)->bool:
	if row["status"]=="settled":return row["result"]==evidence
	if row["status"]!="running" or row["job_id"]!=evidence.get("id"):return false
	row["result"]=evidence.duplicate(true);row["status"]="settled"
	row["winner"]="" if evidence["forfeit"] else row["guild_ids"][int(evidence["winner"])]
	return true

static func _valid_entry(e:Variant,id:Variant,actor_ids:Dictionary,start:int,stop:int)->bool:
	return id is String and not id.is_empty() and e is Dictionary and e.get("guild_id")==id and e.get("name") is String and e.get("rating") is int and int(e["rating"])>=0 and e.get("manager_id") is String and actor_ids.has(e["manager_id"]) and e.get("registered_ms") is int and int(e["registered_ms"])>=start and int(e["registered_ms"])<stop

static func _valid_roster(ids:Variant,size:int,actor_ids:Dictionary)->bool:
	if not ids is Array or ids.size()!=size:return false
	var seen:Dictionary={}
	for id in ids:
		if not id is String or not actor_ids.has(id) or seen.has(id):return false
		seen[id]=true
	return true

static func _valid_context(row:Dictionary,c:Dictionary,kind:String,actor_ids:Dictionary)->bool:
	var ctx:Dictionary=row["context"]
	if not (ctx.get("started_at") is int or ctx.get("started_at") is float) or not is_finite(float(ctx["started_at"])):return false
	var started:int=roundi(float(ctx["started_at"])*60000.0)
	if started<int(row["open_ms"]) or started>=int(row["close_ms"]):return false
	if ctx.get("tournament")!={"epoch":c["id"],"match_id":row["id"]} or ctx.get("kind")!=kind or ctx.get("guild_id")!=row["guild_ids"][0] or ctx.get("enemy_guild_id")!=row["guild_ids"][1]:return false
	var size:int=MODES[kind]
	if not _valid_roster(ctx.get("left_ids"),size,actor_ids) or not _valid_roster(ctx.get("right_ids"),size,actor_ids):return false
	if not ctx.get("actor_id") in ctx["left_ids"] or ctx.get("participants")!=ctx["left_ids"]:return false
	for aid in ctx["left_ids"]:
		if aid in ctx["right_ids"] or not consented(row,row["guild_ids"][0],aid) or int(row["rsvp"][row["guild_ids"][0]][aid]["at_ms"])>started:return false
	for aid in ctx["right_ids"]:
		if not consented(row,row["guild_ids"][1],aid) or int(row["rsvp"][row["guild_ids"][1]][aid]["at_ms"])>started:return false
	return true

static func _valid_match(row:Variant,expected:Dictionary,c:Dictionary,kind:String,actor_ids:Dictionary,activity:Dictionary,clock:int,seen_jobs:Dictionary)->bool:
	if not row is Dictionary:return false
	for k in ["id","guild_ids","open_ms","close_ms"]:
		if row.get(k)!=expected[k]:return false
	if not row.get("rsvp") is Dictionary or not row.get("job_id") is String or not row.get("context") is Dictionary or not row.get("result") is Dictionary or not row.get("winner") is String or not row.get("status") in ["waiting","running","settled","void"]:return false
	if expected["status"]=="void" and row["status"]!="void":return false
	for gid in row["rsvp"]:
		if not gid in row["guild_ids"] or not row["rsvp"][gid] is Dictionary:return false
		for aid in row["rsvp"][gid]:
			var reply:Variant=row["rsvp"][gid][aid]
			if not actor_ids.has(aid) or not reply is Dictionary or not reply.get("yes") is bool or not reply.get("at_ms") is int or int(reply["at_ms"])<int(c["start_ms"]) or int(reply["at_ms"])>=int(row["close_ms"]) or int(reply["at_ms"])>clock:return false
	if row["status"]=="void" and expected["status"]=="waiting" and clock<int(row["close_ms"]):return false
	if row["status"] in ["waiting","void"]:
		return row["job_id"]=="" and row["context"].is_empty() and row["result"].is_empty() and row["winner"]==""
	if row["job_id"].is_empty() or seen_jobs.has(row["job_id"]) or not _valid_context(row,c,kind,actor_ids):return false
	seen_jobs[row["job_id"]]=true
	var job:Dictionary=activity.get("jobs",{}).get(row["job_id"],{})
	if row["status"]=="running":
		return not job.is_empty() and not bool(job.get("legacy",false)) and job.get("kind")==kind and job.get("context")==row["context"] and int(job.get("start_ms",-1))>=int(row["open_ms"]) and int(job.get("start_ms",-1))<int(row["close_ms"]) and row["result"].is_empty() and row["winner"]==""
	var e:Dictionary=row["result"]
	if not job.is_empty() or e.get("id")!=row["job_id"] or e.get("kind")!=kind or not e.get("seq") is int or int(e["seq"])<1 or int(e["seq"])>int(activity.get("seq",0)) or e["id"]!="activity_job:%d"%e["seq"]:return false
	if not e.get("digest") is String or str(e["digest"]).length()!=64 or not e.get("context_digest") is String or e["context_digest"]!=Worker.digest(row["context"]):return false
	if not e.get("end_ms") is int or e["end_ms"]<row["open_ms"] or e["end_ms"]>clock or e["end_ms"]>int(activity.get("last_completed_ms",-1)) or not e.get("winner") is int or not e["winner"] in [0,1] or not e.get("forfeit") is bool:return false
	if row["winner"]!=("" if e["forfeit"] else row["guild_ids"][e["winner"]]):return false
	var canonical:Variant=e.get("combat_result")
	if not canonical is Dictionary or not bool(canonical.get("ok",false)) or canonical.get("winner")!=e["winner"] or bool(canonical.get("forfeit",false))!=e["forfeit"] or Worker.digest(canonical)!=e["digest"]:return false
	var left:Array=[];var right:Array=[]
	if not canonical.get("initial_units") is Array:return false
	for unit in canonical["initial_units"]:
		if not unit is Dictionary or not unit.get("side") in [0,1] or not unit.get("id") is String:return false
		(left if unit["side"]==0 else right).append(unit["id"])
	if left!=row["context"]["left_ids"] or right!=row["context"]["right_ids"]:return false
	for receipt in activity.get("receipts",[]):
		if receipt["id"]==e["id"]:
			return receipt["kind"]==kind and receipt["seq"]==e["seq"] and receipt["end_ms"]==e["end_ms"] and receipt["digest"]==e["digest"]
	# Long-running worlds compact the global journal; retain old canonical
	# receipt evidence in the bracket but never allow a missing recent receipt.
	var receipts:Array=activity.get("receipts",[])
	return not receipts.is_empty() and int(e["end_ms"])<int(receipts[0]["end_ms"])

static func validate_loaded(state:Variant,actor_ids:Dictionary,activity:Dictionary,clock:int)->bool:
	if not state is Dictionary or not Worker.plain(state) or state.get("version")!=VERSION or not state.get("cycles") is Array or state["cycles"].size()>LIMIT+1:return false
	var prev_end:int=-1
	var prev_index:int=-1
	var seen_jobs:Dictionary={}
	for c in state["cycles"]:
		if not c is Dictionary or not c.get("index") is int or not c.get("start_ms") is int or not c.get("end_ms") is int or c.get("id")!=epoch(c["index"],c["start_ms"]) or c["index"]<=prev_index or c["start_ms"]<0 or c["start_ms"]<prev_end or c["start_ms"]>clock or c["end_ms"]!=c["start_ms"]+DAYS*DAY_MS or not c.get("modes") is Dictionary or c["modes"].size()!=MODES.size():return false
		prev_end=c["end_ms"];prev_index=c["index"]
		for kind in MODES:
			var b:Variant=c["modes"].get(kind)
			if not b is Dictionary or not b.get("entries") is Dictionary or b["entries"].size()>MAX_ENTRIES or not b.get("closed") is bool or not b.get("seeded") is Array or not b.get("rounds") is Array or not b.get("champion") is String:return false
			for id in b["entries"]:
				if not _valid_entry(b["entries"][id],id,actor_ids,c["start_ms"],registration_end(c)) or int(b["entries"][id]["registered_ms"])>clock:return false
			if not b["closed"]:
				if not b["seeded"].is_empty() or not b["rounds"].is_empty() or b["champion"]!="":return false
				continue
			if clock<registration_end(c) or b["seeded"]!=_seeds(b) or (not b["seeded"].is_empty() and b["rounds"].is_empty()):return false
			var rebuilt:Dictionary={"seeded":b["seeded"],"rounds":[]}
			if b["rounds"].size()>5:return false
			for rows in b["rounds"]:
				if not rows is Array:return false
				var expected:=_create_round(c,kind,rebuilt)
				if expected.is_empty() or rows.size()!=expected.size():return false
				for i in rows.size():
					if not _valid_match(rows[i],expected[i],c,kind,actor_ids,activity,clock,seen_jobs):return false
				rebuilt["rounds"].append(rows)
			var champion:String=""
			if not b["rounds"].is_empty() and b["rounds"][-1].size()==1:
				var final_row:Dictionary=b["rounds"][-1][0]
				if final_row["status"]=="settled" and int(final_row["result"]["end_ms"])<int(c["end_ms"]):champion=final_row["winner"]
			if b["champion"]!=champion:return false
	for id in activity.get("jobs",{}):
		if activity["jobs"][id].get("context",{}).has("tournament") and not seen_jobs.has(id):return false
	return true

static func valid_calendar(state:Dictionary,season:Dictionary,clock:int)->bool:
	# Tournament cycles may be absent until the next canonical service minute.
	# Every present active epoch must agree with the actual personal-season
	# ledger; old cycles stay separate and may only retain their own receipts.
	var current_start:int=roundi(float(season.get("start",0.0))*60000.0)
	var current_index:int=int(season.get("index",0))
	for c in state["cycles"]:
		if c["index"]>current_index or c["start_ms"]>current_start:return false
		if c["index"]==current_index:
			if season.get("calendar_epoch")!="season30" or c["start_ms"]!=current_start or c["end_ms"]!=roundi(float(season.get("end",0.0))*60000.0):return false
		elif c["end_ms"]>current_start:return false
		if c["start_ms"]>clock:return false
	return true
