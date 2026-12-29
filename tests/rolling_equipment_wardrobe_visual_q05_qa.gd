extends "res://tests/frontier_market_bag_logic_q01_qa.gd"
## Matched native wardrobe design proof on the same real earned-cosmetic
## fixture; canonical try-on uses actual art, never a speculative unlock.
var baseline:=false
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
		if arg=="--baseline":baseline=true
		if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
	label="%dx%d wardrobe visual %s"%[resolution.x,resolution.y,"BEFORE" if baseline else "AFTER"]
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	var xdg:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and OS.get_user_data_dir().begins_with(xdg+"/") and game.player.is_empty() and not FileAccess.file_exists(game.save_path),"fresh isolated user data root"):_end();return
	if not out.is_empty() and not check(DisplayServer.get_name()!="headless" and out.is_absolute_path() and DirAccess.make_dir_recursive_absolute(out)==OK,"native captures only"):_end();return
	game.save_path="user://q05_wardrobe_visual_%d.save"%OS.get_process_id()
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
	await _raw("01-catalog-top")
	if not baseline:
		var clip:Rect2=ui.center_scroll.get_global_rect()
		var hero:TextureRect=tagged(ui.center,"wardrobe_visual_hero",true) as TextureRect
		if not check(hero!=null and hero.texture!=null and hero.get_parent().get_global_rect().grow(1).encloses(hero.get_global_rect()) and clip.grow(1).encloses(hero.get_global_rect()),"actual full-body dressing-room art visible without clipping"):_end();return
		for title in ["Крылья","Ауры","Внешний вид оружия","Рамки портрета","Выбрать титул"]:
			var button:Button=find_button(ui.center,title)
			if not check(button!=null and clip.grow(1).encloses(button.get_global_rect()),"fully visible real wardrobe navigation/action "+title):_end();return
		if not _verify_catalog("wing",before,true):_end();return
	ui.center_scroll.ensure_control_visible(card);await frames(3)
	await _raw("02-earned-wing-catalog")
	if baseline:_end();return
	if not await press(_preview("wing_tower"),"preview actual earned wings"):_end();return
	if not check(_check_modal("wing","wing_tower",before) and contains_text(ui.modal,"ГС, мощь и облик снаряжения не меняются"),"actual equal-scale current/candidate compositor, unchanged stats/tier/RNG/ownership"):_end();return
	await _raw("03-earned-wing-try-on")
	if not await press(tagged(ui.modal,"visual_inspector_close",true) as Button,"close without changing choice") or not check(_journal()==before and game.player.cosmetic_equipped.wing=="wing_none","no actual selection or receipt after try-on"):_end();return
	if not await press(tagged(ui.center,"wardrobe_select_id","wing_tower") as Button,"select the exact actually earned wings"):_end();return
	var action:Dictionary=_job("cosmetic_equip")
	if action.is_empty() or not check(action.context.args.slot=="wing" and action.context.args.cosmetic_id=="wing_tower" and game.player.cosmetic_equipped.wing=="wing_none","real cosmetic reservation with no premature select") or not _advance(int(action.end_ms)):_end();return
	if not check(game.player.cosmetic_equipped.wing=="wing_tower" and game.player.equipment==before.player.equipment and C.stats(game.player)==C.stats(before.player) and E.gear_visual_tier(game.player)==E.gear_visual_tier(before.player) and _receipt(action.id,"cosmetic_equip"),"actual selected cosmetic after durable receipt, unchanged gear/stats/tier"):_end();return
	await frames(3)
	if not check(_preview("wing_tower")==null and _preview("wing_elite")!=null and Art.wardrobe_wing_frame(game.player,520,int(game.player.avatar)).style=="celestial","actual now-selected wing and alternative remain distinct"):_end();return
	if not await press(find_button(ui.center,"Ауры"),"actual aura catalog"):_end();return
	var aura_state:Dictionary=_journal()
	if not _verify_catalog("aura",aura_state,false):_end();return
	if not await press(_preview("aura_elite"),"try actual earned aura") or not check(_check_modal("aura","aura_elite",aura_state),"earned aura also pure actual full-body comparison"):_end();return
	if not await press(tagged(ui.modal,"visual_inspector_close",true) as Button,"close aura without select"):_end();return
	if not await press(find_button(ui.center,"Рамки портрета"),"actual portrait frame catalog"):_end();return
	if not _verify_catalog("frame",aura_state,false):_end();return
	if not check(contains_text(ui.center,"Рамка относится к портрету, не к телу героя.") and _preview("frame_elite")==null and _journal()==aura_state,"portrait-only frames clearly not body previews"):_end();return
	if not await press(find_button(ui.center,"Внешний вид оружия"),"actual weapon effects atlas"):_end();return
	if not _verify_catalog("weapon_skin",aura_state,false):_end();return
	if not check(_preview("weapon_tower")==null and contains_text(ui.center,"свет настоящего оружия определяется заточкой") and _journal()==aura_state,"saved weapon sample not falsely shown as visible effect"):_end();return
	var snapshot:Dictionary=_journal()
	check(game.save_game() and game.load_game(false) and _journal()==snapshot and _receipt(action.id,"cosmetic_equip"),"exact durable reload, real select receipt only")
	_end()

