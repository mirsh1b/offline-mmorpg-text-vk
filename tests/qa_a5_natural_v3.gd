extends "res://tests/qa_a5_natural_continuation.gd"
## Separate post-V2 six-hour experiment. Reuses V2's exact decisions and
## evidence methods, never rewrites V2 controller/save or Game state.
const V2_SOURCE="3a45222d235e6db7f28553b8538953a2685af49e"
const V2_ARCHIVE_SHA="8ad731a5567a6d9f1aafb0d2e7315ea8da269ced9e29c51c0e9d8f4d94fccdd5"
const V2_SAVE_SHA="5d453b70233604c08ae77db0da57056ad354085cb14a7407cf6652be67272bab"
const V2_POLICY_SHA="252e50178ef9343c118405d87b40a41f5f8d2962b9816fd495c212d2500b1cc3"
const V2_MINUTES:int=1440
const V2_CHECKS:int=7703
# V2 writes the controller before its last successful write/readback check.
const V2_CONTROLLER_CHECKS:int=7702
const V2_RECEIPTS:int=56
const V2_WORLD:float=5760.0
const V3_MINUTES:int=360
var confirmed_active5:int=0
var confirmed_nonforfeit5:int=0
var v2_gates:Dictionary={}
var v2_counts:Dictionary={}
var v2_attempts:int=0
var v2_passive_unchanged:int=0
var v2_passive_ambiguous:int=0

func _initialize()->void:_run.call_deferred()

func restore_policy(path:String)->bool:
	# Validate V2 bytes against the original phase metadata. These temporary
	# fields are controller validation parameters, never Game/save mutations.
	if expected_sha!=V2_SAVE_SHA or prior_policy_sha!=V2_POLICY_SHA or prior_archive_sha!=V2_ARCHIVE_SHA:return false
	var v3_source:String=exact_source
	var v3_total:int=total_minutes
	exact_source=V2_SOURCE;total_minutes=V2_MINUTES
	var checks_before:int=checks
	var ok:bool=super.restore_policy(path)
	ok=ok and checks-checks_before==V2_CONTROLLER_CHECKS
	exact_source=v3_source;total_minutes=v3_total
	return ok

func policy_state(save_sha:String,end:int)->Dictionary:
	var state:Dictionary=super.policy_state(save_sha,end)
	state["phase"]="V3";state["v2_source"]=V2_SOURCE;state["v2_minutes"]=V2_MINUTES;state["v3_minutes"]=V3_MINUTES
	return state

func observe_initial_window()->void:
	# Fresh live public view BEFORE the first ordinary policy decision. No
	# RSVP, roster, schedule, participation, opponents or resources changed.
	var public_view:Dictionary=game.team_arena_state(5)
	var team:Dictionary=public_view.get("team",{})
	var windows:Array=Arena.attendance_windows(game,"player",180.0)
	check_group_forecast(windows);check_group_forecast(public_view.get("attendance_windows",[]));check_group_forecast(public_view.get("upcoming",[]))
	var current:Array=[]
	for row in windows:
		if int(row.get("size",0))==5 and float(row.get("window_start_min",-1))<=float(game.time_min) and float(row.get("end_time_min",-1))>float(game.time_min):current.append(row.duplicate(true))
	log_row("v3_initial_public_window",{"phase":"V3","calendar_min":game.calendar_minutes(),"public_ok":public_view.get("ok",false),"member_count":team.get("members",[]).size(),"schedule_approved":team.get("schedule",{}).get("approved",false),"defense_approved":team.get("defense",{}).get("approved",false),"can_match":public_view.get("can_match",false),"match_reason":public_view.get("match_reason",public_view.get("error","")),"current_windows":current,"visible_windows":windows},true)

func completed(o:Dictionary)->void:
	super.completed(o)
	var result:Dictionary=o.get("result",{})
	if o.get("category","")!="combat" or not result.get("ok",false) or str(result.get("kind",""))!="team_arena_5v5":return
	if bool(result.get("team_arena",{}).get("asynchronous",true)) or "player" in result.get("passive_ids",[]):return
	var receipt:String=str(result.get("receipt",""))
	var participants:Array=result.get("contributions",{}).keys()
	var career:Dictionary={}
	for row in game.player.get("combat_stats_history",[]):
		if str(row.get("receipt",""))==receipt:career=row.duplicate(true);break
	var actual:bool=not receipt.is_empty() and not career.is_empty() and str(career.get("kind",""))=="team_arena_5v5" and not career.get("passive_defense",false) and participants.size()==10 and "player" in participants and bool(o.get("durable",false)) and str(result.get("canonical_job_id",""))==str(o.get("job_id",""))
	check(actual,"V3 actual active5 durable completion is linked to exact player career receipt and ten real participants")
	if actual:
		confirmed_active5+=1
		if not bool(result.get("forfeit",false)):confirmed_nonforfeit5+=1
	log_row("v3_active5_actual",{"phase":"V3","actual":actual,"receipt":receipt,"job_id":o.get("job_id",""),"participant_ids":participants,"forfeit":bool(result.get("forfeit",false)),"asynchronous":bool(result.get("team_arena",{}).get("asynchronous",true)),"passive_ids":result.get("passive_ids",[]),"durable":bool(o.get("durable",false)),"career":career,"start_ms":result.get("start_ms"),"ended_ms":result.get("ended_ms"),"duration_ms":result.get("canonical_duration_ms")},true)

