extends "res://tests/coop_entrypoint_peer_qa.gd"
## V5 actual Main/ENet custom-hero and host process restart proof.
## First host exits; runner launches host_restart with the same isolated XDG.
## Guest process stays alive. Rendezvous carries no plaintext reconnect secret.
## All actual creation/game commands use UI; host reads actual save bytes.
var first_receipt:Dictionary={}
func stop()->void:
	print("COOP_V5_ACCOUNT_QA role=",role," checks=",checks," failures=",failures," actual_pointer_clicks=",clicks)
	quit(0 if failures==0 else 1)

# Every actual pointer uses the currently visible, enabled Control after
# observed host state. The bounded wait tolerates normal .65s UI refresh;
# permanent disabled state fails loudly. Never force, emit or retry a press.
func press(meta:String)->bool:
	if not await wait_for(func():
		var b:=control(ui,"coop_control",meta) as Button
		return is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled,"actual ready coop Control "+meta,5000):return false
	return await click(control(ui,"coop_control",meta) as Button,meta)
func host_speed_press(mult:int,label:String)->bool:
	var key:String="speed_%d"%mult
	if not await wait_for(func():
		var b:Button=ui.header_labels.get(key) as Button
		return is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled,"actual ready host speed Control "+str(mult),5000):return false
	return await click(ui.header_labels.get(key) as Button,label)
func new_host_dungeon_reports(before:Dictionary,before_seq:int)->Array:
	var out:Array=[]
	for report in game.battle_report_archive().get("reports",[]):
		var id:String=str(report.get("receipt",""))
		if id.is_empty() or before.has(id) or report.get("kind")!="dungeon" or int(report.get("seq",-1))<=before_seq:continue
		var active_ids:Array=[]
		for actor in report.get("aggregate",{}).get("actors",[]):
			if actor.get("role")=="active":active_ids.append(actor.get("id",""))
		if active_ids!=["player"]:continue
		var row:Dictionary=ring_row(id,game.activity_data["receipts"])
		if row.size()==5 and row.get("kind")=="dungeon" and row.get("seq")==report.get("seq") and row.get("end_ms")==report.get("end_ms") and row.get("digest")==report.get("source_digest"):out.append(report)
	return out
func host_dungeon()->String:
	if not await wait_for(func():
		var b:Button=ui.nav_buttons.get("dungeon") as Button
		return is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled,"actual ready host dungeon navigation",5000):return ""
	if not await click(ui.nav_buttons.get("dungeon") as Button,"actual host dungeon navigation"):return ""
	if not await wait_for(func():return is_instance_valid(first_timed(ui.center,"player_dungeon")),"actual ready host timed dungeon reservation Control",5000):return ""
	var prior:Dictionary={}
	for report in game.battle_report_archive().get("reports",[]):prior[str(report.get("receipt",""))]=true
	var pre_seq:int=int(game.activity_data["seq"]);var start_speed:int=int(game.time_scale)
	if not await click(first_timed(ui.center,"player_dungeon"),"actual host dungeon reserve"):return ""
	var a:Dictionary=game.activity_status("player").get("active",{})
	var id:String=str(a.get("job_id",""));var job:Dictionary=S.job(game,id)
	if not id.is_empty() and a.get("kind")=="dungeon" and job.get("real_ids",[])==["player"] and int(job.get("seq",-1))>pre_seq:
		check(true,"actual new live host canonical solo dungeon job");return id
	# At nonzero canonical speed the real combat can finish during its
	# synchronous save / frames. Require the exact new confirmed host report,
	# with actor=player active, canonical digest and physical saved report.
	# Paused simultaneous booking MUST still have an actual live job.
	if not check(start_speed>0 and int(game.time_scale)==start_speed,"only naturally advancing clock permits a completed-report fallback"):return ""
	if not await wait_for(func():return new_host_dungeon_reports(prior,pre_seq).size()==1,"actual one new confirmed host dungeon report and canonical receipt after real pointer",5000):return ""
	var report:Dictionary=new_host_dungeon_reports(prior,pre_seq)[0];id=str(report["receipt"])
	var disk:=host_disk();var row:Dictionary=ring_row(id,game.activity_data["receipts"]);var saved_reports:Array=disk.get("battle_reports",{}).get("reports",[]).filter(func(r):return r.get("receipt")==id)
	if not check(row.size()==5 and ring_row(id,disk.get("activity_data",{}).get("receipts",[]))==row and saved_reports.size()==1 and saved_reports[0]==report and S.job(game,id).is_empty() and int(game.time_scale)==start_speed,"actual short host dungeon already durable in exact player report and physical ring, no timer reset"):return ""
	return id

