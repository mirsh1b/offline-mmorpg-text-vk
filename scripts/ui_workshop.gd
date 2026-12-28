extends RefCounted

# Hero loadout, visual-tier gallery, item bag and sale confirmation.
# Inventory selection, theme, item helpers and durable actions stay on the
# shell. This controller only builds the existing controls.
const EquipmentComparison=preload("res://scripts/equipment_comparison.gd")
const VisualInspector=preload("res://scripts/visual_inspector.gd")
var ui
var inventory_surface_shader:Shader
var inventory_surface_cache:Dictionary={}

# Original satin metal inset. The transparent, static CanvasItem layer is
# behind native labels/controls; it does not change content margins or hits.
# A bounded cache shares shader/materials across the visible page's cards.
func _inventory_surface(parent:Control,rarity:int,selected:bool)->void:
	if inventory_surface_shader==null:
		inventory_surface_shader=Shader.new()
		inventory_surface_shader.code="""shader_type canvas_item;
render_mode unshaded;
uniform vec4 rim : source_color = vec4(0.55,0.49,0.39,1.0);
uniform float tier = 0.0;
uniform float chosen = 0.0;
void fragment(){
 vec2 uv=UV;
 vec2 e=min(uv,vec2(1.0)-uv);
 float inset=min(e.x,e.y);
 // The face is a quiet charcoal-blue satin, not a coloured fog.
 float grain=fract(sin(dot(floor(FRAGCOORD.xy),vec2(12.9898,78.233)))*43758.5453);
 float brush=0.5+0.5*sin(FRAGCOORD.y*1.41+0.35*sin(FRAGCOORD.x*0.087));
 float sheen=(1.0-uv.y)*0.07+grain*0.012+brush*0.008;
 vec3 silver=vec3(0.43,0.48,0.51);
 float shadow=smoothstep(0.38,1.0,uv.y)*0.18;
 vec3 col=mix(silver,vec3(0.045,0.069,0.09),shadow*4.2);
 float alpha=sheen+shadow;
 // A narrow inner bevel and warm corner inlay leave the rarity rim legible.
 float lip=smoothstep(0.012,0.021,inset)*(1.0-smoothstep(0.021,0.032,inset));
 float near_end=1.0-smoothstep(0.10,0.15,max(e.x,e.y));
 vec3 warm=vec3(0.69,0.57,0.37);
 float corner=lip*near_end*(0.30+0.28*tier+0.16*chosen);
 float metal=lip*(0.09+0.09*(1.0-uv.y));
 col=mix(col,mix(warm,rim.rgb,0.58),clamp(corner*2.0+metal,0.0,0.86));
 alpha+=corner+metal;
 // Rare items receive a soft local glint behind the existing artwork.
 // No pulsation, bloom, text washout or expanded geometry.
 float halo=(1.0-smoothstep(0.05,0.36,length((uv-vec2(0.5,0.36))*vec2(1.2,1.7))))*step(0.6,tier)*0.105;
 col=mix(col,rim.rgb,halo*2.8);
 alpha+=halo;
 COLOR=vec4(col,clamp(alpha,0.0,0.72));
}"""
	var key:String="%d:%s"%[rarity,selected]
	if not inventory_surface_cache.has(key):
		var mat=ShaderMaterial.new();mat.shader=inventory_surface_shader
		mat.set_shader_parameter("rim",ui._rarity_color(rarity))
		mat.set_shader_parameter("tier",float(rarity)/5.0)
		mat.set_shader_parameter("chosen",1.0 if selected else 0.0)
		inventory_surface_cache[key]=mat
	var face=ColorRect.new();face.color=Color.WHITE;face.mouse_filter=Control.MOUSE_FILTER_IGNORE
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	face.offset_left=2;face.offset_right=-2;face.offset_top=2;face.offset_bottom=-3
	face.material=inventory_surface_cache[key];face.set_meta("inventory_surface",true)
	parent.add_child(face)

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

