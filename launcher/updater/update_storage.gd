extends RefCounted
const Security=preload("res://updater/update_security.gd")
const Processes=preload("res://updater/update_process.gd")
const STATE_FILES:Array[String]=["game-installed.json","launcher-installed.json","game-transaction.json","launcher-transaction.json","game-process.json","self-intent.json","self-ready.json","channel.json"]
const LOCK_NAME:String="launcher-lock"
const LOCK_OWNER:String="owner.json"

static func bad(message:String)->Dictionary:return Security.bad(message)
static func ok(data:Dictionary={})->Dictionary:
	data["ok"]=true;return data

static func update_dir(root:String)->String:return root.path_join(Security.UPDATE_DIR)
static func _kind_ok(kind:String)->bool:return kind in ["game","launcher"]
static func live_path(root:String,kind:String)->String:return root.path_join(Security.fixed_name(kind)) if _kind_ok(kind) else ""
static func stage_path(root:String,kind:String)->String:return update_dir(root).path_join(kind+".part") if _kind_ok(kind) else ""
static func backup_path(root:String,kind:String)->String:return update_dir(root).path_join(kind+".previous.exe") if _kind_ok(kind) else ""
static func helper_path(root:String)->String:return update_dir(root).path_join(Security.HELPER_NAME)
static func _meta_name(kind:String)->String:return kind+"-installed.json"
static func _txn_name(kind:String)->String:return kind+"-transaction.json"

static func setup(root:String)->Dictionary:
	if not Security.safe_root(root) or not Security.safe_child(root,Security.UPDATE_DIR):return bad("Небезопасный путь к папке установки.")
	var work:String=update_dir(root)
	if not DirAccess.dir_exists_absolute(work):
		if FileAccess.file_exists(work) or DirAccess.make_dir_absolute(work)!=OK:return bad("Нет доступа к папке обновлений рядом с лаунчером.")
	if not Security.safe_root(work):return bad("Папка обновлений является ссылкой или недоступна.")
	return ok()

static func _plain_file(dir:String,name:String)->bool:
	return Security.safe_child(dir,name) and not DirAccess.dir_exists_absolute(dir.path_join(name))

static func _work_name_safe(root:String,name:String)->bool:
	return not name.is_empty() and Security.safe_child(root,Security.UPDATE_DIR) and _plain_file(update_dir(root),name)

static func _live_safe(root:String,kind:String)->bool:
	return _kind_ok(kind) and _plain_file(root,Security.fixed_name(kind))

static func _work_safe(root:String,kind:String)->bool:
	if not _kind_ok(kind):return false
	for name in [kind+".part",kind+".previous.exe",_meta_name(kind),_meta_name(kind)+".tmp",_meta_name(kind)+".old",_txn_name(kind),_txn_name(kind)+".tmp",_txn_name(kind)+".old"]:
		if not _work_name_safe(root,name):return false
	return _live_safe(root,kind)

static func _read_json_path(path:String)->Dictionary:
	var f:=FileAccess.open(path,FileAccess.READ)
	if f==null:return {}
	if f.get_length()<2 or f.get_length()>Security.MAX_MANIFEST:return {}
	var parser:=JSON.new()
	if parser.parse(f.get_as_text())!=OK or not parser.data is Dictionary:return {}
	return parser.data

static func read_json(root:String,name:String)->Dictionary:
	if not name in STATE_FILES or not _work_name_safe(root,name):return {}
	return _read_json_path(update_dir(root).path_join(name))

static func _remove_file(path:String)->bool:
	return not FileAccess.file_exists(path) or DirAccess.remove_absolute(path)==OK

static func remove_json(root:String,name:String)->bool:
	if not name in STATE_FILES or not _work_name_safe(root,name):return false
	return _remove_file(update_dir(root).path_join(name))

