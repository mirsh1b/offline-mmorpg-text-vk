extends SceneTree
## One bounded real Main/profile/replay journey. Synthetic fixture uses the
## production world's actual NPC, generated physical owned gear, actual equip
## and enhancement APIs. No real save, no screenshots from a mocked gallery.
const E=preload("res://scripts/economy.gd")
const Art=preload("res://scripts/art.gd")
const Proof=preload("res://scripts/worn_slot_appearance.gd")
const Inlays=preload("res://scripts/worn_slot_compositor.gd")
const Panels=preload("res://scripts/worn_slot_panels.gd")
const Combat=preload("res://scripts/combat.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Glow=preload("res://scripts/weapon_glow.gd")
const Grounded=preload("res://scripts/grounded_actor_visual.gd")
const Fixture=preload("res://tests/beta6_earned_outfit_capture.gd")
var checks:int=0
var failures:int=0
var frames_saved:int=0
var output:String=""
var source_sha:String=""
var game:Node
var ui:Control

func _initialize()->void:_run.call_deferred()
func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failures+=1;push_error("BETA8_WORN_FAIL "+label)
	return ok
func finish()->void:
	print("BETA8_WORN_SLOT checks=",checks," failures=",failures," native_pngs=",frames_saved," source=",source_sha)
	quit(0 if failures==0 else 1)
func frames(n:int=3)->void:
	for i in range(n):await process_frame
func digest(t:Texture2D)->String:
	return t.get_image().get_data().hex_encode().sha256_text() if is_instance_valid(t) else ""

func _item(a:Dictionary,rng:RandomNumberGenerator,slot:String,rarity:int,receipt:String,equip_now:bool)->Dictionary:
	var weights:Array=[0,0,0,0,0,0];weights[rarity]=100
	var item:Dictionary=E.generate_item(60,weights,rng,"Изолированная QA экипировка",slot,"berserker")
	if int(item.rarity)!=rarity or not E.assign_reward_item(a,item,receipt).get("ok",false):return {}
	if equip_now and not E.equip(a,str(item.id)).get("ok",false):return {}
	return item

func _prepare(a:Dictionary,rng:RandomNumberGenerator)->Dictionary:
	a["level"]=65;a["tower"]=60;a["gold"]=1000000000
	for slot in ["wing","aura","weapon_skin","frame"]:
		if not E.equip_cosmetic(a,slot,slot+"_none").get("ok",false):return {}
	for slot in E.SLOTS:
		var item:Dictionary=_item(a,rng,slot,0 if slot=="chest" else 4,"qa:b8:worn:before:"+slot,true)
		if not check(not item.is_empty(),"actual owned/equipped "+slot):return {}
	var legendary:Dictionary=_item(a,rng,"chest",4,"qa:b8:worn:legendary",false)
	if not check(not legendary.is_empty(),"actual legendary chest in bag only"):return {}
	var id:String=str(a.equipment.weapon.id)
	if not check(E.gear_visual_tier(a)==4 and Fixture._upgrade_to(a,id,10,rng,true) and Glow.level(a)==10,"actual unchanged tier4, enhancement +10 and earned wing"):return {}
	return legendary

func _source_difference(name:String,before:int,after:int)->bool:
	var source:Texture2D=Art._asset(name)
	var weapon:Texture2D=Art._asset(name+"_weapon_mask")
	var data:Array=Panels.DATA[name]
	if not check(source!=null and weapon!=null,"exact approved source/weapon for "+name):return false
	var orig:Image=source.get_image().duplicate();orig.convert(Image.FORMAT_RGBA8)
	var common:Image=orig.duplicate();var legendary:Image=orig.duplicate()
	if not check(Inlays.apply(common,name,before) and Inlays.apply(legendary,name,after),"actual native compositor accepted exact pose "+name):return false
	var atlas:Image=Inlays._atlas(name,Vector2i(data[1][0],data[1][1]))
	if not check(atlas!=null,"exact decoded source-aligned atlas "+name):return false
	var expected:=Image.create_empty(orig.get_width(),orig.get_height(),false,Image.FORMAT_RGBA8)
	var all_mask:=Image.create_empty(orig.get_width(),orig.get_height(),false,Image.FORMAT_RGBA8)
	for p in data[2]:
		var used:=Rect2i(0,p[5],p[3],p[4])
		all_mask.blit_rect_mask(atlas,atlas,used,Vector2i(p[1],p[2]))
		if int(p[0])==1:expected.blit_rect_mask(atlas,atlas,used,Vector2i(p[1],p[2]))
	var wa:Image=weapon.get_image().duplicate();wa.convert(Image.FORMAT_RGBA8)
	var old:PackedByteArray=orig.get_data();var a:PackedByteArray=common.get_data();var b:PackedByteArray=legendary.get_data()
	var mask:PackedByteArray=expected.get_data();var all_pixels:PackedByteArray=all_mask.get_data();var blade:PackedByteArray=wa.get_data()
	var changed:int=0;var outside:int=0;var alpha_changed:int=0;var blade_changed:int=0;var original_outside:int=0
	for i in range(0,a.size(),4):
		if a[i+3]!=old[i+3] or b[i+3]!=old[i+3]:alpha_changed+=1
		var diff:bool=a[i]!=b[i] or a[i+1]!=b[i+1] or a[i+2]!=b[i+2]
		var changed_from_source:bool=a[i]!=old[i] or a[i+1]!=old[i+1] or a[i+2]!=old[i+2] or b[i]!=old[i] or b[i+1]!=old[i+1] or b[i+2]!=old[i+2]
		if changed_from_source and all_pixels[i+3]==0:original_outside+=1
		if diff:
			changed+=1
			if mask[i+3]==0:outside+=1
		if changed_from_source and blade[i+3]>0:blade_changed+=1
	var wrong:=Image.create_empty(31,37,false,Image.FORMAT_RGBA8)
	var wrong_bytes:PackedByteArray=wrong.get_data()
	var mismatch:bool=not Inlays.apply(wrong,name,after) and wrong.get_data()==wrong_bytes
	print("BETA8_WORN_SOURCE ",name," chest_pixels=",changed," outside_chest=",outside," outside_all=",original_outside," alpha_changed=",alpha_changed," original_blade_changed=",blade_changed," mismatch_preserved=",mismatch)
	return check(changed>=100 and outside==0 and original_outside==0 and alpha_changed==0 and blade_changed==0 and mismatch,"exact original alpha/face/wings/blade and outside actual chest source mask "+name)

func _save(name:String)->bool:
	var im:Image=root.get_texture().get_image()
	var path:String=output.path_join(name+".png")
	if not check(im!=null and im.get_size()==Vector2i(1920,1080) and im.save_png(path)==OK,"actual original native screenshot "+name):return false
	frames_saved+=1
	print("BETA8_WORN_NATIVE_FRAME ",path," renderer=",RenderingServer.get_video_adapter_name())
	return true

func _profile(a:Dictionary,label:String)->bool:
	ui.call("_profile",str(a.id));ui.set("profile_section","overview");ui.call("_render_center")
	await frames(3)
	var preview:TextureRect
	for n in ui.find_children("*","TextureRect",true,false):
		var rect:=n as TextureRect
		if rect!=null and rect.has_meta("hero_preview_nominal") and rect.is_visible_in_tree() and rect.texture==Glow.hero(a,520,int(a.avatar)):preview=rect;break
	if not check(is_instance_valid(preview) and str(ui.get("selected_profile"))==str(a.id),"actual profile shows exact shared renderer "+label):return false
	await RenderingServer.frame_post_draw
	return _save(label)

func _run()->void:
	Engine.max_fps=60
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):output=arg.trim_prefix("--out=")
		if arg.begins_with("--source-sha="):source_sha=arg.trim_prefix("--source-sha=")
	var xdg:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var expected:String=OS.get_environment("RUBEZH_UI_QA_XDG").simplify_path()
	var user_root:String=ProjectSettings.globalize_path("user://").simplify_path()
	if not check(expected.is_absolute_path() and expected==xdg and user_root.begins_with(expected.trim_suffix("/")+"/") and output.is_absolute_path(),"explicit isolated QA save namespace and output"):finish();return
	if not check(DisplayServer.get_name()!="headless" and DirAccess.make_dir_recursive_absolute(output)==OK,"actual graphical renderer"):finish();return
	game=root.get_node("Game")
	if not check(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null,"fresh standalone QA world"):finish();return
	game.save_enabled=false;game.activity_worker_count=1;game.set_process(false)
	root.borderless=true;root.size=Vector2i(1920,1080);root.position=Vector2i.ZERO
	if not check(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main scene"):finish();return
	await frames(5);ui=current_scene
	var made:Dictionary=game.create_character("QA Рубеж",0,"warrior","QA Frontier","sandbox",62051)
	if not check(made.get("ok",false) and game.npcs.size()==1000,"one actual 1000 NPC fixture world"):finish();return
	game.set_speed(0)
	var a:Dictionary={}
	for actor in game.npcs:
		if actor.get("class_id")=="berserker" and int(actor.get("avatar",-1))==0:a=actor;break
	if not check(not a.is_empty(),"actual NPC Berserker in isolated world"):finish();return
	var rng:=RandomNumberGenerator.new();rng.seed=57385042
	var legendary:Dictionary=_prepare(a,rng)
	if legendary.is_empty():finish();return
	var common:Dictionary=a.equipment.chest.duplicate(true)
	var before:int=Proof.capture(a)
	if not check(Proof.digit(before,1)==1 and Proof.proof(Worker.project_actor(a))==before,"actual common chest and worker proof; bag legendary does not override"):finish();return
	var invalid:Dictionary=a.duplicate(true);invalid.equipment.chest.owner_id="different"
	check(Proof.digit(Proof.capture(invalid),1)==0,"foreign owner cannot fake worn rarity")
	invalid=a.duplicate(true);invalid.equipment.chest.erase("origin_raw_id")
	check(Proof.digit(Proof.capture(invalid),1)==0,"unproved legacy physical ID stays original")
	invalid=a.duplicate(true);invalid.equipment.gloves=invalid.equipment.chest.duplicate(true)
	check(Proof.digit(Proof.capture(invalid),1)==0 and Proof.digit(Proof.capture(invalid),2)==0,"duplicate physical ID grants neither worn slot")
	invalid=a.duplicate(true);invalid["worn_slot_appearance"]=2400
	check(Proof.proof(invalid)==before and Proof.proof({"class_id":"berserker","gear_visual_tier":4})==0,"live authority over compact cache; old no-proof replay stays original")
	var n:String=Art.hero_asset_key(a,4)
	var idle_layout:Dictionary=Art.hero_render_layout(a,520,0,"idle")
	var attack_layout:Dictionary=Art.hero_render_layout(a,290,0,"attack")
	var idle_before:String=digest(Art.normalized_hero(a,520,0));var attack_before:String=digest(Art.sprite_pose(a,"attack",290,0))
	var portrait_before:String=digest(Art.portrait(a,180,0));var roster_before:String=digest(Art.roster_portrait(a,260,0))
	var blade_before:String=digest(Art.weapon_mask(a,520,0));var blade_attack_before:String=digest(Art.weapon_mask(a,290,0,"attack"))
	var wing:String=Art._gear_wing_variant(a,n)
	if not await _profile(a,"beta8-worn-common-profile"):finish();return
	# Actual canonical battle is resolved while common chest is worn; later
	# live equipment changes cannot alter this already recorded replay.
	var foe:Dictionary=Combat.enemy(0,1)
	var combat_rng:=RandomNumberGenerator.new();combat_rng.seed=629672
	var replay:Dictionary=Combat.fight(a,foe,combat_rng,true).duplicate(true)
	if not check(not replay.get("initial_units",[]).is_empty() and replay["initial_units"][0].get("worn_slot_appearance",0)==before and replay["units"][0].get("worn_slot_appearance",0)==before and replay["a"].get("worn_slot_appearance",0)==before,"actual new canonical detailed replay freezes pre-equip proof"):finish();return
	var had_attack:bool=false;var compact_ok:bool=true
	for ev in replay.get("events",[]):
		if int(ev.get("actor",-1))==0 and str(ev.get("kind","")) in ["attack","miss"]:had_attack=true
		for row in ev.get("units",[]):
			if row.has("worn_slot_appearance"):compact_ok=false
	if not check(had_attack and compact_ok,"actual canonical recorded attack, no per-event worn metadata"):finish();return
	if not check(E.equip(a,str(legendary.id)).get("ok",false) and a.equipment.chest.id==legendary.id and E.find_item(a,str(common.id)).id==common.id,"real equip physically replaces only chest"):finish();return
	var after:int=Proof.capture(a)
	if not check(Proof.digit(after,1)==5 and after-before==4*7 and E.gear_visual_tier(a)==4 and Glow.level(a)==10 and Art._gear_wing_variant(a,n)==wing and Art.hero_render_layout(a,520,0,"idle")==idle_layout and Art.hero_render_layout(a,290,0,"attack")==attack_layout,"same whole-body tier, exact layout/pivot and same earned wings/weapon"):finish();return
	check(digest(Art.normalized_hero(a,520,0))!=idle_before and digest(Art.sprite_pose(a,"attack",290,0))!=attack_before and digest(Art.roster_portrait(a,260,0))!=roster_before and digest(Art.portrait(a,180,0))!=portrait_before,"same-tier actual slot change reaches hero/attack/portrait/roster cache")
	check(digest(Art.weapon_mask(a,520,0))==blade_before and digest(Art.weapon_mask(a,290,0,"attack"))==blade_attack_before,"exact original weapon-only masks unchanged")
	if not _source_difference(n,before,after) or not _source_difference(n+"_attack",before,after):finish();return
	if not await _profile(a,"beta8-worn-legendary-profile"):finish();return
	ui.set("battle_speed",1);ui.call("_on_battle",replay)
	await frames(2)
	var battle:Variant=ui.get("active_battle")
	if not check(is_instance_valid(battle) and is_instance_valid(battle.team_view),"actual Main mounts canonical replay"):finish();return
	var view:Variant=battle.team_view
	if not check(view.rows[0].get("worn_slot_appearance",0)==before,"historical initial proof not current live gear"):finish();return
	var sprite:Sprite2D=view.bodies[0].get_node("BaseSprite")
	var size:int=roundi(float(view.sizes[0])*2)
	var old_attack:Texture2D=Art.sprite_pose(replay.initial_units[0],"attack",size,0)
	var live_attack:Texture2D=Art.sprite_pose(a,"attack",size,0)
	var observed:bool=false;var deadline:int=Time.get_ticks_msec()+15000
	while view.running and Time.get_ticks_msec()<deadline:
		await process_frame
		if is_instance_valid(sprite) and sprite.texture==old_attack and view.active_index==0:
			await RenderingServer.frame_post_draw
			if sprite.texture!=old_attack:continue
			observed=old_attack!=live_attack and view.rows[0].get("worn_slot_appearance",0)==before and Grounded.planted_error(sprite)<=.05
			if observed:_save("beta8-worn-frozen-actual-attack")
			break
	check(observed,"real replay attack frame uses frozen common chest despite legendary live equip")
	if is_instance_valid(battle):battle.skip()
	check(view.rows[0].get("worn_slot_appearance",0)==before,"final replay row preserves initial proof")
	check(Panels.DATA.size()==49 and Art._dynamic_cache_order.size()<=Art.DYNAMIC_CACHE_LIMIT and Inlays._order.size()<=Inlays.ATLAS_CACHE_LIMIT,"all exact poses and bounded compact cache")
	check(frames_saved==3 and not FileAccess.file_exists(game.save_path),"three original native screenshots and no QA save")
	print("BETA8_WORN_FIXTURE actor=",a.id," tier=",E.gear_visual_tier(a)," common_id=",common.id," legendary_id=",legendary.id," before_proof=",before," live_proof=",after," weapon=",a.equipment.weapon.id," rank=",Glow.level(a)," wing=",wing)
	finish()
