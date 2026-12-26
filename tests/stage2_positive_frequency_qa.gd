extends SceneTree
## Natural fixed 1000 NPC frequency, exact corrected Stage2. One explicit
## fresh60 or mature360 case per isolated process. No seed hunt, no injected
## jobs, promotions, roles, readiness, XP, reward, roster, clock or cooldown.
## Track every new canonical receipt via the actual bounded ring tail. If
## previous tail vanishes, report incomplete instead of guessing frequency.
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Guild=preload("res://scripts/guilds.gd")
const Experience=preload("res://scripts/tactics_experience.gd")
const FIXED_SEED=927431
var game:Node
var checks:int=0
var failures:int=0
var case_mode:String=""
var complete:bool=false
var horizon_started:bool=false
var group_counts:Dictionary={"unsealed":0,"sealed_npc_zero":0,"sealed_npc_positive":0,"sealed_other":0}
var positive_ids:Array=[]
var positive_minute_ms:Array=[]
var save_samples:Array=[]
var seen_receipts:int=0
var start_ms:int=0
var start_gen:int=0
var start_committed:int=0
var start_wall:int=0
var longest_slice_ms:float=0.0
var human_signals:int=0
var player_battle_signals:int=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->bool:
	checks+=1
	if not ok:failures+=1;printerr("FAIL "+msg)
	return ok
func disk_bytes(path:String)->int:
	var f:=FileAccess.open(path,FileAccess.READ)
	return f.get_length() if f!=null else -1
func isolated()->bool:
	var declared:String=OS.get_environment("C03_STAGE2_FREQ_QA_XDG").simplify_path()
	var actual:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var user_root:String=ProjectSettings.globalize_path("user://").simplify_path()
	return OS.get_environment("C03_STAGE2_FREQ_QA_CLEARANCE")=="confirmed" and declared.is_absolute_path() and not declared.is_empty() and declared==actual and user_root.begins_with(declared.trim_suffix("/")+"/")
func player_not_guilded()->bool:
	if game.player.is_empty() or not str(game.player.get("guild_id","" )).is_empty() or not game.manual_pending.is_empty() or game.farm_enabled:return false
	# The Game's NPC actions can resolve an existing application, but no
	# player application is issued here. Never infer NPC-only if one exists.
	for guild in game.guilds:
		for app in guild.get("applications",[]):
			if app.get("actor_id")=="player":return false
	return true
func finish()->void:
	var advance_ms:int=Scheduler.now_ms(game)-start_ms if horizon_started and is_instance_valid(game) and not game.player.is_empty() else 0
	var gens:int=game._save_generation-start_gen if horizon_started and is_instance_valid(game) else 0
	var commits:int=game._save_committed_generation-start_committed if horizon_started and is_instance_valid(game) else 0
	if is_instance_valid(game):game.save_enabled=false
	print("STAGE2 NATURAL POSITIVE FREQUENCY ",JSON.stringify({"case":case_mode,"complete":complete,"horizon_started":horizon_started,"checks":checks,"failures":failures,"actual_advanced_ms":advance_ms,"wall_ms":float(Time.get_ticks_usec()-start_wall)/1000.0 if start_wall>0 else 0.0,"all_observed_receipts":seen_receipts,"actual_group_receipts":group_counts,"positive_npc_only_ids":positive_ids,"positive_npc_only_end_ms":positive_minute_ms,"actual_save_generations":gens,"actual_commits":commits,"generation_residual_after_counted_positive":gens-positive_ids.size() if complete else -1,"max_whole_world_slice_ms":longest_slice_ms,"player_outcomes":human_signals,"player_battle_signals":player_battle_signals,"save_enabled_during_horizon":horizon_started,"wall_autosave_during_horizon":false,"positive_occurrences_per_game_hour":float(positive_ids.size())*3600000.0/float(advance_ms) if complete and advance_ms>0 else -1.0,"scope":"fixed controlled natural case; zero is a measured zero, not proof of no future awards; slice wall includes normal world work"}))
	quit(0 if complete and failures==0 else 1)
