extends RefCounted
## Pure, detached combat computations. The caller owns all game state, actor
## reservations, seeds and completion ordering. Workers never call Game, World,
## SceneTree, resource loaders or reward/settlement functions.
const Combat=preload("res://scripts/combat.gd")
const Tactics=preload("res://scripts/tactics_experience.gd")
const PROJECTED_FIELDS=["id","nick","name","class_id","level","avatar","art_variant","is_enemy","boss","group_size","traits","difficulty","combat_formation","equipment","equipped","base_stats","weapon_upgrade","cosmetic_equipped","cosmetic_achievements","season_history","donated","progress","tower","collections","collection_claimed"]

static func plain(value:Variant,depth:int=0)->bool:
	if depth>48:return false
	match typeof(value):
		TYPE_NIL,TYPE_BOOL,TYPE_INT,TYPE_STRING,TYPE_STRING_NAME,TYPE_PACKED_BYTE_ARRAY,TYPE_PACKED_INT32_ARRAY,TYPE_PACKED_INT64_ARRAY,TYPE_PACKED_STRING_ARRAY:return true
		TYPE_FLOAT:return is_finite(float(value))
		TYPE_PACKED_FLOAT32_ARRAY,TYPE_PACKED_FLOAT64_ARRAY:
			for n in value:
				if not is_finite(float(n)):return false
			return true
		TYPE_ARRAY:
			for item in value:
				if not plain(item,depth+1):return false
			return true
		TYPE_DICTIONARY:
			for key in value:
				if typeof(key) not in [TYPE_INT,TYPE_STRING,TYPE_STRING_NAME,TYPE_BOOL] or not plain(value[key],depth+1):return false
			return true
		_:return false # No Node, Resource, Callable, RID or live object.

static func digest(value:Variant)->String:
	if not plain(value):return ""
	var hashing=HashingContext.new()
	if hashing.start(HashingContext.HASH_SHA256)!=OK:return ""
	if hashing.update(var_to_bytes(value))!=OK:return ""
	return hashing.finish().hex_encode()

static func project_actor(actor:Dictionary)->Dictionary:
	# Match every field read by Combat and its pure Economy/visual helpers.
	# In particular, keep the full actual equipped items and cosmetic receipts;
	# never copy the giant inventories, chat, social links or battle history.
	var result:Dictionary={}
	for field in PROJECTED_FIELDS:
		if not actor.has(field):continue
		var value:Variant=actor[field]
		if value is Dictionary or value is Array:result[field]=value.duplicate(true)
		else:result[field]=value
	if actor.get("metrics") is Dictionary and actor["metrics"].has("raid_wins"):
		result["metrics"]={"raid_wins":actor["metrics"]["raid_wins"]}
	return result if plain(result) else {}

static func valid_request(request:Variant)->bool:
	if not request is Dictionary:return false
	if request.has("combat_ruleset") and (not request["combat_ruleset"] is int or not request["combat_ruleset"] in [2,3]):return false
	if not request.get("id") is String or str(request["id"]).is_empty() or not request.get("seed") is int:return false
	if not request.get("left") is Array or not request.get("right") is Array:return false
	if request["left"].is_empty() or request["right"].is_empty() or request["left"].size()>30 or request["right"].size()>30:return false
	if not request.get("controlled_ids") is Array or not request.get("detailed") is bool or str(request.get("rule","")) not in ["normal","raid"] or not request.get("starting_hp") is Array:return false
	var identities:Dictionary={}
	for side in [request["left"],request["right"]]:
		for a in side:
			if not a is Dictionary or not a.get("id") is String or str(a["id"]).is_empty() or identities.has(a["id"]):return false
			identities[a["id"]]=true
	var controlled:Dictionary={}
	for id in request["controlled_ids"]:
		if not id is String or not identities.has(id) or controlled.has(id):return false
		controlled[id]=true
	if request["starting_hp"].size()>identities.size():return false
	for hp in request["starting_hp"]:
		if not hp is int or int(hp)<-1:return false
	return plain(request) and Tactics.valid(request.get("tactic_plan",{}),request["left"],request["right"])

