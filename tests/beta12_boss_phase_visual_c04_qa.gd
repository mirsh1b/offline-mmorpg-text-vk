extends SceneTree
## Focused replay acceptance: a real Combat.raid_fight against the canonical
## rotating boss, not a manually assembled event or invented effect preview.
const Combat=preload("res://scripts/combat.gd")
const Cue=preload("res://scripts/ability_event_presentation.gd")
const PhaseBarrier=preload("res://scripts/battle_phase_barrier.gd")
const Contact=preload("res://scripts/battle_impact_art.gd")
var checks:int=0
var failures:int=0
var _out:String=""
var _source:String=""
var _native:bool=true

func _initialize()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):_out=arg.trim_prefix("--out=")
		if arg.begins_with("--source-sha="):_source=arg.trim_prefix("--source-sha=")
		if arg=="--headless-structure":_native=false
	if _source.length()!=40 or (_native and (DisplayServer.get_name()=="headless" or _out.is_empty())):quit(2);return
	_run.call_deferred()

func check(ok:bool,msg:String)->bool:
	checks+=1
	if not ok:failures+=1;printerr("B12_PHASE_FAIL ",msg)
	else:print("B12_PHASE_OK ",msg)
	return ok

func finish(originals:int)->void:
	print("BETA12_BOSS_PHASE ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures," originals=",originals," source=",_source," native=",_native)
	quit(0 if failures==0 else 1)

func _run()->void:
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and OS.get_environment("RUBEZH_SOLO_QA_XDG").simplify_path()==xdg and ProjectSettings.globalize_path("user://").simplify_path().begins_with(xdg.trim_suffix("/")+"/"),"isolated test data profile"):finish(0);return
	var game:Node=root.get_node_or_null("Game")
	if not check(is_instance_valid(game) and game.player.is_empty(),"fresh Game, no live save"):finish(0);return
	game.save_enabled=false;game.set_process(false);Engine.max_fps=60;root.size=Vector2i(1920,1080)
	var members:Array=[]
	for cls in ["warrior","mage","berserker","assassin","archer"]:
		members.append({"id":"visual_"+cls,"nick":cls,"class_id":cls,"level":52,"equipment":{},"avatar":0})
	var boss:Dictionary=Combat.world_boss(50)
	var rng:=RandomNumberGenerator.new();rng.seed=98213
	var result:Dictionary=Combat.raid_fight(members,boss,rng,true)
	var rows:Dictionary={}
	for unit in result.get("initial_units",[]):rows[int(unit.index)]=unit
	var phase_idx:int=-1;var phase_cue:Dictionary={};var class_styles:Dictionary={}
	for i in result.get("events",[]).size():
		var e:Dictionary=result.events[i];var actor:int=int(e.get("actor",-1));var target:int=int(e.get("target",-1))
		if not rows.has(actor) or not rows.has(target):continue
		var cue:Dictionary=Cue.describe(e,rows[actor],rows[target])
		if PhaseBarrier.eligible(cue,false):phase_idx=i;phase_cue=cue
		if Contact.cell(cue)>=0 and cue.get("kind")=="attack" and int(cue.get("damage",0))>0 and int(rows[actor].get("side",1))==0:
			var cls:String=str(rows[actor].get("class_id",""))
			if not class_styles.has(cls):class_styles[cls]=Contact.footprint(cue,.25,false)
			if not check(Contact.footprint(cue,.25,true)==Vector2.ONE,"actual class cue keeps mass footprint"):
				finish(0);return
	if not check(phase_idx>=0 and int(result.events[phase_idx].get("amount",0))>0 and not PhaseBarrier.eligible(phase_cue,true),"actual rotating boss shield, from raid combat only") or not check(class_styles.size()==5,"all five actual player-class nonzero hit envelopes "+str(class_styles)):finish(0);return
	var unique:Array=[]
	for shape in class_styles.values():
		if shape not in unique:unique.append(shape)
	if not check(unique.size()==5,"distinct class contact footprints from canonical cues"):finish(0);return
	var view:=BattleView.new();root.add_child(view);view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await process_frame
	view.play(result);view.set_speed(8)
	var field:TeamBattleView=view.team_view
	var found:bool=false;var originals:int=0
	for frame in 1400:
		await process_frame
		if not is_instance_valid(field) or field.complete:break
		if not is_instance_valid(field._ability_layer) or phase_idx>=field._preview_meter.consumed:continue
		for clip in field._ability_layer.clips:
			if clip.get("phase")=="windup" or not PhaseBarrier.eligible(clip.cue,false) or clip.cue.get("target")!=phase_cue.get("target"):continue
			var t:float=float(clip.age)/maxf(.001,float(clip.span))
			if t<.16 or t>.64:continue
			found=clip.cue==phase_cue and field.events==result.events
			if found and _native:
				await RenderingServer.frame_post_draw
				var image:Image=root.get_texture().get_image()
				if image!=null and not image.is_empty() and image.get_size()==Vector2i(1920,1080) and DisplayServer.window_get_size()==Vector2i(1920,1080) and image.save_png(_out.path_join("beta12-boss-phase-1920x1080.png"))==OK:originals=1
			break
		if found:break
	check(found,"actual replay phase clip agrees with event "+str(phase_idx)+" inside prefix "+str(field._preview_meter.consumed))
	if _native:check(originals==1,"one original actual native phase frame")
	finish(originals)
