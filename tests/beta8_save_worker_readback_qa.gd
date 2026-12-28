extends SceneTree
# Isolated actual compressed Variant round-trip. No live save path.
const Worker=preload("res://scripts/save_worker.gd")
var checks:int=0
var failures:int=0

func check(condition:bool,label:String)->void:
	checks+=1
	if not condition:failures+=1;printerr("FAIL: ",label)

func _initialize()->void:
	call_deferred("_run")

func _raw(path:String,value:Variant,trailing:bool=false)->void:
	var f:=FileAccess.open_compressed(path,FileAccess.WRITE,FileAccess.COMPRESSION_ZSTD)
	if f==null:return
	f.store_var(value,false)
	if trailing:f.store_8(17)
	f.flush()
	f.close()

func _run()->void:
	var folder=OS.get_user_data_dir().path_join("beta8-save-readback-qa-%d-%d"%[OS.get_process_id(),Time.get_ticks_msec()])
	check(DirAccess.make_dir_recursive_absolute(folder)==OK,"isolated scratch created")
	var path=folder.path_join("save.tmp")
	var state={"schema":4,"identity":"world-qa","generation":19,"nested":{"coins":135005,"times":[1,2.25,30000000],"flags":PackedInt32Array([0,5,9])},"records":[{"id":"npc001","items":["warrior","red"]}]}
	var result:Dictionary=Worker.write_blob(state.duplicate(true),path)
	check(result.get("ok",false) and result.get("sha256","")==FileAccess.get_sha256(path),"writer validates exact decoded nested state and returns exact finished file hash")
	var changed=state.duplicate(true)
	changed.nested.coins+=1
	_raw(path,changed)
	check(not Worker._verify_blob(state,path).get("ok",false),"valid compressed but different nested state rejected")
	_raw(path,state,true)
	check(not Worker._verify_blob(state,path).get("ok",false),"valid data with trailing decoded bytes rejected")
	_raw(path,["not","dictionary"])
	check(not Worker._verify_blob(state,path).get("ok",false),"decoded wrong Variant kind rejected")
	var result2:Dictionary=Worker.write_blob(state,path)
	check(result2.get("ok",false),"same expected state works on new write")
	print("BETA8_SAVE_WORKER_READBACK checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
