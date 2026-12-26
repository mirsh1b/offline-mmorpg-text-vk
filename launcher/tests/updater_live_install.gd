extends SceneTree
## Explicit opt-in Linux source QA. Never executes Windows release binaries.
## A fresh XDG_DATA_HOME under a disposable test directory is mandatory.
const Security = preload("res://updater/update_security.gd")
const Storage = preload("res://updater/update_storage.gd")
const Transport = preload("res://updater/update_http.gd")
const Processes = preload("res://updater/update_process.gd")
const BASE_GAME := {"version":"0.2.0-beta.1","size_bytes":177410808,"sha256":"698cd50388bb0a5a6a98f30d27da0fe565027dd51341e65c74be2d78e9a63c84"}
const BASE_LAUNCHER := {"version":"1.0.0-beta.1","size_bytes":106633424,"sha256":"9c14c017b47ba137fbe5d5ee3756db711f5292120fee263ab1dc9f330f0c1b82"}
const BASE_TAG := "beta-v0.2.0-beta.1-launcher-v1.0.0-beta.1"
const RELEASE_PREFIX := "https://github.com/mirsh1b/offline-mmorpg-text-vk/releases/download/"
const FIXTURE_NAME := "live-beta-updater-fixture"
const MARKER := "RUBEZH_ISOLATED_LIVE_QA"

# Only the editor/non-Windows prerequisites are replaced. Process discovery,
# transport, fixed URL, staging, swap, verification and state are inherited.
class SourceUpdater extends "res://updater/launcher_updater.gd":
	var fixture: String
	func _runtime_root()->String:return fixture
	func _release_channel()->String:return "beta"
	func _local_launcher_version()->String:
		return str(ProjectSettings.get_setting("application/config/version.rubezh_launcher_beta",""))

var updater: SourceUpdater
var evidence: Dictionary = {}
var trace: Array = []
var last_progress := 0
var portable := ""
var expected_version := ""
var proof_enabled := false
var last_stage := ""
var timeout_timer: SceneTreeTimer

func _initialize()->void:
	call_deferred("_run")

func _require(condition: bool, message: String)->bool:
	if condition:return true
	printerr("LIVE_INSTALL_FAIL ",message)
	evidence["error"] = message
	_write_proof()
	quit(1)
	return false

func _write_proof()->void:
	if not proof_enabled or portable.is_empty() or not Security.safe_root(portable):return
	var f := FileAccess.open(portable.path_join("proof-"+expected_version+".json"),FileAccess.WRITE)
	if f == null:return
	evidence["trace"] = trace
	f.store_string(JSON.stringify(evidence,"  "))
	f.close()

func _record(state: Dictionary)->void:
	var stage := str(state.get("state",""))
	if stage == last_stage:return
	last_stage = stage
	trace.append({"stage":stage,"network":state.get("network"),"installed":state.get("installed_version"),"latest":state.get("latest_version"),"downloaded":state.get("downloaded"),"total":state.get("total"),"can_install":state.get("can_install_game"),"can_play":state.get("can_play"),"game_running":state.get("game_running"),"status":state.get("status"),"error":state.get("error")})
	print("LIVE_INSTALL_STATE ",JSON.stringify(trace.back()))

func _asset_progress(bytes: int,total: int)->void:
	if bytes == total or bytes-last_progress >= 33554432:
		last_progress=bytes
		print("LIVE_LAUNCHER_ASSET ",bytes,"/",total)

func _never_cancel()->bool:return false

func _same_spec(expected: Dictionary, actual: Dictionary)->bool:
	return Storage._meta_same(expected,actual)

func _fixture_clear()->bool:
	for kind in ["game","launcher"]:
		if Storage.has_transaction(portable,kind) or FileAccess.file_exists(Storage.stage_path(portable,kind)) or FileAccess.file_exists(Storage.backup_path(portable,kind)):return false
	return not FileAccess.file_exists(Storage.helper_path(portable))