static func _atomic_json(dir:String,name:String,data:Dictionary)->bool:
	for child in [name,name+".tmp",name+".old"]:
		if not _plain_file(dir,child):return false
	var path:String=dir.path_join(name)
	var temp:String=dir.path_join(name+".tmp")
	var old:String=dir.path_join(name+".old")
	# Recover an interrupted metadata rename before writing another version.
	if FileAccess.file_exists(old):
		if not FileAccess.file_exists(path):
			if DirAccess.rename_absolute(old,path)!=OK:return false
		elif not _remove_file(old):return false
	if not _remove_file(temp):return false
	var content:String=JSON.stringify(data)
	if content.to_utf8_buffer().size()>Security.MAX_MANIFEST:return false
	var f:=FileAccess.open(temp,FileAccess.WRITE)
	if f==null:return false
	f.store_string(content);f.flush();var result:Error=f.get_error();f.close()
	if result!=OK:return false
	var existed:bool=FileAccess.file_exists(path)
	if existed and DirAccess.rename_absolute(path,old)!=OK:return false
	if DirAccess.rename_absolute(temp,path)!=OK:
		if existed:DirAccess.rename_absolute(old,path)
		return false
	if existed:_remove_file(old)
	return true

static func write_json(root:String,name:String,data:Dictionary)->bool:
	if not name in STATE_FILES or not _work_name_safe(root,name):return false
	return _atomic_json(update_dir(root),name,data)

static func _spec(value:Dictionary)->Dictionary:
	return Security.local_spec({"version":value.get("version"),"sha256":value.get("sha256"),"size_bytes":value.get("size_bytes")})

static func read_installed(root:String,kind:String)->Dictionary:
	if not _work_safe(root,kind):return {}
	return Security.local_spec(read_json(root,_meta_name(kind)))

static func verified_install(root:String,kind:String)->Dictionary:
	var spec:Dictionary=read_installed(root,kind)
	if spec.is_empty():return {}
	var path:String=live_path(root,kind)
	return spec if Security.same_bytes(path,spec) and Security.is_windows_executable(path) else {}

static func _meta_same(a:Dictionary,b:Dictionary)->bool:
	return not a.is_empty() and not b.is_empty() and a.get("version")==b.get("version") and a.get("sha256")==b.get("sha256") and int(a.get("size_bytes",0))==int(b.get("size_bytes",-1))

static func adopt_verified(root:String,kind:String,value:Dictionary)->Dictionary:
	var spec:Dictionary=_spec(value)
	if spec.is_empty() or not _work_safe(root,kind):return bad("Небезопасный путь или версия установки.")
	if FileAccess.file_exists(update_dir(root).path_join(_txn_name(kind))):return bad("Сначала завершите прежнюю транзакцию обновления.")
	if not Security.same_bytes(live_path(root,kind),spec) or not Security.is_windows_executable(live_path(root,kind)):return bad("Локальная копия не совпадает с проверенным релизом.")
	if not write_json(root,_meta_name(kind),spec):return bad("Не удалось записать сведения о проверенной версии.")
	return ok({"spec":spec})

static func prepare_stage(root:String,kind:String)->Dictionary:
	if not _work_safe(root,kind):return bad("Временный путь недоступен или является ссылкой.")
	if FileAccess.file_exists(update_dir(root).path_join(_txn_name(kind))):return bad("Обновление не завершено; сохранена резервная версия.")
	if not _remove_file(stage_path(root,kind)):return bad("Не удалось очистить временный файл обновления.")
	return ok({"path":stage_path(root,kind)})

static func discard_stage(root:String,kind:String)->bool:
	# Never touch a transaction-owned payload or anything outside known paths.
	return _work_safe(root,kind) and not FileAccess.file_exists(update_dir(root).path_join(_txn_name(kind))) and _remove_file(stage_path(root,kind))

static func verify_stage(root:String,kind:String,value:Dictionary)->Dictionary:
	var spec:Dictionary=_spec(value)
	if spec.is_empty() or not _work_safe(root,kind):return bad("Недопустимый путь или сведения о загруженном файле.")
	var path:String=stage_path(root,kind)
	if not Security.same_bytes(path,spec):return bad("SHA-256 или размер загруженного файла не совпадает с манифестом.")
	if not Security.is_windows_executable(path):return bad("Загрузка не является допустимым 64-битным Windows EXE; архивы не поддерживаются.")
	return ok({"spec":spec})

