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

func _center_text(parent:Control,caption:String,sz:int,color:Color)->Label:
	var label=ui._text(parent,caption,sz,color,true)
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	return label

func _segments(parent:Control,current:int,total:int,accent:Color,mask:Array=[])->void:
	var row=ui._h(parent,4)
	if mask.size()==total:row.set_meta("collection_progress_mask",true)
	for i in range(total):
		# Slot-bearing collections use the exact slot order, rather than a
		# misleading left-to-right count above differently ordered chips.
		var discovered:bool=bool(mask[i]) if mask.size()==total else i<current
		var segment=ColorRect.new();segment.color=accent if discovered else Color("344650")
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

# Discovery is the existing durable book, not a reconstruction from current
# holdings. The one-pass live index is used only to distinguish now worn/in
# the bag versus a genuinely historical discovery after sale or transfer.
func _collection_index_piece(index:Dictionary,item:Dictionary)->void:
	var slot:String=str(item.get("slot",""))
	if slot not in ui.Economy.SLOTS:return
	var rarity:int=int(item.get("rarity",0));var family:String=str(item.get("set_id",""))
	if rarity>=2 and ui.Economy.SET_DEFINITIONS.has(family):
		var key:String=family+":"+slot;index[key]=int(index.get(key,0))+1
	if rarity>=4:
		var key:String="legendary:"+slot;index[key]=int(index.get(key,0))+1

func _collection_holding_index(p:Dictionary)->Dictionary:
	var bag:Dictionary={};var worn:Dictionary={}
	for item in p.get("inventory",[]):
		if item is Dictionary:_collection_index_piece(bag,item)
	for slot in ui.Economy.SLOTS:
		var item:Variant=p.get("equipment",{}).get(slot,{})
		if item is Dictionary and str(item.get("slot",""))==slot:_collection_index_piece(worn,item)
	return {"bag":bag,"worn":worn}

func _collection_slot_records(p:Dictionary,definition:Dictionary)->Dictionary:
	var book:Dictionary=p.get("collections",{})
	return book.get("sets",{}).get(str(definition.get("set_id","")),{}) if str(definition.get("kind",""))=="set" else book.get("legendary",{})

func _collection_discovery_view(parent:Control,p:Dictionary,definition:Dictionary,index:Dictionary,achievement:Dictionary)->void:
	var id:String=str(achievement.get("id",""));var kind:String=str(definition.get("kind",""))
	var book:Dictionary=p.get("collections",{})
	if kind in ["set","legendary"]:
		var family:String=str(definition.get("set_id","")) if kind=="set" else "legendary"
		var entries:Dictionary=_collection_slot_records(p,definition)
		var slots=ui._h(parent,4)
		for slot in ui.SLOT_KEYS:
			var key:String=family+":"+str(slot)
			var discovered:bool=entries.has(slot)
			var in_bag:int=int(index["bag"].get(key,0));var is_worn:bool=int(index["worn"].get(key,0))>0
			var state:String="Не открыто"
			var accent:Color=ui.MUTED
			var note:String="Записи о находке этого слота ещё нет."
			if discovered:
				if is_worn:state="Надето";accent=ui.GREEN;note="Обнаружено в книге и сейчас экипировано."
				elif in_bag>0:state="В сумке";accent=ui.TEAL;note="Обнаружено в книге; сейчас в сумке: %d."%in_bag
				else:state="Открыто";accent=ui.GOLD;note="Обнаружено раньше. Сейчас такой вещи нет в сумке или экипировке; запись сохраняется."
			var chip=_card(slots,accent,2);chip.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			chip.set_meta("collection_slot_record",id+":"+str(slot))
			chip.set_meta("collection_record_known",discovered);chip.set_meta("collection_record_state",state)
			chip.tooltip_text=str(ui.SLOT_NAMES[slot])+" · "+note
			var col=ui._v(chip,0)
			_center_text(col,str(ui.SLOT_NAMES[slot]),13,ui.IVORY if discovered else ui.MUTED)
			_center_text(col,state,12,accent)
		return
	if kind not in ["unique","special"]:return
	# Only already recorded names are revealed. Undiscovered boss/affix names
	# remain unknown, with a precise count instead of a spoiler checklist.
	var names:PackedStringArray=[]
	for name in book.get(kind,{}).keys():names.append(str(name))
	names.sort()
	var remaining:int=maxi(0,int(achievement.get("total",0))-int(achievement.get("progress",0)))
	var caption:String="Открытые записи: "+("пока нет" if names.is_empty() else ", ".join(names.slice(0,5)))
	if names.size()>5:caption+=" · ещё %d (подсказка)"%(names.size()-5)
	caption+=" · До награды осталось: %d"%remaining
	var details:Label=ui._text(parent,caption,14,ui.MUTED,true)
	details.set_meta("collection_known_names",id)
	details.tooltip_text="Открытые записи:\n"+"\n".join(names)
	details.mouse_filter=Control.MOUSE_FILTER_PASS

