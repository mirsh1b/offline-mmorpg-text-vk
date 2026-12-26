extends Node
## Opt-in trusted LAN/loopback prototype. Only the authoritative host Game
## runs simulation, reserves jobs, grants rewards or writes its dedicated save.
## Guest controls one existing real idle NPC, never the literal player actor.
## No custom guest character, public server, encryption or host save transfer.
signal status_changed
const PROTOCOL:int=1
const ACTIONS:Array=["rest","dungeon","tower"]
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
var mode:String="choose"
var _peer:ENetMultiplayerPeer
var _port:int=7000
var _bind_address:String="127.0.0.1"
var _invite_code:String=""
var _join_code:String=""
var _session_id:String=""
var _epoch:String=""
var _guest_peer_id:int=0
var _guest_actor_id:String=""
var _guest_jobs:Dictionary={}
var _pending_receipts:Array=[]
var _last_receipt:Dictionary={}
var _guest_cache:Dictionary={}
var _mirror:Dictionary={}
var _last_ack:Dictionary={}
var _last_seq:int=0
var _next_seq:int=0
var _pending_command:bool=false
var _revision:int=0
var _elapsed:float=0.0
var _join_elapsed:float=0.0
var _command_elapsed:float=0.0
var _unverified_peer:int=0
var _unverified_elapsed:float=0.0
var _message:String=""
var _host_world_nonce:String=""
var _game:Node
func startup_requires_mode()->bool:
	# Existing headless/visual QA launches keep their historical solo path.
	if "--coop-test-mode" in OS.get_cmdline_user_args():return true
	if DisplayServer.get_name()=="headless":return false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--rubezh-visual="):return false
	var args:PackedStringArray=OS.get_cmdline_args()
	return not "--script" in args and not "-s" in args
func _ready()->void:
	mode="choose" if startup_requires_mode() else "solo"
	multiplayer.peer_connected.connect(_peer_connected)
	multiplayer.peer_disconnected.connect(_peer_disconnected)
	multiplayer.connected_to_server.connect(_connected_to_server)
	multiplayer.connection_failed.connect(_connection_failed)
	multiplayer.server_disconnected.connect(_server_disconnected)
func _g()->Node:
	if not is_instance_valid(_game):_game=get_node_or_null("/root/Game")
	return _game
func _fail(msg:String)->Dictionary:
	_message=msg;status_changed.emit()
	return {"ok":false,"error":msg}
func _token()->String:return Crypto.new().generate_random_bytes(16).hex_encode()
func _private_ipv4(address:String)->bool:
	var p:PackedStringArray=address.split(".")
	if p.size()!=4:return false
	var nums:Array=[]
	for bit in p:
		if not bit.is_valid_int():return false
		var n:int=int(bit)
		if n<0 or n>255 or str(n)!=bit:return false
		nums.append(n)
	return address=="127.0.0.1" or nums[0]==10 or (nums[0]==172 and nums[1]>=16 and nums[1]<=31) or (nums[0]==192 and nums[1]==168) or (nums[0]==169 and nums[1]==254)
func _authority()->bool:return mode=="host" and _peer!=null and multiplayer.is_server()
func _game_ready()->bool:
	var game:Node=_g()
	return is_instance_valid(game) and not game.player.is_empty() and not game.offline_catchup_active and game.activity_scheduler_enabled() and (mode!="host" or game.save_enabled)
func _bind_real_world()->bool:
	if not _game_ready():return false
	var nonce:String=str(_g().world_nonce)
	if nonce.is_empty():return false
	if _host_world_nonce.is_empty():_host_world_nonce=nonce
	return _host_world_nonce==nonce
func start_solo()->Dictionary:
	var game:Node=_g()
	if mode!="choose" or game==null or not game.player.is_empty():return _fail("Режим уже выбран. Для смены мира перезапустите игру.")
	mode="solo"
	var ok:Dictionary=game.coop_begin_local(false)
	if not ok.get("ok",false):mode="choose"
	_message=str(ok.get("error",""));status_changed.emit()
	return ok