func peers(source:Dictionary)->Array:
	var a:Variant=source.get("peer_actors",[])
	return a if a is Array else []
func account(source:Dictionary,id:String)->Dictionary:
	var rows:Variant=source.get("coop_accounts",{})
	var a:Variant=rows.get(id,{}) if rows is Dictionary else {}
	return a if a is Dictionary else {}
func saved_actor(source:Dictionary,id:String)->Dictionary:
	var found:Array=peers(source).filter(func(a):return a is Dictionary and a.get("id","")==id)
	return found[0] if found.size()==1 else {}
func account_shape(a:Dictionary,id:String)->bool:
	return a.size()==6 and a.get("market_events") is Array and a["market_events"].is_empty() and a.get("actor_id","")==id and a.get("token_hash","") is String and str(a.get("token_hash","")).length()==64 and a.has("created_ms") and a.get("jobs") is Dictionary and a.get("receipt") is Dictionary
func identity(a:Dictionary)->Dictionary:
	var out:Dictionary={}
	for k in ["id","nick","class_id","avatar","budget_mode"]:
		if a.has(k):out[k]=a[k]
	return out
func salt_hash(world_nonce:String,token:String)->String:
	return (world_nonce+":"+token).sha256_text()
func token_pair(s:Dictionary)->Dictionary:
	var c:Variant=s.get("credential",{})
	return c if c is Dictionary else {}
func valid_pair(c:Dictionary,id:String)->bool:
	return c.get("account_id","")==id and str(c.get("reconnect_token","")).length()==32 and c.get("confirmed",false)
func no_saved_peer()->bool:
	var disk:=host_disk()
	return game.get("peer_actors") is Array and game.get("peer_actors").is_empty() and game.get("coop_accounts") is Dictionary and game.get("coop_accounts").is_empty() and disk.has("peer_actors") and disk.has("coop_accounts") and peers(disk).is_empty() and disk.get("coop_accounts",{}).is_empty() and game.npcs.size()==1000
func contains_secret_label(node:Node,secret:String)->bool:
	if node is Label and node.is_visible_in_tree() and node.text.contains(secret):return true
	for child in node.get_children():
		if contains_secret_label(child,secret):return true
	return false
func actual_register_error()->bool:
	var s:=state();var ack:Dictionary=s.get("last_ack",{})
	return s.get("mode")=="registering" and not s.get("pending_command",false) and not ack.is_empty() and not ack.get("ok",true) and not str(ack.get("error","")).is_empty()

func open_host(fresh:bool)->bool:
	if not await press("host_form") or not fill("bind_address","127.0.0.1") or not fill("port",str(port)) or not await press("host_start"):return false
	if not check(state().get("mode")=="host" and state().get("listening",false) and state().get("bind_address")=="127.0.0.1" and str(state().get("invite_code","")).length()==32,"actual host loopback/invitation, no public listener"):return false
	if not await press("host_world"):return false
	if fresh:
		if not await create_world("QA Host"):return false
	else:
		if not await wait_for(func():return not game.player.is_empty() and game.npcs.size()==1000 and not game.offline_catchup_active,"actual same persistent v5 world opened from prior host process",45000):return false
	if not await host_speed_press(0,"actual host global pause"):return false
	var disk:=host_disk()
	return check(int(disk.get("version",0))==5 and "coop" in str(game.save_path) and "v5" in str(game.save_path) and not game.world_nonce.is_empty() and disk.get("world_nonce")==game.world_nonce and game.npcs.size()==1000 and not game.player.is_empty() and game.save_enabled,"actual v5 separate save and 1000 NPC base")

func v5_pending(m:Dictionary,kind:String,id:String)->bool:
	if not verify_guest_pending(m,kind,id):return false
	var disk:=host_disk();var job_id:String=str(m.get("job_id",""));var a:=account(disk,id)
	return check(account_shape(a,id) and a["jobs"].has(job_id) and game.get("coop_accounts").get(id,{}).get("jobs",{}).has(job_id) and not saved_actor(disk,id).is_empty(),"actual v5 account durably binds exact peer canonical job")

