extends RefCounted
## Commerce-only native view controller. Economy, receipts, and actual click actions remain on Game/UI.
const EMBLEM_PATH="res://assets/art/generated/b11_commerce_collection_emblems.png"
const EMBLEM_IDS=["boss_relics","vanguard_collection","shadow_collection","arcanum_collection","berserker_collection","archer_collection","legendary_wardrobe","special_affixes"]
var ui
var _emblems:Dictionary={}
var _collection_sheet:Image

func _init(owner)->void:
	ui=owner

func _slab(bg:Color,accent:Color,pad_x:int,pad_y:int,highlight:bool=false)->StyleBoxFlat:
	var frame=StyleBoxFlat.new()
	frame.bg_color=bg;frame.border_color=accent.darkened(.22)
	frame.set_border_width_all(1);frame.border_width_left=3 if highlight else 1
	frame.set_corner_radius_all(3)
	frame.content_margin_left=pad_x;frame.content_margin_right=pad_x
	frame.content_margin_top=pad_y;frame.content_margin_bottom=pad_y
	return frame

func _card(parent:Control,accent:Color,pad:int=8)->PanelContainer:
	var panel=PanelContainer.new()
	panel.add_theme_stylebox_override("panel",_slab(Color("17222d").lerp(accent,.035),accent.darkened(.24),pad,pad,true))
	parent.add_child(panel)
	return panel

func _section(parent:Control,name:String,caption:String)->HBoxContainer:
	var row=ui._h(parent,8)
	var title=ui._v(row,1);title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(title,name,20,ui.GOLD)
	ui._text(title,caption,14,ui.MUTED,true)
	return row

func _trade_section(parent:Control,name:String,caption:String)->HBoxContainer:
	var row=ui._h(parent,12)
	ui._text(row,name,20,ui.GOLD)
	ui._text(row,caption,14,ui.MUTED).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	return row

func _compact_value(parent:Control,caption:String,value:String,accent:Color)->void:
	var surface=_card(parent,Color("3c4b50"),4)
	surface.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var row=ui._h(surface,6)
	ui._text(row,caption,13,ui.MUTED).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(row,value,19,accent)

func _grid(parent:Control,columns:int,gap:int)->GridContainer:
	var grid=GridContainer.new();grid.columns=columns
	grid.add_theme_constant_override("h_separation",gap);grid.add_theme_constant_override("v_separation",gap)
	parent.add_child(grid);return grid

# Shop/treasury gallery material. All products, variants and values are still
# selected by Economy; the painted sample is never represented as a receipt.
var _merchant_display_shader:Shader

func _merchant_card(parent:Control,accent:Color,pad:int=9)->PanelContainer:
	var panel=PanelContainer.new()
	var metal:Color=Color("88704c").lerp(accent,.24)
	panel.add_theme_stylebox_override("panel",ui.UIArtwork.material_panel(Color("151f29").lerp(accent,.035),metal,pad,pad))
	parent.add_child(panel);panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	return panel

func _merchant_banner(scene:String,title:String,caption:String)->void:
	var canvas:Control=ui._scene_banner(scene,title,caption,105)
	# A large real closed coffer distinguishes the treasury masthead from the
	# merchant's existing gold interior. This isn't an offer or reward badge.
	if scene=="packs" and ui.Art!=null:
		var tx:Texture2D=ui.Art.chest("common",false,230)
		if tx!=null:
			var coffer=TextureRect.new();coffer.texture=tx;coffer.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
			coffer.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;coffer.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
			coffer.anchor_left=1.0;coffer.anchor_right=1.0;coffer.anchor_bottom=1.0
			coffer.offset_left=-180;coffer.offset_right=-14;coffer.offset_top=3;coffer.offset_bottom=-3
			coffer.mouse_filter=Control.MOUSE_FILTER_IGNORE;canvas.add_child(coffer)
	ui.PremiumSkin.decorate_art(canvas)

func _merchant_chapter(parent:Control,title:String,caption:String)->void:
	var row=ui._h(parent,12)
	var mark=ColorRect.new();mark.color=ui.GOLD;mark.custom_minimum_size=Vector2(3,24);mark.mouse_filter=Control.MOUSE_FILTER_IGNORE;row.add_child(mark)
	var heading:Label=ui._text(row,title,25,ui.GOLD)
	if ui.title_font!=null:heading.add_theme_font_override("font",ui.title_font)
	var detail:Label=ui._text(row,caption,15,ui.MUTED)
	detail.size_flags_horizontal=Control.SIZE_EXPAND_FILL;detail.vertical_alignment=VERTICAL_ALIGNMENT_CENTER

func _merchant_metric(parent:Control,title:String,value:String,accent:Color)->void:
	var box=PanelContainer.new();box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var style=ui._flat_box(Color("16242d"),accent.darkened(.62),12,5,true);style.border_width_bottom=2
	box.add_theme_stylebox_override("panel",style);parent.add_child(box)
	var column=ui._v(box,0)
	ui._text(column,title,13,ui.MUTED)
	ui._text(column,value,22,accent)

