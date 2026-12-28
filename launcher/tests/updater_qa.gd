extends SceneTree
const Security=preload("res://updater/update_security.gd")
const Storage=preload("res://updater/update_storage.gd")
const Processes=preload("res://updater/update_process.gd")
const Transport=preload("res://updater/update_http.gd")
const FakeUpdater=preload("res://tests/fake_updater.gd")
var failures:int=0
var checks:int=0
var base:String=""

func check(condition:bool,label:String)->void:
	checks+=1
	if not condition:failures+=1;printerr("FAIL: ",label)

func _bytes(marker:int,size:int=512)->PackedByteArray:
	# Minimal PE-shaped fixture, never executed. Distinct content/hash simulates
	# signed release payloads and corrupt/truncated/ZIP-shaped downloads.
	var data:=PackedByteArray();data.resize(size)
	data.encode_u16(0,0x5a4d);data.encode_u32(0x3c,0x80)
	data.encode_u32(0x80,0x00004550);data.encode_u16(0x84,0x8664);data.encode_u16(0x86,1)
	data.encode_u16(0x94,32);data.encode_u16(0x96,2);data.encode_u16(0x98,0x20b)
	data[size-1]=marker
	return data

func _hash(data:PackedByteArray)->String:
	var ctx:=HashingContext.new();ctx.start(HashingContext.HASH_SHA256);ctx.update(data);return ctx.finish().hex_encode()

func _asset(kind:String,version:String,data:PackedByteArray)->Dictionary:
	return {"version":version,"sha256":_hash(data),"size_bytes":data.size(),"url":"https://github.com/mirsh1b/offline-mmorpg-text-vk/releases/download/v%s/%s"%[version,Security.fixed_name(kind)]}

func _manifest(game_version:String,launcher_version:String,game_bytes:PackedByteArray)->Dictionary:
	return {"schema":1,"game":_asset("game",game_version,game_bytes),"launcher":_asset("launcher",launcher_version,_bytes(88)),"changelog":[{"title":"Рубеж","body":"Исправления","date":"2026-12-26"}]}

func _serialized(data:Dictionary)->PackedByteArray:return JSON.stringify(data).to_utf8_buffer()

func _write(path:String,data:PackedByteArray)->bool:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if f==null:return false
	f.store_buffer(data);f.flush();f.close();return true

func _folder(name:String)->String:
	var path:String=base.path_join(name)
	DirAccess.make_dir_recursive_absolute(path)
	return path

func _fixture_stage(root_dir:String,kind:String,data:PackedByteArray)->void:
	check(Storage.prepare_stage(root_dir,kind)["ok"],"safe prepare "+kind)
	check(_write(Storage.stage_path(root_dir,kind),data),"write fixture stage "+kind)

func _install(root_dir:String,kind:String,spec:Dictionary,data:PackedByteArray)->void:
	_fixture_stage(root_dir,kind,data)
	check(Storage.begin_swap(root_dir,kind,spec)["ok"],"transaction starts "+kind)
	check(Storage.finalize(root_dir,kind)["ok"],"transaction finalizes "+kind)

