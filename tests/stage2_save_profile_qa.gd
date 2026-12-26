extends SceneTree
## QA-only exact8bb save profiling, predeclared NEW actual 06 synthetic final
## copy with receipt activity_job:12 (+1 NPC-only) and ordinary #13. No
## production source change, no battle reroll, no original file mutation.
const SOURCE_SHA="4bc538034b818e39d67f3a383002f629a8e125682e2bb970b787ef840195c899"
const SOURCE_BYTES=4998180
const Experience=preload("res://scripts/tactics_experience.gd")
const TRIALS=3
var game:Node
var checks:int=0
var failures:int=0
var signals:Array=[0,0]
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->bool:
	checks+=1
	if not ok:failures+=1;printerr("FAIL "+msg)
	return ok
func finish()->void:
	if is_instance_valid(game):game.save_enabled=false
	print("STAGE2 SAVE PROFILE QA checks=",checks," failures=",failures," actual_trials_required=",TRIALS)
	quit(failures)
func ms(start:int)->float:return float(Time.get_ticks_usec()-start)/1000.0
func disk_bytes(path:String)->int:
	var f:=FileAccess.open(path,FileAccess.READ)
	return f.get_length() if f!=null else -1
func isolated()->bool:
	var declared:String=OS.get_environment("C03_STAGE2_SAVE_PROFILE_XDG").simplify_path()
	var actual:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var user_root:String=ProjectSettings.globalize_path("user://").simplify_path()
	return OS.get_environment("C03_STAGE2_SAVE_PROFILE_CLEARANCE")=="confirmed" and declared.is_absolute_path() and not declared.is_empty() and declared==actual and user_root.begins_with(declared.trim_suffix("/")+"/")
func immutable_input(path:String)->bool:
	return path.is_absolute_path() and FileAccess.file_exists(path) and disk_bytes(path)==SOURCE_BYTES and FileAccess.get_sha256(path)==SOURCE_SHA
func canonical_state()->Dictionary:return game._capture_save_state(0.0)
func disk_matches(path:String,capture:Dictionary)->bool:
	var read:Variant=game._read_save_data(path)
	return read is Dictionary and read==capture
func fresh_temp(path:String)->bool:return not FileAccess.file_exists(path) and not DirAccess.dir_exists_absolute(path)
func header_usable(path:String)->bool:
	var verify:=FileAccess.open_compressed(path,FileAccess.READ,FileAccess.COMPRESSION_ZSTD)
	var ok:bool=verify!=null and verify.get_length()>0
	verify=null
	return ok
func unpacked(path:String)->PackedByteArray:
	var f:=FileAccess.open_compressed(path,FileAccess.READ,FileAccess.COMPRESSION_ZSTD)
	if f==null or f.get_length()<=0 or f.get_length()>128*1024*1024:return PackedByteArray()
	return f.get_buffer(f.get_length())
func staged_positive()->bool:
	var id:String="activity_job:12";var issuer:String="npc_776"
	var ring:Array=game.activity_data.get("receipts",[]).filter(func(r):return r.get("id")==id)
	var ordinary:Array=game.activity_data.get("receipts",[]).filter(func(r):return r.get("id")=="activity_job:13")
	var a:Dictionary=game.get_actor(issuer);var awards:Array=a.get("tactics_experience",{}).get("receipts",[]).filter(func(r):return r.get("id")==id)
	return ring.size()==1 and ring[0].size()==6 and ring[0].get("kind")=="guild_raid" and ring[0].get("end_ms")==12027922 and ring[0].get("tactics",{}).get("issuer_id")==issuer and ring[0].get("tactics",{}).get("source")=="npc" and ring[0].get("tactics",{}).get("reason")=="earned" and ring[0].get("tactics",{}).get("xp")==1 and awards.size()==1 and awards[0].get("result_digest")==ring[0].get("digest") and awards[0].get("xp")==1 and ordinary.size()==1 and ordinary[0].size()==5 and not game.activity_data["jobs"].has(id) and not game.activity_data["jobs"].has("activity_job:13") and Experience.valid_receipt_links([game.player]+game.npcs,game.activity_data)
