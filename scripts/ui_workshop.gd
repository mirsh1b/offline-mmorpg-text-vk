extends RefCounted
const Tactics=preload("res://scripts/tactics_experience.gd")

# Hero loadout, visual-tier gallery, item bag and sale confirmation.
# Inventory selection, theme, item helpers and durable actions stay on the
# shell. This controller only builds the existing controls.
var ui

func _init(owner)->void:
	ui=owner

func _screen_hero() -> void:
	var p=ui._actor()
	ui._heading(ui.center,"Герой","%s · %s · уровень %d" % [p.get("nick",""),ui._class(p),p.get("level",1)])
	var main=ui._h(ui.center,16)
	var hero_card=ui._panel(main,Color("1c2931"),Color("806747"),10)
	hero_card.custom_minimum_size.x=430
	var hv=ui._v(hero_card,4)
	ui._hero_stage(hv,p,410,402)
	var xp=ProgressBar.new();xp.max_value=maxi(1,int(ui.Economy.xp_needed(int(p.get("level",1)))) if ui.Economy!=null else 100);xp.value=p.get("xp",0);xp.show_percentage=false;xp.custom_minimum_size.y=13;hv.add_child(xp)
	ui._text(hv,"Опыт: %s / %s" % [ui._fmt(p.get("xp",0)),ui._fmt(xp.max_value)],15,ui.MUTED)
	if ui._has_gear_score():ui._text(hv,"ГС — надетые вещи · Мощь — итоговая сила",15,ui.TEAL,true)
	ui._text(hv,"Облик снаряжения %d/6: %s" % [ui._visual_tier(p),ui._visual_tier_name(ui._visual_tier(p))],16,ui.GOLD,true)
	ui._button(hv,"Сравнить 7 обликов",func():
		if is_instance_valid(ui.tier_gallery_view):ui.center_scroll.ensure_control_visible(ui.tier_gallery_view)
	,0,38,ui.TEAL)
	if str(p.get("class_id",""))=="berserker":ui._text(hv,"Двуручный меч · без щита",16,ui._class_color("berserker"),true)
	if str(p.get("class_id",""))=="archer":ui._text(hv,"Лук · дальний физический бой · без щита",16,ui._class_color("archer"),true)
	ui._text(hv,"Рейтинг %s · %s" % [ui._fmt(p.get("rating",1000)),ui.game.league(int(p.get("rating",1000)))],18,ui.GOLD,true)
	ui._text(hv,"Победы / поражения: %d / %d · VIP %d" % [p.get("wins",0),p.get("losses",0),p.get("vip",0)],16,ui.IVORY,true)
	if not str(p.get("active_title","")).is_empty():ui._text(hv,"Титул: "+str(p.get("active_title","")),17,ui.GOLD,true)
	var controls=GridContainer.new();controls.columns=2;controls.add_theme_constant_override("h_separation",5);controls.add_theme_constant_override("v_separation",4);hv.add_child(controls)
	ui._button(controls,"Инвентарь",func():ui._go("inventory"),0,34).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._timed_button("quick_equip",controls,"Лучшая экипировка",func():ui._action("quick_equip"),0,34).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if ui.Economy!=null and ui.Economy.has_method("collection_catalog"):ui._button(controls,"Коллекции",func():ui._go("collection"),0,34,ui.TEAL).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if ui._has_cosmetics():ui._button(controls,"Облик и ауры",func():ui._go("wardrobe"),0,34,ui.TEAL).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var tactics:Dictionary=Tactics.view(p)
	ui._text(hv,"Тактика · ур. %d · %d/%d XP"%[tactics["level"],tactics["xp"],tactics["next_xp"]],16,ui.TEAL,true).tooltip_text="Опыт реально выполненных решений в командных боях. Без бонуса к боевым параметрам и наградам."
	ui._button(hv,"Статистика боёв",func():ui._show_actor_stats(str(p.get("id","player"))),0,34,ui.TEAL)
	var loadout=ui._v(main,10)
	loadout.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(loadout,"Экипировка и улучшения",27,ui.GOLD)
	var grid=GridContainer.new()
	grid.columns=3
	grid.add_theme_constant_override("h_separation",7)
	grid.add_theme_constant_override("v_separation",7)
	loadout.add_child(grid)
	for slot in ui.SLOT_KEYS:
		var it=p.get("equipment",{}).get(slot,{})
		var card=ui._panel(grid,Color("202b34").lerp(ui._rarity_color(ui._rarity(it)),.045),ui._rarity_color(ui._rarity(it)),7)
		card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var row=ui._h(card,6)
		ui._item_icon(row,it if not it.is_empty() else {"slot":slot},57)
		var desc=ui._v(row,2)
		desc.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(desc,ui.SLOT_NAMES[slot],13,ui.MUTED)
		var title=ui._text(desc,str(it.get("name","Пусто")),18,ui._rarity_color(ui._rarity(it)),true)
		title.tooltip_text=ui._item_details(it)
		if not it.is_empty():
			ui._text(desc,"Ур. %d · +%d" % [it.get("level",1),it.get("upgrade",0)],14,ui.MUTED)
			if ui.Economy.has_method("gear_item_score"):ui._text(desc,"ГС "+ui._fmt(ui.Economy.gear_item_score(it)),14,ui.TEAL)
			var tools=ui._v(row,2)
			ui._upgrade_button(tools,it,true)
			if ui.game.has_method("unequip"):ui._timed_button("unequip",tools,"Снять",func():ui._action("unequip",[slot]),85,31)
	ui._line(loadout)
	ui._text(loadout,"Боевые характеристики",27,ui.GOLD)
	var stat_grid=GridContainer.new();stat_grid.columns=3;stat_grid.add_theme_constant_override("h_separation",6);stat_grid.add_theme_constant_override("v_separation",5);loadout.add_child(stat_grid)
	var stats=ui.Combat.stats(p) if ui.Combat!=null else {}
	for key in ["hp","atk","matk","def","speed","crit","crit_dmg","dodge","lifesteal"]:
		var card=ui._panel(stat_grid,Color("1b2931"),Color("495f65"),4);card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var row=ui._h(card,7)
		ui._text(row,ui._stat_name(key),15,ui.MUTED).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(row,ui._stat_value(key,stats.get(key,0)),18,ui.TEAL if key in ["hp","def","speed"] else ui.GOLD)
	ui._line(loadout)
	ui._text(loadout,"Способности класса",27,ui.GOLD)
	var skills=GridContainer.new();skills.columns=2;skills.add_theme_constant_override("h_separation",7);skills.add_theme_constant_override("v_separation",5);loadout.add_child(skills)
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
			var sc=ui._panel(skills,Color("1d2b34"),Color("64716b"),7);sc.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var skill_row=ui._h(sc,8)
			if ui.Art!=null and ui.Art.has_method("skill_icon"):
				var tex:Texture2D=null
				if kind=="passive":
					var passive_icon=str({"warrior":"chest","assassin":"dagger","mage":"staff","berserker":"greatsword","archer":"bow"}.get(cls,"relic"))
					tex=ui.Art.icon(passive_icon,3,56)
					skill_id="passive"
				elif not skill_id.is_empty():tex=ui.Art.skill_icon(cls,skill_id,56)
				if tex!=null:
					var icon=ui._texture(skill_row,tex,48,48);icon.set_meta("class_skill_icon_id",skill_id);icon.tooltip_text=str(sk.get("name","Способность"))
			var sv=ui._v(skill_row,3);sv.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			ui._text(sv,str(sk.get("name","Способность")),19,ui.GOLD)
			ui._text(sv,{"basic":"Базовая атака","active":"Активная","passive":"Пассивная"}.get(kind,kind),13,ui.TEAL)
			ui._text(sv,str(sk.get("description","")),16,ui.IVORY,true)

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

