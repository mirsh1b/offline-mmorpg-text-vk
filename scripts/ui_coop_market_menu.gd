extends RefCounted
## Guest auction presentation. Public lots/prices are the host's live
## projection; own wallet/bag/history remain the exact confirmed hero's.
## No local Auction calls, inferred market prices, or counterparty assets.
const PAGE_SIZE:=7
const MAX_LOTS:=1200
const QUOTE_MAX_AGE_MS:=60000
var ui
var menu
var economy_menu
var body:VBoxContainer
var state_label:Label
var claim_button:Button
var scroll:ScrollContainer
var rows:VBoxContainer
var section:String="lots"
var page:int=0
var rendered:Variant=null
var last_request:int=-10000
var entries:Array=[]
var bid_counts:Dictionary={}
var listing_item:String=""
var start_text:String=""
var buy_text:String="0"
var duration_text:String="180"
var form_start:LineEdit
var form_buy:LineEdit
var form_duration:LineEdit
var form_button:Button
var list_button_ids:Dictionary={}
var form_note:Label

func _init(owner,coop_menu,base)->void:
	ui=owner;menu=coop_menu;economy_menu=base
func _active()->bool:return economy_menu._active() and economy_menu.market_ui==self
func mount(parent:Control)->void:
	body=ui._v(parent,4)
	var head:HBoxContainer=ui._h(body,5)
	state_label=ui._text(head,"Ожидаем актуальный рынок хозяина…",16,menu.MUTED,true);state_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	claim_button=menu._button(head,"Получить выплату","guest_auction_claim",_claim,148,34,menu.GOLD)
	var tabs:HBoxContainer=ui._h(body,5)
	for pair in [["lots","Лоты"],["own","Мои лоты / ставки"],["list","Выставить предмет"],["history","Моя история"]]:
		var key:String=pair[0];var b:Button=menu._button(tabs,str(pair[1]),"guest_market_"+key,func():section=key;page=0;rendered=null;refresh(menu._status(),economy_menu._view(menu._status())),0,34,menu.TEAL)
		b.toggle_mode=true;b.set_meta("market_section",key)
		b.set_pressed_no_signal(section==key)
		body.set_meta("guest_market_tab_"+key,b)
	scroll=ScrollContainer.new();scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y=clampi(roundi(ui.get_viewport_rect().size.y*.36),230,450);body.add_child(scroll)
	rows=ui._v(scroll,5);rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL;rows.set_meta("guest_market_rows",true)

func _market(s:Dictionary)->Dictionary:
	var views:Variant=s.get("views",{});var m:Variant=views.get("market",{}) if views is Dictionary else {}
	if not m is Dictionary or m.get("actor_id")!=s.get("actor_id") or not m.get("lots") is Array or m.lots.size()>MAX_LOTS or not m.get("history") is Array or not m.get("pending_gold") is int:return {}
	for lot in m.lots:
		if not lot is Dictionary or not lot.get("id") is String or not lot.get("item") is Dictionary or lot["item"].has("id") or lot["item"].has("owner_id") or lot["item"].has("origin_owner") or lot["item"].has("origin_raw_id"):return {}
	return m
func _received(s:Dictionary)->int:
	var versions:Variant=s.get("view_revisions",{})
	return int(versions.get("market",-1)) if versions is Dictionary else -1
func _version(s:Dictionary)->int:
	if not s.get("economy_revision") is int or not s.get("market_revision") is int:return -2
	return int(s.economy_revision)+int(s.market_revision)
func _time(s:Dictionary,m:Dictionary)->int:
	var world:Variant=s.get("world",{})
	var actual:int=int(world.get("now_ms",-1)) if world is Dictionary else -1
	return maxi(actual,int(m.get("quote_world_ms",-1)))
func _fresh(s:Dictionary,m:Dictionary)->bool:
	return not m.is_empty() and not bool(s.get("pending_save",false)) and _version(s)>=0 and _received(s)==_version(s) and m.get("quote_world_ms") is int and m.quote_world_ms>=0 and _time(s,m)-m.quote_world_ms<=QUOTE_MAX_AGE_MS
func _legal_base(s:Dictionary,v:Dictionary,m:Dictionary,action:String)->bool:
	return _active() and s.get("mode")=="guest" and bool(s.get("connected",false)) and economy_menu._fresh(s,v) and not economy_menu._busy(s) and _fresh(s,m) and m.get("quote_ready")==true and action in s.get("supported_actions",[])