func phase_trial(index:int,path:String,stamp:float,baseline:Dictionary)->bool:
	var row:Dictionary={"trial":index}
	# Actual unmodified production save first. Full time includes its existing
	# preflight/SaveWorker/atomic commit, but no combat settlement or QA readback.
	var gen:int=game._save_generation;var t:int=Time.get_ticks_usec()
	var ok:bool=game.save_game(stamp);row["production_sync_ms"]=ms(t)
	if not check(ok and game._save_generation==gen+1 and game._save_committed_generation==gen+1 and game._activity_unsaved.is_empty(),"actual production sync generation/commit "+str(index)):return false
	var normal_hash:String=FileAccess.get_sha256(path)
	var expected:Dictionary=game._capture_save_state(stamp)
	if not check(not normal_hash.is_empty() and disk_matches(path,expected) and canonical_state()==baseline and signals==[0,0],"actual production snapshot and canonical state exact"):return false
	row["production_compressed_bytes"]=disk_bytes(path)
	print("SAVE_PROFILE_PRODUCTION ",JSON.stringify(row))
	# Separate calibration outside actual commit: exact current old SHA cost.
	# Commit still performs its own required full old-world hash/lease check.
	t=Time.get_ticks_usec();var old_calibration:String=game._file_identity(path);row["old_file_sha_calibration_ms"]=ms(t)
	if not check(old_calibration==normal_hash,"actual old identity calibration matches production hash"):return false
	# QA-only mirror of save_game lines: real prepare; capture references;
	# original SaveWorker operations individually timed; actual Game commit.
	# This does not replace or instrument production source. All bytes/digests
	# must match the preceding actual unmodified production save at fixed stamp.
	gen=game._save_generation;t=Time.get_ticks_usec();ok=game._prepare_save_write();row["prepare_ms"]=ms(t)
	if not check(ok,"real prepare/lease/stamp/journal preflight"):return false
	game._save_generation+=1
	var generation:int=game._save_generation
	var temp:String=path+".sync_%s_%d.tmp"%[game._save_lease.token,generation]
	if not check(fresh_temp(temp),"unique real QA sync temp"):return false
	t=Time.get_ticks_usec();var captured:Dictionary=game._capture_save_state(stamp);row["capture_ms"]=ms(t)
	if not check(captured==expected,"fixed timestamp exact repeated capture"):return false
	t=Time.get_ticks_usec();var file:=FileAccess.open_compressed(temp,FileAccess.WRITE,FileAccess.COMPRESSION_ZSTD);row["open_write_ms"]=ms(t)
	if not check(file!=null,"actual writer compressed temp opens"):return false
	t=Time.get_ticks_usec();file.store_var(captured,false);row["store_var_ms"]=ms(t)
	t=Time.get_ticks_usec();file.flush();var error:=file.get_error();row["flush_ms"]=ms(t)
	t=Time.get_ticks_usec();file=null;row["close_ms"]=ms(t)
	if not check(error==OK,"actual writer store/flush/close succeeds"):return false
	t=Time.get_ticks_usec();ok=header_usable(temp);row["reopen_verify_header_ms"]=ms(t)
	if not check(ok,"actual writer compressed header length verified"):return false
	t=Time.get_ticks_usec();var digest:String=FileAccess.get_sha256(temp);row["new_blob_sha_ms"]=ms(t)
	if not check(not digest.is_empty() and digest==normal_hash and disk_matches(temp,captured),"phase mirror exact production compressed hash and actual decoded state"):return false
	# Hash and full decode above are outside commit timer. The real coordinator
	# retains exact stale-generation, old SHA, lease and journal guards.
	game._autosave_queued=false
	t=Time.get_ticks_usec();ok=game._commit_save_blob(temp,path,generation,game.manual_pending.is_empty(),digest,captured["battle_reports"]);row["actual_commit_ms"]=ms(t)
	if not check(ok and game._save_generation==gen+1 and game._save_committed_generation==generation and game._activity_unsaved.is_empty() and not FileAccess.file_exists(temp) and FileAccess.get_sha256(path)==normal_hash and disk_matches(path,captured) and canonical_state()==baseline and signals==[0,0],"actual atomic commit preserves exact verified state/lease/generation and emits no outcome"):return false
	row["mirror_measured_sum_ms"]=float(row["prepare_ms"])+float(row["capture_ms"])+float(row["open_write_ms"])+float(row["store_var_ms"])+float(row["flush_ms"])+float(row["close_ms"])+float(row["reopen_verify_header_ms"])+float(row["new_blob_sha_ms"])+float(row["actual_commit_ms"])
	row["commit_includes_required_old_sha_and_rename"]=true
	# Preserve observed core timings even if the separate split calibration
	# fails to prove exact byte equality. Do not claim unproved attribution.
	print("SAVE_PROFILE_PHASE_CORE ",JSON.stringify(row))
	# Separate encoding/compression calibration, *not* production path. Godot
	# store_var may combine native encoding/streaming compression. Split with
	# actual var_to_bytes and exact length+payload written to compressed twin.
	# Only report useful split if real decompressed payload matches exactly.
	t=Time.get_ticks_usec();var payload:PackedByteArray=var_to_bytes(captured);row["native_variant_serialize_ms"]=ms(t);row["native_variant_bytes"]=payload.size()
	if not check(payload.size()>0 and payload.size()<128*1024*1024,"bounded native variant encoding"):return false
	var twin:String=path+".qa_split_%d_%d.tmp"%[OS.get_process_id(),index]
	if not check(fresh_temp(twin),"fresh unique QA split writer"):return false
	t=Time.get_ticks_usec();var split:=FileAccess.open_compressed(twin,FileAccess.WRITE,FileAccess.COMPRESSION_ZSTD);row["split_open_ms"]=ms(t)
	if not check(split!=null,"split compressed twin opens"):return false
	t=Time.get_ticks_usec();split.store_32(payload.size());split.store_buffer(payload);row["split_store_encoded_ms"]=ms(t)
	t=Time.get_ticks_usec();split.flush();error=split.get_error();row["split_flush_ms"]=ms(t)
	t=Time.get_ticks_usec();split=null;row["split_close_ms"]=ms(t)
	var expected_raw:PackedByteArray=unpacked(path);var split_raw:PackedByteArray=unpacked(twin)
	row["split_exact_raw"]=not expected_raw.is_empty() and expected_raw==split_raw;row["split_exact_compressed_hash"]=FileAccess.get_sha256(twin)==normal_hash
	row["split_equivalence"]=error==OK and row["split_exact_raw"] and row["split_exact_compressed_hash"] and disk_matches(twin,captured)
	print("SAVE_PROFILE_SPLIT_CALIBRATION ",JSON.stringify(row))
	if not check(row["split_equivalence"],"native serialization+compression calibration exactly matches actual raw/physical production save"):return false
	if not check(DirAccess.remove_absolute(twin)==OK,"remove own QA-only split temp"):return false
	print("SAVE_PROFILE_PHASE ",JSON.stringify(row))
	return true
