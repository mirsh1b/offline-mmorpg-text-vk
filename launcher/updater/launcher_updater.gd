extends Node
## Public Godot launcher API. The project creates this Node once, connects the
## signals, and calls initialize(). No game user:// or other save paths are read.
const Security=preload("res://updater/update_security.gd")
const Storage=preload("res://updater/update_storage.gd")
const Transport=preload("res://updater/update_http.gd")
const Processes=preload("res://updater/update_process.gd")
const HELPER_ARG:String="--rubezh-update-helper"
const COMPLETE_ARG:String="--rubezh-self-update-complete"

signal state_changed(snapshot:Dictionary)
signal progress_changed(downloaded:int,total:int,phase:String)
signal operation_finished(ok:bool,error:String)

var _initialized:bool=false
var _locked:bool=false
var _active:bool=false
var _cancel_requested:bool=false
var _state:String="idle"
var _network:String="unknown"
var _status:String="Подготовка лаунчера…"
var _error:String=""
var _root:String=""
var _launcher_version:String=""
var _channel:String="stable"
var _manifest:Dictionary={}
var _installed:Dictionary={}
var _recorded:Dictionary={}
var _last_action:String=""
var _downloaded:int=0
var _total:int=0
var _phase:String=""
var _speed:int=0
var _progress_at:int=0
var _progress_bytes:int=0
var _game_running:bool=false
var _game_query_known:bool=true
var _game_pid:int=-1
var _scan_at:int=0
var _play_pending:bool=false
# Failure or cancellation stops the chain. Only an explicit Retry can
# restore its original update-and-play intent, starting with a fresh check.
var _retry_play_pending:bool=false

static func handle_helper_startup()->bool:
	# Called at root scene startup BEFORE showing UI. The helper is an ordinary
	# copy of this exact embedded-PCK launcher, not a downloaded script.
	var args:PackedStringArray=OS.get_cmdline_user_args()
	if args.is_empty() or args[0]!=HELPER_ARG:return false
	var tree:=Engine.get_main_loop() as SceneTree
	if tree==null:return true
	var node:Node=load("res://updater/launcher_updater.gd").new()
	tree.root.call_deferred("add_child",node)
	node.call_deferred("_helper_main",args)
	return true

func _runtime_root()->String:
	# The editor binary is not a portable launcher installation. Tests provide
	# an isolated directory by overriding this method in a derived test Node.
	if OS.has_feature("editor"):return ""
	return Security.clean_root(OS.get_executable_path().replace("\\","/").get_base_dir())

func _self_supported()->bool:
	return OS.get_name()=="Windows" and not OS.has_feature("editor") and OS.get_executable_path().replace("\\","/").get_file()==Security.LAUNCHER_NAME

func _release_channel()->String:return "beta" if OS.has_feature("rubezh_launcher_beta") else "stable"

func _manifest_url()->String:return Security.BETA_MANIFEST_URL if _channel=="beta" else Security.MANIFEST_URL

func _local_launcher_version()->String:
	var version:String=str(ProjectSettings.get_setting_with_override("application/config/version"))
	return version if Security.valid_version(version) else ""

func _emit_state()->void:state_changed.emit(get_state())

func _can_game_install()->bool:
	if not _locked or _active or _game_running or not _game_query_known or _manifest.is_empty():return false
	var available:Dictionary=_manifest.get("game",{})
	if available.is_empty():return false
	if not _recorded.is_empty() and Security.compare_versions(str(available["version"]),str(_recorded["version"]))<0:return false
	return _installed.is_empty() or str(_installed.get("sha256"))!=str(available.get("sha256")) or str(_installed.get("version"))!=str(available.get("version"))

func _can_launcher_install()->bool:
	return _locked and not _active and not _game_running and _game_query_known and _self_supported() and not _launcher_version.is_empty() and not _manifest.is_empty() and Security.compare_versions(str(_manifest.get("launcher",{}).get("version","")),_launcher_version)>0

