extends "res://tests/post_beta_provenance_pointer_qa.gd"
## One read-only Main text/control proof, no simulation or live save.
const E=preload("res://scripts/economy.gd")
const C=preload("res://scripts/combat.gd")
func hints(node:Node,needle:String)->Array:
	var out:Array=[]
	if node is Label and node.is_visible_in_tree() and node.mouse_filter!=Control.MOUSE_FILTER_IGNORE and node.tooltip_text.contains(needle):out.append(node)
	for child in node.get_children():out.append_array(hints(child,needle))
	return out
func _run()->void:
	label="Beta9 rating and loot explanation"
	game=root.get_node("Game");game.set_process(false);game.activity_worker_count=1;game.save_enabled=false
	game.save_path="user://solo_beta9_rating_loot_%d.save"%OS.get_process_id()
	if not check(game.player.is_empty() and game.create_character("QA пояснения",0,"warrior","QA мир","f2p",928137).get("ok",false),"fresh actual isolated F2P world"):quit(1);return
	game.set_speed(0);root.size=Vector2i(1920,1080)
	ui=load("res://scenes/main.tscn").instantiate();root.add_child(ui);await frames(5);ui._close_modal()
	var gs_tip:String=ui.header_labels.power_caption.tooltip_text;var power_tip:String=ui.header_labels.power.tooltip_text
	check(gs_tip.contains("надетых вещей") and gs_tip.contains("редкость") and gs_tip.contains("Вещи в сумке не учитываются") and ui.header_labels.power_caption.mouse_filter==Control.MOUSE_FILTER_PASS,"actual hoverable header item GS explanation")
	check(power_tip.contains("приблизительная") and power_tip.contains("урона в секунду") and power_tip.contains("эффективного здоровья") and power_tip.contains("Не гарантия победы") and ui.header_labels.power.mouse_filter==Control.MOUSE_FILTER_PASS,"actual hoverable header power estimate, not guaranteed win")
	var before:Dictionary=game.player.duplicate(true);var random:int=game.rng.state
	if not await press(ui.nav_buttons.get("hero"),"actual hero navigation"):quit(failures);return
	check(hints(ui.center,"Вещи в сумке не учитываются").size()>=2 and hints(ui.center,"Не гарантия победы").size()>=2,"actual hero rating and dual explanations visible/hoverable")
	ui._profile(str(game.npcs[0]["id"]));await frames(3)
	check(ui.current_tab=="profile" and hints(ui.center,"Вещи в сумке не учитываются").size()>=2 and hints(ui.center,"Не гарантия победы").size()>=2,"actual public NPC profile rating caption and value each hoverable")
	if not await press(find_button(ui.center,"Экипировка и сравнение"),"actual NPC gear comparison"):quit(failures);return
	check(hints(ui.center,"Вещи в сумке не учитываются").size()>=3 and hints(ui.center,"Не гарантия победы").size()>=3,"actual profile equipment explanation visible")
	if not await press(ui.nav_buttons.get("dungeon"),"actual dungeon navigation"):quit(failures);return
	var rows:Array=hints(ui.center,"Редкость, если трофей выпал")
	var first:Label=null
	for row in rows:
		if row.get_meta("dungeon_loot_hint",-1)==1:first=row;break
	var stage:Dictionary=C.dungeons("normal")[0]["stages"][0]
	var expected:String=""
	if first!=null:
		expected=first.tooltip_text
	check(first!=null and first.text.contains("ур. вещи %d"%int(stage["loot_tier"])) and expected.contains("Шанс трофея при победе: 78.000%") and expected.contains("Уровень трофея: 1") and expected.contains("Редкость, если трофей выпал") and rows.size()==4,"real stage card tier and explicit conditional loot chance")
	var exact:bool=first!=null
	for i in 6:
		var prefix:String=E.rarity_name(i)+": "
		var matches:Array=Array(expected.split("\n")).filter(func(line):return str(line).begins_with(prefix) and str(line).ends_with("%"))
		if matches.size()!=1:exact=false;continue
		var numeric:String=str(matches[0]).trim_prefix(prefix).trim_suffix("%")
		exact=exact and numeric.is_valid_float() and is_equal_approx(float(numeric),float(stage["loot_weights"][i]))
	check(exact and expected.contains("0.001%") and expected.contains("базовые"),"actual per-drop configured rarity odds including 0.001% without rounding away rarity")
	check(game.player==before and game.rng.state==random and not S.is_busy(game,"player"),"read-only UI text neither mutates actor nor draws RNG")
	print("BETA9_RATING_LOOT_TEXT ",checks-failures,"/",checks," checks, pointer dispatches=",clicks," failures=",failures," renderer=",DisplayServer.get_name()," first_stage=",first.text if first!=null else "missing"," tooltip=",expected.replace("\n"," | "))
	quit(failures)