func _request(s:Dictionary,m:Dictionary)->void:
	if s.get("mode")!="guest" or not s.get("connected",false) or not s.get("world_ready",false) or bool(s.get("pending_save",false)):return
	var now:int=Time.get_ticks_msec();var fresh:bool=_fresh(s,m)
	# A full public catalogue can contain 1200 lots. Refresh on actual
	# revision/quote age or newly available actor rather than every heartbeat.
	if fresh and _time(s,m)-int(m.get("quote_world_ms",0))<20000 and (m.get("quote_ready",false) or economy_menu._busy(s)):return
	if now-last_request<(2300 if fresh else 850):return
	last_request=now;menu.session.request_view("market")

func _lot(m:Dictionary,id:String)->Dictionary:
	for row in m.get("lots",[]):
		if row.get("id")==id:return row
	return {}
func _terms(lot:Dictionary)->Array:
	return [lot.get("id"),lot.get("seller_id"),lot.get("bidder_id"),lot.get("highest_bid"),lot.get("buy_now"),lot.get("start_price"),lot.get("expires_at"),lot.get("quote")]
func _legal(e:Dictionary,s:Dictionary,v:Dictionary,m:Dictionary)->bool:
	var action:String=e.action;var args:Dictionary=e.args
	if not _legal_base(s,v,m,action):return false
	if action=="auction_claim":return m.get("claim_gold") is int and m.claim_gold>0 and m.claim_gold==e.get("expected_claim")
	if action=="auction_list":
		var q:Variant=m.get("listing_quote",{})
		if not q is Dictionary or q.get("allowed")!=true or not args.get("item_id") in q.get("item_ids",[]) or economy_menu._item(v,str(args.get("item_id",""))).is_empty():return false
		return args.get("start_price") is int and args.start_price>=1 and args.start_price<=int(q.get("max_start_price",0)) and args.get("buy_now") is int and (args.buy_now==0 or args.buy_now>=args.start_price) and args.buy_now<=int(q.get("max_price",0)) and args.get("duration") is int and args.duration>=int(q.get("min_duration",0)) and args.duration<=int(q.get("max_duration",0))
	var lot:Dictionary=_lot(m,str(args.get("listing_id","")))
	var q:Variant=lot.get("quote",{})
	if lot.is_empty() or not q is Dictionary or _terms(lot)!=e.get("expected_terms") or not q.get("expires_ms") is int or _time(s,m)+1000>=q.expires_ms:return false
	match action:
		"auction_bid":return q.get("can_bid")==true and args.get("amount") is int and args.amount>=int(q.get("bid_min",0)) and args.amount<=int(q.get("bid_max",0))
		"auction_buy":return q.get("can_buy")==true
		"auction_cancel":return q.get("can_cancel")==true
	return false
func _submit(e:Dictionary)->void:
	var s:Dictionary=menu._status();var v:Dictionary=economy_menu._view(s);var m:Dictionary=_market(s)
	if not _legal(e,s,v,m):menu._error({"error":"Лот или имущество изменились. Обновите подтверждённые условия хозяина."},"Рынок недоступен.");return
	menu._submit(e.action,e.args.duplicate(true))

func _claim()->void:
	var s:Dictionary=menu._status();var m:Dictionary=_market(s)
	_submit({"action":"auction_claim","args":{},"expected_claim":m.get("claim_gold")})
func _lot_button(parent:Control,label:String,action:String,lot:Dictionary,args:Dictionary,width:int=108)->Dictionary:
	var e:Dictionary={"action":action,"args":args.duplicate(true),"expected_terms":_terms(lot)}
	var b:Button=menu._button(parent,label,action+":"+str(lot.id),func():_submit(e),width,34,menu.GOLD if action=="auction_buy" else menu.TEAL)
	e["button"]=b;entries.append(e);return e
func _refresh_buttons(s:Dictionary,v:Dictionary,m:Dictionary)->void:
	claim_button.text="Получить %s зол."%ui._fmt(m.get("claim_gold",0)) if int(m.get("claim_gold",0))>0 else "Нет доступной выплаты"
	claim_button.disabled=not _legal({"action":"auction_claim","args":{},"expected_claim":m.get("claim_gold")},s,v,m)
	for e in entries:
		if is_instance_valid(e.get("button")):e.button.disabled=not _legal(e,s,v,m)
	for id in list_button_ids:
		var b:Button=list_button_ids[id]
		if is_instance_valid(b):b.disabled=not _legal_base(s,v,m,"auction_list");b.set_pressed_no_signal(id==listing_item)
	if is_instance_valid(form_button):_form_state(s,v,m)

