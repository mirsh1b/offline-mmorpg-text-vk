extends "res://tests/frontier_market_bag_logic_q01_qa.gd"
## Same controlled seed/fixture as the real C08a baseline wardrobe capture.
## Try-on is pure, actual selection changes only through the durable action.
const Visual=preload("res://scripts/visual_inspector.gd")
const Glow=preload("res://scripts/weapon_glow.gd")
const Art=preload("res://scripts/art.gd")
func _digest(texture:Texture2D)->String:
	return texture.get_image().get_data().hex_encode().sha256_text() if texture!=null else ""
func _preview(card_id:String)->Button:return tagged(ui.center,"wardrobe_preview_cosmetic",card_id) as Button
func _check_modal(slot:String,id:String,before:Dictionary)->bool:
	var modal:Control=ui.modal
	if modal==null:return false
	var projected:Dictionary=Visual.projected_cosmetic_actor(game.player,slot,id)
	if projected.is_empty():return false
	var frame:Control=tagged(modal,"visual_inspector_frame",true) as Control
	var actual:TextureRect=tagged(modal,"visual_inspector_texture",0) as TextureRect
	var preview:TextureRect=tagged(modal,"visual_inspector_texture",1) as TextureRect
	var selected:Dictionary=E.cosmetic_visuals(game.player)[slot]
	var chosen:Dictionary=E.cosmetic_visuals(projected)[slot]
	return modal.get_meta("visual_inspector_cosmetic_id","")==id and frame!=null and modal.get_global_rect().grow(1).encloses(frame.get_global_rect()) and actual!=null and preview!=null and actual.get_meta("visual_inspector_scale")==preview.get_meta("visual_inspector_scale") and _digest(actual.texture)==_digest(Glow.hero(game.player,Visual.RENDER_SIZE,int(game.player.avatar))) and _digest(preview.texture)==_digest(Glow.hero(projected,Visual.RENDER_SIZE,int(projected.avatar))) and _digest(actual.texture)!=_digest(preview.texture) and tagged(modal,"visual_inspector_cosmetic_choice",selected.id)!=null and tagged(modal,"visual_inspector_cosmetic_choice",chosen.id)!=null and contains_text(modal,"НЕ ВЫБРАНО") and C.stats(projected)==C.stats(game.player) and E.gear_score(projected)==E.gear_score(game.player) and E.gear_visual_tier(projected)==E.gear_visual_tier(game.player) and _journal()==before