func _visual_tier_gallery(parent:Control,a:Dictionary)->Control:
	var current=ui._visual_tier(a)
	var box=ui._panel(parent,Color("132b3a"),Color("438ca3"),10)
	var body=ui._v(box,7)
	ui._text(body,"Семь обликов снаряжения · "+ui._class(a),24,ui.GOLD,true)
	ui._text(body,"Текущий облик: %d/6 · %s. Меняется только от фактически надетых вещей и подтверждённых достижений; ниже — образцы, не экипировка." % [current,ui._visual_tier_name(current)],15,ui.MUTED,true)
	var gallery_textures:Array=[]
	var cell_width:int=100
	for tier in range(7):
		var tex:Texture2D=null
		if ui._tier_art(a,tier)!=null:
			var snapshot:Dictionary={"class_id":str(a.get("class_id","warrior")),"gear_visual_tier":tier}
			tex=ui.Art.normalized_hero(snapshot,420,int(a.get("avatar",0)))
			if tex!=null:cell_width=maxi(cell_width,ceili(float(tex.get_width())*150.0/420.0))
		gallery_textures.append(tex)
	var grid=GridContainer.new()
	var available:float=maxf(ui.center_scroll.size.x,ui.get_viewport_rect().size.x-64.0)
	grid.columns=7 if available>=7*(cell_width+22) else 4
	grid.add_theme_constant_override("h_separation",6)
	grid.add_theme_constant_override("v_separation",6)
	body.add_child(grid)
	for tier in range(7):
		var is_current=tier==current
		var card=ui._panel(grid,Color("193344"),ui.GOLD if is_current else Color("3b7284"),5)
		card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		card.set_meta("visual_tier",tier)
		card.set_meta("active_visual_tier",is_current)
		var content=ui._v(card,3)
		var name_label=ui._text(content,"%d · %s" % [tier,ui._visual_tier_name(tier)],15,ui.GOLD if is_current else ui.IVORY,true)
		name_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		var tex:Texture2D=gallery_textures[tier]
		var preview=ui._texture(content,tex,cell_width,ceili(float(tex.get_height())*150.0/420.0) if tex!=null else 150)
		preview.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		preview.set_meta("visual_tier_preview",tier)
		preview.set_meta("visual_nominal_height",150)
		preview.tooltip_text=ui._visual_tier_name(tier)
		if tex==null:
			# An honest empty state: the slot is not promoted as a finished image.
			preview.custom_minimum_size.y=112
			var missing_label=ui._text(content,"Графика недоступна",14,ui.MUTED,true)
			missing_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		card.set_meta("visual_art_available",tex!=null)
		var status=ui._text(content,"ТЕКУЩИЙ" if is_current else "Образец",13,ui.TEAL if is_current else ui.MUTED)
		status.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	return box