func _screen_collection()->void:
	ui._heading(ui.center,"Книга коллекций","Открытые трофеи остаются в коллекции. Бонусы комплектов зависят от экипированных предметов.")
	if ui.Economy==null or not ui.Economy.has_method("collection_catalog"):return
	var p=ui._actor()
	var title=str(p.get("active_title",""))
	if not title.is_empty():ui._text(ui.center,"Ваш титул: "+title,22,ui.GOLD,true)
	var achievements:Array=ui.Economy.collection_catalog(p)
	var collection_header=_section(ui.center,"КОЛЛЕКЦИОННЫЕ ДОСТИЖЕНИЯ","Открыто — запись о находке, даже после продажи. Надето / В сумке — текущее владение.")
	var reward_status=ui._text(collection_header,"Награды получены: %d / %d · Собрано, ждёт награды: %d"%[achievements.filter(func(a):return bool(a.get("claimed",false))).size(),achievements.size(),achievements.filter(func(a):return bool(a.get("can_claim",false))).size()],16,ui.TEAL)
	reward_status.set_meta("collection_reward_status",true)
	var holding_index:Dictionary=_collection_holding_index(p)
	var definitions:Dictionary={}
	for definition in ui.Economy.COLLECTIONS:definitions[str(definition["id"])]=definition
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
		var definition:Dictionary=definitions.get(str(achievement.get("id","")),{})
		var mask:Array=[]
		if str(definition.get("kind","")) in ["set","legendary"]:
			var entries:Dictionary=_collection_slot_records(p,definition)
			for slot in ui.SLOT_KEYS:mask.append(entries.has(slot))
		_segments(v,int(achievement.get("progress",0)),int(achievement.get("total",1)),ui.GREEN if claimed or can else ui.TEAL,mask)
		_collection_discovery_view(v,p,definition,holding_index,achievement)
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

# Read-only maximum using the same fixed currency, key capacity and unit
# price as Economy.purchase_pack and the timed pack-buy reservation.
func _pack_bulk_quote(p:Dictionary,pack:Dictionary)->Dictionary:
	if pack.is_empty() or str(pack.get("id",""))=="free":return {}
	var currency:String=str(pack.get("currency",""));var price:int=int(pack.get("price",0))
	if currency not in ["gold","crystals"] or price<=0:return {}
	var count:int=int(ui.Economy.available_pack_count(p,str(pack["id"]),ui._calendar()))
	var maximum:int=maxi(0,mini(ui.Economy.MAX_KEYS-count,mini(ui.Economy.MAX_PURCHASE_COUNT,floori(float(int(p.get(currency,0)))/float(price)))))
	return {"count":maximum,"cost":price*maximum,"price":price,"currency":currency}

