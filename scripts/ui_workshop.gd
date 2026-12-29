extends RefCounted

# Hero loadout, visual-tier gallery, item bag and sale confirmation.
# Inventory selection, theme, item helpers and durable actions stay on the
# shell. This controller only builds the existing controls.
const EquipmentComparison=preload("res://scripts/equipment_comparison.gd")
const VisualInspector=preload("res://scripts/visual_inspector.gd")
const ARMORY_INK=Color("0c1118")
const ARMORY_SLATE=Color("151f29")
const ARMORY_ELEVATED=Color("1a2832")
const ARMORY_PARCHMENT=Color("eee7d8")
const ARMORY_GOLD=Color("ddb77c")
const ARMORY_CYAN=Color("77c9cd")
const ARMORY_MUTED=Color("a8b5bc")
const ARMORY_STEEL=Color("3a4549")
const ARMORY_BRONZE=Color("88704b")

var ui
# The applied search lives on the shell; unfinished input lives here.
var _inventory_draft:Variant=null
var _inventory_draft_base:String=""
var _inventory_slot:String=""
var _inventory_availability:int=0 # all, can equip, cannot equip (level/class only)
var _inventory_sort:int=0 # rarity, exact item GS, level, vendor price
var _inventory_focus_id:String="" # one contextual route, never a durable item flag

func reset_inventory_view()->void:
	_inventory_draft=null;_inventory_draft_base=""
	_inventory_slot="";_inventory_availability=0;_inventory_focus_id=""
	ui.inventory_filter=-1;ui.inventory_query="";ui.inventory_page=0;ui.selected_item=""

# Physical bag membership, not a name or an old acquisition record.
func _owned_bag_item(p:Dictionary,item_id:String)->Dictionary:
	if item_id.is_empty():return {}
	for item in p.get("inventory",[]):
		if str(item.get("id",""))==item_id:return item
	return {}

func open_owned_bag_item(item_id:String)->bool:
	if _owned_bag_item(ui._actor(),item_id).is_empty():
		ui._show_notice("Предмет уже не в сумке.");return false
	# Preserve navigation's canonical guard and leave prior filters alone
	# if a pending write or manual combat prevents leaving the current tab.
	if ui._manual_active() or ui.ActivityUI.flag(ui._timing_status().get("pending_save",false)):
		ui._go("inventory");return false
	reset_inventory_view()
	_inventory_focus_id=item_id
	ui._go("inventory")
	return ui.current_tab=="inventory" and ui.selected_item==item_id

func _apply_inventory_view()->void:
	ui.inventory_page=0;ui.selected_item="";ui._render_center()

func _inventory_sort_key(item:Dictionary)->int:
	match _inventory_sort:
		1:return int(ui.Economy.gear_item_score(item))
		2:return int(item.get("level",1))*1000+ui._rarity(item)
		3:return int(item.get("sell_price",0))
	return ui._rarity(item)*1000+int(item.get("level",1))

func _inventory_option(parent:Control,key:String,choices:Array,selected:int,action:Callable)->OptionButton:
	var menu=OptionButton.new()
	menu.set_meta("inventory_option",key)
	menu.custom_minimum_size.y=34
	for choice in choices:menu.add_item(str(choice))
	menu.select(selected)
	menu.item_selected.connect(action)
	parent.add_child(menu)
	return menu
func _inventory_frame(card:PanelContainer,bg:Color,edge:Color,pad:int)->void:
	var style:StyleBoxFlat=ui._style(bg,edge,1,pad)
	style.set_corner_radius_all(3);style.set_border_width_all(1)
	style.border_width_bottom=2;style.shadow_size=2;style.shadow_color=Color(0,0,0,0.28);style.shadow_offset=Vector2(0,1)
	# Content margins explicitly preserve the original panel allocation.
	style.content_margin_left=pad;style.content_margin_right=pad
	style.content_margin_top=pad;style.content_margin_bottom=pad
	card.add_theme_stylebox_override("panel",style)

func _init(owner)->void:
	ui=owner

# Armory-specific premium material hierarchy. Use native frame/control
# geometry, existing true item illustrations and the unchanged hero renderer.
# The shared upgrade, inventory and theme rules remain untouched.
func _armory_surface(parent:Control,background:Color,edge:Color,pad:int,major:bool=false)->PanelContainer:
	var panel=ui._panel(parent,background,edge,pad)
	var frame:StyleBoxFlat=ui._style(background,edge,1,pad)
	frame.set_corner_radius_all(4)
	frame.set_border_width_all(1)
	frame.border_width_top=2 if major else 1
	frame.border_width_bottom=2
	frame.shadow_size=3 if major else 1
	frame.shadow_color=Color(0,0,0,.26)
	frame.shadow_offset=Vector2(0,2)
	panel.add_theme_stylebox_override("panel",frame)
	return panel

func _armory_chapter(parent:Control,title:String,sz:int=25)->Label:
	var label=ui._text(parent,title,sz,ARMORY_GOLD)
	if ui.title_font!=null:label.add_theme_font_override("font",ui.title_font)
	return label

func _armory_rule(parent:Control,accent:Color=ARMORY_BRONZE)->void:
	var line=ColorRect.new();line.color=accent;line.custom_minimum_size.y=1
	line.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)

func _armory_rail(parent:Control,title:String,caption:String)->VBoxContainer:
	var card=_armory_surface(parent,ARMORY_SLATE,ARMORY_STEEL,8,true)
	card.custom_minimum_size.x=414
	card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	card.size_flags_stretch_ratio=.84
	card.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	var body=ui._v(card,7)
	_armory_chapter(body,title,24)
	ui._text(body,caption,14,ARMORY_MUTED,true)
	_armory_rule(body)
	return body

func _armory_metric(parent:Control,caption:String,value:String,accent:Color,hint:String="")->void:
	var card=_armory_surface(parent,ARMORY_INK,ARMORY_STEEL,6)
	card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var col=ui._v(card,2)
	var title=ui._text(col,caption,13,ARMORY_MUTED,true);title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var number=ui._text(col,value,22,accent,true);number.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	if not hint.is_empty():
		var note=ui._text(col,hint,13,ARMORY_MUTED,true);note.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER

func _screen_hero() -> void:
	var p=ui._actor()
	var equipment:Dictionary=p.get("equipment",{})
	var equipped_count:int=0
	for slot in ui.SLOT_KEYS:
		if not equipment.get(slot,{}).is_empty():equipped_count+=1
	# A single readable dossier bar leaves the actual character canvas as the
	# focal point. All global armory actions remain immediately accessible.
	var header=_armory_surface(ui.center,ARMORY_SLATE,ARMORY_BRONZE,8,true)
	header.set_meta("armory_header",true)
	var heading=ui._h(header,12)
	var dossier=ui._v(heading,0);dossier.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(dossier,"ГЕРОЙ · ЛИЧНЫЙ АРСЕНАЛ",13,ARMORY_MUTED)
	_armory_chapter(dossier,str(p.get("nick","Герой")),31)
	ui._text(dossier,"%s · уровень %d"%[ui._class(p),p.get("level",1)],15,ARMORY_PARCHMENT)
	var commands=ui._h(heading,7);commands.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var equipped=ui._text(commands,"%d / %d надето"%[equipped_count,ui.SLOT_KEYS.size()],16,ARMORY_CYAN)
	equipped.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	ui._button(commands,"Инвентарь",func():ui._go("inventory"),115,39,ARMORY_CYAN)
	ui._timed_button("quick_equip",commands,"Лучшая экипировка",func():ui._action("quick_equip"),182,39,ARMORY_GOLD)
	if ui.Economy!=null and ui.Economy.has_method("collection_catalog"):ui._button(commands,"Коллекции",func():ui._go("collection"),120,39,ARMORY_CYAN)
	if ui._has_cosmetics():ui._button(commands,"Облик и ауры",func():ui._go("wardrobe"),142,39,ARMORY_CYAN)

	# The real character stands between the weapons/accessories and armor
	# rails. Count owned alternatives once; no new item or visual unlock.
	var bag_counts:Dictionary={}
	for item in p.get("inventory",[]):
		var slot:String=str(item.get("slot",""))
		if slot in ui.SLOT_KEYS:bag_counts[slot]=int(bag_counts.get(slot,0))+1
	var main=ui._h(ui.center,10)
	main.set_meta("armory_primary",true)
	var left=_armory_rail(main,"Оружие и аксессуары","Три слота · осмотр и улучшение")
	for slot in ["weapon","ring","amulet"]:
		_loadout_item(left,p,slot,int(bag_counts.get(slot,0)))
	_armory_rule(left,ARMORY_STEEL)
	_armory_chapter(left,"Боевой послужной список",21)
	var identity=ui._h(left,6)
	_armory_metric(identity,"ELO",ui._fmt(p.get("rating",1000)),ARMORY_GOLD,ui.game.league(int(p.get("rating",1000))))
	_armory_metric(identity,"БОИ","%d / %d"%[p.get("wins",0),p.get("losses",0)],ARMORY_CYAN,"Победы / поражения")
	_armory_metric(identity,"VIP",str(p.get("vip",0)),ARMORY_GOLD,"Привилегии")
	if ui._has_gear_score():
		var hint=ui._text(left,"ГС — оценка вещей · Мощь — оценка боя (детали)",14,ARMORY_MUTED,true)
		hint.tooltip_text=ui._rating_hint("gs")+"\n"+ui._rating_hint("power")
		hint.mouse_filter=Control.MOUSE_FILTER_PASS

	var hero_card=_armory_surface(main,ARMORY_INK,ARMORY_BRONZE,8,true)
	hero_card.custom_minimum_size.x=550
	hero_card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	hero_card.size_flags_stretch_ratio=1.32
	hero_card.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	hero_card.set_meta("armory_character_card",true)
	var hv=ui._v(hero_card,5)
	var hero_heading=ui._h(hv,6)
	_armory_chapter(hero_heading,"Облик героя",27).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var tier_label=ui._text(hero_heading,"Облик %d/6 · %s"%[ui._visual_tier(p),ui._visual_tier_name(ui._visual_tier(p))],16,ARMORY_GOLD,true)
	tier_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;tier_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
	# Place appearance actions before even wide wing/body renderings, so they
	# cannot be pushed under the fold by a large real silhouette.
	var inspect_actions=ui._h(hv,6)
	VisualInspector.add_current_button(ui,inspect_actions,str(p.get("id","")))
	inspect_actions.get_child(0).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._button(inspect_actions,"Сравнить 7 обликов",func():
		if is_instance_valid(ui.tier_gallery_view):ui.center_scroll.ensure_control_visible(ui.tier_gallery_view)
	,0,36,ARMORY_CYAN).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var hero:TextureRect=ui._hero_stage(hv,p,560,550)
	hero.set_meta("armory_actual_hero",true)
	var experience=ui._h(hv,7)
	var xp=ProgressBar.new();xp.max_value=maxi(1,int(ui.Economy.xp_needed(int(p.get("level",1)))) if ui.Economy!=null else 100);xp.value=p.get("xp",0);xp.show_percentage=false;xp.custom_minimum_size=Vector2(90,11)
	xp.size_flags_horizontal=Control.SIZE_EXPAND_FILL;experience.add_child(xp)
	ui._text(experience,"Опыт %s / %s"%[ui._fmt(p.get("xp",0)),ui._fmt(xp.max_value)],14,ARMORY_MUTED)
	var outfit_caption:String=ui._outfit_caption(p)
	if not outfit_caption.is_empty():ui._text(hv,outfit_caption,15,ARMORY_GOLD,true)
	var enchant_caption:String=ui._enchant_caption(p)
	if not enchant_caption.is_empty():ui._text(hv,enchant_caption,14,ARMORY_CYAN,true)
	for visual_caption in [ui._wing_caption(p),ui._weapon_skin_caption(p)]:
		if not visual_caption.is_empty():ui._text(hv,visual_caption,14,ARMORY_MUTED,true)
	if str(p.get("class_id",""))=="berserker":ui._text(hv,"Двуручный меч · без щита",15,ui._class_color("berserker"),true)
	if str(p.get("class_id",""))=="archer":ui._text(hv,"Лук · дальний физический бой · без щита",15,ui._class_color("archer"),true)
	if not str(p.get("active_title","")).is_empty():ui._text(hv,"Титул: "+str(p.get("active_title","")),15,ARMORY_GOLD,true)

	var right=_armory_rail(main,"Броня","Четыре слота · осмотр и улучшение")
	for slot in ["helmet","chest","gloves","boots"]:
		_loadout_item(right,p,slot,int(bag_counts.get(slot,0)))
	_armory_details(p)
	ui._formation_selector(ui.center)
	ui.tier_gallery_view=_visual_tier_gallery(ui.center,p)
	if ui.Economy!=null and ui.Economy.has_method("set_status"):
		var sets=ui.Economy.set_status(p)
		for status in sets:
			if int(status.get("count",0))<=0:continue
			var card=ui._panel(ui.center,Color("1d3948"),Color("5bc7dc"),9)
			var v=ui._v(card,5)
			ui._text(v,"КОМПЛЕКТ · %s · %d/%d" % [status.get("name",""),status.get("count",0),status.get("total",6)],21,ui.TEAL)
			for tier in [2,4,6]:
				var active=tier in status.get("active_tiers",[])
				var tier_stats=status.get("tiers",{}).get(tier,status.get("tiers",{}).get(str(tier),{}))
				var words:PackedStringArray=[]
				for key in tier_stats:words.append(ui._stat_name(str(key))+" "+ui._stat_value(str(key),tier_stats[key]))
				ui._text(v,"%d предмета · %s%s" % [tier,"Активно: " if active else "Закрыто: ",", ".join(words)],16,ui.GREEN if active else ui.MUTED,true)