func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--size=1600x900":resolution=Vector2i(1600,900)
		if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
	label="%dx%d wardrobe AFTER"%[resolution.x,resolution.y]
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	var xdg:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and OS.get_user_data_dir().begins_with(xdg+"/") and game.player.is_empty() and not FileAccess.file_exists(game.save_path),"fresh isolated user data root"):_end();return
	if not out.is_empty() and not check(DisplayServer.get_name()!="headless" and out.is_absolute_path() and DirAccess.make_dir_recursive_absolute(out)==OK,"native captures only"):_end();return
	game.save_path="user://q05_wardrobe_after_%d.save"%OS.get_process_id()
	if not check(game.create_character("Следопыт",0,"archer","QA Wardrobe","f2p",928137).get("ok",false) and game.npcs.size()==1000,"same actual seeded solo character"):_end();return
	game.set_speed(0);game.player.level=75;game.player.tower=100;game.player.gold=5000
	for i in range(5):game.player.progress[str(i)]=4;game.player.progress["elite_%d"%i]=4 # controlled initial achievements, not claimed played here
	var catalog:Array=E.cosmetics_catalog(game.player.duplicate(true))
	var earned:Array=catalog.filter(func(x):return x.id in ["wing_tower","wing_elite"] and x.unlocked)
	if not check(earned.size()==2 and E.gear_visual_tier(game.player)==0,"earned fixture with two visible cosmetics and current low real equipment tier"):_end();return
	# A cached unlock flag is insufficient; hidden and portrait-only slots
	# cannot receive a misleading full-body preview even on an isolated copy.
	var forged:Dictionary=game.player.duplicate(true);forged.cosmetic_unlocks["wing_heroic"]=true
	if not check(Visual.projected_cosmetic_actor(forged,"wing","wing_heroic").is_empty() and Visual.projected_cosmetic_actor(game.player,"frame","frame_elite").is_empty() and Visual.projected_cosmetic_actor(game.player,"weapon_skin","weapon_tower").is_empty(),"forged locked cache, frame and weapon skin refused"):_end();return
	var high:Dictionary=game.player.duplicate(true);var qa_rng:=RandomNumberGenerator.new();qa_rng.seed=12441
	for slot in E.SLOTS:
		var it:Dictionary=E.generate_item(75,[0,0,0,0,100,0],qa_rng,"QA controlled high gear",slot,"archer")
		if not check(E.assign_reward_item(high,it).get("ok",false) and E.equip(high,it.id).get("ok",false),"controlled canonical high-gear fixture "+slot):_end();return
		it.upgrade=5;E._recompute_item(it)
	if not check(E.gear_visual_tier(high)==5 and Art._baked_wings(high) and Visual.projected_cosmetic_actor(high,"wing","wing_tower").is_empty(),"baked-in wing tier rejects hidden cosmetic try-on without changing actual hero"):_end();return
	game.save_enabled=true
	if not check(game.save_game(),"isolated initial save"):_end();return
	root.borderless=true;root.size=resolution;root.position=Vector2i.ZERO
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(5);ui._close_modal()
	var before:Dictionary=_journal()
	if not await press(ui.nav_buttons.get("hero"),"actual hero") or not await press(find_button(ui.center,"Облик и ауры"),"actual wardrobe link"):_end();return
	var card:Control=tagged(ui.center,"wardrobe_catalog_id","wing_tower") as Control
	if not check(card!=null and _preview("wing_tower")!=null and _preview("wing_elite")!=null and _preview("wing_heroic")==null and (tagged(ui.center,"wardrobe_select_id","wing_heroic") as Button).disabled and _journal()==before,"only real earned visible non-selected cards get try-on, no false unlock"):_end();return
	ui.center_scroll.ensure_control_visible(card);await frames(3)
	await _raw("01-earned-wing-catalog")
	if not await press(_preview("wing_tower"),"preview actual earned wings"):_end();return
	if not check(_check_modal("wing","wing_tower",before) and contains_text(ui.modal,"ГС, мощь и облик снаряжения не меняются"),"actual equal-scale current/candidate compositor, unchanged stats/tier/RNG/ownership"):_end();return
	await _raw("02-earned-wing-try-on")
	if not await press(tagged(ui.modal,"visual_inspector_close",true) as Button,"close without changing choice") or not check(_journal()==before and game.player.cosmetic_equipped.wing=="wing_none","no actual selection or receipt after try-on"):_end();return
	if not await press(tagged(ui.center,"wardrobe_select_id","wing_tower") as Button,"select the exact actually earned wings"):_end();return
	var action:Dictionary=_job("cosmetic_equip")
	if action.is_empty() or not check(action.context.args.slot=="wing" and action.context.args.cosmetic_id=="wing_tower" and game.player.cosmetic_equipped.wing=="wing_none","real cosmetic reservation with no premature select") or not _advance(int(action.end_ms)):_end();return
	if not check(game.player.cosmetic_equipped.wing=="wing_tower" and game.player.equipment==before.player.equipment and C.stats(game.player)==C.stats(before.player) and E.gear_visual_tier(game.player)==E.gear_visual_tier(before.player) and _receipt(action.id,"cosmetic_equip"),"actual selected cosmetic after durable receipt, unchanged gear/stats/tier"):_end();return
	await frames(3)
	if not check(_preview("wing_tower")==null and _preview("wing_elite")!=null and Art.wardrobe_wing_frame(game.player,520,int(game.player.avatar)).style=="celestial","actual now-selected wing and alternative remain distinct"):_end();return
	if not await press(find_button(ui.center,"Ауры"),"actual aura catalog"):_end();return
	var aura_state:Dictionary=_journal()
	if not await press(_preview("aura_elite"),"try actual earned aura") or not check(_check_modal("aura","aura_elite",aura_state),"earned aura also pure actual full-body comparison"):_end();return
	if not await press(tagged(ui.modal,"visual_inspector_close",true) as Button,"close aura without select"):_end();return
	if not await press(find_button(ui.center,"Рамки портрета"),"actual portrait frame catalog"):_end();return
	if not check(contains_text(ui.center,"Рамка относится к портрету, не к телу героя.") and _preview("frame_elite")==null and _journal()==aura_state,"portrait-only frames clearly not body previews"):_end();return
	if not await press(find_button(ui.center,"Внешний вид оружия"),"actual weapon effects atlas"):_end();return
	if not check(_preview("weapon_tower")==null and contains_text(ui.center,"свет настоящего оружия определяется заточкой") and _journal()==aura_state,"saved weapon sample not falsely shown as visible effect"):_end();return
	var snapshot:Dictionary=_journal()
	check(game.save_game() and game.load_game(false) and _journal()==snapshot and _receipt(action.id,"cosmetic_equip"),"exact durable reload, real select receipt only")
	_end()