func _pack_quote_still_valid(id:String,shown:Dictionary)->bool:
	var current:Dictionary=_pack_bulk_quote(ui._actor(),ui.Economy.pack_info(id))
	return not current.is_empty() and int(shown.get("count",0))>0 and current.get("currency")==shown.get("currency") and int(current.get("price",0))==int(shown.get("price",0)) and int(current.get("count",0))>=int(shown["count"]) and int(shown["cost"])==int(shown["count"])*int(shown["price"])

func _confirm_pack_bulk(pack:Dictionary,shown:Dictionary)->void:
	var id:String=str(pack.get("id",""))
	if ui._timing_blocked("buy_pack"):ui._show_notice("Герой занят другим действием.");return
	if not _pack_quote_still_valid(id,shown):
		ui._show_notice("Кошелёк или лимит ключей изменился. Проверьте обновлённую сумму.");ui._render_center();return
	var count:int=int(shown["count"]);var cost:int=int(shown["cost"])
	var currency:String=str(shown["currency"]);var unit:String="золота" if currency=="gold" else "кристаллов"
	var d=ConfirmationDialog.new()
	d.set_meta("pack_bulk_confirmation",id)
	d.title="Покупка ключей"
	d.dialog_autowrap=true
	d.min_size=Vector2i(565,190)
	d.dialog_text="Купить ключи для «%s»?\nКоличество: %s · стоимость: %s %s.\nОстанется %s %s по текущему кошельку. Ключи не открываются автоматически."%[str(pack.get("name","Пак")),ui._fmt(count),ui._fmt(cost),unit,ui._fmt(int(ui._actor().get(currency,0))-cost),unit]
	if ui._timing_enabled():d.dialog_text+="\nКлючи поступят после завершения игрового действия."
	d.ok_button_text="Купить";d.cancel_button_text="Отмена"
	d.confirmed.connect(func():
		d.queue_free()
		if ui._timing_blocked("buy_pack") or not _pack_quote_still_valid(id,shown):
			ui._show_notice("Условия покупки изменились. Проверьте количество и сумму.");ui._render_center();return
		# Pass the reviewed positive quantity, never the wallet-recomputing -1.
		ui._action("buy_pack",[id,count]))
	d.canceled.connect(d.queue_free)
	ui.add_child(d);d.popup_centered(Vector2i(565,190))

