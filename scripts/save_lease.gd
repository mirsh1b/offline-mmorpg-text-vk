extends RefCounted
## A local save slot has one writable session, independently of the launcher.
## Atomic *publication* of independent claim files precedes enumeration. Two
## contenders can both yield, but cannot both observe themselves as sole live
## owner. A killed process leaves only its own unique claim; no contender ever
## takes over by renaming/deleting a common lock directory.

static var _process_nonce:String=""
var slot:String=""
var marker:String=""
var token:String=""
var last_error:String=""
const RECOVERY_HINT:=" Закройте все экземпляры и перезапустите игру. Если блокировка осталась и игра точно не запущена, перенесите в резерв только папку с суффиксом .writers рядом с сохранением, не само сохранение."

static func canonical(path:String)->String:
	return ProjectSettings.globalize_path(path).simplify_path()

static func _nonce()->String:
	return Crypto.new().generate_random_bytes(16).hex_encode()

static func _hex_nonce(value:Variant)->bool:
	if not value is String or value.length()!=32:return false
	for c in value:
		if not c in "0123456789abcdef":return false
	return true

static func _pid(value:Variant)->int:
	if not (value is int or value is float) or not is_finite(float(value)) or float(value)<1.0 or float(value)>2147483647.0 or floor(float(value))!=float(value):return -1
	return int(value)

static func _read_marker(path:String)->Dictionary:
	var f:=FileAccess.open(path,FileAccess.READ)
	if f==null or f.get_length()>1024:return {}
	var info:Variant=JSON.parse_string(f.get_as_text())
	if not info is Dictionary:return {}
	var pid:=_pid(info.get("pid"))
	if pid<1 or not _hex_nonce(info.get("process")) or not _hex_nonce(info.get("token")):return {}
	if path.get_file()!="%d_%s.claim"%[pid,info["token"]]:return {}
	return info

# OS.is_process_running is documented for child PIDs only. On the supported
# Linux/Windows hosts use an independent process-table query, as the launcher
# already does. Unknown liveness is never interpreted as an exited writer.
static func _windows_liveness(pid:int)->int:
	var system:=str(OS.get_environment("SystemRoot")).replace("\\","/")
	if system.length()<4 or system[1]!=":" or system[2]!="/" or not system.is_absolute_path() or ".." in system.split("/"):return -1
	var path:=system.path_join("System32/tasklist.exe")
	if not FileAccess.file_exists(path):return -1
	var output:Array=[]
	if OS.execute(path,PackedStringArray(["/FO","CSV","/NH"]),output,true,false)!=0 or output.is_empty():return -1
	var rows:=0
	for line in str(output[0]).split("\n",false):
		var row:=line.strip_edges()
		if row.is_empty():continue
		if not row.begins_with("\""):return -1
		rows+=1
		var first:=row.find("\",\"",1)
		var second:=row.find("\",\"",first+3) if first>=0 else -1
		if first<1 or second<=first+3:return -1
		var value:=row.substr(first+3,second-(first+3))
		if not value.is_valid_int():return -1
		if value.to_int()==pid:return 1
	return 0 if rows>0 else -1

static func _linux_line(path:String)->String:
	var file:=FileAccess.open(path,FileAccess.READ)
	return "" if file==null else file.get_line().strip_edges()

static func _linux_namespace()->String:
	var folder:=DirAccess.open("/proc/self/ns")
	if folder==null:return ""
	return folder.read_link("pid")

static func _linux_start(pid:int)->String:
	# /proc/<pid>/stat field 22 is the kernel start time; parse past the last
	# closing parenthesis because comm (field 2) can contain spaces or ')'.
	var text:=_linux_line("/proc/%d/stat"%pid)
	var end:=text.rfind(")")
	if end<0:return ""
	var tail:=text.substr(end+1).strip_edges().split(" ",false)
	return tail[19] if tail.size()>19 and tail[19].is_valid_int() else ""

static func _proc_visibility_known()->bool:
	var file:=FileAccess.open("/proc/mounts",FileAccess.READ)
	if file==null:return false
	for _i in range(1024):
		var line:=file.get_line().strip_edges()
		if line.is_empty():return false
		var columns:=line.split(" ",false)
		if columns.size()<4 or columns[1]!="/proc" or columns[2]!="proc":continue
		for opt in columns[3].split(",",false):
			if opt.begins_with("hidepid=") and opt!="hidepid=0":return false
		return true
	return false

static func _machine()->String:
	var id:=OS.get_unique_id()
	return "" if id.is_empty() else id.sha256_text()