func get_state()->Dictionary:
	var can_play:bool=_locked and not _play_pending and (not _active or _state=="checking") and not _game_running and _game_query_known and not _installed.is_empty()
	var available:String=str(_manifest.get("game",{}).get("version",""))
	var next_launcher:String=str(_manifest.get("launcher",{}).get("version",""))
	var installed_version:String=str(_installed.get("version",""))
	var path:String=Storage.live_path(_root,"game") if not _root.is_empty() else ""
	var can_install:bool=_can_game_install() and not _play_pending
	var can_update_launcher:bool=_can_launcher_install() and not _play_pending
	var can_update_and_play:bool=_locked and not _active and not _play_pending and not _game_running and _game_query_known
	return {"state":_state,"network":_network,"status":_status,"error":_error,"channel":_channel,"manifest_url":_manifest_url(),
		"installed_version":installed_version,"latest_version":available,"launcher_version":_launcher_version,"latest_launcher_version":next_launcher,
		"installed_path":path,"install_dir":_root,"game_running":_game_running,"game_installed":not _installed.is_empty(),
		"game_version":installed_version,"game_available":available,"launcher_available":next_launcher,
		"can_play":can_play,"can_update_and_play":can_update_and_play,"play_pending":_play_pending,"can_check":_locked and not _active and not _play_pending,"can_install":can_install,"can_install_game":can_install,"can_update_launcher":can_update_launcher,
		"retry_update_and_play":_retry_play_pending,
		"can_cancel":_active and _state in ["checking","downloading"],"can_retry":_locked and not _active and not _play_pending and not _last_action.is_empty() and _state in ["canceled","error"],
		"downloaded":_downloaded,"total":_total,"downloaded_bytes":_downloaded,"total_bytes":_total,"speed_bps":_speed,"phase":_phase,"news":_manifest.get("news",[]).duplicate(true)}

func initialize()->void:
	if _initialized:return
	_initialized=true
	_root=_runtime_root()
	_launcher_version=_local_launcher_version()
	_channel=_release_channel()
	if _root.is_empty():
		_error="Лаунчер работает из отдельной экспортированной папки Windows. В редакторе файлы установки не изменяются."
		_status=_error;_state="error";_emit_state();return
	var setup:Dictionary=Storage.setup(_root)
	if not setup["ok"]:_error=str(setup["error"]);_status=_error;_state="error";_emit_state();return
	var acquired:Dictionary=Storage.acquire_lock(_root,OS.get_process_id())
	if not acquired["ok"]:_error=str(acquired["error"]);_status=_error;_state="error";_emit_state();return
	_locked=true
	var channel_result:Dictionary=_claim_channel()
	if not channel_result["ok"]:
		_error=str(channel_result["error"]);_status=_error;_state="error"
		Storage.release_lock(_root,OS.get_process_id());_locked=false;_emit_state()
		if _is_completion_startup():get_tree().quit(4)
		return
	_scan_game(true)
	var game_recovery:Dictionary=Storage.ok()
	if not _game_running and _game_query_known:game_recovery=Storage.recover(_root,"game")
	var launcher_recovery:Dictionary=_complete_self_startup()
	_refresh_installed()
	if not game_recovery["ok"] or not launcher_recovery["ok"]:
		_play_pending=false
		_error=str(game_recovery.get("error",launcher_recovery.get("error","")))
		_status=_error;_state="error"
	else:
		_state="running" if _game_running else "idle"
		_status="Игра запущена." if _game_running else ("Проверенная игра готова к запуску." if not _installed.is_empty() else "Готово к проверке обновлений.")
	_emit_state()
	if _is_completion_startup() and not launcher_recovery["ok"]:get_tree().quit(4);return
	call_deferred("check_updates")

func _completion_args()->PackedStringArray:return OS.get_cmdline_user_args()

func _is_completion_startup()->bool:
	var args:PackedStringArray=_completion_args()
	return not args.is_empty() and args[0]==COMPLETE_ARG

