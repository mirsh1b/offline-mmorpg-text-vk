extends SceneTree
## Actual solo Main, real equip entry, actual current profile + canonical replay.
## Progress receipts below are isolated test fixtures, not a claim of natural play.
const E=preload("res://scripts/economy.gd")
const Art=preload("res://scripts/art.gd")
const Glow=preload("res://scripts/weapon_glow.gd")
const W=preload("res://scripts/wardrobe_wing_layout.gd")
const G=preload("res://scripts/grounded_actor_visual.gd")
const Rig=preload("res://scripts/cosmetic_rig.gd")
const C=preload("res://scripts/combat.gd")
const Panels=preload("res://scripts/worn_slot_panels.gd")
const WINGS:Array=[["wing_elite","frost"],["wing_raid","storm"],["wing_vip8","sunfire"],["wing_vip10","void"],["wing_vip5","crimson"],["wing_tower","celestial"],["wing_season","sovereign"],["wing_heroic","astral"]]
var checks:int=0
var failures:int=0
var originals:int=0
var out:String=""
var git_sha:String=""
var game:Node
var ui:Control

func _initialize()->void:_run.call_deferred()
func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failures+=1;push_error("B11_WARDROBE_FAIL "+label)
	return ok
func finish()->void:
	print("B11_WARDROBE_NATIVE checks=",checks," failures=",failures," originals=",originals," source=",git_sha)
	quit(0 if failures==0 else 1)
func frames(n:int=3)->void:
	for i in range(n):await process_frame
func snap(name:String)->void:
	if out.is_empty():return
	await RenderingServer.frame_post_draw
	var im:Image=root.get_texture().get_image()
	if check(im!=null and im.get_size()==Vector2i(1920,1080) and im.save_png(out.path_join(name+".png"))==OK,"actual original frame "+name):originals+=1

func digest(t:Texture2D)->String:
	var im:Image=t.get_image()
	if im.is_compressed():im.decompress()
	return im.get_data().hex_encode().sha256_text()
func _gear_fixture(a:Dictionary)->void:
	a.level=100
	a.donated=E.VIP_THRESHOLDS[10]
	a.vip=10
	a.tower=100
	for i in range(5):
		a.progress[str(i)]=4
		a.progress["elite_%d"%i]=4
		a.progress["heroic_%d"%i]=4
	for i in range(10):E.record_raid_achievement(a,2,"b11-c04-fixture-raid-"+str(i))
	E.record_season_achievement(a,1,1,20)

func _source_geometry()->void:
	var seen:Dictionary={}
	for p in W.SOURCE_POINTS:
		var source:Texture2D=Art._asset(p)
		var im:Image=source.get_image()
		if im.is_compressed():im.decompress()
		var raw:Vector2=W.source_point(p,source.get_size())
		check(im.get_pixel(roundi(raw.x),roundi(raw.y)).a>=.9,"real opaque shoulder source "+str(p))
	for spec in WINGS:
		var style:String=spec[1]
		var tex:Texture2D=Art._asset("b11_wardrobe_wing_"+style)
		if not check(tex!=null and tex.get_size()==Vector2(896,896),"exact distinct source "+style):continue
		var im:Image=tex.get_image()
		if im.is_compressed():im.decompress()
		var hash:String=digest(tex)
		check(not seen.has(hash) and im.get_pixel(448,448).a>=.9,"opaque central clasp and distinct raster "+style)
		seen[hash]=true
		check(im.get_pixel(0,0).a==0.0 and im.get_pixel(895,895).a==0.0,"transparent padded edge "+style)
	check(Panels.DATA.size()==49 and seen.size()==8,"all 49 historical exact worn atlases and eight independent new variants")

func _hero_preview(actor:Dictionary)->bool:
	var expected:Texture2D=Glow.hero(actor,520,int(actor.avatar))
	for n in ui.find_children("*","TextureRect",true,false):
		if n.has_meta("hero_preview_nominal") and n.is_visible_in_tree() and n.texture==expected:
			var dims:Vector2=expected.get_size()
			var mask:Texture2D=Art.weapon_mask(actor,520,int(actor.avatar))
			return (mask==null or mask.get_size()==dims) and n.size.x>0 and n.size.y>0
	return false

func _rig_geometry(actor:Dictionary)->void:
	var host:=Node2D.new();root.add_child(host)
	var sp:=Sprite2D.new();host.add_child(sp)
	var rig:=Rig.new();host.add_child(rig)
	sp.scale=Vector2(.5,.5);var n:int=290
	sp.texture=Art.base_sprite(actor,n,int(actor.avatar))
	G.plant(sp,actor,n,"idle",Vector2(31,19))
	rig.configure(actor,n,false,sp)
	for pose in ["idle","attack"]:
		sp.texture=Art.base_sprite(actor,n,int(actor.avatar)) if pose=="idle" else Art.sprite_pose(actor,pose,n,int(actor.avatar))
		for flipped in [false,true]:
			sp.flip_h=flipped
			G.plant(sp,actor,n,pose,Vector2(31,19));G.set_lean(sp,.19 if not flipped else -.19)
			rig._sync_body()
			var frame:Dictionary=Art.wardrobe_wing_frame(actor,n,int(actor.avatar),pose)
			var local:Vector2=Vector2(frame.root_canvas)-Vector2(frame.canvas_size)*.5
			if flipped:local.x=-local.x
			var root_pos:Vector2=sp.transform*local
			var actual:Vector2=rig.transform*rig.wing.position
			check(rig.wing.visible and rig.wing.texture==frame.texture and rig.wing.flip_h==flipped and root_pos.distance_to(actual)<=.01,"mirrored actual current pose hinge "+pose+" "+str(flipped))
			check(G.planted_error(sp)<=.05 and sp.texture.get_size()==Vector2(frame.canvas_size),"actual sole and padded canvas "+pose+" "+str(flipped))
			var old:Vector2=rig.wing.position
			rig._process(.48)
			check(old.distance_to(rig.wing.position)<=.001 and absf(rig.wing.scale.x-1.0)>.001,"flap moves wing without removing hinge "+pose+" "+str(flipped))
	host.queue_free()