static func _any_fingerprint(path:String)->Dictionary:
	var f:=FileAccess.open(path,FileAccess.READ)
	if f==null:return {}
	var bytes:int=f.get_length();f.close()
	if bytes<0 or bytes>Security.MAX_ASSET:return {}
	var hash:String=FileAccess.get_sha256(path).to_lower()
	return {"size_bytes":bytes,"sha256":hash} if Security.valid_hex(hash,64) else {}

static func _valid_old(value:Variant)->bool:
	if not value is Dictionary or not Security.valid_hex(value.get("sha256"),64):return false
	var size:Variant=value.get("size_bytes")
	return (size is int or size is float) and is_finite(float(size)) and float(size)==floor(float(size)) and float(size)>=0 and float(size)<=float(Security.MAX_ASSET)

static func _same_old(path:String,expected:Dictionary)->bool:
	if not _valid_old(expected):return false
	var fp:Dictionary=_any_fingerprint(path)
	return not fp.is_empty() and int(fp["size_bytes"])==int(expected["size_bytes"]) and str(fp["sha256"])==str(expected["sha256"])

static func _read_txn(root:String,kind:String)->Dictionary:
	var txn:Dictionary=read_json(root,_txn_name(kind))
	if txn.is_empty() or txn.get("schema")!=1 or txn.get("kind")!=kind or not txn.get("old_exists") is bool or not txn.get("old") is Dictionary or not txn.get("old_meta") is Dictionary:return {}
	if txn["old_exists"] and not _valid_old(txn["old"]):return {}
	if not txn["old_exists"] and not txn["old"].is_empty():return {}
	var spec:Dictionary=Security.local_spec(txn.get("new"))
	if spec.is_empty():return {}
	if not txn["old_meta"].is_empty():
		var previous:Dictionary=Security.local_spec(txn["old_meta"])
		if previous.is_empty() or not txn["old_exists"] or int(previous["size_bytes"])!=int(txn["old"]["size_bytes"]) or previous["sha256"]!=txn["old"]["sha256"]:return {}
		txn["old_meta"]=previous
	txn["new"]=spec
	return txn

static func has_transaction(root:String,kind:String)->bool:
	return _kind_ok(kind) and _work_name_safe(root,_txn_name(kind)) and FileAccess.file_exists(update_dir(root).path_join(_txn_name(kind)))

static func begin_swap(root:String,kind:String,value:Dictionary)->Dictionary:
	# Caller serializes operations and checks that the game is not running.
	var verified:Dictionary=verify_stage(root,kind,value)
	if not verified["ok"]:return verified
	if has_transaction(root,kind) or FileAccess.file_exists(backup_path(root,kind)):return bad("Найдена незавершённая операция; прежний файл не перезаписан.")
	var spec:Dictionary=verified["spec"]
	var live:String=live_path(root,kind);var backup:String=backup_path(root,kind);var stage:String=stage_path(root,kind)
	var existed:bool=FileAccess.file_exists(live)
	var old:Dictionary=_any_fingerprint(live) if existed else {}
	if existed and old.is_empty():return bad("Не удалось безопасно сохранить прежний файл.")
	var old_meta:Dictionary=read_installed(root,kind)
	if not old_meta.is_empty() and (not existed or int(old_meta["size_bytes"])!=int(old.get("size_bytes",-1)) or old_meta["sha256"]!=old.get("sha256")):old_meta={}
	var txn:Dictionary={"schema":1,"kind":kind,"new":spec,"old_exists":existed,"old":old,"old_meta":old_meta}
	if not write_json(root,_txn_name(kind),txn):return bad("Не удалось создать журнал транзакции обновления.")
	if existed and DirAccess.rename_absolute(live,backup)!=OK:
		# Windows may still have the game open. Original bytes stay intact.
		var reverted:Dictionary=rollback(root,kind)
		return bad("Файл занят или доступ запрещён. "+("Прежняя версия сохранена." if reverted["ok"] else "Резерв сохранён для восстановления."))
	if DirAccess.rename_absolute(stage,live)!=OK or not Security.same_bytes(live,spec) or not Security.is_windows_executable(live):
		var reverted:Dictionary=rollback(root,kind)
		return bad("Не удалось заменить файл. "+("Прежняя версия восстановлена." if reverted["ok"] else "Резерв сохранён для восстановления."))
	if not write_json(root,_meta_name(kind),spec):
		var reverted:Dictionary=rollback(root,kind)
		return bad("Не удалось записать версию. "+("Прежняя версия восстановлена." if reverted["ok"] else "Резерв сохранён для восстановления."))
	# Do not remove the backup here. A launcher helper must still be able to
	# roll back if starting the replacement executable fails.
	return ok({"spec":spec})