func _armory_details(p:Dictionary)->void:
	# Two intentional chapters, rather than a thin strip of tiny statistic
	# cells and excess space under the equipment cards.
	var detail_row=ui._h(ui.center,10)
	var stats_panel=_armory_surface(detail_row,ARMORY_SLATE,ARMORY_STEEL,9,true)
	stats_panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	stats_panel.size_flags_stretch_ratio=.78
	stats_panel.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	var stats_body=ui._v(stats_panel,7)
	var stats_heading=ui._h(stats_body,7)
	_armory_chapter(stats_heading,"Боевые характеристики",24).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._button(stats_heading,"Статистика боёв",func():ui._show_actor_stats(str(p.get("id","player"))),170,34,ARMORY_CYAN)
	_armory_rule(stats_body)
	var stat_grid=GridContainer.new();stat_grid.columns=3;stat_grid.add_theme_constant_override("h_separation",6);stat_grid.add_theme_constant_override("v_separation",6);stats_body.add_child(stat_grid)
	var stats=ui.Combat.stats(p) if ui.Combat!=null else {}
	for key in ["hp","atk","matk","def","speed","crit","crit_dmg","dodge","lifesteal"]:
		_armory_metric(stat_grid,ui._stat_name(key),ui._stat_value(key,stats.get(key,0)),ARMORY_CYAN if key in ["hp","def","speed"] else ARMORY_PARCHMENT)
	var skills_panel=_armory_surface(detail_row,ARMORY_SLATE,ARMORY_STEEL,9,true)
	skills_panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	skills_panel.size_flags_stretch_ratio=1.22
	skills_panel.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	var skills_body=ui._v(skills_panel,7)
	_armory_chapter(skills_body,"Способности класса",24)
	_armory_rule(skills_body)
	var skills=GridContainer.new();skills.columns=2;skills.add_theme_constant_override("h_separation",7);skills.add_theme_constant_override("v_separation",6);skills_body.add_child(skills)
	if ui.Combat!=null:
		var cls=str(p.get("class_id","warrior"))
		var active_index=0
		for sk in ui.Combat.skills(cls):
			var kind=str(sk.get("type",""))
			# Combat.skills describes a class, and older class descriptions have
			# no id. Their first two active entries are the same primary/utility
			# slots exposed by actual battle_choice, not generic crystal icons.
			var skill_id=str(sk.get("id",""))
			if kind=="active":
				if skill_id.is_empty() and active_index<2:skill_id=["primary","utility"][active_index]
				active_index+=1
			elif kind=="basic" and skill_id.is_empty():skill_id="basic"
			var sc=_armory_surface(skills,ARMORY_ELEVATED,ARMORY_STEEL,7);sc.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var skill_row=ui._h(sc,8)
			if ui.Art!=null and ui.Art.has_method("skill_icon"):
				var tex:Texture2D=null
				if kind=="passive":
					var passive_icon=str({"warrior":"chest","assassin":"dagger","mage":"staff","berserker":"greatsword","archer":"bow"}.get(cls,"relic"))
					tex=ui.Art.icon(passive_icon,3,72)
					skill_id="passive"
				elif not skill_id.is_empty():tex=ui.Art.skill_icon(cls,skill_id,72)
				if tex!=null:
					var icon=ui._texture(skill_row,tex,64,64);icon.set_meta("class_skill_icon_id",skill_id);icon.tooltip_text=str(sk.get("name","Способность"))
			var sv=ui._v(skill_row,3);sv.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			ui._text(sv,str(sk.get("name","Способность")),18,ARMORY_PARCHMENT)
			ui._text(sv,{"basic":"Базовая атака","active":"Активная","passive":"Пассивная"}.get(kind,kind),13,ARMORY_CYAN)
			ui._text(sv,str(sk.get("description","")),15,ARMORY_MUTED,true)

func _open_slot_inventory(slot:String)->void:
	if slot not in ui.SLOT_KEYS:return
	# An explicit contextual route resets earlier filters/search so no
	# matching item can be hidden by an unrelated old inventory view.
	reset_inventory_view()
	_inventory_slot=slot
	ui._go("inventory")

func _slot_bag_button(parent:Control,slot:String,count:int,equipped:bool)->void:
	var caption:String=("Сумка · %s" if equipped else "Найти в сумке · %s")%ui._fmt(count)
	var find=ui._button(parent,caption,func():_open_slot_inventory(slot),0,32,ui.TEAL if count>0 else ui.MUTED)
	find.add_theme_font_size_override("font_size",14 if equipped else 16)
	find.set_meta("hero_bag_slot",slot);find.set_meta("hero_bag_count",count)
	find.tooltip_text="В сумке %s предметов этого слота. Показать их все и сравнить с надетым. Старые фильтры сбросятся; экипировка не меняется."%ui._fmt(count)

func _loadout_item(parent:Control,p:Dictionary,slot:String,bag_count:int)->void:
	var it:Dictionary=p.get("equipment",{}).get(slot,{})
	var equipped:bool=not it.is_empty()
	var rarity_color:Color=ui._rarity_color(ui._rarity(it)) if equipped else ARMORY_MUTED
	# Quiet steel framing with one restrained rarity accent and a dark art
	# well. Every illustration is the existing real physical item texture.
	var fill:Color=ARMORY_ELEVATED.lerp(rarity_color,.034 if equipped else .006)
	var card=_armory_surface(parent,fill,ARMORY_STEEL,6)
	card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	card.set_meta("hero_loadout_slot",slot)
	var content=ui._v(card,5)
	var row=ui._h(content,8)
	var well=_armory_surface(row,ARMORY_INK,rarity_color.darkened(.48),3)
	well.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var icon=ui._item_icon(well,it if equipped else {"slot":slot},94)
	icon.tooltip_text=ui._item_details(it);icon.set_meta("armory_item_art",slot)
	var desc=ui._v(row,2);desc.size_flags_horizontal=Control.SIZE_EXPAND_FILL;desc.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var slot_head=ui._h(desc,5)
	var slot_label=ui._text(slot_head,ui.SLOT_NAMES[slot].to_upper(),13,ARMORY_MUTED)
	slot_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if equipped:ui._text(slot_head,"+%d"%int(it.get("upgrade",0)),16,ARMORY_GOLD)
	var title=ui._text(desc,str(it.get("name","Не экипировано")),18,rarity_color if equipped else ARMORY_MUTED,true)
	if ui.display_font!=null:title.add_theme_font_override("font",ui.display_font)
	title.tooltip_text=ui._item_details(it);title.mouse_filter=Control.MOUSE_FILTER_PASS
	if equipped:
		title.text+=" · инфо"
		var summary:String="Ур. %d"%int(it.get("level",1))
		if ui.Economy.has_method("gear_item_score"):summary+=" · ГС "+ui._fmt(ui.Economy.gear_item_score(it))
		ui._text(desc,summary,15,ARMORY_CYAN,true)
		var rarity_label=ui._text(desc,ui._rarity_name(ui._rarity(it)),14,rarity_color,true)
		if not str(it.get("set_name","")).is_empty():rarity_label.text+=" · "+str(it.get("set_name"))
		var actions=ui._h(content,5)
		var upgrade_button:Button=ui._upgrade_button(actions,it,true)
		upgrade_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		upgrade_button.add_theme_font_size_override("font_size",15)
		var enhancement:Dictionary=_enhancement_data(it)
		if not enhancement.is_empty():
			upgrade_button.tooltip_text+="\n"+_enhancement_tooltip(p,enhancement)
			var shortfall:int=maxi(0,int(enhancement["cost"])-int(p.get("gold",0)))
			if shortfall>0:
				var shortage=ui._text(desc,"Не хватает %s зол."%ui._fmt(shortfall),13,ui.RED,true)
				shortage.set_meta("hero_upgrade_shortfall",str(it.get("id","")))
		_slot_bag_button(actions,slot,bag_count,true)
		if ui.game.has_method("unequip"):ui._timed_button("unequip",actions,"Снять",func():ui._action("unequip",[slot]),70,32)
	else:_slot_bag_button(content,slot,bag_count,false)