func _check_security()->void:
	var data:Dictionary=_manifest("2.0.0","1.0.0",_bytes(12))
	check(Security.manifest_from_bytes(_serialized(data))["ok"],"valid stable manifest")
	var beta:Dictionary=_manifest("0.2.0-beta.1","1.0.0-beta.1",_bytes(12))
	check(Security.manifest_from_bytes(_serialized(beta),"beta")["ok"] and not Security.manifest_from_bytes(_serialized(beta),"stable")["ok"],"separate prerelease manifest policy")
	check(not Security.manifest_from_bytes(_serialized(data),"beta")["ok"],"beta cannot silently serve stable binary")
	check(Security.compare_versions("1.0.0","1.0.0-beta.50")>0 and Security.compare_versions("0.2.0-beta.10","0.2.0-beta.2")>0 and Security.compare_versions("1.0.0+buildA","1.0.0+buildB")==0,"SemVer precedence")
	for invalid in ["1", "1.02.0", "1.0.0/evil", "1.0.0-beta..1", "1.0.0-beta.01", "1.0.0+", "v1.0.0", "1.0.0-", "1.0.0\\script"]:
		check(not Security.valid_version(invalid),"reject invalid version "+invalid)
	check(Security.initial_url_allowed(Security.MANIFEST_URL,"manifest") and Security.initial_url_allowed(Security.BETA_MANIFEST_URL,"manifest"),"two hardcoded manifests")
	check(not Security.initial_url_allowed("https://github.com/mirsh1b/offline-mmorpg-text-vk/releases/latest/download/Rubezh.exe","game"),"binary URLs pinned to versioned release tags")
	var csv:Dictionary=Processes._csv_row('"Rubezh.exe","1234","Console","1","33,200 K"')
	check(csv.get("name")=="rubezh.exe" and csv.get("pid")==1234,"fixed Windows tasklist CSV PID parsing")
	check(Transport._proxy_endpoint("http://127.0.0.1:8080").get("port")==8080 and Transport._proxy_endpoint("http://user:pass@proxy.example:8080").is_empty(),"standard CONNECT proxy does not accept credentials")
	check(not Security.initial_url_allowed("https://raw.githubusercontent.com/other/repo/refs/heads/beta-channel/update.json","manifest"),"no alternate raw pointer")
	for url in ["http://github.com/mirsh1b/offline-mmorpg-text-vk/releases/download/v2/Rubezh.exe","https://github.com.evil.example/mirsh1b/offline-mmorpg-text-vk/releases/download/v2/Rubezh.exe","https://github.com@evil.example/mirsh1b/offline-mmorpg-text-vk/releases/download/v2/Rubezh.exe","https://github.com:443/mirsh1b/offline-mmorpg-text-vk/releases/download/v2/Rubezh.exe","https://github.com/mirsh1b/another-repo/releases/download/v2/Rubezh.exe","https://github.com/mirsh1b/offline-mmorpg-text-vk/releases/download/v2/../Rubezh.exe","https://github.com/mirsh1b/offline-mmorpg-text-vk/releases/download/v2/%52ubezh.exe","https://github.com/mirsh1b/offline-mmorpg-text-vk/releases/download/v2/Rubezh.zip","https://github.com/mirsh1b/offline-mmorpg-text-vk/releases/download/v2/Rubezh.exe?token=hidden","https://github.com/mirsh1b/offline-mmorpg-text-vk/releases/download/v2/RubezhLauncher.exe","https://release-assets.githubusercontent.com/github-production-release-asset/123/abc?sig=foo"]:
		var altered:Dictionary=data.duplicate(true);altered["game"]["url"]=url
		check(not Security.manifest_from_bytes(_serialized(altered))["ok"],"malformed asset rejected "+url.get_file())
	for size in [0,-5,2.4,1e15,"512",Security.MAX_ASSET+1]:
		var altered:Dictionary=data.duplicate(true);altered["game"]["size_bytes"]=size
		check(not Security.manifest_from_bytes(_serialized(altered))["ok"],"reject bad byte size")
	for field in ["path","command","archive","script"]:
		var altered:Dictionary=data.duplicate(true);altered["game"][field]="../escape"
		check(not Security.manifest_from_bytes(_serialized(altered))["ok"],"manifest cannot select "+field)
	var traversal:Dictionary=data.duplicate(true);traversal["game"]["filename"]="../../Windows/system32/run.exe"
	check(not Security.manifest_from_bytes(_serialized(traversal))["ok"],"manifest cannot supply destination")
	var bad_hash:Dictionary=data.duplicate(true);bad_hash["launcher"]["sha256"]="1234"
	check(not Security.manifest_from_bytes(_serialized(bad_hash))["ok"],"malformed digest")
	var prior:String=data["game"]["url"]
	var cdn:String="https://release-assets.githubusercontent.com/github-production-release-asset/123/abcdef-1234?sig=foo"
	check(Security.redirect_url(prior,cdn,"game")==cdn,"legitimate signed release asset redirect")
	check(Security.redirect_url(cdn,"https://release-assets.githubusercontent.com/github-production-release-asset/123/abcdef-1234?sig=bar","game").is_empty(),"no CDN-introduced redirect")
	check(Security.redirect_url(prior,"https://objects.githubusercontent.com/other/123/file?sig=foo","game").is_empty(),"no unrelated GitHub object")
	check(Security.redirect_url(prior,"https://evil.example/Rubezh.exe","game").is_empty(),"external host denied")
	check(Security.redirect_url(Security.MANIFEST_URL,"/mirsh1b/offline-mmorpg-text-vk/releases/download/v2/update.json","manifest").begins_with("https://github.com/"),"legitimate repository redirect")
	check(Security.redirect_url(Security.BETA_MANIFEST_URL,"https://github.com/mirsh1b/offline-mmorpg-text-vk/releases/download/v2/update.json","manifest").is_empty(),"raw beta pointer cannot introduce redirects")
	check(not Security.manifest_from_bytes("{broken".to_utf8_buffer())["ok"],"malformed JSON")
	var huge:=PackedByteArray();huge.resize(Security.MAX_MANIFEST+1)
	check(not Security.manifest_from_bytes(huge)["ok"],"manifest limit")