func _pck_footer(path: String)->bool:
	var fd := FileAccess.open(path,FileAccess.READ)
	if fd==null or fd.get_length()<4:return false
	fd.seek_end(-4)
	var magic := fd.get_buffer(4).get_string_from_ascii()
	fd.close()
	return magic=="GDPC"

func _fetch_baseline_launcher(spec: Dictionary)->bool:
	# The real public launcher EXE is downloaded, verified, copied into the
	# disposable fixture and adopted; no self-update/relaunch is attempted.
	if not _require(Storage.prepare_stage(portable,"launcher")["ok"],"launcher prepare stage"):return false
	var result: Dictionary = await Transport.transfer(updater,str(spec["url"]),"launcher",portable,int(spec["size_bytes"]),_never_cancel,_asset_progress)
	if not _require(result.get("ok",false),"launcher exact HTTPS transfer: "+str(result.get("error",""))):return false
	if not _require(Storage.verify_stage(portable,"launcher",spec)["ok"],"launcher stage verification"):return false
	if not _require(not FileAccess.file_exists(Storage.live_path(portable,"launcher")),"launcher target already exists"):return false
	if not _require(DirAccess.rename_absolute(Storage.stage_path(portable,"launcher"),Storage.live_path(portable,"launcher"))==OK,"place verified launcher fixture"):return false
	return _require(Storage.adopt_verified(portable,"launcher",spec)["ok"],"adopt exact launcher fixture")

func _seed_immutable()->void:
	# Recovery after a QA scratch loss. No fabricated old manifest, same-version
	# replacement, network override, or executable execution. The original
	# published tag's two exact assets are retrieved through production TLS.
	if not _require(Storage.setup(portable)["ok"],"immutable seed setup"):return
	if not _require(Storage.acquire_lock(portable,OS.get_process_id())["ok"],"immutable seed lock"):return
	var runner:=Node.new();root.add_child(runner)
	var specs:Dictionary={"game":BASE_GAME.duplicate(),"launcher":BASE_LAUNCHER.duplicate()}
	var succeeded:bool=Storage.write_json(portable,"channel.json",{"channel":"beta"})
	if succeeded:
		for kind in ["game","launcher"]:
			var spec:Dictionary=specs[kind]
			spec["url"]=RELEASE_PREFIX+BASE_TAG+"/"+Security.fixed_name(kind)
			var guard:Dictionary=Processes.game_state(-1,-1)
			if not guard.get("known",false) or guard.get("running",true) or not Storage.prepare_stage(portable,kind)["ok"]:
				succeeded=false;break
			last_progress=0
			var fetched:Dictionary=await Transport.transfer(runner,spec["url"],kind,portable,int(spec["size_bytes"]),_never_cancel,_asset_progress)
			guard=Processes.game_state(-1,-1)
			if not fetched.get("ok",false) or not guard.get("known",false) or guard.get("running",true) or not Storage.verify_stage(portable,kind,spec)["ok"]:
				Storage.discard_stage(portable,kind);succeeded=false;break
			var placed:Dictionary=Storage.begin_swap(portable,kind,spec)
			if not placed["ok"] or not Storage.finalize(portable,kind)["ok"]:
				succeeded=false;break
			print("IMMUTABLE_BASELINE_ASSET ",kind," ",JSON.stringify(spec))
	runner.queue_free()
	Storage.release_lock(portable,OS.get_process_id())
	if not _require(succeeded and _fixture_clear() and not DirAccess.dir_exists_absolute(Storage.update_dir(portable).path_join(Storage.LOCK_NAME)),"immutable seed complete/clean"):return
	if not _require(_same_spec(BASE_GAME,Storage.verified_install(portable,"game")) and _same_spec(BASE_LAUNCHER,Storage.verified_install(portable,"launcher")) and _pck_footer(Storage.live_path(portable,"game")) and _pck_footer(Storage.live_path(portable,"launcher")),"immutable seed exact official EXEs"): return
	evidence["scope"]="Restored isolated beta1 fixture from exact immutable official release assets, not a live beta1 pointer or Windows run."
	evidence["baseline_origin"]="immutable-tag-restored"
	evidence["public_game"]=specs["game"];evidence["public_launcher"]=specs["launcher"]
	evidence["after_game"]=Storage.verified_install(portable,"game");evidence["after_launcher"]=Storage.verified_install(portable,"launcher")
	evidence["channel_marker"]="beta";evidence["game_pe_x64_pck"]=true;evidence["launcher_pe_x64_pck"]=true
	evidence["no_stage_transaction_backup_helper_lock"]=true;evidence["pass"]=true
	_write_proof()
	print("IMMUTABLE_BASELINE_PASS ",JSON.stringify(evidence))
	quit()

