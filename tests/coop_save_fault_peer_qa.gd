extends "res://tests/coop_entrypoint_peer_qa.gd"
## Separate actual two-process fault gate; no fabricated reward or receipt.
## Only synthetic host save_path is changed to an absent parent.
func actor_digest(id:String)->String:
	return W.digest([game.player,game.get_actor(id),game.activity_data,game.rng.state,game.time_min])
func missing_path(suffix:String)->String:
	return "user://missing_coop_fault_%d_%s/world.save"%[OS.get_process_id(),suffix]
func run_host()->void:
	var solo_path:String=game.save_path
	if not await press("host_form") or not fill("bind_address","127.0.0.1") or not fill("port",str(port)) or not await press("host_start"):stop();return
	if not await press("host_world") or not await create_world("QA Coop Fault Host"):stop();return
	if not host_speed(0):stop();return
	if not mark("fault_host_ready",{"code":state()["invite_code"],"world":state()["world"]}) or not await await_mark("fault_guest_connected"):stop();return
	var guest_id:String=str(read_mark("fault_guest_connected").get("actor_id",""))
	if not check(guest_id!="player" and game.coop_controls_actor(guest_id) and not game.activity_busy(guest_id) and not state().get("pending_save",false),"actual distinct idle guest control before fault"):stop();return
	game._drain_autosave(false)
	var good_path:String=game.save_path
	var good_absolute:String=game._save_absolute()
	var old_hash:String=FileAccess.get_sha256(good_absolute)
	var old_gen:int=game._save_committed_generation
	var pre_digest:String=actor_digest(guest_id)
	var bad_path:String=missing_path("reserve")
	if not check(not old_hash.is_empty() and not pre_digest.is_empty() and not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(bad_path).get_base_dir()),"actual existing verified host file, absent synthetic fault destination"):stop();return
	game.save_path=bad_path
	if not mark("fault_reserve_go",{}) or not await await_mark("fault_reserve_rejected"):game.save_path=good_path;stop();return
	if not check(actor_digest(guest_id)==pre_digest and game._save_committed_generation==old_gen and FileAccess.get_sha256(good_absolute)==old_hash and not FileAccess.file_exists(game.save_path) and not game.activity_busy(guest_id) and game._activity_unsaved.is_empty() and session.get("_guest_jobs").is_empty() and session.get("_pending_receipts").is_empty() and game._activity_clock_error.is_empty(),"actual rejected reserve rolled back canonical actor/energy/RNG/seq/job; original disk unchanged; no pending reward"):game.save_path=good_path;stop();return
	game.save_path=good_path
	if not mark("fault_retry_go",{}) or not await await_mark("fault_retry_reserved"):stop();return
	var req:=read_mark("fault_retry_reserved")
	var id:String=str(req.get("job_id",""))
	if not verify_guest_pending(req,"dungeon",guest_id):stop();return
	var reserved_disk:=host_disk()
	var reserved_hash:String=FileAccess.get_sha256(good_absolute)
	var reserve_generation:int=game._save_committed_generation
	var confirmed_actor:Dictionary=state()["guest_actor"]
	var old_receipt:Dictionary=state()["last_receipt"]
	if not check(reserved_hash!=old_hash and reserve_generation==old_gen+1 and not reserved_disk.get("activity_data",{}).get("jobs",{}).get(id,{}).is_empty(),"actual restored destination accepts one durable reservation"):stop();return
	if not mark("fault_completion_ready",{"id":id,"actor":confirmed_actor,"receipt":old_receipt}) or not await await_mark("fault_completion_start"):stop();return
	game._drain_autosave(false)
	var bad_completion:String=missing_path("completion")
	if not check(not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(bad_completion).get_base_dir()),"second actual absent synthetic fault destination"):stop();return
	game.save_path=bad_completion
	if not host_speed(20):game.save_path=good_path;stop();return
	if not await wait_for(func():return not ring_row(id,game.activity_data["receipts"]).is_empty() and not game._activity_unsaved.is_empty(),"real guest completion settled once then actual write failed",45000):game.save_path=good_path;stop();return
	if not host_speed(0):game.save_path=good_path;stop();return
	var actual_ring:=ring_row(id,game.activity_data["receipts"])
	var pending:Array=session.get("_pending_receipts")
	var pending_generation:int=int(game._activity_unsaved.get("generation",0))
	var live_actor:Dictionary=game.get_actor(guest_id)
	var live_gold:int=int(live_actor.get("gold",0));var live_xp:int=int(live_actor.get("xp",0))
	if not check(actual_ring.size()==5 and S.job(game,id).is_empty() and pending.size()==1 and canonical(pending[0].get("receipt",{}))==actual_ring and not pending[0]["receipt"].get("durable",true) and int(pending[0].get("required_generation",0))<=pending_generation and pending_generation>reserve_generation and session.get("_guest_jobs").has(id) and game._save_committed_generation==reserve_generation and FileAccess.get_sha256(good_absolute)==reserved_hash and state()["last_receipt"]==old_receipt and not state()["guest_actor"].is_empty(),"actual one canonical completion, unpublished receipt held, original durable reservation bytes unchanged"):game.save_path=good_path;stop();return
	var frozen_actor:Dictionary=state()["guest_actor"]
	if not mark("fault_completion_pending",{"id":id,"actor":frozen_actor,"receipt":old_receipt,"ring":actual_ring,"generation":pending_generation}) or not await await_mark("fault_pending_seen"):game.save_path=good_path;stop();return
	if not check(FileAccess.get_sha256(good_absolute)==reserved_hash and ring_row(id,game.activity_data["receipts"])==actual_ring and session.get("_pending_receipts").size()==1,"guest pending command denial did not mutate receipt or original disk"):game.save_path=good_path;stop();return
	game.save_path=good_path
	if not check(game.save_game(),"actual verified retry into original isolated host destination"):stop();return
	if not check(game._save_committed_generation>=pending_generation and game._activity_unsaved.is_empty() and session.get("_pending_receipts").is_empty() and not session.get("_guest_jobs").has(id) and int(game.get_actor(guest_id).get("gold",0))==live_gold and int(game.get_actor(guest_id).get("xp",0))==live_xp and FileAccess.get_sha256(good_absolute)!=reserved_hash,"real newest generation clears only verified pending receipt without re-award"):stop();return
	if not await host_confirm(id,guest_id,"dungeon","fault_completion_done"):stop();return
	if not await await_mark("fault_retry_confirmed"):stop();return
	# Explicitly injected QA-only stopped-clock state: no fabricated job,
	# receipt, reward, invalid packet, or world change. Proves fail-closed
	# command/hello/mirror behavior for the defensive recovery guard.
	var before_guard:=actor_digest(guest_id)
	var before_receipt:Dictionary=state()["last_receipt"]
	game._activity_clock_error="QA synthetic stopped-clock precondition"
	if not check(not session.host_set_speed(20).get("ok",false) and int(game.time_scale)==0,"actual host speed denied by stopped-clock guard"):stop();return
	if not mark("fault_clock_guard",{"actor":state()["guest_actor"],"receipt":before_receipt}) or not await await_mark("fault_clock_seen"):stop();return
	if not await wait_for(func():return not state().get("connected",false),"actual guest disconnected before blocked hello"):stop();return
	if not mark("fault_clock_rejoin_go",{}) or not await await_mark("fault_clock_rejoin_rejected"):stop();return
	if not check(not state().get("connected",false) and actor_digest(guest_id)==before_guard and state()["last_receipt"]==before_receipt and not game.coop_controls_actor(guest_id),"known stopped-clock precondition rejects new hello with no actor/receipt mutation"):stop();return
	game._activity_clock_error=""
	if not check(not FileAccess.file_exists(solo_path) and game.save_path==good_path and FileAccess.get_sha256(good_absolute)!="","actual solo file untouched; host dedicated save retained"):stop();return
	session.disconnect_session();stop()