func _check_storage()->void:
	var root_dir:String=_folder("Portable Рубеж с пробелами")
	check(Storage.setup(root_dir)["ok"],"portable directory can include spaces and Cyrillic")
	var old:PackedByteArray=_bytes(1);var new:PackedByteArray=_bytes(2);var newer:PackedByteArray=_bytes(3)
	var a:Dictionary=_asset("game","1.0.0",old);var b:Dictionary=_asset("game","1.1.0",new);var c:Dictionary=_asset("game","1.2.0",newer)
	_install(root_dir,"game",a,old)
	check(Storage.verified_install(root_dir,"game").get("version")=="1.0.0","verified offline first install")
	_fixture_stage(root_dir,"game",new)
	check(not Storage.verify_stage(root_dir,"game",c)["ok"] and Security.same_bytes(Storage.live_path(root_dir,"game"),a),"tampered payload rejected before old install changes")
	var zip:=PackedByteArray();zip.resize(512);zip[0]=80;zip[1]=75;zip[2]=3;zip[3]=4
	_fixture_stage(root_dir,"game",zip)
	check(not Storage.verify_stage(root_dir,"game",_asset("game","1.1.0",zip))["ok"],"ZIP with matching claimed SHA still rejected")
	_fixture_stage(root_dir,"game",new)
	check(Storage.begin_swap(root_dir,"game",b)["ok"] and FileAccess.file_exists(Storage.backup_path(root_dir,"game")),"replacement leaves verified backup before finalization")
	check(Storage.rollback(root_dir,"game")["ok"] and Security.same_bytes(Storage.live_path(root_dir,"game"),a) and Storage.verified_install(root_dir,"game").get("version")=="1.0.0","rollback restores binary and version")
	# Simulate a process crash immediately after the old executable was moved.
	_fixture_stage(root_dir,"game",new)
	var txn:Dictionary={"schema":1,"kind":"game","old_exists":true,"old":Security.file_fingerprint(Storage.live_path(root_dir,"game")),"old_meta":Storage.read_installed(root_dir,"game"),"new":Storage._spec(b)}
	check(Storage.write_json(root_dir,"game-transaction.json",txn),"persist journal before rename")
	check(DirAccess.rename_absolute(Storage.live_path(root_dir,"game"),Storage.backup_path(root_dir,"game"))==OK,"simulate process interrupted after old rename")
	check(Storage.recover(root_dir,"game")["ok"] and Security.same_bytes(Storage.live_path(root_dir,"game"),a),"recovery restores previous install after interruption")
	# Simulate second interruption after stage -> live, before metadata commit.
	_fixture_stage(root_dir,"game",new)
	check(Storage.write_json(root_dir,"game-transaction.json",txn),"second journal written")
	check(DirAccess.rename_absolute(Storage.live_path(root_dir,"game"),Storage.backup_path(root_dir,"game"))==OK and DirAccess.rename_absolute(Storage.stage_path(root_dir,"game"),Storage.live_path(root_dir,"game"))==OK,"simulate crash after new rename")
	check(Storage.recover(root_dir,"game")["ok"] and Storage.verified_install(root_dir,"game").get("version")=="1.1.0" and not FileAccess.file_exists(Storage.backup_path(root_dir,"game")),"fully verified new executable can finalize after interrupted metadata write")
	_install(root_dir,"game",c,newer)
	check(Storage.verified_install(root_dir,"game").get("version")=="1.2.0","second normal update succeeds")
	# Self-update transaction uses the same fixed executable/rollback logic.
	var la:Dictionary=_asset("launcher","1.0.0",old);var lb:Dictionary=_asset("launcher","1.1.0",new)
	_install(root_dir,"launcher",la,old)
	check(Storage.copy_helper(root_dir)["ok"] and Security.same_bytes(Storage.helper_path(root_dir),la),"helper is byte-identical verified local executable")
	_fixture_stage(root_dir,"launcher",new)
	check(Storage.begin_swap(root_dir,"launcher",lb)["ok"],"new launcher installed with retained previous bytes")
	check(Storage.rollback(root_dir,"launcher")["ok"] and Security.same_bytes(Storage.live_path(root_dir,"launcher"),la),"simulated failed self-relaunch rolls back")
	_fixture_stage(root_dir,"launcher",new)
	check(Storage.begin_swap(root_dir,"launcher",lb)["ok"] and Storage.finalize(root_dir,"launcher")["ok"] and Storage.verified_install(root_dir,"launcher").get("version")=="1.1.0","confirmed launcher transaction finalizes")
	# Read-only metadata cannot make tampered bytes playable.
	check(_write(Storage.live_path(root_dir,"game"),old),"tamper installed fixture")
	check(Storage.verified_install(root_dir,"game").is_empty(),"tampered local executable not verified")
	if OS.get_name()=="Linux":
		var sentinel:String=base.path_join("outside-sentinel.txt")
		check(_write(sentinel,"unchanged".to_utf8_buffer()),"outside sentinel")
		var dir:=DirAccess.open(Storage.update_dir(root_dir))
		Storage.discard_stage(root_dir,"game")
		check(dir.create_link(sentinel,Storage.stage_path(root_dir,"game"))==OK,"create QA symlink in staging")
		check(not Storage.prepare_stage(root_dir,"game")["ok"] and FileAccess.get_file_as_string(sentinel)=="unchanged","refuse symlink staging without touching sentinel")
		check(DirAccess.remove_absolute(Storage.stage_path(root_dir,"game"))==OK,"clean QA-created link only")
		var link_root:String=base.path_join("root-link")
		var parent:=DirAccess.open(base)
		check(parent.create_link(root_dir,link_root)==OK and not Storage.setup(link_root)["ok"],"reject symlink root")
	check(Storage.acquire_lock(root_dir,OS.get_process_id())["ok"],"exclusive portable lock")
	check(not Storage.acquire_lock(root_dir,2147483640)["ok"],"another process cannot take active lock")
	Storage.release_lock(root_dir,OS.get_process_id())
	if OS.get_name()=="Linux":
		var lock_dir:String=Storage.update_dir(root_dir).path_join(Storage.LOCK_NAME)
		check(DirAccess.make_dir_absolute(lock_dir)==OK and Storage._atomic_json(lock_dir,Storage.LOCK_OWNER,{"pid":2147483640}),"create known stale lock marker")
		check(Storage.acquire_lock(root_dir,OS.get_process_id())["ok"],"stale exited process lock can be recovered")
		Storage.release_lock(root_dir,OS.get_process_id())