func host_confirm(id:String,actor_id:String,kind:String,name:String)->bool:
	if not await wait_for(func():
		var r:Dictionary=state().get("last_receipt",{})
		return r.get("id")==id and r.get("durable",false), "actual durable v5 peer "+kind+" result",45000):return false
	if not host_speed(0):return false
	var s:=state();var receipt:Dictionary=s["last_receipt"];var ring:Dictionary=ring_row(id,game.activity_data["receipts"])
	var disk:=host_disk();var disk_actor:=saved_actor(disk,actor_id);var actual:Dictionary=game.get_actor(actor_id);var a:=account(disk,actor_id)
	if not check(receipt.get("actor_id")==actor_id and receipt.get("kind")==kind and canonical(receipt).size()==5 and canonical(receipt)==ring and ring_row(id,disk.get("activity_data",{}).get("receipts",[]))==ring and S.job(game,id).is_empty() and not disk.get("activity_data",{}).get("jobs",{}).has(id),"actual one canonical ring receipt, job cleared in memory/on disk"):return false
	if not check(account_shape(a,actor_id) and a["jobs"].is_empty() and canonical(a["receipt"])==ring and a["receipt"].get("actor_id")==actor_id and a["receipt"].get("result")==receipt.get("result") and game.get("coop_accounts").get(actor_id,{}).get("receipt",{})==a["receipt"],"persistent v5 account has exact settled real receipt and no active job"):return false
	if not check(not actual.is_empty() and identity(actual)==identity(disk_actor) and actual.get("gold")==disk_actor.get("gold") and actual.get("xp")==disk_actor.get("xp") and actual.get("tower")==disk_actor.get("tower"),"actual peer career/result stored in peer_actors, not NPC or host"):return false
	return mark(name,{"receipt":receipt,"actor":s["guest_actor"],"world":s["world"]})

