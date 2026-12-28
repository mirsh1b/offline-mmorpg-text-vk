extends SceneTree
## Focused actual Main/art mapping. Every reward and replay is resolved by
## the normal scheduler in a dedicated fixture world, not synthetic events.
## Later progression is explicitly staged for the late-dungeon screenshot.
const Art=preload("res://scripts/art.gd")
const C=preload("res://scripts/combat.gd")
const E=preload("res://scripts/economy.gd")
const Pack=preload("res://scripts/pack_reveal.gd")
const Grounded=preload("res://scripts/grounded_actor_visual.gd")
const Floor=preload("res://scripts/arena_floor_projection.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const SPECS=[
	[0,2,"goblin_archer","assassin",Vector2i(1145,1374),Rect2i(81,132,1036,1138),"forest"],
	[0,3,"goblin_shaman","mage",Vector2i(1307,1203),Rect2i(65,72,1121,1080),"forest"],
	[4,2,"dragon_guard","warrior",Vector2i(1281,1228),Rect2i(198,0,928,1205),"boss"],
	[4,3,"dragon_mage","mage",Vector2i(1199,1312),Rect2i(117,92,879,1145),"boss"],
]
var checks:int=0
var failures:int=0
var clicks:int=0
var pngs:int=0
var out:String=""
var git_sha:String=""
var game:Node
var ui:Control
var qa:Variant
func _initialize()->void:_run.call_deferred()
func check(ok:bool,label:String,detail:Variant="")->bool:
	checks+=1
	if not ok:failures+=1
	print("CHECK ","PASS" if ok else "FAIL"," ",label," | ",detail)
	return ok
func finish()->void:
	print("BETA10_ORIGINAL_ART checks=",checks," failures=",failures," actual_gui_clicks=",clicks," native_pngs=",pngs," source=",git_sha)
	quit(0 if failures==0 else 1)
func frames(n:int=2)->void:
	for i in n:await process_frame
func snap(name:String)->void:
	if out.is_empty():return
	await RenderingServer.frame_post_draw
	var im:Image=root.get_texture().get_image()
	if check(im!=null and im.get_size()==Vector2i(1920,1080) and im.save_png(out.path_join(name+".png"))==OK,"raw native Main frame "+name,root.size):pngs+=1
func digest(im:Image)->String:
	if im==null:return ""
	if im.is_compressed():im.decompress()
	return im.get_data().hex_encode().sha256_text()
func tex_digest(t:Texture2D)->String:
	return digest(t.get_image()) if t!=null else ""
func approx_bbox(im:Image,y_min:int=0)->Rect2i:
	var l:int=im.get_width();var t:int=im.get_height();var r:int=-1;var b:int=-1
	for y in range(y_min,im.get_height()):
		for x in im.get_width():
			if im.get_pixel(x,y).a>=.42:
				l=mini(l,x);r=maxi(r,x);t=mini(t,y);b=maxi(b,y)
	return Rect2i(l,t,r-l+1,b-t+1) if r>=l else Rect2i()
func has_tex(n:Node,t:Texture2D)->bool:
	if n is TextureRect and n.is_visible_in_tree() and n.texture==t:return true
	for c in n.get_children():
		if has_tex(c,t):return true
	return false
func find_button(n:Node,caption:String,action:String="")->Button:
	if n is Button and n.text==caption and n.is_visible_in_tree() and (action.is_empty() or n.get_meta("timed_action","")==action):return n
	for c in n.get_children():
		var hit:Button=find_button(c,caption,action)
		if hit!=null:return hit
	return null
func find_meta(n:Node,key:String,value:Variant)->Node:
	if n.has_meta(key) and n.get_meta(key)==value and (not n is CanvasItem or n.is_visible_in_tree()):return n
	for c in n.get_children():
		var hit:Node=find_meta(c,key,value)
		if hit!=null:return hit
	return null
func find_reveal(n:Node)->Variant:
	if n.get_script()==Pack:return n
	for c in n.get_children():
		var r:Variant=find_reveal(c)
		if r!=null:return r
	return null
