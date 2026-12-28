extends SceneTree
## Focused Main-driven journey; optional two original graphical frames on an
## artifact-only runner. This is a deliberately constructed isolated QA world.
const E=preload("res://scripts/economy.gd")
const Art=preload("res://scripts/art.gd")
const Glow=preload("res://scripts/weapon_glow.gd")
const Visual=preload("res://scripts/visual_inspector.gd")
const Proof=preload("res://scripts/worn_slot_appearance.gd")
const Fixture=preload("res://tests/beta6_earned_outfit_capture.gd")
var game:Node
var ui:Control
var checks:int=0
var failures:int=0
var clicks:int=0
var pngs:int=0
var out:String=""

func _initialize()->void:_run.call_deferred()
func check(ok:bool,label:String,detail:Variant="")->bool:
	checks+=1
	if not ok:failures+=1
	print("CHECK ","PASS" if ok else "FAIL"," ",label," | ",detail)
	return ok
func finish()->void:
	print("BETA9_VISUAL_INSPECTOR checks=",checks," failures=",failures," actual_gui_clicks=",clicks," native_pngs=",pngs)
	quit(0 if failures==0 else 1)
func frames(n:int=4)->void:
	for i in n:await process_frame
func by_meta(n:Node,key:String,wanted:Variant=null)->Node:
	if n.has_meta(key) and (wanted==null or n.get_meta(key)==wanted) and (not n is CanvasItem or n.is_visible_in_tree()):return n
	for c in n.get_children():
		var result:Node=by_meta(c,key,wanted)
		if result!=null:return result
	return null
func press(b:Button,label:String)->bool:
	if not check(is_instance_valid(b) and not b.disabled and b.is_visible_in_tree(),"visible enabled "+label):return false
	if ui.center.is_ancestor_of(b):
		ui.center_scroll.ensure_control_visible(b)
		await frames(3)
	if not check(is_instance_valid(b),"still live "+label):return false
	var pos:Vector2=b.get_global_rect().get_center()
	var receipt:Array=[0]
	b.pressed.connect(func():receipt[0]+=1,CONNECT_ONE_SHOT)
	var motion=InputEventMouseMotion.new();motion.position=pos;motion.global_position=pos
	root.push_input(motion,true);await frames(1)
	for down in [true,false]:
		var e=InputEventMouseButton.new();e.position=pos;e.global_position=pos;e.button_index=MOUSE_BUTTON_LEFT;e.pressed=down
		root.push_input(e,true);await frames(1)
	await frames(3)
	if receipt[0]==1:clicks+=1
	return check(receipt[0]==1,"one real pointer "+label,pos)
func save_frame(name:String)->void:
	if out.is_empty():return
	await RenderingServer.frame_post_draw
	var img:Image=root.get_texture().get_image()
	if check(img!=null and img.get_size()==root.size and img.save_png(out.path_join(name+".png"))==OK,"unedited native frame "+name,root.size):pngs+=1
func find_text(n:Node,needle:String)->bool:
	if n is Label and n.is_visible_in_tree() and needle in n.text:return true
	for child in n.get_children():
		if find_text(child,needle):return true
	return false
func digest(t:Texture2D)->String:
	return t.get_image().get_data().hex_encode().sha256_text() if is_instance_valid(t) else ""
func rect_contains(outer:Rect2,inner:Rect2)->bool:
	return outer.grow(1).encloses(inner)
func geometry(comparison:bool)->bool:
	var overlay:Control=ui.modal
	var card:Control=by_meta(overlay,"visual_inspector_frame")
	if not check(is_instance_valid(card) and rect_contains(overlay.get_global_rect(),card.get_global_rect()),"modal frame inside actual UI viewport",[overlay.size,card.size if card!=null else Vector2.ZERO]):return false
	var first:TextureRect=by_meta(overlay,"visual_inspector_texture",0)
	var left:Control=by_meta(overlay,"visual_inspector_stage",0)
	if not check(first!=null and first.texture!=null and first.size.x>0 and rect_contains(left.get_global_rect(),first.get_global_rect()),"entire current texture visible at exact scale",[first.size if first!=null else Vector2.ZERO,left.size]):return false
	var sc:float=float(first.get_meta("visual_inspector_scale",0.0))
	check(sc>0.0 and first.size.is_equal_approx(first.texture.get_size()*sc),"no stretching or per-silhouette crop",sc)
	if comparison:
		var second:TextureRect=by_meta(overlay,"visual_inspector_texture",1)
		var right:Control=by_meta(overlay,"visual_inspector_stage",1)
		if not check(second!=null and second.texture!=null and rect_contains(right.get_global_rect(),second.get_global_rect()),"entire hypothetical texture visible",[second.size if second!=null else Vector2.ZERO,right.size]):return false
		check(is_equal_approx(sc,float(second.get_meta("visual_inspector_scale",0.0))) and second.size.is_equal_approx(second.texture.get_size()*sc),"both exact nominal body scales equal",sc)
		var center_delta:float=absf(first.get_global_rect().get_center().y-second.get_global_rect().get_center().y)
		check(center_delta<=1.0,"same symmetric anatomy/ground pivot",center_delta)
	return true