func run_host()->void:
	var solo_path:String=game.save_path
	if not check(game.player.is_empty() and not FileAccess.file_exists(solo_path),"fresh original solo untouched"):stop();return
	if not await open_host(true) or not check(game.save_path!=solo_path and not FileAccess.file_exists(solo_path) and no_saved_peer(),"v5 initially empty account/peer arrays and separate solo"):stop();return
	var initial_now:int=S.now_ms(game);var initial_seq:int=int(game.activity_data["seq"]);var initial_rng:int=game.rng.state
	if not mark("v2_host_ready",{"code":state()["invite_code"],"world":state()["world"],"nonce":game.world_nonce}):stop();return
	if not await await_mark("v2_wrong_code"):stop();return
	if not check(no_saved_peer() and not state().get("connected",false) and S.now_ms(game)==initial_now and int(game.activity_data["seq"])==initial_seq and game.rng.state==initial_rng,"actual wrong invite never creates account, actor or advances paused world"):stop();return
	if not mark("v2_wrong_code_checked",{}) or not await await_mark("v2_duplicate_nick"):stop();return
	if not check(no_saved_peer() and S.now_ms(game)==initial_now and int(game.activity_data["seq"])==initial_seq and game.rng.state==initial_rng,"actual duplicate nickname rejected without creating account, consuming RNG or reserving"):stop();return
	if not mark("v2_duplicate_checked",{}) or not await await_mark("v2_registered"):stop();return
	var registered:=read_mark("v2_registered");var id:String=str(registered.get("actor_id",""));var disk:=host_disk();var a:=account(disk,id);var actual:Dictionary=game.get_actor(id);var saved:=saved_actor(disk,id)
	if not check(id.begins_with("peer_") and id.length()==37 and game.get("peer_actors").size()==1 and game.get("coop_accounts").size()==1 and peers(disk).size()==1 and disk.get("coop_accounts",{}).size()==1 and not actual.is_empty() and identity(actual)==identity(saved) and identity(actual)==registered.get("identity") and game.npcs.size()==1000 and int(state()["world"].get("actor_count",-1))==1002 and not game.npcs.any(func(n):return n.get("id")==id),"actual custom peer actor separate from 1000 NPC and host, durable identity matches guest"):stop();return
	if not check(actual.get("nick")=="QA Guest Mage" and actual.get("class_id")=="mage" and actual.get("avatar")==2 and actual.get("budget_mode")=="f2p" and int(actual.get("level",0))==1 and int(actual.get("xp",-1))==0 and int(actual.get("gold",-1))==int(game.player.get("gold",-2)) and int(actual.get("budget",-1))==int(game.player.get("budget",-2)) and game.coop_controls_actor(id),"actual matching lawful F2P initializer, no NPC alias or artificial starting economy"):stop();return
	if not check(account_shape(a,id) and a["token_hash"]==registered.get("token_hash") and a["jobs"].is_empty() and a["receipt"].is_empty() and token_pair(state()).is_empty() and state().get("guest_actor",{}).get("id")==id,"only salted token hash saved, host status no guest plaintext; initial account has no result"):stop();return
	if not mark("v2_registration_checked",{}) or not await await_mark("v2_dungeon_reserved"):stop();return
	var m:=read_mark("v2_dungeon_reserved")
	if not v5_pending(m,"dungeon",id):stop();return
	var guest_job:String=str(m["job_id"])
	var own:=await host_dungeon()
	if own.is_empty():stop();return
	var both_disk:=host_disk()
	if not check(own!=guest_job and S.job(game,own).get("real_ids",[])==["player"] and S.job(game,guest_job).get("real_ids",[])==[id] and both_disk.get("activity_data",{}).get("jobs",{}).get(own)==S.job(game,own) and both_disk.get("activity_data",{}).get("jobs",{}).get(guest_job)==S.job(game,guest_job) and int(game.time_scale)==0,"two actual independent battle jobs simultaneously booked and durable while globally paused"):stop();return
	var x3_start:int=S.now_ms(game)
	if not await host_speed_press(3,"actual host x3 global speed control"):stop();return
	if not check(int(game.time_scale)==3 and int(state()["world"]["speed"])==3,"actual shared host x3 canonical speed"):stop();return
	if not mark("v2_x3",{"now_ms":x3_start,"job_id":guest_job}) or not await await_mark("v2_guest_saw_x3",12000):stop();return
	if not check((not S.job(game,own).is_empty() or not ring_row(own,game.activity_data["receipts"]).is_empty()) and (not S.job(game,guest_job).is_empty() or not ring_row(guest_job,game.activity_data["receipts"]).is_empty()) and int(game.time_scale)==3,"both actual jobs remain canonically accounted for while host x3 advances (short battles may already settle)"):stop();return
	if not await wait_for(func():return not ring_row(own,game.activity_data["receipts"]).is_empty(),"actual independent host dungeon completed",45000):stop();return
	if not await host_confirm(guest_job,id,"dungeon","v2_dungeon_done"):stop();return
	if not check(ring_row(own,host_disk().get("activity_data",{}).get("receipts",[]))==ring_row(own,game.activity_data["receipts"]),"host's own separate receipt actually durable too"):stop();return
	if not await await_mark("v2_guest_first_confirmed") or not await await_mark("v2_rest_reserved"):stop();return
	var rest_m:=read_mark("v2_rest_reserved");var rest_id:String=str(rest_m.get("job_id",""))
	if not v5_pending(rest_m,"rest",id) or not check(int(S.job(game,rest_id).get("duration_ms",-1))==300000 and int(game.time_scale)==0,"actual five-minute rest durably pending under global pause"):stop();return
	# A second host battle starts while the long real peer rest is active.
	# This specifically proves entering battle does not reset x3, without
	# artificially lengthening the prior 1.9s natural dungeon.
	var skip_button:=text_button(ui,"Пропустить")
	if is_instance_valid(skip_button) and ui.current_tab=="battle":
		if not await click(skip_button,"actual skip of completed host replay"):stop();return
	# Real host completed-battle view still owns the canonical speed header.
	# It was formerly hidden here with solo layout; use the actual visible
	# x3 Control before returning via the actual replay navigation.
	if not check(ui.current_tab=="battle" and is_instance_valid(ui.shell_top) and ui.shell_top.is_visible_in_tree() and is_instance_valid(ui.shell_nav) and not ui.shell_nav.is_visible_in_tree(),"actual co-op host shared clock stays visible in completed battle, nav remains compact"):stop();return
	var rest_start:int=S.now_ms(game)
	if not await host_speed_press(3,"actual shared x3 visible inside completed host battle while peer rests") or not mark("v2_rest_x3",{"now_ms":rest_start,"job_id":rest_id}):stop();return
	if not check(ui.current_tab=="battle" and int(game.time_scale)==3,"actual global x3 changed in battle view, no local playback-only speed"):stop();return
	if not await wait_for(func():return is_instance_valid(text_button(ui,"‹ Вернуться")),"actual visible back from completed replay",5000):stop();return
	if not await click(text_button(ui,"‹ Вернуться"),"actual back from completed replay to host workspace"):stop();return
	var own_second:=await host_dungeon()
	if own_second.is_empty():stop();return
	if not check(own_second!=own and int(game.time_scale)==3 and not S.job(game,rest_id).is_empty() and (S.job(game,own_second).get("real_ids",[])==["player"] or not ring_row(own_second,game.activity_data["receipts"]).is_empty()),"actual host begins another battle at x3 while peer still performs real long rest; no speed reset"):stop();return
	if not await await_mark("v2_guest_rest_x3") or not await wait_for(func():return not ring_row(own_second,game.activity_data["receipts"]).is_empty(),"second actual host dungeon settles while peer rest remains active",45000):stop();return
	if not check(int(game.time_scale)==3 and not S.job(game,rest_id).is_empty() and ring_row(own_second,host_disk().get("activity_data",{}).get("receipts",[]))==ring_row(own_second,game.activity_data["receipts"]),"host real second receipt durable, peer's independent long rest and x3 unchanged"):stop();return
	if not await host_speed_press(0,"actual host global pause visible in its second completed battle") or not check(game.save_game(),"actual host explicitly saves paused shared clock and pending rest before restart"):stop();return
	disk=host_disk()
	if not check(int(disk.get("time_scale",-1))==0 and disk.get("activity_data",{}).get("jobs",{}).get(rest_id)==S.job(game,rest_id) and account(disk,id).get("jobs",{}).has(rest_id),"exact physical v5 save retains shared pause and genuine active peer rest"):stop();return
	if not mark("v2_restart_expected",{"rest_job":S.job(game,rest_id),"nonce":game.world_nonce,"account":account(disk,id),"identity":identity(saved_actor(disk,id)),"old_receipt":state()["last_receipt"],"old_code_hash":str(state()["invite_code"]).sha256_text(),"solo_unwritten":not FileAccess.file_exists(solo_path)}):stop();return
	session.disconnect_session()
	if not check(not state().get("listening",false) and state().get("mode")=="host","actual host stops listening before process exit"):stop();return
	stop()