func _screen_inventory() -> void:
	var p = ui._actor()
	ui._heading(ui.center,"Инвентарь","%d предметов в сумке. Улучшайте экипировку, сравнивайте находки и продавайте лишнее." % p.get("inventory",[]).size())
	var tools = ui._h(ui.center,6)
	var filter = OptionButton.new()
	filter.add_item("Все редкости")
	for r in range(6): filter.add_item(ui._rarity_name(r))
	filter.select(ui.inventory_filter+1)
	filter.item_selected.connect(func(idx): ui.inventory_filter=idx-1;ui.inventory_page=0;ui.selected_item="";ui._render_center())
	tools.add_child(filter)
	ui._timed_button("quick_equip",tools,"Лучшая экипировка",func():ui._action("quick_equip"),180,39)
	var search=LineEdit.new()
	search.placeholder_text="Поиск предметов"
	search.text=ui.inventory_query
	search.custom_minimum_size=Vector2(185,38)
	search.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	search.text_submitted.connect(func(value):ui.inventory_query=value.strip_edges();ui.inventory_page=0;ui.selected_item="";ui._render_center())
	tools.add_child(search)
	ui._button(tools,"Найти",func():ui.inventory_query=search.text.strip_edges();ui.inventory_page=0;ui.selected_item="";ui._render_center(),84,39)
	var bulk=ui._timed_button("sell_rarity",tools,"Продать редкость",func():_confirm_bulk_sale(ui.inventory_filter),146,39,ui.RED)
	bulk.disabled=ui.inventory_filter<0
	bulk.tooltip_text="Выберите редкость, чтобы продать только предметы этой редкости в сумке."
	var loot: Array = p.get("inventory",[]).duplicate()
	loot.sort_custom(func(a,b): return int(a.get("rarity",0))*1000+int(a.get("level",1)) > int(b.get("rarity",0))*1000+int(b.get("level",1)))
	var matching:Array=[]
	var found:Dictionary={}
	for it in loot:
		if ui.inventory_filter>=0 and ui._rarity(it)!=ui.inventory_filter:continue
		if not ui.inventory_query.is_empty() and not (str(it.get("name",""))+" "+str(ui.SLOT_NAMES.get(str(it.get("slot","")),""))).to_lower().contains(ui.inventory_query.to_lower()):continue
		matching.append(it)
		if str(it.get("id",""))==ui.selected_item:found=it
	var pages=maxi(1,ceili(float(matching.size())/ui.INVENTORY_PAGE_SIZE))
	ui.inventory_page=clampi(ui.inventory_page,0,pages-1)
	var pager=ui._h(ui.center,5)
	var prev=ui._button(pager,"‹ Назад",func():ui.inventory_page-=1;ui._render_center(),102,33)
	prev.disabled=ui.inventory_page<=0
	var pinfo=ui._text(pager,"Страница %d / %d · %d предметов" % [ui.inventory_page+1,pages,matching.size()],16,ui.MUTED)
	pinfo.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	pinfo.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var next=ui._button(pager,"Далее ›",func():ui.inventory_page+=1;ui._render_center(),102,33)
	next.disabled=ui.inventory_page>=pages-1
	var body=ui._h(ui.center,12)
	var grid=GridContainer.new()
	grid.columns=6
	grid.add_theme_constant_override("h_separation",7)
	grid.add_theme_constant_override("v_separation",8)
	grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	body.add_child(grid)
	var page_items=matching.slice(ui.inventory_page*ui.INVENTORY_PAGE_SIZE,mini(matching.size(),(ui.inventory_page+1)*ui.INVENTORY_PAGE_SIZE))
	if found.is_empty() and not page_items.is_empty():
		found=page_items.front()
		ui.selected_item=str(found.get("id",""))
	for it in page_items:
		var rarity=ui._rarity(it)
		var color=ui._rarity_color(rarity)
		var selected=str(it.get("id",""))==ui.selected_item
		var cell=Button.new()
		cell.custom_minimum_size=Vector2(130,152)
		cell.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		cell.clip_contents=true
		cell.tooltip_text=ui._item_details(it)
		var rejection=ui._equip_error(p,it)
		if not rejection.is_empty():cell.tooltip_text+="\nНе подходит: "+rejection
		cell.add_theme_stylebox_override("normal",ui._metal_frame(Color("152d3c"),ui.GOLD if selected else color,5,true))
		cell.add_theme_stylebox_override("hover",ui._metal_frame(Color("285169"),color.lightened(.3),5,true))
		cell.add_theme_stylebox_override("pressed",ui._metal_frame(Color("246178"),ui.GOLD,5,true))
		cell.add_theme_stylebox_override("focus",ui._style(Color(0,0,0,0),ui.GOLD,2,0))
		grid.add_child(cell)
		var content=MarginContainer.new()
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.add_theme_constant_override("margin_left",7);content.add_theme_constant_override("margin_right",7)
		content.add_theme_constant_override("margin_top",7);content.add_theme_constant_override("margin_bottom",6)
		content.mouse_filter=Control.MOUSE_FILTER_IGNORE
		cell.add_child(content)
		var col=ui._v(content,2);col.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var icon_row=ui._h(col,2);icon_row.alignment=BoxContainer.ALIGNMENT_CENTER;icon_row.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var icon_art=ui._item_icon(icon_row,it,70);icon_art.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var name=ui._text(col,str(it.get("name","Предмет")),15,color);name.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;name.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;name.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var meta=ui._text(col,"Ур. %s · %s" % [it.get("level",1),ui.SLOT_NAMES.get(str(it.get("slot","")),"")],14,ui.MUTED);meta.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;meta.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;meta.mouse_filter=Control.MOUSE_FILTER_IGNORE
		if ui.Economy.has_method("gear_item_score"):
			var gear=ui._text(col,"ГС "+ui._fmt(ui.Economy.gear_item_score(it)),15,ui.TEAL);gear.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;gear.mouse_filter=Control.MOUSE_FILTER_IGNORE
		cell.pressed.connect(func():ui.selected_item=str(it.get("id",""));ui._render_center(true))
	if matching.is_empty():
		grid.columns=1
		var empty=ui._panel(grid,Color("162b3b"),Color("498c9e"),12)
		empty.custom_minimum_size=Vector2(450,125)
		empty.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var empty_body=ui._v(empty,8)
		ui._text(empty_body,"Сумка пуста по этому фильтру",24,ui.GOLD,true)
		ui._text(empty_body,"Новые предметы ждут в подземельях и сундуках.",18,ui.MUTED,true)
		var links=ui._h(empty_body,8)
		ui._button(links,"Подземелья",func():ui._go("dungeon"),150,44,ui.TEAL)
		ui._button(links,"Сундуки",func():ui._go("packs"),130,44,ui.GOLD)
		return
	var sidebar = ui._panel(body,Color("162b3b"),Color("67aebd"),10)
	sidebar.custom_minimum_size.x = 355
	var detail = ui._v(sidebar,7)
	ui._text(detail,"Выбранный предмет",21,ui.GOLD)
	if found.is_empty():
		ui._text(detail,"Выберите предмет, чтобы сравнить его с экипированным и надеть или продать.",17,ui.MUTED,true)
		return
	ui._item_icon(detail,found,100)
	var title = ui._text(detail,str(found.get("name","Предмет")),21,ui._rarity_color(ui._rarity(found)),true)
	var id = str(found.get("id",""))
	var rejection=ui._equip_error(p,found)
	var equip_button=ui._timed_button("equip",detail,"Надеть" if rejection.is_empty() else "Надеть нельзя",func():ui.selected_item="";ui._action("equip",[id]),0,43,ui.GREEN)
	equip_button.disabled=not rejection.is_empty()
	if not rejection.is_empty():
		equip_button.tooltip_text=rejection
		ui._text(detail,rejection,16,ui.RED,true)
	ui._timed_button("sell",detail,"Продать за %s" % ui._fmt(found.get("sell_price",0)),func():ui.selected_item="";ui._action("sell",[id]))
	if ui.Economy != null:
		ui._upgrade_button(detail,found,false)
		if ui.Economy.has_method("upgrade_chance"):ui._text(detail,ui._upgrade_hint(found),15,ui.MUTED,true)

	ui._text(detail,ui._item_details(found),16,ui.IVORY,true)
	if ui.Economy != null and rejection.is_empty():
		var cmp = ui.Economy.compare_items(p,found)
		var score = int(cmp.get("score_delta",0))
		ui._text(detail,"Оценка сборки: %s%d" % ["+" if score>=0 else "",score],17,ui.GREEN if score>0 else ui.RED)
		if ui._has_gear_score():
			var hypothetical=p.duplicate(false)
			var equipment=p.get("equipment",{}).duplicate(false)
			equipment[str(found.get("slot",""))]=found
			hypothetical["equipment"]=equipment
			var gs_delta=ui._gear_score(hypothetical)-ui._gear_score(p)
			var power_delta=ui._stat_power(hypothetical)-ui._stat_power(p)
			ui._text(detail,"ГС после замены: %s (%+d)" % [ui._fmt(ui._gear_score(hypothetical)),gs_delta],17,ui.GREEN if gs_delta>0 else ui.RED if gs_delta<0 else ui.MUTED,true)
			ui._text(detail,"Мощь после замены: %s (%+d)" % [ui._fmt(ui._stat_power(hypothetical)),power_delta],17,ui.GREEN if power_delta>0 else ui.RED if power_delta<0 else ui.MUTED,true)
			var next_tier=ui._visual_tier(hypothetical)
			if next_tier!=ui._visual_tier(p):ui._text(detail,"Облик после замены: %d/6 · %s" % [next_tier,ui._visual_tier_name(next_tier)],16,ui.TEAL,true)
		var delta = cmp.get("delta",{})
		if delta is Dictionary:
			for key in delta:
				if float(delta[key]) != 0.0: ui._text(detail,"%s: %s" % [ui._stat_name(key),ui._stat_value(key,delta[key])],15,ui.GREEN if float(delta[key])>0 else ui.RED)
		var change=cmp.get("set_delta",{})
		if change is Dictionary and not change.is_empty():
			ui._text(detail,"Изменение бонусов комплекта",16,ui.TEAL)
			for key in change:
				if float(change[key])!=0.0:ui._text(detail,ui._stat_name(str(key))+": "+ui._stat_value(str(key),change[key]),15,ui.GREEN if float(change[key])>0 else ui.RED)

func _confirm_bulk_sale(r:int)->void:
	if r<0:return
	if ui._timing_blocked("sell_rarity"):ui._show_notice("Герой занят другим действием.");return
	var count=0
	var total=0
	for it in ui._actor().get("inventory",[]):
		if ui._rarity(it)==r:count+=1;total+=int(it.get("sell_price",0))
	if count==0:ui._show_notice("В сумке нет предметов этой редкости.");return
	var d=ConfirmationDialog.new()
	d.title="Массовая продажа"
	d.dialog_text="Продать %d предметов редкости «%s» за %s золота? Экипированные вещи не продаются." % [count,ui._rarity_name(r),ui._fmt(total)]
	if ui._timing_enabled():d.dialog_text+="\nПродажа займёт %d игровых секунд; золото после завершения."%count
	d.ok_button_text="Продать"
	d.cancel_button_text="Отмена"
	d.confirmed.connect(func():ui.selected_item="";ui._action("sell_rarity",[r]);d.queue_free())
	d.canceled.connect(d.queue_free)
	ui.add_child(d)
	d.popup_centered(Vector2i(565,200))