func host(port:int=7000,bind_address:String="127.0.0.1")->Dictionary:
	var game:Node=_g()
	if game==null or not mode in ["choose","host"] or _peer!=null:return _fail("Сначала завершите текущую сетевую сессию.")
	bind_address=bind_address.strip_edges()
	if port<1024 or port>65535 or not _private_ipv4(bind_address):return _fail("Нужен локальный IPv4 и порт 1024–65535.")
	if bind_address!="127.0.0.1" and not bind_address in IP.get_local_addresses():return _fail("Адрес привязки должен принадлежать этому компьютеру.")
	if mode=="choose":
		if not game.player.is_empty():return _fail("Хосту нужен отдельный мир. Перезапустите игру.")
		mode="host"
		var ready:Dictionary=game.coop_begin_local(true)
		if not ready.get("ok",false):
			mode="choose";return _fail(str(ready.get("error","Не удалось открыть отдельный мир хоста.")))
	var net:=ENetMultiplayerPeer.new()
	net.set_bind_ip(bind_address)
	var err:int=net.create_server(port,1)
	if err!=OK:return _fail("Не удалось открыть локальный порт: %d."%err)
	_peer=net;multiplayer.multiplayer_peer=_peer
	_port=port;_bind_address=bind_address;_invite_code=_token();_session_id=_token();_epoch="";_guest_peer_id=0;_last_seq=0;_revision=0
	if _invite_code.length()!=32 or _session_id.length()!=32:
		disconnect_session();return _fail("Не удалось создать код локальной сессии.")
	if not game.player.is_empty() and _host_world_nonce!=str(game.world_nonce):
		_guest_actor_id="";_guest_jobs.clear();_pending_receipts.clear();_last_receipt.clear();_guest_cache.clear()
	_host_world_nonce=str(game.world_nonce)
	_unverified_peer=0;_unverified_elapsed=0.0
	_message="Локальный хост запущен. Приглашайте только доверенного гостя."
	status_changed.emit()
	return {"ok":true,"needs_character":game.player.is_empty()}
func join(address:String,port:int,code:String)->Dictionary:
	var game:Node=_g()
	if mode!="choose" or _peer!=null or game==null or not game.player.is_empty():return _fail("Подключайтесь из начального меню без локального мира.")
	address=address.strip_edges();code=code.strip_edges().to_lower()
	if not _private_ipv4(address) or port<1024 or port>65535 or code.length()!=32:return _fail("Нужны локальный IPv4, порт и код хоста.")
	for c in code:
		if not c in "0123456789abcdef":return _fail("Некорректный код хоста.")
	# Client must remain empty, with no simulation, local world load or saves.
	game.set_process(false);game.save_enabled=false
	var net:=ENetMultiplayerPeer.new()
	var err:int=net.create_client(address,port)
	if err!=OK:return _fail("Не удалось подключиться: %d."%err)
	_peer=net;multiplayer.multiplayer_peer=_peer
	mode="joining";_port=port;_bind_address=address;_join_code=code;_join_elapsed=0.0
	_epoch="";_session_id="";_next_seq=0;_pending_command=false;_mirror.clear();_last_ack.clear();_last_receipt.clear()
	_message="Подключаемся к хосту…";status_changed.emit()
	return {"ok":true,"pending":true}
func disconnect_session()->void:
	var old_mode:String=mode
	if old_mode=="host":
		var game:Node=_g()
		if game!=null:game.coop_set_controlled_actor("")
		_guest_peer_id=0;_epoch="";_invite_code="";_session_id="";_last_seq=0
	else:
		mode="choose";_mirror.clear();_last_ack.clear();_last_receipt.clear();_guest_actor_id="";_epoch="";_session_id="";_join_code="";_pending_command=false
	var old:ENetMultiplayerPeer=_peer;_peer=null
	if old!=null:old.close()
	multiplayer.multiplayer_peer=OfflineMultiplayerPeer.new()
	_message="Сеть отключена; мир хоста сохранён отдельно." if old_mode=="host" else "Соединение закрыто."
	status_changed.emit()