func _screen_hero() -> void:
	var p=ui._actor()
	ui._heading(ui.center,"Герой","%s · %s · уровень %d" % [p.get("nick",""),ui._class(p),p.get("level",1)])
	var main=ui._h(ui.center,12)
	var hero_card=ui._panel(main,Color("17222d"),Color("766044"),10)
	hero_card.custom_minimum_size.x=490
	var hv=ui._v(hero_card,6)
	var hero_heading=ui._h(hv,6)
	ui._text(hero_heading,"Облик героя",23,ui.GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(hero_heading,"УР. %d"%int(p.get("level",1)),15,ui.TEAL)
	var controls=GridContainer.new();controls.columns=2;controls.add_theme_constant_override("h_separation",5);controls.add_theme_constant_override("v_separation",4);hv.add_child(controls)
	ui._button(controls,"Инвентарь",func():ui._go("inventory"),0,34).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._timed_button("quick_equip",controls,"Лучшая экипировка",func():ui._action("quick_equip"),0,34).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if ui.Economy!=null and ui.Economy.has_method("collection_catalog"):ui._button(controls,"Коллекции",func():ui._go("collection"),0,34,ui.TEAL).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if ui._has_cosmetics():ui._button(controls,"Облик и ауры",func():ui._go("wardrobe"),0,34,ui.TEAL).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._button(hv,"Статистика боёв",func():ui._show_actor_stats(str(p.get("id","player"))),0,34,ui.TEAL)
	ui._hero_stage(hv,p,468,483)
	VisualInspector.add_current_button(ui,hv,str(p.get("id","")))
	var xp=ProgressBar.new();xp.max_value=maxi(1,int(ui.Economy.xp_needed(int(p.get("level",1)))) if ui.Economy!=null else 100);xp.value=p.get("xp",0);xp.show_percentage=false;xp.custom_minimum_size.y=13;hv.add_child(xp)
	ui._text(hv,"Опыт: %s / %s" % [ui._fmt(p.get("xp",0)),ui._fmt(xp.max_value)],15,ui.MUTED)
	if ui._has_gear_score():
		var hint=ui._text(hv,"ГС — оценка вещей · Мощь — оценка боя ⓘ",15,ui.TEAL,true)
		hint.tooltip_text=ui._rating_hint("gs")+"\n"+ui._rating_hint("power")
		hint.mouse_filter=Control.MOUSE_FILTER_PASS
	ui._text(hv,"Облик снаряжения %d/6: %s" % [ui._visual_tier(p),ui._visual_tier_name(ui._visual_tier(p))],16,ui.GOLD,true)
	var outfit_caption:String=ui._outfit_caption(p)
	if not outfit_caption.is_empty():ui._text(hv,outfit_caption,17,ui.GOLD,true)
	var enchant_caption:String=ui._enchant_caption(p)
	if not enchant_caption.is_empty():ui._text(hv,enchant_caption,15,ui.TEAL,true)
	for visual_caption in [ui._wing_caption(p),ui._weapon_skin_caption(p)]:
		if not visual_caption.is_empty():ui._text(hv,visual_caption,14,ui.MUTED,true)
	ui._button(hv,"Сравнить 7 обликов",func():
		if is_instance_valid(ui.tier_gallery_view):ui.center_scroll.ensure_control_visible(ui.tier_gallery_view)
	,0,38,ui.TEAL)
	if str(p.get("class_id",""))=="berserker":ui._text(hv,"Двуручный меч · без щита",16,ui._class_color("berserker"),true)
	if str(p.get("class_id",""))=="archer":ui._text(hv,"Лук · дальний физический бой · без щита",16,ui._class_color("archer"),true)
	var identity=ui._h(hv,6)
	_metric(identity,"ELO",ui._fmt(p.get("rating",1000)),ui.GOLD,ui.game.league(int(p.get("rating",1000))))
	_metric(identity,"БОИ АРЕНЫ","%d / %d" % [p.get("wins",0),p.get("losses",0)],ui.TEAL,"Победы / поражения")
	_metric(identity,"VIP",str(p.get("vip",0)),ui.GOLD,"Уровень привилегий")
	if not str(p.get("active_title","")).is_empty():ui._text(hv,"Титул: "+str(p.get("active_title","")),17,ui.GOLD,true)

	var loadout=ui._v(main,7)
	loadout.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var loadout_head=ui._h(loadout,8)
	ui._text(loadout_head,"Экипировка и улучшения",27,ui.GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var equipped_count=0
	for slot in ui.SLOT_KEYS:
		if not p.get("equipment",{}).get(slot,{}).is_empty():equipped_count+=1
	ui._text(loadout_head,"%d / %d надето" % [equipped_count,ui.SLOT_KEYS.size()],16,ui.TEAL)
	var grid=GridContainer.new()
	grid.columns=2
	grid.add_theme_constant_override("h_separation",7)
	grid.add_theme_constant_override("v_separation",7)
	loadout.add_child(grid)
	for slot in ui.SLOT_KEYS:
		var it=p.get("equipment",{}).get(slot,{})
		var rarity_color:Color=ui._rarity_color(ui._rarity(it)) if not it.is_empty() else Color("46535e")
		var card=ui._panel(grid,Color("1d2a36"),Color("36434c"),6)
		var inset:StyleBoxFlat=ui._style(Color("1d2a36"),rarity_color,0,8)
		inset.border_width_left=3
		card.add_theme_stylebox_override("panel",inset)
		card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var row=ui._h(card,6)
		ui._item_icon(row,it if not it.is_empty() else {"slot":slot},57)
		var desc=ui._v(row,2)
		desc.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		card.set_meta("hero_loadout_slot",slot)
		ui._text(desc,ui.SLOT_NAMES[slot].to_upper(),13,ui.MUTED)
		var title=ui._text(desc,str(it.get("name","Не экипировано")),16,ui._rarity_color(ui._rarity(it)) if not it.is_empty() else ui.MUTED,true)
		title.tooltip_text=ui._item_details(it)
		title.mouse_filter=Control.MOUSE_FILTER_PASS
		if not it.is_empty():
			title.text+=" ⓘ"
			var gear_note="Ур. %d · +%d" % [it.get("level",1),it.get("upgrade",0)]
			if ui.Economy.has_method("gear_item_score"):gear_note+=" · ГС "+ui._fmt(ui.Economy.gear_item_score(it))
			ui._text(desc,gear_note,15,ui.TEAL)
			var item_note=str(it.get("set_name",""))
			if item_note.is_empty():item_note=ui._rarity_name(ui._rarity(it))
			ui._text(desc,item_note,14,ui.MUTED,true)
			var tools=ui._v(row,3)
			ui._upgrade_button(tools,it,true)
			if ui.game.has_method("unequip"):ui._timed_button("unequip",tools,"Снять",func():ui._action("unequip",[slot]),85,31)
		else:
			var find=ui._button(desc,"Найти в сумке",func():ui.inventory_query=str(ui.SLOT_NAMES[slot]);ui.inventory_filter=-1;ui.inventory_page=0;ui.selected_item="";ui._go("inventory"),0,29,ui.TEAL)
			find.tooltip_text="Показать предметы этого слота в инвентаре"
	ui._line(loadout)
	ui._text(loadout,"Боевые характеристики",27,ui.GOLD)
	var stat_grid=GridContainer.new();stat_grid.columns=3;stat_grid.add_theme_constant_override("h_separation",6);stat_grid.add_theme_constant_override("v_separation",5);loadout.add_child(stat_grid)
	var stats=ui.Combat.stats(p) if ui.Combat!=null else {}
	for key in ["hp","atk","matk","def","speed","crit","crit_dmg","dodge","lifesteal"]:
		var card=ui._panel(stat_grid,Color("17222d"),Color("36434c"),5);card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var row=ui._h(card,7)
		ui._text(row,ui._stat_name(key),15,ui.MUTED).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(row,ui._stat_value(key,stats.get(key,0)),19,ui.TEAL if key in ["hp","def","speed"] else ui.IVORY)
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
			var sc=ui._panel(skills,Color("1d2a36"),Color("41505a"),7);sc.size_flags_horizontal=Control.SIZE_EXPAND_FILL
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
			ui._text(sv,str(sk.get("name","Способность")),18,ui.IVORY)
			ui._text(sv,{"basic":"Базовая атака","active":"Активная","passive":"Пассивная"}.get(kind,kind),13,ui.TEAL)
			ui._text(sv,str(sk.get("description","")),15,ui.MUTED,true)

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
	var box=ui._panel(parent,Color("17222d"),Color("766044"),10)
	var body=ui._v(box,7)
	ui._text(body,"Семь обликов снаряжения · "+ui._class(a),24,ui.GOLD,true)
	ui._text(body,"Текущий облик: %d/6 · %s. Меняется только от фактически надетых вещей и подтверждённых достижений; ниже — образцы, не экипировка." % [current,ui._visual_tier_name(current)],15,ui.MUTED,true)
	var gallery_textures:Array=[]
	var cell_width:int=100
	var nominal_height:float=182.0
	for tier in range(7):
		var tex:Texture2D=null
		if ui._tier_art(a,tier)!=null:
			var snapshot:Dictionary={"class_id":str(a.get("class_id","warrior")),"gear_visual_tier":tier}
			tex=ui.Art.normalized_hero(snapshot,420,int(a.get("avatar",0)))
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
		var state=ui._text(content,"ВАШ УРОВЕНЬ" if is_current else "ОБРАЗЕЦ",13,ui.TEAL if is_current else ui.MUTED)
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
		var caption:String=ui._outfit_caption(snapshot)
		if not caption.is_empty():
			var note=ui._text(content,caption,14,ui.TEAL if is_current else ui.MUTED,true)
			note.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	return box

func _screen_inventory() -> void:
	var p = ui._actor()
	ui._heading(ui.center,"Инвентарь","%d предметов в сумке. Улучшайте экипировку, сравнивайте находки и продавайте лишнее." % p.get("inventory",[]).size())
	var tools_panel=ui._panel(ui.center,Color("1a2731"),Color("495c60"),6)
	_inventory_frame(tools_panel,Color("1b2832"),Color("6c634e"),6)
	var tools = ui._h(tools_panel,6)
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
		cell.custom_minimum_size=Vector2(116,164)
		cell.set_meta("inventory_item_id",str(it.get("id","")))
		cell.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		cell.clip_contents=true
		cell.tooltip_text=ui._item_details(it)
		var rejection=ui._equip_error(p,it)
		if not rejection.is_empty():cell.tooltip_text+="\nНе подходит: "+rejection
		var cell_fill=Color("15222d").lerp(color,.035 if not selected else .075)
		var cell_style=ui._style(cell_fill,ui.GOLD if selected else color.darkened(.25 if rarity>=3 else .38),1,0)
		cell_style.border_width_bottom=3
		if selected:cell_style.border_width_top=2
		cell_style.set_corner_radius_all(4)
		cell_style.shadow_size=2;cell_style.shadow_color=Color(0,0,0,.32);cell_style.shadow_offset=Vector2(0,1)
		cell.add_theme_stylebox_override("normal",cell_style)
		cell.add_theme_stylebox_override("hover",ui._style(cell_fill.lightened(.13),color.lightened(.28),2,0))
		cell.add_theme_stylebox_override("pressed",ui._style(cell_fill.lightened(.09),ui.GOLD,2,0))
		cell.add_theme_stylebox_override("focus",ui._style(Color(0,0,0,0),ui.GOLD,2,0))
		grid.add_child(cell)
		_inventory_surface(cell,rarity,selected)
		var content=MarginContainer.new()
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.add_theme_constant_override("margin_left",7);content.add_theme_constant_override("margin_right",7)
		content.add_theme_constant_override("margin_top",7);content.add_theme_constant_override("margin_bottom",6)
		content.mouse_filter=Control.MOUSE_FILTER_IGNORE
		cell.add_child(content)
		var col=ui._v(content,2);col.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var status=ui._text(col,"+%d · %s" % [it.get("upgrade",0),ui._rarity_name(rarity)],13,color)
		status.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;status.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;status.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var icon_row=ui._h(col,2);icon_row.alignment=BoxContainer.ALIGNMENT_CENTER;icon_row.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var icon_art=ui._item_icon(icon_row,it,60);icon_art.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var name=ui._text(col,str(it.get("name","Предмет")),15,color);name.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;name.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;name.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var meta=ui._text(col,"Ур. %s · %s" % [it.get("level",1),ui.SLOT_NAMES.get(str(it.get("slot","")),"")],14,ui.MUTED);meta.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;meta.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;meta.mouse_filter=Control.MOUSE_FILTER_IGNORE
		if ui.Economy.has_method("gear_item_score"):
			var gear_text="ГС "+ui._fmt(ui.Economy.gear_item_score(it))
			var gear=ui._text(col,gear_text if rejection.is_empty() else "Не подходит",15,ui.TEAL if rejection.is_empty() else ui.RED);gear.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;gear.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;gear.mouse_filter=Control.MOUSE_FILTER_IGNORE
			gear.set_meta("inventory_card_status",true)
		# The clipped card must retain its GS/eligibility row at native scale.
		cell.custom_minimum_size.y=maxf(164.0,content.get_combined_minimum_size().y+4.0)
		if selected:cell.set_meta("inventory_selected",true)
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
	var sidebar = ui._panel(body,Color("17242e"),Color("7c6a4b"),10)
	_inventory_frame(sidebar,Color("15222c"),Color("756447"),8)
	# Match original horizontal margin (10) and vertical margin (8).
	var sidebar_style:StyleBoxFlat=sidebar.get_theme_stylebox("panel")
	sidebar_style.content_margin_left=10;sidebar_style.content_margin_right=10
	sidebar.custom_minimum_size.x = 475
	var detail = ui._v(sidebar,7)
	detail.set_meta("inventory_inspector",true)
	if found.is_empty():
		ui._text(detail,"Выберите предмет",22,ui.GOLD)
		return
	detail.set_meta("inventory_selected_id",str(found.get("id","")))
	var slot=str(found.get("slot",""))
	var current:Dictionary=p.get("equipment",{}).get(slot,{})
	ui._text(detail,str(ui.SLOT_NAMES.get(slot,slot))+" · сравнение",24,ui.GOLD,true)
	var items=ui._h(detail,7)
	_item_summary(items,current,"НАДЕТО",slot)
	_item_summary(items,found,"В СУМКЕ",slot)
	var id = str(found.get("id",""))
	var rejection=ui._equip_error(p,found)
	if not rejection.is_empty():ui._text(detail,rejection,16,ui.RED,true)
	if ui.Economy!=null and rejection.is_empty():_compare_equipment(detail,p,found)
	var actions=ui._h(detail,6)
	var equip_button=ui._timed_button("equip",actions,"Надеть" if rejection.is_empty() else "Надеть нельзя",func():ui.selected_item="";ui._action("equip",[id]),0,43,ui.GREEN)
	equip_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	equip_button.set_meta("inspector_action_item",id)
	equip_button.disabled=not rejection.is_empty()
	equip_button.tooltip_text=rejection if not rejection.is_empty() else "Заменить текущий предмет в этом слоте"
	var sell_button=ui._timed_button("sell",actions,"Продать за %s" % ui._fmt(found.get("sell_price",0)),func():ui.selected_item="";ui._action("sell",[id]),0,43,ui.RED)
	sell_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	sell_button.set_meta("inspector_action_item",id)
	if ui.Economy != null:
		ui._upgrade_button(detail,found,false)
		if ui.Economy.has_method("upgrade_chance"):ui._text(detail,ui._upgrade_hint(found),15,ui.MUTED,true)
	# Exact source item attributes remain in the inspector and item tooltips.
	# Place the purchase/equip decision above details rather than below a
	# duplicate wall of statistics.
	ui._line(detail)
	ui._text(detail,"Свойства предмета в сумке",19,ui.GOLD)
	ui._text(detail,ui._item_details(found),15,ui.IVORY,true)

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
	var card=ui._panel(parent,Color("192631").lerp(color,.04),color.darkened(.30),6)
	_inventory_frame(card,Color("182630").lerp(color,.05),color.darkened(.28),6)
	card.custom_minimum_size.x=204
	card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var col=ui._v(card,3)
	var cap=ui._text(col,caption,13,ui.MUTED)
	cap.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var art=ui._h(col,4)
	art.alignment=BoxContainer.ALIGNMENT_CENTER
	ui._item_icon(art,it if not it.is_empty() else {"slot":slot},76)
	var name=ui._text(col,str(it.get("name","Пустой слот")),16,color,true)
	name.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	name.tooltip_text=ui._item_details(it)
	if not it.is_empty():
		var meta=ui._text(col,"Ур. %d · +%d" % [it.get("level",1),it.get("upgrade",0)],14,ui.MUTED)
		meta.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		if ui._has_gear_score():
			var gs=ui._text(col,"ГС "+ui._fmt(ui.Economy.gear_item_score(it)),15,ui.TEAL)
			gs.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	else:
		var none=ui._text(col,"Нет надетой вещи",14,ui.MUTED)
		none.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER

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
		for key in ["hp","atk","matk","def","speed","crit","crit_dmg","dodge","lifesteal"]:
			if not delta.has(key) or is_zero_approx(float(delta[key])):continue
			var row=ui._h(detail,5)
			ui._text(row,ui._stat_name(key),15,ui.MUTED).size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var change=float(delta[key])
			var value=ui._stat_value(key,change)
			if change>0 and not value.begins_with("+"):value="+"+value
			ui._text(row,value,16,_delta_color(change))
	if not set_change.is_empty():
		ui._text(detail,"Бонусы комплекта (до боевых ограничений)",14,ui.TEAL)
		for key in set_change:
			var amount=float(set_change[key])
			if is_zero_approx(amount):continue
			var row=ui._h(detail,5)
			ui._text(row,ui._stat_name(str(key)),14,ui.MUTED).size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var value=ui._stat_value(str(key),amount)
			if amount>0 and not value.begins_with("+"):value="+"+value
			ui._text(row,value,15,_delta_color(amount))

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
	d.dialog_text="Продать %d предметов редкости «%s» за %s золота?\nНовые находки и экипированные вещи не продаются." % [count,ui._rarity_name(r),ui._fmt(total)]
	if ui._timing_enabled():d.dialog_text+="\nПродажа займёт %d игровых секунд; золото после завершения."%count
	d.ok_button_text="Продать"
	d.cancel_button_text="Отмена"
	d.confirmed.connect(func():ui.selected_item="";ui._action("sell_rarity",[r,prices]);d.queue_free())
	d.canceled.connect(d.queue_free)
	ui.add_child(d)
	d.popup_centered(Vector2i(565,200))

