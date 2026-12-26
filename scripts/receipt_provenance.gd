extends RefCounted
## Pure trusted-settler bridge. Capture inside the actual Scheduler completion
## callback; attach only at the same actual committed receipt boundary.
## Digest protects integrity, not a signature against hostile local code.
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
static func sha(v:Variant)->bool:
	if not v is String or v.length()!=64:return false
	for c in v:
		if not c in "0123456789abcdef":return false
	return true
static func seal(v:Dictionary,key:String)->String:
	var copy:Dictionary=v.duplicate(true);copy.erase(key)
	return Worker.digest(copy)
static func _bad(message:String)->Dictionary:return {"ok":false,"error":message}
static func _ids(v:Variant)->bool:
	if not v is Array or v.size()>60:return false
	var seen:Dictionary={}
	for id in v:
		if not id is String or id.is_empty() or seen.has(id):return false
		seen[id]=true
	return true
static func valid(proof:Variant)->bool:
	if not proof is Dictionary or proof.size()!=13 or proof.get("version")!=1 or not proof.get("seq") is int or int(proof["seq"])<1 or proof.get("receipt")!="activity_job:%d"%int(proof["seq"]) or not proof.get("ended_ms") is int or int(proof["ended_ms"])<0:return false
	if not proof.get("kind") is String or proof["kind"].is_empty() or not sha(proof.get("result_digest")) or not sha(proof.get("context_digest")) or not sha(proof.get("seal")) or proof["seal"]!=seal(proof,"seal"):return false
	if not _ids(proof.get("real_ids")) or proof["real_ids"].is_empty() or not _ids(proof.get("passive_ids")) or not _ids(proof.get("reward_winners")) or not proof.get("legacy") is bool or not proof.get("forfeit") is bool:return false
	for id in proof["passive_ids"]:
		if not id in proof["real_ids"]:return false
	for id in proof["reward_winners"]:
		if not id in proof["real_ids"] or id in proof["passive_ids"] or proof["forfeit"] or proof["legacy"]:return false
	return true
static func capture(game,packet:Dictionary)->Dictionary:
	var raw_data:Variant=game.get("activity_data")
	if not raw_data is Dictionary or not raw_data.get("jobs") is Dictionary:return _bad("Нет канонического действия.")
	var id:Variant=packet.get("job_id")
	if not id is String or packet.get("receipt")!=id:return _bad("Некорректная квитанция.")
	var job:Variant=raw_data["jobs"].get(id)
	if not job is Dictionary or job.get("status")!="settling" or job.get("id")!=id or not job.get("seq") is int or id!="activity_job:%d"%int(job["seq"]):return _bad("Действие ещё не завершается.")
	for pair in [["kind","kind"],["context","context"],["result","result"],["reward_seed","reward_seed"],["start_ms","start_ms"],["ended_ms","end_ms"],["duration_ms","duration_ms"],["manual_wait_ms","manual_wait_ms"],["real_ids","real_ids"],["costs","costs"],["manual","manual"],["legacy","legacy"],["restore_speed","previous_speed"]]:
		if not packet.has(pair[0]) or packet[pair[0]]!=job.get(pair[1]):return _bad("Каноническая квитанция не совпадает.")
	if packet.get("passive_ids")!=job.get("passive_ids",[]) or Scheduler.now_ms(game)!=int(packet["ended_ms"]) or not sha(job.get("digest")) or Worker.digest(job["result"])!=job["digest"]:return _bad("Итог действия не подтверждён.")
	var winners:Array=[];var forfeit:bool=bool(job["result"].get("forfeit",false))
	if job.get("category")=="combat" and not bool(job["legacy"]) and not forfeit and job["result"].get("ok",false):
		for actor_id in job["real_ids"]:
			var contribution:Dictionary=job["result"].get("contributions",{}).get(actor_id,{})
			if not actor_id in packet["passive_ids"] and int(job["costs"].get(actor_id,0))>0 and contribution.get("id")==actor_id and contribution.get("wins")==1 and contribution.get("side")==job["result"].get("winner"):winners.append(actor_id)
	for actor_id in job["real_ids"]:
		var actor:Dictionary=game.get_actor(actor_id)
		if actor.get("id")!=actor_id:return _bad("Нет реального участника.")
	var proof:Dictionary={"version":1,"seq":job["seq"],"receipt":id,"kind":job["kind"],"ended_ms":job["end_ms"],"real_ids":job["real_ids"].duplicate(),"passive_ids":packet["passive_ids"].duplicate(),"reward_winners":winners,"legacy":job["legacy"],"forfeit":forfeit,"result_digest":job["digest"],"context_digest":Worker.digest(job["context"])}
	proof["seal"]=seal(proof,"seal")
	return {"ok":true,"proof":proof} if valid(proof) else _bad("Неверная копия квитанции.")
static func _matches(row:Dictionary,proof:Dictionary)->bool:
	return row.get("id")==proof["receipt"] and row.get("seq")==proof["seq"] and row.get("kind")==proof["kind"] and row.get("end_ms")==proof["ended_ms"] and row.get("digest")==proof["result_digest"]
static func latest_committed(game,proof:Dictionary)->bool:
	if not valid(proof) or int(proof["ended_ms"])!=Scheduler.now_ms(game):return false
	var data:Variant=game.get("activity_data")
	if not data is Dictionary or not data.get("jobs") is Dictionary or data["jobs"].has(proof["receipt"]) or not data.get("receipts") is Array or data["receipts"].is_empty():return false
	var actual:Variant=data["receipts"].back()
	return actual is Dictionary and _matches(actual,proof)
static func valid_retained(data:Dictionary,proof:Dictionary)->bool:
	if not valid(proof) or not data.get("seq") is int or int(proof["seq"])>int(data["seq"]) or not data.get("last_completed_ms") is int or int(proof["ended_ms"])>int(data["last_completed_ms"]) or not data.get("jobs") is Dictionary or data["jobs"].has(proof["receipt"]) or not data.get("receipts") is Array or data["receipts"].is_empty():return false
	for row in data["receipts"]:
		if not row is Dictionary:return false
		if row.get("id")==proof["receipt"]:return _matches(row,proof)
	var oldest:Variant=data["receipts"][0]
	# Canonical same-millisecond receipts may have aged out in actual
	# completion order; the stored domain proof covers that boundary.
	return data["receipts"].size()==Scheduler.RECEIPT_LIMIT and oldest is Dictionary and oldest.get("end_ms") is int and int(proof["ended_ms"])<=int(oldest["end_ms"])