func _claim_channel()->Dictionary:
	if not Storage._work_name_safe(_root,"channel.json"):return Security.bad("Папка канала обновлений небезопасна.")
	var marker:Dictionary=Storage.read_json(_root,"channel.json")
	var exists:bool=FileAccess.file_exists(Storage.update_dir(_root).path_join("channel.json"))
	if exists:
		if marker.get("channel")!=_channel:return Security.bad("Стабильный и бета-лаунчеры требуют разных переносных папок. Файлы игры не изменены.")
		return Storage.ok()
	if _channel=="beta" and FileAccess.file_exists(Storage.live_path(_root,"game")):
		return Security.bad("Для первой установки беты выберите отдельную пустую папку рядом с бета-лаунчером; существующая игра не изменена.")
	if not Storage.write_json(_root,"channel.json",{"channel":_channel}):return Security.bad("Не удалось записать отдельный канал установки.")
	return Storage.ok()

func _exit_tree()->void:
	if _locked:
		Storage.release_lock(_root,OS.get_process_id());_locked=false

func _process(_delta:float)->void:
	if not _locked or Time.get_ticks_msec()-_scan_at<3000:return
	var was_running:bool=_game_running;var was_known:bool=_game_query_known
	_scan_game(false)
	if was_running and not _game_running and _game_query_known and not _active:
		var recovered:Dictionary=Storage.recover(_root,"game")
		_refresh_installed()
		_state="ready" if recovered["ok"] else "error"
		_error="" if recovered["ok"] else str(recovered.get("error",""))
		_status="Игра закрыта." if _error.is_empty() else _error
	if not was_running and _game_running and not _active:
		_state="running";_status="Игра запущена. Обновления приостановлены."
	if was_running!=_game_running or was_known!=_game_query_known:_emit_state()

static func _stored_pid(root:String)->int:
	return Storage._pid_value(Storage.read_json(root,"game-process.json").get("pid"))

static func _native_game_process_state(root:String,extra_pid:int=-1)->Dictionary:
	return Processes.game_state(extra_pid,_stored_pid(root))

func _query_game_process()->Dictionary:return _native_game_process_state(_root,_game_pid)

func _scan_game(_force:bool)->void:
	_scan_at=Time.get_ticks_msec()
	var result:Dictionary=_query_game_process()
	_game_running=bool(result.get("running",false));_game_query_known=bool(result.get("known",false))
	if not _game_running and _game_query_known:
		_game_pid=-1
		if _locked:Storage.remove_json(_root,"game-process.json")

func _refresh_installed()->void:
	_recorded=Storage.read_installed(_root,"game")
	_installed=Storage.verified_install(_root,"game")

func _set_operation(kind:String,phase:String,status:String)->void:
	if not _play_pending:_retry_play_pending=false
	_active=true;_last_action=kind;_cancel_requested=false;_state=phase;_phase=phase;_status=status;_error=""
	_downloaded=0;_total=0;_speed=0;_progress_at=Time.get_ticks_msec();_progress_bytes=0
	_emit_state()

func _progress(bytes:int,total_bytes:int)->void:
	_downloaded=bytes;_total=total_bytes
	var now:int=Time.get_ticks_msec()
	var elapsed:int=now-_progress_at
	if elapsed>=250 or (total_bytes>0 and bytes==total_bytes):
		if elapsed>0:_speed=maxi(0,roundi(float(bytes-_progress_bytes)*1000.0/elapsed))
		_progress_at=now;_progress_bytes=bytes
		progress_changed.emit(_downloaded,_total,_phase)
		_emit_state()

func _is_cancel_requested()->bool:return _cancel_requested

func _transfer(url:String,kind:String,expected:int)->Dictionary:
	# Kept virtual for isolated offline/cancel QA; production always uses the
	# hardcoded repository, TLS verification and explicit redirect validation.
	return await Transport.transfer(self,url,kind,_root,expected,_is_cancel_requested,_progress)