func _run()->void:
	started_ms=Time.get_ticks_msec();game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1
	# V3 has a separately fixed six-hour horizon. Internal cumulative minute
	# values only maintain the already archived V2 controller chronology.
	total_minutes=V2_MINUTES+V3_MINUTES;chunk_start=V2_MINUTES
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--prior-policy-sha="):prior_policy_sha=arg.trim_prefix("--prior-policy-sha=")
		if arg.begins_with("--prior-archive-sha="):prior_archive_sha=arg.trim_prefix("--prior-archive-sha=")
		if arg.begins_with("--expected-sha="):expected_sha=arg.trim_prefix("--expected-sha=")
		if arg.begins_with("--source="):exact_source=arg.trim_prefix("--source=")
		if arg.begins_with("--origin="):base_origin=arg.trim_prefix("--origin=")
	if expected_sha!=V2_SAVE_SHA or prior_policy_sha!=V2_POLICY_SHA or prior_archive_sha!=V2_ARCHIVE_SHA or exact_source.length()!=40 or exact_source==V2_SOURCE or base_origin.is_empty():printerr("Refusing: separately authorized exact V3 checkpoint/phase required");quit(2);return
	game.save_enabled=true;game.save_path="user://qa-a5-continuation.save"
	out=FileAccess.open("user://qa-a5-continuation.log.jsonl",FileAccess.WRITE)
	actor_file=FileAccess.open("user://qa-a5-continuation.actors.jsonl",FileAccess.WRITE)
	if out==null or actor_file==null:printerr("Cannot write separate V3 evidence");quit(2);return
	var working:String=ProjectSettings.globalize_path(game.save_path)
	check(FileAccess.get_sha256(working)==expected_sha and FileAccess.get_sha256(base_origin)==ORIGINAL_SHA,"V3 working and protected original synthetic SHA match before load")
	if failures>0 or not game.load_game(false):
		log_row("load_blocked",{"error":game.save_load_error,"expected_sha":expected_sha},true);game.save_enabled=false;quit(2);return
	check(is_equal_approx(float(game.time_min),V2_WORLD) and is_equal_approx(float(game.calendar_minutes()),6840.0),"V3 starts exactly at V2 final clock, no offline advancement")
	check(game.activity_scheduler_enabled(),"canonical timing enabled")
	check(game.npcs.size()==1000,"exact 1000 real saved NPC identities")
	check(int(game.player.get("budget",-1))==0 and int(game.player.get("donated",-1))==0 and int(game.player.get("vip",-1))==0,"saved ordinary F2P wallet mode")
	check(FileAccess.get_sha256(base_origin)==ORIGINAL_SHA and FileAccess.get_sha256(working)==expected_sha,"original and work copy still exact after non-offline load")
	if failures>0:game.save_enabled=false;quit(2);return
	var start:float=float(game.time_min)
	check(restore_policy(ProjectSettings.globalize_path("user://qa-a5-prior-policy.bin")),"exact V2 controller state restored, never injected into Game")
	check(player_ids==ids(),"original real NPC IDs/classes at restart")
	check(int(game.player.get("combat_stats_totals",{}).get("battles",0))-baseline_total==new_receipts,"same-world cumulative receipt delta at restart")
	for row in game.player.get("combat_stats_history",[]):check(seen_receipts.has(str(row.get("receipt",""))),"no new/unseen receipt on non-offline load")
	check(new_receipts==V2_RECEIPTS and baseline_total==166 and active5_completed==0 and party_completed==4 and guild_member_ever,"exact archived V2 counters retained")
	if failures>0:game.save_enabled=false;quit(2);return
	v2_gates=gates();v2_counts=counts.duplicate(true);v2_attempts=attempts;v2_passive_unchanged=passive_asset_observations;v2_passive_ambiguous=passive_asset_ambiguous
	game.activity_completed.connect(completed)
	log_row("v3_base_loaded",{"phase":"V3","v2_source":V2_SOURCE,"source":exact_source,"baseline":BASELINE,"original_sha":ORIGINAL_SHA,"input_save_sha":expected_sha,"input_policy_sha":prior_policy_sha,"prior_v2_archive_sha":prior_archive_sha,"v2_minutes":V2_MINUTES,"v2_checks":V2_CHECKS,"v2_controller_checks":V2_CONTROLLER_CHECKS,"v2_receipts":V2_RECEIPTS,"v3_fixed_minutes":V3_MINUTES},true)
	observe_initial_window()
	snapshot("v3_start_0")
	# The same unmodified V2 decide(), same cadence and actual scheduler.
	# The endpoint is not another decision slot and never extends V2.
	var sim:int=0
	while sim<V3_MINUTES and failures==0:
		if sim%5==0:decide()
		var pre_wallet:Array=stable_wallet();var pre_active:bool=Scheduler.active_busy(game,"player")
		game.advance_minutes(1,false);sim+=1
		check(is_equal_approx(float(game.time_min),start+sim),"canonical chronological clock advanced one minute")
		check(int(game.player.get("budget",-1))==0 and int(game.player.get("donated",-1))==0 and int(game.player.get("vip",-1))==0,"F2P spending invariant")
		scan_player_receipts()
		if tick_new_passive>0 and tick_new_active==0 and not pre_active:
			var post_wallet:Array=stable_wallet()
			if pre_wallet==post_wallet:passive_asset_observations+=tick_new_passive
			else:passive_asset_ambiguous+=tick_new_passive
			log_row("passive_only_interval",{"passive_receipts":tick_new_passive,"wallet_before":pre_wallet,"wallet_after":post_wallet,"wallet_unchanged":pre_wallet==post_wallet,"note":"Minute-level, other world transactions may coincide."})
		if sim%5==0:
			public_forecast()
			if not Guild.guild_of(game,game.player).is_empty():guild_member_ever=true
			if first_full_friend.is_empty():
				for id in game.player.get("relations",{}):
					if str(game.player["relations"][id].get("kind",""))=="Друг":friendship_snapshot();break
		if pre_wallet!=stable_wallet():log_row("wallet_delta",{"before":pre_wallet,"after":stable_wallet(),"active_battle_receipts":tick_new_active,"passive_battle_receipts":tick_new_passive})
		if sim%60==0:log_row("v3_hour_checkpoint",{"added_minutes":sim,"world_minutes":game.time_min,"player":assets(),"energy":game.energy_of(),"online":game.online_count(),"gates":gates(),"counts":counts.duplicate()},true)
		if sim==V3_MINUTES:
			check(ids()==player_ids,"all original 1000 identities and classes persist")
			check(FileAccess.get_sha256(base_origin)==ORIGINAL_SHA,"protected input unchanged")
			check(game.save_game(),"actual durable V3 continuation checkpoint")
			log_row("disk_checkpoint",{"sha256":FileAccess.get_sha256(working),"added_minutes":sim},true)
			snapshot("v3_added_"+str(sim))
	check(int(game.player.get("combat_stats_totals",{}).get("battles",0))-baseline_total==new_receipts,"new receipt count equals actual career total delta, never reclassify V1 or V2")
	check(FileAccess.get_sha256(base_origin)==ORIGINAL_SHA,"protected exact input retained at final")
	for day in daily_slots:check(int(daily_slots[day])<=84,"at most 84 chosen decision slots per calendar day including V1/V2 boundary")
	check(confirmed_active5==active5_completed-int(v2_gates.get("new_active_5v5",0)),"every V3 active5 completion has actual durable matching receipt evidence")
	var delta_counts:Dictionary={}
	for key in counts:
		var delta:int=int(counts[key])-int(v2_counts.get(key,0))
		if delta!=0:delta_counts[key]=delta
		check(delta>=0,"unchanged cumulative V2 counter baseline")
	var save_sha:String=FileAccess.get_sha256(working)
	var policy_path:String=ProjectSettings.globalize_path("user://qa-a5-policy-state.bin")
	var completed_v3:bool=sim==V3_MINUTES and failures==0
	if completed_v3:check(write_policy(policy_path,save_sha,V2_MINUTES+sim),"exact V3 controller checkpoint write/readback")
	completed_v3=sim==V3_MINUTES and failures==0
	var final:Dictionary={"phase":"V3","source":exact_source,"baseline":BASELINE,"v2_source":V2_SOURCE,"v2_minutes":V2_MINUTES,"v2_checks":V2_CHECKS,"v2_controller_checks":V2_CONTROLLER_CHECKS,"v2_receipts":V2_RECEIPTS,"original_sha":ORIGINAL_SHA,"input_save_sha":expected_sha,"input_policy_sha":prior_policy_sha,"prior_v2_archive_sha":prior_archive_sha,"output_save_sha":save_sha,"output_policy_sha":FileAccess.get_sha256(policy_path) if completed_v3 else "","actual_added_minutes":sim,"required_added_minutes":V3_MINUTES,"attempts":attempts-v2_attempts,"new_receipts":new_receipts-V2_RECEIPTS,"cumulative_receipts":new_receipts,"counts":delta_counts,"v2_gates":v2_gates,"gates":gates(),"confirmed_active5":confirmed_active5,"confirmed_nonforfeit_active5":confirmed_nonforfeit5,"daily_slots":daily_slots,"passive_asset_unchanged":passive_asset_observations-v2_passive_unchanged,"passive_asset_ambiguous":passive_asset_ambiguous-v2_passive_ambiguous,"checks":checks-V2_CONTROLLER_CHECKS,"cumulative_checks":V2_CHECKS+checks-V2_CONTROLLER_CHECKS,"failures":failures,"complete":completed_v3,"durable_actions":true}
	log_row("v3_final",final,true);out.close();actor_file.close();game.save_enabled=false
	quit(0 if completed_v3 else 1)
