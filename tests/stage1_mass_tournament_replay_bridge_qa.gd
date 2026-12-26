extends SceneTree
# QA-only cross-feature bridge: genuine immutable recovered legacy7 save,
# explicit synthetic readiness/seeding, one true player-left mass tournament.
# Never set a victory, reward, raw Combat result, receipt or replay by hand.
const B=preload("res://scripts/season_tournament.gd")
const T=preload("res://scripts/season_tournament_adapter.gd")
const Guild=preload("res://scripts/guilds.gd")
const S=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Report=preload("res://scripts/battle_report.gd")
const Custody=preload("res://scripts/game_battle_reports.gd")
const Mode="guild_mass_war"
const LEGACY_SHA="ecb85b324c724a931f4f06ad29235f3630262e8d9a2aed961cbb04f5a1538b2b"
var game:Node
var ui:Control
var checks:=0
var failures:=0
var pointer_clicks:=0
var capture_dir:=""
var battle_signals:Array=[]
var completed_signals:Array=[]
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String,detail:Variant="")->bool:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg+" | "+str(detail))
	return ok
func finish()->void:
	print("STAGE1 MASS TOURNAMENT REPLAY BRIDGE checks=",checks," failures=",failures," pointer_clicks=",pointer_clicks," battle_signals=",battle_signals.size()," durable_completions=",completed_signals.size())
	quit(0 if failures==0 else 1)
func frames(n:int=3)->void:
	for i in n:await process_frame
func step(at:int)->bool:
	var r:Dictionary=game.activity_process_due_until(at)
	return check(r.get("ok",false),"actual exact canonical boundary "+str(at),r.get("error",""))
func readiness(a:Dictionary)->void:
	# Explicit synthetic readiness only, not simulated natural progression.
	a["level"]=maxi(20,int(a["level"]));a["online"]=true;a["energy"]=100.0;a["energy_time"]=game.time_min
	game.activity_data["physiology"].erase(a["id"])
	S.transition_presence(game,str(a["id"]),true)
func actor_ids()->Dictionary:
	var out:Dictionary={"player":true}
	for a in game.npcs:out[a["id"]]=true
	return out
func digest()->String:
	return Worker.digest([game.player,game.npcs,game.guilds,game.parties,game.team_arena_data,game.activity_data,game.season_tournaments,game.season_state,game.rng.state,game.time_min])
func final_row()->Dictionary:
	var c:=T._cycle(game)
	var board:Dictionary=c["modes"][Mode]
	return board["rounds"][0][0] if not board["rounds"].is_empty() else {}
func receipt(id:String)->Array:
	return game.activity_data["receipts"].filter(func(r):return r.get("id")==id)
func find_meta(node:Node,key:String,value:Variant)->Button:
	if node is Button and node.is_visible_in_tree() and node.has_meta(key) and node.get_meta(key)==value:return node
	for child in node.get_children():
		var found:=find_meta(child,key,value)
		if found!=null:return found
	return null
func find_text(node:Node,value:String)->Button:
	if node is Button and node.is_visible_in_tree() and node.text==value:return node
	for child in node.get_children():
		var found:=find_text(child,value)
		if found!=null:return found
	return null
func labels(node:Node)->String:
	var result:String=str(node.text)+"\n" if node is Label or node is Button else ""
	for c in node.get_children():result+=labels(c)
	return result
func click(b:Button,label:String)->bool:
	if not check(is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled,"real enabled control "+label):return false
	ui.center_scroll.ensure_control_visible(b);await frames(2)
	if not check(is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled,"same live Control before first and only pointer "+label):return false
	var rect:Rect2=b.get_global_rect()
	if not check(ui.center_scroll.get_global_rect().encloses(rect),"actual visible pointer target "+label,rect):return false
	var count:=[0]
	b.pressed.connect(func():count[0]+=1,CONNECT_ONE_SHOT)
	var at:Vector2=rect.get_center()
	var movement:=InputEventMouseMotion.new();movement.position=at;movement.global_position=at
	root.push_input(movement,true)
	for down in [true,false]:
		var ev:=InputEventMouseButton.new()
		ev.button_index=MOUSE_BUTTON_LEFT;ev.pressed=down;ev.position=at;ev.global_position=at
		root.push_input(ev,true);await process_frame
	await frames(2)
	if count[0]==1:pointer_clicks+=1
	return check(count[0]==1,"one real GUI pointer; never retry "+label,count[0])