func _finish(result:Dictionary,status:String="")->void:
	_active=false;_cancel_requested=false;_speed=0;_phase=""
	if not result.get("ok",false):
		_retry_play_pending=_play_pending
		_play_pending=false
	if result.get("network_error",false):_network="offline"
	if bool(result.get("ok",false)):
		_error="";_state="running" if _game_running else "ready";_status=status
	elif bool(result.get("canceled",false)):
		_error="";_state="canceled";_status="Операция отменена. Установленные проверенные файлы сохранены."
	else:
		_error=str(result.get("error","Операция не выполнена."));_state="error";_status=_error
	_emit_state()
	operation_finished.emit(bool(result.get("ok",false)),_error)
	if _play_pending:call_deferred("_continue_update_and_play")

func check_updates()->void:
	if not _locked or _active:return
	_set_operation("check","checking","Проверка обновлений…")
	_network="checking";_manifest={};_emit_state()
	call_deferred("_do_check")

func _do_check()->void:
	var transfer:Dictionary=await _transfer(_manifest_url(),"manifest",0)
	if _cancel_requested:transfer={"ok":false,"canceled":true}
	if not bool(transfer.get("ok",false)):
		if transfer.get("canceled",false):_network="unknown"
		elif not transfer.get("network_error",false):_network="online"
		_refresh_installed()
		_finish(transfer);return
	_network="online"
	var parsed:Dictionary=Security.manifest_from_bytes(transfer.get("body",PackedByteArray()),_channel)
	if not parsed["ok"]:_refresh_installed();_finish(parsed);return
	_manifest=parsed
	_scan_game(true)
	_refresh_installed()
	var available:Dictionary=_manifest["game"]
	# An existing executable is not 'installed' until its exact size/hash
	# matches a trusted release. Adoption requires no download or overwrite.
	if _installed.is_empty() and not _game_running and _game_query_known and not Storage.has_transaction(_root,"game") and (_recorded.is_empty() or Security.compare_versions(str(available["version"]),str(_recorded["version"]))>=0):
		if FileAccess.file_exists(Storage.live_path(_root,"game")):
			Storage.adopt_verified(_root,"game",available)
			_refresh_installed()
	var status:String="Манифест релиза проверен."
	if _game_running:status="Игра запущена. Обновление будет доступно после выхода."
	elif _installed.is_empty():status="Доступна установка проверенной версии игры."
	elif Security.compare_versions(str(available["version"]),str(_installed["version"]))>0 or available["sha256"]!=_installed["sha256"]:status="Доступно обновление игры." if Security.compare_versions(str(available["version"]),str(_installed["version"]))>=0 else "Установленная версия новее доступного релиза."
	else:status="Игра актуальна."
	_finish(Storage.ok(),status)

func install_game()->void:
	if _play_pending or not _can_game_install():return
	_retry_play_pending=false
	_begin_install("game")

func update_launcher()->void:
	if _play_pending or not _can_launcher_install():return
	_retry_play_pending=false
	_begin_install("launcher")

func _begin_install(kind:String)->void:
	_scan_game(true)
	if _game_running or not _game_query_known:
		_last_action=kind
		_finish(Security.bad("Закройте игру перед обновлением." if _game_running else "Не удалось убедиться, что игра закрыта. Обновление остановлено."));return
	var spec:Dictionary=_manifest.get(kind,{}).duplicate(true)
	if spec.is_empty():return
	var recovery:Dictionary=Storage.recover(_root,kind)
	if not recovery["ok"]:_last_action=kind;_finish(recovery);return
	var prepared:Dictionary=Storage.prepare_stage(_root,kind)
	if not prepared["ok"]:_last_action=kind;_finish(prepared);return
	_set_operation(kind,"downloading","Загрузка игры…" if kind=="game" else "Загрузка лаунчера…")
	_total=int(spec["size_bytes"]);_emit_state()
	call_deferred("_do_install",kind,spec)