func _screen_packs() -> void:
	ui._scene_banner("packs","Сокровищница","Открытые вероятности и персональный гарант для каждого вида сундуков.",82)
	var p = ui._actor()
	if ui.Economy == null: return
	var balance=ui._h(ui.center,7)
	_compact_value(balance,"ЗОЛОТО",ui._fmt(p.get("gold",0)),ui.GOLD)
	_compact_value(balance,"КРИСТАЛЛЫ",ui._fmt(p.get("crystals",0)),ui.TEAL)
	_compact_value(balance,"БЕСПЛАТНЫЕ СУНДУКИ СЕГОДНЯ",ui._fmt(ui.Economy.available_pack_count(p,"free",ui._calendar())),ui.GREEN)
	_trade_section(ui.center,"СУНДУКИ И КЛЮЧИ","Шансы следующего открытия")
	var catalog=_grid(ui.center,2,6)
	for pack in ui.Economy.pack_catalog():
		var id = str(pack.get("id","free"))
		var pity_r = int(pack.get("pity_rarity",2))
		var card = _card(catalog,ui._rarity_color(pity_r),6)
		card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var col=ui._v(card,4)
		var row = ui._h(col,7)
		card.set_meta("premium_pack_id",id)
		var chest_tex:Texture2D=ui.Art.chest(ui.RARITY[pity_r],false,125) if ui.Art!=null else null
		var chest=ui._texture(row,chest_tex,76,76)
		chest.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		var title=ui._v(row,1);title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(title,str(pack.get("name","Пак")),22,ui._rarity_color(pity_r),true)
		ui._text(title,str(pack.get("description","")),15,ui.IVORY,true)
		var weights = ui.Economy.effective_pack_weights(p,id)
		var odds=_grid(col,6,3)
		for idx in range(weights.size()):
			if float(weights[idx])<=0: continue
			var chip_panel=_card(odds,ui._rarity_color(idx),2)
			chip_panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var chip_col=ui._v(chip_panel,0)
			var chance_name=ui._text(chip_col,ui._rarity_name(idx),13,ui._rarity_color(idx))
			chance_name.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			var chip = ui._text(chip_col,"%s%%" % str(snappedf(float(weights[idx]),0.001)),16,ui.IVORY)
			chip.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			chip.tooltip_text = ui._rarity_name(idx)+" — вероятность следующего открытия"
		var count = int(ui.Economy.available_pack_count(p,id,ui._calendar()))
		var counter = int(p.get("pity",{}).get(id,0))
		var threshold=maxi(1,int(pack.get("pity_threshold",1)))
		var progress_row=ui._h(col,6)
		ui._text(progress_row,"%s: %d" % ["Доступно сегодня" if id=="free" else "Ключей",count],16,ui.GOLD)
		var guarantee=ui._text(progress_row,"Гарант %d/%d · %s+" % [counter,threshold,ui._rarity_name(pity_r)],15,ui.MUTED)
		guarantee.set_meta("pack_pity_caption",true)
		# Use the full one-line caption minimum; only the progress bar grows.
		var pity=ProgressBar.new()
		pity.max_value=threshold;pity.value=counter;pity.show_percentage=false;pity.custom_minimum_size=Vector2(80,10)
		pity.size_flags_horizontal=Control.SIZE_EXPAND_FILL;pity.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		progress_row.add_child(pity)
		if counter+1>=threshold:ui._action_state(progress_row,"Следующий гарантирован",ui.GREEN)
		var currency = str(pack.get("currency","free"))
		var price = int(pack.get("price",0))
		var command_blocks=ui._h(col,7)
		if id!="free":
			var purchases=ui._v(command_blocks,1)
			purchases.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var quote:Dictionary=_pack_bulk_quote(p,pack)
			var maximum:int=int(quote.get("count",0));var bulk_cost:int=int(quote.get("cost",0))
			var currency_label:String="зол." if currency=="gold" else "кр."
			var bulk_caption=ui._text(purchases,"Купить ключи · все %s за %s %s"%[ui._fmt(maximum),ui._fmt(bulk_cost),currency_label],13,ui.MUTED)
			bulk_caption.set_meta("pack_bulk_quote",id)
			var buyrow=ui._h(purchases,4);buyrow.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var unit = "зол." if currency=="gold" else "кр."
			var constants=ui.Economy.get_script_constant_map()
			var capacity=maxi(0,int(constants.get("MAX_KEYS",10000))-count)
			var buy = ui._timed_button("buy_pack",buyrow,"Ключ · %s %s" % [ui._fmt(price),unit],func():ui._action("buy_pack",[id,1]),0,32)
			buy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			buy.add_theme_font_size_override("font_size",15)
			buy.disabled = capacity<1 or int(p.get(currency,0))<price
			var buy10 = ui._timed_button("buy_pack",buyrow,"×10",func():ui._action("buy_pack",[id,10]),56,32)
			buy10.disabled = capacity<10 or int(p.get(currency,0))<price*10
			buy10.tooltip_text = "Купить 10 ключей за %s %s" % [ui._fmt(price*10),unit]
			var buyall=ui._timed_button("buy_pack",buyrow,"Все",func():_confirm_pack_bulk(pack,quote),52,32)
			buyall.set_meta("pack_bulk_buy",id)
			buyall.disabled=maximum<=0
			buyall.tooltip_text="Купить %s ключей за %s %s. Количество и сумма будут подтверждены перед покупкой." % [ui._fmt(maximum),ui._fmt(bulk_cost),unit]
		var openings=ui._v(command_blocks,1)
		openings.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(openings,"Открыть",13,ui.MUTED)
		var openrow=ui._h(openings,4);openrow.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		for item in [[1,"×1"],[10,"×10"],[-1,"Все · "+ui._fmt(count)]]:
			var reviewed_count:int=count if item[0]==-1 else int(item[0])
			var btn = ui._timed_button("open_pack",openrow,item[1],func():ui._action("open_pack",[id,reviewed_count]),0,32,ui.GREEN)
			if item[0]==-1:btn.set_meta("pack_bulk_open",id)
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.disabled = count<(item[0] if item[0]>0 else 1)
			btn.tooltip_text = "Открыть сундук" if item[0]==1 else "Открыть %d доступных ключей" % (count if item[0]==-1 else item[0])
	ui._text(ui.center,"Для F2P: используйте ежедневный сундук и покупайте обычные ключи за золото, добытое в боях.\n"+ui._free_crystal_note(p),16,ui.MUTED,true)

