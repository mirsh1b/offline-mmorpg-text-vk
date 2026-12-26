extends SceneTree
## Optional live endpoint QA. `-- beta assets` verifies both actual release
## EXEs over the production HTTPS path without installing or executing either.
const Security=preload("res://updater/update_security.gd")
const Storage=preload("res://updater/update_storage.gd")
const Transport=preload("res://updater/update_http.gd")
var runner:Node
var last_progress:int=0

func _initialize()->void:
	call_deferred("_run")
func _cancelled()->bool:return false
func _progress(bytes:int,total:int)->void:
	if bytes==total or bytes-last_progress>=16777216:
		last_progress=bytes;print("LIVE_PROGRESS bytes=",bytes," total=",total)
func _run()->void:
	var args:PackedStringArray=OS.get_cmdline_user_args()
	var channel:String="beta" if args.has("beta") else "stable"
	var endpoint:String=Security.BETA_MANIFEST_URL if channel=="beta" else Security.MANIFEST_URL
	var portable:String=OS.get_user_data_dir().path_join("live verification Рубеж %d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(portable)
	var prepared:Dictionary=Storage.setup(portable)
	if not prepared["ok"]:printerr(prepared["error"]);quit(1);return
	runner=Node.new();root.add_child(runner)
	var response:Dictionary=await Transport.transfer(runner,endpoint,"manifest",portable,0,_cancelled,_progress)
	if not response["ok"]:printerr("LIVE_MANIFEST_FAIL ",response.get("error",""));quit(1);return
	var parsed:Dictionary=Security.manifest_from_bytes(response["body"],channel)
	if not parsed["ok"]:printerr("LIVE_MANIFEST_FAIL ",parsed.get("error",""));quit(1);return
	print("LIVE_MANIFEST_PASS channel=",channel," game=",parsed["game"]["version"]," launcher=",parsed["launcher"]["version"])
	if args.has("assets"):
		for kind in ["game","launcher"]:
			last_progress=0
			var spec:Dictionary=parsed[kind]
			if not Storage.prepare_stage(portable,kind)["ok"]:printerr("LIVE_STAGE_FAIL ",kind);quit(1);return
			var fetched:Dictionary=await Transport.transfer(runner,spec["url"],kind,portable,int(spec["size_bytes"]),_cancelled,_progress)
			if not fetched["ok"]:Storage.discard_stage(portable,kind);printerr("LIVE_DOWNLOAD_FAIL ",kind," ",fetched.get("error",""));quit(1);return
			var verified:Dictionary=Storage.verify_stage(portable,kind,spec)
			Storage.discard_stage(portable,kind)
			if not verified["ok"]:printerr("LIVE_VERIFY_FAIL ",kind," ",verified.get("error",""));quit(1);return
			print("LIVE_ASSET_PASS kind=",kind," verified_bytes=",spec["size_bytes"]," sha256=",spec["sha256"])
	print("LIVE_ENDPOINT_QA PASS; no release executable installed or run")
	quit()
