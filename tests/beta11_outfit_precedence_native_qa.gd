extends SceneTree
## Focused proof of the one obsolete equal-texture-size assumption. All
## other prior real combat gates already ran; don't rerun the broad replay.
const F=preload("res://tests/beta11_earned_outfit_capture.gd")
const E=preload("res://scripts/economy.gd")
const Art=preload("res://scripts/art.gd")
const Glow=preload("res://scripts/weapon_glow.gd")
const Enchant=preload("res://scripts/weapon_upgrade_visual.gd")
var game:Node
var ui:Control
var checks:int=0
var failures:int=0
var originals:int=0
var out:String=""
var source_sha:String=""
func _initialize()->void:_run.call_deferred()
func check(ok:bool,desc:String)->bool:
	checks+=1
	if not ok:failures+=1;printerr("B11_OUTFIT_FAIL "+desc)
	return ok
func frames(n:int=3)->void:
	for i in n:await process_frame
func finish()->void:
	if is_instance_valid(game):game.save_enabled=false
	print("B11_OUTFIT_PRECEDENCE_NATIVE ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures," originals=",originals," source=",source_sha)
	quit(0 if failures==0 else 1)
func snap(a:Dictionary,name:String)->bool:
	ui.call("_profile",str(a.id));await frames(4)
	var real_preview:TextureRect
	for n in ui.find_children("*","TextureRect",true,false):
		var rect:=n as TextureRect
		if rect!=null and rect.has_meta("hero_preview_nominal") and rect.is_visible_in_tree() and rect.texture==Glow.hero(a,520,int(a.avatar)):real_preview=rect;break
	if not check(is_instance_valid(real_preview) and str(ui.get("selected_profile"))==str(a.id),"actual Main real selected actor and canonical portrait "+name):return false
	await RenderingServer.frame_post_draw
	var image:Image=root.get_texture().get_image()
	if not check(image!=null and image.get_size()==Vector2i(1920,1080) and image.save_png(out.path_join(name+".png"))==OK,"actual original native "+name):return false
	originals+=1;return true
func _run()->void:
	Engine.max_fps=60
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
		if arg.begins_with("--source-sha="):source_sha=arg.trim_prefix("--source-sha=")
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var expected:String=OS.get_environment("RUBEZH_B11_QA_XDG").simplify_path()
	if not check(expected.is_absolute_path() and expected==xdg and ProjectSettings.globalize_path("user://").simplify_path().begins_with(expected.trim_suffix("/")+"/") and out.is_absolute_path() and source_sha.length()==40 and DisplayServer.get_name()!="headless" and DirAccess.make_dir_recursive_absolute(out)==OK,"isolated exact real renderer"):
		finish();return
	game=root.get_node("Game")
	if not check(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null,"fresh standalone world"):
		finish();return
	game.save_enabled=false;game.set_process(false);game.activity_worker_count=1;game.save_path="user://b11_outfit_precedence_only.save"
	if not check(game.create_character("QA облик",0,"warrior","QA Frontier","sandbox",928137).get("ok",false) and game.npcs.size()==1000,"actual new 1000 NPC fixture world"):
		finish();return
	game.set_speed(0);root.borderless=true;root.position=Vector2i.ZERO;root.size=Vector2i(1920,1080)
	if not check(change_scene_to_file("res://scenes/main.tscn")==OK,"actual current Main"):
		finish();return
	await frames(6);ui=current_scene
	var used:Dictionary={};var archer:Dictionary=F._candidate(game,"archer",used)
	if not check(not archer.is_empty() and F._equip_fixture(archer,game.rng,4,7) and F.Authority.verify(archer),"actual real owned Archer tier4 +7 fixture"):
		finish();return
	if not check(F._pose(archer,4,"idle") and F._pose(archer,4,"attack"),"original earned wings and exact planted weapon/body both poses"):
		finish();return
	var before:Dictionary=archer.duplicate(true)
	if not await snap(archer,"wardrobe-priority-earned-archer"):
		finish();return
	var evidence:Dictionary={}
	if not check(F._precedence(archer,game,used,evidence),"all existing authority/precedence plus stronger actual padding geometry"):
		finish();return
	# The real historical precedence helper restores the actual Archer's
	# selection. Re-equip the same real wardrobe via its canonical API for
	# the visible native after frame; never render a fabricated actor copy.
	archer["tower"]=100
	if not check(E.equip_cosmetic(archer,"wing","wing_tower").get("ok",false) and E.equip_cosmetic(archer,"weapon_skin","weapon_tower").get("ok",false) and F._wardrobe_geometry(before,archer) and Art._gear_wing_variant(archer,Art.hero_asset_key(archer,4)).is_empty() and Art.cosmetic_layers(archer,144).has("wing") and not Art.cosmetic_layers(archer,144).has("weapon_skin") and Enchant.level(archer)==7,"actual visible equipped wardrobe, original exact scale and no double wings/weapon"):
		finish();return
	if not await snap(archer,"wardrobe-priority-equipped-archer"):
		finish();return
	var baked:Dictionary=game.get_actor(str(evidence.get("baked_id","")))
	if not check(not baked.is_empty() and E.gear_visual_tier(baked)==5 and Art._cosmetic_visuals(baked).wing.id=="wing_tower" and Art.wing_caption(baked).contains("Встроенные") and not Art.cosmetic_layers(baked,144).has("wing") and not Art.cosmetic_layers(baked,144).has("weapon_skin"),"actual late earned baked gear takes priority over real selected wardrobe"):
		finish();return
	await snap(baked,"wardrobe-priority-baked-warrior")
	check(originals==3 and not FileAccess.file_exists(game.save_path),"three native actual profile originals; no fixture save")
	finish()