func _do_install(kind:String,spec:Dictionary)->void:
	var transfer:Dictionary=await _transfer(str(spec["url"]),kind,int(spec["size_bytes"]))
	if _cancel_requested:transfer={"ok":false,"canceled":true}
	if not bool(transfer.get("ok",false)):
		Storage.discard_stage(_root,kind);_refresh_installed();_finish(transfer);return
	_state="verifying";_phase="verifying";_status="Проверка SHA-256 и формата EXE…";_emit_state()
	await get_tree().process_frame
	var verified:Dictionary=Storage.verify_stage(_root,kind,spec)
	if not verified["ok"]:
		Storage.discard_stage(_root,kind);_refresh_installed();_finish(verified);return
	_scan_game(true)
	if _game_running or not _game_query_known:
		Storage.discard_stage(_root,kind);_refresh_installed();_finish(Security.bad("Игра запущена или её состояние не подтверждено. Прежняя версия сохранена."));return
	if kind=="launcher":
		await _handoff_launcher(spec)
		return
	_state="installing";_phase="installing";_status="Атомарная установка проверенной версии…";_emit_state()
	await get_tree().process_frame
	_scan_game(true)
	if _game_running or not _game_query_known:
		Storage.discard_stage(_root,kind);_refresh_installed();_finish(Security.bad("Перед заменой обнаружена запущенная игра. Прежняя версия сохранена."));return
	var installed:Dictionary=Storage.begin_swap(_root,"game",spec)
	if installed["ok"]:installed=Storage.finalize(_root,"game")
	if not installed["ok"]:Storage.discard_stage(_root,"game")
	_refresh_installed()
	_finish(installed,"Игра %s установлена и проверена."%str(_installed.get("version","")))

func cancel()->void:
	if not _active or not _state in ["checking","downloading"]:return
	_cancel_requested=true;_status="Отмена загрузки…";_emit_state()

func retry()->void:
	if not _locked or _active or _play_pending:return
	if _retry_play_pending:
		update_and_play()
		return
	match _last_action:
		"game":
			if _can_game_install():install_game();return
		"launcher":
			if _can_launcher_install():update_launcher();return
	check_updates()

func _spawn_executable(path:String,args:PackedStringArray)->int:
	if OS.get_name()!="Windows":return -1
	return OS.create_process(path,args,false)

func launch_game()->bool:
	if not _locked or _play_pending or (_active and _state!="checking"):return false
	_retry_play_pending=false
	_scan_game(true);_refresh_installed()
	if _game_running or not _game_query_known or _installed.is_empty():
		_status="Игра уже запущена." if _game_running else ("Нет подтверждённой локальной версии игры." if _installed.is_empty() else "Не удалось проверить процессы игры.")
		_error=_status;_state="error";_emit_state();return false
	var path:String=Storage.live_path(_root,"game")
	if not Storage._live_safe(_root,"game"):
		_finish(Security.bad("Небезопасный путь запуска."));return false
	# No shell, no elevation, no downloadable command line. The official embedded
	# PCK game retains its own existing Godot user:// directory and save logic.
	var pid:int=_spawn_executable(path,PackedStringArray())
	if pid<=0:_finish(Security.bad("Не удалось запустить Windows-игру."));return false
	_game_pid=pid;_game_running=true
	Storage.write_json(_root,"game-process.json",{"pid":pid})
	_error="";_status="Игра запущена. Обновление будет доступно после выхода."
	if not _active:_state="running"
	_emit_state();return true

# User-initiated chain. A fresh trusted manifest is required; a failed check,
# install or restart never silently starts the previous executable.
func update_and_play()->void:
	if not bool(get_state()["can_update_and_play"]):return
	_retry_play_pending=false
	_play_pending=true
	check_updates()

