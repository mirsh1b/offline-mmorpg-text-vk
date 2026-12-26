extends SceneTree
## Actual immutable beta.1 source creates a canonical pending manual save;
## beta.2 loads it without fake report backfill or a second energy charge.
const Scheduler=preload("res://scripts/activity_scheduler.gd")
var game:Node
var checks:=0
var failures:=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;push_error("FAIL "+msg)
func advance(ms:int)->bool:
	var result:Dictionary=game.activity_process_due_until(ms)
	check(result.get("ok",false),"actual canonical boundary "+str(ms))
	return bool(result.get("ok",false))
func combat_domains()->Dictionary:
	return {"player":game.player,"npcs":game.npcs,"guilds":game.guilds,"parties":game.parties,"arena":game.team_arena_data,"auction":game.auction_state,"season":game.season_state,"activity":game.activity_data,"time":game.time_min,"rng":game.rng.state,"last_action":game.last_action}
func write_old(path:String)->void:
	check(not game.has_method("battle_report_archive"),"fixture source is genuine pre-report beta")
	game.save_enabled=false
	game.save_path=path
	check(game.create_character("Старый лучник",0,"archer","QA beta.1","f2p",416028).get("ok",false),"genuine old five-class world")
	game.set_speed(0);game.save_enabled=true
	check(game.save_game(),"actual old beta save")
	var ticket:Dictionary=game.player_dungeon(0,1,true)
	check(ticket.get("ok",false) and ticket.get("pending",false),"old actual canonical manual reservation")
	if not ticket.get("ok",false):return
	check(advance(Scheduler.now_ms(game)),"old actual manual compute")
	var id:String=ticket["job_id"];var job:Dictionary=Scheduler.job(game,id)
	if job.get("status")=="manual_turn":check(advance(int(job["due_ms"])),"old actual first manual turn")
	job=Scheduler.job(game,id)
	check(job.get("status")=="manual_wait" and not game.manual_pending.is_empty(),"old actual pending manual waiting state")
	check(game.save_game(),"actual beta.1 pending manual saved")
	var stored:Dictionary=game._read_save_data(path)
	check(not stored.has("battle_reports") and stored["npcs"].size()==1000 and stored["activity_data"]["jobs"].has(id),"old fixture no reports, exact job persisted")
	# Store second raw compatibility format from the exact old saved variant,
	# not a constructed actor/queue or re-simulated encounter.
	var raw:=FileAccess.open(path+".raw",FileAccess.WRITE)
	check(raw!=null,"isolated raw old fixture")
	if raw!=null:raw.store_var(stored,false);raw.flush();check(raw.get_error()==OK,"old raw variant written");raw=null
	# Run the same real legal auto command in the immutable released beta.1
	# memory fixture, without overwriting the pre-completion save. The new
	# source must agree exactly on every gameplay/custody domain.
	game.save_enabled=false
	check(game.manual_auto().get("ok",false),"actual old source legal auto completion")
	job=Scheduler.job(game,id)
	check(job.get("status")=="timed" and advance(int(job["end_ms"])),"actual old source due result")
	var baseline:=FileAccess.open(path+".completion",FileAccess.WRITE)
	check(baseline!=null,"old actual domain outcome storage")
	if baseline!=null:baseline.store_var(combat_domains(),false);baseline.flush();check(baseline.get_error()==OK,"old actual domain outcome written");baseline=null
func verify_new(path:String,suffix:String)->void:
	var expected:Variant=game._read_save_data(path)
	check(expected is Dictionary and not expected.has("battle_reports") and expected["npcs"].size()==1000,"genuine old source fixture readable")
	if not expected is Dictionary:return
	game.save_enabled=false;game.save_path="user://beta_report_migration_%d_%s.save"%[OS.get_process_id(),suffix]
	check(DirAccess.copy_absolute(path,ProjectSettings.globalize_path(game.save_path))==OK,"isolated old fixture copy")
	game.save_enabled=true
	check(game.load_game(false),"new beta loads exact canonical pending old world")
	if game.player.is_empty():return
	check(game.player==expected["player"] and game.npcs==expected["npcs"] and game.guilds==expected["guilds"] and game.parties==expected["parties"],"old player/class/gear/1000 NPC and relationships unchanged")
	check(game.activity_data==expected["activity_data"] and game.manual_pending==expected["manual_pending"] and game.rng.state==int(expected["rng_state"]) and game.team_arena_data==expected["team_arena_data"],"old exact canonical queue, manual session, team state and RNG unchanged")
	check(game.has_method("battle_report_archive") and game.battle_report_archive()["reports"].is_empty(),"absent old report archive migrated empty; no fake backfill")
	var id:String=str(game.manual_pending.get("activity_job_id",""));var prior_energy:int=game.energy_of()
	check(not id.is_empty() and Scheduler.job(game,id).get("status")=="manual_wait","actual original pending receipt remains")
	check(game.manual_auto().get("ok",false) and game.energy_of()==prior_energy,"resume exact old battle without second energy cost")
	var actual:Dictionary=Scheduler.job(game,id)
	check(actual.get("status")=="timed" and game.battle_report_archive()["reports"].is_empty(),"actual future result remains hidden")
	if actual.is_empty():return
	check(advance(int(actual["end_ms"])) and not game.activity_busy("player"),"original old battle settles once at canonical end")
	var baseline_path:String=path.trim_suffix(".raw")+".completion"
	var baseline:Variant=game._read_save_data(baseline_path)
	check(baseline is Dictionary and combat_domains()==baseline,"old and new exact same legal action: every gameplay/asset/receipt/RNG domain identical outside additive archive")
	var archive:Dictionary=game.battle_report_archive()
	check(archive["reports"].size()==1 and archive["reports"][0]["receipt"]==id and archive["reports"][0]["source_digest"]==actual["digest"],"one real new confirmed report for completed original receipt")
	check(game.save_game() and game.load_game(false) and game.battle_report_archive()==archive,"new archive and old world durable roundtrip")
	check(not game.manual_auto().get("ok",false) and game.battle_report_archive()==archive,"no duplicate old battle or report after restart")
	game.save_enabled=false
func _run()->void:
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--write-old="):write_old(arg.trim_prefix("--write-old="))
		elif arg.begins_with("--verify-new="):
			var path:String=arg.trim_prefix("--verify-new=")
			verify_new(path,"compressed");verify_new(path+".raw","raw")
	print("BETA REPORT MIGRATION QA checks=",checks," failures=",failures)
	quit(0 if failures==0 and checks>0 else 1)
