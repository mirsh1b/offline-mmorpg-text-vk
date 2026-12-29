extends SceneTree
# Isolated actual Main and real Combat replay, QA equipment/achievement fixture.
# No user save or simulated screenshot. Same runner for baseline and candidate.
const E=preload("res://scripts/economy.gd")
const A=preload("res://scripts/art.gd")
const G=preload("res://scripts/grounded_actor_visual.gd")
const Glow=preload("res://scripts/weapon_glow.gd")
const C=preload("res://scripts/combat.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Outfit=preload("res://tests/beta6_earned_outfit_capture.gd")
var checks:int=0
var failures:int=0
var native:bool=true
var out:String=""
var tier:int=5
var source:String=""
var game:Node
var ui:Control
func _initialize()->void:_run.call_deferred()
func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:
		failures+=1;printerr("MAGE_WING_QA_FAIL ",label)
	else:print("PASS ",label)
	return ok
func finish()->void:
	print("MAGE_WING_QA source=",source," tier=",tier," checks=",checks," failures=",failures," native=",native)
	quit(failures)
func frames(n:int=3)->void:
	for i in n:await process_frame
func snap(label:String)->void:
	if not native:return
	await RenderingServer.frame_post_draw
	var im:Image=root.get_texture().get_image()
	check(im!=null and not im.is_empty() and im.get_size()==Vector2i(1920,1080) and im.save_png(out.path_join(label+".png"))==OK,"raw original actual Main "+label)
func rng(seed:int)->RandomNumberGenerator:
	var r:=RandomNumberGenerator.new();r.seed=seed;return r
func tier_fixture(a:Dictionary)->bool:
	a["progress"]={}
	var r:=rng(340991+tier)
	if tier==5:return Outfit._equip_fixture(a,r,5,5)
	a.level=100;a.gold=1000000000;a.tower=100
	for i in 5:
		a.progress[str(i)]=4;a.progress["elite_%d"%i]=4;a.progress["heroic_%d"%i]=4
	for slot in E.SLOTS:
		var item:=E.generate_item(90,[0,0,0,0,0,100],r,"QA earned gear",slot,"mage")
		if not E.assign_reward_item(a,item,"qa-wing-%s"%slot).get("ok",false):return false
		if not E.equip(a,str(item.id)).get("ok",false):return false
		if not Outfit._upgrade_to(a,str(item.id),8,r):return false
	return E.gear_visual_tier(a)==6
func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--tier="):tier=int(arg.trim_prefix("--tier="))
		if arg.begins_with("--source-sha="):source=arg.trim_prefix("--source-sha=")
		if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
		if arg=="--headless-structure":native=false
	Engine.max_fps=60
	root.borderless=true;root.size=Vector2i(1920,1080);root.position=Vector2i.ZERO
	var data:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(source.length()==40 and tier in [5,6] and data.is_absolute_path() and ProjectSettings.globalize_path("user://").simplify_path().begins_with(data.trim_suffix("/")+"/") and (not native or (DisplayServer.get_name()!="headless" and out.is_absolute_path() and DirAccess.make_dir_recursive_absolute(out)==OK)),"isolated data and exact candidate/native configuration"):finish();return
	game=root.get_node("Game")
	if not check(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null,"fresh solo Game; no user save"):finish();return
	game.save_enabled=false;game.activity_worker_count=1;game.set_process(false)
	if not check(change_scene_to_file("res://scenes/main.tscn")==OK,"real Main launch"):finish();return
	await frames(5);ui=current_scene
	if not check(game.create_character("QA Маг",0,"mage","QA Frontier","sandbox",29061).get("ok",false) and game.npcs.size()==1000,"actual new seeded world 1000 NPC"):finish();return
	game.set_speed(0);await frames(3)
	var a:Dictionary=game.player
	if not check(tier_fixture(a) and E.gear_visual_tier(a)==tier,"actual generated/equipped and enhanced gear matches requested visual tier"):finish();return
	var expected_key:String="hero_mage_prestige_%d"%(tier-2)
	var equipment_hash:String=Worker.digest(a.equipment)
	var tex:Texture2D=A._asset(expected_key)
	var expected_dims:Vector2=Vector2(892,1080) if tier==5 else Vector2(978,1080)
	check(tex!=null and tex.get_size()==expected_dims and A.hero_asset_key(a,tier)==expected_key,"exact target source identity/dimensions")
	var hero_tex:Texture2D=Glow.hero(a,520,int(a.avatar))
	var layout:Dictionary=A.hero_render_layout(a,520,int(a.avatar))
	var mask:Texture2D=A.weapon_mask(a,520,int(a.avatar))
	check(hero_tex!=null and mask!=null and hero_tex.get_size()==mask.get_size() and not bool(layout.get("clips",true)),"actual equipped hero exact weapon mask and no authored canvas clip")
	ui._go("hero");await frames(5)
	var rendered:bool=false
	for node in ui.find_children("*","TextureRect",true,false):
		if node.has_meta("hero_preview_nominal") and node.is_visible_in_tree() and node.texture==hero_tex:
			rendered=node.get_parent().get_global_rect().encloses(node.get_global_rect())
	check(rendered,"Actual visible Main hero uses exact equipped texture, contained within its stage")
	await snap("hero-T%d"%tier)
	var result:Dictionary=C.fight(a,C.enemy(0,1),rng(90761),true)
	if not check(result.get("ok",true) and not result.get("initial_units",[]).is_empty(),"real canonical PvE result"):finish();return
	var raw_hash:String=Worker.digest(result)
	ui.set("battle_speed",1);ui.call("_on_battle",result);await frames(3)
	var b:Variant=ui.get("active_battle")
	if not check(is_instance_valid(b) and is_instance_valid(b.team_view),"actual Main battle mounted"):finish();return
	var field:TeamBattleView=b.team_view
	field.set_speed(.25)
	if is_instance_valid(field._t):field._t.pause()
	await frames(3)
	var s:Sprite2D=field.bodies[0].get_node("BaseSprite")
	var row:Dictionary=field.rows[0]
	check(row.class_id=="mage" and int(row.gear_visual_tier)==tier and s.texture==A.base_sprite(row,roundi(float(field.sizes[0])*2),int(row.avatar)),"actual replay actor tier and exact equipped source")
	check(G.planted_error(s)<=.05 and float(s.get_meta("foot_alpha",0))>=.42 and field.ground_contains(field.bodies[0].position)==(field._ground_scene=="arena"),"actual planted sole and opaque foot")
	var visible:Dictionary=A.hero_render_layout(row,roundi(float(field.sizes[0])*2),int(row.avatar))
	check(not bool(visible.get("clips",true)),"actual battle raster layout not clipped")
	var rig:Node2D=field.bodies[0].get_node("EquippedCosmetics")
	check(not is_instance_valid(rig.wing) or not rig.wing.visible,"no second cosmetic wing pair for baked high tier")
	check(Worker.digest(a.equipment)==equipment_hash and Worker.digest(result)==raw_hash,"no equipment or canonical result mutation")
	await snap("battle-T%d"%tier)
	b.skip();check(not FileAccess.file_exists(game.save_path),"no save written")
	finish()