func _continue_update_and_play()->void:
	if not _play_pending or _active:return
	_scan_game(true)
	_refresh_installed()
	if not _locked or _game_running or not _game_query_known or _manifest.is_empty():
		_finish(Security.bad("Не удалось подтвердить обновления перед запуском."))
		return
	if _can_game_install():
		_begin_install("game")
		return
	var current:Dictionary=_manifest.get("game",{})
	if _installed.is_empty() or current.is_empty() or Security.compare_versions(str(_installed.get("version","")),str(current.get("version","")))<0:
		_finish(Security.bad("Проверенная актуальная игра недоступна."))
		return
	if Security.compare_versions(str(_installed["version"]),str(current["version"]))==0 and not Storage._meta_same(_installed,current):
		_finish(Security.bad("Установленный файл не совпадает с текущим релизом."))
		return
	if Security.compare_versions(str(_manifest.get("launcher",{}).get("version","")),_launcher_version)>0:
		if _can_launcher_install():
			_begin_install("launcher")
		else:
			_finish(Security.bad("Доступна новая версия лаунчера, но безопасное самообновление сейчас невозможно."))
		return
	_play_pending=false
	if not launch_game():
		_retry_play_pending=true
		_emit_state()

func play()->bool:return launch_game()

static func _intent(root:String)->Dictionary:
	var data:Dictionary=Storage.read_json(root,"self-intent.json")
	var spec:Dictionary=Security.local_spec(data.get("new"))
	var previous:Variant=data.get("original")
	var pid:int=Storage._pid_value(data.get("parent_pid"))
	if not Security.valid_hex(data.get("nonce"),32) or spec.is_empty() or not Security.valid_fingerprint(previous) or pid<1 or not data.get("channel") in ["stable","beta"]:return {}
	if data.has("play_after") and not data["play_after"] is bool:return {}
	return {"nonce":data["nonce"],"new":spec,"original":previous,"parent_pid":pid,"channel":data["channel"],"play_after":data.get("play_after",false)}

static func _matches_ready(root:String,nonce:String,phase:String,pid:int)->bool:
	var ready:Dictionary=Storage.read_json(root,"self-ready.json")
	return ready.get("nonce")==nonce and ready.get("phase")==phase and Storage._pid_value(ready.get("pid"))==pid

func _complete_self_startup()->Dictionary:
	var args:PackedStringArray=_completion_args()
	if not args.is_empty() and args[0]==COMPLETE_ARG:
		var intent:Dictionary=_intent(_root)
		if args.size()!=2 or intent.is_empty() or intent["nonce"]!=args[1] or intent["new"]["version"]!=_launcher_version or intent["channel"]!=_channel or not _self_supported() or not Security.same_bytes(Storage.live_path(_root,"launcher"),intent["new"]):
			return Security.bad("Не удалось подтвердить перезапуск нового лаунчера; резерв сохранён.")
		var current:Dictionary=Storage.verified_install(_root,"launcher")
		if not Storage._meta_same(current,intent["new"]):return Security.bad("Версия лаунчера после перезапуска не подтверждена; резерв сохранён.")
		if not Storage.write_json(_root,"self-ready.json",{"nonce":intent["nonce"],"phase":"launcher","pid":OS.get_process_id()}):return Security.bad("Новый лаунчер запущен, но подтверждение перезапуска не записано; резерв сохранён.")
		# The new process is running and consented to its exact verified bytes.
		# A cleanup failure must not make it quit after reporting readiness;
		# leave the transaction/backup for the next ordinary startup instead.
		# The old intent can remain after a successful cleanup. Resume play
		# only once, while the exact replacement transaction and previous
		# fingerprint still exist; repeating an old completion argument
		# must never start the game.
		var txn:Dictionary=Storage._read_txn(_root,"launcher")
		var can_resume:bool=bool(intent.get("play_after",false)) and bool(txn.get("old_exists",false)) and Storage._meta_same(txn.get("new",{}),intent["new"]) and txn.get("old",{})==intent["original"]
		var cleaned:Dictionary=Storage.recover(_root,"launcher")
		_play_pending=cleaned["ok"] and can_resume
		return cleaned if cleaned["ok"] else Storage.ok({"cleanup_warning":cleaned.get("error","")})
	return Storage.recover(_root,"launcher")