func _peer_connected(id:int)->void:
	# Connection alone conveys no actor or world access.
	if _authority() and id!=1:
		_unverified_peer=id;_unverified_elapsed=0.0;_message="Ожидается код приглашения."
func _peer_disconnected(id:int)->void:
	if not _authority():return
	if id==_unverified_peer:_unverified_peer=0
	if id!=_guest_peer_id:return
	_guest_peer_id=0;_epoch="";_last_seq=0
	var game:Node=_g()
	if game!=null:game.coop_set_controlled_actor("")
	_message="Гость отключён. Его реальный герой возвращён миру."
	status_changed.emit()
func _connected_to_server()->void:
	if mode=="joining":_rpc_hello.rpc_id(1,PROTOCOL,_join_code)
func _connection_failed()->void:
	if mode=="joining":
		disconnect_session();_message="Хост недоступен.";status_changed.emit()
func _server_disconnected()->void:
	if mode in ["joining","guest"]:
		disconnect_session();_message="Хост отключился или отклонил сессию.";status_changed.emit()
func _team_member(id:String)->bool:
	var game:Node=_g()
	for membership in game.team_arena_data.get("membership",{}).values():
		if membership is Dictionary and membership.has(id):return true
	return false
func _has_membership_request(id:String)->bool:
	# A guild manager can accept an existing application asynchronously
	# without reserving the applicant. Never assign such a hero to a guest.
	# Party/team acceptance also reserves its actual applicant in GroupTiming.
	var game:Node=_g()
	for guild in game.guilds:
		for request in guild.get("applications",[]):
			if request is Dictionary and request.get("actor_id")==id:return true
	for party in game.parties:
		for request in party.get("applications",[]):
			if request is Dictionary and request.get("actor_id")==id:return true
	for teams in game.team_arena_data.get("teams",{}).values():
		if not teams is Dictionary:continue
		for team in teams.values():
			for request in team.get("applications",[]):
				if request is Dictionary and request.get("actor_id")==id:return true
	return false
func _eligible(a:Dictionary,reconnect:bool=false)->bool:
	var game:Node=_g();var id:String=str(a.get("id",""))
	if id.is_empty() or id=="player" or not bool(a.get("online",false)) or not str(a.get("guild_id","")).is_empty() or not str(a.get("party_id","")).is_empty() or _team_member(id):return false
	if game.actor_in_manual_battle(id) or _has_membership_request(id):return false
	if not reconnect and (game.activity_busy(id) or game.energy_of(a)<10):return false
	return true
func _choose_guest()->Dictionary:
	var game:Node=_g()
	if not _guest_actor_id.is_empty():
		var prior:Dictionary=game.get_actor(_guest_actor_id)
		# Never silently reassign a reconnecting guest to another character.
		return prior if _eligible(prior,true) else {}
	var candidates:Array=[]
	for a in game.npcs:
		if _eligible(a):candidates.append(a)
	candidates.sort_custom(func(a,b):
		if int(a.get("level",1))!=int(b.get("level",1)):return int(a.get("level",1))<int(b.get("level",1))
		return str(a["id"])<str(b["id"]))
	return candidates[0] if not candidates.is_empty() else {}
@rpc("any_peer","call_remote","reliable")
func _rpc_hello(version:int,code:String)->void:
	var sender:int=multiplayer.get_remote_sender_id()
	if not _authority() or sender<=1:return
	var game:Node=_g()
	# An already authenticated peer cannot reset authority/sequence by
	# replaying a hello. A new peer gets no state before exact validation.
	if sender==_guest_peer_id:return
	if version!=PROTOCOL or code!=_invite_code or not _bind_real_world() or _custody_blocked() or _guest_peer_id!=0:
		_peer.disconnect_peer(sender);return
	var a:Dictionary=_choose_guest()
	if a.is_empty():
		_peer.disconnect_peer(sender);_message="Нет доступного героя для подключения.";status_changed.emit();return
	_guest_actor_id=str(a["id"]);_guest_peer_id=sender;_unverified_peer=0;_last_seq=0;_last_ack.clear();_epoch=_token()
	if _epoch.length()!=32:
		_guest_peer_id=0;_peer.disconnect_peer(sender);return
	game.coop_set_controlled_actor(_guest_actor_id)
	_guest_cache=_actor_view(a)
	_message="Гость управляет реальным героем "+str(a.get("nick",""))+"."
	_rpc_welcome.rpc_id(sender,PROTOCOL,_session_id,_epoch,_guest_actor_id)
	_send_snapshot()
	status_changed.emit()