func _merchant_chance(parent:Control,accent:Color)->PanelContainer:
	var panel=PanelContainer.new();panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var style=ui._flat_box(Color("101a23").lerp(accent,.045),accent.darkened(.38),3,3,true);style.border_width_bottom=2
	panel.add_theme_stylebox_override("panel",style);parent.add_child(panel);return panel

func _merchant_display(parent:Control,accent:Color,width:int,height:int)->Control:
	var stage=Control.new();stage.custom_minimum_size=Vector2(width,height);stage.clip_contents=true;stage.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stage.size_flags_vertical=Control.SIZE_SHRINK_CENTER;parent.add_child(stage)
	# Native velvet-like spotlight and very fine engraved arcs, not a second
	# painted item or an invented rarity/loot effect. Static and cached shader.
	if _merchant_display_shader==null:
		_merchant_display_shader=Shader.new()
		_merchant_display_shader.code="""shader_type canvas_item;
render_mode unshaded;
uniform vec4 accent:source_color=vec4(.8,.65,.38,1.0);
void fragment(){
 vec2 p=(UV-vec2(.5,.46))*vec2(1.0,1.16);
 float d=length(p);
 float glow=exp(-d*d*11.0);
 float ring=(1.0-smoothstep(.002,.012,abs(d-.43)))*.18;
 float ring2=(1.0-smoothstep(.002,.009,abs(d-.39)))*.075;
 float grain=fract(sin(dot(floor(FRAGCOORD.xy),vec2(12.9898,78.233)))*43758.5453)-.5;
 vec3 ink=vec3(.034,.053,.074);
 vec3 base=mix(ink,accent.rgb,glow*.13)+accent.rgb*(ring+ring2)*.34+grain*.014;
 COLOR=vec4(base,1.0);
}"""
	var backdrop=ColorRect.new();backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);backdrop.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var mat=ShaderMaterial.new();mat.shader=_merchant_display_shader;mat.set_shader_parameter("accent",accent);backdrop.material=mat;stage.add_child(backdrop)
	stage.set_meta("commerce_display_stage",true);return stage

func _center_merchant_art(icon:TextureRect,width:int,height:int)->void:
	icon.set_anchors_preset(Control.PRESET_CENTER)
	icon.offset_left=-width*.5;icon.offset_right=width*.5;icon.offset_top=-height*.5;icon.offset_bottom=height*.5
	icon.mouse_filter=Control.MOUSE_FILTER_IGNORE;icon.set_meta("commerce_showcase_art",true)

func _merchant_sample(stage:Control,item:Dictionary)->TextureRect:
	# Use the exact same authored rarity row/cell as the normal inventory
	# icon, but without its added green inventory border. The gallery's
	# engraved material supplies the frame; no raster is edited or recolored.
	var cell:int=ui.UIArtwork.equipment_cell(item,int(item.get("rarity",1)))
	var atlas:Texture2D=ui.PremiumSkin.decoration(ui.UIArtwork.ATLAS_PATH)
	var size:int=ui.UIArtwork.ATLAS_CELL_SIZE
	var expected=Vector2(size*ui.UIArtwork.ATLAS_COLUMNS,size*ui.UIArtwork.ATLAS_RARITIES)
	var sample:TextureRect
	if atlas!=null and atlas.get_size()==expected and cell>=0:
		var crop=AtlasTexture.new();crop.atlas=atlas;crop.region=Rect2(cell*size,int(item.get("rarity",1))*size,size,size);crop.filter_clip=true
		sample=ui._texture(stage,crop,138,138)
		sample.set_meta("equipment_art_cell",cell);sample.set_meta("equipment_illustrated",true);sample.set_meta("commerce_original_atlas_sample",true)
	else:sample=ui._item_icon(stage,item,138)
	_center_merchant_art(sample,138,138)
	return sample

func _center_text(parent:Control,caption:String,sz:int,color:Color)->Label:
	var label=ui._text(parent,caption,sz,color,true)
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	return label

func _segments(parent:Control,current:int,total:int,accent:Color)->void:
	var row=ui._h(parent,4)
	for i in range(total):
		var segment=ColorRect.new();segment.color=accent if i<current else Color("344650")
		segment.custom_minimum_size.y=7;segment.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		segment.mouse_filter=Control.MOUSE_FILTER_IGNORE;row.add_child(segment)

