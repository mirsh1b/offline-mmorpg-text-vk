extends RefCounted
## Lightweight read-only bridge used by both group modes. Canonical jobs own
## the persisted lock index; this module has no mutable process-wide cache.
static func enabled(game)->bool:
	return game.has_method("group_start_scheduled") and game.has_method("activity_scheduler_enabled") and bool(game.activity_scheduler_enabled())
static func request(game,actor:Dictionary,kind:String,args:Dictionary)->Dictionary:
	return game.group_start_scheduled(actor,kind,args) if enabled(game) else {"ok":false,"error":"Каноническая очередь группы недоступна."}
static func party_key(id:String)->String:return "party:"+id
static func party_member(id:String)->String:return "party_member:"+id
static func team_key(id:String)->String:return "team:"+id
static func team_member(size:int,id:String)->String:return "team_member:%d:%s"%[size,id]
static func job_ref(game,job_id:String)->Dictionary:
	if job_id.is_empty():return {}
	var data:Variant=game.get("activity_data")
	if not data is Dictionary:return {}
	return data.get("jobs",{}).get(job_id,{})
static func participant_authorized(game,actor_id:String,job_id:String)->bool:
	var job=job_ref(game,job_id)
	return job.get("status")=="settling" and actor_id in job.get("real_ids",[]) and (job.get("context",{}).has("group_keys") or job.get("kind")=="team_attendance")
static func occupied(game,key:String,except_job_id:String="")->bool:
	var data:Variant=game.get("activity_data")
	if not data is Dictionary:return false
	var owner:String=str(data.get("group_locks",{}).get(key,""))
	return not owner.is_empty() and owner!=except_job_id
static func authorized_action(game,actor_id:String,job_id:String,kind:String,args:Dictionary)->bool:
	if not participant_authorized(game,actor_id,job_id):return false
	var j=job_ref(game,job_id);var ctx:Dictionary=j["context"]
	if j.get("kind")==kind:
		return ctx.get("actor_id")==actor_id and ctx.get("args")==args
	# The only compound interaction is the actual help offer/request, with
	# already-reserved real NPC/human consent; its nested operations execute
	# synchronously under the same authoritative job, never a new auto claim.
	if j.get("kind") not in ["party_offer_help","party_friend_offer"]:return false
	if kind not in ["party_create","party_set_goal","party_invite","party_respond_invite"]:return false
	if kind=="party_invite":return args.get("target_id") in [ctx.get("actor_id"),ctx.get("args",{}).get("target_id")] and args.get("target_id")!=actor_id
	if kind=="party_respond_invite":return j.get("kind")=="party_offer_help" and actor_id!="player" and bool(args.get("accept",false))
	return actor_id!="player"
