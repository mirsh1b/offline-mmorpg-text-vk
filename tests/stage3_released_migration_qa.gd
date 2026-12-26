extends SceneTree
## Isolated test-only bridge: exact released beta.1/beta.2 old sources write
## real pending manual battles; future Stage3 resumes them without origin,
## dialogue, material or private-audience backfill. Run old scripts only
## on exact immutable released beta.1/beta.2 sources.
const Scheduler=preload("res://scripts/activity_scheduler.gd")
var game:Node
var checks:=0
var failures:=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->bool:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg)
	return ok
func step(ms:int)->bool:
	var r:Dictionary=game.activity_process_due_until(ms)
	return check(r.get("ok",false),"actual canonical boundary "+str(ms)+" "+str(r.get("error","")))
func normalized_season(state:Dictionary)->Dictionary:
	var out:=state.duplicate(true)
	out.erase("calendar_epoch")
	for row in out.get("history",[]):
		if row is Dictionary:row.erase("calendar_epoch")
	return out
func domains()->Dictionary:
	return {"player":game.player,"npcs":game.npcs,"guilds":game.guilds,"parties":game.parties,"arena":game.team_arena_data,"auction":game.auction_state,"season":normalized_season(game.season_state),"activity":game.activity_data,"time":game.time_min,"rng":game.rng.state,"last_action":game.last_action,"manual_pending":game.manual_pending,"manual_sequence":game.manual_sequence,"events":game.events,"chat":game.chat,"rare_drops":game.rare_drops}
func write_variant(path:String,data:Dictionary)->bool:
	var f:=FileAccess.open(path,FileAccess.WRITE)
	if not check(f!=null,"isolated QA output "+path.get_file()):return false
	f.store_var(data,false);f.flush();var ok:=f.get_error()==OK;f=null
	return check(ok,"exact QA variant persisted")
func has_receipt(id:String,digest:String)->bool:
	var count:=0
	for r in game.activity_data["receipts"]:
		if r["id"]==id and r["digest"]==digest:count+=1
	return count==1
func write_old(path:String,beta2:bool)->void:
	if not check(not game.has_method("tournament_view") and int(game.season_days)==7 and game.has_method("battle_report_archive")==beta2 and not game.has_method("item_provenance"),"exact pre-season/pre-provenance source, expected report schema"):return
	game.save_enabled=false;game.save_path=path
	if not check(game.create_character("Старый лучник",0,"archer","QA exact released source","f2p",416028).get("ok",false),"actual old 1000 NPC world"):return
	game.set_speed(0);game.save_enabled=true
	if not check(game.save_game(),"actual old durable save"):return
	var prior:Array=[]
	if beta2:
		var t:Dictionary=game.player_dungeon(0,1,false)
		if not check(t.get("ok",false) and t.get("pending",false),"old public beta.2 actual first canonical report battle"):return
		if not step(Scheduler.now_ms(game)):return
		var j:Dictionary=Scheduler.job(game,t["job_id"])
		if not check(j.get("status")=="timed","old first battle real computed end"):return
		if not step(int(j["end_ms"])):return
		prior=game.battle_report_archive()["reports"].duplicate(true)
		if not check(prior.size()==1 and prior[0]["receipt"]==j["id"] and prior[0]["source_digest"]==j["digest"] and has_receipt(j["id"],j["digest"]),"actual preexisting beta.2 confirmed report and one receipt"):return
	var ticket:Dictionary=game.player_dungeon(0,1,true)
	if not check(ticket.get("ok",false) and ticket.get("pending",false),"genuine pending manual reservation"):return
	if not step(Scheduler.now_ms(game)):return
	var id:String=ticket["job_id"];var job:Dictionary=Scheduler.job(game,id)
	if job.get("status")=="manual_turn":
		if not step(int(job["due_ms"])):return
	job=Scheduler.job(game,id)
	if not check(job.get("status")=="manual_wait" and not game.manual_pending.is_empty(),"actual manual waiting state"):return
	if not check(game.save_game(),"actual old pending manual saved"):return
	var stored:Dictionary=game._read_save_data(path)
	if not check(stored["season_days"]==7 and int(stored["season_state"]["end"])==7*1440 and not stored.has("season_tournaments") and not stored["season_state"].has("calendar_epoch") and stored["npcs"].size()==1000 and stored["activity_data"]["jobs"].has(id),"actual old seven-day save and original job"):return
	if not check(stored.has("battle_reports")==beta2 and not stored.has("provenance"),"old report and provenance schema exactly expected"):return
	if beta2:
		if not check(stored["battle_reports"]["reports"]==prior,"old confirmed report persisted before pending battle"):return
	if not write_variant(path+".raw",stored):return
	# Execute real exact legal command on the old world without overwriting
	# the waiting fixture, so the new source can prove gameplay parity.
	game.save_enabled=false
	if not check(game.manual_auto().get("ok",false),"old source legal auto completion"):return
	job=Scheduler.job(game,id)
	if not check(job.get("status")=="timed","old source actual completion scheduled"):return
	if not step(int(job["end_ms"])):return
	if not check(has_receipt(id,job["digest"]),"old original receipt exactly once"):return
	var baseline:Dictionary={"domains":domains(),"receipt":id,"digest":job["digest"],"prior_reports":prior,"actual_reward_items":game.last_battle.get("reward",{}).get("items",[]).duplicate(true)}
	if beta2:baseline["completion_archive"]=game.battle_report_archive()
	write_variant(path+".completion",baseline)