func guest_reserve_short(control_id:String,kind:String,actor_id:String,name:String,prior_id:String)->bool:
	# At nonzero global speed a genuine combat can settle before the first
	# separate snapshot, so require actual durable ACK plus exact active job
	# or its real already-confirmed receipt, never fabricate a longer timer.
	if not await wait_for(func():
		var b:=control(ui,"coop_control",control_id) as Button
		return is_instance_valid(b) and not b.disabled,"actual supported short guest control "+kind):return false
	if not await press(control_id):return false
	if not await wait_for(func():
		var st:=state();var ack:Dictionary=st.get("last_ack",{});var active:Dictionary=st.get("activity",{}).get("active",{});var result:Dictionary=st.get("last_receipt",{});var jid:String=str(ack.get("job_id",""))
		return ack.get("ok",false) and ack.get("durable_reservation",false) and not jid.is_empty() and jid!=prior_id and (active.get("job_id")==jid or (result.get("id")==jid and result.get("durable",false) and result.get("kind")==kind)),"actual durable short combat reservation ACK plus matching active/settled canonical ID",30000):return false
	var ack:Dictionary=state()["last_ack"]
	return check(local_empty(),"no guest local world or reward") and mark(name,{"job_id":ack["job_id"],"actor_id":actor_id,"request_seq":ack["request_seq"]})