func press(b:Button,label:String)->bool:
	if not check(is_instance_valid(b) and b.is_visible_in_tree() and not b.disabled,"available "+label):return false
	if ui.center.is_ancestor_of(b):
		ui.center_scroll.ensure_control_visible(b);await frames(2)
	if not check(is_instance_valid(b),"still live "+label):return false
	var pos:Vector2=b.get_global_rect().get_center()
	var receipt:Array=[0]
	b.pressed.connect(func():receipt[0]+=1,CONNECT_ONE_SHOT)
	var motion=InputEventMouseMotion.new();motion.position=pos;motion.global_position=pos
	root.push_input(motion,true);await frames(1)
	for down in [true,false]:
		var e=InputEventMouseButton.new();e.position=pos;e.global_position=pos;e.button_index=MOUSE_BUTTON_LEFT;e.pressed=down
		root.push_input(e,true);await frames(1)
	await frames(2)
	if receipt[0]==1:clicks+=1
	return check(receipt[0]==1,"one real pointer "+label,pos)
func state_hash()->String:
	return var_to_str([game.player,game.rng.state,game.time_min,game.last_battle]).sha256_text()
func source_art()->bool:
	var market:Texture2D=Art.background("shop");var tower:Texture2D=Art.background("tower")
	check(market.resource_path.ends_with("/background_shop_painted.png") and market.get_size()==Vector2(1881,836) and Art.background("city")!=market,"actual market source distinct from approved city")
	check(Art.background("packs")==market and Art.background("vip")==market and Art.background("inventory")==market,"existing semantic shop family uses source")
	check(tower.resource_path.ends_with("/background_tower_painted.png") and tower.get_size()==Vector2(1881,836) and Art.background("boss")!=tower,"actual tower source distinct from dragon lair")
	var atlas:Texture2D=Art._asset("chest_painted")
	if not check(atlas!=null and atlas.get_size()==Vector2(1774,887),"actual imported paired transparent chest atlas"):return false
	var chest_hashes:Dictionary={}
	for rid in range(6):
		var a:Texture2D=Art.chest(rid,false,288);var b:Texture2D=Art.chest(rid,true,288)
		var ai:Image=a.get_image();var bi:Image=b.get_image()
		var ac:Rect2i=approx_bbox(ai);var bc:Rect2i=approx_bbox(bi)
		var low_a:Rect2i=approx_bbox(ai,162);var low_b:Rect2i=approx_bbox(bi,162)
		check(ai.get_size()==Vector2i(288,216) and bi.get_size()==ai.get_size() and tex_digest(a)==tex_digest(Art._painted_chest(rid,false,288)) and tex_digest(b)==tex_digest(Art._painted_chest(rid,true,288)),"rarity %d actual painted path not fallback"%rid)
		check(bc.position.y<ac.position.y-35 and absi(low_a.end.y-low_b.end.y)<=1 and absi(low_a.position.x-low_b.position.x)<=1 and absi(low_a.end.x-low_b.end.x)<=1 and ac.position.x>0 and bc.end.x<288,"same anchored lower body, real lifted lid and unclipped frame %d"%rid,[ac,bc,low_a,low_b])
		chest_hashes[tex_digest(a)]=true
	check(chest_hashes.size()==6,"six actual distinct rarity-tinted chest pixels")
	for spec in SPECS:
		var actor:Dictionary=C.enemy(spec[0],spec[1]);var key:String=spec[2]
		var raw:Texture2D=Art._asset("enemy_"+key);var fitted:Texture2D=Art._generated_unit(key,0,"idle")
		if not check(actor.art_variant==key and actor.class_id==spec[3] and actor.is_enemy and raw!=null and raw.get_size()==Vector2(spec[4]) and fitted!=null,"canonical enemy identity + exact imported original "+key,actor.nick):return false
		var raw_image:Image=raw.get_image()
		if raw_image.is_compressed():raw_image.decompress()
		var expected:Image=raw_image.get_region(spec[5])
		var shape:Texture2D=Art.base_sprite(actor,290,0)
		var vis:Rect2i=approx_bbox(shape.get_image())
		check(fitted.get_size()==Vector2(spec[5].size) and tex_digest(fitted)==digest(expected) and vis.size.y>=238 and vis.position.x>0 and vis.end.x<290 and vis.end.y<=290,"exact authored crop, actual fitted visible sprite "+key,[fitted.get_size(),vis])
		check(tex_digest(shape)!=tex_digest(Art.base_sprite(Art._unit_family(key),290,0)),"different pixels from old family fallback "+key)
	check(Art._generated_unit("world_boss",0,"idle")==Art._asset("enemy_dragon"),"approved existing ancient dragon untouched")
	return failures==0