func _check_api()->void:
	var root_dir:String=_folder("API offline Рубеж")
	var updater=FakeUpdater.new();updater.test_root=root_dir
	var first:PackedByteArray=_bytes(10);var next:PackedByteArray=_bytes(11)
	updater.mock_payload=first;updater.mock_manifest=_serialized(_manifest("2.0.0","1.0.0",first))
	root.add_child(updater);updater.initialize()
	await updater.operation_finished
	var snap:Dictionary=updater.get_state()
	check(snap["network"]=="online" and snap["can_install"] and not snap["can_play"],"first-run state accurately offers installation")
	updater.install_game();await updater.operation_finished
	snap=updater.get_state();check(snap["game_installed"] and snap["can_play"] and snap["installed_version"]=="2.0.0" and not snap["can_install"],"verified installed state")
	updater.mock_mode="offline";updater.check_updates();await updater.operation_finished
	snap=updater.get_state();check(snap["network"]=="offline" and snap["can_play"] and snap["can_retry"],"offline existing verified game remains playable")
	check(updater.launch_game() and updater.spawned_path==Storage.live_path(root_dir,"game") and updater.spawned_args.is_empty(),"Play uses fixed exact adjacent path, no remote arguments (process double)")
	check(updater.get_state()["game_running"] and not updater.get_state()["can_play"],"running state prevents duplicate launch")
	updater.mock_running=false;updater._scan_game(true)
	updater.mock_mode="ok";updater.mock_payload=next;updater.mock_manifest=_serialized(_manifest("2.1.0","1.0.0",next));updater.check_updates();await updater.operation_finished
	check(updater.get_state()["can_install"],"newer game release offered")
	updater.mock_mode="slow";updater.install_game();await process_frame;await process_frame;updater.cancel();await updater.operation_finished
	check(updater.get_state()["state"]=="canceled" and updater.get_state()["can_play"] and Storage.verified_install(root_dir,"game").get("version")=="2.0.0" and not FileAccess.file_exists(Storage.stage_path(root_dir,"game")),"cancel after partial bytes retains old version")
	updater.mock_mode="interrupt";updater.retry();await updater.operation_finished
	check(updater.get_state()["network"]=="offline" and updater.get_state()["can_play"] and Storage.verified_install(root_dir,"game").get("version")=="2.0.0","interrupted transfer retains old version")
	updater.mock_mode="ok";updater.mock_payload=_bytes(99);updater.retry();await updater.operation_finished
	check(updater.get_state()["state"]=="error" and updater.get_state()["can_play"] and Storage.verified_install(root_dir,"game").get("version")=="2.0.0","hash mismatch cannot replace old executable")
	updater.mock_payload=next;updater.mock_running=true;updater._scan_game(true)
	check(not updater.get_state()["can_install"] and not updater.get_state()["can_update_launcher"],"updates disabled while game is running")
	updater.mock_running=false;updater._scan_game(true);updater.retry();await updater.operation_finished
	check(updater.get_state()["installed_version"]=="2.1.0" and updater.get_state()["can_play"],"retry succeeds after network and hash conditions corrected")
	updater.queue_free();await process_frame
	var beta=FakeUpdater.new();beta.test_root=root_dir;beta.test_channel="beta"
	root.add_child(beta);beta.initialize()
	check(beta.get_state()["channel"]=="beta" and beta.get_state()["state"]=="error" and not beta.get_state()["can_install"],"stable installation cannot be opened by beta launcher in same folder")
	beta.queue_free();await process_frame
	var beta_root:String=_folder("Beta portable")
	var fresh=FakeUpdater.new();fresh.test_root=beta_root;fresh.test_channel="beta";fresh.mock_mode="offline"
	root.add_child(fresh);fresh.initialize();await fresh.operation_finished
	check(fresh.get_state()["network"]=="offline" and not fresh.get_state()["can_play"] and fresh.get_state()["manifest_url"]==Security.BETA_MANIFEST_URL,"offline fresh beta cannot fake installed game")
	fresh.queue_free();await process_frame

