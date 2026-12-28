extends RefCounted
## Pure, serializable bracket. No combat simulation or payouts here.
## Only the Game adapter may attach a canonical scheduler job and receipt.
const DAY_MS=86400000
const DAYS=30
const VERSION=2
const MODES={"guild_war":5,"guild_mass_war":30}
const MAX_ENTRIES=40
const LIMIT=24
const TERMINAL=["settled","void"]
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Tactics=preload("res://scripts/tactics_experience.gd")
const CoopBattle=preload("res://scripts/coop_battle_contract.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const MAX_RAW_BYTES=131072
const MAX_TOTAL_RAW_BYTES=2*1024*1024
const MAX_STORAGE_BYTES=20*1024*1024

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

static func rsvp(row:Dictionary,guild_id:String,actor_id:String,yes:bool,now:int,joined_ms:int)->bool:
	# Open registration for a particular bracket fixture well before the battle
	# window. Changing one's mind is allowed until genuine reservation.
	if row.is_empty() or row.get("status")!="waiting" or now>=int(row["close_ms"]) or not guild_id in row["guild_ids"] or actor_id.is_empty() or joined_ms<0 or joined_ms>now:return false
	if not row["rsvp"].has(guild_id):row["rsvp"][guild_id]={}
	row["rsvp"][guild_id][actor_id]={"yes":yes,"at_ms":now,"joined_ms":joined_ms}
	return true

static func consented(row:Dictionary,guild_id:String,actor_id:String,joined_ms:int)->bool:
	var reply:Dictionary=row.get("rsvp",{}).get(guild_id,{}).get(actor_id,{})
	return bool(reply.get("yes",false)) and reply.get("joined_ms")==joined_ms and int(reply.get("at_ms",-1))>=joined_ms

static func attach(row:Dictionary,job:Dictionary,context:Dictionary)->bool:
	if row["status"]!="waiting" or not job.get("id") is String or job.get("context")!=context or not Tactics.has_tournament_metadata(context) or not Tactics.valid_mode_context(str(job.get("kind","")),context,bool(job.get("manual",false)),bool(job.get("legacy",false)),job.get("options",{}).get("controlled_ids",[])):return false
	row["status"]="running";row["job_id"]=job["id"];row["context"]=context.duplicate(true)
	return true

static func unbind(row:Dictionary,id:String,ctx:Dictionary)->bool:
	if row.is_empty():return false
	if row.get("status")=="waiting":return row.get("job_id")=="" and row.get("context",{}).is_empty()
	if row.get("status")!="running" or row.get("job_id")!=id or row.get("context")!=ctx:return false
	row["status"]="waiting";row["job_id"]="";row["context"]={};row["result"]={};row["winner"]=""
	return true

static func combat_summary(result:Dictionary)->Dictionary:
	# Bounded projection from the genuine validated Combat output.
	var left:Array=[];var right:Array=[]
	if not result.get("initial_units") is Array or not result.get("scoreboard") is Array:return {}
	for unit in result["initial_units"]:
		if not unit is Dictionary or not unit.get("side") in [0,1] or not unit.get("id") is String:return {}
		(left if unit["side"]==0 else right).append(unit["id"])
	return {"left_ids":left,"right_ids":right,"winner":result.get("winner"),"forfeit":bool(result.get("forfeit",false)),"duration_ms":Scheduler.duration_ms(result),"scoreboard_count":result["scoreboard"].size(),"won":bool(result.get("won",false))}

static func proof_digest(e:Dictionary)->String:
	var proof:Dictionary={}
	for k in ["id","kind","seq","end_ms","digest","context_digest","winner","forfeit","summary"]:proof[k]=e.get(k)
	return Worker.digest(proof)

static func evidence(job:Dictionary,ctx:Dictionary,result:Dictionary)->Dictionary:
	var e:Dictionary={"id":job["id"],"kind":job["kind"],"seq":job["seq"],"end_ms":job["end_ms"],"digest":job["digest"],"context_digest":Worker.digest(ctx),"winner":result["winner"],"forfeit":bool(result.get("forfeit",false)),"summary":combat_summary(result)}
	e["proof_digest"]=proof_digest(e)
	if var_to_bytes(result).size()<=MAX_RAW_BYTES:e["combat_result"]=result.duplicate(true)
	return e

static func compact(state:Dictionary,now:int)->void:
	# Raw replay bytes are optional bounded diagnostic evidence. The canonical
	# receipt, exact context digest, true outcome and compact proof survive.
	var kept:Array=[];var total:=0
	for c in state["cycles"]:
		for b in c["modes"].values():
			for round_rows in b["rounds"]:
				for row in round_rows:
					var e:Dictionary=row["result"]
					if not e.has("combat_result"):continue
					if now>=int(c["end_ms"]):e.erase("combat_result");continue
					var bytes:int=var_to_bytes(e["combat_result"]).size()
					kept.append({"result":e,"bytes":bytes});total+=bytes
	while total>MAX_TOTAL_RAW_BYTES and not kept.is_empty():
		var oldest:Dictionary=kept.pop_front()
		oldest["result"].erase("combat_result");total-=int(oldest["bytes"])
	# Preserve newest epochs; bounded state includes actual compact historical
	# receipts and RSVP rows, not just optional replay payloads.
	while state["cycles"].size()>1 and var_to_bytes(state).size()>MAX_STORAGE_BYTES:
		if pending(state["cycles"][0]):break
		state["cycles"].pop_front()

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
	if not Tactics.valid_mode_context(kind,ctx,false,false):return false
	if not (ctx.get("started_at") is int or ctx.get("started_at") is float) or not is_finite(float(ctx["started_at"])):return false
	var started:int=roundi(float(ctx["started_at"])*60000.0)
	if started<int(row["open_ms"]) or started>=int(row["close_ms"]):return false
	if ctx.get("tournament")!={"epoch":c["id"],"match_id":row["id"]} or ctx.get("kind")!=kind or ctx.get("guild_id")!=row["guild_ids"][0] or ctx.get("enemy_guild_id")!=row["guild_ids"][1]:return false
	if ctx.has(CoopBattle.KEY):
		var shared:Variant=ctx[CoopBattle.KEY]
		if not shared is Dictionary or shared.get("tournament")!=ctx["tournament"] or shared.get("actor")!=ctx.get("actor_id"):return false
		var link:Dictionary=CoopBattle.completed_link(shared,kind)
		if not CoopBattle.valid_completed_link(link,kind) or link.get("tournament")!=ctx["tournament"] or link["humans"]!=CoopBattle.human_ids(ctx.get("left_ids",[])+ctx.get("right_ids",[])):return false
		for aid in link["humans"]:
			if not actor_ids.has(aid):return false
	var size:int=MODES[kind]
	if not _valid_roster(ctx.get("left_ids"),size,actor_ids) or not _valid_roster(ctx.get("right_ids"),size,actor_ids):return false
	if not ctx.get("actor_id") in ctx["left_ids"] or ctx.get("participants")!=ctx["left_ids"]:return false
	var joins:Variant=ctx.get("tournament_joined_ms")
	if not joins is Dictionary or joins.size()!=size*2:return false
	for aid in ctx["left_ids"]:
		if aid in ctx["right_ids"] or not joins.get(aid) is int or not consented(row,row["guild_ids"][0],aid,int(joins[aid])) or int(row["rsvp"][row["guild_ids"][0]][aid]["at_ms"])>started:return false
	for aid in ctx["right_ids"]:
		if not joins.get(aid) is int or not consented(row,row["guild_ids"][1],aid,int(joins[aid])) or int(row["rsvp"][row["guild_ids"][1]][aid]["at_ms"])>started:return false
	return true

static func _valid_match(row:Variant,expected:Dictionary,c:Dictionary,kind:String,actor_ids:Dictionary,activity:Dictionary,clock:int,seen_jobs:Dictionary,actors_by_id:Dictionary)->bool:
	if not row is Dictionary:return false
	for k in ["id","guild_ids","open_ms","close_ms"]:
		if row.get(k)!=expected[k]:return false
	if not row.get("rsvp") is Dictionary or not row.get("job_id") is String or not row.get("context") is Dictionary or not row.get("result") is Dictionary or not row.get("winner") is String or not row.get("status") in ["waiting","running","settled","void"]:return false
	if expected["status"]=="void" and row["status"]!="void":return false
	for gid in row["rsvp"]:
		if not gid in row["guild_ids"] or not row["rsvp"][gid] is Dictionary:return false
		for aid in row["rsvp"][gid]:
			var reply:Variant=row["rsvp"][gid][aid]
			if not actor_ids.has(aid) or not reply is Dictionary or not reply.get("yes") is bool or not reply.get("at_ms") is int or not reply.get("joined_ms") is int or int(reply["joined_ms"])<0 or int(reply["joined_ms"])>int(reply["at_ms"]) or int(reply["at_ms"])<int(c["start_ms"]) or int(reply["at_ms"])>=int(row["close_ms"]) or int(reply["at_ms"])>clock:return false
	if row["status"]=="void" and expected["status"]=="waiting" and clock<int(row["close_ms"]):return false
	if row["status"] in ["waiting","void"]:
		return row["job_id"]=="" and row["context"].is_empty() and row["result"].is_empty() and row["winner"]==""
	if row["job_id"].is_empty() or seen_jobs.has(row["job_id"]) or not _valid_context(row,c,kind,actor_ids):return false
	seen_jobs[row["job_id"]]=true
	var job:Dictionary=activity.get("jobs",{}).get(row["job_id"],{})
	if row["status"]=="running":
		if job.is_empty() or not Tactics.valid_mode_context(kind,row["context"],bool(job.get("manual",false)),bool(job.get("legacy",false)),job.get("options",{}).get("controlled_ids",[])) or Tactics.has_mode_metadata(job.get("result",{})) or Tactics.has_mode_metadata(job.get("session",{})):return false
		for aid in row["context"]["tournament_joined_ms"]:
			if not actors_by_id.is_empty():
				var a:Dictionary=actors_by_id.get(aid,{})
				var expected_gid:String=row["guild_ids"][0] if aid in row["context"]["left_ids"] else row["guild_ids"][1]
				if a.is_empty() or a.get("guild_id")!=expected_gid or Scheduler.to_ms(float(a.get("guild_joined_at",0.0)))!=row["context"]["tournament_joined_ms"][aid]:return false
		return not job.is_empty() and not bool(job.get("legacy",false)) and not bool(job.get("manual",false)) and job.get("kind")==kind and job.get("context")==row["context"] and int(job.get("start_ms",-1))==Scheduler.to_ms(float(row["context"]["started_at"])) and int(job.get("start_ms",-1))>=int(row["open_ms"]) and int(job.get("start_ms",-1))<int(row["close_ms"]) and row["result"].is_empty() and row["winner"]==""
	var e:Dictionary=row["result"]
	if not job.is_empty() or e.get("id")!=row["job_id"] or e.get("kind")!=kind or not e.get("seq") is int or int(e["seq"])<1 or int(e["seq"])>int(activity.get("seq",0)) or e["id"]!="activity_job:%d"%e["seq"]:return false
	if not e.get("digest") is String or str(e["digest"]).length()!=64 or not e.get("context_digest") is String or e["context_digest"]!=Worker.digest(row["context"]):return false
	if not e.get("end_ms") is int or e["end_ms"]<row["open_ms"] or e["end_ms"]>clock or e["end_ms"]>int(activity.get("last_completed_ms",-1)) or not e.get("winner") is int or not e["winner"] in [0,1] or not e.get("forfeit") is bool:return false
	if row["winner"]!=("" if e["forfeit"] else row["guild_ids"][e["winner"]]):return false
	for k in e:
		if not k in ["id","kind","seq","end_ms","digest","context_digest","winner","forfeit","summary","proof_digest","combat_result"]:return false
	var summary:Variant=e.get("summary")
	if not summary is Dictionary or summary.size()!=7 or summary.get("winner")!=e["winner"] or summary.get("forfeit")!=e["forfeit"] or summary.get("won")!=(e["winner"]==0) or summary.get("left_ids")!=row["context"]["left_ids"] or summary.get("right_ids")!=row["context"]["right_ids"] or summary.get("scoreboard_count")!=2*int(MODES[kind]):return false
	if not summary.get("duration_ms") is int or int(summary["duration_ms"])<1 or int(e["end_ms"])!=Scheduler.to_ms(float(row["context"]["started_at"]))+int(summary["duration_ms"]):return false
	if not e.get("proof_digest") is String or e["proof_digest"]!=proof_digest(e):return false
	if e.has("combat_result"):
		var canonical:Variant=e["combat_result"]
		if not canonical is Dictionary or Tactics.has_mode_metadata(canonical) or not bool(canonical.get("ok",false)) or combat_summary(canonical)!=summary or Worker.digest(canonical)!=e["digest"] or var_to_bytes(canonical).size()>MAX_RAW_BYTES:return false
	for receipt in activity.get("receipts",[]):
		if receipt["id"]==e["id"]:
			if receipt.has("tactics") or receipt["kind"]!=kind or receipt["seq"]!=e["seq"] or receipt["end_ms"]!=e["end_ms"] or receipt["digest"]!=e["digest"]:return false
			var shared:Variant=row["context"].get(CoopBattle.KEY)
			if shared==null:return receipt.size()==5 and not receipt.has(CoopBattle.KEY)
			if not shared is Dictionary:return false
			var link:Dictionary=CoopBattle.completed_link(shared,kind)
			return receipt.size()==6 and receipt.get(CoopBattle.KEY)==link and CoopBattle.valid_completed_link(link,kind) and link.get("tournament")==row["context"]["tournament"]
	# Long-running worlds compact the global journal; retain old canonical
	# receipt evidence in the bracket but never allow a missing recent receipt.
	var receipts:Array=activity.get("receipts",[])
	return receipts.size()==Scheduler.RECEIPT_LIMIT and int(e["end_ms"])<=int(receipts[0]["end_ms"])

static func validate_loaded(state:Variant,actor_ids:Dictionary,activity:Dictionary,clock:int,actors_by_id:Dictionary={})->bool:
	if not state is Dictionary or not Worker.plain(state) or state.get("version")!=VERSION or not state.get("cycles") is Array or state["cycles"].size()>LIMIT+1 or var_to_bytes(state).size()>MAX_STORAGE_BYTES:return false
	var prev_end:int=-1
	var prev_index:int=-1
	var seen_jobs:Dictionary={}
	var raw_bytes:=0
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
					if not _valid_match(rows[i],expected[i],c,kind,actor_ids,activity,clock,seen_jobs,actors_by_id):return false
					if rows[i]["result"].has("combat_result"):
						raw_bytes+=var_to_bytes(rows[i]["result"]["combat_result"]).size()
						if raw_bytes>MAX_TOTAL_RAW_BYTES:return false
				rebuilt["rounds"].append(rows)
			var champion:String=""
			if not b["rounds"].is_empty() and b["rounds"][-1].size()==1:
				var final_row:Dictionary=b["rounds"][-1][0]
				if final_row["status"]=="settled" and int(final_row["result"]["end_ms"])<int(c["end_ms"]):champion=final_row["winner"]
			if b["champion"]!=champion:return false
	for id in activity.get("jobs",{}):
		if Tactics.has_tournament_metadata(activity["jobs"][id].get("context",{})) and not seen_jobs.has(id):return false
	# Tournament proof may outlive the global receipt ring. No actor portfolio
	# may reuse a retained bracket job ID, even after raw replay compaction.
	for a in actors_by_id.values():
		if not a is Dictionary:return false
		var portfolio:Variant=a.get("tactics_experience",{})
		if not portfolio is Dictionary or not portfolio.get("receipts",[]) is Array:return false
		for receipt in portfolio.get("receipts",[]):
			if not receipt is Dictionary or seen_jobs.has(receipt.get("id","")):return false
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