func _run()->void:
	# Source/editor execution only; impossible to activate from the exported launcher.
	if not _require(OS.has_feature("editor") and OS.get_name()=="Linux","Linux Godot editor/source QA only"):return
	var args := OS.get_cmdline_user_args()
	if not _require(args.size()==1 and args[0] in ["beta1","beta2","seed-beta1"],"explicit beta1/beta2/seed-beta1 mode required"):return
	expected_version = "0.2.0-beta.2" if args[0]=="beta2" else "0.2.0-beta.1"
	var profile := OS.get_environment("XDG_DATA_HOME")
	if not _require(Security.safe_root(profile) and FileAccess.file_exists(profile.path_join(MARKER)),"dedicated marked XDG_DATA_HOME is required"):return
	var user_dir := OS.get_user_data_dir()
	if not _require(user_dir.begins_with(profile+"/") and Security.safe_root(user_dir),"Godot user data outside isolated QA profile"):return
	portable = user_dir.path_join(FIXTURE_NAME)
	var baseline := args[0]!="beta2"
	var seed := args[0]=="seed-beta1"
	var previous_proof:Dictionary={}
	if baseline:
		if not _require(not DirAccess.dir_exists_absolute(portable) and DirAccess.make_dir_absolute(portable)==OK,"beta1 fixture must be new"):return
	else:
		if not _require(Security.safe_root(portable) and FileAccess.file_exists(portable.path_join("proof-0.2.0-beta.1.json")),"beta2 requires retained beta1 fixture"):return
		if not _require(_same_spec(BASE_GAME,Storage.verified_install(portable,"game")) and _same_spec(BASE_LAUNCHER,Storage.verified_install(portable,"launcher")) and _fixture_clear(),"beta1 fixture not exact/clean"):return
		var proof_data:Variant=JSON.parse_string(FileAccess.get_file_as_string(portable.path_join("proof-0.2.0-beta.1.json")))
		if not _require(proof_data is Dictionary and proof_data.get("pass",false) and _same_spec(BASE_GAME,proof_data.get("after_game",{})) and _same_spec(BASE_LAUNCHER,proof_data.get("after_launcher",{})),"beta1 fixture proof missing or not exact"):return
		previous_proof=proof_data
	proof_enabled = true
	evidence = {"scope":"Linux Godot source updater; actual official HTTPS + Storage swap; no native Windows UI/launch/self-update","expected_game":expected_version,"manifest_url":Security.BETA_MANIFEST_URL,"native_windows_tested":false,"actual_source_guard":"inherited Linux process guard; not native Windows global tasklist","before_game":Storage.verified_install(portable,"game"),"before_launcher":Storage.verified_install(portable,"launcher")}
	timeout_timer = create_timer(360.0)
	timeout_timer.timeout.connect(func():_require(false,"bounded QA timeout"))
	if seed:
		evidence["manifest_url"]=null
		await _seed_immutable()
		return
	evidence["baseline_origin"]="public-pointer-install" if baseline else previous_proof.get("baseline_origin","public-pointer-install")
	if not baseline:evidence["before_proof_sha256"]=FileAccess.get_sha256(portable.path_join("proof-0.2.0-beta.1.json"))
	updater = SourceUpdater.new()
	updater.fixture = portable
	root.add_child(updater)
	updater.state_changed.connect(_record)
	updater.initialize()
	var check_result: Array = await updater.operation_finished
	if not _require(check_result[0],"public manifest check: "+str(check_result[1])):return
	var ready: Dictionary = updater.get_state()
	if not _require(ready["latest_version"]==expected_version and ready["launcher_version"]==BASE_LAUNCHER["version"] and ready["latest_launcher_version"]==BASE_LAUNCHER["version"],"unexpected public beta manifest versions"):return
	var game: Dictionary = updater._manifest["game"].duplicate()
	var launcher: Dictionary = updater._manifest["launcher"].duplicate()
	evidence["public_game"] = game
	evidence["public_launcher"] = launcher
	if not _require(_same_spec(BASE_LAUNCHER,launcher),"manifest launcher content changed"):return
	if not _require(launcher["url"]==RELEASE_PREFIX+BASE_TAG+"/RubezhLauncher.exe","manifest launcher points to a different tag"):return
	if baseline:
		if not _require(_same_spec(BASE_GAME,game) and game["url"]==RELEASE_PREFIX+BASE_TAG+"/Rubezh.exe" and not ready["can_play"] and ready["installed_version"]=="","beta1 content/capability mismatch"):return
	else:
		var expected_sha:String=OS.get_environment("RUBEZH_QA_EXPECTED_BETA2_SHA")
		if not _require(Security.valid_hex(expected_sha,64) and game["sha256"]==expected_sha,"beta2 SHA must match the separately verified published manifest"):return
		if not _require(game["sha256"]!=BASE_GAME["sha256"] and game["url"]!=RELEASE_PREFIX+BASE_TAG+"/Rubezh.exe" and ready["can_play"] and ready["installed_version"]==BASE_GAME["version"],"not a genuine game-only upgrade from beta1"):return
	if not _require(ready["can_install_game"] and updater._game_query_known and not ready["game_running"] and not ready["can_update_launcher"],"install/actual inherited process capabilities"):return
	updater.install_game()
	var install_result: Array = await updater.operation_finished
	if not _require(install_result[0],"official game install: "+str(install_result[1])):return
	var installed: Dictionary = updater.get_state()
	if not _require(installed["installed_version"]==game["version"] and installed["can_play"] and not installed["can_install_game"] and not installed["game_running"] and updater._game_query_known and int(installed["downloaded_bytes"])==int(game["size_bytes"]),"unexpected final updater state"):return
	if baseline:
		if not await _fetch_baseline_launcher(launcher):return
	var live_game := Storage.live_path(portable,"game")
	var live_launcher := Storage.live_path(portable,"launcher")
	if not _require(_same_spec(game,Storage.verified_install(portable,"game")) and _same_spec(BASE_LAUNCHER,Storage.verified_install(portable,"launcher")) and Security.is_windows_executable(live_game) and Security.is_windows_executable(live_launcher),"verified live EXE mismatch"):return
	if not _require(_pck_footer(live_game) and _pck_footer(live_launcher),"embedded PCK footer missing"):return
	if not _require(Storage.read_json(portable,"channel.json").get("channel")=="beta" and _fixture_clear(),"transaction/channel cleanup mismatch"):return
	evidence["after_game"] = Storage.verified_install(portable,"game")
	evidence["after_launcher"] = Storage.verified_install(portable,"launcher")
	evidence["downloaded_game_bytes"] = int(installed["downloaded_bytes"])
	evidence["game_pe_x64_pck"] = true
	evidence["launcher_pe_x64_pck"] = true
	updater.queue_free()
	await process_frame
	await process_frame
	if not _require(not DirAccess.dir_exists_absolute(Storage.update_dir(portable).path_join(Storage.LOCK_NAME)),"portable lock remained after close"):return
	evidence["pass"] = true
	evidence["channel_marker"] = "beta"
	evidence["no_stage_transaction_backup_helper_lock"] = true
	_write_proof()
	print("LIVE_INSTALL_PASS ",JSON.stringify(evidence))
	quit()