func capture(name:String)->void:
	if capture_dir.is_empty() or DisplayServer.get_name()=="headless":return
	await RenderingServer.frame_post_draw
	var img:=root.get_texture().get_image()
	check(img!=null and not img.is_empty() and img.get_size()==root.size and img.save_png(capture_dir.path_join(name+".png"))==OK,"actual native screenshot "+name)
func _run()->void:
	Engine.max_fps=60
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1
	var old_path:=""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fixture-path="):old_path=arg.trim_prefix("--fixture-path=")
		if arg.begins_with("--capture-dir="):capture_dir=arg.trim_prefix("--capture-dir=")
	if not check(not old_path.is_empty() and FileAccess.get_sha256(old_path)==LEGACY_SHA,"immutable genuine recovered legacy7 QA fixture bytes"):finish();return
	var old:Dictionary=game._read_save_data(old_path)
	if not check(old.get("season_days")==7 and not old.has("season_tournaments") and not old.get("season_state",{}).has("calendar_epoch") and old.get("npcs",[]).size()==1000,"actual old save pre-tournaments"):finish();return
	game.save_enabled=false;game.save_path="user://stage1_mass_replay_bridge_%d.save"%OS.get_process_id()
	var good_path:String=game.save_path
	var absolute:String=ProjectSettings.globalize_path(good_path)
	if not check(DirAccess.copy_absolute(old_path,absolute)==OK,"isolated old QA copy, original never modified"):finish();return
	game.save_enabled=true
	if not check(game.load_game(false),"actual staged legacy load"):finish();return
	check(game.player==old["player"] and game.npcs==old["npcs"] and game.guilds==old["guilds"] and game.rng.state==int(old["rng_state"]),"original durable actor/guild/RNG/gear unchanged on load")
	check(game.season_days==30 and game.season_state["calendar_epoch"]=="legacy7" and int(game.season_state["end"])==7*1440 and game.season_tournaments==B.fresh(),"old epoch closes day7, no fabricated old tournament")
	game.set_speed(0)
	if not step(7*B.DAY_MS):finish();return
	check(game.season_state["calendar_epoch"]=="season30" and int(game.season_state["start"])==7*1440 and int(game.season_state["end"])==37*1440 and game.player["equipment"]==old["player"]["equipment"],"exact separate new epoch, equipment carried")
	# Real human Guild founding through normal Scheduler using old saved gold.
	readiness(game.player)
	if not check(Guild.guild_of(game,game.player).is_empty() and int(game.player.get("gold",0))>=Guild.CREATE_COST,"actual old hero eligible and can afford founding"):finish();return
	var founding:Dictionary=game.guild_create("QA Mass Replay Guild",true)
	if not check(founding.get("ok",false) and founding.has("job_id"),"actual guild founding reservation",founding):finish();return
	if not step(int(S.job(game,str(founding["job_id"]))["end_ms"])):finish();return
	var mine:=Guild.guild_of(game,game.player)
	if not check(not mine.is_empty() and mine.get("leader_id")=="player","actual human guild leader after canonical founding"):finish();return
	var enemy:Dictionary={}
	for g in game.guilds:
		if g["id"]!=mine["id"]:enemy=g;break
	if not check(not enemy.is_empty(),"real rival existing guild"):finish();return
	# QA seed only: exact current actor IDs, levels/energy, seeded ordering.
	# No game outcomes, reward balances or receipts are made/generated here.
	mine["mass_rating"]=1200;enemy["mass_rating"]=1000
	for g in [mine,enemy]:
		g["level"]=9;g["recruit_target"]=32;g["next_mass_war_at"]=0.0
		for a in game.npcs:
			if g["members"].size()>=30:break
			if str(a.get("guild_id","")).is_empty():readiness(a);Guild._join(game,a,g)
		if not check(g["members"].size()==30,"QA readiness on exactly 30 actual persistent IDs"):finish();return
		for a in Guild.members(game,str(g["id"])):readiness(a)
	var mine_id:String=mine["id"];var enemy_id:String=enemy["id"]
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);root.size=Vector2i(1920,1080);await frames()
	game.battle_started.connect(func(r):battle_signals.append(r.duplicate(true)))
	game.activity_completed.connect(func(o):
		if o.get("category")=="combat" and o.get("durable",false) and o.get("action",{}).get("kind")==Mode:completed_signals.append(o.duplicate(true)))
	ui._go("seasons");await frames()
	if not await click(find_meta(ui.center,"season_panel",Mode),"mass tournament tab"):finish();return
	check(labels(ui.center).contains("Не определён") and labels(ui.center).contains("Сетка ещё не сформирована"),"unplayed bracket no invented champion")
	if not await click(find_meta(ui.center,"tournament_register",Mode),"actual player registers guild"):finish();return
	if not check(game.tournament_status(Mode).get("own_registered",false),"actual saved registration after real UI action"):finish();return
	var c:=T._cycle(game)
	if not check(T._register(game,c,game.get_actor(str(enemy["leader_id"])),Mode),"independent eligible rival manager registration"):finish();return
	if not step(B.registration_end(c)):finish();return
	B.advance(c,S.now_ms(game))
	var row:=final_row()
	if not check(not row.is_empty() and row["guild_ids"]==[mine_id,enemy_id] and row["winner"]=="","actual final seed left human / right rival",row.get("guild_ids",[])):finish();return
	if not step(int(row["open_ms"])):finish();return
	for g in [mine,enemy]:
		for a in Guild.members(game,str(g["id"])):readiness(a)
	ui._render_center(true);await frames()
	if not await click(find_meta(ui.center,"tournament_rsvp",true),"actual personal mass consent"):finish();return
	if not check(B.consented(row,mine_id,"player",T._joined_ms(game.player)) and labels(ui.center).contains("Ваш ответ: участвую"),"actual current player consent committed"):finish();return
	for g in [mine,enemy]:
		for a in Guild.members(game,str(g["id"])):
			if a["id"]!="player" and not check(T.rsvp_actor(game,row,Mode,str(g["id"]),a,true),"independent actual NPC RSVP"):finish();return
	var left:=T._ready(game,row,mine,Mode);var right:=T._ready(game,row,enemy,Mode)
	if not check(left.size()==30 and right.size()==30 and left[0]=="player","two full actual current-tenure rosters with player initiator"):finish();return
	# Failed start write must roll back actual actors, cooldowns, scheduler,
	# and bracket before any replay/outcome can emerge.
	var before:=digest()
	game.save_path="user://stage1_mass_unwritable_start_%d/fail.save"%OS.get_process_id()
	check(not T._start(game,c,Mode,row,left,right) and digest()==before and battle_signals.is_empty() and completed_signals.is_empty(),"actual unwritable start restores entire state before any presentation")
	game.save_path=good_path
	c=T._cycle(game);row=final_row()
	if not check(row["status"]=="waiting" and T._start(game,c,Mode,row,left,right),"actual single durable mass tournament reserve"):finish();return
	var id:String=row["job_id"]
	var reserved:=S.job(game,id)
	var real_ids:Dictionary={}
	for aid in left+right:
		real_ids[aid]=true
		check(reserved["costs"].get(aid)==25 and game.energy_of(game.get_actor(aid))==75,"exact 25 energy debited once per actual participant")
	if not check(real_ids.size()==60 and reserved["real_ids"]==left+right and reserved["context"]["left_ids"]==left and reserved["context"]["right_ids"]==right and not reserved["manual"] and row["winner"]=="" and receipt(id).is_empty(),"immutable ordinary-auto actual60 roster, no early winner or receipt"):finish();return
	if not step(S.now_ms(game)):finish();return
	var job:=S.job(game,id)
	var raw:Dictionary=job.get("result",{}).duplicate(true)
	var raw_digest:String=str(job.get("digest",""))
	if not check(job.get("status")=="timed" and raw.get("scoreboard",[]).size()==60 and raw.get("initial_units",[]).size()==60 and raw.get("events",[]).size()>2 and Worker.digest(raw)==raw_digest,"real detailed 60-actor Combat result computed, raw digest bound"):finish();return
	ui._render_center(true);await frames()
	check(labels(ui.center).contains("Реальный бой идёт") and labels(ui.center).contains("Не определён") and battle_signals.is_empty(),"running bracket has no premature replay or champion")
	await capture("01-running-before-confirm")
	var stored_before:String=FileAccess.get_sha256(absolute)
	var archive_before:Dictionary=game.battle_report_archive()
	var previous_battle:Dictionary=game.last_battle.duplicate(true)
	# Exact real due triggers existing settlement once; an invalid destination
	# prevents the atomic commit. Neither UI nor confirmed archive may imply
	# success, even though the in-memory canonical transaction is waiting.
	game.save_path="user://stage1_mass_unwritable_due_%d/fail.save"%OS.get_process_id()
	if not step(int(job["end_ms"])):finish();return
	check(game.activity_status()["pending_save"] and FileAccess.get_sha256(absolute)==stored_before and game.battle_report_archive()==archive_before and not Report.report_for_receipt(game.battle_report_archive(),id).get("ok",false) and game.last_battle==previous_battle and battle_signals.is_empty() and completed_signals.is_empty(),"failed completion save hides actual unconfirmed archive and every success signal")
	var disk:Dictionary=game._read_save_data(absolute)
	var disk_cycle:=B.find_cycle(disk.get("season_tournaments",{}),c["id"])
	var disk_row:=B.match_by_id(disk_cycle,Mode,row["id"])
	check(disk_row.get("status")=="running" and disk.get("activity_data",{}).get("jobs",{}).has(id),"last confirmed on-disk checkpoint remains genuine pending reserve")
	ui._refresh_live();ui._render_center(true);await frames()
	check(ui.current_tab=="seasons" and labels(ui.center).contains("Реальный бой идёт") and labels(ui.center).contains("Не определён"),"pending-save UI retains last confirmed running state")
	var pending_digest:=digest()
	game.save_path=good_path
	if not check(game.save_game() and not game.activity_status()["pending_save"] and digest()==pending_digest,"retry commits exact same settled world without second debit or reward"):finish();return
	await frames()
	var evidence:Dictionary=final_row().get("result",{})
	var rcp:=receipt(id)
	var archive:Dictionary=game.battle_report_archive()
	var report_response:=Report.report_for_receipt(archive,id)
	if not check(rcp.size()==1 and rcp[0]=={"id":id,"seq":job["seq"],"kind":Mode,"end_ms":job["end_ms"],"digest":raw_digest} and evidence.get("id")==id and evidence.get("digest")==raw_digest and evidence.get("summary")==B.combat_summary(raw) and evidence.get("proof_digest")==B.proof_digest(evidence),"one exact five-key Scheduler receipt and same real tournament proof"):finish();return
	check(final_row()["winner"]==final_row()["guild_ids"][raw["winner"]] and T._cycle(game)["modes"][Mode]["champion"]==final_row()["winner"] and B.validate_loaded(game.season_tournaments,actor_ids(),game.activity_data,S.now_ms(game)),"true final champion from actual result, strict load evidence")
	if not check(report_response.get("ok",false) and archive["reports"].size()==archive_before["reports"].size()+1 and report_response["report"]["source_digest"]==raw_digest and report_response["report"]["aggregate"]["winner"]==raw["winner"] and Custody.validate_loaded(archive,game.activity_data,actor_ids(),S.now_ms(game),game.world_nonce),"one genuine own report, same actual raw digest and winner"):finish();return
	check(report_response["report"]["aggregate"]["actors"].any(func(a):return a["id"]=="player" and a["role"]=="active"),"report contains actual active human, not manufactured defender")
	if not check(battle_signals.size()==1 and completed_signals.size()==1 and battle_signals[0].get("canonical_job_id")==id and battle_signals[0].get("mass_mode",false) and ui.current_tab=="battle" and ui.battle_result.get("canonical_job_id")==id,"exactly one real durable player-left replay dispatched via Game signal"):finish();return
	var arena:Control=ui.active_battle.team_view
	var meter:Control=ui.active_battle_meter
	if not check(is_instance_valid(arena) and is_instance_valid(meter) and arena.mass_mode and arena.rows.size()==60 and meter.get("_mass_compact"),"c4e5 real mass renderer and compact meter mounted on actual tournament result"):finish();return
	var projected:Dictionary=arena.get("_actor_presentation")
	var names:Dictionary={}
	for a in raw["initial_units"]:
		var actor:Dictionary=game.get_actor(str(a["id"]))
		var meta:Dictionary=projected.get(a["id"],{})
		names[a["id"]]=true
		check(arena.rows[a["index"]]["id"]==a["id"] and meta.get("guild_id")==actor.get("guild_id") and arena.mass_nameplate_fields(int(a["index"]))["nick"]==a["nick"],"actual mass identity and current guild presentation")
	check(names.size()==60 and projected.size()==60 and not arena.mass_nameplates_detailed,"exact 60 known IDs, compact nameplates default")
	var replay_digest:=digest()
	if not await click(find_text(ui.center,"Имена +"),"actual detailed nameplate toggle"):finish();return
	check(arena.mass_nameplates_detailed,"c4e5 detailed labels on same actual replay")
	if not await click(find_text(ui.center,"Имена −"),"actual compact nameplate toggle"):finish();return
	check(not arena.mass_nameplates_detailed,"compact nameplates restored on same actual replay")
	var deadline:=Time.get_ticks_msec()+12000
	var snap:Dictionary={}
	while Time.get_ticks_msec()<deadline:
		await process_frame
		snap=meter.meter_snapshot()
		if snap.get("authoritative",false):break
		if int(snap.get("visible_events",0))>0 and int(snap.get("canonical_elapsed_ms",0))>0 and snap.get("rows",[]).any(func(a):return float(a.get("dps",0.0))>0.0):break
	if not check(not snap.get("authoritative",true) and int(snap.get("visible_events",0))>0 and int(snap.get("visible_events",0))<raw["events"].size() and int(snap.get("canonical_elapsed_ms",0))>0 and snap.get("rows",[]).size()==60 and snap["rows"].any(func(a):return float(a.get("dps",0.0))>0.0),"actual replay prefix with positive DPS, canonical elapsed time, all60 meter rows"):finish();return
	await capture("02-real-mass-prefix")
	if not await click(find_text(ui.center,"Пропустить"),"finish actual completed replay"):finish();return
	check(ui.battle_result.get("ui_replay_complete",false) and meter.meter_snapshot().get("authoritative",false) and digest()==replay_digest and battle_signals.size()==1,"replay only presentation, terminal meter uses actual result once")
	if not await click(find_text(ui.center,"Подробный архив боя"),"open exact own result archive"):finish();return
	var browser:Control=null
	for child in ui.center.get_children():
		if child.has_method("configure") and child.get_script().resource_path=="res://scripts/ui_battle_report.gd":browser=child;break
	if not check(ui.current_tab=="battle_reports" and is_instance_valid(browser) and browser.get("_selected_id")==id and digest()==replay_digest,"actual archive routes exact committed receipt, no re-settlement"):finish();return
	if not await click(find_text(ui.center,"Закрыть  ×"),"close real report to result"):finish();return
	check(ui.current_tab=="battle" and ui.battle_result.get("ui_replay_complete",false),"returns to completed result without a new replay")
	if not await click(find_text(ui.center,"‹ Вернуться"),"return to actual tournament workspace"):finish();return
	check(ui.current_tab=="seasons" and labels(ui.center).contains("Канонический протокол: "+id) and labels(ui.center).contains("Победитель:") and digest()==replay_digest,"true settled champion/receipt visible; UI never re-awards")
	await capture("03-true-tournament-receipt")
	ui.queue_free();await frames()
	var settled_digest:=digest()
	if not check(game.save_game() and game.load_game(false) and digest()==settled_digest and game.battle_report_archive()==archive and receipt(id).size()==1,"durable exact roundtrip contains one receipt/report/settlement, gear/currency preserved"):finish();return
	check(step(S.now_ms(game)) and digest()==settled_digest and receipt(id).size()==1 and battle_signals.size()==1 and completed_signals.size()==1,"duplicate same boundary cannot debit/reward/replay again")
	check(FileAccess.get_sha256(old_path)==LEGACY_SHA,"genuine original legacy fixture never modified")
	finish()