static func _liveness(info:Dictionary)->int:
	var pid:=_pid(info.get("pid"))
	# Same process nonce identifies distinct Game instances in this process.
	if pid==OS.get_process_id() and info.get("process")==_process_nonce:return 1
	var host:=_machine()
	if host.is_empty() or info.get("host","")!=host:return -1
	if OS.get_name()=="Linux":
		var boot:=_linux_line("/proc/sys/kernel/random/boot_id")
		var old_boot:=str(info.get("boot",""))
		if boot.is_empty() or old_boot.is_empty():return -1
		if boot!=old_boot:return 0 # known same host, previous boot is dead
		var ns:=_linux_namespace()
		if ns.is_empty() or info.get("namespace","")!=ns:return -1
		var start:=_linux_start(pid)
		var prev_start:=str(info.get("start",""))
		if not start.is_empty() and not prev_start.is_empty():return 1 if start==prev_start else 0
		if DirAccess.dir_exists_absolute("/proc/%d"%pid):return 1
		return 0 if _proc_visibility_known() else -1
	if OS.get_name()=="Windows":
		# On the same Windows host the current PID cannot belong to another
		# live OS process. Any other live PID (even reused) blocks conservatively.
		if pid==OS.get_process_id():return 0
		return _windows_liveness(pid)
	return -1

func held(path:String)->bool:
	if slot!=canonical(path) or marker.is_empty():return false
	var info:=_read_marker(marker)
	return info.get("token")==token and info.get("process")==_process_nonce and _pid(info.get("pid"))==OS.get_process_id()

func release()->void:
	# Only remove a file whose identity still matches this exact claimant.
	if not slot.is_empty() and held(slot):DirAccess.remove_absolute(marker)
	slot=""; marker=""; token=""

func acquire(path:String)->bool:
	var destination:=canonical(path)
	if held(destination):return true
	release()
	last_error=""
	var parent:=DirAccess.open(destination.get_base_dir())
	var claims:=destination+".writers"
	if parent==null or parent.is_link(destination.get_file()) or parent.is_link(claims.get_file()):
		last_error="Не удалось безопасно открыть папку сохранения.";return false
	if not DirAccess.dir_exists_absolute(claims) and DirAccess.make_dir_absolute(claims)!=OK and not DirAccess.dir_exists_absolute(claims):
		last_error="Не удалось открыть блокировку сохранения.";return false
	if _process_nonce.is_empty():_process_nonce=_nonce()
	var candidate_token:=_nonce()
	if not _hex_nonce(candidate_token) or not _hex_nonce(_process_nonce):
		last_error="Не удалось создать идентификатор сеанса сохранения.";return false
	var base:="%d_%s"%[OS.get_process_id(),candidate_token]
	var pending:=claims.path_join(base+".pending")
	var candidate:=claims.path_join(base+".claim")
	var f:=FileAccess.open(pending,FileAccess.WRITE)
	if f==null:last_error="Не удалось создать блокировку сохранения.";return false
	var owner:Dictionary={"pid":OS.get_process_id(),"process":_process_nonce,"token":candidate_token,"host":_machine()}
	if OS.get_name()=="Linux":
		owner["boot"]=_linux_line("/proc/sys/kernel/random/boot_id")
		owner["namespace"]=_linux_namespace()
		owner["start"]=_linux_start(OS.get_process_id())
	f.store_string(JSON.stringify(owner))
	f.flush()
	var error:=f.get_error()
	f=null
	# Pending files are not ownership claims. A crash before atomic rename
	# cannot leave an ambiguous claimant; the published file is complete.
	if error!=OK or DirAccess.rename_absolute(pending,candidate)!=OK:
		DirAccess.remove_absolute(pending)
		last_error="Не удалось записать блокировку сохранения.";return false
	slot=destination;marker=candidate;token=candidate_token
	var directory:=DirAccess.open(claims)
	if directory==null or not held(destination):
		release();last_error="Не удалось проверить блокировку сохранения.";return false
	for name in directory.get_directories():
		if name.ends_with(".claim"):
			release();last_error="Не удалось подтвердить владельца сохранения. Файл защищён."+RECOVERY_HINT;return false
	for name in directory.get_files():
		if not name.ends_with(".claim") or name==candidate.get_file():continue
		var other:=claims.path_join(name)
		if directory.is_link(name):
			release();last_error="Не удалось подтвердить владельца сохранения. Файл защищён."+RECOVERY_HINT;return false
		var info:=_read_marker(other)
		if info.is_empty():
			# A claimant may have released while this directory was enumerated.
			if not FileAccess.file_exists(other):continue
			release();last_error="Не удалось подтвердить владельца сохранения. Файл защищён."+RECOVERY_HINT;return false
		var state:=_liveness(info)
		if state!=0:
			release();last_error="Сохранение открыто другим экземпляром игры или его состояние неизвестно."+RECOVERY_HINT;return false
		# Dead, privately named claim; remove only unchanged validated marker.
		if _read_marker(other)==info:DirAccess.remove_absolute(other)
	return true
