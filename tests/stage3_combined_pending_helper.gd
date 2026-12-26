extends RefCounted
## QA-only combined Stage3 custody gate. Called by predeclared actual
## Stage2 durable fixture only AFTER its known NPC-only raid is computed.
## Real private direct battle-report question fails actual writer, older actual async commit
## races a later genuine positive NPC award, newest retry persists both.
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Guild=preload("res://scripts/guilds.gd")
const Experience=preload("res://scripts/tactics_experience.gd")
const TimedEconomy=preload("res://scripts/economy_timing.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Report=preload("res://scripts/battle_report.gd")
const Dialogue=preload("res://scripts/world_dialogue.gd")
static func _check(report:Dictionary,ok:bool,msg:String)->bool:
	report["checks"]+=1
	if not ok:report["failures"]+=1;push_error("FAIL "+msg)
	return ok
static func _text(node:Node,needle:String)->bool:
	if (node is Label or node is RichTextLabel or node is Button) and str(node.text).contains(needle):return true
	for c in node.get_children():
		if _text(c,needle):return true
	return false
static func _rows(data:Dictionary,id:String)->Array:
	return data.get("receipts",[]).filter(func(r):return r.get("id")==id)
static func _actor_saved(disk:Dictionary,id:String)->Dictionary:
	for a in disk.get("npcs",[]):
		if a.get("id")==id:return a
	return {}
static func _step(game,ms:int)->bool:return bool(game.activity_process_due_until(ms).get("ok",false))
static func _guild_saved(disk:Dictionary,id:String)->Dictionary:
	for g in disk.get("guilds",[]):
		if g.get("id")==id:return g
	return {}
static func _attendance(game,home:Dictionary)->Dictionary:
	var rows:Dictionary={}
	for aid in home.get("members",[]):
		var a:Dictionary=game.get_actor(str(aid))
		rows[aid]={"guild_id":a.get("guild_id"),"guild_rank":a.get("guild_rank"),"guild_joined_at":a.get("guild_joined_at"),"last_guild_rsvp_decision":a.get("last_guild_rsvp_decision"),"attendance_override":a.get("attendance_override",{}).duplicate(true)}
	return rows
static func run(game,tree:SceneTree,job:Dictionary,issuer_id:String,expected_xp:int)->Dictionary:
	var r:Dictionary={"checks":0,"failures":0,"ok":false}
	var npc_id:String=job["id"];var npc_due:int=job["end_ms"]
	if not _check(r,expected_xp>0 and job.get("status")=="timed" and job.get("context",{}).get("tactic_plan",{}).get("authorization",{}).get("source")=="npc_leader" and not "player" in job["real_ids"] and Scheduler.job(game,npc_id)==job,"predeclared genuine NPC-only positive qualification/computed job; no seed hunt"):return r
	if not _check(r,game.save_enabled and not game.is_processing() and not game.offline_catchup_active and game._activity_clock_error.is_empty() and game._save_generation==game._save_committed_generation and game._activity_unsaved.is_empty() and game._autosave_thread==null and not game.activity_busy("player") and npc_due>Scheduler.now_ms(game)+1000,"actual isolated clean writer and later NPC boundary"):return r
	var before_probe:String=Worker.digest(game._capture_save_state(0.0))
	var due:Array=Scheduler.due_jobs(game,npc_due)
	var market:int=TimedEconomy.next_passive_ms(game)
	if not _check(r,not before_probe.is_empty() and Worker.digest(game._capture_save_state(0.0))==before_probe and due.size()==1 and due[0]["job_id"]==npc_id and (market<0 or market>npc_due),"no unrelated scheduler/market completion before known NPC award"):return r
	var home:Dictionary=Guild.guild_of(game,game.player)
	if not _check(r,not home.is_empty() and home.get("leader_id")=="player" and home.get("id")!=job["context"].get("guild_id"),"actual separate player-led home guild source"):return r
	# The original exact 0a6e fixture stopped at a lawful NPC calendar
	# readiness prerequisite, before fault injection. No reroll and no forced
	# work/availability/role changes: use the already actual, durable prior
	# war report #11 and its predeclared active same-home commander instead.
	var target:String="npc_530";var source_id:String="activity_job:11"
	var target_actor:Dictionary=game.get_actor(target)
	var plan:Dictionary=home.get("activity_plan",{}).duplicate(true)
	var source_probe:String=Worker.digest(game._capture_save_state(0.0))
	var found:Dictionary=Report.report_for_receipt(game.battle_report_archive(),source_id)
	if not _check(r,npc_id=="activity_job:12" and not target_actor.is_empty() and target in home["members"] and target_actor.get("guild_id")==home["id"] and float(target_actor.get("guild_joined_at",-1.0))>=0.0 and bool(target_actor.get("online",false)) and not game.activity_busy(target) and found.get("ok",false),"fixed actual prior #11 report and available same-home npc_530; no actor forcing"):return r
	var report:Dictionary=found["report"]
	var active:Array=report["aggregate"]["actors"].filter(func(a):return a.get("role")=="active").map(func(a):return a["id"])
	var source_rows:Array=_rows(game.activity_data,source_id)
	if not _check(r,report.get("kind")=="guild_war" and not report["aggregate"]["forfeit"] and "player" in active and target in active and source_rows.size()==1 and report.get("source_digest")==source_rows[0].get("digest") and report.get("end_ms")==source_rows[0].get("end_ms") and Scheduler.job(game,npc_id)==job,"actual confirmed prior battle source and same frozen later NPC-only positive"):return r
	var preview:Dictionary=game.contextual_dialogue_preview(target,"review_battle",source_id,"direct")
	if not _check(r,preview.get("ok",false) and preview["context"].get("adapter")=="world_dialogue_v1" and preview["context"].get("intent",{}).get("source_id")==source_id and preview["context"]["intent"]["audience"]=={"kind":"direct","guild_id":"","members":[target,"player"]} and not source_probe.is_empty() and Worker.digest(game._capture_save_state(0.0))==source_probe,"actual lawful private direct report preview, exact audience, read-only canonical state"):return r
	var player_before:Dictionary={"gold":game.player.get("gold"),"xp":game.player.get("xp"),"inventory":game.player["inventory"].duplicate(true),"equipment":game.player["equipment"].duplicate(true)}
	var provenance_before:Dictionary=game._provenance.archive_for_save().duplicate(true)
	var visible_before:Array=game.dialogue_messages().duplicate(true)
	var role_before:Dictionary=home.get("tactics_appointment",{}).duplicate(true)
	var attendance_before:Dictionary=_attendance(game,home)
	var team_before:Dictionary=game.team_arena_data.duplicate(true)
	var holder_before:Dictionary=Experience.view(game.get_actor(issuer_id))
	# Actual existing UI scene and direct chat route (headless Control proof,
	# not a new screenshot or simulated pointer claim).
	tree.root.size=Vector2i(1920,1080)
	var shell:Control=load("res://scenes/main.tscn").instantiate();tree.root.add_child(shell)
	for _i in 5:await tree.process_frame
	shell._close_modal();shell._go("chat");shell.chat_ui._switch("Личное")
	for _i in 3:await tree.process_frame
	if not _check(r,shell.current_tab=="chat" and shell.chat_ui.channel=="Личное" and not game.activity_busy("player") and Scheduler.job(game,npc_id)==job,"actual direct chat open before typed reservation"):shell.queue_free();return r
	var outcomes:Array=[];var battles:Array=[]
	var on_activity:=func(outcome):outcomes.append(outcome.duplicate(true))
	var on_battle:=func(result):battles.append(result.duplicate(true))
	game.activity_completed.connect(on_activity);game.battle_started.connect(on_battle)
	var ticket:Dictionary=game.contextual_dialogue(target,"review_battle",source_id,"direct",preview["context"])
	if not _check(r,ticket.get("ok",false) and ticket.get("pending",false),"actual typed one-second reservation written before failure"):return r
	var typed_id:String=ticket["job_id"];var typed_job:Dictionary=Scheduler.job(game,typed_id)
	if not _check(r,typed_job.get("duration_ms")==1000 and int(typed_job["end_ms"])<npc_due and Scheduler.job(game,npc_id)==job,"actual typed boundary strictly before frozen NPC completion"):return r
	var path:String=game._save_absolute();var original_hash:String=FileAccess.get_sha256(path)
	var base:Variant=game._read_save_data(path)
	before_probe=Worker.digest(game._capture_save_state(0.0))
	var due_pair:Array=Scheduler.due_jobs(game,npc_due)
	market=TimedEconomy.next_passive_ms(game)
	if not _check(r,base is Dictionary and base["activity_data"]["jobs"].get(typed_id)==typed_job and base["activity_data"]["jobs"].get(npc_id)==job and base["provenance"]==provenance_before and not before_probe.is_empty() and Worker.digest(game._capture_save_state(0.0))==before_probe and due_pair.size()==2 and due_pair[0]["job_id"]==typed_id and due_pair[1]["job_id"]==npc_id and (market<0 or market>npc_due),"actual durable reserved typed/NPC pair, preflight is read-only and no unrelated due"):return r
	var g:int=game._save_generation;var committed:int=game._save_committed_generation
	var fault:=path+".sync_%s_%d.tmp"%[game._save_lease.token,g+1]
	if not _check(r,not original_hash.is_empty() and g==committed and game._autosave_thread==null and not DirAccess.dir_exists_absolute(fault) and not FileAccess.file_exists(fault) and DirAccess.make_dir_absolute(fault)==OK,"actual one isolated writer fault directory, never original save"):return r
	var typed_done:bool=_step(game,int(typed_job["end_ms"]))
	var removed:bool=DirAccess.remove_absolute(fault)==OK
	if not _check(r,removed and typed_done and game._save_generation==g+1 and game._save_committed_generation==committed and FileAccess.get_sha256(path)==original_hash,"actual sync write fails after lawful typed settlement, durable old reservation untouched"):return r
	if not _check(r,Scheduler.job(game,typed_id).is_empty() and _rows(game.activity_data,typed_id).size()==1 and _rows(game.activity_data,typed_id)[0].size()==5 and game._activity_unsaved.get("generation")==g+2 and game._activity_unsaved.get("presentations",[]).size()==1 and outcomes.is_empty() and battles.is_empty(),"one canonical typed receipt in memory, one human outcome buffered, no false presentation"):return r
	var typed_state:Dictionary=game._provenance.archive_for_save().duplicate(true)
	var entries:Array=typed_state["dialogue"]["entries"]
	if not _check(r,entries.size()==provenance_before["dialogue"]["entries"].size()+1 and entries[-1]["proof"]["receipt"]==typed_id and entries[-1]["outcome"]=="accepted" and game.dialogue_messages()==visible_before,"actual accepted typed observer in live state, not yet physically confirmed/readable"):return r
	var reply:String=str(entries[-1]["message"]["reply"])
	shell._refresh_live();shell.chat_ui.refresh(true)
	if not _check(r,not reply.is_empty() and not _text(shell,reply),"actual direct chat does not render uncommitted reply"):return r
	if not _check(r,game.request_save() and game._autosave_thread!=null and game._autosave_generation==g+2 and game._autosave_provenance_snapshot==typed_state,"actual older async snapshot frozen with typed receipt and later NPC still timed"):return r
	if not _check(r,Scheduler.job(game,npc_id)==job and _step(game,npc_due),"complete exact later precomputed genuine NPC award while older async remains unpolled"):return r
	var holder:Dictionary=Experience.view(game.get_actor(issuer_id))
	var npc_rows:Array=_rows(game.activity_data,npc_id)
	if not _check(r,int(holder["xp"])-int(holder_before["xp"])==expected_xp and expected_xp>0 and npc_rows.size()==1 and npc_rows[0].size()==6 and npc_rows[0].get("digest")==job["digest"] and npc_rows[0].get("tactics",{}).get("xp")==expected_xp and holder["recent"].back().get("id")==npc_id,"actual later positive NPC portfolio and exact optional canonical receipt once"):return r
	var award:Dictionary=holder["recent"].back();var issuer_guild:Dictionary=Guild.guild_of(game,game.get_actor(issuer_id));var record:Dictionary=issuer_guild.get("last_raid",{})
	var summary:Dictionary=record.get("tactic_command",{});var ring:Dictionary=npc_rows[0]["tactics"];var npc_plan:Dictionary=job["context"]["tactic_plan"]
	if not _check(r,ring.size()==8 and summary.size()==11 and summary.get("receipt_id")==npc_id and summary.get("result_digest")==job["digest"] and award.get("result_digest")==job["digest"] and award.get("issuer_id")==issuer_id and award.get("seal")==npc_plan["seal"] and record.get("tactics_receipt")==award and Experience.valid_receipt_links([game.player]+game.npcs,game.activity_data),"actual guild summary, actor award and canonical receipt custody exact"):return r
	for key in ["issuer_id","seal","source","xp","target_key","executed_count","reason","ended_by"]:
		if not _check(r,ring.get(key)==summary.get(key),"actual NPC ring/summary field "+key):return r
	for key in ["issuer_id","seal","source","xp","target_key"]:
		if not _check(r,ring.get(key)==award.get(key),"actual NPC ring/award field "+key):return r
	if not _check(r,game._save_generation==g+2 and game._activity_unsaved.get("generation")==g+3 and game._activity_unsaved.get("presentations",[]).size()==1 and outcomes.is_empty() and battles.is_empty() and FileAccess.get_sha256(path)==original_hash,"new pending threshold raised beyond in-flight older snapshot, no duplicate forced save or fake NPC/human presentation"):return r
	check_custody(r,game,player_before,plan,role_before,attendance_before,team_before,typed_state)
	# Older actual worker may commit its own physically valid snapshot. It
	# cannot clear the *newer* pending threshold or emit completion. Raw typed
	# read may now reflect physically durable older state; UI must stay frozen.
	game._drain_autosave(true)
	var stale_hash:String=FileAccess.get_sha256(path);var stale:Variant=game._read_save_data(path)
	if not _check(r,stale is Dictionary and stale_hash!=original_hash and game._save_committed_generation==g+2 and game._activity_unsaved.get("generation")==g+3 and outcomes.is_empty() and battles.is_empty(),"actual older async commit cannot clear newer durable barrier or emit typed outcome"):return r
	if not _check(r,stale["provenance"]==typed_state and _rows(stale["activity_data"],typed_id).size()==1 and _rows(stale["activity_data"],npc_id).is_empty() and stale["activity_data"]["jobs"].get(npc_id)==job,"physically valid older snapshot has typed receipt but NPC still timed, not invented latest state"):return r
	var physically_visible:Array=game.dialogue_messages().filter(func(msg):return msg.get("dialogue_receipt")==typed_id)
	if not _check(r,physically_visible.size()==2 and physically_visible[0].get("channel")=="Личное" and physically_visible[1].get("channel")=="Личное" and physically_visible[1].get("actor_id")==target and physically_visible[1].get("text")==reply,"raw current authorized read reflects only the actual physically committed older typed pair"):return r
	shell._refresh_live();shell.chat_ui.refresh(true);shell._render_center(true)
	if not _check(r,not _text(shell,reply) and outcomes.is_empty(),"actual UI pending barrier does not render older-confirmed typed reply before newest write"):return r
	var stale_copy:=path+".qa_stale_%d.tmp"%OS.get_process_id()
	if not _check(r,not FileAccess.file_exists(stale_copy) and DirAccess.copy_absolute(path,stale_copy)==OK,"copy only actual old committed QA blob for stale-generation test"):return r
	if not _check(r,game.save_game() and game._save_generation==g+3 and game._save_committed_generation==g+3 and game._activity_unsaved.is_empty(),"single newest actual verified sync retry succeeds"):return r
	var final_hash:String=FileAccess.get_sha256(path);var final:Variant=game._read_save_data(path)
	if not _check(r,final is Dictionary and final_hash!=stale_hash and outcomes.size()==1 and outcomes[0].get("job_id")==typed_id and outcomes[0].get("durable",false) and outcomes[0].get("result",{}).get("ok",false) and battles.is_empty(),"exact one durable typed human outcome, no NPC battle signal"):return r
	if not _check(r,final["provenance"]==typed_state and _rows(final["activity_data"],typed_id)==_rows(game.activity_data,typed_id) and _rows(final["activity_data"],npc_id)==npc_rows and not final["activity_data"]["jobs"].has(npc_id) and not final["activity_data"]["jobs"].has(typed_id) and _actor_saved(final,issuer_id).get("tactics_experience")==game.get_actor(issuer_id).get("tactics_experience") and _guild_saved(final,issuer_guild["id"]).get("last_raid",{}).get("tactic_command")==summary and _guild_saved(final,issuer_guild["id"]).get("last_raid",{}).get("tactics_receipt")==award,"newest durable actual typed observer and later positive portfolio both persisted once"):return r
	shell._refresh_live();shell.chat_ui.refresh(true);shell._render_center(true)
	for _i in 3:await tree.process_frame
	_check(r,_text(shell,reply) and game.dialogue_messages().filter(func(msg):return msg.get("dialogue_receipt")==typed_id).size()==2 and Dialogue.visible(game,typed_state["dialogue"],target).any(func(msg):return msg.get("receipt")==typed_id) and not Dialogue.visible(game,typed_state["dialogue"],issuer_id).any(func(msg):return msg.get("receipt")==typed_id),"actual confirmed direct pair rendered only after newest write; unrelated real NPC not authorized")
	_check(r,not game._commit_save_blob(stale_copy,path,g+2,false,stale_hash,stale["battle_reports"],stale["provenance"]) and not FileAccess.file_exists(stale_copy) and FileAccess.get_sha256(path)==final_hash and game._provenance.archive_for_save()==typed_state,"old generation cannot replace/confirm stale observer after latest commit")
	var live_dialogue:Array=game.dialogue_messages().duplicate(true)
	_check(r,game.load_game(false) and game.dialogue_messages()==live_dialogue and Experience.view(game.get_actor(issuer_id))==holder and _rows(game.activity_data,typed_id).size()==1 and _rows(game.activity_data,npc_id).size()==1,"actual reload retains both canonical outcomes and private audience exactly")
	_check(r,not game.contextual_dialogue(target,"review_battle",source_id,"direct").get("ok",false) and not Scheduler.complete(game,npc_id,func(_packet):return {"ok":false}).get("ok",false) and outcomes.size()==1,"no duplicate typed reply or NPC award/replay after reload")
	game.activity_completed.disconnect(on_activity);game.battle_started.disconnect(on_battle)
	tree.root.remove_child(shell);shell.queue_free();await tree.process_frame
	r["ok"]=r["failures"]==0
	print("STAGE3 COMBINED PENDING QA actual_typed=",typed_id," actual_npc=",npc_id," xp=",expected_xp," failed_gen=",g+1," older_async=",g+2," newest=",g+3," checks=",r["checks"]," failures=",r["failures"])
	return r
static func check_custody(r:Dictionary,game,player_before:Dictionary,plan:Dictionary,role_before:Dictionary,attendance_before:Dictionary,team_before:Dictionary,typed_state:Dictionary)->void:
	var player_after:Dictionary={"gold":game.player.get("gold"),"xp":game.player.get("xp"),"inventory":game.player["inventory"],"equipment":game.player["equipment"]}
	var home:Dictionary=Guild.guild_of(game,game.player)
	_check(r,player_after==player_before and home.get("activity_plan",{})==plan and home.get("tactics_appointment",{})==role_before and _attendance(game,home)==attendance_before and game.team_arena_data==team_before,"typed battle-report question does not grant resources, RSVP, attendance, membership, team state, consent or role; NPC-only award not player reward")
	_check(r,game._provenance.archive_for_save()==typed_state and not game.material_status().get("enabled",true),"NPC-only positive award does not fabricate player origin/material/dialogue")
