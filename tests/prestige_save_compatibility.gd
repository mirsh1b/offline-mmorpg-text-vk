extends SceneTree
## Generate a genuine pre-upgrade fixture only on exact old three/four-class source:
##   godot --headless --path . --script tests/prestige_save_compatibility.gd -- --write-legacy=/tmp/isolated-dir
## Run after integration, using the unmodified fixture from the old build:
##   godot --headless --path . --script tests/prestige_save_compatibility.gd -- --legacy-dir=/tmp/isolated-dir
## Always use a new isolated XDG_DATA_HOME; test copies never replace the fixture.
const GameScript = preload("res://scripts/game.gd")
var failures: int=0

func _initialize()->void:
	call_deferred("_run")

func check(ok:bool,label:String)->void:
	if ok:
		print("PASS ",label)
	else:
		failures+=1
		push_error("FAIL "+label)

func _magic(path:String)->String:
	var f:=FileAccess.open(path,FileAccess.READ)
	return "" if f==null else f.get_buffer(4).get_string_from_ascii()

func _identity(game:Node)->Dictionary:
	var identities:Dictionary={}
	for a:Dictionary in game.npcs:
		identities[a["id"]]=[a["nick"],a["class_id"],a["avatar"]]
	return identities

func _capture_legacy(game:Node,path:String,classes:int=3,player_class:String="warrior")->void:
	check(classes in [3,4] and GameScript.SAVE_VERSION==4 and GameScript.CLASSES.size()==classes and player_class in GameScript.CLASSES,"fixture source is genuine old v4 %d-class build"%classes)
	if failures>0:return
	check(not FileAccess.file_exists(path.path_join("legacy-compressed.save")),"fixture destination is fresh")
	if failures>0:return
	game.save_path=path.path_join("legacy-compressed.save")
	game.save_enabled=true
	check(game.create_character("Старый Дозорный" if classes==3 else "Старый Берсерк",2,player_class,"Legacy v4 QA","f2p",5193781).get("saved",false),"real old world saved")
	check(game.npcs.size()==1000,"legacy 1000 NPCs created")
	if failures>0:return
	game.claim_daily()
	game.open_pack("free",1)
	game.advance_minutes(30,false)
	game.set_speed(0)
	check(game.player_dungeon(0,1,true).get("ok",false) and not game.manual_pending.is_empty(),"legacy real manual battle reserved")
	if failures>0:return
	var choice:Dictionary=game.manual_state()["choice"]
	check(game.manual_step(int(choice["recommended_target"]),str(choice["recommended_skill"])).get("ok",false) and not game.manual_pending.is_empty(),"legacy unfinished actual manual turn saved")
	if failures>0:return
	var saved:Dictionary=game._read_save_data(game.save_path)
	check(_magic(game.save_path)=="GCPF" and int(saved["manual_pending"]["revision"])==0,"legacy durable compressed base at revision 0")
	var journal:Dictionary=game._read_save_data(game.save_path+".manual")
	check(int(journal.get("revision",0))==1,"legacy journal at revision 1")
	var raw_path:String=path.path_join("legacy-raw.save")
	var raw:=FileAccess.open(raw_path,FileAccess.WRITE)
	check(raw!=null,"raw v4 fixture opens")
	if raw==null:return
	raw.store_var(saved,false)
	raw=null
	check(game._read_save_data(raw_path)==saved,"raw fixture exact v4 variant of compressed baseline")
	check(DirAccess.copy_absolute(game.save_path+".manual",raw_path+".manual")==OK,"copy authentic journal for raw migration")
	print("LEGACY_FIXTURE_COMPLETE ",path," classes=",GameScript.CLASSES," NPC=",game.npcs.size())