func known_positive(row:Dictionary)->bool:
	var t:Dictionary=row.get("tactics",{});var issuer_id:String=str(t.get("issuer_id",""))
	var issuer:Dictionary=game.get_actor(issuer_id)
	if not row.size()==6 or not t.size()==8 or issuer_id.is_empty() or issuer_id=="player" or issuer.is_empty() or not t.get("xp") is int or int(t["xp"])<=0 or t.get("source")!="npc" or t.get("reason")!="earned":return false
	var matching:Array=issuer.get("tactics_experience",{}).get("receipts",[]).filter(func(r):return r.get("id")==row.get("id"))
	if matching.size()!=1:return false
	var award:Dictionary=matching[0]
	if award.get("result_digest")!=row.get("digest") or not (award.get("time") is int or award.get("time") is float) or roundi(float(award["time"])*60000.0)!=int(row["end_ms"]):return false
	for key in ["issuer_id","seal","source","xp","target_key"]:
		if award.get(key)!=t.get(key):return false
	return true
func record_new(previous_tail:String,previous_count:int,gen_before:int,committed_before:int,elapsed:float,slice_index:int)->bool:
	var rows:Array=game.activity_data.get("receipts",[])
	var first:int=0
	if not previous_tail.is_empty():
		var found:bool=false
		for i in range(rows.size()-1,-1,-1):
			if str(rows[i].get("id",""))==previous_tail:first=i+1;found=true;break
		if not check(found,"bounded receipt tail retained; no missed ring rollover at slice "+str(slice_index)):return false
	elif not check(previous_count==0 and rows.size()<1024,"empty old receipt baseline did not fill/overflow entire ring"):return false
	var new_positive:int=0
	var new_rows:int=0
	for i in range(first,rows.size()):
		var row:Dictionary=rows[i]
		new_rows+=1;seen_receipts+=1
		if not str(row.get("kind","")) in Guild.COMBAT_KINDS:continue
		if not row.has("tactics"):
			if not check(row.size()==5,"actual unsealed guild receipt exact five keys"):return false
			group_counts["unsealed"]+=1;continue
		var t:Dictionary=row.get("tactics",{})
		if not check(row.size()==6 and t.size()==8 and t.get("xp") is int and int(t["xp"])>=0,"actual sealed guild receipt strict canonical shape"):return false
		if t.get("source")!="npc":group_counts["sealed_other"]+=1;continue
		if int(t["xp"])==0:group_counts["sealed_npc_zero"]+=1;continue
		# Player is guildless for this natural case and no human guild actions
		# are issued. Group authority/rosters therefore exclude player. Actual
		# NPC actor award and ring must agree; don't infer from role or skill.
		if not check(known_positive(row) and not row["id"] in positive_ids,"actual positive NPC-only guild award/portfolio evidence and unique receipt"):return false
		group_counts["sealed_npc_positive"]+=1;new_positive+=1
		positive_ids.append(row["id"]);positive_minute_ms.append(int(row["end_ms"]))
	var dg:int=game._save_generation-gen_before;var dc:int=game._save_committed_generation-committed_before
	if not check(dg==dc and dg>=new_positive and game._activity_unsaved.is_empty() and game._autosave_thread==null,"aggregate actual synchronous generation/commit deltas at least observed positive count; no hidden pending write, not individual write attribution"):return false
	if new_positive>0 or dg>0:
		# Actual slice timing includes world and save work. Distinguish total
		# writes vs matching positive receipts; not individual save latency.
		var sample:Dictionary={"slice":slice_index,"end_ms":Scheduler.now_ms(game),"new_receipts":new_rows,"new_positive_npc":new_positive,"save_generation_delta":dg,"committed_delta":dc,"whole_world_slice_ms":elapsed}
		save_samples.append(sample);print("NATURAL_POSITIVE_SLICE ",JSON.stringify(sample))
	return true
