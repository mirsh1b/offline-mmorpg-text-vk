extends RefCounted
const Security=preload("res://updater/update_security.gd")

static func _unknown()->Dictionary:return {"known":false,"running":false}
static func _result(running:bool)->Dictionary:return {"known":true,"running":running}

static func _tasklist_path()->String:
	# Directly execute the fixed Windows system utility, never a shell or a
	# manifest-supplied command. No PATH lookup or untrusted arguments.
	var system_root:String=str(OS.get_environment("SystemRoot")).replace("\\","/")
	if not Security.safe_root(system_root):return ""
	var system_dir:String=system_root.path_join("System32")
	if not Security.safe_root(system_dir) or not Security.safe_child(system_dir,"tasklist.exe"):return ""
	var path:String=system_dir.path_join("tasklist.exe")
	return path if FileAccess.file_exists(path) else ""

static func _csv_row(line:String)->Dictionary:
	# tasklist /FO CSV /NH emits quoted name, PID, session, etc. We only need
	# name and PID; no assumption about localized informational text.
	var row:String=line.strip_edges()
	if not row.begins_with("\""):return {}
	var first:int=row.find("\",\"",1)
	var second:int=row.find("\",\"",first+3) if first>=0 else -1
	if first<1 or second<=first+3:return {}
	var pid_text:String=row.substr(first+3,second-(first+3))
	if not Security._numeric(pid_text):return {}
	return {"name":row.substr(1,first-1).to_lower(),"pid":pid_text.to_int()}

static func _tasklist(filter:String,expected_name:String="",expected_pid:int=-1)->Dictionary:
	var path:String=_tasklist_path()
	if path.is_empty():return _unknown()
	var output:Array=[]
	var code:int=OS.execute(path,PackedStringArray(["/FI",filter,"/FO","CSV","/NH"]),output,true,false)
	if code!=0 or output.is_empty():return _unknown()
	for line in str(output[0]).split("\n",false):
		var row:Dictionary=_csv_row(line)
		if row.is_empty():
			if line.strip_edges().begins_with("\""):return _unknown()
			continue
		if (expected_name.is_empty() or row["name"]==expected_name.to_lower()) and (expected_pid<0 or int(row["pid"])==expected_pid):return _result(true)
	return _result(false)

static func pid_state(pid:int,expected_name:String="")->Dictionary:
	if pid<1:return _result(false)
	if pid==OS.get_process_id():return _result(true)
	# Godot's OS.is_process_running may only know children. The helper also
	# monitors its parent, and a persisted game PID may be from an earlier
	# launcher. Query the actual OS process table rather than assume dead.
	if OS.get_name()=="Windows":return _tasklist("PID eq %d"%pid,expected_name,pid)
	if OS.get_name()=="Linux" and DirAccess.dir_exists_absolute("/proc"):
		return _result(DirAccess.dir_exists_absolute("/proc/%d"%pid))
	return _unknown()

static func game_state(extra_pid:int,recorded_pid:int)->Dictionary:
	if OS.get_name()=="Windows":
		# Catch any game started from Explorer or another launcher instance, not
		# just our child. A same-name game in another folder conservatively blocks.
		return _tasklist("IMAGENAME eq Rubezh.exe","Rubezh.exe")
	for pid in [extra_pid,recorded_pid]:
		if pid>0:
			var state:Dictionary=pid_state(pid)
			if not state["known"] or state["running"]:return state
	return _result(false)