func run_host_restart()->void:
	if not await await_mark("v2_restart_expected"):stop();return
	var e:=read_mark("v2_restart_expected");var id:String=str(e.get("identity",{}).get("id",""))
	if not await open_host(false):stop();return
	var disk:=host_disk();var a:=account(disk,id)
	if not check(game.world_nonce==e.get("nonce") and identity(game.get_actor(id))==e.get("identity") and identity(saved_actor(disk,id))==e.get("identity") and a==e.get("account") and peers(disk).size()==1 and game.npcs.size()==1000 and str(state().get("invite_code","")).sha256_text()!=e.get("old_code_hash") and e.get("solo_unwritten",false) and S.job(game,str(e.get("rest_job",{}).get("id","")))==e.get("rest_job"),"new host OS process loaded exact world/account/actor/receipt AND active rest job, fresh invitation"):stop();return
	var now:int=S.now_ms(game);var seq:int=int(game.activity_data["seq"]);var rng_state:int=game.rng.state
	if not mark("v2_reopened",{"code":state()["invite_code"],"world":state()["world"]}) or not await await_mark("v2_wrong_token"):stop();return
	if not check(not state().get("connected",false) and account(host_disk(),id)==a and peers(host_disk()).size()==1 and S.now_ms(game)==now and int(game.activity_data["seq"])==seq and game.rng.state==rng_state,"actual wrong personal token no second actor, job, reward or world advancement"):stop();return
	if not mark("v2_wrong_token_checked",{}) or not await await_mark("v2_reconnected"):stop();return
	if not check(state().get("connected",false) and state().get("guest_actor",{}).get("id")==id and game.coop_controls_actor(id) and canonical(state()["last_receipt"])==canonical(e["old_receipt"]) and state()["last_receipt"].get("result")==e["old_receipt"].get("result") and account(host_disk(),id)==a,"same durable hero and prior real receipt after actual host restart/reconnect"):stop();return
	if not mark("v2_reconnect_checked",{"receipt":state()["last_receipt"],"actor":state()["guest_actor"],"world":state()["world"]}):stop();return
	if not await await_mark("v2_reconnected_receipt_checked"):stop();return
	var rest_id:String=str(e.get("rest_job",{}).get("id",""))
	if not host_speed(20) or not await host_confirm(rest_id,id,"rest","v2_rest_done"):stop();return
	if not await await_mark("v2_rest_confirmed"):stop();return
	if not await host_speed_press(3,"actual host shared x3 after restored rest"):stop();return
	if not mark("v2_tower_x3",{"now_ms":S.now_ms(game)}) or not await await_mark("v2_tower_reserved"):stop();return
	var m:=read_mark("v2_tower_reserved")
	var tid:String=str(m.get("job_id",""));var tower_live:Dictionary=S.job(game,tid)
	if not tower_live.is_empty():
		if not v5_pending(m,"tower",id):stop();return
	else:
		var rr:Dictionary=ring_row(tid,host_disk().get("activity_data",{}).get("receipts",[]));var rr_account:=account(host_disk(),id)
		if not check(not rr.is_empty() and rr.get("kind")=="tower" and canonical(rr_account.get("receipt",{}))==rr and rr_account.get("receipt",{}).get("request_seq")==m.get("request_seq") and rr_account.get("receipt",{}).get("actor_id")==id,"short tower already genuinely settled and account/canonical ring matches actual ACK"):stop();return
	if not check(int(game.time_scale)==3,"actual peer enters tower at host x3 without stopping/resetting host clock") or not await host_confirm(tid,id,"tower","v2_tower_done"):stop();return
	if not await await_mark("v2_guest_finished"):stop();return
	var final_disk:=host_disk()
	check(account_shape(account(final_disk,id),id) and peers(final_disk).size()==1 and canonical(account(final_disk,id)["receipt"])!=canonical(e["old_receipt"]) and ring_row(str(e["old_receipt"]["id"]),final_disk.get("activity_data",{}).get("receipts",[]))==canonical(e["old_receipt"]),"new actual receipt after reconnect; prior result not paid/reissued, same account")
	session.disconnect_session()
	stop()

