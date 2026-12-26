extends RefCounted

const GOLD=Color("e4c28a")
const TEAL=Color("7dc5c8")
const IVORY=Color("eee9df")
const MUTED=Color("adb8bd")
const GREEN=Color("9cd09b")
const RED=Color("ea9b8a")
const EDGE=Color("485751")
const PANEL=Color("1b2932")
const PAGE_SIZE=10
var ui
var Auction
var section="buy"
var query=""
var rarity_filter=-1
var slot_filter=""
var sort_mode=0
var min_level=1
var max_level=100
var set_filter=""
var equippable_only=false
var page=0
var mine_history=true
var detailed_item_id=""

func render(owner)->void:
	ui=owner
	Auction=load("res://scripts/auction.gd")
	if Auction==null:return
	ui._scene_banner("shop","Аукционный дом","Реальные лоты, ставки и сделки всех игроков. Только игровое золото, никаких настоящих платежей.",170)
	var p=ui._actor()
	var header=ui._h(ui.center,8)
	ui._text(header,"Ваш кошелёк: %s зол." % ui._fmt(p.get("gold",0)),22,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var pending=ui.game.get("auction_state")
	var owed=0
	if pending is Dictionary:owed=int(pending.get("pending_gold",{}).get(str(p.get("id","")),0))
	if owed>0:ui._timed_button("auction_claim_pending",header,"Забрать %s зол." % ui._fmt(owed),func():ui._action("auction_claim_pending"),170,39,GREEN)
	ui._text(header,"Снимок "+ui._short_time(float(ui.game.time_min)),14,MUTED)
	ui._button(header,"Обновить",ui._render_center,122,39)
	var tabs=ui._h(ui.center,5)
	for pair in [["buy","Торговые лоты"],["sell","Выставить предмет"],["mine","Мои лоты и ставки"],["history","История сделок"]]:
		var b=ui._button(tabs,pair[1],func():section=pair[0];page=0;ui._render_center(),0,44)
		b.toggle_mode=true
		b.set_pressed_no_signal(section==pair[0])
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	match section:
		"buy":_buy(p)
		"sell":_sell(p)
		"mine":_mine(p)
		"history":_history(p)

func _catalog()->Array:
	return Auction.catalog(ui.game)

func _available()->bool:
	return not ui._catching_up() and not ui._manual_active()

func _pager(parent:Control,count:int)->void:
	var pages=maxi(1,ceili(float(count)/PAGE_SIZE))
	page=clampi(page,0,pages-1)
	var row=ui._h(parent,6)
	var prev=ui._button(row,"‹ Назад",func():page-=1;ui._render_center(),95,34)
	prev.disabled=page<=0
	var label=ui._text(row,"Страница %d / %d · %d лотов" % [page+1,pages,count],16,MUTED)
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var next=ui._button(row,"Далее ›",func():page+=1;ui._render_center(),95,34)
	next.disabled=page>=pages-1

func _buy(p:Dictionary)->void:
	var filters=ui._h(ui.center,6)
	var input=LineEdit.new()
	input.placeholder_text="Название предмета или продавца"
	input.text=query
	input.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	input.custom_minimum_size.y=41
	input.text_submitted.connect(func(value):query=value.strip_edges();page=0;ui._render_center())
	filters.add_child(input)
	var rarity=OptionButton.new()
	rarity.add_item("Все редкости")
	for r in range(6):rarity.add_item(ui._rarity_name(r))
	rarity.select(rarity_filter+1)
	rarity.item_selected.connect(func(idx):rarity_filter=idx-1;page=0;ui._render_center())
	filters.add_child(rarity)
	var slot=OptionButton.new()
	var slots=[""]+ui.SLOT_KEYS
	slot.add_item("Все слоты")
	for k in ui.SLOT_KEYS:slot.add_item(str(ui.SLOT_NAMES[k]))
	slot.select(maxi(0,slots.find(slot_filter)))
	slot.item_selected.connect(func(idx):slot_filter=slots[idx];page=0;ui._render_center())
	filters.add_child(slot)
	var sort=OptionButton.new()
	for label in ["Скоро истекают","Дешёвые","Редкие","Уровень","Новые"]:sort.add_item(label)
	sort.select(sort_mode);sort.item_selected.connect(func(idx):sort_mode=idx;page=0;ui._render_center());filters.add_child(sort)
	ui._button(filters,"Найти",func():query=input.text.strip_edges();page=0;ui._render_center(),90,41)
	var more=ui._h(ui.center,8)
	ui._text(more,"Уровень от",15,MUTED)
	var low=SpinBox.new();low.min_value=1;low.max_value=100;low.value=min_level;low.custom_minimum_size.x=96;more.add_child(low)
	ui._text(more,"до",15,MUTED)
	var high=SpinBox.new();high.min_value=1;high.max_value=100;high.value=max_level;high.custom_minimum_size.x=96;more.add_child(high)
	var sets=OptionButton.new()
	var set_values=["","any","none"]
	for label in ["Все предметы","Только комплекты","Без комплекта"]:sets.add_item(label)
	if ui.Economy!=null and ui.Economy.has_method("set_catalog"):
		for family in ui.Economy.set_catalog():
			var id=str(family.get("id",""))
			if id.is_empty() or id in set_values:continue
			set_values.append(id);sets.add_item(str(family.get("name","Комплект")))
	sets.select(maxi(0,set_values.find(set_filter)))
	more.add_child(sets)
	var compatibility=CheckButton.new()
	compatibility.text="Можно надеть"
	compatibility.button_pressed=equippable_only
	compatibility.tooltip_text="Показывать только лоты, которые герой может надеть прямо сейчас: уровень и совместимость класса."
	more.add_child(compatibility)
	ui._button(more,"Применить фильтры",func():
		min_level=mini(int(low.value),int(high.value));max_level=maxi(int(low.value),int(high.value));set_filter=set_values[sets.selected];equippable_only=compatibility.button_pressed;query=input.text.strip_edges();page=0;ui._render_center()
	,180,37,TEAL)
	var cap=ui._text(more,"Сделки и заявки показаны отдельно; оценка — лишь ориентир",14,MUTED,true);cap.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var listings:Array=[]
	for l in _catalog():
		var item=l.get("item",{})
		if rarity_filter>=0 and ui._rarity(item)!=rarity_filter:continue
		if not slot_filter.is_empty() and str(item.get("slot",""))!=slot_filter:continue
		if int(item.get("level",1))<min_level or int(item.get("level",1))>max_level:continue
		var has_set=not str(item.get("set_id","")).is_empty()
		if set_filter=="any" and not has_set:continue
		if set_filter=="none" and has_set:continue
		# Filter the item's actual set, not the dungeon loot family's random pool.
		if set_filter not in ["","any","none"] and str(item.get("set_id",""))!=set_filter:continue
		if equippable_only and not ui._equip_error(p,item).is_empty():continue
		if not query.is_empty() and not (str(item.get("name",""))+" "+str(l.get("seller_nick",""))).to_lower().contains(query.to_lower()):continue
		listings.append(l)
	listings.sort_custom(func(a,b):
		var av:float=float(a.get("remaining",0));var bv:float=float(b.get("remaining",0))
		match sort_mode:
			1:av=float(a.get("buy_now",0) if a.get("buy_now",0)>0 else a.get("next_bid",0));bv=float(b.get("buy_now",0) if b.get("buy_now",0)>0 else b.get("next_bid",0))
			2:av=-float(ui._rarity(a.get("item",{})));bv=-float(ui._rarity(b.get("item",{})))
			3:av=-float(a.get("item",{}).get("level",1));bv=-float(b.get("item",{}).get("level",1))
			4:av=-float(a.get("created_at",0));bv=-float(b.get("created_at",0))
		if av!=bv:return av<bv
		return str(a.get("id",""))<str(b.get("id",""))
	)
	_pager(ui.center,listings.size())
	if listings.is_empty():ui._text(ui.center,"По этому запросу нет активных лотов. NPC выставляют предметы самостоятельно; попробуйте обновить позже.",17,MUTED,true)
	for l in listings.slice(page*PAGE_SIZE,mini(listings.size(),(page+1)*PAGE_SIZE)):_listing(ui.center,l,p)
	_pager(ui.center,listings.size())

func _price_projection(item:Dictionary)->Dictionary:
	# Pricing display and seller suggestion use the same read-only projection.
	# Catalog/history retain their existing auction access behavior.
	if not Auction.has_method("market_price_projection"):return {"estimate":Auction.estimate_price(item),"source":"base","count":0,"cache_status":"unavailable"}
	var state:Variant=ui.game.get("auction_state")
	return Auction.market_price_projection(state if state is Dictionary else {},item,float(ui.game.time_min))

func _insight_text(item:Dictionary)->String:
	var data:Dictionary=_price_projection(item)
	var estimate:String="%s: %s зол." % ["Модель с грубой выборкой" if data["source"]=="model_blended" else "Модельная оценка",ui._fmt(data["estimate"])]
	if data["cache_status"]!="shape_only":return estimate+" · данные ценовой выборки неизвестны"
	if int(data["count"])<=0:return estimate+" · нет данных выборки в широкой группе"
	return estimate+" · %d записей ценовой выборки (широкая группа), медиана %s зол." % [data["count"],ui._fmt(data["median"])]

func _observations_text(item_id:String)->String:
	if not ui.game.has_method("market_observation"):return "Фактические данные недоступны."
	var data:Dictionary=ui.game.market_observation(item_id)
	if not data.get("ok",false):return str(data.get("error","Наблюдений нет."))
	var prices:Dictionary=data["completed_prices"]
	var asks:Dictionary=data["ask_prices"]
	var sold:String="%d сделок в широкой группе; нет независимой выборки" % int(data["sale_count"])
	if int(prices["count"])>0:
		var median:float=float(prices["median"])
		var median_text:String=ui._fmt(int(median))+(",5" if median-float(int(median))>0.0 else "")
		sold="%d сделок в широкой группе; выборка %d, медиана %s, %s–%s зол.; последняя %s. Точные свойства прежних предметов неизвестны." % [data["sale_count"],prices["count"],median_text,ui._fmt(prices["low"]),ui._fmt(prices["high"]),ui._fmt(prices["last_price"])]
		if int(data["sample_excluded"])>0:sold+=" Повторные продажи отдельно: %d." % data["sample_excluded"]
	var open:String="%d активных лотов в широкой группе (включая сам лот, если активен); выкуп указан у %d" % [data["active_asks"].size(),asks["buy_now"]["count"]]
	if int(asks["buy_now"]["count"])>0:open+=" (%s–%s зол.)" % [ui._fmt(asks["buy_now"]["low"]),ui._fmt(asks["buy_now"]["high"])]
	var compatible:Dictionary=data["compatible_ask_prices"]["buy_now"]
	open+=". С той же указанной идентичностью %d, из них с выкупом %d" % [data["compatible_ask_count"],compatible["count"]]
	if int(compatible["count"])>0:open+=" (%s–%s зол.)" % [ui._fmt(compatible["low"]),ui._fmt(compatible["high"])]
	var coverage:String="Только доступная история (до 7 игровых суток; %d строк)." % data["observed"]["history_rows"]
	if data["observed"]["possibly_truncated"]:coverage+=" Старые записи могли быть вытеснены."
	return "%s\n%s. Это заявки, не цены завершённых продаж, и не гарантия одинаковых характеристик.\n%s" % [sold,open,coverage]

func _toggle_observations(item_id:String)->void:
	detailed_item_id="" if detailed_item_id==item_id else item_id
	ui._render_center()

func _listing(parent:Control,l:Dictionary,p:Dictionary)->void:
	var item=l.get("item",{});var id=str(l.get("id",""));var player_id=str(p.get("id",""))
	var own=str(l.get("seller_id",""))==player_id
	var high=str(l.get("bidder_id",""))==player_id
	var r=ui._rarity(item)
	var card=PanelContainer.new()
	card.add_theme_stylebox_override("panel",ui._flat_box(PANEL,ui._rarity_color(r).darkened(.45),8,3,true));parent.add_child(card)
	var row=ui._h(card,9)
	ui._item_icon(row,item,48)
	var desc=ui._v(row,1);desc.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var heading=ui._h(desc,6)
	var title=ui._text(heading,str(item.get("name","Предмет")),18,ui._rarity_color(r),true)
	title.tooltip_text=ui._item_details(item);title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var seller_id=str(l.get("seller_id",""))
	var seller=ui._button(heading,"Продавец: %s"%l.get("seller_nick","?"),func():ui._profile(seller_id),0,29,GOLD)
	seller.flat=true;seller.add_theme_font_size_override("font_size",14);seller.disabled=ui._find_actor(seller_id).is_empty()
	var meta=ui._h(desc,9)
	ui._text(meta,"Ур. %d · %s · +%d · осталось %d мин." % [item.get("level",1),ui._rarity_name(r),item.get("upgrade",0),ceili(float(l.get("remaining",0)))],14,MUTED,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var rejection=ui._equip_error(p,item)
	if not rejection.is_empty():
		var warning=ui._text(meta,"Нельзя надеть: "+rejection,14,RED,true)
		warning.tooltip_text="Торговля предметом не ограничена."
	ui._text(desc,_insight_text(item),14,TEAL,true)
	if ui.game.has_method("market_observation"):
		var item_id:String=str(item.get("id",""))
		var extra=ui._h(desc,4)
		ui._button(extra,"Скрыть факты" if detailed_item_id==item_id else "Факты рынка",func():_toggle_observations(item_id),100,29,TEAL)
		if not own and ui.game.has_method("contextual_dialogue_preview") and ui.game.activity_scheduler_enabled():
			var request:Dictionary={"target":seller_id,"intent":"ask_lot","source":id,"scope":"direct","expected":{}}
			var ask=ui._timed_button("chat_reply",extra,"Спросить продавца",func():
				if not request["expected"].is_empty():ui._action("contextual_dialogue",[seller_id,"ask_lot",id,"direct",request["expected"]])
			,128,29,TEAL)
			ask.set_meta("contextual_dialogue",request)
			ui._timing_control_refresh(ask)
		if detailed_item_id==item_id:ui._text(desc,_observations_text(item_id),14,MUTED,true)
	var controls=ui._v(row,3);controls.custom_minimum_size.x=420
	var bid=int(l.get("highest_bid",0));var current=int(l.get("start_price",1)) if bid<=0 else bid;var next_bid=int(l.get("next_bid",current));var buy_now=int(l.get("buy_now",0))
	ui._text(controls,"%s: %s зол. · %s" % ["Старт" if bid==0 else "Ставка",ui._fmt(current),"Ваша ставка" if high else str(l.get("bidder_nick",""))],16,GOLD)
	if own:
		if bid==0:
			var cancel=ui._timed_button("auction_cancel",controls,"Снять лот",func():ui._action("auction_cancel",[id]),0,32,RED);cancel.disabled=not _available()
		else:ui._text(controls,"Есть ставка: лот нельзя снять.",15,MUTED,true)
		return
	var actions=ui._h(controls,4)
	var amount=SpinBox.new();amount.min_value=maxi(1,next_bid);amount.max_value=maxf(amount.min_value,minf(10000000,float(p.get("gold",0))+(bid if high else 0)));amount.value=amount.min_value;amount.custom_minimum_size=Vector2(104,31);actions.add_child(amount)
	var b=ui._timed_button("auction_bid",actions,"Ставка",func():ui._action("auction_bid",[id,int(amount.value)]),96,32,GREEN)
	b.disabled=high or int(p.get("gold",0))<next_bid or not _available()
	if buy_now>0:
		var buy=ui._timed_button("auction_buy",actions,"Выкупить: %s зол."%ui._fmt(buy_now),func():ui._action("auction_buy",[id]),0,32,GOLD);buy.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		buy.disabled=int(p.get("gold",0))+(bid if high else 0)<buy_now or not _available()
	else:b.size_flags_horizontal=Control.SIZE_EXPAND_FILL

func _sell(p:Dictionary)->void:
	ui._heading(ui.center,"Выставить предмет","Лот принадлежит вам до продажи, но предмет резервируется на аукционе. Комиссии: 2% при выставлении (минимум 1), 5% при сделке.")
	var loot:Array=p.get("inventory",[])
	if loot.is_empty():
		ui._text(ui.center,"В инвентаре нет свободных предметов для продажи. Добывайте предметы в боях или открывайте паки.",18,MUTED,true)
		ui._button(ui.center,"Открыть инвентарь",func():ui._go("inventory"),205,40)
		return
	var split=ui._h(ui.center,10)
	var item_card=ui._panel(split,PANEL,EDGE,8);item_card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var item_view=ui._v(item_card,6)
	ui._text(item_view,"Предмет и реальная оценка",23,GOLD)
	var select=OptionButton.new()
	for it in loot:select.add_item("%s · ур. %d · %s" % [it.get("name","Предмет"),it.get("level",1),ui._rarity_name(ui._rarity(it))])
	select.custom_minimum_size.y=34;item_view.add_child(select)
	var item_row=ui._h(item_view,8)
	var item_art=ui._texture(item_row,null,82,82)
	var desc=ui._v(item_row,3);desc.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var name=ui._text(desc,"",21,GOLD,true)
	var estimate=ui._text(desc,"",16,TEAL,true)
	var details=ui._text(item_view,"",16,IVORY,true)
	var facts=ui._text(item_view,"",14,MUTED,true)
	var box=ui._panel(split,Color("1f2c34"),EDGE,8);box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var v=ui._v(box,7);ui._text(v,"Условия лота",23,GOLD)
	var start_row=ui._h(v,7);ui._text(start_row,"Начальная цена, зол.",16,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var start=SpinBox.new();start.min_value=1;start.max_value=10000000;start.custom_minimum_size=Vector2(150,34);start_row.add_child(start)
	var buy_row=ui._h(v,7);ui._text(buy_row,"Выкуп (0 = только ставки)",16,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var now=SpinBox.new();now.min_value=0;now.max_value=10000000;now.custom_minimum_size=Vector2(150,34);buy_row.add_child(now)
	var dur_row=ui._h(v,7);ui._text(dur_row,"Длительность, мин.",16,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var dur=SpinBox.new();dur.min_value=60;dur.max_value=1440;dur.step=30;dur.value=180;dur.custom_minimum_size=Vector2(150,34);dur_row.add_child(dur)
	var fee=ui._text(v,"",16,MUTED,true)
	var list=ui._timed_button("auction_list",v,"Выставить на аукцион",func():ui._action("auction_list",[str(loot[select.selected].get("id","")),int(start.value),int(now.value),int(dur.value)]),0,43,GREEN)
	var update_fee=func():
		var amount=int(Auction.listing_fee(int(start.value)))
		fee.text="Комиссия выставления: %s зол. (не возвращается)." % ui._fmt(amount)
		var unavailable=not _available() or int(p.get("gold",0))<amount or (int(now.value)>0 and now.value<start.value)
		list.set_meta("timing_base_disabled",unavailable)
		list.disabled=unavailable or ui._timing_blocked("auction_list")
	var update=func(index):
		var item=loot[index]
		var suggested=maxi(1,int(_price_projection(item)["estimate"]))
		item_art.texture=ui.Art.icon(item,ui.RARITY[ui._rarity(item)],160) if ui.Art!=null else null
		name.text=str(item.get("name","Предмет"));name.add_theme_color_override("font_color",ui._rarity_color(ui._rarity(item)))
		estimate.text=_insight_text(item);details.text=ui._item_details(item)
		facts.text=_observations_text(str(item.get("id",""))) if ui.game.has_method("market_observation") else ""
		if ui.game.has_method("item_provenance"):
			var origin:Dictionary=ui.game.item_provenance(str(item.get("id","")))
			if origin.get("status")=="confirmed_acquisition":facts.text+="\nПолучен: %s · %s." % [origin["item"].get("source",""),ui._short_time(float(origin["end_ms"])/60000.0)]
		start.value=suggested;now.value=mini(10000000,ceili(suggested*1.35));update_fee.call()
	select.item_selected.connect(update);start.value_changed.connect(func(_value):update_fee.call());now.value_changed.connect(func(_value):update_fee.call());update.call(0)

func _mine(p:Dictionary)->void:
	ui._heading(ui.center,"Мои лоты и ставки","Предметы с выкупом или выигранной ставкой переходят к покупателю; золото ставки удерживается до расчёта или перебития.")
	var id=str(p.get("id",""))
	var active:Array=[]
	for l in _catalog():
		if str(l.get("seller_id",""))==id or str(l.get("bidder_id",""))==id:active.append(l)
	_pager(ui.center,active.size())
	if active.is_empty():ui._text(ui.center,"Нет ваших активных лотов и ставок.",18,MUTED)
	for l in active.slice(page*PAGE_SIZE,mini(active.size(),(page+1)*PAGE_SIZE)):_listing(ui.center,l,p)
	_pager(ui.center,active.size())

func _history(p:Dictionary)->void:
	var head=ui._h(ui.center,8)
	ui._text(head,"Журнал реальных сделок",24,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var filter=CheckButton.new()
	filter.text="Только мои"
	filter.button_pressed=mine_history
	filter.toggled.connect(func(on):mine_history=on;page=0;ui._render_center())
	head.add_child(filter)
	var entries=Auction.history(ui.game,str(p.get("id","")) if mine_history else "",100)
	_pager(ui.center,entries.size())
	for e in entries.slice(page*PAGE_SIZE,mini(entries.size(),(page+1)*PAGE_SIZE)):
		var card=ui._panel(ui.center,PANEL,EDGE,3)
		var row=ui._h(card,7)
		ui._item_icon(row,{"slot":e.get("slot","weapon"),"rarity":e.get("rarity",0)},35)
		var v=ui._v(row,3)
		v.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(v,str(e.get("item_name","Предмет")),18,ui._rarity_color(int(e.get("rarity",0))),true)
		var status={"sold":"Продано","cancelled":"Снято","unsold":"Не продано","expired":"Не продано"}.get(str(e.get("status","")),str(e.get("status","")))
		ui._text(v,"%s · %s → %s · %s" % [status,e.get("seller_nick","?"),e.get("buyer_nick","—"),ui._short_time(float(e.get("time",0)))],14,MUTED,true)
		ui._text(row,"%s зол." % ui._fmt(e.get("price",0)),18,GOLD)
	if entries.is_empty():ui._text(ui.center,"Записей пока нет.",17,MUTED)
	_pager(ui.center,entries.size())