func _screen_shop() -> void:
	ui._scene_banner("shop","Лавка снаряжения","Выберите слот. Случайные предметы за игровое золото.",105)
	var p=ui._actor()
	if ui.Economy==null:return
	var products:Array=ui.Economy.shop_catalog(p)
	var wallet=_card(ui.center,ui.GOLD,7)
	wallet.set_meta("commerce_compact_shop",true)
	var values=ui._h(wallet,8)
	_compact_value(values,"ВАШЕ ЗОЛОТО",ui._fmt(p.get("gold",0)),ui.GOLD)
	_compact_value(values,"УРОВЕНЬ ПРЕДМЕТОВ",str(p.get("level",1)),ui.TEAL)
	var affordable:int=products.filter(func(product):return int(product.get("price",0))<=int(p.get("gold",0))).size()
	_compact_value(values,"ДОСТУПНЫЕ СЛОТЫ","%d / %d"%[affordable,products.size()],ui.TEAL)
	var guide=_card(ui.center,ui.TEAL,7)
	ui._text(guide,"Магазин выдаёт случайный предмет выбранного слота вашего уровня. Цвет и характеристики определяются при покупке; на карточке показан пример типа.",16,ui.IVORY,true)
	_trade_section(ui.center,"КАТАЛОГ СЛОТОВ","У каждого товара указаны реальные шансы и цена в золоте.")
	var gear=_grid(ui.center,4,8)
	for product in products:
		var slot:String=str(product.get("slot","weapon"))
		var card=_card(gear,ui.GOLD,9)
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
					explain="Меч, кинжал или посох: все можно надеть. Боевые свойства различаются."
		# A clearly labelled sample of the lowest possible shop rarity.
		# An unnamed empty-slot placeholder is intentionally dim in the shared
		# art renderer; it is not appropriate for this product category.
		icon_item["name"]=label
		var icon=ui._item_icon(headline,icon_item,94)
		icon.tooltip_text="Образец необычного предмета. Реальный вид и характеристики определяются при покупке."
		icon.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		var copy=ui._v(headline,4)
		copy.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(copy,label,22,ui.IVORY,true)
		ui._text(copy,"Уровень %d"%int(p.get("level",1)),14,ui.TEAL)
		ui._text(copy,explain,14,ui.MUTED,true)
		var odds:PackedStringArray=[]
		var chances=ui._h(body,4)
		var weights:Array=product.get("weights",[])
		for idx in range(weights.size()):
			if float(weights[idx])<=0:continue
			var rarity_name:String=ui._rarity_name(idx)
			var probability:String="%s%%"%str(snappedf(float(weights[idx]),.001))
			odds.append(probability+" "+rarity_name)
			var chip=_card(chances,ui._rarity_color(idx),3)
			chip.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var chip_body=ui._v(chip,1)
			_center_text(chip_body,rarity_name,13,ui._rarity_color(idx))
			_center_text(chip_body,probability,16,ui.IVORY)
		var price:int=int(product.get("price",0))
		var buy=ui._timed_button("buy_gear",body,"%s зол."%ui._fmt(price),func():ui._action("buy_gear",[slot]),0,41)
		var gold_short:int=maxi(0,price-int(p.get("gold",0)))
		var no_identity:bool=int(p.get("item_seq",0))>=ui.Economy.MAX_BALANCE
		buy.disabled=gold_short>0 or no_identity
		buy.tooltip_text="Случайный товар · "+" · ".join(odds)
		if gold_short>0:buy.tooltip_text+="\nНе хватает %s зол."%ui._fmt(gold_short)
		elif no_identity:buy.tooltip_text+="\nДостигнут лимит идентификаторов предметов."
	if ui.auction_ui!=null:
		var bridge=_card(gear,ui.TEAL,9)
		bridge.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var body=ui._v(bridge,5)
		var heading=ui._h(body,8)
		if ui.Art!=null:ui._texture(heading,ui.Art.icon("gold","legendary",128),82,82)
		var copy=ui._v(heading,3);copy.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(copy,"Нужен конкретный предмет?",20,ui.GOLD,true)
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