# Display-only breakdown mirrors the current qualifying gear thresholds in
# Economy.gear_visual_tier. The real current tier always comes exclusively
# from that canonical method; this does not grant, persist or simulate it.
func _visual_gate_counts(a:Dictionary,tier:int)->Dictionary:
	var total:int=0;var visible:int=0;var mythic:int=0
	var seen:Dictionary={}
	for slot in ui.Economy.SLOTS:
		var it:Variant=a.get("equipment",{}).get(slot,{})
		if not it is Dictionary or str(it.get("slot",""))!=slot or not it.get("stats") is Dictionary or it["stats"].is_empty():continue
		var id:String=str(it.get("id",""))
		if id.is_empty() or seen.has(id):continue
		seen[id]=true
		var level:int=clampi(int(it.get("level",1)),1,ui.Economy.MAX_LEVEL)
		var rarity:int=clampi(int(it.get("rarity",0)),0,5)
		var rank:int=clampi(int(it.get("upgrade",0)),0,ui.Economy.MAX_UPGRADE)
		var qualifies:bool=false
		match tier:
			1:qualifies=rarity>=2 or level>=15 or rank>=4
			2:qualifies=rarity>=4 or (rarity>=3 and level>=30) or (rarity>=2 and level>=65) or rank>=9
			3:qualifies=rarity>=3 and level>=40
			4:qualifies=(rarity>=4 and level>=60) or (rarity>=3 and level>=70 and rank>=6)
			5:qualifies=rarity>=4 and level>=75 and rank>=5
			6:qualifies=rarity>=4 and level>=90 and rank>=8
		if not qualifies:continue
		total+=1
		if slot in ui.Economy.VISIBLE_GEAR_SLOTS:visible+=1
		if rarity==5:mythic+=1
	return {"total":total,"visible":visible,"mythic":mythic}

func _visual_gate_requirements(tier:int)->String:
	match tier:
		1:return "Каждая подходящая вещь: редкая или выше, либо ур. 15+, либо заточка +4+."
		2:return "Каждая: легендарная+, или эпическая+ ур. 30+, или редкая+ ур. 65+, или заточка +9+."
		3:return "Каждая: эпическая+ ур. 40+."
		4:return "Каждая: легендарная+ ур. 60+ или эпическая+ ур. 70+ с заточкой +6+. Бои: ур. 30+ и все 5 обычных и элитных подземелий до этапа 4, либо Башня 60."
		5:return "Каждая: легендарная+ ур. 75+ с заточкой +5+. Бои: полная элита и хотя бы одно из трёх: геройское подземелье до этапа 4 при ур. 75+, Башня 80 или 10 побед в рейдах, включая Кузницу Пепла или выше."
		6:return "Каждая: легендарная+ ур. 90+ с заточкой +8+, среди них 2 мифические. Бои: ур. 75+ и все 5 обычных, элитных и геройских подземелий до этапа 4, плюс Башня 100 или завершённый сезон в топ-10 с 20 активными победами, или 10 побед в рейдах, включая Кузницу Пепла или выше."
	return ""

func _visual_gate_battles(a:Dictionary,tier:int)->String:
	if tier<4:return "Боевых условий для этого уровня нет."
	# Query the actual existing read-only achievement checks, never stored
	# badge flags, vanity purchases, imaginary raid victories or projections.
	var elite:bool=ui.Economy._difficulty_cleared(a,"elite")
	var tower:int=int(a.get("tower",0))
	if tier==4:return "Элита: %s · Башня: %d / 60"%["выполнена" if elite else "не выполнена",tower]
	var raid:bool=ui.Economy._raid_cosmetic_earned(a)
	if tier==5:return "Полная элита: %s · Одно геройское: %s · Башня: %d / 80 · Рейды: %s"%["да" if elite else "нет","да" if ui.Economy._any_heroic_cleared(a) else "нет",tower,"да" if raid else "нет"]
	return "Полное геройское: %s · Башня: %d / 100 · Сезон топ-10: %s · Рейды: %s"%["да" if ui.Economy._difficulty_cleared(a,"heroic") else "нет",tower,"да" if ui.Economy._season_cosmetic_earned(a,10,20) else "нет","да" if raid else "нет"]