func run_guest()->void:
	if not await await_mark("fault_host_ready"):stop();return
	var ready:=read_mark("fault_host_ready");var code:String=str(ready["code"])
	if not await press("join_form") or not fill("join_address","127.0.0.1") or not fill("port",str(port)) or not fill("code",code) or not await press("join_start"):stop();return
	if not await wait_for(func():return state().get("mode")=="guest" and state().get("world_ready",false) and not state().get("actor",{}).is_empty(),"actual guest authenticated before fault"):stop();return
	var guest_id:String=str(state()["actor_id"])
	if not await wait_for(func():
		var b:=control(ui,"coop_control","dungeon") as Button
		return is_instance_valid(b) and not b.disabled and not state().get("activity",{}).get("busy",true) and not state().get("pending_save",true),"actual guest dungeon control ready and idle before host invalidates save path",15000):stop();return
	if not mark("fault_guest_connected",{"actor_id":guest_id}) or not await await_mark("fault_reserve_go"):stop();return
	if not await wait_for(func():
		var b:=control(ui,"coop_control","dungeon") as Button
		return is_instance_valid(b) and not b.disabled,"same actual authorized dungeon control before first pointer",10000):
		var s:=state();print("FAULT_PREFLIGHT mode=",s.get("mode")," activity=",s.get("activity")," pending_save=",s.get("pending_save")," pending_command=",s.get("pending_command"))
		stop();return
	if not await press("dungeon"):stop();return
	if not await wait_for(func():
		var a:Dictionary=state().get("last_ack",{})
		return a.get("request_seq")==1 and not a.get("ok",true) and not a.get("durable_reservation",true) and str(a.get("job_id","")).is_empty(),"actual failed reservation ACK rejects non-durable command",30000):stop();return
	if not check(local_empty() and state().get("last_receipt",{}).is_empty() and state().get("activity",{}).get("active",{}).is_empty(),"guest receives no fabricated reservation or reward"):stop();return
	if not mark("fault_reserve_rejected",{}) or not await await_mark("fault_retry_go"):stop();return
	if not await guest_reserve("dungeon","dungeon",guest_id,"fault_retry_reserved"):stop();return
	if not await await_mark("fault_completion_ready"):stop();return
	var ready_completion:=read_mark("fault_completion_ready")
	if not await wait_for(func():return state().get("actor",{})==ready_completion.get("actor",{}) and state().get("last_receipt",{})==ready_completion.get("receipt",{}),"real confirmed reservation snapshot arrived before completion fault"):stop();return
	if not mark("fault_completion_start",{}) or not await await_mark("fault_completion_pending"):stop();return
	var pending:=read_mark("fault_completion_pending")
	if not await wait_for(func():
		var s:=state()
		return s.get("pending_save",false) and s.get("actor",{})==pending.get("actor",{}) and s.get("last_receipt",{})==pending.get("receipt",{}) and s.get("activity",{}).get("active",{}).is_empty(),"guest mirrors actual pending completion, frozen last-confirmed actor and no new receipt"):stop();return
	if not check(not session.submit("rest",{"minutes":5}).get("ok",false) and local_empty(),"guest cannot start another command during actual failed write"):stop();return
	if not mark("fault_pending_seen",{}) or not await guest_confirm("fault_completion_done",guest_id,"dungeon"):stop();return
	if not mark("fault_retry_confirmed",{}) or not await await_mark("fault_clock_guard"):stop();return
	var guard:=read_mark("fault_clock_guard")
	if not await wait_for(func():
		var s:=state()
		return s.get("pending_save",false) and s.get("actor",{})==guard.get("actor",{}) and s.get("last_receipt",{})==guard.get("receipt",{}) and not str(s.get("activity",{}).get("clock_error","")).is_empty(),"explicit QA stopped-clock state reaches guest without new receipt or actor projection"):stop();return
	if not check(not session.submit("rest",{"minutes":5}).get("ok",false),"guest command fail closed during stopped-clock state"):stop();return
	if not await press("disconnect") or not mark("fault_clock_seen",{}) or not await await_mark("fault_clock_rejoin_go"):stop();return
	if not await wait_for(func():return control(ui,"coop_field","code")!=null,"real reconnect form"):stop();return
	if not fill("code",code) or not await press("join_start"):stop();return
	if not await wait_for(func():return state().get("mode")=="choose" and not state().get("connected",false),"actual hello rejected while canonical clock stopped",15000):stop();return
	check(local_empty() and state().get("actor_id","")=="" and state().get("last_receipt",{}).is_empty(),"blocked hello reveals no guest state")
	mark("fault_clock_rejoin_rejected",{});stop()