func _virtual_budget_text(p:Dictionary)->String:
	var budget:int=int(p.get("budget",0))
	return "Без лимита" if budget==-1 and str(p.get("budget_mode",""))=="sandbox" else ui._fmt(maxi(0,budget))+" вирт. ₽"

func _screen_donation() -> void:
	ui._scene_banner("shop","Донат · кристаллы","Только виртуальные рубли этого мира. Реальных платежей нет.",105)
	var p = ui._actor()
	var wallet = _card(ui.center,ui.GOLD,5)
	wallet.set_meta("commerce_donation_wallet",true)
	var w = ui._h(wallet,12)
	var profile=ui._v(w,0);profile.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	ui._text(profile,"%s" % ui.MODE_NAMES.get(str(p.get("budget_mode","f2p")),"Герой"),18,ui.GOLD)
	ui._text(profile,"Всего потрачено: %s вирт. ₽"%ui._fmt(p.get("donated",0)),14,ui.MUTED)
	var budget=int(p.get("budget",0))
	_compact_value(w,"ОСТАТОК КОШЕЛЬКА",_virtual_budget_text(p),ui.GOLD)
	if ui.Economy==null:return
	var offers_data:Array=ui.Economy.crystal_offers()
	var available:int=offers_data.filter(func(offer):return _crystal_offer_reason(p,offer,1).is_empty()).size()
	_compact_value(w,"ДОСТУПНО НАБОРОВ ×1","%d / %d"%[available,offers_data.size()],ui.TEAL)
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
	ui._metric_panel(current_head,"ВАШ СТАТУС","VIP %d"%vip,Color(str(benefit.get("nick_color","#d8ac69"))).lerp(ui.IVORY,.42),"Всего потрачено "+ui._fmt(p.get("donated",0))+" вирт. ₽")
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
		var gap:int=maxi(0,next-int(p.get("donated",0)))
		var budget:int=int(p.get("budget",0))
		var unlimited:bool=budget==-1 and str(p.get("budget_mode",""))=="sandbox"
		var summary=ui._h(v,12)
		var threshold=ui._text(summary,"До VIP %d: %s вирт. ₽ · порог %s"%[vip+1,ui._fmt(gap),ui._fmt(next)],17,ui.IVORY,true)
		threshold.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		threshold.set_meta("vip_next_threshold",vip+1)
		var balance=ui._text(summary,"Остаток кошелька: "+_virtual_budget_text(p),16,ui.GOLD,true)
		balance.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var budget_note:String
		if unlimited:budget_note="Песочница: без лимита виртуальных ₽."
		elif budget<gap:budget_note="До порога не хватает %s вирт. ₽ из текущего остатка."%ui._fmt(gap-maxi(0,budget))
		else:budget_note="Остаток покрывает порог; наборы имеют фиксированную цену."
		ui._text(v,budget_note,15,ui.MUTED,true).set_meta("vip_budget_note",true)
		var next_benefit:Dictionary=ui.Economy.vip_benefits(vip+1)
		var extras:PackedStringArray=[
			"+%d п.п. бонуса золота"%roundi((float(next_benefit.gold_bonus)-float(benefit.gold_bonus))*100),
			"+%.1f п.п. бонуса опыта"%((float(next_benefit.xp_bonus)-float(benefit.xp_bonus))*100),
			"+%d зол. / +%d кр. в подарке дня"%[int(next_benefit.daily_gold)-int(benefit.daily_gold),int(next_benefit.daily_crystals)-int(benefit.daily_crystals)]
		]
		var chests:int=int(next_benefit.free_chests)-int(benefit.free_chests)
		if chests>0:extras.append("+%d беспл. сундук/день"%chests)
		for pair in [["daily_normal_keys","обыч. ключ"],["daily_elite_keys","элит. ключ"],["daily_legendary_keys","легенд. ключ"]]:
			var extra:int=int(next_benefit.get(pair[0],0))-int(benefit.get(pair[0],0))
			if extra>0:extras.append("+%d %s/день"%[extra,pair[1]])
		ui._text(v,"На VIP %d дополнительно: "%(vip+1)+" · ".join(extras),15,ui.TEAL,true).set_meta("vip_next_benefits",vip+1)
		if str(p.get("budget_mode",""))=="f2p":ui._text(v,"F2P: ежедневный подарок и бесплатные сундуки доступны без доната.",15,ui.TEAL,true)
	else:
		ui._text(v,"Максимальный VIP 10 · остаток кошелька: "+_virtual_budget_text(p),16,ui.MUTED,true)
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
	_trade_section(ui.center,"УРОВНИ VIP","Пороги в виртуальных рублях · золотой — ваш уровень, бирюзовый — следующий")
	var table=_card(ui.center,Color("766044"),4)
	var body=ui._v(table,2)
	var table_header=ui._panel(body,Color("26343d"),Color("76664d"),3)
	var header = ui._h(table_header,8)
	for col in [["VIP",85],["Порог, вирт. ₽",155],["Золото",115],["Опыт",115],["Подарок: зол. / кр.",250],["Сундуки",95]]:
		var lbl = ui._text(header,col[0],15,Color("d0c8b7"))
		lbl.custom_minimum_size.x=col[1];lbl.size_flags_horizontal=Control.SIZE_EXPAND_FILL;lbl.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	for b in ui.Economy.vip_catalog():
		var level = int(b.get("level",0))
		var upcoming:bool=level==vip+1
		var tier_bg=Color("3c3528") if level==vip else (Color("21353b") if upcoming else Color("1d2b31") if level<vip else Color("1b2731") if level%2==0 else Color("17222b"))
		var card = ui._panel(body,tier_bg,Color("c29d50") if level==vip else Color("45565b"),3)
		card.add_theme_stylebox_override("panel",_slab(tier_bg,ui.GOLD if level==vip else ui.TEAL if upcoming else Color("354651"),4,3,level==vip or upcoming))
		var row = ui._h(card,8)
		card.set_meta("vip_level",level)
		for col in [[("VIP %d · ваш" if level==vip else "VIP %d · далее" if upcoming else "VIP %d") % level,85],[ui._fmt(b.get("threshold",0)),155],["+%d%%" % roundi(float(b.get("gold_bonus",0))*100),115],["+%.1f%%" % (float(b.get("xp_bonus",0))*100),115],["%s / %s" % [ui._fmt(b.get("daily_gold",0)),ui._fmt(b.get("daily_crystals",0))],250],["%d" % b.get("free_chests",1),95]]:
			var l = ui._text(row,col[0],16,ui.GOLD if level==vip else ui.TEAL if upcoming else ui.IVORY)
			l.custom_minimum_size.x=col[1];l.size_flags_horizontal=Control.SIZE_EXPAND_FILL;l.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
