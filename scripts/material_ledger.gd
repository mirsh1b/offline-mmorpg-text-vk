extends RefCounted
## Pure candidate ledger. No material catalog, reward rates, cost changes or
## production Game hooks. Only an explicit trusted versioned policy registry
## may authorize new material rewards; the current registry is empty.
const Proof=preload("res://scripts/receipt_provenance.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const APPROVED_POLICIES:Dictionary={}
const VERSION:=1
const MAX_EVENTS:=8192
const MAX_BYTES:=8388608
const MAX_QUANTITY:=1000000000
const MOVE_KINDS=["material_transfer","material_reserve","material_release","material_settle","material_consume"]
static func _bad(message:String)->Dictionary:return {"ok":false,"error":message}
static func _text(v:Variant)->bool:return v is String and not v.is_empty() and v.length()<=256
static func _amount(v:Variant)->bool:return v is int and v>0 and v<=MAX_QUANTITY
static func new_state()->Dictionary:return {"version":VERSION,"entries":[]}
static func _tip(state:Dictionary)->String:
	return str(state["entries"].back()["seal"]) if not state["entries"].is_empty() else ""
static func _lot_id(receipt:String,actor:String,material:String)->String:
	return "material:"+Worker.digest([receipt,actor,material])
static func _holder_actor(id:String)->String:return "actor:"+id
static func _holder_escrow(id:String)->String:return "escrow:"+id
static func _policy_rules(registry:Dictionary,policy_id:String,kind:String)->Dictionary:
	# Registry {policy version: {canonical reward kind: {material: quantity}}.
	# Nothing derives odds/rates from scarcity or consumes reward RNG.
	var policy:Variant=registry.get(policy_id)
	if not _text(policy_id) or not policy is Dictionary:return {}
	var rules:Variant=policy.get(kind)
	if not rules is Dictionary or rules.is_empty() or rules.size()>64:return {}
	for material in rules:
		if not _text(material) or not _amount(rules[material]):return {}
	return rules
static func _grants(proof:Dictionary,policy_id:String,registry:Dictionary)->Array:
	var out:Array=[]
	if proof["reward_winners"].is_empty() or proof["legacy"] or proof["forfeit"]:return out
	var rules:Dictionary=_policy_rules(registry,policy_id,proof["kind"])
	var materials:Array=rules.keys();materials.sort()
	var recipients:Array=proof["reward_winners"].duplicate();recipients.sort()
	for actor in recipients:
		for material in materials:
			out.append({"lot":_lot_id(proof["receipt"],actor,material),"material":material,"actor_id":actor,"quantity":rules[material]})
	return out
static func capture_award(game,packet:Dictionary,policy_id:String,registry:Dictionary=APPROVED_POLICIES)->Dictionary:
	var captured:Dictionary=Proof.capture(game,packet)
	if not captured["ok"]:return captured
	var proof:Dictionary=captured["proof"]
	var grants:Array=_grants(proof,policy_id,registry)
	if grants.is_empty():return _bad("Нет разрешённого материального начисления.")
	return {"ok":true,"entry":{"type":"award","proof":proof,"policy":policy_id,"grants":grants}}
static func capture_move(game,packet:Dictionary,state:Dictionary)->Dictionary:
	# The real Scheduler must first gain these precise future material action
	# kinds and reservation adapters. An existing auction, upgrade or generic
	# chat receipt cannot move materials.
	if not state.get("entries") is Array:return _bad("Некорректный журнал.")
	var captured:Dictionary=Proof.capture(game,packet)
	if not captured["ok"]:return captured
	var proof:Dictionary=captured["proof"]
	var context:Variant=packet.get("context")
	if not proof["kind"] in MOVE_KINDS or not _valid_move_context(context,proof,_tip(state)):return _bad("Нет точного материального действия.")
	for id in [context["recipient"],context["escrow"].get("owner_id","")]:
		if not id.is_empty() and game.get_actor(id).get("id")!=id:return _bad("Нет реального владельца материала.")
	return {"ok":true,"entry":{"type":"move","proof":proof,"context":context.duplicate(true)}}
static func _valid_move_context(ctx:Variant,proof:Dictionary,prior:String)->bool:
	if not ctx is Dictionary or ctx.size()!=7 or ctx.get("adapter")!="material_ledger_v1" or ctx.get("kind")!=proof["kind"] or ctx.get("prior_seal")!=prior or Worker.digest(ctx)!=proof["context_digest"]:return false
	if not _text(ctx.get("actor_id")) or proof["real_ids"]!=[ctx["actor_id"]] or not proof["passive_ids"].is_empty() or proof["legacy"]:return false
	if not ctx.get("escrow") is Dictionary or not ctx.get("moves") is Array or ctx["moves"].is_empty() or ctx["moves"].size()>256 or not ctx.get("recipient") is String:return false
	var seen:Dictionary={}
	for move in ctx["moves"]:
		if not move is Dictionary or move.size()!=2 or not _text(move.get("lot")) or seen.has(move["lot"]) or not _amount(move.get("quantity")):return false
		seen[move["lot"]]=true
	return true
static func _add_grants(lots:Dictionary,grants:Array,proof:Dictionary)->bool:
	for row in grants:
		if lots.has(row["lot"]):return false
		lots[row["lot"]]={"receipt":proof["receipt"],"kind":proof["kind"],"material":row["material"],"origin_actor":row["actor_id"],"issued":row["quantity"],"consumed":0,"holdings":{_holder_actor(row["actor_id"]):row["quantity"]}}
	return true
static func _movement(lots:Dictionary,escrows:Dictionary,context:Dictionary)->bool:
	# Fold on detached data. A material reserve preserves typed owner and
	# allowed recipient. The domain adapter must authorize the actual escrow.
	var kind:String=context["kind"];var actor:String=context["actor_id"];var target:String=context["recipient"];var escrow:Dictionary=context["escrow"]
	var source:String=_holder_actor(actor);var dest:String="";var escrow_id:String=""
	match kind:
		"material_transfer":
			if not _text(target) or target==actor or not escrow.is_empty():return false
			dest=_holder_actor(target)
		"material_consume":
			if not target.is_empty() or not escrow.is_empty():return false
		"material_reserve":
			if escrow.size()!=2 or not _text(escrow.get("id")) or escrow.get("owner_id")!=actor or not _text(target) or target==actor:return false
			escrow_id=escrow["id"]
			if escrows.has(escrow_id):return false
			escrows[escrow_id]={"owner_id":actor,"recipient":target}
			dest=_holder_escrow(escrow_id)
		"material_release","material_settle":
			if escrow.size()!=2 or not _text(escrow.get("id")) or not _text(escrow.get("owner_id")):return false
			escrow_id=escrow["id"]
			var locked:Dictionary=escrows.get(escrow_id,{})
			if locked.is_empty() or locked["owner_id"]!=escrow["owner_id"]:return false
			if kind=="material_release":
				if actor!=locked["owner_id"] or target!=locked["owner_id"]:return false
			else:
				if actor!=locked["recipient"] or target!=locked["recipient"]:return false
			source=_holder_escrow(escrow_id);dest=_holder_actor(target)
		_:return false
	for move in context["moves"]:
		var lot:Dictionary=lots.get(move["lot"],{})
		if lot.is_empty():return false
		var amount:int=move["quantity"];var held:Dictionary=lot["holdings"]
		if int(held.get(source,0))<amount:return false
		held[source]=int(held[source])-amount
		if held[source]==0:held.erase(source)
		if dest.is_empty():lot["consumed"]+=amount
		else:held[dest]=int(held.get(dest,0))+amount
	if kind in ["material_release","material_settle"]:
		# Terminal release/settlement is all-or-nothing, never strand units.
		for lot in lots.values():
			if lot["holdings"].has(source):return false
		escrows.erase(escrow_id)
	return true
static func _fold(state:Dictionary,registry:Dictionary)->Dictionary:
	if state.size()!=2 or state.get("version")!=VERSION or not state.get("entries") is Array or state["entries"].size()>MAX_EVENTS or not Worker.plain(state) or var_to_bytes(state).size()>MAX_BYTES:return _bad("Некорректный материальный журнал.")
	var lots:Dictionary={};var escrows:Dictionary={};var receipts:Dictionary={};var prior:String="";var last_time:int=-1
	for event in state["entries"]:
		if not event is Dictionary or not Proof.valid(event.get("proof")) or event.get("previous")!=prior or not Proof.sha(event.get("seal")) or event["seal"]!=Proof.seal(event,"seal"):return _bad("Нарушена целостность материального журнала.")
		var proof:Dictionary=event["proof"];var receipt:String=proof["receipt"]
		if receipts.has(receipt) or int(proof["ended_ms"])<last_time:return _bad("Повторная или несвоевременная квитанция.")
		match event.get("type"):
			"award":
				if event.size()!=6 or not _text(event.get("policy")):return _bad("Некорректное начисление.")
				var grants:Array=_grants(proof,event["policy"],registry)
				if grants.is_empty() or event.get("grants")!=grants or not _add_grants(lots,grants,proof):return _bad("Начисление не разрешено.")
			"move":
				if event.size()!=5 or not proof["kind"] in MOVE_KINDS or not _valid_move_context(event.get("context"),proof,prior) or not _movement(lots,escrows,event["context"]):return _bad("Некорректная передача.")
			_:return _bad("Неизвестная операция.")
		receipts[receipt]=true;prior=event["seal"];last_time=int(proof["ended_ms"])
	for lot:Dictionary in lots.values():
		var remaining:int=0
		for amount in lot["holdings"].values():
			if not _amount(amount):return _bad("Некорректный остаток материала.")
			remaining+=amount
		if lot["consumed"]<0 or lot["consumed"]+remaining!=lot["issued"]:return _bad("Нарушено сохранение количества материала.")
	return {"ok":true,"lots":lots,"escrows":escrows,"receipts":receipts}
static func view(state:Dictionary,registry:Dictionary=APPROVED_POLICIES)->Dictionary:
	return _fold(state,registry)
static func append_completed(game,state:Dictionary,capture:Dictionary,registry:Dictionary=APPROVED_POLICIES)->Dictionary:
	if not _fold(state,registry)["ok"] or not capture.get("ok",false) or not capture.get("entry") is Dictionary:return _bad("Нет допустимой операции.")
	var entry:Dictionary=capture["entry"].duplicate(true)
	if entry.has("seal") or entry.has("previous") or not entry.get("proof") is Dictionary or not Proof.latest_committed(game,entry["proof"]):return _bad("Нет актуальной совершённой квитанции.")
	entry["previous"]=_tip(state);entry["seal"]=Proof.seal(entry,"seal")
	var next:Dictionary=state.duplicate(true);next["entries"].append(entry)
	var computed:Dictionary=_fold(next,registry)
	if not computed["ok"]:return computed
	return {"ok":true,"state":next,"lots":computed["lots"],"escrows":computed["escrows"]}
static func validate_loaded(state:Dictionary,activity:Dictionary,actors:Dictionary,actual_escrows:Dictionary={},registry:Dictionary=APPROVED_POLICIES)->bool:
	# Staged save check before replacing live state. Future adapters supply
	# exact active material escrow, never invent a second copy.
	var checked:Dictionary=_fold(state,registry)
	if not checked["ok"] or checked["escrows"]!=actual_escrows:return false
	for event:Dictionary in state["entries"]:
		if not Proof.valid_retained(activity,event["proof"]):return false
		for id in event["proof"]["real_ids"]:
			if not actors.has(id) or not actors[id] is Dictionary or actors[id].get("id")!=id:return false
	for lot:Dictionary in checked["lots"].values():
		for holder in lot["holdings"]:
			if holder.begins_with("actor:"):
				var owner:String=holder.trim_prefix("actor:")
				if not actors.has(owner) or not actors[owner] is Dictionary or actors[owner].get("id")!=owner:return false
			elif holder.begins_with("escrow:"):
				var escrow_id:String=holder.trim_prefix("escrow:")
				if not actual_escrows.has(escrow_id):return false
				for key in ["owner_id","recipient"]:
					var actor_id:String=actual_escrows[escrow_id][key]
					if not actors.has(actor_id) or not actors[actor_id] is Dictionary or actors[actor_id].get("id")!=actor_id:return false
			else:return false
	return true
