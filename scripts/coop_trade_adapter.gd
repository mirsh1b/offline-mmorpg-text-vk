extends RefCounted
## Future co-op direct trade bridge. Session is the only caller; clients
## cannot supply source/counterparty identities, clocks, inventory or receipts.
## No scheduler job, auction sample, mint, or replacement of Game.player.
const Trade=preload("res://scripts/peer_trade.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Economy=preload("res://scripts/economy.gd")
const MarketCustody=preload("res://scripts/market_provenance.gd")
const Commands=["trade_open","trade_view","trade_edit","trade_consent","trade_cancel","trade_receipt","trade_latest_receipt"]
const DisplayFields=["name","slot","level","rarity","main_stats","bonus_stats","stats","upgrade","icon","affinity","special_affix","set_id","set_name","set_family","weapon_type","unique","special"]
var _game:Node
var _session:Node
var _service=Trade.new()
var _offer_id:String=""
var _offer_signature:String=""
var _view_changed:bool=false
var _committing:bool=false
var _nonce:String=""
var _world:String=""

static func _bad(error:String)->Dictionary:return {"ok":false,"error":error}
static func _text(v:Variant)->bool:return v is String and not v.is_empty() and v.length()<=256
static func _keys(args:Dictionary,keys:Array)->bool:
	if args.size()!=keys.size():return false
	for k in keys:
		if not args.has(k):return false
	return true

static func valid_command(action:String,args:Dictionary)->bool:
	match action:
		"trade_open","trade_view","trade_latest_receipt":return args.is_empty()
		"trade_receipt":return _keys(args,["receipt_id"]) and _text(args.receipt_id)
		"trade_edit":
			if not _keys(args,["offer_id","revision","item_ids","gold"]) or not args.item_ids is Array or args.item_ids.size()>Trade.MAX_ITEMS or not args.gold is int or args.gold<0 or args.gold>Economy.MAX_BALANCE:return false
			var seen:Array=[]
			for id in args.item_ids:
				if not _text(id) or id in seen:return false
				seen.append(id)
		"trade_consent":
			if not _keys(args,["offer_id","revision","digest"]) or not Trade._hex(args.digest,64):return false
		"trade_cancel":
			if not _keys(args,["offer_id","revision"]):return false
		_:return false
	return Trade._offer_id(args.offer_id) and args.revision is int and args.revision>=1 and args.revision<Trade.MAX_SEQ

static func registered_ids(accounts:Dictionary)->Array:
	# The local host is a real human but not a remote account. Include the
	# saved peer account even while disconnected for historical receipts.
	return ["player"]+accounts.keys()

func bind(game:Node,session:Node,nonce:String)->bool:
	if not is_instance_valid(game) or not is_instance_valid(session) or not _nonce.is_empty() or not Trade._hex(nonce,32):return false
	_game=game;_session=session;_nonce=nonce;_world=str(game.world_nonce)
	return _service.bind(game.coop_trade,nonce,Callable(self,"_context"),Callable(game,"get_actor"),Callable(self,"_commit"))

func committing()->bool:return _committing
func active_offer()->String:return _offer_id
func take_view_change()->bool:
	var changed:bool=_view_changed;_view_changed=false
	return changed

func _observe_offer(result:Dictionary)->void:
	var signature:String=_offer_signature
	if result.has("offer"):
		var raw:Dictionary=result.offer
		signature="" if raw.is_empty() else Worker.digest([raw.offer_id,raw.revision,raw.accepted_a,raw.accepted_b,raw.assets_current,raw.can_accept])
	elif _offer_id.is_empty():signature=""
	if signature!=_offer_signature:
		_offer_signature=signature;_view_changed=true

func _context()->Dictionary:
	if not is_instance_valid(_game) or not is_instance_valid(_session) or not _game._coop_v5 or _world.is_empty() or str(_game.world_nonce)!=_world:return {}
	var registered:Array=registered_ids(_game.coop_accounts)
	var actors:Array=[_game.player]+_game.npcs+_game.peer_actors
	var sessions:Dictionary={};var busy:Dictionary={}
	if _session._authority() and _session._game_ready() and _session._host_world_nonce==_world and not _session._registering_peer and _session._guest_peer_id>1 and _game.coop_controls_actor(_session._guest_actor_id):
		var peer:Dictionary=_game.get_actor(_session._guest_actor_id)
		if not peer.is_empty() and bool(peer.get("online",false)):
			sessions["player"]=_nonce
			# Internal nonsecret session generation; NO account token.
			sessions[_session._guest_actor_id]=_session._epoch
	for id in registered:
		var actor:Dictionary=_game.get_actor(id)
		if not actor.is_empty() and (_game.activity_data.get("busy",{}).has(id) or _game.activity_data.get("defense_busy",{}).has(id) or _game.actor_in_manual_battle(id) or _game.reserved_group_energy(actor)>0 or actor.has("activity_economy_hold")):
			busy[id]=true
	var allowed:bool=sessions.size()==2 and _game.save_enabled and not _game.offline_catchup_active and not _game._coop_trade_indeterminate and not _session._custody_blocked() and not _committing
	return {"actors":actors,"guilds":_game.guilds,"auction":_game.auction_state,"registered":registered,"sessions":sessions,"busy":busy,"can_mutate":allowed,"now_ms":Time.get_ticks_msec(),"world_ms":Scheduler.now_ms(_game)}

# The latest committed receipt's physical evidence is private, made from the
# exact capture BEFORE SaveWorker writes. Later saves may legitimately move
# or sell that historical item: only a newly settled trade asserts custody
# matching its receipt. No raw inventory or full ledger is sent to guests.
static func frozen_proof(snapshot:Dictionary)->Dictionary:
	var state:Variant=snapshot.get("coop_trade",{})
	if not state is Dictionary or not state.get("receipts") is Array:return {}
	var hash:String=Worker.digest(state)
	if hash.is_empty():return {}
	var rows:Array=state.receipts
	if not rows.is_empty() and not rows.back() is Dictionary:return {}
	var last:Dictionary=rows.back().duplicate(true) if not rows.is_empty() else {}
	var proof:Dictionary={"ledger_digest":hash,"next_seq":state.get("next_seq",0),"receipt":last,"gold":{},"custody":{}}
	if last.is_empty():return proof
	var humans:Dictionary={}
	for actor in [snapshot.get("player",{})]+snapshot.get("peer_actors",[]):
		if not actor is Dictionary or not actor.get("id") is String or humans.has(actor.id):return {}
		humans[actor.id]=actor
	for id in [last.actor_a,last.actor_b]:
		if not humans.has(id):return {}
		proof.gold[id]=humans[id].get("gold")
	for spec in [[last.give_a,last.actor_b],[last.give_b,last.actor_a]]:
		var dest:Dictionary=humans[spec[1]]
		for row in spec[0].items:
			var matches:Array=[]
			for item in dest.get("inventory",[]):
				if item is Dictionary and item.get("id")==row.id:matches.append(item)
			if matches.size()==1:
				var item:Dictionary=matches[0]
				proof.custody[row.id]={"owner_id":item.get("owner_id",""),"digest":Worker.digest(item)}
	return proof

static func _expected(state:Dictionary)->Dictionary:
	if state.get("receipts",[]).is_empty():return {}
	var r:Dictionary=state.receipts.back();var custody:Dictionary={}
	for spec in [[r.give_a,r.after_a,r.actor_b],[r.give_b,r.after_b,r.actor_a]]:
		for row in spec[0].items:custody[row.id]={"owner_id":spec[2],"digest":spec[1][row.id]}
	var gold:Dictionary={};gold[r.actor_a]=r.gold_after_a;gold[r.actor_b]=r.gold_after_b
	return {"ledger_digest":Worker.digest(state),"next_seq":state.next_seq,"receipt":r.duplicate(true),"gold":gold,"custody":custody}

func _indeterminate()->Dictionary:
	# Never tell the service to restore old actors if the rename may already
	# have committed. All later writes, simulation and reload/reset are held.
	_game._coop_trade_indeterminate=true
	_game._activity_clock_error="Не подтверждено атомарное сохранение обмена. Перезапустите хост; не повторяйте обмен."
	_game.time_scale=0;_game.set_process(false)
	_committing=false
	return {"status":"indeterminate"}

func _commit()->Variant:
	# Callback only from the locked service, after actual staged transfer and
	# insertion of its new row. It is synchronous, with no await/signal.
	var ctx:Dictionary=_context()
	if not ctx.get("can_mutate",false):return false
	# Never combine with an active or unresolved manual journal.
	if not _game.manual_pending.is_empty() or str(_game._journal_expected_hash)!="missing":return false
	var state:Dictionary=_game.coop_trade
	if not Trade.valid_state(state,ctx.registered,ctx.world_ms):return false
	var expected:Dictionary=_expected(state)
	if expected.is_empty() or expected.ledger_digest.is_empty():return false
	var actors:Dictionary={}
	for actor in ctx.actors:
		if not actor is Dictionary or not actor.get("id") is String or actors.has(actor.id):return false
		actors[actor.id]=actor
	if not MarketCustody.custody(actors,ctx.guilds,ctx.auction).get("ok",false):return false
	# Verify the pre-write capture matches the actual latest receipt's two
	# physical destinations and balances before even asking the real writer.
	var live:Dictionary={"coop_trade":state,"player":_game.player,"peer_actors":_game.peer_actors}
	if frozen_proof(live)!=expected:return false
	var prior:int=int(_game._save_committed_generation)
	var prior_hash:String=str(_game._save_expected_hash)
	var generation:int=int(_game._save_generation)+1
	_committing=true
	var saved:bool=_game.save_game()
	if not saved and int(_game._save_committed_generation)==prior and str(_game._save_expected_hash)==prior_hash and _game._file_identity(_game._save_absolute())==prior_hash:
		# Game's false-before-rename paths do not alter its durable identity.
		# Only this path permits a complete service rollback.
		_committing=false;return false
	var committed:Dictionary=_session._committed_proof
	if not saved or int(_game._save_committed_generation)!=generation or _session._committed_generation!=generation or committed.get("world_nonce")!=_world or committed.get("trade")!=expected:
		return _indeterminate()
	# The verified temporary blob has been atomically renamed; independently
	# compare the actual durable path hash to the writer's committed hash.
	# A mismatch after rename is NOT a failed transaction we may roll back.
	var hash:String=str(_game._save_expected_hash)
	if not Trade._hex(hash,64) or _game._file_identity(_game._save_absolute())!=hash or str(_game._journal_expected_hash)!="missing" or _game._file_identity(_game._save_absolute()+".manual")!="missing" or not _game._activity_clock_error.is_empty():
		return _indeterminate()
	_committing=false
	return true

static func _display(items:Array,own:bool)->Array:
	var out:Array=[]
	for item in items:
		var row:Dictionary={}
		for key in DisplayFields:
			if item.has(key):
				var value:Variant=item[key]
				row[key]=value.duplicate(true) if value is Array or value is Dictionary else value
		if own:row["id"]=item.get("id","")
		out.append(row)
	return out

static func _project(result:Dictionary,actor_id:String)->Dictionary:
	# The party may inspect only expressly offered item display + gold. Raw
	# origin IDs/other wallet or full inventory of the other party are never
	# included in a proposal. A committed receipt is pair-only; transferred
	# item IDs belong to one or the other party before/after this actual move.
	if not result.get("ok",false):return _bad(str(result.get("error","unavailable")))
	if result.has("receipt"):return result.duplicate(true)
	if not result.has("offer"):return result.duplicate(true)
	var raw:Dictionary=result.offer
	if raw.is_empty():return {"ok":true,"offer":{}}
	if not actor_id in [raw.actor_a,raw.actor_b]:return _bad("unavailable")
	var out:Dictionary={}
	for key in ["offer_id","revision","actor_a","actor_b","digest","expires_at","accepted_a","accepted_b","assets_current","can_accept"]:out[key]=raw[key]
	for spec in [["a",raw.actor_a],["b",raw.actor_b]]:
		var suffix:String=spec[0];var own:bool=actor_id==spec[1]
		var side:Dictionary=raw["give_"+suffix]
		out["give_"+suffix]={"gold":side.gold,"items":_display(raw["items_"+suffix],own)}
	return {"ok":true,"offer":out}

func execute(actor_id:String,action:String,args:Dictionary)->Dictionary:
	# Only Session calls, with server-authenticated guest or the actual host.
	var ctx:Dictionary=_context()
	if not valid_command(action,args) or not ctx.get("can_mutate",false) or not ctx.sessions.has(actor_id):return _bad("unavailable")
	var other:String="player" if actor_id!="player" else str(_session._guest_actor_id)
	if other==actor_id or not ctx.sessions.has(other):return _bad("unavailable")
	var result:Dictionary={}
	match action:
		"trade_open":
			# A stale/expired pair must be re-created, never silently accepted.
			result=_service.open_offer(actor_id,other)
			if result.get("ok",false):_offer_id=result.offer.offer_id
		"trade_view":
			if _offer_id.is_empty():result={"ok":true,"offer":{}}
			else:
				result=_service.view_offer(actor_id,_offer_id)
				if not result.get("ok",false):
					_offer_id="";result={"ok":true,"offer":{}}
		"trade_edit":result=_service.set_offer(actor_id,args.offer_id,args.revision,args.item_ids,args.gold)
		"trade_consent":
			result=_service.consent(actor_id,args.offer_id,args.revision,args.digest)
			if result.get("error","")=="commit_indeterminate" and not _game._coop_trade_indeterminate:_indeterminate()
			if result.get("committed",false) and _offer_id==args.offer_id:_offer_id=""
		"trade_cancel":
			result=_service.cancel(actor_id,args.offer_id,args.revision)
			if result.get("cancelled",false) and _offer_id==args.offer_id:_offer_id=""
		"trade_receipt":result=_service.receipt_view(actor_id,args.receipt_id)
		"trade_latest_receipt":
			# The first consenter may not have received the second party's
			# successful ACK. Read the actual retained durable pair receipt
			# without re-submitting either person's consent or changing state.
			result=_bad("no_receipt")
			var rows:Array=_game.coop_trade.receipts
			for i in range(rows.size()-1,-1,-1):
				var row:Dictionary=rows[i]
				if [row.actor_a,row.actor_b].has(actor_id) and [row.actor_a,row.actor_b].has(other):
					result=_service.receipt_view(actor_id,row.id);break
	_observe_offer(result)
	return _project(result,actor_id)