func run_guest()->void:
	if not await await_mark("v2_host_ready"):stop();return
	var ready:=read_mark("v2_host_ready");var code:String=str(ready["code"]);var wrong:String="0".repeat(32) if code!="0".repeat(32) else "f".repeat(32)
	if not await press("join_form") or not fill("join_address","127.0.0.1") or not fill("port",str(port)) or not fill("code",wrong) or not await press("join_start"):stop();return
	if not await wait_for(func():return state().get("mode")=="choose" and not state().get("connected",false),"real invalid invitation rejected before registration",15000):stop();return
	if not check(local_empty() and token_pair(state()).is_empty() and state().get("actor",{}).is_empty(),"wrong invitation creates no local/guest identity"):stop();return
	if not mark("v2_wrong_code",{}) or not await await_mark("v2_wrong_code_checked") or not await wait_for(func():return control(ui,"coop_field","code")!=null,"real join form after refusal"):stop();return
	if not fill("code",code) or not await press("join_start"):stop();return
	if not await wait_for(func():return state().get("mode")=="registering" and control(ui,"coop_field","guest_nick")!=null,"real host registration UI after authenticated hello"):stop();return
	if not check(state().get("needs_character",false) and state().get("actor",{}).is_empty() and not state().get("world_ready",false) and not token_pair(state()).get("confirmed",false) and local_empty() and not ui.shell.is_visible_in_tree(),"before durable creation no assigned actor, no fake world, no local save"):stop();return
	var opt:=control(ui,"coop_guest_mode",true) as OptionButton
	var expected:Array=[]
	for key in ui.MODE_NAMES:
		if key in game.get_script().get_script_constant_map().get("MODES",[]):expected.append(str(ui.MODE_NAMES[key]))
	var shown:Array=[]
	if is_instance_valid(opt):
		for index in opt.item_count:shown.append(opt.get_item_text(index))
	if not check(not expected.is_empty() and shown==expected and opt.selected==0 and expected[0]==str(ui.MODE_NAMES["f2p"]),"actual registration offers same complete virtual budget choices and F2P default"):stop();return
	if not fill("guest_nick","QA Host") or not await press("guest_create"):stop();return
	if not await wait_for(actual_register_error,"actual host rejected duplicate nickname; no successful character",15000):stop();return
	if not check(state().get("actor",{}).is_empty() and not token_pair(state()).get("confirmed",false) and local_empty(),"rejected registration no confirmed identity or local world"):stop();return
	if not mark("v2_duplicate_nick",{}) or not await await_mark("v2_duplicate_checked"):stop();return
	if not fill("guest_nick","QA Guest Mage") or not await press("guest_class_mage") or not await press("avatar_next") or not await press("avatar_next"):stop();return
	var avatar_label:=control(ui,"coop_guest_avatar",true) as Label
	var class_button:=control(ui,"coop_control","guest_class_mage") as Button
	if not check(is_instance_valid(avatar_label) and avatar_label.text.contains("3 / 6") and is_instance_valid(class_button) and class_button.button_pressed,"actual class/third portrait appearance chosen; preview not a created actor"):stop();return
	if not await press("guest_create"):stop();return
	if not await wait_for(func():return state().get("mode")=="guest" and state().get("world_ready",false) and not state().get("actor",{}).is_empty() and valid_pair(token_pair(state()),str(state().get("actor_id",""))),"actual durable custom guest welcome and own credential",30000):stop();return
	var s:=state();var id:String=str(s["actor_id"]);var cred:=token_pair(s);var token:String=str(cred["reconnect_token"])
	if not await wait_for(func():
		var label:=control(ui,"coop_actor",true) as Label
		return is_instance_valid(label) and label.text.contains(id),"actual custom hero visible after confirmed welcome"):stop();return
	if not check(id.begins_with("peer_") and id.length()==37 and s["actor"].get("id")==id and s["actor"].get("nick")=="QA Guest Mage" and s["actor"].get("class_id")=="mage" and s["actor"].get("avatar")==2 and s["actor"].get("budget_mode")=="f2p" and int(s["world"].get("actor_count",-1))==1002 and s.get("invite_code","")=="" and not contains_secret_label(ui,token) and local_empty(),"actual chosen distinct custom actor, actual mode/avatar, user credential not rendered, no local world/save"):stop();return
	var portrait:=control(ui,"coop_actual_hero_portrait",true) as TextureRect
	if not check(is_instance_valid(portrait) and portrait.texture!=null,"actual selected approved hero portrait displayed"):stop();return
	if not check(not session.call("submit","set_speed",{"mult":20}).get("ok",false) and not session.call("host_set_speed",3).get("ok",false) and int(state()["world"]["speed"])==0,"guest cannot set shared world speed"):stop();return
	if not mark("v2_registered",{"actor_id":id,"identity":identity(s["actor"]),"token_hash":salt_hash(str(ready["nonce"]),token)}) or not await await_mark("v2_registration_checked") or not await guest_reserve("dungeon","dungeon",id,"v2_dungeon_reserved"):stop();return
	if not await await_mark("v2_x3"):stop();return
	var start:int=int(read_mark("v2_x3").get("now_ms",-1))
	if not await wait_for(func():
		var w:Dictionary=state().get("world",{})
		var st:=state();var active:Dictionary=st.get("activity",{}).get("active",{});var done:Dictionary=st.get("last_receipt",{});var job_id:String=str(read_mark("v2_x3").get("job_id",""))
		return int(w.get("speed",-1))==3 and int(w.get("now_ms",-1))>start and (active.get("job_id")==job_id or (done.get("id")==job_id and done.get("durable",false) and done.get("kind")=="dungeon")),"guest real advancing host x3 clock with exact reserved dungeon or its already durable natural result",10000):stop();return
	if not mark("v2_guest_saw_x3",{}) or not await guest_confirm("v2_dungeon_done",id,"dungeon"):stop();return
	first_receipt=state()["last_receipt"].duplicate(true)
	if not mark("v2_guest_first_confirmed",{}) or not await guest_reserve("rest5","rest",id,"v2_rest_reserved",str(first_receipt["id"])) or not await await_mark("v2_rest_x3"):stop();return
	var rest_clock:=read_mark("v2_rest_x3")
	if not await wait_for(func():
		var st:=state();var world:Dictionary=st.get("world",{})
		return int(world.get("speed",-1))==3 and int(world.get("now_ms",-1))>int(rest_clock.get("now_ms",-1)) and st.get("activity",{}).get("active",{}).get("job_id")==rest_clock.get("job_id"),"guest actual x3 advances its genuine long rest while host is free to battle",15000):stop();return
	if not mark("v2_guest_rest_x3",{}) or not await wait_for(func():return state().get("mode")=="choose" and not state().get("connected",false),"actual host process disconnect",30000):stop();return
	if not check(token_pair(state())==cred and local_empty(),"same local private account credential survives host loss, no local simulation"):stop();return
	if not await await_mark("v2_reopened",60000):stop();return
	var again:=read_mark("v2_reopened");var fresh_code:String=str(again["code"])
	if not await wait_for(func():return control(ui,"coop_field","account_id")!=null and control(ui,"coop_field","reconnect_token")!=null,"real reconnect form after host exit"):stop();return
	var secret_field:=control(ui,"coop_field","reconnect_token") as LineEdit
	if not check(is_instance_valid(secret_field) and secret_field.secret and secret_field.text==token,"actual local remembered secret masked in reconnect form"):stop();return
	var bad_token:String="0".repeat(32) if token!="0".repeat(32) else "f".repeat(32)
	if not fill("code",fresh_code) or not fill("account_id",id) or not fill("reconnect_token",bad_token) or not await press("join_start"):stop();return
	if not await wait_for(func():return state().get("mode")=="choose" and not state().get("connected",false),"actual wrong personal token rejected by restarted host",15000):stop();return
	if not check(token_pair(state())==cred and state().get("actor",{}).is_empty() and local_empty(),"wrong reconnect never binds another actor or rotates owned credential"):stop();return
	if not mark("v2_wrong_token",{}) or not await await_mark("v2_wrong_token_checked") or not await wait_for(func():return control(ui,"coop_field","account_id")!=null,"real retry form"):stop();return
	if not fill("code",fresh_code) or not fill("account_id",id) or not fill("reconnect_token",token) or not await press("join_start"):stop();return
	if not await wait_for(func():return state().get("mode")=="guest" and state().get("actor_id")==id and state().get("last_receipt",{}).get("id")==first_receipt.get("id") and state().get("world_ready",false),"actual account authentication restores original persisted guest on new host process",30000):stop();return
	if not check(token_pair(state())==cred and canonical(state()["last_receipt"])==canonical(first_receipt) and state()["last_receipt"].get("result")==first_receipt.get("result") and identity(state()["actor"])==identity(s["actor"]) and local_empty(),"same identity/receipt and credential; no new registration or local grant"):stop();return
	if not mark("v2_reconnected",{}) or not await guest_confirm("v2_reconnect_checked",id,"dungeon"):stop();return
	if not check(state().get("activity",{}).get("active",{}).get("job_id")==read_mark("v2_rest_reserved").get("job_id"),"same actual in-flight guest rest restored after host restart"):stop();return
	if not mark("v2_reconnected_receipt_checked",{}) or not await guest_confirm("v2_rest_done",id,"rest"):stop();return
	var prior_rest:String=str(state()["last_receipt"]["id"])
	if not mark("v2_rest_confirmed",{}) or not await await_mark("v2_tower_x3") or not await wait_for(func():return int(state().get("world",{}).get("speed",-1))==3,"guest sees host x3 before tower entry"):stop();return
	if not await guest_reserve_short("tower","tower",id,"v2_tower_reserved",prior_rest) or not await guest_confirm("v2_tower_done",id,"tower"):stop();return
	if not mark("v2_guest_finished",{}):stop();return
	stop()

