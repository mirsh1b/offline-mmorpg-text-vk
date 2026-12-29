extends RefCounted

const GOLD=Color("d8ac69")
const TEAL=Color("69bfc4")
const IVORY=Color("e6e0d0")
const MUTED=Color("9baab5")
const GREEN=Color("9cd09b")
const RED=Color("d77772")
const EDGE=Color("485751")
const PANEL=Color("1b2932")
const PAGE_SIZE=10
const EquipmentComparison=preload("res://scripts/equipment_comparison.gd")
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
var affordability_filter=0
var page=0
var mine_history=true
var detailed_item_id=""
var comparison_lot_id=""
var properties_lot_id=""
# Keep unsubmitted presentation inputs independent of the applied catalog.
# Live world refreshes may rebuild every control while a draft is open.
var _buy_draft:Dictionary={}
# Physical item ID and entered terms, never array index. A live refresh must
# not silently replace a chosen item or the seller's explicitly entered price.
var _sell_draft:Dictionary={}
var _sell_actor_id:String=""

func render(owner)->void:
	ui=owner
	Auction=load("res://scripts/auction.gd")
	if Auction==null:return
	ui._scene_banner("shop","Аукционный дом","Торги между жителями мира. Ставки и выкуп только за игровое золото.",82)
	var p=ui._actor()
	var wallet=_auction_panel(ui.center,GOLD,8)
	var header=ui._h(wallet,8)
	ui._text(header,"Ваш кошелёк: %s зол." % ui._fmt(p.get("gold",0)),22,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var pending=ui.game.get("auction_state")
	var owed=0
	if pending is Dictionary:owed=int(pending.get("pending_gold",{}).get(str(p.get("id","")),0))
	if owed>0:
		var room:int=maxi(0,ui.Economy.MAX_BALANCE-int(p.get("gold",0)))
		var claimable:int=mini(owed,room)
		ui._text(header,"Ожидает %s зол."%ui._fmt(owed),15,MUTED)
		var claim:Button=ui._timed_button("auction_claim_pending",header,"Забрать %s зол."%ui._fmt(claimable),func():ui._action("auction_claim_pending"),170,39,GREEN)
		_set_market_button(claim,"auction_claim_pending",claimable>0 and _available(),"" if claimable>0 else "Освободите место в кошельке.")
	ui._text(header,"Снимок "+ui._short_time(float(ui.game.time_min)),14,MUTED)
	ui._button(header,"Обновить",ui._render_center,122,39)
	var nav=_auction_panel(ui.center,EDGE,5)
	var tabs=ui._h(nav,5)
	for pair in [["buy","Торговые лоты"],["sell","Выставить предмет"],["mine","Мои лоты и ставки"],["history","История сделок"]]:
		var b=ui._button(tabs,pair[1],func():section=pair[0];page=0;ui._render_center(),0,44)
		b.toggle_mode=true
		b.set_pressed_no_signal(section==pair[0])
		b.add_theme_stylebox_override("pressed",ui._flat_box(Color("283940"),GOLD,8,4,true))
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	match section:
		"buy":_buy(p)
		"sell":_sell(p)
		"mine":_mine(p)
		"history":_history(p)

func _auction_panel(parent:Control,accent:Color,pad:int)->PanelContainer:
	var card=PanelContainer.new()
	var style=ui._flat_box(Color("17222d").lerp(accent,.035),accent.darkened(.40),pad,pad)
	style.border_width_left=3
	card.add_theme_stylebox_override("panel",style);parent.add_child(card)
	return card

func _lot_header(parent:Control)->void:
	var card=_auction_panel(parent,EDGE,5)
	var row=ui._h(card,10)
	ui._text(row,"ПРЕДМЕТ · ПРОДАВЕЦ · СРОК",15,MUTED).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var price=ui._text(row,"ЦЕНА И УСЛОВИЯ СДЕЛКИ",15,GOLD);price.custom_minimum_size.x=420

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

func _applied_buy_filters()->Dictionary:
	return {"query":query,"rarity":rarity_filter,"slot":slot_filter,"sort":sort_mode,
		"min_level":min_level,"max_level":max_level,"set":set_filter,
		"compatible":equippable_only,"afford":affordability_filter}

func _remember_buy_draft(key:String,value:Variant,status:Label)->void:
	if not status.is_inside_tree():return
	var applied:Dictionary=_applied_buy_filters()
	if value==applied.get(key):_buy_draft.erase(key)
	else:_buy_draft[key]=value
	status.text=_buy_draft_caption()
	status.add_theme_color_override("font_color",GOLD if not _buy_draft.is_empty() else MUTED)

func _buy_draft_caption()->String:
	return "Изменения не применены. Нажмите «Применить фильтры» или «Найти»." if not _buy_draft.is_empty() else "Поиск, сортировка и фильтры применяются вместе."

func _own_purchase(p:Dictionary,record:Dictionary)->bool:
	return record.get("status","")=="sold" and str(record.get("buyer_id",""))==str(p.get("id","")) and not str(record.get("item_id","")).is_empty()

func _purchase_custody(p:Dictionary,item_id:String)->String:
	if not ui.workshop_ui._owned_bag_item(p,item_id).is_empty():return "bag"
	for worn in p.get("equipment",{}).values():
		if str(worn.get("id",""))==item_id:return "worn"
	return "absent"

func _purchase_link(parent:Control,item_id:String,source:String)->void:
	var button=ui._button(parent,"Найти в сумке",func():
		if not ui.workshop_ui.open_owned_bag_item(item_id):ui._render_center()
	,174,36,TEAL)
	button.set_meta("market_purchase_route",item_id)
	button.set_meta("market_purchase_source",source)
	button.tooltip_text="Откроет точный предмет и его сравнение. Старые фильтры сумки сбросятся; сортировка сохранится."

# The most recent purchase is a real settled history record; never display
# an unconfirmed bid or reservation as a reward. Earlier purchases remain
# accessible in the durable history if their item is still in the bag.
func _latest_purchase(p:Dictionary)->void:
	for record in Auction.history(ui.game,str(p.get("id","")),100):
		if not _own_purchase(p,record):continue
		var id:String=str(record.get("item_id",""))
		if _purchase_custody(p,id)=="bag":
			var card=_auction_panel(ui.center,TEAL,5)
			var row=ui._h(card,9)
			ui._item_icon(row,ui.workshop_ui._owned_bag_item(p,id),42)
			var caption=ui._v(row,1);caption.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			ui._text(caption,"ПОСЛЕДНЯЯ ПОКУПКА · В СУМКЕ",13,TEAL)
			ui._text(caption,"%s · %s зол."%[str(record.get("item_name","Предмет")),ui._fmt(record.get("price",0))],18,IVORY,true)
			_purchase_link(row,id,"latest")
		return

func _buy(p:Dictionary)->void:
	_latest_purchase(p)
	var filter_panel=_auction_panel(ui.center,EDGE,7)
	var filter_body=ui._v(filter_panel,5)
	var draft:Dictionary=_applied_buy_filters()
	draft.merge(_buy_draft,true)
	var filters=ui._h(filter_body,6)
	var input=LineEdit.new()
	input.placeholder_text="Название предмета или продавца"
	input.text=draft["query"]
	input.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	input.custom_minimum_size.y=41
	input.set_meta("market_filter","query")
	filters.add_child(input)
	var rarity=OptionButton.new()
	rarity.add_item("Все редкости")
	for r in range(6):rarity.add_item(ui._rarity_name(r))
	rarity.select(int(draft["rarity"])+1)
	rarity.set_meta("market_filter","rarity")
	filters.add_child(rarity)
	var slot=OptionButton.new()
	var slots=[""]+ui.SLOT_KEYS
	slot.add_item("Все слоты")
	for k in ui.SLOT_KEYS:slot.add_item(str(ui.SLOT_NAMES[k]))
	slot.select(maxi(0,slots.find(draft["slot"])))
	slot.set_meta("market_filter","slot")
	filters.add_child(slot)
	var sort=OptionButton.new()
	for label in ["Скоро истекают","Цена лота (полная)","Редкие","Уровень","Новые","Минимум к списанию"]:sort.add_item(label)
	sort.select(int(draft["sort"]));sort.set_meta("market_filter","sort");filters.add_child(sort)
	var more=ui._h(filter_body,8)
	ui._text(more,"Уровень от",15,MUTED)
	var low=SpinBox.new();low.min_value=1;low.max_value=100;low.value=float(draft["min_level"]);low.custom_minimum_size.x=96;low.set_meta("market_filter","min_level");more.add_child(low)
	ui._text(more,"до",15,MUTED)
	var high=SpinBox.new();high.min_value=1;high.max_value=100;high.value=float(draft["max_level"]);high.custom_minimum_size.x=96;high.set_meta("market_filter","max_level");more.add_child(high)
	var sets=OptionButton.new()
	var set_values=["","any","none"]
	for label in ["Все предметы","Только комплекты","Без комплекта"]:sets.add_item(label)
	if ui.Economy!=null and ui.Economy.has_method("set_catalog"):
		for family in ui.Economy.set_catalog():
			var id=str(family.get("id",""))
			if id.is_empty() or id in set_values:continue
			set_values.append(id);sets.add_item(str(family.get("name","Комплект")))
	sets.select(maxi(0,set_values.find(draft["set"])))
	sets.set_meta("market_filter","set")
	more.add_child(sets)
	var compatibility=CheckButton.new()
	compatibility.text="Можно надеть"
	compatibility.button_pressed=bool(draft["compatible"])
	compatibility.tooltip_text="Показывать только лоты, которые герой может надеть прямо сейчас: уровень и совместимость класса."
	compatibility.set_meta("market_filter","compatible")
	more.add_child(compatibility)
	var money=ui._h(filter_body,8)
	ui._text(money,"Доступность по кошельку",15,MUTED)
	var afford=OptionButton.new()
	for label in ["Все лоты","Доступная ставка или выкуп","Доступна ставка","Доступен выкуп"]:afford.add_item(label)
	afford.select(int(draft["afford"]));afford.set_meta("market_filter","afford");money.add_child(afford)
	var money_note=ui._text(money,"С учётом уже удержанной вашей ставки. Ставка не гарантирует покупку.",14,MUTED,true);money_note.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var status:Label=ui._text(filter_body,_buy_draft_caption(),14,GOLD if not _buy_draft.is_empty() else MUTED,true)
	status.set_meta("market_filter_status",true)
	input.text_changed.connect(func(value):_remember_buy_draft("query",value,status))
	rarity.item_selected.connect(func(idx):_remember_buy_draft("rarity",idx-1,status))
	slot.item_selected.connect(func(idx):_remember_buy_draft("slot",slots[idx],status))
	sort.item_selected.connect(func(idx):_remember_buy_draft("sort",idx,status))
	low.value_changed.connect(func(value):_remember_buy_draft("min_level",int(value),status))
	high.value_changed.connect(func(value):_remember_buy_draft("max_level",int(value),status))
	sets.item_selected.connect(func(idx):_remember_buy_draft("set",set_values[idx],status))
	compatibility.toggled.connect(func(pressed):_remember_buy_draft("compatible",pressed,status))
	afford.item_selected.connect(func(idx):_remember_buy_draft("afford",idx,status))
	# Both entry points commit the exact same complete filter state. SpinBox
	# applies a pending typed value before its normalized bounds are read.
	var apply_filters=func():
		low.apply();high.apply()
		query=input.text.strip_edges();rarity_filter=rarity.selected-1;slot_filter=slots[slot.selected];sort_mode=sort.selected
		min_level=mini(int(low.value),int(high.value));max_level=maxi(int(low.value),int(high.value))
		set_filter=set_values[sets.selected];equippable_only=compatibility.button_pressed;affordability_filter=afford.selected
		_buy_draft.clear();page=0;ui._render_center()
	input.text_submitted.connect(func(_value):apply_filters.call())
	var find:Button=ui._button(filters,"Найти",apply_filters,90,41)
	find.tooltip_text="Применить поиск, сортировку и все фильтры"
	ui._button(money,"Применить фильтры",apply_filters,180,37,TEAL)
	ui._button(money,"Сбросить фильтры",_reset_buy_filters,145,37,TEAL)
	var listings:Array=[]
	var catalog:Array=_catalog()
	var terms:Dictionary={}
	if (affordability_filter!=0 or sort_mode==5) and Auction.has_method("catalog_terms"):
		terms=Auction.catalog_terms(ui.game,p)
	for l in catalog:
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
		if affordability_filter!=0 or sort_mode==5:
			var lot_id:String=str(l.get("id",""))
			if not terms.has(lot_id):terms[lot_id]=Auction.lot_terms(ui.game,p,lot_id)
			var quote:Dictionary=terms[lot_id]
			if not _matches_affordability(quote,affordability_filter):continue
		listings.append(l)
	listings.sort_custom(func(a,b):
		var av:float=float(a.get("remaining",0));var bv:float=float(b.get("remaining",0))
		match sort_mode:
			1:av=float(a.get("buy_now",0) if a.get("buy_now",0)>0 else a.get("next_bid",0));bv=float(b.get("buy_now",0) if b.get("buy_now",0)>0 else b.get("next_bid",0))
			2:av=-float(ui._rarity(a.get("item",{})));bv=-float(ui._rarity(b.get("item",{})))
			3:av=-float(a.get("item",{}).get("level",1));bv=-float(b.get("item",{}).get("level",1))
			4:av=-float(a.get("created_at",0));bv=-float(b.get("created_at",0))
			5:av=_payable_sort_value(terms.get(str(a.get("id","")),{}),affordability_filter);bv=_payable_sort_value(terms.get(str(b.get("id","")),{}),affordability_filter)
		if av!=bv:return av<bv
		return str(a.get("id",""))<str(b.get("id",""))
	)
	if listings.is_empty():
		var empty=_auction_panel(ui.center,TEAL,12);var empty_row=ui._h(empty,12)
		var message=ui._v(empty_row,3);message.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(message,"Совпадений нет" if not catalog.is_empty() else "Пока нет лотов",21,IVORY)
		ui._text(message,"Попробуйте другой запрос. В полном каталоге лотов: %d."%catalog.size() if not catalog.is_empty() else "Новые лоты появятся, когда жители мира выставят предметы на торги.",16,MUTED,true)
		return
	if listings.size()>PAGE_SIZE:
		_pager(ui.center,listings.size())
	else:
		page=0
		var results_row=ui._h(ui.center,12)
		ui._text(results_row,"ЛОТЫ · %d"%listings.size(),17,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_lot_header(ui.center)
	for l in listings.slice(page*PAGE_SIZE,mini(listings.size(),(page+1)*PAGE_SIZE)):_listing(ui.center,l,p)
	if listings.size()>PAGE_SIZE:_pager(ui.center,listings.size())

func _reset_buy_filters()->void:
	# Presentation state only. Keep the chosen sort, do not fetch or transact.
	query="";rarity_filter=-1;slot_filter="";min_level=1;max_level=100
	set_filter="";equippable_only=false;affordability_filter=0;page=0
	_buy_draft.clear()
	ui._render_center()

func _matches_affordability(quote:Dictionary,mode:int)->bool:
	match mode:
		1:return bool(quote.get("can_bid",false)) or bool(quote.get("can_buy",false))
		2:return bool(quote.get("can_bid",false))
		3:return bool(quote.get("can_buy",false))
	return true

func _payable_sort_value(quote:Dictionary,mode:int=0)->float:
	var value:float=INF
	if mode!=3 and bool(quote.get("can_bid",false)):
		value=float(maxi(0,int(quote["bid_min"])-int(quote.get("bid_credit",0))))
	if mode!=2 and bool(quote.get("can_buy",false)):
		value=minf(value,float(quote["buy_debit"]))
	return value

func _insight_text(item:Dictionary)->String:
	if not Auction.has_method("market_insights"):return "Базовая оценка: %s зол." % ui._fmt(Auction.estimate_price(item,ui.game))
	var data=Auction.market_insights(ui.game,item)
	var comparison:String=str(data.get("comparison_label",""))
	var basis:String=" · "+comparison if not comparison.is_empty() else ""
	if int(data.get("count",0))<=0:return "Базовая оценка: %s зол. · нет сопоставимых продаж%s" % [ui._fmt(data.get("estimate",0)),basis]
	var factual: String = "Сопоставимая выборка: %d сделок за %d д.%s · медиана %s · диапазон %s–%s · последний учтённый образец %s зол." % [data.get("count",0),data.get("sample_days",7),basis,ui._fmt(data.get("median",0)),ui._fmt(data.get("low",0)),ui._fmt(data.get("high",0)),ui._fmt(data.get("last_price",0))]
	return factual+"\n%s: %s зол. (не гарантированная цена)." % ["Ориентир с учётом продаж" if data.get("estimate_uses_sales",false) else "Базовый ориентир: одной продажи недостаточно",ui._fmt(data.get("estimate",0))]

func _observations_text(item_id:String)->String:
	if not ui.game.has_method("market_observation"):return "Фактические данные недоступны."
	var data:Dictionary=ui.game.market_observation(item_id)
	if not data.get("ok",false):return str(data.get("error","Наблюдений нет."))
	var prices:Dictionary=data["completed_prices"]
	var asks:Dictionary=data["ask_prices"]
	var sold:String="%d сделок; нет сопоставимой выборки" % int(data["sale_count"])
	if int(prices["count"])>0:
		var median:float=float(prices["median"])
		var median_text:String=ui._fmt(int(median))+(",5" if median-float(int(median))>0.0 else "")
		sold="%d фактических сделок; в сопоставимой выборке %d, медиана %s, %s–%s зол.; последний учтённый образец %s." % [data["sale_count"],prices["count"],median_text,ui._fmt(prices["low"]),ui._fmt(prices["high"]),ui._fmt(prices["last_price"])]
		if int(data["sample_excluded"])>0:sold+=" Без повторного учёта в оценке: %d." % data["sample_excluded"]
	var actual_sales:Array=data.get("sold",[])
	if not actual_sales.is_empty():
		var actual:Dictionary=actual_sales.back()
		sold+=" Последняя фактическая продажа: %s зол. · %s."%[ui._fmt(actual.get("price",0)),ui._time_string(float(ui._calendar())+float(actual.get("time",0))-float(ui.game.time_min))]
	var comparison:String=str(data.get("comparison_label",""))
	if not comparison.is_empty():sold="%s.\n%s"%[comparison,sold]
	if int(data.get("unknown_affinity_sales",0))>0:sold+=" Сделки с неизвестной специализацией оружия вне сравнения: %d."%int(data["unknown_affinity_sales"])
	if str(data.get("price_status",""))=="unknown_weapon_affinity":sold+=" Специализация этого оружия неизвестна: сопоставимая оценка недоступна."
	var open:String="%d активных лотов; выкуп указан у %d" % [data["active_asks"].size(),asks["buy_now"]["count"]]
	if int(asks["buy_now"]["count"])>0:open+=" (%s–%s зол.)" % [ui._fmt(asks["buy_now"]["low"]),ui._fmt(asks["buy_now"]["high"])]
	var coverage:String="Только доступная история (до 7 игровых суток; %d строк)." % data["observed"]["history_rows"]
	if data["observed"]["possibly_truncated"]:coverage+=" Старые записи могли быть вытеснены."
	return "%s\n%s. Это заявки, не цены завершённых продаж.\n%s" % [sold,open,coverage]

func _toggle_observations(item_id:String)->void:
	detailed_item_id="" if detailed_item_id==item_id else item_id
	ui._render_center()

func _set_market_button(button:Button, method:String, allowed:bool, reason:String="")->void:
	# Timing refresh must not accidentally re-enable an unavailable amount.
	button.set_meta("timing_base_disabled",not allowed)
	button.set_meta("timing_base_tooltip",reason)
	button.disabled=not allowed or ui._timing_blocked(method)
	button.tooltip_text=reason

func _commit_lot(method:String,id:String,shown:Dictionary,amount:int=0)->void:
	var current:Dictionary=Auction.lot_terms(ui.game,ui._actor(),id)
	# Do not replace the viewed lot, price or escrow credit between a
	# mouse click and a changing market. The normal Game API settles it.
	var same:bool=not current.is_empty() and not shown.is_empty() and current.get("terms")==shown.get("terms")
	var allowed:bool=false
	match method:
		"auction_bid":allowed=current.get("can_bid",false) and amount>=int(current.get("bid_min",0)) and amount<=int(current.get("bid_max",0))
		"auction_buy":allowed=current.get("can_buy",false)
		"auction_cancel":allowed=current.get("can_cancel",false)
	if not same or not allowed or not _available():
		ui._show_notice("Лот, цена или доступность изменились. Проверьте обновлённые условия.");ui._render_center();return
	ui._action(method,[id,amount] if method=="auction_bid" else [id])

func _comparison_color(change:float)->Color:
	return GREEN if change>0 else RED if change<0 else MUTED

func _equipment_comparison(parent:Control,p:Dictionary,item:Dictionary,lot_id:String)->void:
	var projection:Dictionary=EquipmentComparison.replacement(p,item)
	if projection.is_empty():return
	var row=ui._h(parent,6)
	row.set_meta("market_comparison_lot",lot_id)
	var gs:int=projection["gs_delta"];var power:int=projection["power_delta"]
	var caption=ui._text(row,"Если надеть:",14,MUTED)
	caption.tooltip_text="Сравнение с текущим слотом. ГС — оценка вещей; мощь — приблизительная боевая оценка, не гарантия победы."
	ui._text(row,"ГС %+d"%gs,15,_comparison_color(gs)).set_meta("market_gs_delta",gs)
	ui._text(row,"Мощь %+d"%power,15,_comparison_color(power)).set_meta("market_power_delta",power)
	var expand=ui._button(row,"Скрыть сравнение" if comparison_lot_id==lot_id else "Сравнить",func():
		comparison_lot_id="" if comparison_lot_id==lot_id else lot_id
		ui._render_center(true)
	,0,29,TEAL)
	expand.set_meta("market_compare_lot",lot_id)
	if comparison_lot_id!=lot_id:return
	var current:Dictionary=projection["current"]
	var current_name:String=str(current.get("name","Пустой слот"))
	if not current.is_empty():current_name+=" · ур. %d · +%d"%[int(current.get("level",1)),int(current.get("upgrade",0))]
	ui._text(parent,"Надето: %s → этот лот · ГС %s → %s · мощь %s → %s"%[current_name,ui._fmt(projection["gs_before"]),ui._fmt(projection["gs_after"]),ui._fmt(projection["power_before"]),ui._fmt(projection["power_after"])],14,IVORY,true)
	var delta:Dictionary=projection["delta"]
	var details:PackedStringArray=[]
	for key in delta:
		var value:float=delta[key]
		var formatted:String=ui._stat_value(key,value)
		if value>0 and not formatted.begins_with("+"):formatted="+"+formatted
		details.append(ui._stat_name(key)+" "+formatted)
	var stats=ui._text(parent,"Боевые характеристики: "+("без изменений" if details.is_empty() else " · ".join(details)),14,MUTED,true)
	stats.set_meta("market_comparison_stats",lot_id)
	stats.tooltip_text="Учтены класс героя, бонусы комплекта и боевые ограничения. Покупка не надевает предмет автоматически."

# Absolute owned/escrow item properties are useful even when a hero cannot
# wear the item yet. They are distinct from the legal replacement projection,
# auction asking price, and completed market observations.
func _lot_properties(parent:Control,p:Dictionary,item:Dictionary,id:String,own:bool)->void:
	var card=_auction_panel(parent,ui._rarity_color(ui._rarity(item)),5)
	card.set_meta("market_item_properties",id)
	var body=ui._v(card,3)
	var row=ui._h(body,6)
	ui._text(row,"Суммарные свойства предмета · ГС "+ui._fmt(ui.Economy.gear_item_score(item)),16,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var rejection:String=ui._equip_error(p,item)
	var status:String="Подходит по классу и уровню" if rejection.is_empty() else rejection
	if rejection.is_empty():status+=" · в лоте" if own else " · после покупки"
	var eligibility=ui._text(body,status,14,GREEN if rejection.is_empty() else RED,true)
	eligibility.set_meta("market_property_eligibility",id)
	if str(item.get("slot",""))=="weapon":
		ui._text(body,"Специализация: "+str(Auction.comparison_label(item)),14,TEAL,true)
	var grid=GridContainer.new();grid.columns=3;grid.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	grid.add_theme_constant_override("h_separation",5);grid.add_theme_constant_override("v_separation",3);body.add_child(grid)
	for key in ui.Economy.STAT_KEYS:
		if not item.get("stats",{}).has(key):continue
		var chip=ui._panel(grid,Color("172731"),Color("35454e"),3);chip.custom_minimum_size.x=194
		var cell=ui._h(chip,6)
		ui._text(cell,ui._stat_name(str(key))+":",14,MUTED,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var value=ui._text(cell,ui._stat_value(str(key),item["stats"][key]),14,IVORY)
		value.set_meta("market_property_stat",str(key))
	var affix:Dictionary=item.get("special_affix",{}) if item.get("special_affix",{}) is Dictionary else {}
	if not affix.is_empty():
		ui._text(body,"Особый аффикс (учтён): %s · %s %s"%[str(affix.get("name","")),ui._stat_name(str(affix.get("stat",""))),ui._stat_value(str(affix.get("stat","")),affix.get("bonus",0))],14,GOLD,true)
	if not str(item.get("set_id","" )).is_empty():ui._text(body,"Комплект: "+str(item.get("set_name",item.get("set_id",""))),14,GOLD,true)
	var details:String="Продажа в лавку: %s зол. (не цена аукциона)"%ui._fmt(item.get("sell_price",0))
	if not str(item.get("source","" )).is_empty():details+=" · источник: "+str(item["source"])
	ui._text(body,details,14,MUTED,true)

func _listing(parent:Control,l:Dictionary,p:Dictionary)->void:
	var item=l.get("item",{});var id=str(l.get("id",""));var player_id=str(p.get("id",""))
	var own=str(l.get("seller_id",""))==player_id
	var high=str(l.get("bidder_id",""))==player_id
	var r=ui._rarity(item)
	var card=_auction_panel(parent,ui._rarity_color(r),7)
	card.set_meta("commerce_auction_lot",id)
	var row=ui._h(card,10)
	var icon=ui._item_icon(row,item,64);icon.size_flags_vertical=Control.SIZE_SHRINK_BEGIN
	var desc=ui._v(row,1);desc.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var heading=ui._h(desc,6)
	var title=ui._text(heading,str(item.get("name","Предмет")),18,ui._rarity_color(r),true)
	title.tooltip_text=ui._item_details(item);title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var seller_id=str(l.get("seller_id",""))
	var seller=ui._button(heading,"Продавец: %s"%l.get("seller_nick","?"),func():ui._profile(seller_id),0,29,GOLD)
	seller.flat=true;seller.add_theme_font_size_override("font_size",14);seller.disabled=ui._find_actor(seller_id).is_empty()
	var meta=ui._h(desc,9)
	var slot:String=str(item.get("slot",""))
	var item_meta=ui._text(meta,"%s · ур. %d · %s · +%d · ГС %s · осталось %d мин." % [str(ui.SLOT_NAMES.get(slot,slot)),item.get("level",1),ui._rarity_name(r),item.get("upgrade",0),ui._fmt(ui.Economy.gear_item_score(item)),ceili(float(l.get("remaining",0)))],14,MUTED,true)
	item_meta.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	item_meta.set_meta("market_item_summary",id)
	var rejection=ui._equip_error(p,item)
	if not rejection.is_empty():
		var unmet:String=" · требуется ур. %d, у героя %d"%[int(item.get("level",1)),int(p.get("level",1))] if int(item.get("level",1))>int(p.get("level",1)) else ""
		var warning=ui._text(desc,"Нельзя надеть: "+(rejection.trim_suffix(".") if not unmet.is_empty() else rejection)+unmet,14,RED,true)
		warning.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		warning.set_meta("commerce_auction_rejection_caption",true)
		warning.tooltip_text="Торговля предметом не ограничена."
	elif not own:
		_equipment_comparison(desc,p,item,id)
	ui._text(desc,_insight_text(item),14,TEAL,true)
	var extra=ui._h(desc,4)
	var property_button=ui._button(extra,"Скрыть свойства" if properties_lot_id==id else "Свойства",func():
		properties_lot_id="" if properties_lot_id==id else id
		ui._render_center(true),0,29,TEAL)
	property_button.set_meta("market_item_properties_lot",id)
	if ui.game.has_method("market_observation"):
		var item_id:String=str(item.get("id",""))
		ui._button(extra,"Скрыть факты" if detailed_item_id==item_id else "Факты рынка",func():_toggle_observations(item_id),100,29,TEAL)
		if not own and ui.game.has_method("contextual_dialogue_preview") and ui.game.activity_scheduler_enabled():
			var request:Dictionary={"target":seller_id,"intent":"ask_lot","source":id,"scope":"direct","expected":{}}
			var ask=ui._timed_button("chat_reply",extra,"Спросить продавца",func():
				if not request["expected"].is_empty():ui._action("contextual_dialogue",[seller_id,"ask_lot",id,"direct",request["expected"]])
			,128,29,TEAL)
			ask.set_meta("contextual_dialogue",request)
			ui._timing_control_refresh(ask)
		if detailed_item_id==item_id:ui._text(desc,_observations_text(item_id),14,MUTED,true)
	if properties_lot_id==id:_lot_properties(desc,p,item,id,own)
	var divider=ColorRect.new();divider.color=Color("3a4b53");divider.custom_minimum_size.x=1;divider.mouse_filter=Control.MOUSE_FILTER_IGNORE;row.add_child(divider)
	var controls=ui._v(row,3);controls.custom_minimum_size.x=420
	controls.set_meta("commerce_auction_price_column",true)
	var bid:int=int(l.get("highest_bid",0));var current:int=int(l.get("start_price",1)) if bid<=0 else bid;var buy_now:int=int(l.get("buy_now",0))
	var shown:Dictionary=Auction.lot_terms(ui.game,p,id)
	var bidder="Ваша ставка" if high else str(l.get("bidder_nick",""))
	var current_text="%s: %s зол." % ["Старт" if bid==0 else "Ставка",ui._fmt(current)]
	if not bidder.is_empty():current_text+=" · "+bidder
	ui._text(controls,current_text,17,GOLD,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if own:
		if bid==0:
			var cancel:Button=ui._timed_button("auction_cancel",controls,"Снять лот",func():_commit_lot("auction_cancel",id,shown),0,32,RED)
			_set_market_button(cancel,"auction_cancel",_available() and shown.get("can_cancel",false),str(shown.get("reason","")))
		else:ui._text(controls,"Есть ставка: лот нельзя снять.",15,MUTED,true)
		return
	var reason:String=str(shown.get("reason","Лот недоступен."))
	var lowest:float=_payable_sort_value(shown)
	if is_finite(lowest):
		ui._text(controls,"Минимум к списанию сейчас: %s зол."%ui._fmt(int(lowest)),14,TEAL,true)
	if shown.get("can_bid",false):
		var actions=ui._h(controls,4)
		var amount=SpinBox.new();amount.min_value=shown["bid_min"];amount.max_value=shown["bid_max"];amount.step=1;amount.rounded=true;amount.value=amount.min_value;amount.custom_minimum_size=Vector2(112,31);actions.add_child(amount)
		var credit:int=int(shown.get("bid_credit",0))
		var b:Button=ui._timed_button("auction_bid",actions,"Ставка",func():_commit_lot("auction_bid",id,shown,int(amount.value)),0,32,GREEN)
		b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var update=func():
			b.text=("Повысить · " if credit>0 else "Ставка · ")+ui._fmt(int(amount.value)-credit)
			_set_market_button(b,"auction_bid",_available() and int(amount.value)>=int(shown["bid_min"]) and int(amount.value)<=int(shown["bid_max"]),"Ставка всего %s, списание сейчас %s зол."%[ui._fmt(int(amount.value)),ui._fmt(int(amount.value)-credit)])
		amount.value_changed.connect(func(_value):update.call());update.call()
	else:
		var denied:String="Ставка недоступна."
		if shown.has("bid_min"):denied+=" Следующая: %s зол.; с учётом залога нужно %s."%[ui._fmt(shown["bid_min"]),ui._fmt(maxi(0,int(shown["bid_min"])-int(shown.get("bid_credit",0))))]
		var denial=ui._text(controls,denied,14,MUTED,true)
		denial.custom_minimum_size.x=320
		denial.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		denial.set_meta("commerce_auction_denied_caption",true)
	if buy_now>0:
		var label:String="Выкупить: %s зол."%ui._fmt(buy_now)
		if shown.get("bid_credit",0)>0:label+=" · доплата "+ui._fmt(shown.get("buy_debit",buy_now))
		var buy:Button=ui._timed_button("auction_buy",controls,label,func():_commit_lot("auction_buy",id,shown),0,32,GOLD);buy.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_set_market_button(buy,"auction_buy",_available() and shown.get("can_buy",false),(reason if not reason.is_empty() else "Недоступен выкуп по текущим условиям.") if not shown.get("can_buy",false) else "Цена %s, списание сейчас %s зол."%[ui._fmt(buy_now),ui._fmt(shown.get("buy_debit",buy_now))])
	if not shown.get("can_bid",false) and not shown.get("can_buy",false):
		var unavailable=ui._text(controls,reason,14,RED,true)
		unavailable.custom_minimum_size.x=320
		unavailable.size_flags_horizontal=Control.SIZE_EXPAND_FILL

func _sell(p:Dictionary)->void:
	ui._heading(ui.center,"Выставить предмет","Лот принадлежит вам до продажи, но предмет резервируется на аукционе. Комиссии: 2% при выставлении (минимум 1), 5% при сделке.")
	if _sell_actor_id!=str(p.get("id","")):
		_sell_actor_id=str(p.get("id",""));_sell_draft.clear()
	var loot:Array=p.get("inventory",[]).duplicate()
	if loot.is_empty():
		ui._text(ui.center,"В инвентаре нет свободных предметов для продажи. Добывайте предметы в боях или открывайте паки.",18,MUTED,true)
		ui._button(ui.center,"Открыть инвентарь",func():ui._go("inventory"),205,40)
		return
	var split=ui._h(ui.center,10)
	var item_card=ui._panel(split,PANEL,EDGE,8);item_card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var item_view=ui._v(item_card,6)
	ui._text(item_view,"Предмет и реальная оценка",23,GOLD)
	var select=OptionButton.new()
	select.set_meta("market_sell_field","item")
	var ids:Array=[]
	for it in loot:
		ids.append(str(it.get("id","")))
		select.add_item("%s · ур. %d · %s · +%d · ГС %s" % [it.get("name","Предмет"),it.get("level",1),ui._rarity_name(ui._rarity(it)),it.get("upgrade",0),ui._fmt(ui.Economy.gear_item_score(it))])
	# A stale chosen physical item must be visible as unavailable, never be
	# replaced by a new first item merely because the bag changed order.
	var stale:bool=not _sell_draft.is_empty() and not ids.has(str(_sell_draft.get("item_id","")))
	if stale:select.add_item("Выбранный предмет больше не в сумке")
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
	var start=SpinBox.new();start.min_value=1;start.max_value=10000000;start.custom_minimum_size=Vector2(150,34);start.set_meta("market_sell_field","start");start_row.add_child(start)
	var buy_row=ui._h(v,7);ui._text(buy_row,"Выкуп (0 = только ставки)",16,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var now=SpinBox.new();now.min_value=0;now.max_value=10000000;now.custom_minimum_size=Vector2(150,34);now.set_meta("market_sell_field","buy_now");buy_row.add_child(now)
	var dur_row=ui._h(v,7);ui._text(dur_row,"Длительность, мин.",16,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var dur=SpinBox.new();dur.min_value=60;dur.max_value=1440;dur.step=30;dur.value=180;dur.custom_minimum_size=Vector2(150,34);dur.set_meta("market_sell_field","duration");dur_row.add_child(dur)
	var fee=ui._text(v,"",16,MUTED,true)
	var list=ui._timed_button("auction_list",v,"Выставить на аукцион",func():
		var id:String=str(_sell_draft.get("item_id",""))
		var quote:Dictionary=Auction.listing_terms(ui.game,ui._actor(),id,int(start.value),int(now.value),int(dur.value))
		if not quote.get("allowed",false) or not _available():
			ui._show_notice(str(quote.get("reason","Предмет или условия изменились.")));ui._render_center();return
		ui._action("auction_list",[id,int(start.value),int(now.value),int(dur.value)])
	,0,43,GREEN)
	var update_fee=func():
		# Store entered values even when the quote is currently invalid. Only
		# the real backend's live quote can enable the final listing action.
		_sell_draft["start"]=int(start.value);_sell_draft["buy_now"]=int(now.value);_sell_draft["duration"]=int(dur.value)
		var id:String=str(_sell_draft.get("item_id",""))
		var quote:Dictionary=Auction.listing_terms(ui.game,ui._actor(),id,int(start.value),int(now.value),int(dur.value))
		fee.text="Комиссия выставления: %s зол. (не возвращается)." % ui._fmt(quote.get("fee",0))
		if int(now.value)>0:
			fee.text+="\nПри выкупе: %s − %s (комиссия сделки) = %s зол. до учёта уже уплаченного сбора."%[ui._fmt(int(now.value)),ui._fmt(quote.get("buy_fee",0)),ui._fmt(quote.get("buy_net",0))]
		if not quote.get("allowed",false):fee.text+="\n"+str(quote.get("reason","Условия недоступны."))
		_set_market_button(list,"auction_list",_available() and quote.get("allowed",false),str(quote.get("reason","")))
	var update=func(index:int,restore:bool=false):
		if index<0 or index>=loot.size():
			item_art.texture=null;name.text="Предмет больше не доступен";name.add_theme_color_override("font_color",RED)
			estimate.text="Выберите другую вещь в сумке.";details.text="";facts.text=""
			start.set_value_no_signal(int(_sell_draft.get("start",1)))
			now.set_value_no_signal(int(_sell_draft.get("buy_now",0)))
			dur.set_value_no_signal(int(_sell_draft.get("duration",180)))
			update_fee.call();return
		var item=loot[index]
		_sell_draft["item_id"]=str(item.get("id",""))
		var suggested=maxi(1,int(Auction.estimate_price(item,ui.game)))
		item_art.texture=ui.Art.icon(item,ui.RARITY[ui._rarity(item)],160) if ui.Art!=null else null
		name.text=str(item.get("name","Предмет"));name.add_theme_color_override("font_color",ui._rarity_color(ui._rarity(item)))
		estimate.text=_insight_text(item);details.text=ui._item_details(item)
		facts.text=_observations_text(str(item.get("id",""))) if ui.game.has_method("market_observation") else ""
		if ui.game.has_method("item_provenance"):
			var origin:Dictionary=ui.game.item_provenance(str(item.get("id","")))
			if origin.get("status")=="confirmed_acquisition":facts.text+="\nПолучен: %s · %s." % [origin["item"].get("source",""),ui._short_time(float(origin["end_ms"])/60000.0)]
		start.set_value_no_signal(int(_sell_draft.get("start",suggested)) if restore else suggested)
		now.set_value_no_signal(int(_sell_draft.get("buy_now",mini(10000000,ceili(suggested*1.35)))) if restore else mini(10000000,ceili(suggested*1.35)))
		dur.set_value_no_signal(int(_sell_draft.get("duration",180)))
		update_fee.call()
	select.item_selected.connect(func(index):update.call(index,false))
	start.value_changed.connect(func(_value):update_fee.call());now.value_changed.connect(func(_value):update_fee.call());dur.value_changed.connect(func(_value):update_fee.call())
	var selected_index:int=ids.find(str(_sell_draft.get("item_id","")))
	if stale:selected_index=loot.size();select.set_item_disabled(selected_index,true)
	elif selected_index<0:selected_index=0
	select.select(selected_index)
	update.call(selected_index,not _sell_draft.is_empty())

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
		ui._item_icon(row,{"slot":e.get("slot","weapon"),"rarity":e.get("rarity",0),"name":e.get("item_name","Предмет")},45)
		var v=ui._v(row,3)
		v.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(v,str(e.get("item_name","Предмет")),18,ui._rarity_color(int(e.get("rarity",0))),true)
		var own_purchase:bool=_own_purchase(p,e)
		var status={"sold":"Куплено" if own_purchase else "Продано","cancelled":"Снято","unsold":"Не продано","expired":"Не продано"}.get(str(e.get("status","")),str(e.get("status","")))
		ui._text(v,"%s · %s → %s · %s" % [status,e.get("seller_nick","?"),e.get("buyer_nick","—"),ui._short_time(float(e.get("time",0)))],14,MUTED,true)
		if own_purchase:
			var id:String=str(e.get("item_id",""))
			var custody:String=_purchase_custody(p,id)
			var location=ui._text(row,{"bag":"В сумке","worn":"Сейчас надето","absent":"Нет в сумке/экипировке"}[custody],14,TEAL if custody=="bag" else MUTED)
			location.size_flags_vertical=Control.SIZE_SHRINK_CENTER
			location.set_meta("market_purchase_custody",id)
			if custody=="bag":_purchase_link(row,id,"history")
		ui._text(row,"%s зол." % ui._fmt(e.get("price",0)),18,GOLD)
	if entries.is_empty():ui._text(ui.center,"Записей пока нет.",17,MUTED)
	_pager(ui.center,entries.size())
