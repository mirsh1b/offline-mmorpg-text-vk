extends RefCounted
## Real-human chat uses the existing authenticated Session and Game atomic
## save boundary. Neither gameplay Scheduler time nor NPC chat is touched.
const Chat=preload("res://scripts/coop_human_chat.gd")
const COMMANDS=["human_chat_send"]
var _session:Node
var _revision:int=0
var _identity:Dictionary={}
var _views:Dictionary={}
var _receipts:Dictionary={}
var _writing:bool=false

func _init(session:Node)->void:
	_session=session

func committing()->bool:return _writing

func _frozen(game:Node)->Dictionary:
	# The initial verified loader may supply a proof only before this process
	# has a committed generation. A fresh live snapshot is never a fallback.
	if _session._committed_proof.get("world_nonce")==str(game.world_nonce) and not _session._committed_proof.get("human_chat",{}).is_empty():return _session._committed_proof["human_chat"]
	if _session._committed_generation>0:return {}
	return game._coop_chat_loaded_proof if game._coop_chat_loaded_proof.get("state",{}).get("world_nonce")==str(game.world_nonce) else {}

func refresh()->void:
	var game:Node=_session._g()
	var frozen:Dictionary={}
	var live:Dictionary={}
	var identity:Dictionary={"blocked":true}
	var actors:Array=[]
	if _session._authority() and _session._game_ready() and _session._bind_real_world() and not _session._custody_blocked():
		frozen=_frozen(game);live=game.coop_human_chat_scope()
		if not frozen.is_empty() and not live.is_empty():
			var confirmed:Dictionary=frozen.get("state",{})
			var aid_list:Array=["player"]
			for a in live.get("peer_actors",[]):aid_list.append(a.get("id",""))
			for aid in aid_list:
				var access:Dictionary=Chat.authority(live,aid)
				if access.is_empty() or access!=Chat.authority(confirmed,aid):continue
				actors.append(aid)
				identity[aid]=access
			var presence:Dictionary={}
			for a in [live["player"]]+live["peer_actors"]:presence[a["id"]]=bool(a.get("online",false))
			identity["presence"]=presence
			identity["proof"]=frozen.get("proof",{})
			identity["blocked"]=actors.is_empty()
	if identity==_identity:return
	_identity=identity;_revision+=1
	_views.clear();_receipts.clear()
	for aid in actors:
		var projected:Dictionary=Chat.project(live,frozen["state"],frozen["ledger"],aid,_revision)
		if projected.is_empty():continue
		_views[aid]=projected
		_receipts[aid]=Chat.own_receipt(frozen["ledger"],aid)

func status_for(aid:String,include_view:bool=false)->Dictionary:
	refresh()
	var view:Dictionary=_views.get(aid,{})
	var result:Dictionary={"human_chat_actions":COMMANDS.duplicate(),"human_chat_revision":_revision,"human_chat_blocked":view.is_empty(),"human_chat_receipt":_receipts.get(aid,{}).duplicate(true)}
	if include_view and not view.is_empty():result["view"]=view.duplicate(true)
	return result

func view_for(aid:String)->Dictionary:
	refresh()
	return _views.get(aid,{}).duplicate(true)

func _fail(message:String)->Dictionary:
	return {"ok":false,"error":message}

func _indeterminate(game:Node)->Dictionary:
	# The same durable custody freeze used by Trade also covers an
	# indeterminate human-chat commit: no later save may overwrite the
	# on-disk checkpoint, and all private views stay closed until restart.
	_writing=false
	game._coop_trade_indeterminate=true
	game._activity_clock_error="Не подтверждено сохранение сообщения. Перезапустите хост."
	game.time_scale=0
	refresh()
	return _fail(game._activity_clock_error)

func submit(aid:String,action:String,args:Dictionary)->Dictionary:
	var game:Node=_session._g()
	if not Chat.valid_command(action,args) or not _session._authority() or not _session._game_ready() or _session._custody_blocked() or not game.save_enabled or not aid in ["player",_session._guest_actor_id] or (aid!="player" and not game.coop_controls_actor(aid)):
		return _fail("Чат временно недоступен.")
	refresh()
	if not _views.has(aid) or args["view_revision"]!=_revision:return _fail("Канал изменился. Обновите подтверждённый чат.")
	var frozen:Dictionary=_frozen(game)
	var live:Dictionary=game.coop_human_chat_scope()
	var old:Dictionary=game.coop_human_chat
	if frozen.get("proof",{})!=Chat.proof(old):return _indeterminate(game)
	var ready:Dictionary=Chat.prepare(live,old,aid,args,_revision,Chat.authority(frozen["state"],aid))
	if not ready.get("ok",false):return ready
	var staged:Dictionary=Chat.stage(live,old,ready["context"],_revision)
	if not staged.get("ok",false):return staged
	var generation:int=int(game._save_generation)+1
	var old_generation:int=int(game._save_committed_generation)
	var old_hash:String=game._save_expected_hash
	var destination:String=game._save_absolute()
	_writing=true
	game.coop_human_chat=staged["ledger"]
	var saved:bool=game.save_game()
	if not saved:
		# Only a verified unchanged destination and no committed generation
		# allow restoration of the pre-send in-memory ledger.
		if game._save_committed_generation!=old_generation or game._save_expected_hash!=old_hash or game._file_identity(destination)!=old_hash or not game._save_lease.held(destination):
			return _indeterminate(game)
		game.coop_human_chat=old
		_writing=false
		refresh()
		return _fail("Сообщение не сохранено хозяином.")
	var actual:Dictionary=_session._committed_proof.get("human_chat",{})
	if int(game._save_committed_generation)!=generation or _session._committed_generation!=generation or actual.is_empty() or actual.get("proof")!=staged["token"]["proof"] or actual.get("ledger")!=staged["ledger"]:
		return _indeterminate(game)
	var receipt:Dictionary=Chat.confirm_receipt(actual["ledger"],staged["token"])
	if receipt.is_empty():return _indeterminate(game)
	_writing=false
	refresh()
	# host_saved suppressed scoped views until this exact chat proof passed.
	_session._publish_committed_views(_session._committed_proof)
	return {"ok":true,"receipt":receipt}