func inspect_replay(result:Dictionary,key:String,klass:String,scene:String,expected_enemy_id:String)->bool:
	if not check(result.get("ok",false) and result.get("events",[]).size()>0 and result.get("canonical_job_id","")!="" and Worker.digest(ui.battle_result)==Worker.digest(result),"canonical settled combat + exact Main replay result "+key,result.get("error","")):return false
	await frames(2)
	var view:Variant=ui.active_battle
	if not check(is_instance_valid(view) and is_instance_valid(view.team_view),"actual battle renderer "+key):return false
	view.set_speed(.50)
	var field:TeamBattleView=view.team_view
	var id:int=-1
	for row_id in field.rows:
		if field.rows[row_id].get("side",-1)==1 and field.rows[row_id].get("id","")==expected_enemy_id:id=int(row_id)
	if not check(id>=0 and field.rows[id].get("class_id","")==klass and field.rows[id].get("art_variant","")==key,"canonical enemy id/variant/class rendered "+key,expected_enemy_id):return false
	var row:Dictionary=field.rows[id];var body:Node2D=field.bodies[id];var sprite:Sprite2D=body.get_node("BaseSprite")
	var shadow:Node2D=body.get_node_or_null("GroundContactShadow") as Node2D
	var nominal:int=roundi(float(field.sizes[id])*2.0)
	check(sprite.texture==Art.base_sprite(row,nominal,int(row.get("avatar",0))) and sprite.flip_h and sprite.scale.is_equal_approx(Vector2(.5,.5)),"actual battle sprite source and facing "+key,nominal)
	check(float(sprite.get_meta("foot_alpha",0.0))>=.42 and sprite.get_meta("foot_source","")=="raster_opaque_sole" and Grounded.planted_error(sprite)<=.05 and shadow!=null and shadow.position.distance_to(sprite.transform*Vector2(sprite.get_meta("foot_offset"))+Vector2(0,.8))<=.08,"opaque grounded sole and attached actual contact shadow "+key,[sprite.get_meta("foot_alpha",0.0),Grounded.planted_error(sprite)])
	check(field._ground_scene==scene and field.stage.background==Art.background(scene) and Floor.duel_corridor(field.positions[id],field.arena_dimensions(),scene),"actual background + valid exact fighting floor "+key,[scene,field.positions[id]])
	var before:String=state_hash()
	await snap("art_battle_"+key)
	check(state_hash()==before,"rendering replay changes no gameplay or RNG "+key)
	return failures==0