func _run()->void:
	var cases:Array=[]
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("case="):cases.append(arg.trim_prefix("case="))
	if not check(isolated() and cases.size()==1 and cases[0] in ["fresh60","mature360"],"one predeclared isolated natural frequency case only"):finish();return
	case_mode=str(cases[0]);game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	if not check(game.player.is_empty() and game.npcs.is_empty(),"fresh Game only"):finish();return
	game.save_path="user://stage2_positive_frequency_%s_%d.save"%[case_mode,OS.get_process_id()]
	var path:String=game._save_absolute()
	if not check(not FileAccess.file_exists(path) and not DirAccess.dir_exists_absolute(path) and not FileAccess.file_exists(path+".manual"),"unique isolated synthetic save path"):finish();return
	if case_mode=="fresh60":
		if not check(game.create_character("Рубеж QA",0,"archer","1000 NPC","f2p",FIXED_SEED).get("ok",false),"fixed natural seed from prior canonical world parity"):finish();return
		game.save_enabled=true
		if not check(game.save_game(),"actual initial private baseline save before horizon"):finish();return
	else:
		# The one predeclared protected V3 synthetic input (t6120,
		# SHA256 6be8eec93a5dec854a287363a62bd94698bfca0774bfd52bae3f6d45973c8a15,
		# bytes 23775935) has an actual player guild membership. It cannot
		# support this exact NPC-only classification, and no alternate input
		# may be silently substituted. Do not copy/read or advance it.
		check(false,"BLOCKED mature360 fixed protected V3 actually guilded; no frequency horizon started")
		finish();return
	if not check(game.npcs.size()==1000 and player_not_guilded() and not Scheduler.is_busy(game,"player") and game.save_enabled and not game.is_processing() and not game.offline_catchup_active and game._activity_clock_error.is_empty() and game._activity_unsaved.is_empty() and game._autosave_thread==null and game._save_generation==game._save_committed_generation,"actual idle guildless player; canonical live world, no wall autosave and clean writer"):finish();return
	var minutes:int=60 if case_mode=="fresh60" else 360
	start_ms=Scheduler.now_ms(game);start_gen=game._save_generation;start_committed=game._save_committed_generation;start_wall=Time.get_ticks_usec();horizon_started=true
	game.activity_completed.connect(func(_outcome):human_signals+=1)
	game.battle_started.connect(func(_battle):player_battle_signals+=1)
	# Exact minute chunks used by canonical parity/soak. Capture every ring
	# append each minute; if >1024 receipts overwrite prior tail stop honestly.
	for i in minutes:
		var before:Array=game.activity_data.get("receipts",[])
		var previous_count:int=before.size();var previous_tail:String=str(before[-1]["id"]) if not before.is_empty() else ""
		var gen_before:int=game._save_generation;var committed_before:int=game._save_committed_generation
		var t:int=Time.get_ticks_usec();game.advance_minutes(1,false);var elapsed:float=float(Time.get_ticks_usec()-t)/1000.0
		longest_slice_ms=maxf(longest_slice_ms,elapsed)
		if not check(Scheduler.now_ms(game)==start_ms+(i+1)*60000 and game._activity_clock_error.is_empty() and player_not_guilded(),"actual canonical minute reached, guildless player and no clock failure"):finish();return
		if not record_new(previous_tail,previous_count,gen_before,committed_before,elapsed,i+1):finish();return
		if (i+1)%30==0:print("NATURAL_POSITIVE_PROGRESS ",JSON.stringify({"minutes":i+1,"actual_positive":positive_ids.size(),"all_receipts":seen_receipts,"save_generations":game._save_generation-start_gen}))
	if not check(Scheduler.now_ms(game)-start_ms==minutes*60000 and game._save_generation-start_gen==game._save_committed_generation-start_committed and game._save_generation-start_gen>=positive_ids.size() and game._activity_unsaved.is_empty() and Experience.valid_receipt_links([game.player]+game.npcs,game.activity_data),"actual full horizon and canonical receipt/portfolio validation"):finish();return
	complete=true;finish()