func _page(total:int,header:Control)->void:
	var pages:int=maxi(1,ceili(float(total)/PAGE_SIZE));page=clampi(page,0,pages-1)
	var prev:Button=menu._button(header,"‹","market_prev",func():page=maxi(0,page-1);rendered=null;refresh(menu._status(),economy_menu._view(menu._status())),36,30,menu.MUTED);prev.disabled=page==0
	ui._text(header,"%d / %d"%[page+1,pages],15,menu.MUTED)
	var next:Button=menu._button(header,"›","market_next",func():page=mini(pages-1,page+1);rendered=null;refresh(menu._status(),economy_menu._view(menu._status())),36,30,menu.MUTED);next.disabled=page>=pages-1
func _label(it:Dictionary)->String:return "%s · ур. %s · %s · +%s"%[it.get("name","Предмет"),it.get("level","—"),ui._rarity_name(ui._rarity(it)),it.get("upgrade",0)]
func _item_tip(it:Dictionary)->String:
	var lines:PackedStringArray=[_label(it)]
	for key in it.get("stats",{}):lines.append("%s: %s"%[ui._stat_name(key),ui._stat_value(key,it.stats[key])])
	if not str(it.get("set_name","")).is_empty():lines.append(str(it.set_name))
	return "\n".join(lines)