func _handoff_launcher(value:Dictionary)->void:
	if not _self_supported():Storage.discard_stage(_root,"launcher");_finish(Security.bad("Самообновление доступно только штатному Windows-лаунчеру RubezhLauncher.exe."));return
	_state="installing";_phase="installing";_status="Подготовка безопасного перезапуска…";_emit_state()
	await get_tree().process_frame
	var copied:Dictionary=Storage.copy_helper(_root)
	if not copied["ok"]:Storage.discard_stage(_root,"launcher");_finish(copied);return
	var nonce:String=Crypto.new().generate_random_bytes(16).hex_encode()
	var spec:Dictionary=Storage._spec(value)
	var intent:Dictionary={"nonce":nonce,"new":spec,"original":copied["fingerprint"],"parent_pid":OS.get_process_id(),"channel":_channel,"play_after":_play_pending}
	if not Security.valid_hex(nonce,32) or not Storage.remove_json(_root,"self-ready.json") or not Storage.write_json(_root,"self-intent.json",intent):
		Storage.discard_stage(_root,"launcher");_finish(Security.bad("Не удалось подготовить журнал перезапуска."));return
	var helper_pid:int=_spawn_executable(Storage.helper_path(_root),PackedStringArray(["--",HELPER_ARG,nonce,str(spec["sha256"]),str(spec["size_bytes"]),str(OS.get_process_id())]))
	if helper_pid<=0:
		Storage.remove_json(_root,"self-intent.json");Storage.discard_stage(_root,"launcher");_finish(Security.bad("Не удалось запустить локальный помощник обновления."));return
	var deadline:int=Time.get_ticks_msec()+20000
	while Time.get_ticks_msec()<deadline:
		var helper_state:Dictionary=Processes.pid_state(helper_pid,Security.HELPER_NAME)
		if not helper_state["known"] or not helper_state["running"]:break
		if _matches_ready(_root,nonce,"helper",helper_pid):
			_scan_game(true)
			if _game_running or not _game_query_known:break
			_state="restarting";_phase="restarting";_status="Перезапуск лаунчера для установки проверенной версии…";_emit_state()
			# The helper must wait until THIS process is entirely gone. Its
			# executable is a distinct, locally verified copy in staging.
			get_tree().quit();return
		await get_tree().create_timer(0.4).timeout
	Storage.remove_json(_root,"self-intent.json")
	Storage.discard_stage(_root,"launcher")
	_finish(Security.bad("Помощник не подтвердил готовность. Лаунчер не заменён."))