# Only local immutable input and newly allocated local RNG/session here. The
# Combat stage/raid/foe builders (and any resource caches) run on the main
# thread BEFORE snapshots are submitted to this class.
static func solve(request:Dictionary)->Dictionary:
	if not valid_request(request):return {"ok":false,"id":str(request.get("id","")),"error":"Некорректный снимок боя."}
	var rng=RandomNumberGenerator.new();rng.seed=int(request["seed"])
	var session=Combat.begin_battle(request["left"],request["right"],rng,request["controlled_ids"],bool(request["detailed"]),str(request["rule"]),request["starting_hp"],request.get("tactic_plan",{}),int(request.get("combat_ruleset",1)))
	if not bool(session.get("ok",false)):return {"ok":false,"id":request["id"],"error":str(session.get("error","Движок отклонил бой."))}
	var result:Dictionary=Combat.battle_result(session) if bool(session.get("finished",false)) else {}
	if not plain(session) or not plain(result):return {"ok":false,"id":request["id"],"error":"Движок вернул непереносимое состояние."}
	return {"ok":true,"id":request["id"],"session":session,"result":result}

class Batch extends RefCounted:
	var requests:Array=[]
	var outputs:Array=[]
	var lock=Mutex.new()
	var group_id:int=-1
	var workers:int=1
	var consumed:bool=false
	var failed_to_start:bool=false
	var solver:Callable
	func _task(index:int)->void:
		# Every element is independent and outputs are preallocated. Mutex
		# protects the single assignment; computation itself is parallel.
		var output=solver.call(requests[index])
		lock.lock();outputs[index]=output;lock.unlock()
	func _start(input:Array,override:int,compute:Callable)->void:
		solver=compute
		requests=input.duplicate(true);outputs.resize(requests.size())
		var logical=maxi(1,OS.get_processor_count())
		workers=maxi(1,mini(requests.size(),logical if override==0 else override))
		if workers==1:
			for index in requests.size():_task(index)
			return
		group_id=WorkerThreadPool.add_group_task(_task,requests.size(),workers,false,"Рубеж: независимые снимки боёв")
		if group_id<0:
			# Pure deterministic serial fallback, using the SAME assigned seeds.
			failed_to_start=true;workers=1
			for index in requests.size():_task(index)
	func ready()->bool:
		return group_id<0 or WorkerThreadPool.is_group_task_completed(group_id)
	func take(wait:bool=false)->Dictionary:
		if consumed:return {"ok":false,"error":"Пакет уже получен.","outputs":[]}
		if not wait and not ready():return {"ok":false,"pending":true,"error":"","outputs":[]}
		if group_id>=0:
			WorkerThreadPool.wait_for_group_task_completion(group_id)
			group_id=-1
		consumed=true
		lock.lock();var result=outputs.duplicate(false);lock.unlock()
		for row in result:
			if not row is Dictionary or not bool(row.get("ok",false)):
				return {"ok":false,"error":str(row.get("error","Неполный вычислительный пакет.")) if row is Dictionary else "Неполный вычислительный пакет.","outputs":[],"workers":workers}
		return {"ok":true,"error":"","outputs":result,"workers":workers,"logical_processors":OS.get_processor_count(),"serial_fallback":failed_to_start}
	func drain()->void:
		# Game calls this before closing/resetting the ephemeral handle. It
		# never applies a result or settles anything on a worker.
		if group_id>=0:
			WorkerThreadPool.wait_for_group_task_completion(group_id);group_id=-1

static func start(input:Array,workers:int=0)->Variant:
	if workers<0 or input.is_empty():return null
	var ids:Dictionary={}
	for request in input:
		if not valid_request(request) or ids.has(request["id"]):return null
		ids[request["id"]]=true
	var batch=Batch.new();batch._start(input,workers,solve)
	return batch
static func run(input:Array,workers:int=0)->Dictionary:
	if input.is_empty():return {"ok":true,"error":"","outputs":[],"workers":0,"logical_processors":OS.get_processor_count()}
	var batch:Variant=start(input,workers)
	if batch==null:return {"ok":false,"error":"Некорректный вычислительный пакет.","outputs":[]}
	return batch.take(true)