func verify_new(path:String,suffix:String,beta2:bool)->void:
	var old:Variant=game._read_save_data(path)
	if not check(old is Dictionary and old.has("battle_reports")==beta2 and not old.has("season_tournaments") and not old.has("provenance") and old["npcs"].size()==1000,"genuine released old pending fixture"):return
	var baseline:Variant=game._read_save_data(path.trim_suffix(".raw")+".completion")
	if not check(baseline is Dictionary and baseline.has("domains") and baseline.get("actual_reward_items") is Array,"genuine old source completion and actual returned reward baseline"):return
	game.save_enabled=false;game.save_path="user://stage1_migration_%d_%s.save"%[OS.get_process_id(),suffix]
	if not check(DirAccess.copy_absolute(path,ProjectSettings.globalize_path(game.save_path))==OK,"isolated exact old copy"):return
	game.save_enabled=true
	if not check(game.load_game(false),"combined source loads old pending world"):return
	if not check(game.player==old["player"] and game.npcs==old["npcs"] and game.guilds==old["guilds"] and game.parties==old["parties"],"exact actor/equipment and relationships on load"):return
	if not check(game.activity_data==old["activity_data"] and game.manual_pending==old["manual_pending"] and game.rng.state==int(old["rng_state"]) and game.team_arena_data==old["team_arena_data"] and game.auction_state==old["auction_state"],"exact old queue/manual/team/auction/RNG"):return
	if not check(game.season_days==30 and game.season_state["calendar_epoch"]=="legacy7" and normalized_season(game.season_state)==old["season_state"] and game.season_tournaments["cycles"].is_empty(),"legacy epoch preserved, additive calendar only, zero fabricated tournaments"):return
	var prior:Array=baseline["prior_reports"]
	if not check(game.battle_report_archive()["reports"]==prior,"prior beta.2 report preserved, beta.1 no fabricated historical reports"):return
	if not check(game.has_method("item_provenance") and game.has_method("dialogue_messages"),"future actual Stage3 provenance controller present"):return
	var empty:Dictionary=game._provenance.archive_for_save()
	if not check(empty=={"version":1,"world_nonce":old["world_nonce"],"materials":{"version":1,"entries":[]},"dialogue":{"version":1,"entries":[]},"reward_rows":[],"evicted_reward_rows":0} and not game.material_status().get("enabled",true) and game.dialogue_messages().is_empty(),"old source loads genuinely empty additive provenance and no material/dialogue backfill"):return
	check(game.chat==old["chat"],"exact old raw chat and audience retained; no fabricated tenure metadata")
	var old_items:Dictionary={}
	for item in old["player"].get("inventory",[])+old["player"].get("equipment",{}).values():
		if item is Dictionary:old_items[str(item.get("id",""))]=true

	var id:String=str(game.manual_pending.get("activity_job_id",""));var prior_energy:int=game.energy_of()
	if not check(id==baseline["receipt"] and Scheduler.job(game,id).get("status")=="manual_wait","original exact pending job"):return
	if not check(game.manual_auto().get("ok",false) and game.energy_of()==prior_energy,"resume exact old battle without second energy cost"):return
	var job:Dictionary=Scheduler.job(game,id)
	if not check(job.get("status")=="timed" and job.get("digest")==baseline["digest"] and game.battle_report_archive()["reports"]==prior,"same computed combat digest, no early result"):return
	if not step(int(job["end_ms"])):return
	if not check(not game.activity_busy("player") and has_receipt(id,job["digest"]),"original job releases and settles once"):return
	var actual:Dictionary=domains()
	for key in baseline["domains"]:
		check(actual.get(key)==baseline["domains"][key],"exact old/new gameplay domain "+str(key))
	check(game.season_tournaments["cycles"].is_empty(),"no tournament fabricated during legacy ordinary action")
	var archive:Dictionary=game.battle_report_archive();var reports:Array=archive["reports"]
	check(reports.size()==prior.size()+1 and reports.slice(0,prior.size())==prior and reports[-1]["receipt"]==id and reports[-1]["source_digest"]==job["digest"],"exact prior reports plus one real new confirmed receipt")
	if beta2:check(archive==baseline["completion_archive"],"exact original beta.2 report archive after identical combat")
	var actual_items:Array=game.last_battle.get("reward",{}).get("items",[])
	check(actual_items==baseline["actual_reward_items"],"actual old/new returned reward items equal, not inferred from inventory")
	var provenance:Dictionary=game._provenance.archive_for_save().duplicate(true)
	check(provenance["dialogue"]["entries"].is_empty() and provenance["materials"]["entries"].is_empty() and not game.material_status().get("enabled",true),"ordinary combat cannot synthesize dialogue/material rewards")
	var selected:Array=actual_items.slice(maxi(0,actual_items.size()-32))
	var physical:Dictionary={}
	for item in game.player.get("inventory",[])+game.player.get("equipment",{}).values():
		if item is Dictionary:physical[str(item.get("id",""))]=item
	var expected_origins:Array=[];var valid_source:bool=not selected.is_empty();var seen:Dictionary={}
	for item in selected:
		if not item is Dictionary or not item.get("id") is String or str(item["id"]).is_empty() or not item.get("origin_raw_id") is String or str(item["origin_raw_id"]).is_empty() or item.get("origin_owner")!="player" or item.get("owner_id")!="player" or not bool(item.get("ownership_assigned",false)) or physical.get(item["id"])!=item or seen.has(item["id"]):valid_source=false;break
		seen[item["id"]]=true
		expected_origins.append({"id":item["id"],"raw_id":item["origin_raw_id"],"origin_owner":"player","name":item["name"],"source":item.get("source",""),"rarity":item["rarity"],"level":item["level"]})
	if valid_source:
		check(provenance["reward_rows"].size()==1,"one genuine new actual item origin receipt")
		if provenance["reward_rows"].size()==1:
			var origin:Dictionary=provenance["reward_rows"][0]
			check(origin["proof"]["receipt"]==id and origin["proof"]["result_digest"]==job["digest"] and origin["retained_items"]==expected_origins and origin["total_items"]==actual_items.size(),"origin rows exact actual returned and still owned items and raw canonical receipt")
			for item in origin["retained_items"]:check(not old_items.has(item["id"]),"no retroactive origin for preexisting physical item")
	else:check(provenance["reward_rows"].is_empty(),"no eligible actual returned items; no fabricated or inferred origin")
	var disk:Dictionary=game._read_save_data(game.save_path)
	check(disk.get("provenance")==provenance,"observer state committed with actual result before explicit retry")
	check(game.save_game() and game.load_game(false) and game.battle_report_archive()==archive and game.season_state["calendar_epoch"]=="legacy7" and game._provenance.archive_for_save()==provenance,"combined archive, provenance and legacy calendar durable roundtrip")
	check(not game.manual_auto().get("ok",false) and game.battle_report_archive()==archive and has_receipt(id,job["digest"]) and game._provenance.archive_for_save()==provenance,"no duplicate action/reward/report/origin after reload")
	game.save_enabled=false