func _run()->void:
	Engine.max_fps=60
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
		if arg.begins_with("--source-sha="):git_sha=arg.trim_prefix("--source-sha=")
	var data:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var expected:String=OS.get_environment("RUBEZH_UI_QA_XDG").simplify_path()
	if not check(expected.is_absolute_path() and expected==data and ProjectSettings.globalize_path("user://").simplify_path().begins_with(expected.trim_suffix("/")+"/"),"isolated QA-only namespace"):finish();return
	if not out.is_empty() and not check(out.is_absolute_path() and DisplayServer.get_name()!="headless" and DirAccess.make_dir_recursive_absolute(out)==OK,"native graphical renderer"):finish();return
	game=root.get_node("Game")
	if not check(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null,"clean solo world"):finish();return
	game.save_enabled=false;game.activity_worker_count=1;game.set_process(false)
	root.borderless=true;root.size=Vector2i(1920,1080);root.position=Vector2i.ZERO
	if not check(change_scene_to_file("res://scenes/main.tscn")==OK,"real Main launch"):finish();return
	await frames(5);ui=current_scene
	if not check(game.create_character("QA Рубеж",0,"archer","QA Frontier","sandbox",29061).get("ok",false) and game.npcs.size()==1000,"actual new world 1000 NPC"):finish();return
	game.set_speed(0);await frames(3)
	_source_geometry()
	var a:Dictionary=game.player
	var no_wing:Dictionary=a.duplicate(true)
	no_wing.cosmetic_equipped.wing="wing_vip10";no_wing.vip=10
	check(Art.wardrobe_wing_frame(no_wing,290).is_empty(),"fake VIP selection never gains wings")
	_gear_fixture(a)
	var tier:int=E.gear_visual_tier(a)
	check(tier<5,"fixture is below baked-in wing tier, actual equipment unchanged")
	var equip_before:Dictionary=a.equipment.duplicate(true)
	var qa:Variant=load("res://scripts/game_visual_qa.gd").new(game)
	var seen:Dictionary={}
	ui.wardrobe_slot="wing";ui._go("wardrobe");await frames(3)
	for spec in WINGS:
		var id:String=spec[0];var style:String=spec[1]
		var action:Dictionary=game.equip_cosmetic("wing",id)
		if action.get("ok",false) and action.has("job_id"):action=qa._qa_finish(action)
		if not check(action.get("ok",false) and a.cosmetic_equipped.wing==id and a.equipment==equip_before and E.gear_visual_tier(a)==tier,"actual equip action "+style):finish();return
		ui._go("wardrobe");await frames(3)
		var frame:Dictionary=Art.wardrobe_wing_frame(a,520,int(a.avatar))
		if not check(not frame.is_empty() and frame.style==style and _hero_preview(a),"actual Main wardrobe hero uses exact selected style "+style):finish();return
		var tex:Texture2D=Art.normalized_hero(a,520,int(a.avatar))
		var hash:String=digest(tex);check(not seen.has(hash),"distinct actual composite "+style);seen[hash]=true
		var im:Image=frame.texture.get_image()
		if im.is_compressed():im.decompress()
		var used:Rect2i=im.get_used_rect()
		var draw_pos:=Vector2i((Vector2(frame.root_canvas)-frame.texture.get_size()*.5).round())
		var bounds:=Rect2i(draw_pos+used.position,used.size)
		check(Rect2i(Vector2i.ZERO,Vector2i(frame.canvas_size)).encloses(bounds),"no clipped real layer "+style)
		await snap("wardrobe_"+style)
	_rig_geometry(a)
	# Exact canonical Combat result; actual production Main and Team replay.
	var rng:=RandomNumberGenerator.new();rng.seed=90761
	var replay:Dictionary=C.fight(a,C.enemy(0,1),rng,true)
	if not check(not replay.get("initial_units",[]).is_empty(),"canonical replay") :finish();return
	ui.set("battle_speed",1);ui.call("_on_battle",replay);await frames(3)
	var b:Variant=ui.get("active_battle")
	if not check(is_instance_valid(b) and is_instance_valid(b.team_view),"actual Main replay mounted"):finish();return
	var view:Variant=b.team_view
	var sp:Sprite2D=view.bodies[0].get_node("BaseSprite")
	var rig:Node2D=view.bodies[0].get_node("EquippedCosmetics")
	if not check(is_instance_valid(rig.wing) and rig.wing.visible and rig._body==sp,"actual battle rig attached to actual sprite"):finish();return
	await snap("wardrobe_battle_idle")
	var observed:bool=false;var deadline:int=Time.get_ticks_msec()+15000
	while view.running and Time.get_ticks_msec()<deadline:
		await process_frame
		if str(sp.get_meta("ground_pose","idle"))!="attack":continue
		if rig._pose!="attack":continue
		observed=G.planted_error(sp)<=.05 and rig.wing.visible and rig.wing.position.distance_to(rig._wing_root)<=.01
		if observed:await snap("wardrobe_battle_attack")
		break
	check(observed,"actual canonical Archer attack keeps feet and wardrobe hinge")
	if is_instance_valid(b):b.skip()
	check(not FileAccess.file_exists(game.save_path),"no save written")
	check(out.is_empty() or originals==10,"ten original native screenshots")
	finish()