func _item(a:Dictionary,rng:RandomNumberGenerator,slot:String,rarity:int,level:int,receipt:String,equip_now:bool)->Dictionary:
	var weights:Array=[0,0,0,0,0,0];weights[rarity]=100
	var it:Dictionary=E.generate_item(level,weights,rng,"Изолированная QA экипировка",slot,"berserker")
	if int(it.rarity)!=rarity or not E.assign_reward_item(a,it,receipt).get("ok",false):return {}
	if equip_now and not E.equip(a,str(it.id)).get("ok",false):return {}
	return it
func _run()->void:
	Engine.max_fps=60
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
	var data:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var expected:String=OS.get_environment("RUBEZH_UI_QA_XDG").simplify_path()
	if not check(expected.is_absolute_path() and expected==data and ProjectSettings.globalize_path("user://").simplify_path().begins_with(expected.trim_suffix("/")+"/"),"isolated QA-only namespace"):finish();return
	if not out.is_empty() and not check(out.is_absolute_path() and DisplayServer.get_name()!="headless" and DirAccess.make_dir_recursive_absolute(out)==OK,"native renderer for screenshots only"):finish();return
	game=root.get_node("Game")
	if not check(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null,"fresh standalone world"):finish();return
	game.save_enabled=false;game.activity_worker_count=1;game.set_process(false)
	root.borderless=true;root.size=Vector2i(1920,1080);root.position=Vector2i.ZERO
	if not check(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main"):finish();return
	await frames(5);ui=current_scene
	if not check(game.create_character("QA Рубеж",0,"berserker","QA Frontier","sandbox",62051).get("ok",false) and game.npcs.size()==1000,"actual seeded world / 1000 NPCs"):finish();return
	game.set_speed(0)
	var p:Dictionary=game.player
	p.level=65;p.tower=60;p.gold=1000000000
	for slot in ["wing","aura","weapon_skin","frame"]:
		if not check(E.equip_cosmetic(p,slot,slot+"_none").get("ok",false),"fixture normal wardrobe "+slot):finish();return
	var rng:=RandomNumberGenerator.new();rng.seed=57385042
	for slot in E.SLOTS:
		if not check(not _item(p,rng,slot,0 if slot=="chest" else 4,60,"qa:b9:visual:before:"+slot,true).is_empty(),"physical worn "+slot):finish();return
	var candidate:Dictionary=_item(p,rng,"chest",4,60,"qa:b9:visual:legendary",false)
	if not check(not candidate.is_empty() and E.gear_visual_tier(p)==4 and Fixture._upgrade_to(p,str(p.equipment.weapon.id),10,rng,true) and Glow.level(p)==10,"actual same-tier candidate + actual red blade and earned wing"):finish();return
	var ring:Dictionary=_item(p,rng,"ring",4,60,"qa:b9:visual:ring",false)
	var blocked:Dictionary=_item(p,rng,"chest",4,80,"qa:b9:visual:blocked",false)
	if not check(not ring.is_empty() and not blocked.is_empty(),"real jewelry and too-high-level owned fixture"):finish();return
	var signature:String=var_to_str(p).sha256_text()
	var rng_before:int=game.rng.state
	var activity_before:String=var_to_str(game.activity_data).sha256_text()
	var time_before:float=game.time_min
	var equipped_fixture:Dictionary=p.duplicate(true)
	if not check(E.equip(equipped_fixture,str(candidate.id)).get("ok",false),"independent real Economy.equip on a separate fixture"):finish();return
	check(Proof.capture(equipped_fixture)-Proof.capture(p)==28 and E.gear_visual_tier(equipped_fixture)==4 and Glow.level(equipped_fixture)==10 and Art.wing_caption(equipped_fixture)==Art.wing_caption(p),"one same-tier chest rarity changes; other actual gear/glow/wing held constant")
	var expected_after:String=digest(Glow.hero(equipped_fixture,Visual.RENDER_SIZE,0))
	var expected_current:String=digest(Glow.hero(p,Visual.RENDER_SIZE,0))
	check(expected_after!=expected_current,"actual production renderer changes pixel data for same-tier rarity")
	var duplicate:Dictionary=p.duplicate(true);duplicate.inventory.append(candidate.duplicate(true))
	var foreign:Dictionary=p.duplicate(true)
	for it in foreign.inventory:
		if it.id==candidate.id:it.owner_id="foreign"
	check(Visual.projected_actor(duplicate,str(candidate.id)).is_empty() and Visual.projected_actor(foreign,str(candidate.id)).is_empty() and Visual.projected_actor(p,str(blocked.id)).is_empty() and Visual.projected_actor(p,str(p.equipment.chest.id)).is_empty(),"duplicate, foreign, too-high-level and already worn all refuse")
	await frames(4)
	if not await press(ui.nav_buttons.get("hero"),"Hero tab"):finish();return
	if not await press(by_meta(ui.center,"visual_inspector_current",str(p.id)),"actual Hero look"):finish();return
	if not check(ui.modal!=null and ui.modal.has_meta("visual_inspector"),"actual shared modal opened"):finish();return
	var hero_preview:TextureRect=by_meta(ui.modal,"visual_inspector_texture",0)
	check(hero_preview!=null and digest(hero_preview.texture)==expected_current,"Hero exact same full rendered current gear")
	if not geometry(false):finish();return
	check(float(hero_preview.get_meta("visual_inspector_scale",0.0))*Visual.RENDER_SIZE>=520.0,"materially larger nominal preview than original card")
	await save_frame("beta9-actual-hero-inspector")
	if not await press(by_meta(ui.modal,"visual_inspector_close"),"close Hero look"):finish();return
	if not await press(ui.nav_buttons.get("inventory"),"Inventory tab"):finish();return
	# Stay in the real inventory UI; distinct owned item IDs are actual Button metadata.
	if not await press(by_meta(ui.center,"inventory_item_id",str(candidate.id)),"select actual legendary chest"):finish();return
	if not await press(by_meta(ui.center,"visual_inspector_candidate",str(candidate.id)),"actual compare owned chest"):finish();return
	if not check(ui.modal!=null and ui.modal.get_meta("visual_inspector_item","")==candidate.id and find_text(ui.modal,"НЕ ЭКИПИРОВАНО"),"exact selected item and truthful hypothetical label"):finish();return
	var before_panel:TextureRect=by_meta(ui.modal,"visual_inspector_texture",0)
	var after_panel:TextureRect=by_meta(ui.modal,"visual_inspector_texture",1)
	check(digest(before_panel.texture)==expected_current and digest(after_panel.texture)==expected_after,"both exact compositor images, projection matches real legal equip on independent fixture")
	if not geometry(true):finish();return
	await save_frame("beta9-actual-chest-compare-1920")
	root.size=Vector2i(1600,900);await frames(8)
	print("VIEWPORT actual_window=",root.size," logical_UI=",ui.size," renderer=",DisplayServer.get_name())
	if not geometry(true):finish();return
	await save_frame("beta9-actual-chest-compare-1600")
	if not await press(by_meta(ui.modal,"visual_inspector_close"),"close preview after resize"):finish();return
	check(ui.selected_item==candidate.id and ui.current_tab=="inventory","selection stays on actual chest, no equip")
	if not await press(by_meta(ui.center,"inventory_item_id",str(ring.id)),"select actual nonvisual ring"):finish();return
	if not await press(by_meta(ui.center,"visual_inspector_candidate",str(ring.id)),"compare ring"):finish();return
	check(find_text(ui.modal,"Эта замена не меняет отображаемый облик"),"same art is honestly identified, no claimed jewelry pixels")
	if not await press(by_meta(ui.modal,"visual_inspector_close"),"close ring"):finish();return
	if not await press(by_meta(ui.center,"inventory_item_id",str(blocked.id)),"select owned ineligible chest"):finish();return
	check(by_meta(ui.center,"visual_inspector_candidate",str(blocked.id))==null,"ineligible item has no preview action")
	var npc:Dictionary={}
	for actor in game.npcs:
		if actor.class_id=="archer":npc=actor;break
	if not check(not npc.is_empty(),"real public Archer profile target"):finish();return
	var npc_before:String=var_to_str(npc).sha256_text()
	ui._profile(str(npc.id));await frames(5)
	if not await press(by_meta(ui.center,"visual_inspector_current",str(npc.id)),"public profile actual look"):finish();return
	var npc_image:TextureRect=by_meta(ui.modal,"visual_inspector_texture",0)
	check(ui.modal.get_meta("visual_inspector_actor","")==npc.id and digest(npc_image.texture)==digest(Glow.hero(npc,Visual.RENDER_SIZE,int(npc.avatar))),"public profile uses actual NPC Archer source")
	if not await press(by_meta(ui.modal,"visual_inspector_close"),"close public view"):finish();return
	check(var_to_str(npc).sha256_text()==npc_before,"profile state untouched")
	check(var_to_str(p).sha256_text()==signature and game.rng.state==rng_before and var_to_str(game.activity_data).sha256_text()==activity_before and game.time_min==time_before and not FileAccess.file_exists(game.save_path),"live hero, inventory, receipts, world clock, RNG, save all unchanged by previews")
	finish()