func _check_update_and_play()->void:
	var root_dir:String=_folder("Primary verified update and play")
	var updater=FakeUpdater.new();updater.test_root=root_dir
	var first:PackedByteArray=_bytes(41);var next:PackedByteArray=_bytes(42)
	updater.mock_payload=first;updater.mock_manifest=_serialized(_manifest("2.0.0","1.0.0",first))
	root.add_child(updater);updater.initialize()
	await updater.operation_finished
	updater.update_and_play()
	check(updater.get_state()["play_pending"] and not updater.get_state()["can_play"] and not updater.get_state()["can_install"],"chain owns pending operation, no competing launch")
	for i in 120:
		if not updater.get_state()["play_pending"]:break
		await process_frame
	check(updater.get_state()["game_running"] and Security.same_bytes(Storage.live_path(root_dir,"game"),_asset("game","2.0.0",first)) and updater.spawned_path==Storage.live_path(root_dir,"game") and updater.spawned_args.is_empty(),"fresh manifest verified, actual adjacent install finalized, only then process double launched")
	updater.mock_running=false;updater._scan_game(true);updater.spawned_path=""
	updater.mock_payload=next;updater.mock_manifest=_serialized(_manifest("2.1.0","1.0.0",next))
	updater.update_and_play()
	for i in 120:
		if not updater.get_state()["play_pending"]:break
		await process_frame
	check(updater.get_state()["game_running"] and Security.same_bytes(Storage.live_path(root_dir,"game"),_asset("game","2.1.0",next)),"verified newer release installed before launch")
	updater.mock_running=false;updater._scan_game(true);updater.spawned_path=""
	updater.mock_mode="offline";updater.update_and_play();await updater.operation_finished
	check(not updater.get_state()["play_pending"] and updater.get_state()["can_play"] and updater.spawned_path.is_empty(),"failed fresh check never silently launches old game; explicit offline remains available")
	updater.mock_mode="ok";updater.mock_manifest=_serialized(_manifest("2.2.0","1.0.0",_bytes(43)));updater.mock_payload=_bytes(99)
	check(updater.get_state()["retry_update_and_play"],"failed primary operation retains explicit retry intent")
	updater.retry()
	for i in 120:
		if not updater.get_state()["play_pending"]:break
		await process_frame
	check(updater.get_state()["state"]=="error" and updater.get_state()["can_play"] and updater.spawned_path.is_empty() and Security.same_bytes(Storage.live_path(root_dir,"game"),_asset("game","2.1.0",next)),"invalid update preserves verified local bytes and never launches them silently")
	var third:PackedByteArray=_bytes(43)
	updater.mock_mode="slow";updater.mock_payload=third;updater.mock_manifest=_serialized(_manifest("2.2.0","1.0.0",third))
	updater.update_and_play()
	for i in 120:
		if updater.get_state()["state"]=="downloading":break
		await process_frame
	check(updater.get_state()["state"]=="downloading","chain reached actual game download before cancellation")
	updater.cancel()
	for i in 120:
		if not updater.get_state()["play_pending"]:break
		await process_frame
	check(updater.get_state()["state"]=="canceled" and updater.spawned_path.is_empty() and Storage.verified_install(root_dir,"game").get("version")=="2.1.0","chain cancellation leaves existing verified game and never launches")
	# Explicit Retry must read a NEW manifest, not just resume the canceled
	# game-only download. The changed release proves the fresh check.
	var fourth:PackedByteArray=_bytes(44)
	updater.mock_mode="ok";updater.mock_payload=fourth;updater.mock_manifest=_serialized(_manifest("2.3.0","1.0.0",fourth))
	check(updater.get_state()["retry_update_and_play"],"canceled primary retains retry intent, not an active chain")
	updater.retry()
	for i in 120:
		if not updater.get_state()["play_pending"]:break
		await process_frame
	check(updater.get_state()["game_running"] and updater.spawned_path==Storage.live_path(root_dir,"game") and Security.same_bytes(Storage.live_path(root_dir,"game"),_asset("game","2.3.0",fourth)),"explicit retry checks new manifest, installs fresh verified game and launches once")
	updater.mock_running=false;updater._scan_game(true);updater.spawned_path=""
	# Both components known: the distinct game fixture is valid, while the
	# launcher fixture intentionally fails the expected launcher hash. The
	# chain must install the game first and then fail without launching it.
	var fifth:PackedByteArray=_bytes(45)
	updater.mock_payload=fifth;updater.mock_manifest=_serialized(_manifest("2.4.0","1.1.0",fifth))
	updater.update_and_play()
	for i in 120:
		if not updater.get_state()["play_pending"]:break
		await process_frame
	check(updater.get_state()["state"]=="error" and updater._last_action=="launcher" and updater.spawned_path.is_empty() and Storage.verified_install(root_dir,"game").get("version")=="2.4.0","known both-component update installs game, then rejects invalid launcher, without starting either executable")
	# Launcher continuation flag is optional for old helper compatibility and
	# strictly typed. This checks actual persisted intent semantics, not Windows
	# helper subprocess/relaunch execution.
	var intent={"nonce":"0123456789abcdef0123456789abcdef","new":Storage._spec(_asset("launcher","1.1.0",_bytes(88))),"original":Security.file_fingerprint(Storage.live_path(root_dir,"game")),"parent_pid":OS.get_process_id(),"channel":"stable"}
	check(Storage.write_json(root_dir,"self-intent.json",intent) and updater._intent(root_dir).get("play_after")==false,"legacy manual updater intent never requests a resumed play")
	intent["play_after"]=true
	check(Storage.write_json(root_dir,"self-intent.json",intent) and updater._intent(root_dir).get("play_after")==true,"actual typed self-update intent retains requested continuation")
	intent["play_after"]="true"
	check(Storage.write_json(root_dir,"self-intent.json",intent) and updater._intent(root_dir).is_empty(),"malformed continuation flag fails closed")
	# Actual persisted replacement through the unchanged storage transaction,
	# then invoke the production startup verifier with simulated CLI arguments.
	# No actual Windows helper or EXE spawning is claimed.
	var old_launcher:PackedByteArray=_bytes(87)
	var new_launcher:PackedByteArray=_bytes(88)
	_install(root_dir,"launcher",_asset("launcher","1.0.0",old_launcher),old_launcher)
	intent["original"]=Security.file_fingerprint(Storage.live_path(root_dir,"launcher"))
	intent["play_after"]=true
	_fixture_stage(root_dir,"launcher",new_launcher)
	check(Storage.begin_swap(root_dir,"launcher",intent["new"])["ok"],"verified launcher stage creates exact replacement transaction")
	check(Storage.write_json(root_dir,"self-intent.json",intent),"write nonce-bound local play continuation")
	updater._launcher_version="1.1.0"
	updater.test_completion_args=PackedStringArray([updater.COMPLETE_ARG,"fedcba9876543210fedcba9876543210"])
	check(not updater._complete_self_startup()["ok"] and not updater._play_pending and Storage.has_transaction(root_dir,"launcher"),"wrong completion nonce cannot resume or consume transaction")
	updater.test_completion_args=PackedStringArray([updater.COMPLETE_ARG,intent["nonce"]])
	check(updater._complete_self_startup()["ok"] and updater._play_pending and not Storage.has_transaction(root_dir,"launcher") and Security.same_bytes(Storage.live_path(root_dir,"launcher"),intent["new"]),"verified exact nonce and actual replacement recovery allow requested play continuation")
	updater._play_pending=false
	check(updater._complete_self_startup()["ok"] and not updater._play_pending,"replayed completion without exact transaction cannot auto-launch")
	updater.test_completion_args=PackedStringArray()
	updater.queue_free();await process_frame

func _initialize()->void:
	base=OS.get_user_data_dir().path_join("launcher-qa-%d-%d"%[OS.get_process_id(),Time.get_ticks_msec()])
	DirAccess.make_dir_recursive_absolute(base)
	_check_security();_check_storage()
	call_deferred("_run_async")

func _run_async()->void:
	await _check_api()
	await _check_update_and_play()
	print("LAUNCHER UPDATER QA ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures," (Windows subprocess behavior is not executed by Linux doubles)")
	quit(0 if failures==0 else 1)