func _collection_emblem(id:String)->Texture2D:
	var index=EMBLEM_IDS.find(id)
	if index<0:return null
	if _emblems.has(id):return _emblems[id]
	if _collection_sheet==null:
		if not ResourceLoader.exists(EMBLEM_PATH):return null
		var art:Texture2D=load(EMBLEM_PATH)
		if art==null:return null
		_collection_sheet=art.get_image()
		if _collection_sheet.is_compressed():_collection_sheet.decompress()
		_collection_sheet.convert(Image.FORMAT_RGBA8)
	# Exact original, measured 437px row seam. Berserker hilt begins at y438.
	if _collection_sheet.get_size()!=Vector2i(1774,887):return null
	var regions=[Rect2i(0,0,443,437),Rect2i(443,0,444,437),Rect2i(887,0,443,437),Rect2i(1330,0,444,437),Rect2i(0,437,443,450),Rect2i(443,437,444,450),Rect2i(887,437,443,450),Rect2i(1330,437,444,450)]
	var cell:Image=_collection_sheet.get_region(regions[index])
	var low=cell.get_size();var high=Vector2i(-1,-1)
	for y in cell.get_height():
		for x in cell.get_width():
			if cell.get_pixel(x,y).a>=8.0/255.0:
				low=low.min(Vector2i(x,y));high=high.max(Vector2i(x,y))
	if high.x<0:return null
	var visible=Rect2i(low,high-low+Vector2i.ONE).grow(3).intersection(Rect2i(Vector2i.ZERO,cell.get_size()))
	var part:Image=cell.get_region(visible)
	var side=ceili(float(maxi(part.get_width(),part.get_height()))*1.14)
	var framed=Image.create(side,side,false,Image.FORMAT_RGBA8);framed.fill(Color(0,0,0,0))
	framed.blit_rect(part,Rect2i(Vector2i.ZERO,part.get_size()),Vector2i((side-part.get_width())/2,(side-part.get_height())/2))
	framed.resize(144,144,Image.INTERPOLATE_LANCZOS)
	var texture=ImageTexture.create_from_image(framed)
	_emblems[id]=texture
	return texture

