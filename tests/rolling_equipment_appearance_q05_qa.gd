extends "res://tests/frontier_market_bag_logic_q01_qa.gd"
## Actual hero gallery and exact chosen owned-item appearance. The controlled
## initial progression/gear fixture is explicit; only the real pointer equip
## changes actor state, never sample selection or hypothetical visual preview.
const Visual=preload("res://scripts/visual_inspector.gd")
const Glow=preload("res://scripts/weapon_glow.gd")
const Art=preload("res://scripts/art.gd")
func _digest(texture:Texture2D)->String:
	return texture.get_image().get_data().hex_encode().sha256_text() if texture!=null else ""
func _gate(key:String)->Label:return tagged(ui.center,key,true) as Label
func _gallery_visible()->bool:
	var gallery:Control=ui.tier_gallery_view
	if not check(is_instance_valid(gallery),"actual gallery exists"):return false
	ui.center_scroll.ensure_control_visible(gallery);await frames(3)
	return check(ui.center_scroll.get_global_rect().grow(1).encloses(gallery.get_global_rect()),"current/future cards and gate visible together")
func _run()->void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--size=1600x900":resolution=Vector2i(1600,900)
		if arg.begins_with("--out="):out=arg.trim_prefix("--out=")
	label="%dx%d appearance gates"%[resolution.x,resolution.y]
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	var xdg:=OS.get_environment("XDG_DATA_HOME").simplify_path()
	if not check(xdg.is_absolute_path() and OS.get_user_data_dir().begins_with(xdg+"/") and game.player.is_empty() and not FileAccess.file_exists(game.save_path),"fresh isolated user data root"):_end();return
	if not out.is_empty() and not check(DisplayServer.get_name()!="headless" and out.is_absolute_path() and DirAccess.make_dir_recursive_absolute(out)==OK,"native captures only"):_end();return
	game.save_path="user://rolling_q05_appearance_%d.save"%OS.get_process_id()
	if not check(game.create_character("Рыцарь",0,"warrior","QA Appearance","f2p",928137).get("ok",false) and game.npcs.size()==1000,"actual new seeded solo game"):_end();return
	game.set_speed(0);game.player.level=65;game.player.tower=59;game.player.gold=10000 # controlled starting point, not claimed earned in this journey
	for slot in E.SLOTS:
		var rarity:int=4 if slot in ["weapon","helmet","gloves","ring"] else (0 if slot=="chest" else 3)
		var worn:Dictionary=_add_fixture(game.player,slot,rarity,60)
		if not check(not worn.is_empty() and E.equip(game.player,worn.id).get("ok",false),"controlled actual worn "+slot):_end();return
	var old:Dictionary=game.player.equipment.chest.duplicate(true)
	var candidate:Dictionary=_add_fixture(game.player,"chest",4,60)
	if not check(not candidate.is_empty() and E.gear_visual_tier(game.player)==3 and not E._difficulty_cleared(game.player,"elite"),"canonical current tier3, four actual qualifying replacements and unfulfilled battle gate"):_end();return
	game.save_enabled=true
	if not check(game.save_game(),"actual isolated initial commit"):_end();return
	root.borderless=true;root.size=resolution;root.position=Vector2i.ZERO
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(5);ui._close_modal()
	var initial:Dictionary=_journal()
	if not await press(ui.nav_buttons.get("hero"),"actual hero") or not await press(find_button(ui.center,"Сравнить 7 обликов"),"open actual gallery"):_end();return
	if not await _gallery_visible():_end();return
	var current:TextureRect=tagged(ui.center,"visual_tier_preview",3) as TextureRect
	var future:TextureRect=tagged(ui.center,"visual_tier_preview",6) as TextureRect
	var current_state:Label=tagged(ui.center,"visual_tier_state",3) as Label
	var future_state:Label=tagged(ui.center,"visual_tier_state",6) as Label
	var earlier_state:Label=tagged(ui.center,"visual_tier_state",2) as Label
	if not check(current!=null and _digest(current.texture)==_digest(Glow.hero(game.player,420,int(game.player.avatar))) and future!=null and _digest(future.texture)==_digest(Art.normalized_hero({"class_id":"warrior","gear_visual_tier":6},420,0)) and current_state.text=="СЕЙЧАС · НАДЕТО" and future_state.text=="ОБРАЗЕЦ · ВЫШЕ" and earlier_state.text=="ОБРАЗЕЦ · НИЖЕ","actual worn current image, future neutral example and truthful labels"):_end();return
	if not check(_gate("visual_gate_status").text=="Следующий облик" and _gate("visual_gate_progress").text.contains("4 / 5 · видимых: 3 / 4") and _gate("visual_gate_conditions").text.contains("легендарная+ ур. 60+") and _gate("visual_gate_battles").text.contains("Башня: 59 / 60") and _journal()==initial,"exact next appearance requirement and real qualifying worn counts/achievement status"):_end();return
	await _raw("01-current-and-next-gate")
	if not await _option(tagged(ui.center,"visual_gate_selector",true) as OptionButton,5):_end();return
	if not check(_gate("visual_gate_status").text=="Образец выше текущего" and _gate("visual_gate_progress").text.contains("0 / 7 · видимых: 0 / 5 · мифических из подходящих: 0 / 2") and _gate("visual_gate_conditions").text.contains("20 активными победами") and _gate("visual_gate_battles").text.contains("Башня: 59 / 100") and _journal()==initial,"select actual future tier condition, no unlock or state mutation"):_end();return
	await _raw("02-future-astral-exact-conditions")
	if not await press(tagged(ui.center,"hero_bag_slot","chest") as Button,"find actual chest alternatives") or not await press(tagged(ui.center,"inventory_item_id",candidate.id) as Button,"select exact owned legendary chest"):_end();return
	var preview_actor:Dictionary=Visual.projected_actor(game.player,candidate.id)
	if not check(not preview_actor.is_empty() and E.gear_visual_tier(preview_actor)==3,"legal preview same whole-body tier, because battle gate still unmet"):_end();return
	if not await press(tagged(ui.center,"visual_inspector_candidate",candidate.id) as Button,"open actual owned visual comparison"):_end();return
	var modal:Control=ui.modal
	var frame:Control=tagged(modal,"visual_inspector_frame",true) as Control
	var left:TextureRect=tagged(modal,"visual_inspector_texture",0) as TextureRect
	var right:TextureRect=tagged(modal,"visual_inspector_texture",1) as TextureRect
	var left_item:Label=tagged(modal,"visual_inspector_slot_item",old.id) as Label
	var right_item:Label=tagged(modal,"visual_inspector_slot_item",candidate.id) as Label
	if not check(modal!=null and frame!=null and modal.get_global_rect().grow(1).encloses(frame.get_global_rect()) and left_item!=null and left_item.text.contains(old.name) and left_item.text.contains("Обычная") and right_item!=null and right_item.text.contains(candidate.name) and right_item.text.contains("Легендарная") and contains_text(modal,"НЕ ЭКИПИРОВАНО"),"actual current worn and candidate labels, full frame fit"):_end();return
	if not check(_digest(left.texture)==_digest(Glow.hero(game.player,Visual.RENDER_SIZE,int(game.player.avatar))) and _digest(right.texture)==_digest(Glow.hero(preview_actor,Visual.RENDER_SIZE,int(game.player.avatar))) and _digest(left.texture)!=_digest(right.texture) and left.get_meta("visual_inspector_scale")==right.get_meta("visual_inspector_scale") and _journal()==initial,"exact visibly different current/candidate render at equal scale, same tier and read-only state"):_end();return
	await _raw("03-same-tier-worn-rarity-comparison")
	if not await press(tagged(modal,"visual_inspector_close",true) as Button,"close appearance comparison") or not check(ui.selected_item==candidate.id and _journal()==initial,"actual selection preserved, no equip"):_end();return
	if not await press(find_button(ui.center,"Надеть"),"actual equip legendary chest"):_end();return
	var eq:Dictionary=_job("equip")
	if eq.is_empty() or not _advance(int(eq.end_ms)) or not check(game.player.equipment.chest.id==candidate.id and E.gear_visual_tier(game.player)==3 and _receipt(eq.id,"equip"),"real equip receipt; canonical tier unchanged until real battle condition"):_end();return
	if not await press(ui.nav_buttons.get("hero"),"return actual hero after equip") or not await press(find_button(ui.center,"Сравнить 7 обликов"),"show actual updated gate"):_end();return
	if not check(_gate("visual_gate_progress").text.contains("5 / 5 · видимых: 4 / 4") and _gate("visual_gate_battles").text.contains("Башня: 59 / 60") and E.gear_visual_tier(game.player)==3,"real equip updates exact qualifying counts, no fake unlock"):_end();return
	await _raw("04-after-real-equip-no-unlock")
	var snapshot:Dictionary=_journal()
	check(game.save_game() and game.load_game(false) and _journal()==snapshot and _receipt(eq.id,"equip"),"exact durable reload, real equip receipt")
	_end()