func _helper_main(args:PackedStringArray)->void:
	if OS.get_name()!="Windows" or args.size()!=5 or args[0]!=HELPER_ARG or not Security.valid_hex(args[1],32) or not Security.valid_hex(args[2],64) or not Security._numeric(args[3]) or not Security._numeric(args[4]):
		get_tree().quit(2);return
	var own:String=OS.get_executable_path().replace("\\","/")
	var work:String=own.get_base_dir()
	if own.get_file()!=Security.HELPER_NAME or work.get_file()!=Security.UPDATE_DIR:get_tree().quit(2);return
	_root=Security.clean_root(work.get_base_dir())
	_channel=_release_channel()
	if not Storage.setup(_root)["ok"] or not Storage._work_safe(_root,"launcher") or not Storage._work_name_safe(_root,Security.HELPER_NAME):get_tree().quit(2);return
	var intent:Dictionary=_intent(_root)
	if intent.is_empty() or intent["channel"]!=_channel or Storage.read_json(_root,"channel.json").get("channel")!=_channel or intent["nonce"]!=args[1] or intent["new"]["sha256"]!=args[2] or int(intent["new"]["size_bytes"])!=args[3].to_int() or intent["parent_pid"]!=args[4].to_int() or intent["parent_pid"]==OS.get_process_id() or Storage._pid_value(intent["parent_pid"])<1:
		get_tree().quit(2);return
	var parent_state:Dictionary=Processes.pid_state(intent["parent_pid"],Security.LAUNCHER_NAME)
	if not parent_state["known"] or not parent_state["running"] or not Security.same_bytes(own,intent["original"]) or not Security.same_bytes(Storage.live_path(_root,"launcher"),intent["original"]) or not Storage.verify_stage(_root,"launcher",intent["new"])["ok"]:
		get_tree().quit(2);return
	if not Storage.write_json(_root,"self-ready.json",{"nonce":intent["nonce"],"phase":"helper","pid":OS.get_process_id()}):get_tree().quit(2);return
	var deadline:int=Time.get_ticks_msec()+90000
	while Time.get_ticks_msec()<deadline:
		parent_state=Processes.pid_state(intent["parent_pid"],Security.LAUNCHER_NAME)
		if not parent_state["known"]:get_tree().quit(2);return
		if not parent_state["running"]:break
		if _intent(_root).get("nonce")!=intent["nonce"]:get_tree().quit(2);return
		await get_tree().create_timer(0.5).timeout
	parent_state=Processes.pid_state(intent["parent_pid"],Security.LAUNCHER_NAME)
	if not parent_state["known"] or parent_state["running"] or _intent(_root)!=intent:get_tree().quit(2);return
	var lock:Dictionary=Storage.acquire_lock(_root,OS.get_process_id())
	if not lock["ok"]:get_tree().quit(2);return
	_locked=true
	var game_state:Dictionary=_native_game_process_state(_root)
	if not game_state.get("known",false) or game_state.get("running",false) or _intent(_root)!=intent or not Security.same_bytes(Storage.live_path(_root,"launcher"),intent["original"]):
		_relaunch_previous(intent);return
	var swapped:Dictionary=Storage.begin_swap(_root,"launcher",intent["new"])
	if not swapped["ok"]:_relaunch_previous(intent);return
	Storage.release_lock(_root,OS.get_process_id());_locked=false
	var pid:int=_spawn_executable(Storage.live_path(_root,"launcher"),PackedStringArray(["--",COMPLETE_ARG,str(intent["nonce"])]))
	if pid>0:
		deadline=Time.get_ticks_msec()+25000
		while Time.get_ticks_msec()<deadline:
			# Check acknowledgement before PID state: a newly initialized launcher
			# may have been closed normally by the user immediately afterward.
			if _matches_ready(_root,str(intent["nonce"]),"launcher",pid):get_tree().quit();return
			var child_state:Dictionary=Processes.pid_state(pid,Security.LAUNCHER_NAME)
			if not child_state["known"]:get_tree().quit(3);return
			if not child_state["running"]:break
			await get_tree().create_timer(0.5).timeout
		# A still-running unconfirmed child may hold the executable open; never
		# overwrite or kill another process. Keep the backup and transaction.
		var final_state:Dictionary=Processes.pid_state(pid,Security.LAUNCHER_NAME)
		if not final_state["known"] or final_state["running"]:get_tree().quit(3);return
	lock=Storage.acquire_lock(_root,OS.get_process_id())
	if not lock["ok"]:get_tree().quit(3);return
	_locked=true
	# The replacement refused to start or exited before confirming startup.
	# Restore the known old binary, then relaunch without remote arguments.
	if Storage.has_transaction(_root,"launcher"):
		if not Storage.rollback(_root,"launcher")["ok"]:get_tree().quit(3);return
	_relaunch_previous(intent)

func _relaunch_previous(intent:Dictionary)->void:
	if _locked:Storage.release_lock(_root,OS.get_process_id());_locked=false
	Storage.remove_json(_root,"self-intent.json")
	if Security.same_bytes(Storage.live_path(_root,"launcher"),intent["original"]):
		_spawn_executable(Storage.live_path(_root,"launcher"),PackedStringArray())
	get_tree().quit(2)