@rpc("authority","call_remote","reliable")
func _rpc_welcome(version:int,session:String,epoch:String,actor_id:String)->void:
	if mode!="joining" or multiplayer.get_remote_sender_id()!=1 or version!=PROTOCOL or session.length()!=32 or epoch.length()!=32 or actor_id.is_empty() or actor_id=="player":return
	mode="guest";_session_id=session;_epoch=epoch;_guest_actor_id=actor_id;_join_code="";_next_seq=0;_pending_command=false;_revision=-1
	_message="Подключён отдельный настоящий герой мира хоста."
	status_changed.emit()
func _actor_view(a:Dictionary)->Dictionary:
	if a.is_empty():return {}
	return {"id":str(a.get("id","")),"nick":str(a.get("nick","")),"class_id":str(a.get("class_id","")),"level":int(a.get("level",1)),"xp":int(a.get("xp",0)),"gold":int(a.get("gold",0)),"energy":int(_g().energy_of(a)),"max_energy":100,"rating":int(a.get("rating",1000)),"tower":int(a.get("tower",0))}
func _world_view()->Dictionary:
	var game:Node=_g()
	if not _game_ready():return {}
	return {"server_name":str(game.server_name),"time_min":float(game.time_min),"now_ms":Scheduler.now_ms(game),"speed":int(game.time_scale),"online":int(game.online_count()),"npc_count":game.npcs.size(),"revision":_revision,"canonical_seq":int(game.activity_data.get("seq",0)),"last_completed_ms":int(game.activity_data.get("last_completed_ms",0))}
func _pending_save()->bool:
	var game:Node=_g()
	return _game_ready() and bool(game.activity_status().get("pending_save",false))
func _custody_blocked()->bool:
	var game:Node=_g()
	return _pending_save() or not _pending_receipts.is_empty() or (is_instance_valid(game) and not game._activity_clock_error.is_empty())

func _send_snapshot()->void:
	if not _authority() or _guest_peer_id<=1:return
	if not _bind_real_world():
		# An unexpectedly replaced world cannot be exposed under the old
		# authentication/session identity.
		disconnect_session();_message="Мир хоста изменён. Нужна новая сессия.";status_changed.emit();return
	var game:Node=_g();var pending:bool=_custody_blocked()
	var a:Dictionary=game.get_actor(_guest_actor_id)
	if a.is_empty():return
	_revision+=1
	if not pending:_guest_cache=_actor_view(a)
	var info:Dictionary={"actor":_guest_cache.duplicate(true),"world":_world_view(),"activity":game.activity_status(_guest_actor_id),"pending_save":pending,"last_receipt":_last_receipt.duplicate(true),"supported_actions":ACTIONS.duplicate(),"message":str(game._activity_clock_error) if not game._activity_clock_error.is_empty() else ("Результат ожидает сохранения." if pending else "")}
	_rpc_snapshot.rpc_id(_guest_peer_id,_session_id,_epoch,_revision,info)
@rpc("authority","call_remote","reliable")
func _rpc_snapshot(session:String,epoch:String,revision:int,info:Dictionary)->void:
	if mode!="guest" or multiplayer.get_remote_sender_id()!=1 or session!=_session_id or epoch!=_epoch or revision<=_revision:return
	if not info.get("actor") is Dictionary or info["actor"].get("id")!=_guest_actor_id or not info.get("world") is Dictionary or not info.get("activity") is Dictionary or not info.get("pending_save") is bool:return
	_revision=revision;_mirror=info.duplicate(true)
	if info.get("last_receipt") is Dictionary:_last_receipt=info["last_receipt"].duplicate(true)
	status_changed.emit()
