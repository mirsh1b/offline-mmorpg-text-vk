extends "res://updater/launcher_updater.gd"
## Test-only transport/process doubles. No URL policy is relaxed in production.
var test_root:String=""
var test_channel:String="stable"
var mock_manifest:PackedByteArray=[]
var mock_payload:PackedByteArray=[]
var mock_mode:String="ok"
var mock_running:bool=false
var spawned_path:String=""
var spawned_args:PackedStringArray=[]
var test_completion_args:PackedStringArray=[]

func _completion_args()->PackedStringArray:return super._completion_args() if test_completion_args.is_empty() else test_completion_args
func _runtime_root()->String:return test_root
func _release_channel()->String:return test_channel
func _local_launcher_version()->String:return "1.0.0-beta.1" if test_channel=="beta" else "1.0.0"
func _self_supported()->bool:return true
func _query_game_process()->Dictionary:return {"known":true,"running":mock_running}
func _spawn_executable(path:String,args:PackedStringArray)->int:
	spawned_path=path;spawned_args=args.duplicate();mock_running=true;return 48921

func _transfer(url:String,kind:String,expected:int)->Dictionary:
	await get_tree().process_frame
	if _is_cancel_requested():return {"ok":false,"canceled":true}
	if mock_mode=="offline":return {"ok":false,"network_error":true,"error":"QA: нет сети"}
	if kind=="manifest":
		if url!=_manifest_url():return {"ok":false,"error":"QA: ошибочный адрес канала"}
		return {"ok":true,"body":mock_manifest}
	if not Security.initial_url_allowed(url,kind):return {"ok":false,"error":"QA: неверный URL"}
	var file:=FileAccess.open(Storage.stage_path(test_root,kind),FileAccess.WRITE)
	if file==null:return {"ok":false,"error":"QA: временный файл недоступен"}
	var half:int=mini(128,mock_payload.size())
	file.store_buffer(mock_payload.slice(0,half));file.flush()
	_progress(half,expected)
	if mock_mode=="slow":
		for i in 12:
			await get_tree().process_frame
			if _is_cancel_requested():file.close();return {"ok":false,"canceled":true}
	if mock_mode=="interrupt":file.close();return {"ok":false,"error":"QA: соединение оборвалось","network_error":true}
	file.store_buffer(mock_payload.slice(half));file.flush();file.close()
	_progress(mock_payload.size(),expected)
	return {"ok":true,"bytes":mock_payload.size()}