static func rollback(root:String,kind:String)->Dictionary:
	if not _work_safe(root,kind):return bad("Небезопасный путь; резервный файл не тронут.")
	var txn:Dictionary=_read_txn(root,kind)
	if txn.is_empty():return bad("Журнал обновления повреждён; резервный файл не тронут.")
	var live:String=live_path(root,kind);var backup:String=backup_path(root,kind)
	var live_exists:bool=FileAccess.file_exists(live)
	var backup_exists:bool=FileAccess.file_exists(backup)
	var old_exists:bool=txn["old_exists"]
	if backup_exists and (not old_exists or not _same_old(backup,txn["old"])):return bad("Резерв не соответствует журналу; файлы не тронуты.")
	var live_is_old:bool=live_exists and old_exists and _same_old(live,txn["old"])
	if live_exists and not live_is_old and not Security.same_bytes(live,txn["new"]):return bad("Локальный файл изменён извне; ничего не перезаписано.")
	if old_exists and not live_is_old and not backup_exists:return bad("Не найдено проверенное содержимое прежней версии.")
	if live_exists and not live_is_old:
		# Only the exact known new payload can be removed; a valid old backup
		# is mandatory before discarding it when there was an old executable.
		if not _remove_file(live):return bad("Новая версия ещё занята; резерв сохранён.")
	if old_exists and not live_is_old:
		if DirAccess.rename_absolute(backup,live)!=OK or not _same_old(live,txn["old"]):return bad("Не удалось восстановить резерв; резерв сохранён.")
	elif backup_exists and not _remove_file(backup):return bad("Не удалось очистить лишнюю резервную копию.")
	var previous:Dictionary=txn["old_meta"]
	if not previous.is_empty():
		if not write_json(root,_meta_name(kind),previous):return bad("Прежние байты восстановлены, но сведения о версии не записаны.")
	elif not remove_json(root,_meta_name(kind)):return bad("Прежние байты сохранены, но сведения о версии не очищены.")
	if not remove_json(root,_txn_name(kind)):return bad("Версия восстановлена, но журнал не очищен.")
	return ok({"rolled_back":true})

static func finalize(root:String,kind:String)->Dictionary:
	if not _work_safe(root,kind):return bad("Небезопасный путь; резерв сохранён.")
	var txn:Dictionary=_read_txn(root,kind)
	if txn.is_empty() or not _meta_same(verified_install(root,kind),txn["new"]):return bad("Новая версия не подтверждена; резерв сохранён.")
	var backup:String=backup_path(root,kind)
	if FileAccess.file_exists(backup):
		if not txn["old_exists"] or not _same_old(backup,txn["old"]):return bad("Резерв не соответствует журналу; он не изменён.")
		if not _remove_file(backup):return bad("Не удалось удалить прежний резерв; новая версия проверена.")
	if not remove_json(root,_txn_name(kind)):return bad("Новая версия проверена, но журнал не очищен.")
	return ok({"spec":txn["new"]})

static func recover(root:String,kind:String)->Dictionary:
	if not _work_safe(root,kind):return bad("Небезопасный путь установки; восстановление остановлено.")
	if not has_transaction(root,kind):
		if FileAccess.file_exists(backup_path(root,kind)):return bad("Найден резерв без журнала; файл не изменён.")
		return ok()
	var txn:Dictionary=_read_txn(root,kind)
	if txn.is_empty():return bad("Повреждён журнал транзакции; резерв сохранён.")
	if Security.same_bytes(live_path(root,kind),txn["new"]) and Security.is_windows_executable(live_path(root,kind)):
		# A crash after the rename but before recording local metadata is
		# recoverable only because the journal contains the checked SHA and size.
		if not _meta_same(read_installed(root,kind),txn["new"]) and not write_json(root,_meta_name(kind),txn["new"]):return bad("Новая версия проверена, но журнал пока не завершён.")
		return finalize(root,kind)
	return rollback(root,kind)