func _run()->void:
	var declared:String=OS.get_environment("C03_STAGE3_MIGRATION_QA_XDG").simplify_path()
	var actual:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var fixture_root:String=OS.get_environment("C03_STAGE3_MIGRATION_FIXTURE_ROOT").simplify_path()
	var user_root:String=ProjectSettings.globalize_path("user://").simplify_path()
	if OS.get_environment("C03_STAGE3_MIGRATION_QA_CLEARANCE")!="confirmed" or not declared.is_absolute_path() or declared.is_empty() or declared!=actual or not user_root.begins_with(declared.trim_suffix("/")+"/") or not fixture_root.is_absolute_path() or fixture_root.is_empty():push_error("FAIL isolated migration clearance/path missing");quit(1);return
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1
	var args:=OS.get_cmdline_user_args();var beta2:bool="--beta2" in args
	for arg in args:
		if arg.begins_with("--write-old="):
			var path:String=arg.trim_prefix("--write-old=").simplify_path()
			if not path.begins_with(fixture_root.trim_suffix("/")+"/") or FileAccess.file_exists(path) or FileAccess.file_exists(path+".raw") or FileAccess.file_exists(path+".completion"):push_error("FAIL old fixture output not fresh private QA path");quit(1);return
			write_old(path,beta2)
		elif arg.begins_with("--verify-new="):
			var path:String=arg.trim_prefix("--verify-new=").simplify_path()
			if not path.begins_with(fixture_root.trim_suffix("/")+"/"):push_error("FAIL old fixture input not protected private QA path");quit(1);return
			verify_new(path,"compressed",beta2);verify_new(path+".raw","raw",beta2)
	print("STAGE3 REAL RELEASED MIGRATION QA beta2=",beta2," checks=",checks," failures=",failures)
	quit(0 if failures==0 and checks>0 else 1)