func _valid_action(action:String,args:Dictionary)->bool:
	if action=="rest":return args.size()==1 and args.get("minutes") is int and int(args["minutes"]) in range(5,16)
	return action in ["dungeon","tower"] and args.is_empty()
func submit(action:String,args:Dictionary={})->Dictionary:
	if mode!="guest" or _peer==null or _pending_command or _epoch.is_empty() or _mirror.is_empty():return _fail("Нет готового подключения к хосту.")
	if not _valid_action(action,args):return _fail("Эта команда не поддерживается гостем.")
	if bool(_mirror.get("pending_save",false)):return _fail("Хост сохраняет результат.")
	_next_seq+=1;_pending_command=true;_command_elapsed=0.0
	_rpc_command.rpc_id(1,_session_id,_epoch,_next_seq,action,args)
	status_changed.emit()
	return {"ok":true,"pending":true,"request_seq":_next_seq}
func _ack(seq:int,ok:bool,msg:String,job_id:String="")->void:
	_last_ack={"ok":ok,"error":msg,"request_seq":seq,"job_id":job_id,"durable_reservation":ok}
	if _authority() and _guest_peer_id>1:_rpc_ack.rpc_id(_guest_peer_id,_session_id,_epoch,_last_ack)
	status_changed.emit()
@rpc("any_peer","call_remote","reliable")
func _rpc_command(session:String,epoch:String,seq:int,action:String,args:Dictionary)->void:
	var sender:int=multiplayer.get_remote_sender_id()
	if not _authority() or sender<=1 or sender!=_guest_peer_id or session!=_session_id or epoch!=_epoch:return
	# Do not replay an old network command. Repeated last seq gets the actual
	# previous acknowledgment, never a new reservation/reward.
	if seq==_last_seq and not _last_ack.is_empty():
		_rpc_ack.rpc_id(sender,_session_id,_epoch,_last_ack);return
	if seq<1 or seq>1000000000 or seq!=_last_seq+1:return
	_last_seq=seq
	var game:Node=_g()
	if not _valid_action(action,args):_ack(seq,false,"Недопустимая команда гостя.");return
	if not _game_ready() or _pending_save() or not _pending_receipts.is_empty() or not game._activity_clock_error.is_empty() or not game.manual_pending.is_empty():
		_ack(seq,false,"Мир хоста временно недоступен.");return
	var a:Dictionary=game.get_actor(_guest_actor_id)
	if not _eligible(a,true) or not game.coop_controls_actor(_guest_actor_id) or game.activity_busy(_guest_actor_id):
		_ack(seq,false,"Ваш настоящий герой недоступен или занят.");return
	game.coop_set_dispatch_actor(_guest_actor_id)
	var started:Dictionary={}
	match action:
		"rest":started=game.activity_start_rest(a,"rest",int(args["minutes"]))
		"dungeon":started=game.activity_start_solo(a,"dungeon",{"dungeon_id":0,"stage":1,"difficulty":"normal"},true,false)
		"tower":started=game.activity_start_solo(a,"tower",{"floor":int(a.get("tower",0))+1},true,false)
	game.coop_set_dispatch_actor("")
	if not started.get("ok",false) or not started.get("pending",false) or not started.get("job_id") is String:
		_ack(seq,false,str(started.get("error","Действие недоступно.")));return
	var id:String=started["job_id"];var job:Dictionary=Scheduler.job(game,id)
	if job.is_empty() or job.get("context",{}).get("actor_id")!=_guest_actor_id or job.get("real_ids",[])!=[_guest_actor_id]:
		if not Scheduler.rollback_start(game,id):game._activity_clock_error="Не удалось вернуть неверный резерв гостя."
		_ack(seq,false,"Не удалось подтвердить реальный резерв.");return
	# Only host writes. Publish reservation acknowledgment AFTER real save;
	# unpublished reservation is rollbackable in this exact same transaction.
	if not game.save_enabled or not game.save_game():
		var rolled:bool=Scheduler.rollback_start(game,id)
		if not rolled:game._activity_clock_error="Не удалось вернуть резерв гостя."
		_ack(seq,false,"Не удалось сохранить резерв гостя.");return
	_guest_jobs[id]={"actor_id":_guest_actor_id,"request_seq":seq,"kind":str(job["kind"])}
	_ack(seq,true,"",id);_send_snapshot()