func _catalog(s:Dictionary,v:Dictionary,m:Dictionary)->void:
	var id:String=str(s.get("actor_id",""));var lots:Array=[]
	for lot in m.lots:
		if section!="own" or lot.get("seller_id")==id or lot.get("bidder_id")==id:lots.append(lot)
	var head:HBoxContainer=ui._h(rows,5);ui._text(head,"Активные лоты · %d"%lots.size(),20,menu.GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL;_page(lots.size(),head)
	if lots.is_empty():ui._text(rows,"Нет активных лотов в этом разделе.",16,menu.MUTED,true);return
	for i in range(page*PAGE_SIZE,mini(lots.size(),(page+1)*PAGE_SIZE)):
		var lot:Dictionary=lots[i];var it:Dictionary=lot.item;var q:Dictionary=lot.get("quote",{})
		var card:PanelContainer=ui._panel(rows,Color("17242b"),Color("4e605f"),4);var c:VBoxContainer=ui._v(card,3)
		var line:HBoxContainer=ui._h(c,6);ui._item_icon(line,it,40)
		var col:VBoxContainer=ui._v(line,1);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var title:Label=ui._text(col,_label(it),17,ui._rarity_color(ui._rarity(it)),true);title.tooltip_text=_item_tip(it)
		ui._text(col,"Продавец: %s · старт: %s · ставка: %s · при проверке оставалось %.1f мин."%[lot.get("seller_nick","—"),ui._fmt(lot.get("start_price",0)),ui._fmt(lot.get("highest_bid",0)),float(lot.get("remaining",0.0))],14,menu.MUTED,true)
		var actions:HBoxContainer=ui._h(c,5)
		if lot.get("seller_id")==id:
			_lot_button(actions,"Отменить лот","auction_cancel",lot,{"listing_id":lot.id},126)
			if not q.get("can_cancel",false):ui._text(actions,"Отмена недоступна при активной ставке или резерве.",14,menu.MUTED,true)
			continue
		if q.get("can_bid",false) and q.get("bid_min") is int and q.get("bid_max") is int and q.bid_max>=q.bid_min:
			var field:=SpinBox.new();field.min_value=q.bid_min;field.max_value=q.bid_max;field.step=1;field.rounded=true;field.custom_minimum_size.x=125
			field.value=clampi(int(bid_counts.get(lot.id,q.bid_min)),q.bid_min,q.bid_max);actions.add_child(field)
			var n:int=int(field.value);var credit:int=int(q.get("bid_credit",0))
			var e:Dictionary=_lot_button(actions,"Ставка · списание %s"%ui._fmt(n-credit),"auction_bid",lot,{"listing_id":lot.id,"amount":n},0)
			field.value_changed.connect(func(value):
				var count:int=int(value);bid_counts[lot.id]=count;e.args["amount"]=count;e.button.text="Ставка · списание %s"%ui._fmt(count-credit)
				var state:Dictionary=menu._status();_refresh_buttons(state,economy_menu._view(state),_market(state))
			)
		else:ui._text(actions,"Ставка сейчас недоступна.",14,menu.MUTED,true)
		if int(lot.get("buy_now",0))>0:
			var label:String="Выкуп %s (списание %s)"%[ui._fmt(lot.buy_now),ui._fmt(q.get("buy_cost",0))] if q.get("can_buy",false) else "Выкуп %s"%ui._fmt(lot.buy_now)
			_lot_button(actions,label,"auction_buy",lot,{"listing_id":lot.id},0)

func _field(parent:Control,label:String,value:String,changed:Callable)->LineEdit:
	var box:VBoxContainer=ui._v(parent,2);box.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(box,label,14,menu.MUTED);var f:=LineEdit.new();f.text=value;f.max_length=12;f.custom_minimum_size.y=35;f.add_theme_font_size_override("font_size",17);f.text_changed.connect(changed);box.add_child(f);return f
func _number(value:String,allow_zero:bool=false)->int:
	var t:String=value.strip_edges()
	if allow_zero and t.is_empty():return 0
	if not t.is_valid_int() or t.begins_with("-") or t.begins_with("+"):return -1
	var n:int=int(t)
	return n if n>0 or (allow_zero and n==0) else -1
func _listing_entry()->Dictionary:
	return {"action":"auction_list","args":{"item_id":listing_item,"start_price":_number(start_text),"buy_now":_number(buy_text,true),"duration":_number(duration_text)}}
func _form_state(s:Dictionary,v:Dictionary,m:Dictionary)->void:
	var q:Variant=m.get("listing_quote",{});var it:Dictionary=economy_menu._item(v,listing_item)
	if not q is Dictionary:q={}
	form_button.disabled=not _legal(_listing_entry(),s,v,m)
	form_note.text=("Выбран: "+_label(it) if not it.is_empty() and listing_item in q.get("item_ids",[]) else "Выберите доступный предмет из своей сумки.")
	if q.get("fee_rounding")=="ceil" and q.get("fee_per_10000") is int and q.get("fee_min") is int:
		form_note.text+=" · Комиссия хозяина: %s%% от старта, вверх, мин. %s зол. Точную комиссию списывает хозяин."%[str(float(q.fee_per_10000)/100.0),ui._fmt(q.fee_min)]
func _form_changed(which:String,value:String)->void:
	match which:
		"start":start_text=value
		"buy":buy_text=value
		"duration":duration_text=value
	var st:Dictionary=menu._status();_form_state(st,economy_menu._view(st),_market(st))

func _listing(s:Dictionary,v:Dictionary,m:Dictionary)->void:
	var q:Variant=m.get("listing_quote",{})
	if not q is Dictionary or q.get("allowed")!=true or not q.get("item_ids") is Array:
		ui._text(rows,"Выставление лота сейчас недоступно: лимит, выплаты, кошелёк или актуальная смета хозяина.",16,menu.MUTED,true);return
	var ids:Dictionary={};var selected:Array=[]
	for id in q.item_ids:ids[id]=true
	for it in v.get("inventory",[]):
		if ids.has(it.get("id")):selected.append(it)
	ui._text(rows,"Ваш лот · %s/%s активных · максимальная доступная начальная цена %s зол."%[q.get("seller_count","—"),q.get("seller_limit","—"),ui._fmt(q.get("max_start_price",0))],17,menu.GOLD,true)
	form_note=ui._text(rows,"",15,menu.MUTED,true)
	var line:HBoxContainer=ui._h(rows,6)
	form_start=_field(line,"Стартовая цена · зол.",start_text,func(x):_form_changed("start",x))
	form_buy=_field(line,"Выкуп · 0 = нет",buy_text,func(x):_form_changed("buy",x))
	form_duration=_field(line,"Срок · %d–%d мин."%[q.get("min_duration",0),q.get("max_duration",0)],duration_text,func(x):_form_changed("duration",x))
	form_button=menu._button(rows,"Выставить выбранный предмет","guest_auction_list",func():_submit(_listing_entry()),0,42,menu.GOLD)
	var head:HBoxContainer=ui._h(rows,5);ui._text(head,"Доступные предметы из вашей сумки · %d"%selected.size(),17,menu.IVORY).size_flags_horizontal=Control.SIZE_EXPAND_FILL;_page(selected.size(),head)
	if q.get("complete",true)==false:ui._text(rows,"Показана только подтверждённая часть большого списка.",15,menu.MUTED,true)
	if selected.is_empty():ui._text(rows,"Нет доступных предметов для лота.",16,menu.MUTED);return
	for i in range(page*PAGE_SIZE,mini(selected.size(),(page+1)*PAGE_SIZE)):
		var it:Dictionary=selected[i];var id:String=it.id
		var r:HBoxContainer=ui._h(rows,5);ui._item_icon(r,it,36)
		var name:Label=ui._text(r,_label(it),16,ui._rarity_color(ui._rarity(it)),true);name.size_flags_horizontal=Control.SIZE_EXPAND_FILL;name.tooltip_text=_item_tip(it)
		var b:Button=menu._button(r,"Выбрать","guest_list_item:"+id,func():
			listing_item=id;var st:Dictionary=menu._status();_refresh_buttons(st,economy_menu._view(st),_market(st))
		,97,32,menu.TEAL);b.toggle_mode=true;b.set_pressed_no_signal(listing_item==id);list_button_ids[id]=b
func _history(m:Dictionary)->void:
	var events:Variant=m.get("events",[])
	if events is Array and not events.is_empty():
		ui._text(rows,"Последние подтверждённые изменения вашего кошелька",17,menu.GOLD)
		for i in range(events.size()-1,maxi(-1,events.size()-6),-1):
			var event:Variant=events[i]
			if not event is Dictionary or event.get("actor_id")!=m.get("actor_id") or not event.get("before") is Dictionary or not event.get("after") is Dictionary:continue
			var before:Dictionary=event["before"];var after:Dictionary=event["after"]
			if not before.get("gold") is int or not after.get("gold") is int or not before.get("pending_gold") is int or not after.get("pending_gold") is int:continue
			ui._text(rows,"%s · золото %s → %s · выплаты %s → %s"%["Рынок · пассивное" if event.get("source")=="passive" else "Рынок · действие",ui._fmt(before.gold),ui._fmt(after.gold),ui._fmt(before.pending_gold),ui._fmt(after.pending_gold)],15,menu.MUTED,true)
		ui._line(rows)
	var history:Array=m.history;var head:HBoxContainer=ui._h(rows,5);ui._text(head,"Сохранённая история ваших сделок · %d"%history.size(),18,menu.GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL;_page(history.size(),head)
	if history.is_empty():ui._text(rows,"В сохранённой истории пока нет сделок.",16,menu.MUTED);return
	for i in range(page*PAGE_SIZE,mini(history.size(),(page+1)*PAGE_SIZE)):
		var row:Variant=history[i]
		if not row is Dictionary:continue
		ui._text(rows,"%s · %s · продавец %s · покупатель %s · %s зол. · комиссия %s"%[row.get("item_name","Предмет"),str({"sold":"Продано","cancelled":"Отменено","expired":"Истёк срок"}.get(row.get("status"),row.get("status","—"))),row.get("seller_nick","—"),row.get("buyer_nick","—"),ui._fmt(row.get("price",0)),ui._fmt(row.get("fee",0))],16,menu.IVORY,true)
		ui._line(rows)

func revoke_if_needed(s:Dictionary,v:Dictionary)->void:
	if not _active() or not is_instance_valid(rows):return
	var m:Dictionary=_market(s)
	if not bool(s.get("connected",false)) or not _fresh(s,m) or not economy_menu._fresh(s,v):
		state_label.text="Ожидаем актуальный рынок и подтверждённое имущество."
		if rendered!="unavailable":
			rendered="unavailable";ui._clear(rows);entries.clear();list_button_ids.clear();form_button=null;form_note=null;ui._text(rows,"Старые сметы скрыты; действия недоступны.",16,menu.MUTED,true)
		claim_button.text="Выплата не подтверждена";claim_button.disabled=true;return
	# If old controls are still present, disable them using the exact current
	# terms, even while a mouse press postpones the next ordinary render.
	_refresh_buttons(s,v,m)

func refresh(s:Dictionary,v:Dictionary)->void:
	if not _active() or not is_instance_valid(rows):return
	var m:Dictionary=_market(s);_request(s,m)
	for key in ["lots","own","list","history"]:
		var b:Variant=body.get_meta("guest_market_tab_"+key,null)
		if is_instance_valid(b):b.set_pressed_no_signal(section==key)
	var fresh:bool=_fresh(s,m) and economy_menu._fresh(s,v)
	if not fresh:revoke_if_needed(s,v);return
	state_label.text="Лоты хозяина · Ожидающие выплаты: %s зол."%ui._fmt(m.pending_gold)
	if not m.get("quote_ready",false):state_label.text+=" · условия действий пока недоступны"
	var key:Array=[]
	match section:
		"list":key=[section,page,m.get("listing_quote",{}),m.get("quote_ready"),v.get("inventory",[])]
		"history":key=[section,page,m.history,m.get("events",[])]
		_:key=[section,page,m.lots]
	if key!=rendered and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		rendered=key.duplicate(true);var y:int=scroll.scroll_vertical;ui._clear(rows);entries.clear();list_button_ids.clear();form_button=null;form_note=null
		match section:
			"list":_listing(s,v,m)
			"history":_history(m)
			_:_catalog(s,v,m)
		scroll.set_deferred("scroll_vertical",y)
	_refresh_buttons(s,v,m)
