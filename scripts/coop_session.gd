extends Node
## Opt-in trusted LAN/loopback prototype. Only the authoritative host Game
## runs simulation, reserves jobs, grants rewards or writes its dedicated save.
## StageA: one distinct created durable human peer in a dedicated v5 world.
## Trusted Radmin/explicit LAN only; never transmit a host save or credentials.
signal status_changed
const PROTOCOL:int=3
const CoopSocial=preload("res://scripts/coop_social.gd")
const CoopBattle=preload("res://scripts/coop_battle_contract.gd")
const SharedBattle=preload("res://scripts/coop_shared_battle.gd")
const HumanChat=preload("res://scripts/coop_human_chat.gd")
const HumanChatSession=preload("res://scripts/coop_human_chat_session.gd")
const ACTIONS:Array=["rest","sleep","dungeon","tower","pack_open","pack_buy","equip","quick_equip","unequip","upgrade","sell","sell_rarity","buy_gear","buy_crystals","daily","collection_claim","tower_claim","auction_list","auction_buy","auction_bid","auction_cancel","auction_claim","cosmetic_equip","title_equip"]+CoopSocial.ACTIONS
const CoopEconomy=preload("res://scripts/coop_economy.gd")
const CoopTrade=preload("res://scripts/coop_trade_adapter.gd")
const Accounts=preload("res://scripts/coop_accounts.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
var mode:String="choose"
var _peer:ENetMultiplayerPeer
var _port:int=7000
var _bind_address:String="127.0.0.1"
var _invite_code:String=""
var _join_code:String=""
var _join_account:String=""
var _join_token:String=""
var _credential:Dictionary={}
var _registration_candidate:String=""
var _registration_token:String=""
var _registering_peer:bool=false
var _registration_dispatch:Dictionary={}
var _committed_proof:Dictionary={}
var _committed_generation:int=0
var _pending_market_events:Array=[]
var _pending_social:Array=[]
var _shared_battle:Variant=null
var _human_chat:Variant=null
var _last_chat_request:String=""
var _last_submitted_chat:bool=false
var _pending_social_generation:int=0
var _confirmed_views:Dictionary={}
var _confirmed_market_events:Dictionary={}
var _view_revision:int=0
var _market_revision:int=0
# Trade proposals are transient, never part of a client or durable world.
# Only the separately verified server ledger can produce a trade receipt.
var _trade:Variant=null
var _trade_revision:int=0
var _last_trade_request:String=""
var _last_submitted_trade:bool=false
var _trade_response:Dictionary={}
var _trade_response_revision:int=-1
var _views:Dictionary={}
var _view_revisions:Dictionary={}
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
func _ipv4_parts(address:String)->Array:
	var p:PackedStringArray=address.split(".")
	if p.size()!=4:return []
	var nums:Array=[]
	for bit in p:
		if not bit.is_valid_int():return []
		var n:int=int(bit)
		if n<0 or n>255 or str(n)!=bit:return []
		nums.append(n)
	return nums
func _radmin_interface(address:String="")->bool:
	# Official Radmin VPN uses 26.0.0.0/8. Only a genuine locally present
	# named Radmin/Famatech adapter qualifies, never arbitrary public 26.x.
	for iface in IP.get_local_interfaces():
		var label:String=(str(iface.get("name",""))+" "+str(iface.get("friendly",""))).to_lower()
		if not "radmin" in label:continue
		for ip in iface.get("addresses",[]):
			var parts:Array=_ipv4_parts(str(ip))
			if parts.size()==4 and parts[0]==26 and (address.is_empty() or str(ip)==address):return true
	return false
func _private_ipv4(address:String,bind:bool=false)->bool:
	var nums:Array=_ipv4_parts(address)
	if nums.size()!=4:return false
	if nums[0]==26:return _radmin_interface(address if bind else "")
	return address=="127.0.0.1" or nums[0]==10 or (nums[0]==172 and nums[1]>=16 and nums[1]<=31) or (nums[0]==192 and nums[1]==168) or (nums[0]==169 and nums[1]==254)
func _remote_allowed(id:int)->bool:
	if _peer==null:return false
	var packet:ENetPacketPeer=_peer.get_peer(id)
	if packet==null:return false
	var remote:String=packet.get_remote_address()
	if remote.begins_with("::ffff:"):remote=remote.trim_prefix("::ffff:")
	if _bind_address=="127.0.0.1":return remote=="127.0.0.1"
	if _bind_address.begins_with("26."):return remote.begins_with("26.") and _private_ipv4(remote)
	return not remote.begins_with("26.") and remote!="127.0.0.1" and _private_ipv4(remote)
func _authority()->bool:return mode=="host" and _peer!=null and multiplayer.is_server()
func _game_ready()->bool:
	var game:Node=_g()
	return is_instance_valid(game) and not game.player.is_empty() and not game.offline_catchup_active and game.activity_scheduler_enabled() and (mode!="host" or (game.save_enabled and game._coop_v5 and not str(game._save_expected_hash).is_empty() and str(game._save_expected_hash)!="missing"))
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
	if port<1024 or port>65535 or not _private_ipv4(bind_address,true):return _fail("Нужен выбранный локальный/Radmin IPv4 и порт 1024–65535.")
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
	_trade=null;_trade_revision=0;_last_trade_request="";_trade_response.clear();_trade_response_revision=-1
	_port=port;_bind_address=bind_address;_invite_code=_token();_session_id=_token();_epoch="";_guest_peer_id=0;_last_seq=0;_revision=0
	if _invite_code.length()!=32 or _session_id.length()!=32:
		disconnect_session();return _fail("Не удалось создать код локальной сессии.")
	if not game.player.is_empty() and _host_world_nonce!=str(game.world_nonce):
		_guest_actor_id="";_guest_jobs.clear();_pending_receipts.clear();_pending_market_events.clear();_pending_social.clear();_pending_social_generation=0;_shared_battle=null;_last_receipt.clear();_guest_cache.clear();_confirmed_views.clear();_confirmed_market_events.clear();_view_revision=0;_market_revision=0
	_host_world_nonce=str(game.world_nonce)
	_registering_peer=false;_registration_candidate="";_registration_dispatch.clear()
	if not game.coop_accounts.is_empty():
		_guest_actor_id=str(game.coop_accounts.keys()[0]);var account:Dictionary=game.coop_account(_guest_actor_id)
		_guest_jobs=account.get("jobs",{})
		if _pending_receipts.is_empty():_last_receipt=account.get("receipt",{}).duplicate(true)
	_unverified_peer=0;_unverified_elapsed=0.0
	_message="Локальный хост запущен. Приглашайте только доверенного гостя."
	status_changed.emit()
	return {"ok":true,"needs_character":game.player.is_empty()}
func join(address:String,port:int,code:String,account_id:String="",reconnect_token:String="")->Dictionary:
	var game:Node=_g()
	if mode!="choose" or _peer!=null or game==null or not game.player.is_empty():return _fail("Подключайтесь из начального меню без локального мира.")
	address=address.strip_edges();code=code.strip_edges().to_lower();account_id=account_id.strip_edges();reconnect_token=reconnect_token.strip_edges().to_lower()
	if not _private_ipv4(address) or port<1024 or port>65535 or not Accounts.hex(code,32):return _fail("Нужны локальный/Radmin IPv4, порт и код хоста.")
	if (account_id.is_empty()!=reconnect_token.is_empty()) or (not account_id.is_empty() and (not Accounts.peer_id(account_id) or not Accounts.hex(reconnect_token,32))):return _fail("Введите оба реквизита сохранённого героя или оставьте оба пустыми.")
	game.set_process(false);game.save_enabled=false
	var net:=ENetMultiplayerPeer.new()
	var err:int=net.create_client(address,port)
	if err!=OK:return _fail("Не удалось подключиться: %d."%err)
	_peer=net;multiplayer.multiplayer_peer=_peer
	mode="joining";_port=port;_bind_address=address;_join_code=code;_join_account=account_id;_join_token=reconnect_token;_join_elapsed=0.0
	_trade_response.clear();_trade_response_revision=-1;_last_submitted_trade=false;_last_submitted_chat=false
	_epoch="";_session_id="";_next_seq=0;_pending_command=false;_mirror.clear();_views.clear();_view_revisions.clear();_last_ack.clear();_last_receipt.clear();_registration_candidate="";_registration_token=""
	_message="Подключаемся к хосту…";status_changed.emit()
	return {"ok":true,"pending":true}
func disconnect_session()->void:
	_trade=null;_trade_revision+=1;_last_trade_request="";_last_submitted_trade=false;_last_chat_request="";_last_submitted_chat=false;_trade_response.clear();_trade_response_revision=-1
	var old_mode:String=mode
	if old_mode=="host":
		var game:Node=_g()
		if game!=null:game.coop_set_controlled_actor("")
		_guest_peer_id=0;_epoch="";_invite_code="";_session_id="";_last_seq=0;_registering_peer=false;_registration_dispatch.clear();_registration_candidate="";_shared_battle=null
	else:
		mode="choose";_mirror.clear();_views.clear();_view_revisions.clear();_last_ack.clear();_last_receipt.clear();_guest_actor_id="";_epoch="";_session_id="";_join_code="";_join_account="";_join_token="";_registration_candidate="";_registration_token="";_pending_command=false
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
	# The old connection's uncommitted offers and both consents are gone.
	_trade=null;_trade_revision+=1;_last_trade_request=""
	_guest_peer_id=0;_epoch="";_last_seq=0;_registering_peer=false;_registration_dispatch.clear();_registration_candidate="";_shared_battle=null
	var game:Node=_g()
	if game!=null:game.coop_set_controlled_actor("")
	_message="Гость отключён. Его собственный герой сохранён в мире."
	status_changed.emit()
func _connected_to_server()->void:
	if mode=="joining":_rpc_hello.rpc_id(1,PROTOCOL,_join_code,_join_account,_join_token)
func _connection_failed()->void:
	if mode=="joining":
		disconnect_session();_message="Хост недоступен.";status_changed.emit()
func _server_disconnected()->void:
	if mode in ["joining","registering","guest"]:
		disconnect_session();_message="Хост отключился или отклонил сессию.";status_changed.emit()
func _eligible(a:Dictionary)->bool:
	var game:Node=_g()
	return not a.is_empty() and game.coop_real_human(str(a.get("id",""))) and bool(a.get("online",false)) and not game.actor_in_manual_battle(str(a["id"]))
func registration_dispatch_allowed(id:String,hash:String)->bool:
	return _authority() and _registering_peer and _guest_peer_id>1 and _registration_dispatch=={"id":id,"hash":hash}
func _welcome_actor(id:String)->void:
	var game:Node=_g();var account:Dictionary=game.coop_account(id)
	# Both callers already gate custody. Revalidate at the actual projection
	# boundary, so no recovery/reconnect can seed a view from disputed state.
	if _custody_blocked() or account.is_empty():
		_peer.disconnect_peer(_guest_peer_id);return
	if not _confirmed_views.has(id):
		# Only a verified freshly loaded file, before any subsequent commit,
		# may supply its own initial view. No fallback to unconfirmed live state.
		if _committed_generation>0 or str(game._save_expected_hash).is_empty() or str(game._save_expected_hash)=="missing":
			_peer.disconnect_peer(_guest_peer_id);return
		var own:Dictionary=CoopEconomy.own_view(game,id)
		if own.is_empty():_peer.disconnect_peer(_guest_peer_id);return
		_confirmed_views[id]={"economy":own,"history":CoopEconomy.own_history(game.auction_state,id),"guild":CoopSocial.current(game,id,"guild"),"party":CoopSocial.current(game,id,"party")}
		_confirmed_market_events[id]=account.get("market_events",[]).duplicate(true)
		_view_revision+=1
	elif _committed_generation>0 and _committed_proof.get("accounts",{}).get(id,{}).get("receipt")!=account.get("receipt"):
		_peer.disconnect_peer(_guest_peer_id);return
	_guest_actor_id=id;_registering_peer=false;_registration_dispatch.clear();_registration_candidate=""
	_guest_jobs=account.get("jobs",{});_last_receipt=account.get("receipt",{}).duplicate(true)
	game.coop_set_controlled_actor(id)
	_trade=null;_trade_revision+=1;_last_trade_request=""
	_guest_cache=_confirmed_actor_view(game.get_actor(id));_last_seq=0;_last_ack.clear()
	_message="Игрок подключён как собственный сохранённый герой."
	_rpc_welcome.rpc_id(_guest_peer_id,PROTOCOL,_session_id,_epoch,id)
	_send_snapshot();status_changed.emit()
@rpc("any_peer","call_remote","reliable")
func _rpc_hello(version:int,code:String,account_id:String="",token:String="")->void:
	var sender:int=multiplayer.get_remote_sender_id()
	if not _authority() or sender<=1 or sender==_guest_peer_id:return
	var game:Node=_g()
	if version!=PROTOCOL or code!=_invite_code or not _remote_allowed(sender) or not _bind_real_world() or _custody_blocked() or _guest_peer_id!=0:
		_peer.disconnect_peer(sender);return
	var fresh:bool=account_id.is_empty() and token.is_empty()
	if fresh:
		if not game.coop_accounts.is_empty():
			_peer.disconnect_peer(sender);return
	else:
		var acc:Dictionary=game.coop_account(account_id)
		if not Accounts.peer_id(account_id) or not Accounts.hex(token,32) or acc.is_empty() or acc.get("token_hash")!=Accounts.token_hash(_host_world_nonce,token) or game.get_actor(account_id).is_empty():
			_peer.disconnect_peer(sender);return
	_guest_peer_id=sender;_unverified_peer=0;_last_seq=0;_last_ack.clear();_epoch=_token()
	if _epoch.length()!=32:
		_guest_peer_id=0;_peer.disconnect_peer(sender);return
	if fresh:
		_registering_peer=true;_registration_candidate="peer_"+_token()
		if not Accounts.peer_id(_registration_candidate):_peer.disconnect_peer(sender);_guest_peer_id=0;_registering_peer=false;return
		_message="Гость получил возможность создать собственного героя."
		_rpc_register_ready.rpc_id(sender,PROTOCOL,_session_id,_epoch,_registration_candidate)
		status_changed.emit()
	else:_welcome_actor(account_id)
@rpc("authority","call_remote","reliable")
func _rpc_register_ready(version:int,session:String,epoch:String,candidate:String)->void:
	if mode!="joining" or multiplayer.get_remote_sender_id()!=1 or version!=PROTOCOL or not Accounts.hex(session,32) or not Accounts.hex(epoch,32) or not Accounts.peer_id(candidate) or not _join_account.is_empty():return
	mode="registering";_session_id=session;_epoch=epoch;_registration_candidate=candidate;_join_code="";_pending_command=false
	_message="Создайте собственного героя этого мира."
	status_changed.emit()
func create_guest_character(nick:String,class_id:String,avatar:int,budget_mode:String="f2p")->Dictionary:
	if mode!="registering" or _peer==null or _pending_command or not Accounts.peer_id(_registration_candidate):return _fail("Создание героя сейчас недоступно.")
	var clean:String=nick.strip_edges()
	if clean.is_empty() or clean.length()>24 or not class_id in Accounts.CLASSES or not avatar in range(6) or not budget_mode in ["f2p","small","medium","whale","sandbox"]:return _fail("Проверьте параметры героя.")
	if _registration_token.is_empty():_registration_token=_token()
	if not Accounts.hex(_registration_token,32):return _fail("Не удалось создать реквизиты подключения.")
	# Guest knows recovery token before sending create. A lost ACK after
	# an atomic host save cannot orphan an otherwise durable character.
	_credential={"account_id":_registration_candidate,"reconnect_token":_registration_token,"confirmed":false}
	_pending_command=true;_command_elapsed=0.0;_last_ack.clear()
	_rpc_create.rpc_id(1,_session_id,_epoch,_registration_candidate,_registration_token,clean,class_id,avatar,budget_mode)
	status_changed.emit();return {"ok":true,"pending":true}
@rpc("any_peer","call_remote","reliable")
func _rpc_create(session:String,epoch:String,candidate:String,token:String,nick:String,class_id:String,avatar:int,budget_mode:String)->void:
	var sender:int=multiplayer.get_remote_sender_id()
	if not _authority() or sender!=_guest_peer_id or not _registering_peer or session!=_session_id or epoch!=_epoch or candidate!=_registration_candidate:return
	var game:Node=_g()
	if not _bind_real_world() or _custody_blocked() or not Accounts.hex(token,32):
		_rpc_registration_denied.rpc_id(sender,_session_id,_epoch,"Мир хоста временно недоступен.");return
	var hash:String=Accounts.token_hash(_host_world_nonce,token)
	_registration_dispatch={"id":candidate,"hash":hash}
	var result:Dictionary=game.coop_create_peer_actor(candidate,hash,nick,class_id,avatar,budget_mode)
	_registration_dispatch.clear()
	if not result.get("ok",false):
		_rpc_registration_denied.rpc_id(sender,_session_id,_epoch,str(result.get("error","Не удалось создать героя.")));return
	# The actual atomic writer must have committed this account, not just
	# a newly constructed actor dictionary or a free-form return value.
	if _committed_generation!=int(game._save_committed_generation) or _committed_proof.get("world_nonce")!=_host_world_nonce or _committed_proof.get("accounts",{}).get(candidate)!=game.coop_account(candidate) or not candidate in _committed_proof.get("peer_ids",[]):
		game._activity_clock_error="Не подтверждено сохранение нового героя."
		_rpc_registration_denied.rpc_id(sender,_session_id,_epoch,game._activity_clock_error);return
	_welcome_actor(candidate)
@rpc("authority","call_remote","reliable")
func _rpc_registration_denied(session:String,epoch:String,msg:String)->void:
	if mode!="registering" or multiplayer.get_remote_sender_id()!=1 or session!=_session_id or epoch!=_epoch:return
	_pending_command=false;_last_ack={"ok":false,"error":msg};_message=msg;status_changed.emit()
@rpc("authority","call_remote","reliable")
func _rpc_welcome(version:int,session:String,epoch:String,actor_id:String)->void:
	if not mode in ["joining","registering"] or multiplayer.get_remote_sender_id()!=1 or version!=PROTOCOL or not Accounts.hex(session,32) or not Accounts.hex(epoch,32) or not Accounts.peer_id(actor_id):return
	var token:String=""
	if mode=="registering":
		if session!=_session_id or epoch!=_epoch or actor_id!=_registration_candidate:return
		token=_registration_token
	else:
		if actor_id!=_join_account:return
		token=_join_token
	if not Accounts.hex(token,32):return
	_credential={"account_id":actor_id,"reconnect_token":token,"confirmed":true}
	_trade_response.clear();_trade_response_revision=-1;_last_submitted_trade=false;_last_submitted_chat=false
	mode="guest";_session_id=session;_epoch=epoch;_guest_actor_id=actor_id;_join_code="";_join_account="";_join_token="";_registration_candidate="";_registration_token="";_next_seq=0;_pending_command=false;_revision=-1
	_last_ack={"ok":true,"durable_identity":true,"actor_id":actor_id}
	_message="Ваш сохранённый герой подключён."
	status_changed.emit()
func _actor_view(a:Dictionary)->Dictionary:
	if a.is_empty():return {}
	return {"id":str(a.get("id","")),"nick":str(a.get("nick","")),"class_id":str(a.get("class_id","")),"avatar":int(a.get("avatar",0)),"budget_mode":str(a.get("budget_mode","f2p")),"level":int(a.get("level",1)),"xp":int(a.get("xp",0)),"gold":int(a.get("gold",0)),"energy":int(_g().energy_of(a)),"max_energy":100,"rating":int(a.get("rating",1000)),"tower":int(a.get("tower",0))}
func _confirmed_actor_view(a:Dictionary)->Dictionary:
	var view:Dictionary=_actor_view(a)
	var own:Dictionary=_confirmed_views.get(str(a.get("id","")),{}).get("economy",{})
	if not own.is_empty():
		for k in ["level","xp","rating","gold","tower","budget_mode"]:
			if own.has(k):view[k]=own[k]
	return view
func _world_view()->Dictionary:
	var game:Node=_g()
	if not _game_ready():return {}
	return {"server_name":str(game.server_name),"time_min":float(game.time_min),"now_ms":Scheduler.now_ms(game),"speed":int(game.time_scale),"online":int(game.online_count()),"npc_count":game.npcs.size(),"actor_count":1+game.npcs.size()+game.peer_actors.size(),"revision":_revision,"canonical_seq":int(game.activity_data.get("seq",0)),"last_completed_ms":int(game.activity_data.get("last_completed_ms",0))}
func _pending_save()->bool:
	var game:Node=_g()
	return _game_ready() and bool(game.activity_status().get("pending_save",false))
func _chat_session()->Variant:
	if _human_chat==null:_human_chat=HumanChatSession.new(self)
	return _human_chat

func _custody_blocked()->bool:
	var game:Node=_g()
	return _pending_save() or not _pending_receipts.is_empty() or not _pending_market_events.is_empty() or not _pending_social.is_empty() or _pending_social_generation>0 or (_trade!=null and _trade.committing()) or (_human_chat!=null and _human_chat.committing()) or (is_instance_valid(game) and (game._coop_trade_indeterminate or not game._activity_clock_error.is_empty()))

func _send_snapshot()->void:
	if not _authority() or _guest_peer_id<=1 or _registering_peer:return
	if not _bind_real_world():
		# An unexpectedly replaced world cannot be exposed under the old
		# authentication/session identity.
		disconnect_session();_message="Мир хоста изменён. Нужна новая сессия.";status_changed.emit();return
	var game:Node=_g();var pending:bool=_custody_blocked()
	var a:Dictionary=game.get_actor(_guest_actor_id)
	if a.is_empty():return
	_revision+=1
	if not pending:_guest_cache=_confirmed_actor_view(a)
	var social_blocked:bool=pending
	for which in CoopSocial.SECTIONS:
		if not CoopSocial.live_access(game,_guest_actor_id,which,_confirmed_views.get(_guest_actor_id,{}).get(which,{})):social_blocked=true
	var info:Dictionary={"social_revision":_view_revision,"social_blocked":social_blocked,"actor":_guest_cache.duplicate(true),"world":_world_view(),"activity":game.activity_status(_guest_actor_id),"pending_save":pending,"last_receipt":_last_receipt.duplicate(true),"supported_actions":ACTIONS.duplicate(),"economy_revision":_view_revision,"market_revision":_market_revision,"message":str(game._activity_clock_error) if not game._activity_clock_error.is_empty() else ("Результат ожидает сохранения." if pending else "")}
	# The timeline carries only a change signal, not another player's offer/
	# inventory. Trade views are explicit viewer-scoped authenticated requests.
	info["trade_revision"]=_trade_revision
	info["trade_available"]=not pending and _trade_ready()
	info["battle_offer"]=_shared_battle.view(_guest_actor_id) if _shared_battle!=null and not pending else {}
	info["battle_revision"]=int(_shared_battle.revision) if _shared_battle!=null else 0
	info["battle_actions"]=SharedBattle.COMMANDS.duplicate()
	info.merge(_chat_session().status_for(_guest_actor_id),true)
	_rpc_snapshot.rpc_id(_guest_peer_id,_session_id,_epoch,_revision,info)
@rpc("authority","call_remote","reliable")
func _rpc_snapshot(session:String,epoch:String,revision:int,info:Dictionary)->void:
	if mode!="guest" or multiplayer.get_remote_sender_id()!=1 or session!=_session_id or epoch!=_epoch or revision<=_revision:return
	if not info.get("actor") is Dictionary or info["actor"].get("id")!=_guest_actor_id or not info.get("world") is Dictionary or not info.get("activity") is Dictionary or not info.get("pending_save") is bool:return
	if not info.get("trade_revision") is int or info["trade_revision"]<0 or not info.get("trade_available") is bool:return
	if not info.get("human_chat_revision") is int or info["human_chat_revision"]<0 or not info.get("human_chat_blocked") is bool or not info.get("human_chat_receipt") is Dictionary:return
	if info["human_chat_blocked"] or int(info["human_chat_revision"])!=int(_mirror.get("human_chat_revision",-1)):
		_views.erase("human_chat");_view_revisions.erase("human_chat")
	if bool(info.get("social_blocked",true)) or int(info.get("social_revision",-1))!=int(_mirror.get("social_revision",-1)):
		for which in CoopSocial.SECTIONS:_views.erase(which);_view_revisions.erase(which)
	# A revoked/stale proposal response is not a cache of current terms.
	if _trade_response.has("offer") and (not info["trade_available"] or info["trade_revision"]!=_trade_response_revision):
		_trade_response.clear();_trade_response_revision=-1
	_revision=revision;_mirror=info.duplicate(true)
	if info.get("last_receipt") is Dictionary:_last_receipt=info["last_receipt"].duplicate(true)
	status_changed.emit()
func _valid_action(action:String,args:Dictionary)->bool:
	if action in HumanChatSession.COMMANDS:return HumanChat.valid_command(action,args)
	if action in CoopTrade.Commands:return CoopTrade.valid_command(action,args)
	if action=="rest":return args.size()==1 and args.get("minutes") is int and int(args["minutes"]) in range(5,16)
	if action=="sleep":return args.size()==1 and args.get("minutes") is int and int(args["minutes"]) in range(360,481)
	if action in ["dungeon","tower"]:return args.is_empty()
	if action in SharedBattle.COMMANDS:return SharedBattle.valid_command(action,args)
	if action in CoopSocial.ACTIONS:return CoopSocial.valid_command(action,args)
	return CoopEconomy.valid_command(action,args)
func submit(action:String,args:Dictionary={})->Dictionary:
	if mode!="guest" or _peer==null or _pending_command or _epoch.is_empty() or _mirror.is_empty():return _fail("Нет готового подключения к хосту.")
	if not _valid_action(action,args):return _fail("Эта команда не поддерживается гостем.")
	if bool(_mirror.get("pending_save",false)):return _fail("Хост сохраняет результат.")
	if action in CoopSocial.ACTIONS and (bool(_mirror.get("social_blocked",true)) or int(args.get("view_revision",-1))!=int(_mirror.get("social_revision",-2)) or int(args.get("view_revision",-1))!=int(_view_revisions.get(CoopSocial.section(action),-3))):return _fail("Состав изменился. Обновите подтверждённый раздел.")
	var chat_command:bool=action in HumanChatSession.COMMANDS
	if chat_command and (bool(_mirror.get("human_chat_blocked",true)) or int(args.get("view_revision",-1))!=int(_mirror.get("human_chat_revision",-2)) or int(args.get("view_revision",-1))!=int(_view_revisions.get("human_chat",-3))):return _fail("Канал изменился. Обновите подтверждённый чат.")
	_last_submitted_chat=chat_command
	var trade_command:bool=action in CoopTrade.Commands
	if trade_command and not _mirror.get("trade_available",false):return _fail("Обмен сейчас недоступен.")
	_last_submitted_trade=trade_command
	_next_seq+=1;_pending_command=true;_command_elapsed=0.0
	_rpc_command.rpc_id(1,_session_id,_epoch,_next_seq,action,args)
	status_changed.emit()
	return {"ok":true,"pending":true,"request_seq":_next_seq}
func _ack(seq:int,ok:bool,msg:String,job_id:String="",noop:bool=false)->void:
	_last_ack={"ok":ok,"error":msg,"request_seq":seq,"job_id":job_id,"durable_reservation":ok and not noop}
	if noop:_last_ack["noop"]=true
	if _authority() and _guest_peer_id>1:_rpc_ack.rpc_id(_guest_peer_id,_session_id,_epoch,_last_ack)
	status_changed.emit()
@rpc("any_peer","call_remote","reliable")
func _rpc_command(session:String,epoch:String,seq:int,action:String,args:Dictionary)->void:
	var sender:int=multiplayer.get_remote_sender_id()
	if not _authority() or sender<=1 or sender!=_guest_peer_id or session!=_session_id or epoch!=_epoch:return
	# Do not replay an old network command. Repeated last seq gets the actual
	# previous acknowledgment, never a new reservation/reward.
	if seq==_last_seq and not _last_ack.is_empty():
		# Trade shares the existing ordered command channel. A last-sequence
		# retransmission can receive only the exact same typed trade response.
		if action in CoopTrade.Commands or _last_ack.has("trade"):
			if not CoopTrade.valid_command(action,args) or Worker.digest([action,args])!=_last_trade_request:return
		if action in HumanChatSession.COMMANDS or _last_ack.has("human_chat"):
			if not HumanChat.valid_command(action,args) or Worker.digest([action,args])!=_last_chat_request:return
		_rpc_ack.rpc_id(sender,_session_id,_epoch,_last_ack);return
	if seq<1 or seq>1000000000 or seq!=_last_seq+1:return
	_last_seq=seq;_last_trade_request="";_last_chat_request=""
	if action in HumanChatSession.COMMANDS:
		_last_chat_request=Worker.digest([action,args])
		var chat_result:Dictionary=_chat_session().submit(_guest_actor_id,action,args)
		_last_ack={"ok":bool(chat_result.get("ok",false)),"error":str(chat_result.get("error","")),"request_seq":seq,"human_chat":chat_result.get("receipt",{}).duplicate(true),"durable_chat":bool(chat_result.get("receipt",{}).get("durable",false))}
		_rpc_ack.rpc_id(sender,_session_id,_epoch,_last_ack);_send_snapshot();status_changed.emit();return
	if action in CoopTrade.Commands:
		var trade_result:Dictionary
		if not CoopTrade.valid_command(action,args):trade_result=_fail("Недопустимая команда обмена.")
		else:
			_last_trade_request=Worker.digest([action,args])
			trade_result=_trade_dispatch(_guest_actor_id,action,args)
		_trade_ack(seq,trade_result);_send_snapshot();return
	var game:Node=_g()
	if action in SharedBattle.COMMANDS:
		var answer:Dictionary=_dispatch_battle(_guest_actor_id,seq,action,args)
		_last_ack={"ok":bool(answer.get("ok",false)),"error":str(answer.get("error","")),"request_seq":seq,"battle":answer.duplicate(true),"job_id":str(answer.get("job_id","")),"durable_reservation":bool(answer.get("booked",false)) and bool(answer.get("durable",false))}
		_rpc_ack.rpc_id(sender,_session_id,_epoch,_last_ack);_send_snapshot();status_changed.emit();return
	if not _valid_action(action,args):_ack(seq,false,"Недопустимая команда гостя.");return
	if not _game_ready() or _pending_save() or _custody_blocked() or not game._activity_clock_error.is_empty():
		_ack(seq,false,"Мир хоста временно недоступен.");return
	var a:Dictionary=game.get_actor(_guest_actor_id)
	if not _eligible(a) or not game.coop_controls_actor(_guest_actor_id) or game.activity_busy(_guest_actor_id):
		_ack(seq,false,"Ваш настоящий герой недоступен или занят.");return
	if action in CoopSocial.ACTIONS:
		var confirmed:Dictionary=_confirmed_views.get(_guest_actor_id,{}).get(CoopSocial.section(action),{})
		if int(args["view_revision"])!=_view_revision or not CoopSocial.guard(game,_guest_actor_id,action,args,confirmed):
			_ack(seq,false,"Разрешённый состав или запрос изменился. Обновите раздел.");return
	game.coop_set_dispatch_actor(_guest_actor_id)
	var started:Dictionary={}
	match action:
		"rest","sleep":started=game.activity_start_rest(a,action,int(args["minutes"]))
		"dungeon":started=game.activity_start_solo(a,"dungeon",{"dungeon_id":0,"stage":1,"difficulty":"normal"},true,false)
		"tower":started=game.activity_start_solo(a,"tower",{"floor":int(a.get("tower",0))+1},true,false)
		_:
			started=CoopSocial.start(game,_guest_actor_id,action,args) if action in CoopSocial.ACTIONS else CoopEconomy.start(game,_guest_actor_id,action,args)
	game.coop_set_dispatch_actor("")
	if action in CoopEconomy.COMMANDS and started.get("ok",false) and started.get("pending")==false:
		_ack(seq,true,"Нет изменений.", "",true);return
	if not started.get("ok",false) or not started.get("pending",false) or not started.get("job_id") is String:
		_ack(seq,false,str(started.get("error","Действие недоступно.")));return
	var id:String=started["job_id"];var job:Dictionary=Scheduler.job(game,id)
	if job.is_empty() or not CoopSocial.owned_job(job,_guest_actor_id):
		if not _rollback_job(game,id,action):game._activity_clock_error="Не удалось вернуть неверный резерв гостя."
		_ack(seq,false,"Не удалось подтвердить реальный резерв.");return
	# Persist the real job binding in the same immutable host generation.
	# Failed reservation reverts the canonical scheduler and this binding.
	var account:Dictionary=game.coop_account(_guest_actor_id)
	if account.is_empty():
		if not _rollback_job(game,id,action):game._activity_clock_error="Не удалось вернуть резерв гостя."
		_ack(seq,false,"Нет подтверждённого владельца героя.");return
	_guest_jobs=account["jobs"];_guest_jobs[id]={"actor_id":_guest_actor_id,"request_seq":seq,"kind":str(job["kind"])}
	if not game.save_enabled or not game.save_game():
		_guest_jobs.erase(id)
		if not _rollback_job(game,id,action):game._activity_clock_error="Не удалось вернуть резерв гостя."
		_ack(seq,false,"Не удалось сохранить резерв гостя.");return
	if _committed_generation!=int(game._save_committed_generation) or _committed_proof.get("world_nonce")!=_host_world_nonce or _committed_proof.get("accounts",{}).get(_guest_actor_id,{}).get("jobs",{}).get(id)!=_guest_jobs[id] or _committed_proof.get("jobs",{}).get(id)!=job:
		game._activity_clock_error="Не подтверждён сохранённый резерв героя."
		_ack(seq,false,game._activity_clock_error);return
	_ack(seq,true,"",id);_send_snapshot()
func _rollback_job(game,id:String,action:String)->bool:
	if action in CoopSocial.ACTIONS:return CoopSocial.rollback(game,id,action)
	return CoopEconomy.rollback(game,id,action) if action in CoopEconomy.COMMANDS else Scheduler.rollback_start(game,id)
@rpc("authority","call_remote","reliable")
func _rpc_ack(session:String,epoch:String,ack:Dictionary)->void:
	if mode!="guest" or multiplayer.get_remote_sender_id()!=1 or session!=_session_id or epoch!=_epoch or ack.get("request_seq")!=_next_seq:return
	var chat_reply:bool=ack.has("human_chat")
	if chat_reply!=_last_submitted_chat or (chat_reply and not ack["human_chat"] is Dictionary):return
	var trade_reply:bool=ack.has("trade")
	if trade_reply!=_last_submitted_trade:return
	if trade_reply and (not ack["trade"] is Dictionary or not ack.get("trade_revision") is int or ack["trade_revision"]<0):return
	_last_ack=ack.duplicate(true);_pending_command=false
	if trade_reply:
		_trade_response=ack["trade"].duplicate(true);_trade_response_revision=ack["trade_revision"]
		if _trade_response.has("offer") and (_trade_response_revision<int(_mirror.get("trade_revision",0)) or not _mirror.get("trade_available",false)):
			_trade_response.clear();_trade_response_revision=-1
		_message="Обмен сохранён." if ack.get("durable_trade",false) else ("" if ack.get("ok",false) else str(ack.get("error","Обмен недоступен.")))
	elif chat_reply:
		_message="Сообщение сохранено хозяином." if ack.get("durable_chat",false) else str(ack.get("error","Сообщение не подтверждено."))
	elif ack.has("battle"):
		_message=("Совместный резерв сохранён." if ack.get("durable_reservation",false) else "Предложение или решение принято.") if ack.get("ok",false) else str(ack.get("error","Совместный бой отклонён."))
	else:_message=("Нет изменений." if ack.get("noop",false) else "Резерв сохранён на хосте.") if ack.get("ok",false) else str(ack.get("error","Команда отклонена."))
	status_changed.emit()

func _trade_ready()->bool:
	var game:Node=_g()
	return _authority() and _game_ready() and not _registering_peer and _guest_peer_id>1 and not _guest_actor_id.is_empty() and _host_world_nonce==str(game.world_nonce) and game.coop_controls_actor(_guest_actor_id) and not game._coop_trade_indeterminate

func _trade_dispatch(actor_id:String,action:String,args:Dictionary)->Dictionary:
	if not _trade_ready() or _custody_blocked() or not CoopTrade.valid_command(action,args) or not actor_id in ["player",_guest_actor_id]:return _fail("Обмен сейчас недоступен.")
	if _trade==null:
		var candidate=CoopTrade.new()
		if not candidate.bind(_g(),self,_token()):return _fail("Не удалось открыть журнал обмена.")
		_trade=candidate
	var result:Dictionary=_trade.execute(actor_id,action,args)
	# A view itself may invalidate stale accepted terms. Notify the other
	# party that it must request current terms, not retry an old confirmation.
	var view_changed:bool=_trade.take_view_change()
	if view_changed or not action in ["trade_view","trade_receipt","trade_latest_receipt"]:_trade_revision+=1
	if result.get("committed",false) and not result.get("already_committed",false):
		# The exact same generation was verified by the synchronous adapter;
		# host_saved suppressed its own-view publication until that proof.
		_publish_committed_views(_committed_proof)
		_g().changed.emit()
	return result

func host_trade(action:String,args:Dictionary={})->Dictionary:
	# This local entry point is not an RPC. The counterparty is the actual
	# current authenticated guest, never a caller-provided identity.
	if mode!="host":return _fail("Обмен доступен только в совместном мире.")
	var result:Dictionary=_trade_dispatch("player",action,args)
	_send_snapshot();status_changed.emit();return result

func _trade_ack(seq:int,result:Dictionary)->void:
	# Not a Scheduler reservation/receipt: an offer or one consent alone
	# carries no durable success. Only the exact trade receipt is durable.
	_last_ack={"ok":bool(result.get("ok",false)),"error":str(result.get("error","")),"request_seq":seq,"trade":result.duplicate(true),"trade_revision":_trade_revision,"durable_trade":bool(result.get("committed",false))}
	if _authority() and _guest_peer_id>1:_rpc_ack.rpc_id(_guest_peer_id,_session_id,_epoch,_last_ack)
	status_changed.emit()

func _dispatch_battle(aid:String,seq:int,action:String,args:Dictionary)->Dictionary:
	if not _authority() or not _game_ready() or not _g().save_enabled or _registering_peer or _guest_peer_id<=1 or _custody_blocked() or not aid in ["player",_guest_actor_id] or not SharedBattle.valid_command(action,args):return _fail("Совместный бой сейчас недоступен.")
	if _shared_battle==null:_shared_battle=SharedBattle.new(_g(),self)
	return _shared_battle.execute(aid,seq,action,args)
func host_battle(action:String,args:Dictionary={})->Dictionary:
	if mode!="host":return _fail("Совместное предложение доступно только хозяину мира.")
	var answer:Dictionary=_dispatch_battle("player",0,action,args)
	_send_snapshot();status_changed.emit();return answer

func host_human_chat(action:String,args:Dictionary={})->Dictionary:
	if mode!="host":return _fail("Чат реальных игроков доступен только в совместном мире.")
	var result:Dictionary=_chat_session().submit("player",action,args)
	_send_snapshot();status_changed.emit();return result

func host_set_speed(mult:int)->Dictionary:
	var game:Node=_g()
	if mode!="host" or not _game_ready() or not mult in game.coop_speed_choices() or not game._activity_clock_error.is_empty():return _fail("Скорость меняет только действующий хост.")
	game.set_speed(mult)
	_send_snapshot();status_changed.emit()
	return {"ok":true,"speed":int(game.time_scale)}
# Called only by actual Game canonical completion after real receipt append.
# A guest result is staged, never sent before the exact verified host commit.
func observe_guest_completion(completion:Dictionary)->bool:
	if mode!="host":return false
	var id:String=str(completion.get("job_id",""))
	var game:Node=_g();var outcome:Dictionary=completion.get("outcome",{})
	var account:Dictionary=game.coop_account(str(outcome.get("actor_id","")))
	if account.is_empty():
		# An actual guest can be a consenting participant rather than the
		# initiator of the canonical shared job. Never credit another actor.
		for aid in game.coop_accounts:
			var candidate:Dictionary=game.coop_account(aid)
			if candidate.get("jobs",{}).has(id):account=candidate;break
	if account.is_empty():return false
	if not account.get("jobs",{}).has(id):
		game._activity_clock_error="Завершение героя не связано с сохранённым резервом."
		return true
	var held:Dictionary=account["jobs"][id]
	var shared:bool=held.has("battle_seal")
	var seal:Dictionary=outcome.get("action",{}).get(CoopBattle.KEY,{})
	var actor_bound:bool=outcome.get("actor_id")==held["actor_id"]
	var link:Dictionary={}
	if shared:
		link=CoopBattle.completed_link(seal,str(held["kind"]))
		actor_bound=CoopBattle.valid_completed_link(link,str(held["kind"])) and seal.get("seal")==held["battle_seal"] and seal.get("actor")==outcome.get("actor_id") and held["actor_id"] in seal.get("humans",[]) and link["request_seqs"].get(held["actor_id"])==held["request_seq"] and held["actor_id"] in completion.get("restored_actor_ids",[])
	var ring:Array=game.activity_data.get("receipts",[])
	if ring.is_empty() or ring[-1].get("id")!=id or ring[-1].get("kind")!=held["kind"] or ring[-1].get("end_ms")!=completion.get("ended_ms") or not actor_bound or (shared and (ring[-1].size()!=6 or ring[-1].get(CoopBattle.KEY)!=link)):
		_message="Не удалось подтвердить квитанцию гостя."
		game._activity_clock_error="Нарушена каноническая квитанция гостя."
		# Never expose a mutable guest state or permit another command after
		# failed receipt custody. Keep the actual canonical world for recovery.
		return true
	var receipt:Dictionary=Accounts.row(ring[-1]);receipt.erase(CoopBattle.KEY)
	var actual:Dictionary=outcome.get("result",{})
	var projected:Dictionary={}
	for key in ["ok","won","winner","rounds","minutes","restored","canonical_job_id","canonical_duration_ms","ended_ms","title"]:
		if actual.has(key):projected[key]=actual[key]
	if str(held["kind"]) in CoopSocial.ACTIONS:
		for key in ["message","error","joined","pending","accepted","disbanded"]:
			if actual.has(key):projected[key]=actual[key]
	if str(held["kind"]) in CoopEconomy.COMMANDS:
		for key in ["count","gold","crystals","budget","remaining","fee","price","cost","rank_after","upgraded"]:
			if actual.has(key):projected[key]=actual[key]
		if actual.get("items") is Array:projected["item_count"]=actual["items"].size()
		if str(held["kind"]) in ["auction_list","auction_buy","auction_bid","auction_cancel"] and actual.get("id") is String:projected["listing_id"]=actual["id"]
	var reward:Variant={} if str(held["kind"]) in CoopSocial.ACTIONS else actual.get("reward",{})
	if shared:
		var contribution:Dictionary=actual.get("contributions",{}).get(held["actor_id"],{})
		if contribution.get("id")!=held["actor_id"] or not contribution.get("side") in [0,1] or not actual.get("winner") in [0,1]:
			game._activity_clock_error="Нет реального результата участника совместного боя.";return true
		projected["viewer_side"]=int(contribution["side"]);projected["won"]=int(actual["winner"])==projected["viewer_side"]
		reward=actual.get("individual_rewards",{}).get(held["actor_id"],{})
	if reward is Dictionary and not reward.is_empty():
		var safe:Dictionary={}
		for key in ["gold","xp"]:
			if reward.has(key):safe[key]=reward[key]
		if reward.get("items") is Array:safe["item_count"]=reward["items"].size()
		projected["reward"]=safe
	var events:Variant=[] if str(held["kind"]) in CoopSocial.ACTIONS else actual.get("events",[])
	if events is Array:
		projected["event_count"]=events.size()
		if not shared and events.size()<=256 and Worker.plain(events):projected["events"]=events.duplicate(true);projected["events_digest"]=Worker.digest(events)
		else:projected["events_omitted"]=true
	receipt["actor_id"]=held["actor_id"];receipt["request_seq"]=held["request_seq"];receipt["durable"]=true;receipt["result"]=projected
	if shared:receipt["battle"]=link
	# The stored account record is part of the actual next save. Do not
	# project its durable flag from live state before verified commit.
	account["receipt"]=receipt.duplicate(true);account["jobs"].erase(id)
	var pending:Dictionary=receipt.duplicate(true);pending["durable"]=false
	_pending_receipts.append({"required_generation":int(game._save_generation)+1,"receipt":pending})
	return true
# Actual Game coordinator hook after successful atomic rename/generation.
func host_saved(generation:int,snapshot:Dictionary)->void:
	if mode!="host":return
	var game:Node=_g()
	if snapshot.get("world_nonce")!=str(game.world_nonce) or str(game.world_nonce).is_empty():return
	if _host_world_nonce.is_empty():_host_world_nonce=str(game.world_nonce)
	if snapshot.get("world_nonce")!=_host_world_nonce:return
	_committed_proof=snapshot.duplicate(true);_committed_generation=generation
	_confirm_market_events(generation,snapshot)
	_confirm_social(generation,snapshot)
	if _pending_receipts.is_empty():
		_publish_committed_views(snapshot)
		return
	var kept:Array=[];var invalid:bool=false
	for p in _pending_receipts:
		if generation<int(p["required_generation"]):
			kept.append(p);continue
		var r:Dictionary=p["receipt"].duplicate(true)
		# Generation alone is not proof: confirm the canonical row was
		# retained in the EXACT frozen, verified, atomically committed state.
		var expected:Dictionary=Accounts.row(r)
		var rows:Variant=snapshot.get("receipts",[])
		var found:Array=[]
		if rows is Array and snapshot.get("world_nonce")==_host_world_nonce:
			for row in rows:
				if row is Dictionary and row.get("id")==r["id"]:found.append(row)
		r["durable"]=true
		var account:Variant=snapshot.get("accounts",{}).get(r["actor_id"],{})
		if found!=[expected] or not account is Dictionary or account.get("receipt")!=r or account.get("jobs",{}).has(r["id"]) or snapshot.get("jobs",{}).has(r["id"]):
			kept.append(p);invalid=true;continue
		_last_receipt=r
	_pending_receipts=kept
	if invalid:
		_message="Не удалось подтвердить сохранённую квитанцию гостя."
		_g()._activity_clock_error="Нарушена связь квитанции гостя и сохранённого мира."
	_publish_committed_views(snapshot)

func observe_social_completion(completion:Dictionary,before:Dictionary)->bool:
	if mode!="host" or before.is_empty() or before==CoopSocial.capture(_g()):return false
	var game:Node=_g();var ring:Array=game.activity_data.get("receipts",[])
	if ring.is_empty() or ring[-1].get("id")!=completion.get("job_id") or ring[-1].get("end_ms")!=completion.get("ended_ms"):
		game._activity_clock_error="Не подтверждено изменение состава.";return true
	# Preserve each actual raw canonical row; a later proof must not forget
	# an earlier qualifying completion that is still awaiting durability.
	var receipt:Dictionary=ring[-1].duplicate(true)
	for pending in _pending_social:
		if pending.get("receipt",{}).get("id")!=receipt.get("id"):continue
		if pending["receipt"]!=receipt:
			game._activity_clock_error="Конфликт квитанций изменения состава.";_send_snapshot();return true
		return false # Exact same receipt cannot create a second pending proof.
	if _pending_social.size()>=Scheduler.RECEIPT_LIMIT:
		game._activity_clock_error="Превышена безопасная очередь изменений состава.";_send_snapshot();return true
	_pending_social.append({"generation":int(game._save_generation)+1,"receipt":receipt})
	# Freeze at the bound, after retaining this last actual receipt.
	if _pending_social.size()==Scheduler.RECEIPT_LIMIT:game._activity_clock_error="Превышена безопасная очередь изменений состава."
	_send_snapshot()
	return true

func observe_social_service(before:Dictionary)->bool:
	if mode!="host" or before.is_empty() or before==CoopSocial.capture(_g()):return false
	_pending_social_generation=maxi(_pending_social_generation,int(_g()._save_generation)+1)
	_send_snapshot()
	return true

func _confirm_social(generation:int,snapshot:Dictionary)->void:
	var kept:Array=[];var invalid:bool=false
	for event in _pending_social:
		if generation<int(event["generation"]):kept.append(event);continue
		var found:Array=[]
		for row in snapshot.get("receipts",[]):
			if row.get("id")==event["receipt"]["id"]:found.append(row)
		# Other actor's canonical receipt is evidence, not a guest grant.
		if found!=[event["receipt"]]:
			var rows:Array=snapshot.get("receipts",[]);var r:Dictionary=event["receipt"]
			var evicted:bool=found.is_empty() and rows.size()==Scheduler.RECEIPT_LIMIT and int(r["seq"])<=int(snapshot.get("activity_seq",0)) and (int(r["end_ms"])<int(rows[0]["end_ms"]) or (int(r["end_ms"])==int(rows[0]["end_ms"]) and int(r["seq"])<int(rows[0]["seq"])))
			if not evicted:kept.append(event);invalid=true
	_pending_social=kept
	if generation>=_pending_social_generation:_pending_social_generation=0
	if invalid:_g()._activity_clock_error="Не подтверждена сохранённая квитанция изменения состава."

func local_world_actions_allowed()->bool:return mode=="solo" or (mode=="host" and _g()!=null and _g().save_enabled and not _g()._coop_trade_indeterminate)
func note_market_change()->void:
	if mode=="host":_market_revision+=1

func _stage_market_events(before:Dictionary,source:String,at_ms:int,canonical:Dictionary={})->bool:
	if mode!="host" or before.is_empty():return false
	var game:Node=_g();var changed:bool=false
	for delta in CoopEconomy.actual_deltas(game,before):
		var aid:String=str(delta["actor_id"]);var account:Dictionary=game.coop_account(aid)
		if account.is_empty():continue
		var event:Dictionary=CoopEconomy.market_event(delta,source,at_ms,canonical)
		if event.is_empty():
			game._activity_clock_error="Не подтверждено изменение рынка героя.";changed=true;continue
		if not account.has("market_events"):account["market_events"]=[]
		var events:Array=account["market_events"]
		if events.any(func(e):return e.get("id")==event["id"]):
			game._activity_clock_error="Повторное изменение рынка героя.";changed=true;continue
		events.append(event)
		_pending_market_events.append({"required_generation":int(game._save_generation)+1,"event":event.duplicate(true)})
		# Never evict a real event before its first confirmed generation.
		while events.size()>CoopEconomy.MARKET_EVENTS_LIMIT:
			var removable:int=-1
			for i in events.size():
				var id:String=str(events[i].get("id",""))
				if not _pending_market_events.any(func(p):return p["event"].get("id")==id):removable=i;break
			if removable<0:break
			events.remove_at(removable)
		if events.size()>=CoopEconomy.MARKET_EVENTS_HARD_LIMIT:
			game._activity_clock_error="Слишком много неподтверждённых изменений рынка; мир остановлен для сохранения."
		changed=true
	return changed

func observe_market_completion(completion:Dictionary,before:Dictionary)->bool:
	if before.is_empty():return false
	var game:Node=_g();var ring:Array=game.activity_data.get("receipts",[])
	var id:String=str(completion.get("job_id",""))
	if ring.is_empty() or ring[-1].get("id")!=id or ring[-1].get("end_ms")!=completion.get("ended_ms"):
		game._activity_clock_error="Не подтверждена каноническая операция рынка.";return true
	return _stage_market_events(before,"active",int(completion["ended_ms"]),ring[-1])

func observe_market_passive(before:Dictionary,at_ms:int)->bool:
	return _stage_market_events(before,"passive",at_ms)

func _confirm_market_events(generation:int,snapshot:Dictionary)->void:
	var kept:Array=[];var invalid:bool=false
	var accounts:Dictionary=snapshot.get("accounts",{})
	for p in _pending_market_events:
		if generation<int(p["required_generation"]):kept.append(p);continue
		var event:Dictionary=p["event"]
		var rows:Array=accounts.get(event["actor_id"],{}).get("market_events",[])
		var found:Array=rows.filter(func(e):return e.get("id")==event["id"])
		if found!=[event]:kept.append(p);invalid=true;continue
		# Active counterparty evidence must remain linked to the exact actual
		# ring in this same committed generation, not a fabricated job.
		if event["source"]=="active":
			var linked:Array=snapshot.get("receipts",[]).filter(func(r):return r.get("id")==event["canonical"].get("id"))
			if linked!=[event["canonical"]]:kept.append(p);invalid=true
	_pending_market_events=kept
	if invalid:
		_g()._activity_clock_error="Не подтверждено сохранение изменения рынка героя.";return
	
func _publish_committed_views(snapshot:Dictionary)->void:
	# Do not expose changed own wallet/gear from even a newly written file
	# while a receipt/event proof is unresolved or the world clock stopped.
	if _custody_blocked():return
	var views:Dictionary=snapshot.get("views",{})
	if views!=_confirmed_views:
		_confirmed_views=views.duplicate(true);_view_revision+=1
	for aid in snapshot.get("accounts",{}):
		_confirmed_market_events[aid]=snapshot["accounts"][aid].get("market_events",[]).duplicate(true)

func request_view(section:String)->Dictionary:
	if mode!="guest" or _peer==null or _epoch.is_empty() or not section in ["economy","market","human_chat"]+CoopSocial.SECTIONS:return _fail("Этот раздел недоступен.")
	if section=="human_chat" and (bool(_mirror.get("pending_save",false)) or bool(_mirror.get("human_chat_blocked",true))):return _fail("Чат ожидает подтверждённого сохранения.")
	if section=="market" and bool(_mirror.get("pending_save",false)):return _fail("Рынок ожидает подтверждённого сохранения.")
	if section in CoopSocial.SECTIONS and bool(_mirror.get("social_blocked",true)):return _fail("Состав ожидает подтверждённого сохранения.")
	_rpc_view_request.rpc_id(1,_session_id,_epoch,section)
	return {"ok":true,"pending":true}
@rpc("any_peer","call_remote","reliable")
func _rpc_view_request(session:String,epoch:String,section:String)->void:
	var sender:int=multiplayer.get_remote_sender_id()
	if not _authority() or _registering_peer or sender!=_guest_peer_id or session!=_session_id or epoch!=_epoch or not section in ["economy","market","human_chat"]+CoopSocial.SECTIONS:return
	if section!="economy" and _custody_blocked():return
	if section=="human_chat":
		var own_chat:Dictionary=_chat_session().view_for(_guest_actor_id)
		if own_chat.get("actor_id")==_guest_actor_id:_rpc_view.rpc_id(sender,_session_id,_epoch,section,int(own_chat["revision"]),own_chat)
		return
	var confirmed:Dictionary=_confirmed_views.get(_guest_actor_id,{})
	if confirmed.is_empty():return
	var view:Dictionary={}
	var revision:int=_view_revision
	if section=="economy":view=confirmed.get("economy",{}).duplicate(true)
	elif section in CoopSocial.SECTIONS:view=CoopSocial.public_view(_g(),_guest_actor_id,section,confirmed.get(section,{}))
	else:
		view=CoopEconomy.market_view(_g(),_guest_actor_id,confirmed);revision=_market_revision+_view_revision
		view["events"]=CoopEconomy.event_views(_confirmed_market_events.get(_guest_actor_id,[]),_guest_actor_id)
	if view.get("actor_id")!=_guest_actor_id:return
	_rpc_view.rpc_id(sender,_session_id,_epoch,section,revision,view)

@rpc("authority","call_remote","reliable")
func _rpc_view(session:String,epoch:String,section:String,revision:int,view:Dictionary)->void:
	if mode!="guest" or multiplayer.get_remote_sender_id()!=1 or session!=_session_id or epoch!=_epoch or not section in ["economy","market","human_chat"]+CoopSocial.SECTIONS or view.get("actor_id")!=_guest_actor_id or revision<int(_view_revisions.get(section,-1)):return
	if section in CoopSocial.SECTIONS and (bool(_mirror.get("social_blocked",true)) or revision!=int(_mirror.get("social_revision",-1))):return
	if section=="human_chat" and (bool(_mirror.get("human_chat_blocked",true)) or bool(_mirror.get("pending_save",false)) or revision!=int(_mirror.get("human_chat_revision",-1)) or view.get("revision")!=revision):return
	_view_revisions[section]=revision;_views[section]=view.duplicate(true);status_changed.emit()

func world_replacement_allowed()->bool:
	# A live client cannot load an unrelated local Game. Host keeps its
	# world until all attached/pending guest custody is resolved.
	if mode in ["joining","registering","guest"]:return false
	if mode!="host":return true
	if _peer!=null or _guest_peer_id!=0 or not _pending_receipts.is_empty() or not _pending_market_events.is_empty() or not _pending_social.is_empty() or _pending_social_generation>0:return false
	var game:Node=_g()
	if is_instance_valid(game):
		if game._coop_trade_indeterminate:return false
		for account in game.coop_accounts.values():
			if not account.get("jobs",{}).is_empty():return false
	return true
func status()->Dictionary:
	var game:Node=_g()
	var info:Dictionary={"mode":mode,"connected":mode in ["guest","registering"] or (mode=="host" and _guest_peer_id>1),"listening":_authority(),"world_ready":_game_ready() if mode in ["host","solo"] else not _mirror.is_empty(),"needs_character":mode=="registering" or (mode=="host" and game!=null and game.player.is_empty()),"message":_message,"port":_port,"bind_address":_bind_address,"invite_code":_invite_code if mode=="host" else "","actor_id":_guest_actor_id if mode=="guest" else "player" if mode in ["host","solo"] else "","actor":{},"guest_actor":{},"world":{},"activity":{},"pending_save":false,"pending_command":_pending_command,"last_ack":_last_ack.duplicate(true),"last_receipt":_last_receipt.duplicate(true),"supported_actions":ACTIONS.duplicate() if mode=="guest" else [],"credential":_credential.duplicate(true) if mode!="host" and mode!="solo" else {},"views":_views.duplicate(true) if mode=="guest" else {},"view_revisions":_view_revisions.duplicate(true) if mode=="guest" else {}}
	# The shared last ACK is useful for ordering/error status only. In
	# particular the host must not receive the guest's private projection,
	# and a stale proposal may not linger in this secondary cache.
	info["last_ack"].erase("trade")
	if mode!="guest":info["last_ack"].erase("human_chat")
	if mode in ["host","solo"] and _game_ready():
		info["actor"]={} if game._coop_trade_indeterminate else _actor_view(game.player);info["world"]=_world_view();info["activity"]=game.activity_status();info["pending_save"]=_custody_blocked()
		if mode=="host":
			info["trade_available"]=_trade_ready() and not _custody_blocked()
			info["trade_revision"]=_trade_revision
			info["trade_actions"]=CoopTrade.Commands.duplicate()
			if game._coop_trade_indeterminate:info["message"]=game._activity_clock_error
			info["battle_actions"]=SharedBattle.COMMANDS.duplicate()
			info["battle_offer"]=_shared_battle.view("player") if _shared_battle!=null and not _custody_blocked() else {}
			info["battle_revision"]=int(_shared_battle.revision) if _shared_battle!=null else 0
			var chat:Dictionary=_chat_session().status_for("player",true)
			var own_chat:Dictionary=chat.get("view",{});chat.erase("view");info.merge(chat,true)
			if not own_chat.is_empty():
				info["views"]["human_chat"]=own_chat;info["view_revisions"]["human_chat"]=own_chat["revision"]
		if mode=="host" and not _guest_actor_id.is_empty():
			if not _custody_blocked():_guest_cache=_confirmed_actor_view(game.get_actor(_guest_actor_id))
			info["guest_actor"]=_guest_cache.duplicate(true)
	elif mode=="guest":
		info["trade_actions"]=CoopTrade.Commands.duplicate()
		# A proposal response is valid only for this exact advertised revision.
		info["trade_response"]=_trade_response.duplicate(true)
		info["trade_response_revision"]=_trade_response_revision
		for key in ["actor","world","activity","pending_save","economy_revision","market_revision","social_revision","social_blocked","trade_revision","trade_available","battle_offer","battle_revision","battle_actions","human_chat_actions","human_chat_revision","human_chat_blocked","human_chat_receipt"]:
			if _mirror.has(key):info[key]=_mirror[key]
		if not str(_mirror.get("message","")).is_empty():info["message"]=_mirror["message"]
	return info
func _process(delta:float)->void:
	if mode=="joining":
		_join_elapsed+=delta
		if _join_elapsed>10.0:disconnect_session();_message="Не получено подтверждение хоста.";status_changed.emit()
	elif mode in ["guest","registering"] and _pending_command:
		_command_elapsed+=delta
		if _command_elapsed>12.0:
			_pending_command=false;_message="Ответ не подтверждён. Команда не повторена; если герой создан, используйте сохранённые реквизиты подключения.";status_changed.emit()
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