@rpc("authority","call_remote","reliable")
func _rpc_ack(session:String,epoch:String,ack:Dictionary)->void:
	if mode!="guest" or multiplayer.get_remote_sender_id()!=1 or session!=_session_id or epoch!=_epoch or ack.get("request_seq")!=_next_seq:return
	_last_ack=ack.duplicate(true);_pending_command=false
	_message="Резерв сохранён на хосте." if ack.get("ok",false) else str(ack.get("error","Команда отклонена."))
	status_changed.emit()
func host_set_speed(mult:int)->Dictionary:
	var game:Node=_g()
	if mode!="host" or not _game_ready() or not mult in [0,1,5,20] or not game._activity_clock_error.is_empty():return _fail("Скорость меняет только действующий хост.")
	game.set_speed(mult)
	_send_snapshot();status_changed.emit()
	return {"ok":true,"speed":int(game.time_scale)}
# Called only by actual Game canonical completion after real receipt append.
# A guest result is staged, never sent before the exact verified host commit.
func observe_guest_completion(completion:Dictionary)->bool:
	if mode!="host":return false
	var id:String=str(completion.get("job_id",""))
	if not _guest_jobs.has(id):return false
	var game:Node=_g();var held:Dictionary=_guest_jobs[id];var outcome:Dictionary=completion.get("outcome",{})
	var ring:Array=game.activity_data.get("receipts",[])
	if ring.is_empty() or ring[-1].get("id")!=id or ring[-1].get("kind")!=held["kind"] or ring[-1].get("end_ms")!=completion.get("ended_ms") or outcome.get("actor_id")!=held["actor_id"]:
		_message="Не удалось подтвердить квитанцию гостя."
		game._activity_clock_error="Нарушена каноническая квитанция гостя."
		# Never expose a mutable guest state or permit another command after
		# failed receipt custody. Keep the actual canonical world for recovery.
		return true
	var receipt:Dictionary=ring[-1].duplicate(true)
	var actual:Dictionary=outcome.get("result",{})
	var projected:Dictionary={}
	for key in ["ok","won","winner","rounds","minutes","restored","canonical_job_id","canonical_duration_ms","ended_ms","title"]:
		if actual.has(key):projected[key]=actual[key]
	var reward:Variant=actual.get("reward",{})
	if reward is Dictionary and not reward.is_empty():
		var safe:Dictionary={}
		for key in ["gold","xp"]:
			if reward.has(key):safe[key]=reward[key]
		if reward.get("items") is Array:safe["item_count"]=reward["items"].size()
		projected["reward"]=safe
	var events:Variant=actual.get("events",[])
	if events is Array:
		projected["event_count"]=events.size()
		if events.size()<=256 and Worker.plain(events):projected["events"]=events.duplicate(true);projected["events_digest"]=Worker.digest(events)
		else:projected["events_omitted"]=true
	receipt["actor_id"]=held["actor_id"];receipt["request_seq"]=held["request_seq"];receipt["durable"]=false;receipt["result"]=projected
	_pending_receipts.append({"required_generation":int(game._save_generation)+1,"receipt":receipt})
	return true
