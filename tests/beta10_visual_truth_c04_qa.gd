extends SceneTree
## Focused actual Main journey. Gear/progression and leaderboard positions are
## explicit isolated fixtures, not a claim of natural player advancement.
const E=preload("res://scripts/economy.gd")
const Art=preload("res://scripts/art.gd")
const Glow=preload("res://scripts/weapon_glow.gd")
const Proof=preload("res://scripts/worn_slot_appearance.gd")
const Fixture=preload("res://tests/beta6_earned_outfit_capture.gd")
var game:Node
var ui:Control
var checks:int=0
var failures:int=0
var clicks:int=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,label:String,detail:Variant="")->bool:
	checks+=1
	if not ok:failures+=1
	print("CHECK ","PASS" if ok else "FAIL"," ",label," | ",detail)
	return ok
func finish()->void:
	print("BETA10_VISUAL_TRUTH checks=",checks," failures=",failures," actual_gui_clicks=",clicks)
	quit(0 if failures==0 else 1)
func frames(n:int=3)->void:
	for i in n:await process_frame
func by_meta(n:Node,key:String,wanted:Variant=null)->Node:
	if n.has_meta(key) and (wanted==null or n.get_meta(key)==wanted) and (not n is CanvasItem or n.is_visible_in_tree()):return n
	for c in n.get_children():
		var hit:Node=by_meta(c,key,wanted)
		if hit!=null:return hit
	return null
func button(n:Node,caption:String)->Button:
	if n is Button and n.text==caption and n.is_visible_in_tree():return n
	for c in n.get_children():
		var hit:Button=button(c,caption)
		if hit!=null:return hit
	return null
func text_exists(n:Node,caption:String)->bool:
	if n is Label and n.text==caption and n.is_visible_in_tree():return true
	for c in n.get_children():
		if text_exists(c,caption):return true
	return false
func first_texture(n:Node)->TextureRect:
	if n is TextureRect and n.texture!=null:return n
	for c in n.get_children():
		var hit:TextureRect=first_texture(c)
		if hit!=null:return hit
	return null
func named_portrait(n:Control,nick:String)->TextureRect:
	for row in n.get_children():
		if button(row,nick)!=null:return first_texture(row)
	return null
func digest(t:Texture2D)->String:
	return t.get_image().get_data().hex_encode().sha256_text() if is_instance_valid(t) else ""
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
	await frames(3)
	if receipt[0]==1:clicks+=1
	return check(receipt[0]==1,"one real pointer "+label,pos)
func _item(a:Dictionary,rng:RandomNumberGenerator,slot:String,rarity:int,receipt:String,equip_now:bool)->Dictionary:
	var weights:Array=[0,0,0,0,0,0];weights[rarity]=100
	var it:Dictionary=E.generate_item(60,weights,rng,"Изолированная QA экипировка",slot,"berserker")
	if int(it.rarity)!=rarity or not E.assign_reward_item(a,it,receipt).get("ok",false):return {}
	if equip_now and not E.equip(a,str(it.id)).get("ok",false):return {}
	return it
func _views_hash()->String:
	return var_to_str([game.player,game.rng.state,game.activity_data,game.time_min]).sha256_text()