func _run()->void:
	Engine.max_fps=60;root.size=Vector2i(1920,1080)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--role="):role=arg.trim_prefix("--role=")
		if arg.begins_with("--sync-dir="):sync_dir=arg.trim_prefix("--sync-dir=")
		if arg.begins_with("--port="):port=int(arg.trim_prefix("--port="))
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var expected:String=OS.get_environment("C04_COOP_QA_XDG").simplify_path()
	var user_root:String=ProjectSettings.globalize_path("user://").simplify_path()
	if not check(role in ["solo","host","guest","host_restart"] and expected.is_absolute_path() and expected==xdg and user_root.begins_with(expected.trim_suffix("/")+"/") and sync_dir.is_absolute_path() and DirAccess.dir_exists_absolute(sync_dir) and "--coop-test-mode" in OS.get_cmdline_user_args(),"explicit isolated synthetic v5/solo profile, external runner restart on same host profile only"):stop();return
	session=root.get_node_or_null("CoopSession");game=root.get_node_or_null("Game")
	if not check(session!=null and game!=null and session.has_method("create_guest_character") and state().get("mode")=="choose" and game.player.is_empty(),"actual StageA core and menu, no local world before mode choice"):stop();return
	if not check(change_scene_to_file("res://scenes/main.tscn")==OK,"actual project Main scene entrypoint"):stop();return
	if not await wait_for(func():return current_scene!=null and control(current_scene,"coop_control","solo")!=null,"actual Main chooser loaded"):stop();return
	ui=current_scene as Control
	match role:
		"solo":await run_solo()
		"host":await run_host()
		"host_restart":await run_host_restart()
		"guest":await run_guest()