func _visual_gate_panel(parent:Control,a:Dictionary,current:int)->void:
	var panel=ui._panel(parent,Color("172b32"),Color("5b827e"),6)
	panel.set_meta("visual_gate_panel",true)
	var body=ui._v(panel,4)
	var row=ui._h(body,8)
	ui._text(row,"Условия обликов",20,ui.GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var menu=OptionButton.new();menu.set_meta("visual_gate_selector",true)
	for tier in range(1,7):menu.add_item("%d · %s"%[tier,ui._visual_tier_name(tier)])
	row.add_child(menu)
	var status:Label=ui._text(body,"",15,ui.GOLD,true)
	status.set_meta("visual_gate_status",true)
	var conditions:Label=ui._text(body,"",15,ui.IVORY,true)
	conditions.set_meta("visual_gate_conditions",true)
	var progress:Label=ui._text(body,"",15,ui.TEAL,true)
	progress.set_meta("visual_gate_progress",true)
	var battles:Label=ui._text(body,"",14,ui.MUTED,true)
	battles.set_meta("visual_gate_battles",true)
	ui._text(body,"Видимые слоты: оружие, шлем, доспех, перчатки и сапоги. Условия уровней выполняются последовательно.",14,ui.MUTED,true)
	var apply=func(index:int):
		var tier:int=index+1
		status.text="Следующий облик" if tier==current+1 else ("Текущий облик" if tier==current else ("Образец выше текущего" if tier>current else "Образец ниже текущего"))
		conditions.text=_visual_gate_requirements(tier)
		var count:Dictionary=_visual_gate_counts(a,tier)
		var required:Array=[0,3,4,5,5,6,7];var visible_required:Array=[0,2,3,3,4,4,5]
		progress.text="Надето подходящих: %d / %d · видимых: %d / %d"%[count.total,required[tier],count.visible,visible_required[tier]]
		if tier==6:progress.text+=" · мифических из подходящих: %d / 2"%count.mythic
		battles.text=_visual_gate_battles(a,tier)
	menu.item_selected.connect(apply)
	var selected:int=mini(current,5);menu.select(selected);apply.call(selected)

func _visual_tier_gallery(parent:Control,a:Dictionary)->Control:
	var current=ui._visual_tier(a)
	var box=ui._panel(parent,Color("17222d"),Color("766044"),10)
	var body=ui._v(box,7)
	ui._text(body,"Семь обликов снаряжения · "+ui._class(a),24,ui.GOLD,true)
	var live:bool=a.get("equipment") is Dictionary
	ui._text(body,"Текущий облик: %d/6 · %s. Зависит от надетых вещей и подтверждённых достижений; замена или снятие вещи может снизить уровень. Остальные изображения — образцы, не экипировка." % [current,ui._visual_tier_name(current)],15,ui.MUTED,true)
	if live:_visual_gate_panel(body,a,current)
	var gallery_textures:Array=[]
	var cell_width:int=100
	var nominal_height:float=182.0
	for tier in range(7):
		var tex:Texture2D=null
		if ui._tier_art(a,tier)!=null:
			var snapshot:Dictionary={"class_id":str(a.get("class_id","warrior")),"gear_visual_tier":tier}
			# The current card is the actual worn silhouette, including genuine
			# earned/worn variations. Other cards remain neutral class examples.
			tex=preload("res://scripts/weapon_glow.gd").hero(a,420,int(a.get("avatar",0))) if live and tier==current else ui.Art.normalized_hero(snapshot,420,int(a.get("avatar",0)))
			if tex!=null:cell_width=maxi(cell_width,ceili(float(tex.get_width())*nominal_height/420.0))
		gallery_textures.append(tex)
	var grid=GridContainer.new()
	var available:float=maxf(ui.center_scroll.size.x,ui.get_viewport_rect().size.x-64.0)
	grid.columns=7 if available>=7*(cell_width+22) else 4
	grid.add_theme_constant_override("h_separation",6)
	grid.add_theme_constant_override("v_separation",6)
	body.add_child(grid)
	for tier in range(7):
		var is_current=tier==current
		var card=ui._panel(grid,Color("26343d") if is_current else Color("1d2a36"),ui.GOLD if is_current else Color("40505a"),6)
		card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		card.set_meta("visual_tier",tier)
		card.set_meta("active_visual_tier",is_current)
		var content=ui._v(card,3)
		var state_text:String="СЕЙЧАС · НАДЕТО" if is_current and live else ("ОБРАЗЕЦ · ВЫШЕ" if tier>current else ("ОБРАЗЕЦ · НИЖЕ" if tier<current else "ОБРАЗЕЦ"))
		var state=ui._text(content,state_text,13,ui.TEAL if is_current else ui.MUTED)
		state.set_meta("visual_tier_state",tier)
		state.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		var name_label=ui._text(content,"%d · %s" % [tier,ui._visual_tier_name(tier)],16,ui.GOLD if is_current else ui.IVORY,true)
		name_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		var tex:Texture2D=gallery_textures[tier]
		var preview=ui._texture(content,tex,cell_width,ceili(float(tex.get_height())*nominal_height/420.0) if tex!=null else int(nominal_height))
		preview.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		preview.set_meta("visual_tier_preview",tier)
		preview.set_meta("visual_nominal_height",int(nominal_height))
		preview.tooltip_text=ui._visual_tier_name(tier)
		if tex==null:
			# An honest empty state: the slot is not promoted as a finished image.
			preview.custom_minimum_size.y=112
			var missing_label=ui._text(content,"Графика недоступна",14,ui.MUTED,true)
			missing_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		card.set_meta("visual_art_available",tex!=null)
		var snapshot:Dictionary={"class_id":str(a.get("class_id","warrior")),"gear_visual_tier":tier}
		var caption:String=ui._outfit_caption(a if live and is_current else snapshot)
		if not caption.is_empty():
			var note=ui._text(content,caption,14,ui.TEAL if is_current else ui.MUTED,true)
			note.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	return box

func _screen_inventory() -> void:
	var p = ui._actor()
	ui._heading(ui.center,"Инвентарь","%d предметов в сумке. Улучшайте экипировку, сравнивайте находки и продавайте лишнее." % p.get("inventory",[]).size())
	var tools_panel=ui._panel(ui.center,Color("15222c"),Color("495c60"),6)
	_inventory_frame(tools_panel,Color("1b2832"),Color("6c634e"),6)
	var tools_col=ui._v(tools_panel,3)
	var tools = ui._h(tools_col,6)
	# Contextual routes (e.g. empty gear slot or pack reveal) may change the
	# applied query explicitly. Never overlay an obsolete draft on that route.
	if _inventory_draft_base!=ui.inventory_query:_inventory_draft=null
	_inventory_draft_base=ui.inventory_query
	var filter = OptionButton.new()
	filter.set_meta("inventory_rarity_filter",true)
	filter.add_item("Все редкости")
	for r in range(6): filter.add_item(ui._rarity_name(r))
	filter.select(ui.inventory_filter+1)
	tools.add_child(filter)
	ui._timed_button("quick_equip",tools,"Лучшая экипировка",func():ui._action("quick_equip"),180,39)
	var search=LineEdit.new()
	search.placeholder_text="Поиск предметов"
	search.text=ui.inventory_query if _inventory_draft==null else str(_inventory_draft)
	search.custom_minimum_size=Vector2(185,38)
	search.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	tools.add_child(search)
	var apply_search=func():
		ui.inventory_query=search.text.strip_edges();_inventory_draft=null;_inventory_draft_base=ui.inventory_query
		ui.inventory_page=0;ui.selected_item="";ui._render_center()
	search.text_submitted.connect(func(_value):apply_search.call())
	ui._button(tools,"Найти",apply_search,84,39)
	var bulk=ui._timed_button("sell_rarity",tools,"Продать редкость",func():_confirm_bulk_sale(ui.inventory_filter),146,39,ui.RED)
	bulk.disabled=ui.inventory_filter<0
	bulk.tooltip_text="Продажа всех вещей выбранной редкости в сумке, в том числе скрытых поиском и фильтрами. Сумма и количество — на подтверждении."
	# Independent selectors apply immediately, without submitting a pending
	# text search. Wearability evaluates canonical level/class requirements.
	var options=ui._h(tools_col,6)
	var slot_choices:Array=["Все слоты"]
	for slot in ui.SLOT_KEYS:slot_choices.append(ui.SLOT_NAMES[slot])
	_inventory_option(options,"slot",slot_choices,ui.SLOT_KEYS.find(_inventory_slot)+1,func(index):
		_remember_inventory_draft(search.text)
		_inventory_slot="" if index==0 else str(ui.SLOT_KEYS[index-1]);_apply_inventory_view())
	_inventory_option(options,"availability",["Все предметы","Можно надеть","Не подходит герою"],_inventory_availability,func(index):
		_remember_inventory_draft(search.text);_inventory_availability=index;_apply_inventory_view())
	var sort_menu=_inventory_option(options,"sort",["Редкость: сначала выше","ГС предмета: больше","Уровень: сначала выше","Цена продажи: выше"],_inventory_sort,func(index):
		_remember_inventory_draft(search.text);_inventory_sort=index;_apply_inventory_view())
	sort_menu.tooltip_text="ГС — оценка самого предмета, не итоговая Мощь героя. Боевые изменения показаны в осмотре."
	var spacer=Control.new();spacer.size_flags_horizontal=Control.SIZE_EXPAND_FILL;options.add_child(spacer)
	var matching:Array=[]
	var sort_keys:Dictionary={}
	var found:Dictionary={}
	for it in p.get("inventory",[]):
		if ui.inventory_filter>=0 and ui._rarity(it)!=ui.inventory_filter:continue
		if not _inventory_slot.is_empty() and str(it.get("slot",""))!=_inventory_slot:continue
		if not ui.inventory_query.is_empty() and not (str(it.get("name",""))+" "+str(ui.SLOT_NAMES.get(str(it.get("slot","")),""))).to_lower().contains(ui.inventory_query.to_lower()):continue
		if _inventory_availability!=0:
			var wearable:bool=ui._equip_error(p,it).is_empty()
			if wearable!=(_inventory_availability==1):continue
		matching.append(it)
		sort_keys[str(it.get("id",""))]=_inventory_sort_key(it)
	# Cache evaluations once per item. ID resolves true ties deterministically;
	# neither source inventory nor actor state is changed by presentation.
	matching.sort_custom(func(a,b):
		var aid:String=str(a.get("id",""));var bid:String=str(b.get("id",""))
		if sort_keys[aid]==sort_keys[bid]:return aid<bid
		return sort_keys[aid]>sort_keys[bid])
	var pages=maxi(1,ceili(float(matching.size())/ui.INVENTORY_PAGE_SIZE))
	# Exact physical item from a contextual route. Use this same sorted
	# catalogue (including ties), not a guessed page or a name search.
	var focus_id:String=_inventory_focus_id
	_inventory_focus_id=""
	if not focus_id.is_empty():
		for i in range(matching.size()):
			if str(matching[i].get("id",""))==focus_id:
				ui.inventory_page=floori(float(i)/float(ui.INVENTORY_PAGE_SIZE))
				ui.selected_item=focus_id
				break
	ui.inventory_page=clampi(ui.inventory_page,0,pages-1)
	var pager=ui._h(options,5)
	var prev=ui._button(pager,"‹ Назад",func():ui.inventory_page-=1;ui._render_center(),94,33)
	prev.disabled=ui.inventory_page<=0
	var pinfo=ui._text(pager,"Страница %d / %d · %d предметов" % [ui.inventory_page+1,pages,matching.size()],16,ui.MUTED)
	pinfo.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var next=ui._button(pager,"Далее ›",func():ui.inventory_page+=1;ui._render_center(),94,33)
	next.disabled=ui.inventory_page>=pages-1
	var state_row=ui._h(tools_col,6)
	var state:Label=ui._text(state_row,_inventory_search_caption(),14,ui.GOLD if _inventory_draft!=null else ui.MUTED,true)
	state.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	state.set_meta("inventory_search_status",true)
	search.text_changed.connect(func(value):
		if not state.is_inside_tree():return
		_remember_inventory_draft(value)
		state.text=_inventory_search_caption()
		state.add_theme_color_override("font_color",ui.GOLD if _inventory_draft!=null else ui.MUTED)
	)
	filter.item_selected.connect(func(idx):
		_remember_inventory_draft(search.text)
		ui.inventory_filter=idx-1;ui.inventory_page=0;ui.selected_item="";ui._render_center()
	)
	ui._button(state_row,"Сбросить фильтр",func():
		reset_inventory_view();ui._render_center()
	,145,30,ui.TEAL)
	var body=ui._h(ui.center,12)
	var grid=GridContainer.new()
	grid.columns=4
	grid.add_theme_constant_override("h_separation",7)
	grid.add_theme_constant_override("v_separation",6)
	grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	body.add_child(grid)
	var page_items=matching.slice(ui.inventory_page*ui.INVENTORY_PAGE_SIZE,mini(matching.size(),(ui.inventory_page+1)*ui.INVENTORY_PAGE_SIZE))
	# Keep the inspected item on the visible page. Actions no longer target a
	# stale previous-page selection after changing pages or removing an item.
	for it in page_items:
		if str(it.get("id",""))==ui.selected_item:found=it;break
	if found.is_empty() and not page_items.is_empty():
		found=page_items.front()
		ui.selected_item=str(found.get("id",""))
	for it in page_items:
		var rarity=ui._rarity(it)
		var color=ui._rarity_color(rarity)
		var selected=str(it.get("id",""))==ui.selected_item
		var cell=Button.new()
		cell.custom_minimum_size=Vector2(175,102)
		cell.set_meta("inventory_item_id",str(it.get("id","")))
		cell.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		cell.clip_contents=true
		cell.tooltip_text=ui._item_details(it)
		var rejection=ui._equip_error(p,it)
		if not rejection.is_empty():cell.tooltip_text+="\nНе подходит: "+rejection
		var cell_fill=Color("13212c").lerp(color,.046 if not selected else .105)
		var cell_style=ui._style(cell_fill,ui.GOLD if selected else color.darkened(.25 if rarity>=3 else .38),1,0)
		cell_style.border_width_left=3
		cell_style.border_width_bottom=2
		if selected:cell_style.border_width_top=2;cell_style.border_width_bottom=2
		cell_style.set_corner_radius_all(3)
		cell.add_theme_stylebox_override("normal",cell_style)
		cell.add_theme_stylebox_override("hover",ui._style(cell_fill.lightened(.13),color.lightened(.28),2,0))
		cell.add_theme_stylebox_override("pressed",ui._style(cell_fill.lightened(.09),ui.GOLD,2,0))
		cell.add_theme_stylebox_override("focus",ui._style(Color(0,0,0,0),ui.GOLD,2,0))
		grid.add_child(cell)
		var content=MarginContainer.new()
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.add_theme_constant_override("margin_left",7);content.add_theme_constant_override("margin_right",7)
		content.add_theme_constant_override("margin_top",7);content.add_theme_constant_override("margin_bottom",6)
		content.mouse_filter=Control.MOUSE_FILTER_IGNORE
		cell.add_child(content)
		var row=ui._h(content,8);row.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var icon_art=ui._item_icon(row,it,78);icon_art.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var info=ui._v(row,1);info.size_flags_horizontal=Control.SIZE_EXPAND_FILL;info.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var title=ui._text(info,str(it.get("name","Предмет")),16,color)
		title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;title.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var status=ui._text(info,"+%d · %s" % [it.get("upgrade",0),ui._rarity_name(rarity)],14,color)
		status.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;status.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var meta=ui._text(info,"Ур. %s · %s" % [it.get("level",1),ui.SLOT_NAMES.get(str(it.get("slot","")),"")],14,ui.MUTED)
		meta.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;meta.mouse_filter=Control.MOUSE_FILTER_IGNORE
		if ui.Economy.has_method("gear_item_score"):
			var gear=ui._text(info,"ГС "+ui._fmt(ui.Economy.gear_item_score(it)) if rejection.is_empty() else "Не подходит",15,ui.TEAL if rejection.is_empty() else ui.RED)
			gear.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;gear.mouse_filter=Control.MOUSE_FILTER_IGNORE
			gear.set_meta("inventory_card_status",true)
		cell.custom_minimum_size.y=maxf(102.0,content.get_combined_minimum_size().y+4.0)
		if selected:
			cell.set_meta("inventory_selected",true)
			if not focus_id.is_empty() and str(it.get("id",""))==focus_id:
				ui.center_scroll.call_deferred("ensure_control_visible",cell)
		cell.pressed.connect(func():ui.selected_item=str(it.get("id",""));ui._render_center(true))
	if matching.is_empty():
		ui.selected_item=""
		grid.columns=1
		var empty=ui._panel(grid,Color("162b3b"),Color("498c9e"),12)
		empty.custom_minimum_size=Vector2(450,125)
		empty.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var empty_body=ui._v(empty,8)
		var has_bag:bool=not p.get("inventory",[]).is_empty()
		ui._text(empty_body,"Нет предметов по выбранным фильтрам" if has_bag else "Сумка пуста",24,ui.GOLD,true)
		ui._text(empty_body,"В сумке есть другие находки. Измените условия или сбросьте фильтр." if has_bag else "Новые предметы ждут в подземельях и сундуках.",18,ui.MUTED,true)
		var links=ui._h(empty_body,8)
		ui._button(links,"Подземелья",func():ui._go("dungeon"),150,44,ui.TEAL)
		ui._button(links,"Сундуки",func():ui._go("packs"),130,44,ui.GOLD)
		return
	var sidebar = ui._panel(body,Color("17242e"),Color("7c6a4b"),10)
	_inventory_frame(sidebar,Color("15222c"),Color("756447"),8)
	# Match original horizontal margin (10) and vertical margin (8).
	var sidebar_style:StyleBoxFlat=sidebar.get_theme_stylebox("panel")
	sidebar_style.content_margin_left=10;sidebar_style.content_margin_right=10
	sidebar.custom_minimum_size.x = 516
	var detail = ui._v(sidebar,5)
	detail.set_meta("inventory_inspector",true)
	if found.is_empty():
		ui._text(detail,"Выберите предмет",22,ui.GOLD)
		return
	detail.set_meta("inventory_selected_id",str(found.get("id","")))
	var slot=str(found.get("slot",""))
	var current:Dictionary=p.get("equipment",{}).get(slot,{})
	ui._text(detail,"Осмотр · "+str(ui.SLOT_NAMES.get(slot,slot)),23,ui.GOLD,true)
	var items=ui._h(detail,6)
	_item_summary(items,current,"НАДЕТО",slot)
	_item_summary(items,found,"В СУМКЕ",slot)
	var id = str(found.get("id",""))
	var rejection=ui._equip_error(p,found)
	if not rejection.is_empty():ui._text(detail,rejection,16,ui.RED,true)
	var actions=ui._h(detail,6)
	var equip_button=ui._timed_button("equip",actions,"Надеть" if rejection.is_empty() else "Надеть нельзя",func():ui.selected_item="";ui._action("equip",[id]),0,43,ui.GREEN)
	equip_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	equip_button.set_meta("inspector_action_item",id)
	equip_button.disabled=not rejection.is_empty()
	equip_button.tooltip_text=rejection if not rejection.is_empty() else "Заменить текущий предмет в этом слоте"
	var sell_button=ui._timed_button("sell",actions,"Продать за %s" % ui._fmt(found.get("sell_price",0)),func():ui.selected_item="";ui._action("sell",[id]),0,43,ui.RED)
	sell_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	sell_button.set_meta("inspector_action_item",id)
	if ui.Economy != null:_inventory_enhancement(detail,p,found)
	if ui.Economy!=null and rejection.is_empty():_compare_equipment(detail,p,found)
	# Exact source item attributes remain in the inspector and item tooltips.
	# Place the purchase/equip decision above details rather than below a
	# duplicate wall of statistics.
	ui._line(detail)
	_item_properties(detail,found)

# Read-only projection. Use the same canonical transform as Economy.upgrade
# and its published next-rank quote: no duplicate balance/chance formula, RNG
# or mutation of the actual item/hero. Values describe success only.
func _enhancement_data(item:Dictionary)->Dictionary:
	if not ui.Economy.has_method("upgrade_preview"):return {}
	var quote:Dictionary=ui.Economy.upgrade_preview(item)
	if quote.is_empty():return {}
	var improved:Dictionary=item.duplicate(true)
	improved["upgrade"]=int(quote["rank_after"])
	ui.Economy._recompute_item(improved)
	quote["gs_before"]=ui.Economy.gear_item_score(item)
	quote["gs_after"]=ui.Economy.gear_item_score(improved)
	# Primary properties first, followed by any other affected total stat.
	var keys:Array=item.get("main_stats",{}).keys()
	for key in ui.Economy.STAT_KEYS:
		if key not in keys:keys.append(key)
	var lines:PackedStringArray=[]
	for key in keys:
		var before:float=float(item.get("stats",{}).get(key,0))
		var after:float=float(improved.get("stats",{}).get(key,0))
		if is_zero_approx(after-before):continue
		var old_text:String=ui._stat_value(str(key),before);var new_text:String=ui._stat_value(str(key),after)
		if old_text!=new_text:lines.append("%s %s → %s"%[ui._stat_name(str(key)),old_text,new_text])
	quote["stat_lines"]=lines
	return quote

func _enhancement_wallet(p:Dictionary,quote:Dictionary)->String:
	var gold:int=int(p.get("gold",0));var cost:int=int(quote["cost"])
	if gold<cost:return "Не хватает %s зол. · в кошельке %s"%[ui._fmt(cost-gold),ui._fmt(gold)]
	return "После попытки: %s зол. в кошельке"%ui._fmt(gold-cost)

func _enhancement_tooltip(p:Dictionary,quote:Dictionary)->String:
	var lines:PackedStringArray=["ГС предмета при успехе: %s → %s"%[ui._fmt(quote["gs_before"]),ui._fmt(quote["gs_after"])],_enhancement_wallet(p,quote)]
	var stat_lines:PackedStringArray=quote["stat_lines"]
	if not stat_lines.is_empty():lines.append("Характеристики предмета при успехе: "+", ".join(stat_lines))
	return "\n".join(lines)

func _inventory_enhancement(detail:Control,p:Dictionary,item:Dictionary)->void:
	var button:Button=ui._upgrade_button(detail,item,false)
	var quote:Dictionary=_enhancement_data(item)
	if quote.is_empty():
		ui._text(detail,ui._upgrade_hint(item),15,ui.MUTED,true)
		return
	var id:String=str(item.get("id",""))
	button.tooltip_text+="\n"+_enhancement_tooltip(p,quote)
	var panel=ui._panel(detail,Color("1b2b35"),Color("536257"),5)
	panel.set_meta("inventory_upgrade_preview",id)
	var body=ui._v(panel,2)
	var row=ui._h(body,5)
	ui._text(row,"Ранг +%d → +%d"%[quote["rank_before"],quote["rank_after"]],15,ui.GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(row,"Цена %s зол. · шанс %s%%"%[ui._fmt(quote["cost"]),str(snappedf(float(quote["chance"])*100.0,.1))],14,ui.TEAL)
	var wallet:Label=ui._text(body,_enhancement_wallet(p,quote),15,ui.RED if int(p.get("gold",0))<int(quote["cost"]) else ui.MUTED,true)
	wallet.set_meta("upgrade_wallet_state",id)
	var gain=ui._text(body,"ГС предмета при успехе: %s → %s (+%s)"%[ui._fmt(quote["gs_before"]),ui._fmt(quote["gs_after"]),ui._fmt(quote["gear_score_gain"])],15,ui.GREEN,true)
	gain.set_meta("upgrade_gs_preview",id)
	var stat_lines:PackedStringArray=quote["stat_lines"]
	if not stat_lines.is_empty():
		var stat_preview=ui._text(body,"При успехе: "+" · ".join(stat_lines.slice(0,3)),14,ui.IVORY,true)
		stat_preview.set_meta("upgrade_stat_preview",id)
		stat_preview.tooltip_text="Характеристики предмета при успехе:\n"+"\n".join(stat_lines)
		stat_preview.mouse_filter=Control.MOUSE_FILTER_PASS
		if stat_lines.size()>3:stat_preview.text+=" · ещё %d (подсказка)"%(stat_lines.size()-3)
	if float(quote["chance"])<1.0:
		ui._text(body,"В среднем %s зол. до следующего ранга (не гарантия)."%ui._fmt(quote["expected_gold"]),14,ui.MUTED,true)
		var safety=ui._text(body,"Неудача расходует золото; предмет и прежняя заточка сохраняются.",14,ui.GOLD,true)
		safety.set_meta("upgrade_failure_note",id)

func _remember_inventory_draft(value:String)->void:
	_inventory_draft_base=ui.inventory_query
	_inventory_draft=null if value==ui.inventory_query else value

func _inventory_search_caption()->String:
	var applied:String="Поиск: «%s»."%ui.inventory_query if not ui.inventory_query.is_empty() else "Поиск: все названия."
	if _inventory_draft!=null:applied+=" Новый запрос не применён; нажмите «Найти»."
	if ui.inventory_filter>=0:applied+=" Продажа редкости включает всю сумку, даже скрытые поиском и фильтрами вещи."
	return applied

func _metric(parent:Control,caption:String,value:String,accent:Color,hint:String="")->void:
	var card=ui._panel(parent,Color("182630"),Color("425054"),5)
	card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var col=ui._v(card,1)
	var heading=ui._text(col,caption,13,ui.MUTED,true)
	heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var number=ui._text(col,value,20,accent,true)
	number.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	if not hint.is_empty():
		var label=ui._text(col,hint,13,ui.MUTED,true)
		label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER

func _item_summary(parent:Control,it:Dictionary,caption:String,slot:String)->void:
	var color:Color=ui._rarity_color(ui._rarity(it)) if not it.is_empty() else ui.MUTED
	var card=ui._panel(parent,Color("192631").lerp(color,.04),color.darkened(.30),4)
	_inventory_frame(card,Color("182630").lerp(color,.05),color.darkened(.28),4)
	card.custom_minimum_size.x=180
	card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var col=ui._v(card,2)
	var cap=ui._text(col,caption,13,ui.MUTED)
	cap.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var art=ui._h(col,4)
	art.alignment=BoxContainer.ALIGNMENT_CENTER
	ui._item_icon(art,it if not it.is_empty() else {"slot":slot},76)
	var name=ui._text(col,str(it.get("name","Пустой слот")),16,color,true)
	name.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	name.tooltip_text=ui._item_details(it)
	if not it.is_empty():
		var meta=ui._text(col,"%s · ур. %d · +%d" % [ui._rarity_name(ui._rarity(it)),it.get("level",1),it.get("upgrade",0)],14,color,true)
		meta.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		if ui._has_gear_score():
			var gs=ui._text(col,"ГС "+ui._fmt(ui.Economy.gear_item_score(it)),15,ui.TEAL)
			gs.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	else:
		var none=ui._text(col,"Нет надетой вещи",14,ui.MUTED)
		none.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER

func _property_grid(parent:Control,stats:Dictionary,delta:bool=false)->void:
	var cards=GridContainer.new()
	cards.columns=2
	cards.add_theme_constant_override("h_separation",5)
	cards.add_theme_constant_override("v_separation",3)
	parent.add_child(cards)
	for key in stats:
		if delta and is_zero_approx(float(stats[key])):continue
		var value:String=ui._stat_value(str(key),stats[key])
		if delta and float(stats[key])>0 and not value.begins_with("+"):value="+"+value
		var block=ui._panel(cards,Color("1a2934"),Color("35454e"),2)
		block.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var row=ui._h(block,4)
		var heading=ui._text(row,ui._stat_name(str(key)),13,ui.MUTED,true)
		heading.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var info=ui._text(row,value,15,_delta_color(float(stats[key])) if delta else ui.IVORY)
		info.horizontal_alignment=HORIZONTAL_ALIGNMENT_RIGHT
		block.tooltip_text=heading.text+": "+value

func _item_properties(detail:Control,it:Dictionary)->void:
	# The exact name, rarity, level, GS, enchant preview and sale price
	# already live in the header and action blocks. Below them put only
	# additional item properties, in native text, without a repeated wall.
	ui._text(detail,"Свойства предмета в сумке",19,ui.GOLD)
	var slot:String=str(it.get("slot",""))
	if slot=="weapon":
		match str(it.get("weapon_type","")):
			"two_handed_sword":ui._text(detail,"Двуручный меч · класс Берсерк",14,ui.TEAL,true)
			"bow":ui._text(detail,"Лук · класс Лучник",14,ui.TEAL,true)
	if not str(it.get("set_id","")).is_empty():ui._text(detail,"Комплект · "+str(it.get("set_name",it.get("set_id",""))),15,ui.GOLD,true)
	var main:Dictionary=it.get("main_stats",{})
	var bonus:Dictionary=it.get("bonus_stats",{})
	if not main.is_empty():
		ui._text(detail,"Основные характеристики",14,ui.MUTED)
		_property_grid(detail,main)
		if not bonus.is_empty():
			ui._text(detail,"Дополнительные свойства",14,ui.MUTED)
			_property_grid(detail,bonus)
	else:_property_grid(detail,it.get("stats",{}))
	var affix:Dictionary=it.get("special_affix",{}) if it.get("special_affix",{}) is Dictionary else {}
	if not affix.is_empty():
		var card=ui._panel(detail,Color("242531"),ui._rarity_color(ui._rarity(it)).darkened(.25),4)
		var v=ui._v(card,2)
		ui._text(v,"Особый аффикс · "+str(affix.get("name","")),16,ui.GOLD,true)
		ui._text(v,ui._stat_name(str(affix.get("stat","")))+": "+ui._stat_value(str(affix.get("stat","")),affix.get("bonus",0)),14,ui.IVORY,true)
	var source:String=str(it.get("source",""))
	if not source.is_empty():ui._text(detail,"Источник: "+source,14,ui.MUTED,true)

func _compare_equipment(detail:Control,p:Dictionary,found:Dictionary)->void:
	var projection:Dictionary=EquipmentComparison.replacement(p,found)
	if projection.is_empty():return
	var compare:Dictionary=ui.Economy.compare_items(p,found)
	var hypothetical:Dictionary=projection["hypothetical"]
	var grid=ui._h(detail,6)
	if ui._has_gear_score():
		var gs_delta:int=projection["gs_delta"]
		_metric(grid,"ГС ПОСЛЕ ЗАМЕНЫ",ui._fmt(projection["gs_after"]),_delta_color(gs_delta),"%+d"%gs_delta)
	var power_delta:int=projection["power_delta"]
	_metric(grid,"МОЩЬ ПОСЛЕ ЗАМЕНЫ",ui._fmt(projection["power_after"]),_delta_color(power_delta),"%+d"%power_delta)
	var score=float(compare.get("score_delta",0))
	ui._text(detail,"Оценка сборки: %s%s" % ["+" if score>0 else "",str(snappedf(score,.01))],15,_delta_color(score))
	var next_tier=ui._visual_tier(hypothetical)
	if next_tier!=ui._visual_tier(p):ui._text(detail,"Облик после замены: %d/6 · %s" % [next_tier,ui._visual_tier_name(next_tier)],15,ui.TEAL,true)
	var glow:Dictionary=preload("res://scripts/weapon_upgrade_visual.gd").replacement_preview(p,found)
	if not glow.is_empty():
		ui._text(detail,"Оружие: +%d · %s → +%d · %s"%[glow["rank_before"],glow["caption_before"],glow["rank_after"],glow["caption_after"]],15,ui.TEAL,true)
	VisualInspector.add_comparison_button(ui,detail,p,str(found.get("id","")))
	var delta:Dictionary=projection["delta"]
	var set_change:Dictionary=compare.get("set_delta",{})
	ui._text(detail,"Изменения характеристик",17,ui.GOLD)
	if delta.is_empty():
		ui._text(detail,"Боевые характеристики не изменятся.",15,ui.MUTED,true)
	else:
		var combat_delta:Dictionary={}
		for key in ["hp","atk","matk","def","speed","crit","crit_dmg","dodge","lifesteal"]:
			if delta.has(key) and not is_zero_approx(float(delta[key])):combat_delta[key]=delta[key]
		_property_grid(detail,combat_delta,true)
	if not set_change.is_empty():
		ui._text(detail,"Бонусы комплекта (до боевых ограничений)",14,ui.TEAL)
		_property_grid(detail,set_change,true)

func _delta_color(change:float)->Color:
	return ui.GREEN if change>0 else ui.RED if change<0 else ui.MUTED

func _confirm_bulk_sale(r:int)->void:
	if r<0:return
	if ui._timing_blocked("sell_rarity"):ui._show_notice("Герой занят другим действием.");return
	var quote:Dictionary=ui.Economy.rarity_sale_quote(ui._actor(),r)
	if not quote.get("ok",false):ui._show_notice(str(quote["error"]));return
	var count:int=quote["count"];var total:int=quote["gold"]
	if count==0:ui._show_notice("В сумке нет предметов этой редкости.");return
	var prices:Dictionary=quote["prices"].duplicate(true)
	var d=ConfirmationDialog.new()
	d.set_meta("bulk_sale_confirmation",true)
	d.title="Массовая продажа"
	d.dialog_autowrap=true
	d.min_size=Vector2i(565,200)
	d.dialog_text="Продать %d предметов редкости «%s» за %s золота?\nЭто все вещи этой редкости в сумке, включая скрытые текущим поиском и фильтрами. Новые находки и экипированные вещи не продаются." % [count,ui._rarity_name(r),ui._fmt(total)]
	if ui._timing_enabled():d.dialog_text+="\nПродажа займёт %d игровых секунд; золото после завершения."%count
	d.ok_button_text="Продать"
	d.cancel_button_text="Отмена"
	d.confirmed.connect(func():ui.selected_item="";ui._action("sell_rarity",[r,prices]);d.queue_free())
	d.canceled.connect(d.queue_free)
	ui.add_child(d)
	d.popup_centered(Vector2i(565,200))