func _run()->void:
	Engine.max_fps=60
	var data:String=OS.get_environment("XDG_DATA_HOME").simplify_path()
	var expected:String=OS.get_environment("RUBEZH_UI_QA_XDG").simplify_path()
	if not check(expected.is_absolute_path() and expected==data and ProjectSettings.globalize_path("user://").simplify_path().begins_with(expected.trim_suffix("/")+"/"),"isolated QA-only namespace"):finish();return
	game=root.get_node("Game")
	if not check(game.player.is_empty() and not FileAccess.file_exists(game.save_path) and root.get_node_or_null("CoopSession")==null,"fresh standalone world"):finish();return
	game.save_enabled=false;game.activity_worker_count=1;game.set_process(false)
	root.size=Vector2i(1920,1080)
	if not check(change_scene_to_file("res://scenes/main.tscn")==OK,"actual Main"):finish();return
	await frames(5);ui=current_scene
	if not check(game.create_character("QA Рубеж",0,"berserker","QA Frontier","sandbox",62051).get("ok",false) and game.npcs.size()==1000,"actual 1000 NPC fixture world"):finish();return
	game.set_speed(0)
	var rng:=RandomNumberGenerator.new();rng.seed=57385042
	var npc:Dictionary={}
	for a in game.npcs:
		if a.class_id=="berserker" and int(a.avatar)==0:npc=a;break
	if not check(not npc.is_empty(),"existing Berserker NPC with actual approved art"):finish();return
	# Explicit visible ranking/donor fixture only; no claimed wins, donations
	# or natural ranking result. Actual Game.leaderboard still chooses the row.
	npc.level=65;npc.tower=60;npc.rating=9999;npc.donated=249975;npc.vip=E.vip_for_spending(npc.donated);npc.budget=300000
	for slot in E.SLOTS:
		if not check(not _item(npc,rng,slot,0 if slot=="chest" else 4,"qa:b10:visual:before:"+slot,true).is_empty(),"physical worn "+slot):finish();return
	var candidate:Dictionary=_item(npc,rng,"chest",4,"qa:b10:visual:legendary",false)
	if not check(not candidate.is_empty() and E.gear_visual_tier(npc)==4,"actual same-tier owned candidate"):finish();return
	var player:Dictionary=game.player
	if not check(Fixture._equip_fixture(player,rng,5,5) and E.equip_cosmetic(player,"wing","wing_tower").get("ok",false) and E.equip_cosmetic(player,"weapon_skin","weapon_tower").get("ok",false),"actual Tier5 earned built-in wings and Tower cosmetic selections"):finish();return
	# A legitimate unlock cache can lag completed proof. Viewing must not
	# refresh that live cache, while canonical selection still works.
	player.cosmetic_unlocks={}
	player.titles.append("QA титул")
	ui._refresh_live();await frames(4)
	if not check(ui.current_tab=="city","actual city visible"):finish();return
	var right:TextureRect=named_portrait(ui.right_top,str(npc.nick));var donor:TextureRect=named_portrait(ui.city_donors,str(npc.nick))
	if not check(right!=null and donor!=null,"actual top and donor cards from canonical board",str(npc.id)):finish();return
	var prev_right:String=digest(right.texture);var prev_donor:String=digest(donor.texture)
	var before_top:String=ui.last_top_key;var before_donor:String=ui.city_donor_key
	var proof:int=Proof.capture(npc)
	check(right.texture==Art.portrait(npc,64,0) and donor.texture==Art.portrait(npc,90,0),"both exact current portrait textures")
	ui._refresh_live();await frames(2)
	check(named_portrait(ui.right_top,str(npc.nick))==right and named_portrait(ui.city_donors,str(npc.nick))==donor,"unchanged visual key does not rebuild cards")
	var ranking_before:Variant=game.leaderboard("rating",5).map(func(a):return a.id)
	if not check(E.equip(npc,str(candidate.id)).get("ok",false) and Proof.capture(npc)-proof==28 and E.gear_visual_tier(npc)==4,"exact real owned equip same Tier4 without rank/VIP/mythic changes"):finish();return
	ui._refresh_live();await frames(4)
	var new_right:TextureRect=named_portrait(ui.right_top,str(npc.nick));var new_donor:TextureRect=named_portrait(ui.city_donors,str(npc.nick))
	if not check(new_right!=null and new_donor!=null,"both refreshed actual cards"):finish();return
	check(ui.last_top_key!=before_top and ui.city_donor_key!=before_donor and new_right.texture==Art.portrait(npc,64,0) and new_donor.texture==Art.portrait(npc,90,0),"both live keys now match exact rarity renderer")
	check(digest(new_right.texture)!=prev_right and digest(new_donor.texture)!=prev_donor,"both rendered portraits actually change pixels")
	check(game.leaderboard("rating",5).map(func(a):return a.id)==ranking_before,"actual order unchanged; no rating rule changes")
	var original_view_state:String=_views_hash()
	if not await press(ui.nav_buttons.get("hero"),"Hero tab"):finish();return
	if not await press(button(ui.center,"Облик и ауры"),"actual Wardrobe entry"):finish();return
	if not check(ui.current_tab=="wardrobe" and str(player.cosmetic_equipped.wing)=="wing_tower" and Art._baked_wings(player),"actual baked-wing wardrobe state"):finish();return
	var wing_label:Label=by_meta(ui.center,"wardrobe_actual_status","wing_tower")
	var wing_note:Label=by_meta(ui.center,"wardrobe_hidden_reason","wing_tower")
	var neutral:Label=by_meta(ui.center,"wardrobe_title","wing_none")
	var offered:Button=by_meta(ui.center,"wardrobe_select_id","wing_elite")
	check(wing_label!=null and wing_label.text=="ВЫБРАНО · НЕ ОТОБРАЖАЕТСЯ" and wing_note!=null and "встроенные крылья" in wing_note.text and neutral!=null and neutral.text=="Без дополнительных крыльев", "saved selected wings clearly not rendered, baked pair retained")
	check(offered!=null and not offered.disabled and offered.text=="Сохранить выбор" and player.cosmetic_unlocks.is_empty(),"current proof, not stale live unlock cache, drives true UI availability")
	if not await press(button(ui.center,"Внешний вид оружия"),"actual weapon catalogue"):finish();return
	var weapon:Label=by_meta(ui.center,"wardrobe_actual_status","weapon_tower")
	var weapon_note:Label=by_meta(ui.center,"wardrobe_hidden_reason","weapon_tower")
	check(weapon!=null and weapon.text=="ВЫБРАНО · НЕ ОТОБРАЖАЕТСЯ" and weapon_note!=null and "заточкой" in weapon_note.text and not Art._visible_cosmetics(player).has("weapon_skin"),"stored earned weapon selection not falsely promised as blade overlay")
	check(_views_hash()==original_view_state and player.cosmetic_unlocks.is_empty() and not FileAccess.file_exists(game.save_path),"opening/redrawing/previewing wardrobe changes no actor, RNG, journal, clock or save")
	var stage_before:TextureRect=by_meta(ui.center,"hero_preview_nominal")
	if not check(stage_before!=null and stage_before.texture==Glow.hero(player,520,0),"actual wardrobe starts with actual +5 weapon preview"):finish();return
	var previous_texture:String=digest(stage_before.texture)
	var previous_signature:String=ui._base_view_signature()
	if not check(Fixture._upgrade_to(player,str(player.equipment.weapon.id),6,rng) and E.gear_visual_tier(player)==5 and Glow.level(player)==6,"actual same-tier acquired +6 enhancement fixture"):finish();return
	# Exercise the live refresh guard, not a forced screen rebuild.
	ui.last_view_refresh=0;ui._refresh_live();await frames(4)
	var stage_after:TextureRect=by_meta(ui.center,"hero_preview_nominal")
	check(ui._base_view_signature()!=previous_signature and stage_after!=null and stage_after.texture==Glow.hero(player,520,0) and digest(stage_after.texture)!=previous_texture,"same-tier weapon rank live change updates actual wardrobe renderer")
	check(text_exists(ui.center,ui._enchant_caption(player)) and text_exists(ui.center,"%s · VIP %d"%[ui._power_line(player),player.vip]),"actual enchant caption + GS/Power telemetry current")
	var pretitle:String=ui._base_view_signature();player.active_title="QA титул"
	check(ui._base_view_signature()!=pretitle,"active title identity changes exact wardrobe signature")
	if not await press(button(ui.center,"Крылья"),"return to actual wings catalogue"):finish();return
	var save_choice:Button=by_meta(ui.center,"wardrobe_select_id","wing_elite")
	if not await press(save_choice,"save actual unrendered earned elite wing choice"):finish();return
	var state:Dictionary=game.activity_status("player");var active:Dictionary=state.get("active",{})
	if not check(active.get("kind","")=="cosmetic_equip" and player.cosmetic_equipped.wing=="wing_tower","real canonical reservation; prior choice not replaced early"):finish();return
	var result:Dictionary=game.activity_process_due_until(int(active.due_ms))
	await frames(4)
	if not check(result.get("ok",false) and game.player.cosmetic_equipped.wing=="wing_elite" and game.player.cosmetic_unlocks.has("wing_elite"),"canonical validation and settlement refreshed actual owned choice"):finish();return
	var journal:Array=game.activity_data.get("receipts",[])
	check(journal.filter(func(r):return r.get("id","")==active.job_id and r.get("kind","")=="cosmetic_equip").size()==1,"exact one real cosmetic action receipt")
	ui.last_view_refresh=0;ui._refresh_live();await frames(4)
	var chosen:Label=by_meta(ui.center,"wardrobe_actual_status","wing_elite")
	check(chosen!=null and chosen.text=="ВЫБРАНО · НЕ ОТОБРАЖАЕТСЯ" and Art._baked_wings(game.player) and not Art._visible_cosmetics(game.player).has("wing"),"honest post-settlement selected state with original baked art")
	check(not FileAccess.file_exists(game.save_path),"no user save or simulated fixture save written")
	finish()