# Actual Game coordinator hook after successful atomic rename/generation.
func host_saved(generation:int,snapshot:Dictionary)->void:
	if mode!="host" or _pending_receipts.is_empty():return
	var kept:Array=[];var invalid:bool=false
	for p in _pending_receipts:
		if generation<int(p["required_generation"]):
			kept.append(p);continue
		var r:Dictionary=p["receipt"].duplicate(true)
		# Generation alone is not proof: confirm the canonical row was
		# retained in the EXACT frozen, verified, atomically committed state.
		var expected:Dictionary={}
		for key in ["id","seq","kind","end_ms","digest"]:expected[key]=r[key]
		var rows:Variant=snapshot.get("receipts",[])
		var found:Array=[]
		if rows is Array and snapshot.get("world_nonce")==_host_world_nonce:
			for row in rows:
				if row is Dictionary and row.get("id")==r["id"]:found.append(row)
		if found!=[expected]:
			kept.append(p);invalid=true;continue
		r["durable"]=true;_last_receipt=r;_guest_jobs.erase(str(r["id"]))
	_pending_receipts=kept
	if invalid:
		_message="Не удалось подтвердить сохранённую квитанцию гостя."
		_g()._activity_clock_error="Нарушена связь квитанции гостя и сохранённого мира."

func local_world_actions_allowed()->bool:return mode=="solo" or (mode=="host" and _g()!=null and _g().save_enabled)
func world_replacement_allowed()->bool:
	# A live client cannot load an unrelated local Game. Host keeps its
	# world until all attached/pending guest custody is resolved.
	if mode in ["joining","guest"]:return false
	return mode!="host" or (_peer==null and _guest_peer_id==0 and _guest_jobs.is_empty() and _pending_receipts.is_empty())
func status()->Dictionary:
	var game:Node=_g()
	var info:Dictionary={"mode":mode,"connected":mode=="guest" or (mode=="host" and _guest_peer_id>1),"listening":_authority(),"world_ready":_game_ready() if mode in ["host","solo"] else not _mirror.is_empty(),"needs_character":mode=="host" and game!=null and game.player.is_empty(),"message":_message,"port":_port,"bind_address":_bind_address,"invite_code":_invite_code if mode=="host" else "","actor_id":_guest_actor_id if mode=="guest" else "player" if mode in ["host","solo"] else "","actor":{},"guest_actor":{},"world":{},"activity":{},"pending_save":false,"pending_command":_pending_command,"last_ack":_last_ack.duplicate(true),"last_receipt":_last_receipt.duplicate(true),"supported_actions":ACTIONS.duplicate() if mode=="guest" else []}
	if mode in ["host","solo"] and _game_ready():
		info["actor"]=_actor_view(game.player);info["world"]=_world_view();info["activity"]=game.activity_status();info["pending_save"]=_pending_save()
		if mode=="host" and not _guest_actor_id.is_empty():
			if not _custody_blocked():_guest_cache=_actor_view(game.get_actor(_guest_actor_id))
			info["guest_actor"]=_guest_cache.duplicate(true)
	elif mode=="guest":
		for key in ["actor","world","activity","pending_save"]:
			if _mirror.has(key):info[key]=_mirror[key]
		if not str(_mirror.get("message","")).is_empty():info["message"]=_mirror["message"]
	return info
func _process(delta:float)->void:
	if mode=="joining":
		_join_elapsed+=delta
		if _join_elapsed>10.0:disconnect_session();_message="Не получено подтверждение хоста.";status_changed.emit()
	elif mode=="guest" and _pending_command:
		_command_elapsed+=delta
		if _command_elapsed>12.0:
			_pending_command=false;_message="Ответ не подтверждён. Проверьте текущее действие; команда не повторена.";status_changed.emit()
	elif _authority():
		if _unverified_peer>1:
			_unverified_elapsed+=delta
			if _unverified_elapsed>5.0:
				var id:int=_unverified_peer;_unverified_peer=0;_peer.disconnect_peer(id)
		_elapsed+=delta
		if _elapsed>=0.25:
			_elapsed=0.0
			_send_snapshot()
			status_changed.emit()
func _exit_tree()->void:
	if _peer!=null:_peer.close()
