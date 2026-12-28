extends RefCounted
## Real manual authority keyed to current actor, immutable booked job and
## exact pending initiative decision. No client receives a raw session.
const S=preload("res://scripts/activity_scheduler.gd")
const C=preload("res://scripts/coop_battle_contract.gd")
const P=preload("res://scripts/coop_personal.gd")
static func valid_command(args:Dictionary)->bool:
	return args.size()==6 and args.get("job_id") is String and str(args["job_id"]).begins_with("activity_job:") and str(args["job_id"]).length()<=64 and args.get("turn_ms") is int and int(args["turn_ms"])>=0 and C.hex(args.get("turn_digest"),64) and args.get("action") in ["step","auto","forfeit"] and args.get("target_index") is int and args.get("skill_id") is String and ((args["target_index"]>=0 and args["target_index"]<60 and args["skill_id"] in ["basic","primary","utility"]) if args["action"]=="step" else args["target_index"]==-1 and args["skill_id"]=="")
static func _owned(game,aid:String,j:Dictionary)->bool:
	if j.is_empty() or not j.get("manual",false) or not aid in j.get("options",{}).get("controlled_ids",[]) or not aid in j.get("real_ids",[]):return false
	if aid=="player":return true
	if not game.coop_controls_actor(aid):return false
	var held:Dictionary=game.coop_account(aid).get("jobs",{}).get(j["id"],{})
	if j.get("context",{}).has(C.KEY):return not held.is_empty() and held==C.binding(j,aid)
	return held.size()==3 and held.get("actor_id")==aid and held.get("kind")==j.get("kind") and held.get("request_seq") is int and int(held["request_seq"])>0 and P.owned_job(j,aid)
static func _job(game,aid:String)->Dictionary:
	var id:String=str(game.activity_data.get("busy",{}).get(aid,""))
	var j:Dictionary=S.job(game,id)
	return j if _owned(game,aid,j) else {}
static func view(game,aid:String)->Dictionary:
	var j:Dictionary=_job(game,aid)
	if j.is_empty():return {}
	var out:Dictionary={"job_id":j["id"],"kind":j["kind"],"waiting":false,"own_turn":false,"turn_ms":-1,"deadline_ms":-1,"remaining_ms":0,"skills":[],"targets":[]}
	var choice:Dictionary=S.manual_choice(game,j["id"])
	if not choice.get("waiting",false):return out
	out["waiting"]=true;out["turn_ms"]=j["turn_ms"];out["deadline_ms"]=j["deadline_ms"];out["remaining_ms"]=choice["remaining_ms"];out["actor_name"]=str(choice.get("actor_name",""))
	if choice.get("actor_id")!=aid:return out
	out["own_turn"]=true;out["turn_digest"]=j["digest"];out["can_forfeit"]=not j.get("context",{}).has(C.KEY)
	for row in choice.get("skills",[]):
		out["skills"].append({"id":row["id"],"name":row["name"],"description":row["description"],"target_indices":row["target_indices"].duplicate()})
	for row in choice.get("targets",[]):
		var safe:Dictionary={}
		for key in ["index","id","nick","class_id","side","hp","max_hp","shield","formation_row","formation_col"]:
			if row.has(key):safe[key]=row[key]
		out["targets"].append(safe)
	return out
static func execute(game,aid:String,args:Dictionary)->Dictionary:
	var v:Dictionary=view(game,aid)
	if not valid_command(args) or not v.get("own_turn",false) or v.get("job_id")!=args["job_id"] or v.get("turn_ms")!=args["turn_ms"] or v.get("turn_digest")!=args["turn_digest"] or (args["action"]=="forfeit" and not v.get("can_forfeit",false)):return {"ok":false,"error":"Ручной ход недоступен или уже изменился."}
	# Only the authenticated Session calls this for a real guest.
	game.coop_set_dispatch_actor(aid if aid!="player" else "")
	var answer:Dictionary=game.activity_manual_action(args["job_id"],args["action"],args["target_index"],args["skill_id"],aid,args["turn_ms"],args["turn_digest"])
	game.coop_set_dispatch_actor("")
	if not answer.get("ok",false):return answer
	return {"ok":true,"durable":true,"manual_decision":true,"job_id":args["job_id"]}
