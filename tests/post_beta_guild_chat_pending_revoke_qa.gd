extends "res://tests/post_beta_guild_chat_pointer_qa.gd"
## Separate actual failed-save revocation regression. Uses the same real Game,
## canonical planner/typed receipt and production scene helpers, private QA
## profile only. Existing 103/103 normal save/leave/rejoin case stays independent.
var leave_presentations:Array=[]
func _run()->void:
	label="pending_private_revocation"
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	var good:String="user://post_beta_guild_pending_revoke_%d.save"%OS.get_process_id()
	var fail_path:String="user://missing_guild_privacy_parent_%d/unwritten.save"%OS.get_process_id()
	game.save_path=good
	if not check(not FileAccess.file_exists(fail_path) and not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(fail_path.get_base_dir())),"fresh intentionally unavailable synthetic destination"):quit(1);return
	if not check(game.create_character("QA отказ записи",0,"warrior","QA гильдия","f2p",809217).get("ok",false) and game.npcs.size()==1000,"actual synthetic 1000 NPC world"):quit(1);return
	game.set_speed(0)
	var pools:Array=[]
	for g in game.guilds:
		if bool(g.get("open",false)) and int(g.get("min_level",1))<=int(game.player["level"]) and G.capacity(g)>=4 and g["members"].size()<G.capacity(g):pools.append(g)
		if pools.size()==2:break
	if not check(pools.size()==2,"two actual open guilds for real plan"):quit(1);return
	var own:Dictionary=pools[0];var rival:Dictionary=pools[1];var gid:String=own["id"]
	if not _populate(own) or not _populate(rival):quit(1);return
	var speaker_id:String=own["members"][1]
	game.save_enabled=true
	if not _settle(game.guild_apply(gid)) or not _advance(S.now_ms(game)+12000):quit(1);return
	var initial_tenure:float=float(game.player["guild_joined_at"])
	var ordinary:Dictionary=_row(own,speaker_id)
	if ordinary.is_empty():quit(1);return
	var manager:Dictionary=G._npc_manager(game,own)
	own["next_plan_at"]=game.time_min;own["next_war_at"]=game.time_min;rival["next_war_at"]=game.time_min
	if not check(not manager.is_empty() and (G._plan_valid(own,game.time_min) or G._schedule_plan(game,own,manager)),"actual planned source produced by Guild planner"):quit(1);return
	var plan:Dictionary=own["activity_plan"].duplicate(true)
	var ticket:Dictionary=game.contextual_dialogue(speaker_id,"ask_guild_plan",plan["id"],"guild")
	if not _settle(ticket):quit(1);return
	var typed_id:String=ticket["job_id"];var typed:Array=game.dialogue_messages()
	if not check(typed.size()==2 and typed[1]["dialogue_receipt"]==typed_id and typed[1]["channel"]=="Гильдия" and game.activity_data["receipts"].back()["id"]==typed_id and game.load_game(false) and game.dialogue_messages()==typed,"actual prior durable typed private receipt restored"):quit(1);return
	var typed_text:String=typed[1]["text"]
	# Real already-legal ordinary source, exact unchanged float cooldown, no
	# forcing actor availability or synthesizing any chat history rows.
	for i in 7:
		if not _advance(S.now_ms(game)+16000):quit(1);return
		if not _settle(game.chat_reply("build",speaker_id,"Гильдия",ordinary)):quit(1);return
	root.size=Vector2i(1920,1080);ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(5);ui._close_modal()
	if not await press(ui.nav_buttons.get("chat"),"actual full chat") or not await press(find_button(ui.center,"Гильдия"),"actual guild channel") or not await press(find_button(ui.center,"Старые ›"),"actual older private page") or not await press(_row_button(ui.center,typed_text),"select actual old typed row"):quit(1);return
	check(ui.chat_ui.history_page>0 and ui.chat_ui.selected_context==typed[1] and contains_text(ui.center,typed_text),"actual previous private context displayed on older full page")
	game.activity_completed.connect(func(outcome):leave_presentations.append({"id":outcome.get("job_id"),"durable":outcome.get("durable",false),"ok":outcome.get("result",{}).get("ok",false)}))
	var leave:Dictionary=game.guild_leave()
	if not check(leave.get("ok",false) and leave.get("pending",false),"actual canonical leave reservation persisted before failure"):quit(1);return
	var leave_id:String=leave["job_id"];var leave_job:Dictionary=S.job(game,leave_id)
	var saved_before:String=FileAccess.get_sha256(good);var receipts_before:int=game.activity_data["receipts"].size()
	if not check(leave_job.get("kind")=="guild_leave" and not saved_before.is_empty() and game.player["guild_id"]==gid,"real pending leave job and unchanged current guild before settlement"):quit(1);return
	# Fail only the existing actual completion write, never its original
	# reservation. This is the same isolated destination failure pattern as
	# the existing actual provenance durable settlement regression.
	game.save_path=fail_path
	if not _advance(int(leave_job["end_ms"])):quit(1);return
	check(game.activity_status().get("pending_save",false) and game.player.get("guild_id","")=="" and S.job(game,leave_id).is_empty() and game.activity_data["receipts"].size()==receipts_before+1 and game.activity_data["receipts"].back()["id"]==leave_id,"actual leave settled once, persistence deliberately pending")
	check(FileAccess.get_sha256(good)==saved_before and not FileAccess.file_exists(fail_path) and leave_presentations.is_empty(),"original durable reservation bytes unchanged, no premature completion presentation")
	ui._refresh_live();await frames(3)
	check(game.dialogue_messages().is_empty() and not game.chat_entry_visible(ordinary,"Гильдия"),"actual revoked audience lost immediately even while save pending")
	check(ui.chat_ui.selected_context.is_empty() and ui.chat_ui.selected_target.is_empty() and ui.chat_ui.context_refs.is_empty(),"pending save clears cached selected private row/target/source map")
	check(not contains_text(ui.center,typed_text) and not contains_text(ui.center,ordinary["text"]) and contains_text(ui.center,"Личные сообщения обновятся после сохранения."),"pending freeze redacts older full page, displays only safe placeholder")
	check(not str(ui.chat_ui.rich.text).contains(typed_text) and not str(ui.chat_ui.rich.text).contains(ordinary["text"]) and ui.chat_ui.quick.get_child_count()==0,"pending freeze redacts compact history and quick reply controls")
	check(not game.guild_apply(gid).get("ok",false) and game.activity_data["receipts"].size()==receipts_before+1 and leave_presentations.is_empty(),"new action rejected while same completed leave awaits persistence")
	game.save_path=good
	if not check(game.save_game(),"real retry commits exact settled leave to original isolated path"):quit(1);return
	ui._refresh_live();await frames(3)
	check(not game.activity_status().get("pending_save",false) and FileAccess.get_sha256(good)!=saved_before and leave_presentations.size()==1 and leave_presentations[0]["id"]==leave_id and leave_presentations[0]["durable"] and leave_presentations[0]["ok"] and game.activity_data["receipts"].size()==receipts_before+1,"successful retry confirms exactly one same leave receipt, no duplicate")
	check(not contains_text(ui.center,typed_text) and game.dialogue_messages().is_empty() and not contains_text(ui.center,"Личные сообщения обновятся после сохранения.") and ui.chat_ui.history_page==0,"confirmed retry restores safe current empty history rather than stale pending placeholder")
	if not _settle(game.guild_apply(gid)):quit(1);return
	check(float(game.player["guild_joined_at"])>initial_tenure and game.dialogue_messages().is_empty(),"actual same-guild rejoin after successful retry cannot read older receipt")
	if not await press(ui.nav_buttons.get("city"),"navigate to compact after retry"):quit(1);return
	if not ui.chat_expanded:
		if not await press(ui.chat_toggle,"open actual compact after retry"):quit(1);return
	check(ui.chat_ui.rich.is_visible_in_tree() and not str(ui.chat_ui.rich.text).contains(typed_text) and ui.chat_ui.selected_context.is_empty() and ui.chat_ui._options().is_empty(),"compact after retry/new tenure has no revoked private context")
	check(game.save_game() and game.load_game(false) and game.dialogue_messages().is_empty(),"actual persisted failed-write recovery and rejoin reload preserve privacy")
	game.save_enabled=false
	print("POST_BETA_GUILD_CHAT_PENDING_REVOKE ",checks-failures,"/",checks," checks; pointer dispatches=",clicks," typed_receipt=",typed_id," leave_receipt=",leave_id," failures=",failures)
	quit(failures)