func _screen_collection()->void:
	ui._heading(ui.center,"Книга коллекций","Открытые трофеи остаются в коллекции. Бонусы комплектов зависят от экипированных предметов.")
	if ui.Economy==null or not ui.Economy.has_method("collection_catalog"):return
	var p=ui._actor()
	var title=str(p.get("active_title",""))
	if not title.is_empty():ui._text(ui.center,"Ваш титул: "+title,22,ui.GOLD,true)
	var achievements:Array=ui.Economy.collection_catalog(p)
	var collection_header=_section(ui.center,"КОЛЛЕКЦИОННЫЕ ДОСТИЖЕНИЯ","Награды за уникальные находки")
	ui._text(collection_header,"Получено: %d / %d"%[achievements.filter(func(a):return bool(a.get("claimed",false))).size(),achievements.size()],16,ui.TEAL)
	var achievement_grid=GridContainer.new();achievement_grid.columns=2;achievement_grid.add_theme_constant_override("h_separation",7);achievement_grid.add_theme_constant_override("v_separation",6);ui.center.add_child(achievement_grid)
	for achievement in achievements:
		var claimed=bool(achievement.get("claimed",false))
		var can=bool(achievement.get("can_claim",false))
		var accent=ui.GREEN if claimed else (ui.GOLD if can else Color("5a6970"))
		var card=_card(achievement_grid,accent,10);card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		card.set_meta("premium_collection_id",str(achievement.get("id","")))
		var v=ui._v(card,6)
		var row=ui._h(v,9)
		var emblem=ui._texture(row,_collection_emblem(str(achievement.get("id",""))),68,68)
		emblem.set_meta("commerce_collection_emblem",str(achievement.get("id","")))
		emblem.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		var text=ui._v(row,2);text.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(text,str(achievement.get("name","Коллекция")),21,ui.GREEN if claimed else ui.GOLD,true)
		ui._text(text,str(achievement.get("description","")),15,ui.MUTED,true)
		_segments(v,int(achievement.get("progress",0)),int(achievement.get("total",1)),ui.GREEN if claimed or can else ui.TEAL)
		var reward=achievement.get("rewards",{})
		var words:PackedStringArray=[]
		if int(reward.get("gold",0))>0:words.append(ui._fmt(reward.get("gold",0))+" зол.")
		if int(reward.get("crystals",0))>0:words.append(ui._fmt(reward.get("crystals",0))+" кр.")
		for key in reward.get("keys",{}):words.append("%s ключей: %d" % [{"normal":"Обычных","elite":"Элитных","legendary":"Легендарных","mythic":"Мифических"}.get(str(key),str(key)),reward.get("keys",{})[key]])
		if not str(reward.get("title","")).is_empty():words.append("Титул «"+str(reward.get("title",""))+"»")
		var reward_row=ui._h(v,7)
		ui._text(reward_row,"%d / %d"%[achievement.get("progress",0),achievement.get("total",1)],17,ui.GREEN if claimed or can else ui.TEAL)
		ui._text(reward_row,"Награда: "+", ".join(words),15,ui.IVORY,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var claim=ui._timed_button("claim_collection",v,"Получено" if claimed else "Получить награду",func():ui._action("claim_collection",[str(achievement.get("id",""))]),0,36,ui.GREEN)
		claim.disabled=claimed or not can or not ui.game.has_method("claim_collection")
	_section(ui.center,"БОЕВЫЕ КОМПЛЕКТЫ","Активные бонусы на 2 / 4 / 6 предметах")
	var set_grid=GridContainer.new();set_grid.columns=2;set_grid.add_theme_constant_override("h_separation",7);set_grid.add_theme_constant_override("v_separation",6);ui.center.add_child(set_grid)
	for status in ui.Economy.set_status(p):
		var set_active=not status.get("active_tiers",[]).is_empty()
		var card=_card(set_grid,ui.GREEN if set_active else Color("766044"),10);card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var v=ui._v(card,4)
		var top=ui._h(v,8)
		ui._texture(top,_collection_emblem(str(status.get("id",""))+"_collection"),58,58)
		var name=ui._v(top,2);name.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(name,str(status.get("name","Комплект")),21,ui.GREEN if set_active else ui.GOLD,true)
		ui._text(name,"%d/%d экипировано"%[status.get("count",0),status.get("total",6)],15,ui.TEAL)
		var slots=ui._h(v,3)
		for slot in ui.SLOT_KEYS:
			var active=slot in status.get("pieces",[])
			var item:Dictionary=p.get("equipment",{}).get(slot,{}) if active else {"slot":slot}
			var icon=ui._item_icon(slots,item,32);icon.modulate=Color.WHITE if active else Color(0.65,0.65,0.65,0.65)
			icon.tooltip_text=str(ui.SLOT_NAMES.get(slot,slot))+ (" · надето" if active else " · не надето")
		ui._text(v,str(status.get("description","")),15,ui.IVORY,true)
		for tier in [2,4,6]:
			var stats=status.get("tiers",{}).get(tier,status.get("tiers",{}).get(str(tier),{}))
			var words:PackedStringArray=[]
			for key in stats:words.append(ui._stat_name(str(key))+" "+ui._stat_value(str(key),stats[key]))
			var active=tier in status.get("active_tiers",[])
			ui._text(v,"%d части · %s%s" % [tier,"Активно: " if active else "",", ".join(words)],15,ui.GREEN if active else ui.MUTED,true)

func _screen_packs() -> void:
	_merchant_banner("packs","Сокровищница","Открытые вероятности и персональный гарант для каждого вида сундуков.")
	var p = ui._actor()
	if ui.Economy == null: return
	var balance=ui._h(ui.center,7)
	_merchant_metric(balance,"ЗОЛОТО",ui._fmt(p.get("gold",0)),ui.GOLD)
	_merchant_metric(balance,"КРИСТАЛЛЫ",ui._fmt(p.get("crystals",0)),ui.TEAL)
	_merchant_metric(balance,"БЕСПЛАТНЫЕ СУНДУКИ СЕГОДНЯ",ui._fmt(ui.Economy.available_pack_count(p,"free",ui._calendar())),ui.GREEN)
	_merchant_chapter(ui.center,"Сундуки и ключи","Шансы следующего открытия · гарантия отдельно для каждого вида")
	var catalog=_grid(ui.center,3,8)
	for pack in ui.Economy.pack_catalog():
		var id = str(pack.get("id","free"))
		var pity_r = int(pack.get("pity_rarity",2))
		var card = _merchant_card(catalog,ui._rarity_color(pity_r),8)
		card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var col=ui._v(card,5)
		var row = ui._h(col,7)
		card.set_meta("premium_pack_id",id)
		var chest_tex:Texture2D=ui.Art.chest(ui.RARITY[pity_r],false,230) if ui.Art!=null else null
		var stage=_merchant_display(row,ui._rarity_color(pity_r),158,112)
		var chest=ui._texture(stage,chest_tex,150,108);_center_merchant_art(chest,150,108)
		var title=ui._v(row,3);title.size_flags_horizontal=Control.SIZE_EXPAND_FILL;title.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		var name:Label=ui._text(title,str(pack.get("name","Пак")),25,ui._rarity_color(pity_r),true)
		if ui.title_font!=null:name.add_theme_font_override("font",ui.title_font)
		ui._text(title,str(pack.get("description","")),15,ui.IVORY,true)
		var weights = ui.Economy.effective_pack_weights(p,id)
		var odds=_grid(col,6,3)
		for idx in range(weights.size()):
			if float(weights[idx])<=0: continue
			var chip_panel=_merchant_chance(odds,ui._rarity_color(idx))
			chip_panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var chip_col=ui._v(chip_panel,0)
			var chance_name=ui._text(chip_col,ui._rarity_name(idx),13,ui._rarity_color(idx))
			chance_name.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			var chip = ui._text(chip_col,"%s%%" % str(snappedf(float(weights[idx]),0.001)),17,ui.IVORY)
			chip.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			chip.tooltip_text = ui._rarity_name(idx)+" — вероятность следующего открытия"
		var count = int(ui.Economy.available_pack_count(p,id,ui._calendar()))
		var counter = int(p.get("pity",{}).get(id,0))
		var threshold=maxi(1,int(pack.get("pity_threshold",1)))
		var progress_row=ui._h(col,6)
		ui._text(progress_row,"%s: %d" % ["Доступно сегодня" if id=="free" else "Ключей",count],16,ui.GOLD)
		var guarantee=ui._text(progress_row,"Гарант %d/%d · %s+" % [counter,threshold,ui._rarity_name(pity_r)],15,ui.MUTED)
		guarantee.set_meta("pack_pity_caption",true)
		# The exact one-line guarantee and available count stay beside one
		# another; the native progress track gets its own full-width rail.
		var pity=ProgressBar.new()
		pity.max_value=threshold;pity.value=counter;pity.show_percentage=false;pity.custom_minimum_size=Vector2(80,8)
		pity.size_flags_horizontal=Control.SIZE_EXPAND_FILL;pity.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		if counter+1>=threshold:ui._action_state(progress_row,"Следующий гарантирован",ui.GREEN)
		col.add_child(pity)
		var currency = str(pack.get("currency","free"))
		var price = int(pack.get("price",0))
		var command_blocks=ui._h(col,12)
		if id!="free":
			var purchases=ui._v(command_blocks,1)
			purchases.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			ui._text(purchases,"Купить ключи",13,ui.MUTED)
			var buyrow=ui._h(purchases,4);buyrow.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var unit = "зол." if currency=="gold" else "кр."
			var constants=ui.Economy.get_script_constant_map()
			var capacity=maxi(0,int(constants.get("MAX_KEYS",10000))-count)
			var purchase_limit=int(constants.get("MAX_PURCHASE_COUNT",1000))
			var buy = ui._timed_button("buy_pack",buyrow,"Ключ · %s %s" % [ui._fmt(price),unit],func():ui._action("buy_pack",[id,1]),0,32)
			buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			buy.add_theme_font_size_override("font_size",15)
			buy.disabled = capacity<1 or int(p.get(currency,0))<price
			var buy10 = ui._timed_button("buy_pack",buyrow,"×10",func():ui._action("buy_pack",[id,10]),56,32)
			buy10.disabled = capacity<10 or int(p.get(currency,0))<price*10
			buy10.tooltip_text = "Купить 10 ключей за %s %s" % [ui._fmt(price*10),unit]
			var maximum=mini(capacity,mini(purchase_limit,floori(float(int(p.get(currency,0)))/float(maxi(1,price)))))
			var buyall=ui._timed_button("buy_pack",buyrow,"Все",func():ui._action("buy_pack",[id,-1]),52,32)
			buyall.disabled=maximum<=0
			buyall.tooltip_text="Купить до %d ключей за %s %s (ограничено наличной валютой и лимитом ключей)" % [maximum,ui._fmt(maximum*price),unit]
		var openings=ui._v(command_blocks,1)
		openings.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(openings,"Открыть",13,ui.MUTED)
		var openrow=ui._h(openings,4);openrow.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		for item in [[1,"×1"],[10,"×10"],[-1,"Все"]]:
			var btn = ui._timed_button("open_pack",openrow,item[1],func():ui._action("open_pack",[id,item[0]]),0,32,ui.GREEN)
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.disabled = count<(item[0] if item[0]>0 else 1)
			btn.tooltip_text = "Открыть сундук" if item[0]==1 else "Открыть %d доступных ключей" % (count if item[0]==-1 else item[0])
	# The previous F2P guidance becomes an editorial companion card in the
	# otherwise unused sixth display position, not another purchase offer.
	var guide=_merchant_card(catalog,ui.GOLD,12);guide.set_meta("commerce_f2p_guide",true)
	var notes=ui._v(guide,8)
	var guide_head=ui._h(notes,12)
	var sigil:Texture2D=ui.PremiumSkin.sigil()
	if sigil!=null:ui._texture(guide_head,sigil,80,80)
	var guide_title=ui._v(guide_head,3);guide_title.size_flags_horizontal=Control.SIZE_EXPAND_FILL;guide_title.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var h:Label=ui._text(guide_title,"Путь без доната",25,ui.GOLD)
	if ui.title_font!=null:h.add_theme_font_override("font",ui.title_font)
	ui._text(guide_title,"Сундуки за игровые ресурсы",15,ui.TEAL,true)
	ui._text(notes,"Для F2P: используйте ежедневный сундук и покупайте обычные ключи за золото, добытое в боях.",16,ui.IVORY,true)
	ui._line(notes)
	ui._text(notes,ui._free_crystal_note(p),15,ui.MUTED,true)

func _screen_shop() -> void:
	_merchant_banner("shop","Лавка снаряжения","Выберите слот. Случайные предметы за игровое золото.")
	var p=ui._actor()
	if ui.Economy==null:return
	var products:Array=ui.Economy.shop_catalog(p)
	var wallet=_merchant_card(ui.center,ui.GOLD,5)
	wallet.set_meta("commerce_compact_shop",true)
	var values=ui._h(wallet,8)
	_merchant_metric(values,"ВАШЕ ЗОЛОТО",ui._fmt(p.get("gold",0)),ui.GOLD)
	_merchant_metric(values,"УРОВЕНЬ ПРЕДМЕТОВ",str(p.get("level",1)),ui.TEAL)
	var affordable:int=products.filter(func(product):return int(product.get("price",0))<=int(p.get("gold",0))).size()
	_merchant_metric(values,"ДОСТУПНЫЕ СЛОТЫ","%d / %d"%[affordable,products.size()],ui.TEAL)
	var guide=ui._panel(ui.center,Color("17232c"),Color("3a4549"),7)
	ui._text(guide,"Магазин выдаёт случайный предмет выбранного слота вашего уровня. Цвет и характеристики определяются при покупке; на карточке показан пример типа.",16,ui.IVORY,true)
	_merchant_chapter(ui.center,"Каталог снаряжения","Выберите слот · точные шансы · только игровое золото")
	var gear=_grid(ui.center,4,8)
	for product in products:
		var slot:String=str(product.get("slot","weapon"))
		var card=_merchant_card(gear,ui.GOLD,9)
		card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		card.set_meta("premium_shop_gear",slot)
		var body=ui._v(card,5)
		var headline=ui._h(body,8)
		var icon_item:Dictionary={"slot":slot,"rarity":1}
		var label:String=str(ui.SLOT_NAMES.get(slot,slot))
		var explain:String="Случайные характеристики"
		if slot=="weapon":
			match str(p.get("class_id","")):
				"berserker":
					label="Двуручный меч"
					icon_item.merge({"name":label,"affinity":"berserker","weapon_type":"two_handed_sword"})
				"archer":
					label="Лук"
					icon_item.merge({"name":label,"affinity":"archer","weapon_type":"bow"})
				_:
					label="Случайное оружие"
					explain="Меч, кинжал или посох; может быть не для вашего класса."
		# A clearly labelled sample of the lowest possible shop rarity.
		# An unnamed empty-slot placeholder is intentionally dim in the shared
		# art renderer; it is not appropriate for this product category.
		icon_item["name"]=label
		var stage=_merchant_display(headline,ui.GOLD,152,145)
		var icon=_merchant_sample(stage,icon_item)
		icon.tooltip_text="Образец необычного предмета. Реальный вид и характеристики определяются при покупке."
		var copy=ui._v(headline,5)
		copy.size_flags_horizontal=Control.SIZE_EXPAND_FILL;copy.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		var name:Label=ui._text(copy,label,25,ui.IVORY,true)
		if ui.title_font!=null:name.add_theme_font_override("font",ui.title_font)
		ui._text(copy,"Уровень %d"%int(p.get("level",1)),15,ui.TEAL)
		ui._text(copy,"ОБРАЗЕЦ · НЕОБЫЧНЫЙ",13,ui._rarity_color(1),true)
		ui._text(copy,explain,14,ui.MUTED,true)
		var odds:PackedStringArray=[]
		var chances=ui._h(body,4)
		var weights:Array=product.get("weights",[])
		for idx in range(weights.size()):
			if float(weights[idx])<=0:continue
			var rarity_name:String=ui._rarity_name(idx)
			var probability:String="%s%%"%str(snappedf(float(weights[idx]),.001))
			odds.append(probability+" "+rarity_name)
			var chip=_merchant_chance(chances,ui._rarity_color(idx))
			chip.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var chip_body=ui._v(chip,1)
			_center_text(chip_body,rarity_name,13,ui._rarity_color(idx))
			_center_text(chip_body,probability,18,ui.IVORY)
		var price:int=int(product.get("price",0))
		var purchase=ui._h(body,8)
		var purchase_label:Label=ui._text(purchase,"Купить",15,ui.MUTED);purchase_label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		var buy=ui._timed_button("buy_gear",purchase,"%s зол."%ui._fmt(price),func():ui._action("buy_gear",[slot]),0,41)
		buy.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var gold_short:int=maxi(0,price-int(p.get("gold",0)))
		var no_identity:bool=int(p.get("item_seq",0))>=ui.Economy.MAX_BALANCE
		buy.disabled=gold_short>0 or no_identity
		buy.tooltip_text="Случайный товар · "+" · ".join(odds)
		if gold_short>0:buy.tooltip_text+="\nНе хватает %s зол."%ui._fmt(gold_short)
		elif no_identity:buy.tooltip_text+="\nДостигнут лимит идентификаторов предметов."
	if ui.auction_ui!=null:
		var bridge=_merchant_card(gear,ui.TEAL,9)
		bridge.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var body=ui._v(bridge,5)
		var heading=ui._h(body,8)
		if ui.Art!=null:
			# The same approved painterly merchant environment, not the tiny
			# generic currency token, is the editorial auction doorway.
			var stage=_merchant_display(heading,ui.GOLD,152,145)
			ui._background(stage,"shop");ui._gradient_scrim(stage,true)
			stage.set_meta("commerce_market_art",true)
		var copy=ui._v(heading,3);copy.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		copy.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		var auction_title:Label=ui._text(copy,"Нужен конкретный предмет?",25,ui.GOLD,true)
		if ui.title_font!=null:auction_title.add_theme_font_override("font",ui.title_font)
		ui._text(copy,"Выбирайте реальные лоты по классу, уровню и редкости.",15,ui.IVORY,true)
		var link=ui._button(body,"Открыть аукцион",func():ui._go("auction"),0,41,ui.TEAL)
		link.set_meta("commerce_gold_market_link",true)

# Read-only affordability cue matching Economy's current canonical guards.
# Clicks still go through Game's timed reservation and revalidate everything.
func _crystal_offer_reason(p:Dictionary,offer:Dictionary,count:int)->String:
	var budget:int=int(p.get("budget",0))
	var cost:int=int(offer.get("price",0))*count
	var quantity:int=int(offer.get("crystals",0))*count
	if not (budget==-1 and str(p.get("budget_mode",""))=="sandbox") and budget<cost:
		return "Не хватает %s виртуальных ₽."%ui._fmt(maxi(0,cost-budget))
	if int(p.get("crystals",0))>ui.Economy.MAX_BALANCE-quantity or int(p.get("donated",0))>ui.Economy.MAX_BALANCE-cost:
		return "Достигнут лимит игрового кошелька."
	return ""

func _screen_donation() -> void:
	ui._scene_banner("shop","Донат · кристаллы","Только виртуальные рубли этого мира. Реальных платежей нет.",105)
	var p = ui._actor()
	var wallet = _card(ui.center,ui.GOLD,5)
	wallet.set_meta("commerce_donation_wallet",true)
	var w = ui._h(wallet,12)
	var profile=ui._v(w,0);profile.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	ui._text(profile,"%s" % ui.MODE_NAMES.get(str(p.get("budget_mode","f2p")),"Герой"),18,ui.GOLD)
	ui._text(profile,"Потрачено: %s ₽"%ui._fmt(p.get("donated",0)),14,ui.MUTED)
	var budget=int(p.get("budget",0))
	_compact_value(w,"ВИРТУАЛЬНЫЙ БЮДЖЕТ","Без лимита" if budget<0 else ui._fmt(budget)+" ₽",ui.GOLD)
	if ui.Economy==null:return
	var offers_data:Array=ui.Economy.crystal_offers()
	var by_budget:int=offers_data.filter(func(offer):return budget<0 or int(offer.get("price",0))<=budget).size()
	_compact_value(w,"НАБОРОВ ПО БЮДЖЕТУ","%d / %d"%[by_budget,offers_data.size()],ui.TEAL)
	_compact_value(w,"VIP",str(p.get("vip",0)),ui.GOLD)
	var vip_link=ui._button(w,"Зал VIP",func():ui._go("vip"),110,32)
	vip_link.tooltip_text="Потрачено: %s виртуальных ₽"%ui._fmt(p.get("donated",0))
	if budget==0:
		var no_budget=_card(ui.center,ui.TEAL,7)
		ui._text(no_budget,"У вас нет виртуальных рублей для покупки. Кристаллы можно добывать в игре без доната.",16,ui.IVORY,true)

	_trade_section(ui.center,"НАБОРЫ КРИСТАЛЛОВ","За виртуальные ₽ · точный объём и цена покупки")
	var offers = GridContainer.new()
	offers.columns = 4
	offers.add_theme_constant_override("h_separation",8)
	offers.add_theme_constant_override("v_separation",6)
	ui.center.add_child(offers)
	for offer in offers_data:
		var quantity=int(offer.get("crystals",0))
		var row_card = _card(offers,Color("b28ad9"),6)
		row_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_card.set_meta("premium_crystal_offer",str(offer.get("id","")))
		var card_col=ui._v(row_card,4)
		var row = ui._h(card_col,7)
		var bundle=ui.PremiumSkin.crystal_bundle(quantity)
		if bundle==null and ui.Art!=null:bundle=ui.Art.icon("crystal","epic",64)
		var icon=ui._texture(row,bundle,114,114)
		icon.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		icon.set_meta("premium_crystal_tier",ui.PremiumSkin.crystal_tier(quantity))
		var col = ui._v(row,2)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ui._text(col,str(offer.get("name","Кристаллы")),15,ui.MUTED,true)
		ui._text(col,"%s кристаллов" % ui._fmt(quantity),22,Color("e2c6fc"),true)
		var bonus:float=float(offer.get("bonus_percent",0))
		ui._text(col,"Бонус +%.1f%%"%bonus if bonus>0 else "Базовый курс",15,ui.GREEN if bonus>0 else ui.MUTED,true)
		var price = int(offer.get("price",0))
		if price>0:ui._text(col,"%.2f кр. за виртуальный ₽" % (float(quantity)/float(price)),14,ui.MUTED,true)
		var command_row=ui._h(card_col,5)
		var purchase = ui._timed_button("buy_crystals",command_row,"%s ₽" % ui._fmt(price),func():ui._action("buy_crystals",[str(offer.get("id",""))]),0,38)
		purchase.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var reason:String=_crystal_offer_reason(p,offer,1)
		purchase.disabled=not reason.is_empty()
		purchase.tooltip_text="Набор: %s кристаллов за %s виртуальных ₽."%[ui._fmt(quantity),ui._fmt(price)]
		if purchase.disabled:purchase.tooltip_text+=" "+reason
		var ten=ui._timed_button("buy_crystals",command_row,"×10 · %s ₽" % ui._fmt(price*10),func():ui._action("buy_crystals",[str(offer.get("id","")),10]),0,38,ui.TEAL)
		ten.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var ten_reason:String=_crystal_offer_reason(p,offer,10)
		ten.disabled=not ten_reason.is_empty()
		ten.tooltip_text="10 наборов: %s виртуальных ₽ · %s кристаллов" % [ui._fmt(price*10),ui._fmt(quantity*10)]
		if ten.disabled:ten.tooltip_text+=" · "+ten_reason
	var free=_card(ui.center,ui.TEAL,10)
	free.set_meta("commerce_crystal_earning",true)
	var earn=ui._v(free,4)
	ui._text(earn,"КРИСТАЛЛЫ БЕЗ ДОНАТА",18,ui.TEAL)
	ui._text(earn,ui._free_crystal_note(p),16,ui.IVORY,true)
	var links=ui._h(earn,6)
	ui._button(links,"Подарок дня · VIP",func():ui._go("vip"),180,36,ui.GREEN)
	ui._button(links,"Сундуки и ключи",func():ui._go("packs"),180,36,ui.TEAL)

func _screen_vip() -> void:
	ui._scene_banner("shop","Зал привилегий","Награды вашего уровня и путь к следующему. Только виртуальные траты.",82)
	var p = ui._actor()
	var vip = int(p.get("vip",0))
	if ui.Economy == null: return
	var benefit = ui.Economy.vip_benefits(vip)
	var current = _card(ui.center,ui.GOLD,10)
	var v=ui._v(current,5)
	var current_head=ui._h(v,12)
	ui._metric_panel(current_head,"ВАШ СТАТУС","VIP %d"%vip,Color(str(benefit.get("nick_color","#d8ac69"))).lerp(ui.IVORY,.42),ui._fmt(p.get("donated",0))+" виртуальных ₽")
	ui._metric_panel(current_head,"БОНУС ЗОЛОТА","+%d%%" % roundi(float(benefit.get("gold_bonus",0))*100),ui.GOLD)
	ui._metric_panel(current_head,"БОНУС ОПЫТА","+%.1f%%" % (float(benefit.get("xp_bonus",0))*100),ui.TEAL)
	ui._metric_panel(current_head,"БЕСПЛАТНЫЕ СУНДУКИ",str(benefit.get("free_chests",1)),ui.GREEN,"В день")
	if vip<10:
		var next = int(benefit.get("next_threshold",1))
		var start:int=int(benefit.get("threshold",0))
		var prog = ProgressBar.new()
		prog.max_value = maxi(1,next-start)
		prog.value = clampi(int(p.get("donated",0))-start,0,next-start)
		prog.tooltip_text="Текущая ступень: %s → %s виртуальных ₽"%[ui._fmt(start),ui._fmt(next)]
		prog.custom_minimum_size.y = 10
		prog.show_percentage = false
		v.add_child(prog)
		ui._text(v,"До VIP %d: %s виртуальных ₽" % [vip+1,ui._fmt(maxi(0,next-int(p.get("donated",0))))],17,ui.MUTED)
	var key_notes:PackedStringArray=[]
	for pair in [["daily_normal_keys","обычных"],["daily_elite_keys","элитных"],["daily_legendary_keys","легендарных"]]:
		var count:int=int(benefit.get(pair[0],0))
		if count>0:key_notes.append("%s: %d"%[pair[1],count])
	if not key_notes.is_empty():ui._text(v,"Ключи в ежедневном подарке · "+", ".join(key_notes),15,ui.TEAL,true)
	var vip_actions=ui._h(v,7)
	var daily=ui._timed_button("claim_daily",vip_actions,"Получить ежедневный подарок · %s зол. + %s кр." % [ui._fmt(benefit.get("daily_gold",0)),ui._fmt(benefit.get("daily_crystals",0))],func():ui._action("claim_daily"),0,39,ui.GREEN)
	daily.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	daily.disabled=not ui.Economy.daily_available(p,ui._calendar())
	if daily.disabled:daily.text="Ежедневный подарок уже получен"
	ui._button(vip_actions,"Донат · наборы кристаллов",func():ui._go("donation"),0,39).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if ui._has_cosmetics():ui._button(vip_actions,"Косметические награды",func():ui._go("wardrobe"),0,39,ui.TEAL).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_trade_section(ui.center,"УРОВНИ VIP","Пороги в виртуальных рублях · выделен ваш текущий уровень")
	var table=_card(ui.center,Color("766044"),4)
	var body=ui._v(table,2)
	var table_header=ui._panel(body,Color("26343d"),Color("76664d"),3)
	var header = ui._h(table_header,8)
	for col in [["VIP",85],["Порог, вирт. ₽",155],["Золото",115],["Опыт",115],["Подарок: зол. / кр.",250],["Сундуки",95]]:
		var lbl = ui._text(header,col[0],15,Color("d0c8b7"))
		lbl.custom_minimum_size.x=col[1];lbl.size_flags_horizontal=Control.SIZE_EXPAND_FILL;lbl.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	for b in ui.Economy.vip_catalog():
		var level = int(b.get("level",0))
		var tier_bg=Color("3c3528") if level==vip else (Color("1d2b31") if level<vip else Color("1b2731") if level%2==0 else Color("17222b"))
		var card = ui._panel(body,tier_bg,Color("c29d50") if level==vip else Color("45565b"),3)
		card.add_theme_stylebox_override("panel",_slab(tier_bg,ui.GOLD if level==vip else Color("354651"),4,3,level==vip))
		var row = ui._h(card,8)
		card.set_meta("vip_level",level)
		for col in [[("VIP %d · ваш" if level==vip else "VIP %d") % level,85],[ui._fmt(b.get("threshold",0)),155],["+%d%%" % roundi(float(b.get("gold_bonus",0))*100),115],["+%.1f%%" % (float(b.get("xp_bonus",0))*100),115],["%s / %s" % [ui._fmt(b.get("daily_gold",0)),ui._fmt(b.get("daily_crystals",0))],250],["%d" % b.get("free_chests",1),95]]:
			var l = ui._text(row,col[0],16,ui.GOLD if level==vip else ui.IVORY)
			l.custom_minimum_size.x=col[1];l.size_flags_horizontal=Control.SIZE_EXPAND_FILL;l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