func actual_async_trial(path:String,baseline:Dictionary)->bool:
	# Comparative existing path only: no changed NPC settlement semantics,
	# no world advance and no timer/UI claims. Main enqueue and actual commit
	# separated from worker wait. Async total is wall, not CPU utilization.
	var gen:int=game._save_generation;var t:int=Time.get_ticks_usec()
	var ok:bool=game.request_save();var enqueue:float=ms(t)
	if not check(ok and game._autosave_thread!=null and game._autosave_generation==gen+1,"actual existing autosave starts new immutable generation"):return false
	var wait_start:int=Time.get_ticks_usec()
	while game._autosave_thread.is_alive():
		if ms(wait_start)>20000.0:return check(false,"existing worker exceeded bounded 20s wait")
		OS.delay_msec(2)
	var worker_wait:float=ms(wait_start);var commit_start:int=Time.get_ticks_usec()
	game._poll_autosave();var commit:float=ms(commit_start);var total:float=ms(t)
	var read:Variant=game._read_save_data(path)
	if read is Dictionary:read["saved_at_unix"]=0.0
	if not check(game._autosave_thread==null and game._save_generation==gen+1 and game._save_committed_generation==gen+1 and game._activity_unsaved.is_empty() and read is Dictionary and read==baseline and canonical_state()==baseline and signals==[0,0],"actual existing async verified commit same canonical state/generation; no early presentation"):return false
	print("SAVE_PROFILE_EXISTING_ASYNC ",JSON.stringify({"enqueue_main_ms":enqueue,"worker_wait_wall_ms":worker_wait,"actual_poll_commit_main_ms":commit,"total_durable_wall_ms":total,"semantic_change":false}))
	return true
func _run()->void:
	var source:String=OS.get_environment("C03_STAGE2_SAVE_PROFILE_INPUT").simplify_path()
	if not check(isolated() and immutable_input(source),"explicit isolated QA scope and exact predeclared synthetic 06 save identity"):finish();return
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=true
	if not check(game.player.is_empty() and game.npcs.is_empty(),"fresh Game only"):finish();return
	game.save_path="user://stage2_save_profile_%d.save"%OS.get_process_id()
	var path:String=game._save_absolute()
	if not check(path!=source and fresh_temp(path) and fresh_temp(path+".manual") and DirAccess.copy_absolute(source,path)==OK and immutable_input(path),"one exact private synthetic profile copy; original untouched"):finish();return
	if not check(game.load_game(false) and game.npcs.size()==1000 and not game.offline_catchup_active and game._activity_clock_error.is_empty() and game._activity_unsaved.is_empty() and game._autosave_thread==null and game._save_lease.held(path) and staged_positive(),"actual copied 1000 NPC state with exact previously earned NPC +1 and unsealed five-key receipt"):finish();return
	var raw:Variant=game._read_save_data(path)
	if not check(raw is Dictionary and is_finite(float(raw.get("saved_at_unix",NAN))),"actual fixed profiling timestamp"):finish();return
	var stamp:float=float(raw["saved_at_unix"])
	var baseline:Dictionary=canonical_state().duplicate(true)
	game.activity_completed.connect(func(_outcome):signals[0]+=1)
	game.battle_started.connect(func(_battle):signals[1]+=1)
	for index in TRIALS:
		if not phase_trial(index,path,stamp,baseline):finish();return
	if not actual_async_trial(path,baseline):finish();return
	check(immutable_input(source) and canonical_state()==baseline and staged_positive() and signals==[0,0],"original exact fixture untouched; no simulated time/RNG/receipt/actor/XP or presentation mutation")
	finish()