func _run()->void:
	Engine.max_fps=60
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
		if arg.begins_with("--source-sha="):git_sha=arg.trim_prefix("--source-sha=")
	var data:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var expected:String=OS.get_environment("RUBEZH_UI_QA_XDG").simplify_path()
	if not check(expected.is_absolute_path() and expected==data and ProjectSettings.globalize_path("user://").simplify_path().begins_with(expected.trim_suffix("/")+"/"),"isolated QA-only namespace"):finish();return
	if not out.is_empty() and not check(out.is_absolute_path() and DisplayServer.get_name()!="headless" and DirAccess.make_dir_recursive_absolute(out)==OK,"native renderer for screenshots only"):finish();return
	game=root.get_node("Game")
	if not check(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null,"fresh standalone world"):finish();return
	game.save_enabled=false;game.activity_worker_count=1;game.set_process(false)
	root.borderless=true;root.size=Vector2i(1920,1080);root.position=Vector2i.ZERO
	if not check(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main launch"):finish();return
	await frames(5);ui=current_scene
	if not check(game.create_character("QA Рубеж",0,"warrior","QA Frontier","f2p",527161).get("ok",false) and game.npcs.size()==1000,"actual solitary fixture world"):finish();return
	game.set_speed(0);await frames(3)
	qa=load("res://scripts/game_visual_qa.gd").new(game)
	if not source_art():finish();return
	for tab in ["shop","auction","vip","packs"]:
		var before:String=state_hash()
		if not await press(ui.nav_buttons.get(tab),"Main "+tab):finish();return
		check(ui.current_tab==tab and has_tex(ui.center,Art.background("shop")),"actual Main merchant painting "+tab)
		check(state_hash()==before,"opening tab changes no actor/RNG/clock "+tab)
		if tab=="shop":await snap("art_shop")
	if not await press(find_button(ui.center,"×1","open_pack"),"actual free chest ×1"):finish();return
	var active:Dictionary=game.activity_status("player").get("active",{})
	if not check(active.get("kind")=="pack_open" and active.get("job_id","")!="","real timed free pack reservation"):finish();return
	var settled:Dictionary=qa._qa_finish({"ok":true,"job_id":active.job_id})
	await frames(2)
	var reveal:Variant=find_reveal(ui.modal) if is_instance_valid(ui.modal) else null
	if not check(settled.get("ok",false) and reveal!=null and reveal.items==settled.get("items",[]) and not reveal.items.is_empty(),"actual awarded items drive Main pack reveal",settled.get("error","")):finish();return
	var highest:int=0
	var owned_ids:Dictionary={}
	for it in game.player.inventory:owned_ids[str(it.id)]=true
	for it in reveal.items:
		highest=maxi(highest,Art.rarity_index(it.rarity))
		check(owned_ids.has(str(it.id)),"reward is already owned before reveal")
	if not check(reveal.highest==highest and not reveal._stage.opened and reveal._stage.chest.texture==Art.chest(highest,false,288) and reveal._stage.chest.texture_filter==CanvasItem.TEXTURE_FILTER_LINEAR,"actual closed high-resolution chest + honest rarity"):finish();return
	var before_pack_frame:String=state_hash()
	await snap("art_chest_closed")
	var limit:int=Time.get_ticks_msec()+5000
	while not reveal._stage.opened and Time.get_ticks_msec()<limit:await process_frame
	if not check(reveal._stage.opened and reveal._stage.chest.texture==Art.chest(highest,true,288) and reveal._stage.rarity==highest,"real lid transition on same actual reward"):finish();return
	var particle_ok:bool=false
	for node in reveal._stage.get_children():
		if node is GPUParticles2D and node.texture==Art.spark_texture() and node.texture_filter==CanvasItem.TEXTURE_FILTER_LINEAR and node.material==Art.additive_material():particle_ok=true
	check(particle_ok,"real soft additive glint particles, not enlarged square pixels")
	await snap("art_chest_opened")
	while not reveal.complete and Time.get_ticks_msec()<limit:await process_frame
	check(reveal.complete and reveal._cards.size()==reveal.items.size() and state_hash()==before_pack_frame,"reveal presents only awarded owned items, no state/RNG changes")
	if not await press(find_button(ui.modal,"Продолжить"),"close real reveal"):finish();return
	# Explicit fixture unlock, not claimed natural play progression. All five
	# battles below still pass the ordinary scheduler and exact Combat result.
	game.player.level=24
	game.player.progress={C.progress_key("normal",0):3,C.progress_key("normal",4):3}
	game.changed.emit();await frames(2)
	if not await press(ui.nav_buttons.get("dungeon"),"actual dungeon catalog"):finish();return
	for spec in SPECS:
		var actor:Dictionary=C.enemy(spec[0],spec[1])
		if ui.current_tab!="dungeon":ui._go("dungeon");await frames(2)
		if ui.selected_dungeon!=spec[0]:
			if not await press(find_button(ui.center,C.dungeons()[spec[0]].name),"actual dungeon family "+str(spec[0])):finish();return
		var stage_card:Node=find_meta(ui.center,"campaign_stage",spec[1])
		check(stage_card!=null and has_tex(stage_card,Art.portrait(actor,100,0)),"actual dungeon card uses exact new portrait "+str(spec[2]))
		var ticket:Dictionary=game.player_dungeon(spec[0],spec[1],false)
		if not check(ticket.get("ok",false) and ticket.get("job_id","")!="","canonical dungeon reservation "+str(spec[2]),ticket.get("error","")):finish();return
		var result:Dictionary=qa._qa_finish(ticket)
		if not await inspect_replay(result,spec[2],spec[3],spec[6],actor.id):finish();return
	# The navigation shell is deliberately hidden during an actual replay.
	if not await press(find_button(ui.center,"‹ Вернуться"),"actual replay Back"):finish();return
	if not await press(ui.nav_buttons.get("tower"),"actual tower catalog"):finish();return
	check(ui.current_tab=="tower" and has_tex(ui.center,Art.background("tower")),"actual tower painting in Main catalog")
	var tower_enemy:Dictionary=C.tower_enemy(1);var ticket:Dictionary=game.player_tower(1,false)
	if not check(ticket.get("ok",false) and ticket.get("job_id","")!="","actual tower reservation",ticket.get("error","")):finish();return
	var result:Dictionary=qa._qa_finish(ticket)
	if not await inspect_replay(result,"tower_guard",tower_enemy.class_id,"tower",tower_enemy.id):finish();return
	check(not game.save_enabled and not FileAccess.file_exists(game.save_path),"no real or test save written")
	finish()