func _verify_fixture(game:Node,folder:String,filename:String)->void:
	var source:=folder.path_join(filename)
	var expected_raw:Variant=game._read_save_data(source)
	var journal_raw:Variant=game._read_save_data(source+".manual")
	check(expected_raw is Dictionary and journal_raw is Dictionary,filename+" old source fixture readable")
	if not expected_raw is Dictionary or not journal_raw is Dictionary:return
	var expected:Dictionary=expected_raw
	var journal:Dictionary=journal_raw
	check(int(expected.get("version",0))==4 and expected["npcs"].size()==1000,"old version and population")
	check(int(expected["manual_pending"]["revision"])==0 and int(journal["revision"])==1,"real old checkpoint plus latest journal")
	game.save_path="user://prestige_migration_%s_%d"%[filename,OS.get_process_id()]
	var test_path:=ProjectSettings.globalize_path(game.save_path)
	check(DirAccess.copy_absolute(source,test_path)==OK and DirAccess.copy_absolute(source+".manual",test_path+".manual")==OK,"isolated fixture copy")
	if failures>0:return
	game.save_enabled=true
	check(game.load_game(false),"load pre-upgrade world without forced recreation")
	if failures>0:return
	check(game.player==expected["player"],"old player class, identity, gear, history exact")
	check(game.npcs==expected["npcs"],"all 1000 NPCs including their gear, identities, histories exact")
	check(game.guilds==expected["guilds"] and game.parties==expected["parties"],"guilds and parties exact")
	check(game.team_arena_data==expected.get("team_arena_data",{}),"old separate ranked teams and receipts exact")
	check(game.rng.seed==int(expected["rng_seed"]) and game.rng.state==int(expected["rng_state"]),"world RNG exact")
	check(game.manual_pending["session"]==journal["session"] and int(game.manual_pending["revision"])==int(journal["revision"]),"real in-progress legacy journal resumed exactly")
	check(game.manual_pending["context"]==journal["context"] and game.world_nonce==str(expected["world_nonce"]),"old manual context and world nonce exact")
	var ids:=_identity(game)
	var old_player_class:String=game.player["class_id"]
	if game.has_method("activity_scheduler_enabled") and game.activity_scheduler_enabled():
		var scheduler:Variant=load("res://scripts/activity_scheduler.gd")
		var job_id:String=str(game.manual_pending.get("activity_job_id",""))
		check(not job_id.is_empty() and scheduler.job(game,job_id).get("legacy",false),"old manual session adopted without another energy debit")
		check(game.manual_auto().get("ok",false) and game.manual_pending.is_empty(),"existing pending manual choices resolved after upgrade")
		var job:Dictionary=scheduler.job(game,job_id)
		check(job.get("status")=="timed" and game.activity_busy("player"),"legacy battle remains reserved until true future completion")
		if not job.is_empty():check(game.activity_process_due_until(int(job["end_ms"])).get("ok",false) and not game.activity_busy("player") and game.last_battle.get("canonical_job_id")==job_id,"existing pending battle settles exactly once at canonical end")
	else:check(game.manual_auto().get("ok",false) and game.manual_pending.is_empty(),"existing pending manual battle completes after upgrade")
	check(not game.manual_auto().get("ok",false),"no duplicate manual reward")
	check(not FileAccess.file_exists(game.save_path+".manual"),"completed journal cleared")
	check(game.save_game(),"new build saves old world without schema reset")
	check(_magic(game.save_path)=="GCPF","raw or compressed upgraded save stays compressed")
	var saved_player:Dictionary=game.player.duplicate(true)
	var saved_npcs:Array=game.npcs.duplicate(true)
	var saved_rng:int=game.rng.state
	check(game.load_game(false) and game.player==saved_player and game.npcs==saved_npcs and game.rng.state==saved_rng,"round-trip migrated world exact")
	game.advance_minutes(30,false)
	check(game.npcs.size()==1000 and _identity(game)==ids and str(game.player["class_id"])==old_player_class,"legacy world continues living without forced class migrations")
	check(game.save_game(),"continued old world remains writable")

func _run()->void:
	var game:Node=root.get_node("Game")
	game.set_process(false)
	var args:=OS.get_cmdline_user_args()
	var mode:String=""
	var path:String=""
	var fixture_classes:int=3
	var fixture_player:String="warrior"
	for a in args:
		if a.begins_with("--write-legacy="):
			mode="write";path=a.trim_prefix("--write-legacy=")
		elif a.begins_with("--legacy-dir="):
			mode="verify";path=a.trim_prefix("--legacy-dir=")
		elif a.begins_with("--legacy-classes="):
			fixture_classes=int(a.trim_prefix("--legacy-classes="))
		elif a.begins_with("--legacy-player="):
			fixture_player=a.trim_prefix("--legacy-player=")
	if not path.is_absolute_path() or not DirAccess.dir_exists_absolute(path):
		check(false,"explicit existing isolated fixture directory required")
	elif mode=="write":
		_capture_legacy(game,path,fixture_classes,fixture_player)
	elif mode=="verify":
		_verify_fixture(game,path,"legacy-compressed.save")
		_verify_fixture(game,path,"legacy-raw.save")
	else:
		check(false,"specify fixture mode")
	game.save_enabled=false
	print("PRESTIGE LEGACY SAVE QA failures=",failures)
	quit(0 if failures==0 else 1)