static func copy_helper(root:String)->Dictionary:
	if not _live_safe(root,"launcher") or not _work_name_safe(root,Security.HELPER_NAME):return bad("Небезопасный путь helper.")
	var live:String=live_path(root,"launcher");var helper:String=helper_path(root)
	if not Security.is_windows_executable(live):return bad("Лаунчер должен быть штатным Windows EXE с именем RubezhLauncher.exe.")
	var fp:Dictionary=Security.file_fingerprint(live)
	if fp.is_empty():return bad("Не удалось проверить исходный лаунчер.")
	if not _remove_file(helper):return bad("Предыдущий helper ещё занят; повторите позже.")
	if DirAccess.copy_absolute(live,helper)!=OK or not Security.same_bytes(helper,fp) or not Security.is_windows_executable(helper):return bad("Не удалось создать проверенную копию helper.")
	return ok({"fingerprint":fp})

static func _lock_path(root:String)->String:return update_dir(root).path_join(LOCK_NAME)

static func _lock_safe(root:String)->bool:
	return Security.safe_child(root,Security.UPDATE_DIR) and Security.safe_child(update_dir(root),LOCK_NAME)

static func _read_owner(root:String)->Dictionary:
	var folder:String=_lock_path(root)
	if not _lock_safe(root) or not _plain_file(folder,LOCK_OWNER):return {}
	return _read_json_path(folder.path_join(LOCK_OWNER))

static func _pid_value(value:Variant)->int:
	if not (value is int or value is float) or not is_finite(float(value)) or float(value)<1 or float(value)>2147483647 or float(value)!=floor(float(value)):return -1
	return int(value)

static func acquire_lock(root:String,pid:int)->Dictionary:
	if not _lock_safe(root):return bad("Папка блокировки небезопасна.")
	var folder:String=_lock_path(root)
	if DirAccess.dir_exists_absolute(folder):
		var owner:Dictionary=_read_owner(root)
		var previous:int=_pid_value(owner.get("pid"))
		if previous==pid:return ok()
		var contents:=DirAccess.open(folder)
		if contents==null or not contents.get_directories().is_empty():return bad("Небезопасное содержимое блокировки.")
		for child in contents.get_files():
			if not child in [LOCK_OWNER,LOCK_OWNER+".tmp",LOCK_OWNER+".old"] or not _plain_file(folder,child):return bad("Неизвестный файл блокировки; он не изменён.")
		# A crash between mkdir and writing owner may leave a known temporary
		# file. Read only a safe known marker; otherwise an empty orphan must
		# be provably older than a full minute before it can be removed.
		if previous<1:
			for child in [LOCK_OWNER+".old",LOCK_OWNER+".tmp"]:
				if _plain_file(folder,child):
					previous=_pid_value(_read_json_path(folder.path_join(child)).get("pid"))
					if previous>0:break
		var process_state:Dictionary=Processes.pid_state(previous)
		if previous<1:
			var modified:int=FileAccess.get_modified_time(folder)
			if modified<=0 or Time.get_unix_time_from_system()-modified<60.0:return bad("Блокировка ещё создаётся или не подтверждена; повторите позже.")
		elif not process_state["known"] or process_state["running"]:return bad("Другой экземпляр лаунчера использует папку обновлений.")
		# Only remove safe, known stale markers; never recursively delete.
		for child in contents.get_files():
			if not _remove_file(folder.path_join(child)):return bad("Не удалось освободить прежнюю блокировку.")
		if DirAccess.remove_absolute(folder)!=OK:return bad("Не удалось освободить прежнюю блокировку.")
	if DirAccess.make_dir_absolute(folder)!=OK:return bad("Другой экземпляр уже начал обновление.")
	if not _atomic_json(folder,LOCK_OWNER,{"pid":pid}):
		return bad("Не удалось записать блокировку лаунчера.")
	return ok()

static func release_lock(root:String,pid:int)->void:
	if not _lock_safe(root):return
	var folder:String=_lock_path(root)
	if _pid_value(_read_owner(root).get("pid"))!=pid:return
	if _remove_file(folder.path_join(LOCK_OWNER)):DirAccess.remove_absolute(folder)
