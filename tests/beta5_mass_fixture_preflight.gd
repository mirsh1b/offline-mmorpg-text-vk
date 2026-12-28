extends SceneTree
## Same actual disposable Game/Combat/UI mass fixture as the native
## acceptance. This is setup-only preflight; never a screenshot, UI proof,
## synthetic battle result, production save or runtime graphics claim.
var source_sha:String=""

func _initialize()->void:_run.call_deferred()

func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--source-sha="):source_sha=arg.trim_prefix("--source-sha=")
	if DisplayServer.get_name()!="headless" or source_sha.length()!=40:
		printerr("BETA5_MASS_FIXTURE_PREFLIGHT requires headless with exact source");quit(2);return
	var game:Node=root.get_node("Game")
	game.save_enabled=false
	game.activity_worker_count=1
	game.save_path="user://beta5_mass_fixture_preflight_only.save"
	if change_scene_to_file("res://scenes/main.tscn")!=OK:quit(2);return
	for _i in 5:await process_frame
	var ui:Control=current_scene
	var qa=load("res://scripts/game_visual_qa.gd").new(game)
	await qa.run("mass")
	var result:Dictionary=ui.get("battle_result")
	var initial:Array=result.get("initial_units",[])
	var ids:Dictionary={}
	var sides:Array[int]=[0,0]
	var actual:int=0
	for row in initial:
		var id:String=str(row.get("id",""))
		var side:int=int(row.get("side",-1))
		if id.is_empty() or ids.has(id) or side<0 or side>1:continue
		ids[id]=true;sides[side]+=1
		var actor:Dictionary=game.get_actor(id)
		if not actor.is_empty() and str(actor.get("id",""))==id:actual+=1
	var events:int=result.get("events",[]).size()
	var verified:bool=result.get("ok",false) and result.get("mass_mode",false) and initial.size()==60 and ids.size()==60 and actual==60 and sides==[30,30] and ids.has("player") and events>0 and not game.save_enabled and str(game.activity_status().get("clock_error","")).is_empty()
	print("BETA5_MASS_FIXTURE_PREFLIGHT passed=",verified," actual=",actual," unique=",ids.size()," sides=",sides," events=",events," source=",source_sha)
	quit(0 if verified else 1)