func _verify_catalog(slot:String,before:Dictionary,above_fold:bool)->bool:
	var rows:Array=E.cosmetics_catalog(game.player.duplicate(true)).filter(func(x):return x.slot==slot)
	var earned:int=rows.filter(func(x):return bool(x.unlocked)).size()
	var label_count:Label=tagged(ui.center,"wardrobe_visual_count",slot) as Label
	var clip:Rect2=ui.center_scroll.get_global_rect()
	if not check(label_count!=null and label_count.text=="Доступно %d / %d"%[earned,rows.size()],"actual available/catalog count "+slot):return false
	for row in rows:
		var card:Control=tagged(ui.center,"wardrobe_catalog_id",row.id) as Control
		var art:TextureRect=tagged(ui.center,"wardrobe_sample",row.id) as TextureRect
		var select:Button=tagged(ui.center,"wardrobe_select_id",row.id) as Button
		var state:Label=tagged(ui.center,"wardrobe_actual_status",row.id) as Label
		var actual:Texture2D=null
		if row.style!="none":
			var one:Dictionary={};one[slot]=row
			actual=Art._cosmetic_layer(one,slot,256)
		var same_sample:bool=art!=null and _sample_matches(art.texture,actual)
		var hidden:String=ui._wardrobe_hidden_reason(game.player,row)
		var expected_preview:bool=slot in ["wing","aura"] and row.unlocked and not row.equipped and hidden.is_empty()
		var expected_state:String="ВЫБРАНО" if row.equipped else "ДОСТУПНО" if row.unlocked else "НЕ ОТКРЫТО"
		if not hidden.is_empty() and row.unlocked:expected_state="ВЫБРАНО · НЕ ОТОБРАЖАЕТСЯ" if row.equipped else "ДОСТУПНО · НЕ ОТОБРАЖАЕТСЯ"
		if not check(card!=null and art!=null and select!=null and state!=null and art.size.x>=148 and art.size.y>=116 and card.get_global_rect().grow(1).encloses(art.get_global_rect()) and card.get_global_rect().grow(1).encloses(select.get_global_rect()) and (not above_fold or clip.grow(1).encloses(select.get_global_rect())) and same_sample and select.disabled==(not row.unlocked or row.equipped) and (_preview(row.id)!=null)==expected_preview and state.text==expected_state,"actual enlarged specimen, exact state and actions "+str(row.id)):return false
	return check(_journal()==before,"catalog view remains read only "+slot)

func _sample_matches(sample:Texture2D,source:Texture2D)->bool:
	if source==null:return sample==null
	if sample==null:return false
	if sample is AtlasTexture:
		var original:Image=source.get_image()
		var used:Rect2i=original.get_used_rect()
		return _digest(sample.atlas)==_digest(source) and Rect2i(sample.region).encloses(used) and Rect2i(Vector2i.ZERO,original.get_size()).encloses(Rect2i(sample.region))
	return _digest(sample)==_digest(source)
