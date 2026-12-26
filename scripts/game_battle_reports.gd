extends RefCounted
## Player-participation-only, receipt-backed report storage. The gameplay
## settlement remains authoritative. Never capture unrelated NPC fights or
## expose a report until the corresponding atomic save really committed.
const Report=preload("res://scripts/battle_report.gd")
var _archive:Dictionary=empty_archive("")
var _confirmed:Dictionary=empty_archive("")

static func empty_archive(world_id:String)->Dictionary:
	var value:=Report.new_archive();value["world_nonce"]=world_id
	return value

func reset(world_id:String="")->void:
	_archive=empty_archive(world_id);_confirmed=_archive

func capture(game,packet:Dictionary)->Dictionary:
	if not "player" in packet.get("real_ids",[]):return {}
	var captured:=Report.capture_pending(game,packet,true)
	if not captured.get("ok",false):
		push_warning("Боевой отчёт недоступен: "+str(captured.get("error","")))
		return {}
	return captured

func append(game,captured:Dictionary)->void:
	if captured.is_empty():return
	var next:=Report.append_completed(game,_archive,captured)
	if not next.get("ok",false):
		push_warning("Боевой отчёт не сохранён: "+str(next.get("error","")))
		return # reports must never reroll, duplicate or block real settlement
	_archive=next["archive"]

func archive_for_save()->Dictionary:return _archive
func confirm(snapshot:Dictionary)->void:
	# Only the snapshot passed to the successful verified commit, not the
	# currently mutable world. Report.append_completed replaces the archive.
	_confirmed=snapshot
func restore(snapshot:Dictionary)->void:
	_archive=snapshot;_confirmed=snapshot
func view(memory_only:bool=false)->Dictionary:
	return (_archive if memory_only else _confirmed).duplicate(true)

static func validate_loaded(value:Variant,activity:Dictionary,actor_ids:Dictionary,clock_ms:int,world_id:String)->bool:
	if not Report.validate_archive(value) or value.get("world_nonce")!=world_id:return false
	if value["reports"].is_empty():return true
	var receipts:Array=activity.get("receipts",[])
	if receipts.is_empty():return false
	var by_id:Dictionary={}
	for receipt in receipts:by_id[receipt["id"]]=receipt
	for item in value["reports"]:
		var id:String=item["receipt"]
		if int(item["seq"])>int(activity.get("seq",0)) or int(item["end_ms"])>clock_ms or activity.get("jobs",{}).has(id):return false
		var real_player:=false
		for row in item["aggregate"]["actors"]:
			if row["role"] in ["active","passive"]:
				if not actor_ids.has(row["id"]):return false
				if row["id"]=="player":real_player=true
		if not real_player:return false
		if by_id.has(id):
			var receipt:Dictionary=by_id[id]
			if receipt["seq"]!=item["seq"] or receipt["end_ms"]!=item["end_ms"] or receipt["kind"]!=item["kind"] or receipt["digest"]!=item["source_digest"]:return false
		else:
			# Reports may outlive the bounded global receipt ring. Earlier
			# records still carry the validated archive digest and cannot be
			# confused with a missing receipt inside the retained interval.
			var first:Dictionary=receipts[0]
			# Same-millisecond receipts may have been evicted in actual
			# completion order; retain that boundary rather than invent a
			# strict sequence rule for a newly-created manual completion.
			if int(item["end_ms"])>int(first["end_ms"]):return false
	return true
