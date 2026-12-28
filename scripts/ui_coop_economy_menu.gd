extends RefCounted
## Guest presentation only. All actions use the host's confirmed own view
## and existing typed commands. No local Game.player, price synthesis,
## gameplay mutation, random reward or other player's assets.
const PAGE_SIZE=8
const MAX_BULK=10000
const MAX_BALANCE=1000000000000
const MarketMenu=preload("res://scripts/ui_coop_market_menu.gd")
var ui
var menu
var section:String=""
var sub:String="gear"
var body:VBoxContainer
var status_label:Label
var wallet_label:Label
var scroll:ScrollContainer
var rows:VBoxContainer
var market_ui
var controls:Array=[]
var page_index:int=0
var rendered_page:int=-1
var rendered_sub:String=""
var rendered_view:Dictionary={}
var has_rendered:bool=false
var requested_revision:int=-2
var requested_at:int=-10000
var sale_rarity:int=0
var counts:Dictionary={}
var confirmation:Dictionary={}
var confirmation_row:HBoxContainer
var confirmation_label:Label
var confirmation_button:Button

func _init(owner,coop_menu)->void:
	ui=owner;menu=coop_menu

func mount(parent:Control,which:String)->void:
	section=which;body=ui._v(parent,4)
	wallet_label=ui._text(body,"Ожидаем подтверждённый кошелёк…",17,menu.GOLD,true);wallet_label.set_meta("coop_economy_wallet",true)
	status_label=ui._text(body,"Запрашиваем личные данные у хозяина…",15,menu.MUTED,true);status_label.set_meta("coop_economy_status",true)
	if section=="market":
		market_ui=MarketMenu.new(ui,menu,self);market_ui.mount(body);refresh(menu._status());return
	confirmation_row=ui._h(body,5)
	confirmation_label=ui._text(confirmation_row,"",15,menu.GOLD,true);confirmation_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	confirmation_button=menu._button(confirmation_row,"Подтвердить","economy_confirm_sale",_confirm_sale,120,34,menu.GOLD)
	menu._button(confirmation_row,"Отмена","economy_cancel_sale",_clear_confirmation,82,34,menu.MUTED)
	confirmation_row.hide()
	scroll=ScrollContainer.new();scroll.set_meta("coop_economy_scroll",true);scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y=clampi(roundi(ui.get_viewport_rect().size.y*.36),230,450);body.add_child(scroll)
	rows=ui._v(scroll,5);rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	refresh(menu._status())

func _view(s:Dictionary)->Dictionary:
	# Fail closed on wrong actor or malformed ownership, including equipment.
	var all_views:Variant=s.get("views",{});var v:Variant=all_views.get("economy",{}) if all_views is Dictionary else {}
	var id:String=str(s.get("actor_id",""))
	if id.is_empty() or not v is Dictionary or v.get("actor_id")!=id or not v.get("inventory") is Array or not v.get("equipment") is Dictionary or not v.get("gold") is int or not v.get("crystals") is int:return {}
	var seen:Dictionary={}
	for entry in v["inventory"]+v["equipment"].values():
		if not entry is Dictionary:return {}
		if entry.is_empty():continue
		var item_id:String=str(entry.get("id",""))
		if item_id.is_empty() or entry.get("owner_id")!=id or seen.has(item_id):return {}
		seen[item_id]=true
	return v

func _advertised(s:Dictionary)->int:return int(s.get("economy_revision",-1))
func _received(s:Dictionary)->int:
	var versions:Variant=s.get("view_revisions",{})
	return int(versions.get("economy",-1)) if versions is Dictionary else -1
func _fresh(s:Dictionary,v:Dictionary)->bool:return not v.is_empty() and _advertised(s)>=0 and _received(s)==_advertised(s)
func _busy(s:Dictionary)->bool:
	var a:Variant=s.get("activity",{})
	return bool(s.get("pending_save",false)) or bool(s.get("pending_command",false)) or not a is Dictionary or bool(a.get("busy",false)) or not a.get("active",{}).is_empty() or not str(a.get("clock_error","")).is_empty()
func _active()->bool:return menu.guest_economy_ui==self and menu.page=="guest" and menu.guest_section==section and is_instance_valid(body)
func _request(s:Dictionary,v:Dictionary)->void:
	if s.get("mode")!="guest" or not s.get("connected",false) or not s.get("world_ready",false) or not menu.session.has_method("request_view"):return
	var wanted:int=_advertised(s);var now:int=Time.get_ticks_msec()
	if _fresh(s,v) and requested_revision!=-2:return
	if requested_revision==wanted and now-requested_at<1300:return
	requested_revision=wanted;requested_at=now;menu.session.request_view("economy")

func _actor_projection(s:Dictionary,v:Dictionary)->Dictionary:
	var actor:Dictionary=v.duplicate(true);var public_actor:Variant=s.get("actor",{})
	if public_actor is Dictionary and public_actor.get("id")==v.get("actor_id"):
		actor["id"]=v["actor_id"];actor["class_id"]=public_actor.get("class_id","")
	return actor
func _item(v:Dictionary,id:String)->Dictionary:
	for entry in v.get("inventory",[]):
		if entry is Dictionary and entry.get("id")==id and entry.get("owner_id")==v.get("actor_id"):return entry
	return {}
func _equipped(v:Dictionary,slot:String)->Dictionary:
	var it:Variant=v.get("equipment",{}).get(slot,{})
	return it if it is Dictionary and it.get("owner_id")==v.get("actor_id") else {}
func _held(v:Dictionary,id:String)->Dictionary:
	var it:Dictionary=_item(v,id)
	if not it.is_empty():return it
	for slot in v.get("equipment",{}):
		it=_equipped(v,str(slot))
		if it.get("id")==id:return it
	return {}
func _rows(v:Dictionary,key:String)->Array:
	var q:Variant=v.get("action_quotes",{})
	var r:Variant=q.get(key,[]) if q is Dictionary else []
	return r if r is Array else []
func _row(v:Dictionary,key:String,id:Variant,id_key:String="id")->Dictionary:
	for row in _rows(v,key):
		if row is Dictionary and row.get(id_key)==id:return row
	return {}
func _up(v:Dictionary,id:String)->Dictionary:
	var q:Variant=v.get("action_quotes",{})
	var all:Variant=q.get("upgrade_quotes",{}) if q is Dictionary else {}
	var u:Variant=all.get(id,{}) if all is Dictionary else {}
	return u if u is Dictionary and u.get("rank") is int and u.get("cost") is int and (u.get("chance") is float or u.get("chance") is int) and is_finite(float(u["chance"])) and float(u["chance"])>=0.0 and float(u["chance"])<=1.0 else {}
func _product(v:Dictionary,slot:String)->Dictionary:
	for entry in v.get("shop_catalog",[]):
		if entry is Dictionary and entry.get("slot")==slot and entry.get("currency")=="gold" and entry.get("price") is int and int(entry["price"])>0:return entry
	return {}
func _sale(v:Dictionary,ids:Array,rarity:int=-1)->int:
	if ids.is_empty() or ids.size()>MAX_BULK:return -1
	var seen:Dictionary={};var index:Dictionary={};var total:int=0
	for it in v.get("inventory",[]):
		if it.get("owner_id")==v.get("actor_id"):index[it["id"]]=it
	for id in ids:
		if not id is String or seen.has(id):return -1
		var it:Dictionary=index.get(id,{})
		if it.is_empty() or not it.get("sell_price") is int or (rarity>=0 and int(it.get("rarity",-1))!=rarity):return -1
		var price:int=clampi(it["sell_price"],0,MAX_BALANCE)
		if total>MAX_BALANCE-price:return -1
		total+=price;seen[id]=true
	return total

func _legal(s:Dictionary,v:Dictionary,e:Dictionary)->bool:
	if not _active() or s.get("mode")!="guest" or not s.get("connected",false) or not _fresh(s,v) or _busy(s):return false
	var action:String=str(e.get("action",""));var args:Dictionary=e.get("args",{});var expected:Dictionary=e.get("expected",{})
	if not action in s.get("supported_actions",[]):return false
	match action:
		"equip":
			var item:Dictionary=_item(v,str(args.get("item_id","")));var actor:Dictionary=_actor_projection(s,v)
			return not item.is_empty() and actor.get("id")==v.get("actor_id") and ui.Economy!=null and str(ui.Economy.equip_rejection(actor,item)).is_empty()
		"unequip":return _equipped(v,str(args.get("slot",""))).get("id")==expected.get("item_id")
		"quick_equip":return not v.get("inventory",[]).is_empty()
		"upgrade":
			var id:String=str(args.get("item_id",""));var item:Dictionary=_held(v,id);var quote:Dictionary=_up(v,id)
			return not item.is_empty() and not quote.is_empty() and quote==expected.get("quote") and quote.rank==item.get("upgrade",0) and quote.cost>0 and quote.chance>0.0 and v.gold>=quote.cost
		"sell","sell_rarity":
			var ids:Array=[args.get("item_id","")] if action=="sell" else args.get("item_ids",[])
			var total:int=_sale(v,ids,int(args.get("rarity",-1)) if action=="sell_rarity" else -1)
			return total>=0 and total==expected.get("price") and v.gold<=MAX_BALANCE-total
		"buy_gear":
			var product:Dictionary=_product(v,str(args.get("slot","")))
			return v.get("action_quotes",{}).get("gear_buy_available")==true and not product.is_empty() and product.get("price")==expected.get("price") and v.gold>=product.price
		"pack_buy","pack_open":
			var row:Dictionary=_row(v,"packs",args.get("pack_id"));var n:Variant=args.get("count")
			if row.is_empty() or not n is int or n<1:return false
			if action=="pack_buy":return row.get("price") is int and row.get("price")==expected.get("price") and row.get("currency")==expected.get("currency") and n<=int(row.get("buy_max",0)) and row.get("currency") in ["gold","crystals"] and row.price>0 and int(v.get(row.currency,0))>=row.price*n
			return n<=int(row.get("open_max",0)) and row.get("weights")==expected.get("weights") and row.get("pity")==expected.get("pity") and (args.get("pack_id")!="free" or v.get("action_quotes",{}).get("day")==s.get("world",{}).get("calendar_day"))
		"buy_crystals":
			var row:Dictionary=_row(v,"crystal_offers",args.get("offer_id"));var n:Variant=args.get("count")
			return not row.is_empty() and row.get("virtual_only")==true and row.get("price") is int and row.price>0 and row.get("crystals") is int and row.crystals>0 and row.get("price")==expected.get("price") and row.get("crystals")==expected.get("crystals") and n is int and n>=1 and n<=int(row.get("max_count",0))
		"daily":
			var quotes:Dictionary=v.get("action_quotes",{});var daily:Dictionary=quotes.get("daily",{})
			return daily.get("available")==true and daily.get("reward")==expected.get("reward") and quotes.get("day")==expected.get("day") and quotes.get("day")==s.get("world",{}).get("calendar_day")
		"collection_claim","tower_claim":
			var row:Dictionary=_row(v,"collections",args.get("collection_id")) if action=="collection_claim" else _row(v,"tower_rewards",args.get("floor"),"floor")
			return not row.is_empty() and row==expected.get("row") and row.get("can_claim_now")==true
		"cosmetic_equip":
			var row:Dictionary=_row(v,"cosmetics",args.get("cosmetic_id"))
			return not row.is_empty() and row.get("slot")==args.get("slot") and row.get("unlocked")==true and row.get("equipped")==false
		"title_equip":
			var t:String=str(args.get("title",""))
			return (t.is_empty() or t in v.get("titles",[])) and t!=str(v.get("active_title",""))
	return false

func _dispatch(e:Dictionary)->void:
	var s:Dictionary=menu._status();var v:Dictionary=_view(s)
	if not _legal(s,v,e):
		menu._error({"error":"Данные изменились или действие недоступно. Дождитесь подтверждённого обновления."},"Действие недоступно.");refresh(s);return
	var action:String=e.action
	if action in ["sell","sell_rarity"]:
		confirmation={"action":action,"args":e.args.duplicate(true),"expected":e.expected.duplicate(true)}
		var n:int=1 if action=="sell" else e.args.item_ids.size()
		confirmation_label.text="Продать %d предм. за %s зол.? Выбор зафиксирован; экипированные предметы не включены."%[n,ui._fmt(e.expected.price)]
		confirmation_row.show();return
	_clear_confirmation();menu._submit(action,e.args.duplicate(true))

func _clear_confirmation()->void:
	confirmation.clear()
	if is_instance_valid(confirmation_row):confirmation_row.hide()
func _confirm_sale()->void:
	var s:Dictionary=menu._status();var v:Dictionary=_view(s);var e:Dictionary=confirmation.duplicate(true)
	_clear_confirmation()
	if e.is_empty() or not _legal(s,v,e):
		menu._error({"error":"Продажа не подтверждена: предметы или условия изменились."},"Действие недоступно.");return
	menu._submit(e.action,e.args)

func _action(parent:Control,label:String,meta:String,action:String,args:Dictionary,expected:Dictionary={},width:int=106,color:Color=Color("78c9c4"))->Dictionary:
	var e:Dictionary={"action":action,"args":args.duplicate(true),"expected":expected.duplicate(true)}
	var b:Button=menu._button(parent,label,meta,func():_dispatch(e),width,34,color)
	e["button"]=b;controls.append(e);return e
func _update_controls(s:Dictionary,v:Dictionary)->void:
	for e in controls:
		var b:Button=e.get("button")
		if is_instance_valid(b):b.disabled=not _legal(s,v,e)
	if not confirmation.is_empty() and is_instance_valid(confirmation_button):confirmation_button.disabled=not _legal(s,v,confirmation)

func _empty_view()->void:
	ui._clear(rows);controls.clear();has_rendered=false
	ui._text(rows,"Здесь появятся только подтверждённые предметы и предложения этого героя.",16,menu.MUTED,true)
func revoke_if_needed(s:Dictionary)->void:
	# Called synchronously on authenticated snapshots/ACKs, never requests
	# views or sends commands. Stale rows cannot survive a timer interval.
	if not _active() or not is_instance_valid(status_label):return
	var v:Dictionary=_view(s)
	if s.get("mode")!="guest" or not bool(s.get("connected",false)) or not _fresh(s,v):
		wallet_label.text="Ожидаем подтверждённый кошелёк…";status_label.text="Личные данные ещё не подтверждены хозяином."
		_clear_confirmation()
		if market_ui==null and is_instance_valid(rows) and has_rendered:_empty_view()
	elif market_ui==null:
		if _busy(s):_clear_confirmation()
		_update_controls(s,v)
	if market_ui!=null:market_ui.revoke_if_needed(s,v)

func refresh(s:Dictionary)->void:
	if not _active() or not is_instance_valid(status_label):return
	var v:Dictionary=_view(s);_request(s,v)
	if v.is_empty() or not _fresh(s,v):
		wallet_label.text="Ожидаем подтверждённый кошелёк…";status_label.text="Личные данные ещё не подтверждены хозяином."
		_clear_confirmation()
		if market_ui!=null:market_ui.refresh(s,v)
		elif has_rendered or rows.get_child_count()==0:_empty_view()
		return
	wallet_label.text="%s зол. · %s кр. · ГС %s · в сумке %d · виртуальный бюджет %s ₽"%[ui._fmt(v.gold),ui._fmt(v.crystals),ui._fmt(v.get("gear_score",0)),v.inventory.size(),ui._fmt(v.get("budget",0))]
	status_label.text="Хост сохраняет результат; новые действия недоступны." if bool(s.get("pending_save",false)) else ("Действие ещё выполняется; ожидаем подтверждение." if _busy(s) else "Подтверждённое имущество и условия хозяина. Настоящих платежей нет.")
	if v.get("action_quotes",{}).get("day")!=s.get("world",{}).get("calendar_day"):
		status_label.text+=" Новый игровой день: ежедневные условия обновятся после сохранения хозяином."
	if market_ui!=null:
		market_ui.refresh(s,v);return
	if not has_rendered or rendered_view!=v or rendered_page!=page_index or rendered_sub!=sub:
		# Never replace a pressed row merely because another save arrived;
		# callback always resolves exact current ownership and current quote.
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			rendered_view=v.duplicate(true);has_rendered=true;_render(s,v);rendered_page=page_index;rendered_sub=sub
	_update_controls(s,v)

func _render(s:Dictionary,v:Dictionary)->void:
	var last_scroll:int=scroll.scroll_vertical
	ui._clear(rows);controls.clear()
	match section:
		"inventory":_inventory(s,v)
		"shop":_shop(v)
		"rewards":_rewards(v)
		"style":_style(v)
	scroll.set_deferred("scroll_vertical",last_scroll)
func _page(total:int,header:Control)->void:
	var pages:int=maxi(1,ceili(float(total)/PAGE_SIZE));page_index=clampi(page_index,0,pages-1)
	var prev:Button=menu._button(header,"‹","economy_prev",func():page_index=maxi(0,page_index-1);refresh(menu._status()),36,30,menu.MUTED);prev.disabled=page_index==0
	ui._text(header,"%d / %d"%[page_index+1,pages],15,menu.MUTED)
	var next:Button=menu._button(header,"›","economy_next",func():page_index=mini(pages-1,page_index+1);refresh(menu._status()),36,30,menu.MUTED);next.disabled=page_index>=pages-1
func _item_tip(it:Dictionary,quote:Dictionary={})->String:
	var lines:PackedStringArray=["%s · ур. %s · %s · +%s"%[it.get("name","Предмет"),it.get("level","—"),ui._rarity_name(ui._rarity(it)),it.get("upgrade",0)]]
	for k in it.get("stats",{}):lines.append("%s: %s"%[ui._stat_name(k),ui._stat_value(k,it.stats[k])])
	if not str(it.get("set_name","")).is_empty():lines.append(str(it.set_name))
	var affix:Variant=it.get("special_affix",{})
	if affix is Dictionary and not str(affix.get("name","")).is_empty():lines.append(str(affix.name))
	if not quote.is_empty() and quote.cost>0:lines.append("Цена улучшения хозяина: %s зол. · шанс %s%%"%[ui._fmt(quote.cost),str(snappedf(float(quote.chance)*100.0,.1))])
	if it.get("sell_price") is int:lines.append("Продажа: %s зол."%ui._fmt(it.sell_price))
	return "\n".join(lines)
func _upgrade_action(parent:Control,v:Dictionary,it:Dictionary)->void:
	var q:Dictionary=_up(v,str(it.id))
	if q.is_empty():return
	if q.cost<=0 or q.chance<=0:return
	var e:Dictionary=_action(parent,"+%s · %s"%[q.rank+1,ui._fmt(q.cost)],"guest_upgrade:"+str(it.id),"upgrade",{"item_id":it.id},{"quote":q},118,menu.GOLD)
	e.button.tooltip_text="Цена хозяина: %s зол. · шанс %s%%."%[ui._fmt(q.cost),str(snappedf(float(q.chance)*100.0,.1))]
	if float(q.chance)<1.0:e.button.tooltip_text+=" Неудачная попытка расходует золото."

func _inventory(s:Dictionary,v:Dictionary)->void:
	var head:HBoxContainer=ui._h(rows,5);ui._text(head,"Экипировка",20,menu.GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_action(head,"Автоэкипировка","guest_quick_equip","quick_equip",{}, {},158)
	var gear:=GridContainer.new();gear.columns=2;gear.add_theme_constant_override("h_separation",5);gear.add_theme_constant_override("v_separation",5);rows.add_child(gear)
	for slot in ui.SLOT_KEYS:
		var item:Dictionary=_equipped(v,str(slot));var c:PanelContainer=ui._panel(gear,Color("17242b"),Color("4e605f"),4);c.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var line:HBoxContainer=ui._h(c,5)
		if not item.is_empty():ui._item_icon(line,item,36)
		var col:VBoxContainer=ui._v(line,1);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(col,str(ui.SLOT_NAMES.get(slot,slot)),14,menu.MUTED)
		if item.is_empty():ui._text(col,"Пусто",16,menu.MUTED)
		else:
			var title:Label=ui._text(col,str(item.get("name","Предмет")),16,ui._rarity_color(ui._rarity(item)),true);title.tooltip_text=_item_tip(item,_up(v,str(item.id)))
			var b:VBoxContainer=ui._v(line,2)
			_action(b,"Снять","unequip:"+str(slot),"unequip",{"slot":str(slot)},{"item_id":item.id},78)
			_upgrade_action(b,v,item)
	ui._line(rows)
	var inv:Array=v.inventory
	var header:HBoxContainer=ui._h(rows,5);ui._text(header,"Сумка · %d предметов"%inv.size(),20,menu.GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL;_page(inv.size(),header)
	var bulk:HBoxContainer=ui._h(rows,5);ui._text(bulk,"Продажа по редкости:",15,menu.MUTED)
	var rarity:=OptionButton.new();rarity.custom_minimum_size.x=145;rarity.add_theme_font_size_override("font_size",15)
	for i in range(6):rarity.add_item(ui._rarity_name(i),i)
	rarity.select(clampi(sale_rarity,0,5));bulk.add_child(rarity)
	rarity.item_selected.connect(func(i):sale_rarity=i;has_rendered=false;refresh(menu._status()))
	var selected:Array=[]
	for it in inv:
		if int(it.get("rarity",-1))==sale_rarity and selected.size()<MAX_BULK:selected.append(it.id)
	var price:int=_sale(v,selected)
	if price>=0:_action(bulk,"Продать %d · %s зол."%[selected.size(),ui._fmt(price)],"guest_sell_rarity","sell_rarity",{"rarity":sale_rarity,"item_ids":selected},{"price":price},0,menu.GOLD)
	else:ui._text(bulk,"Нет подходящей продажи.",15,menu.MUTED)
	if not v.get("action_quotes",{}).get("upgrade_quotes_complete",false):ui._text(rows,"Часть смет улучшения недоступна: показаны только подтверждённые хозяином цены.",15,menu.MUTED,true)
	if inv.is_empty():ui._text(rows,"Сумка пуста.",16,menu.MUTED);return
	for i in range(page_index*PAGE_SIZE,mini(inv.size(),(page_index+1)*PAGE_SIZE)):
		var it:Dictionary=inv[i];var c:PanelContainer=ui._panel(rows,Color("17242b"),Color("4e605f"),4)
		var line:HBoxContainer=ui._h(c,7);ui._item_icon(line,it,40)
		var col:VBoxContainer=ui._v(line,1);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var title:Label=ui._text(col,str(it.get("name","Предмет")),17,ui._rarity_color(ui._rarity(it)),true);title.tooltip_text=_item_tip(it,_up(v,str(it.id)))
		ui._text(col,"%s · ур. %s · +%s"%[ui.SLOT_NAMES.get(it.get("slot",""),it.get("slot","")),it.get("level","—"),it.get("upgrade",0)],14,menu.MUTED)
		_action(line,"Надеть","equip:"+str(it.id),"equip",{"item_id":it.id},{},82)
		_upgrade_action(line,v,it)
		var sale:int=_sale(v,[it.id])
		if sale>=0:_action(line,"Продать · %s"%ui._fmt(sale),"sell:"+str(it.id),"sell",{"item_id":it.id},{"price":sale},112,menu.GOLD)

func _shop(v:Dictionary)->void:
	var tabs:HBoxContainer=ui._h(rows,5)
	for pair in [["gear","Оружейная лавка"],["packs","Сундуки и паки"],["crystals","Кристаллы · виртуально"]]:
		var key:String=pair[0];var b:Button=menu._button(tabs,str(pair[1]),"guest_shop_"+key,func():sub=key;page_index=0;has_rendered=false;refresh(menu._status()),0,34,menu.TEAL)
		b.toggle_mode=true;b.set_pressed_no_signal(sub==key)
	match sub:
		"gear":_gear_shop(v)
		"packs":_packs(v)
		"crystals":_crystals(v)
func _gear_shop(v:Dictionary)->void:
	ui._text(rows,"Цена и ассортимент подтверждены хозяином. Покупка случайного предмета за игровое золото.",15,menu.MUTED,true)
	var catalog:Variant=v.get("shop_catalog",[])
	if not catalog is Array or catalog.is_empty():ui._text(rows,"Ассортимент ещё не подтверждён хозяином.",16,menu.MUTED);return
	var grid:=GridContainer.new();grid.columns=2;grid.add_theme_constant_override("h_separation",6);grid.add_theme_constant_override("v_separation",5);rows.add_child(grid)
	for p in catalog:
		if not p is Dictionary:continue
		var slot:String=str(p.get("slot",""));var product:Dictionary=_product(v,slot)
		if product.is_empty():continue
		var card:PanelContainer=ui._panel(grid,Color("211e2a"),Color("746e46"),4);card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var line:HBoxContainer=ui._h(card,5);ui._item_icon(line,{"slot":slot,"rarity":1},38)
		var col:VBoxContainer=ui._v(line,1);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(col,str(product.get("name",ui.SLOT_NAMES.get(slot,slot))),16,menu.IVORY,true)
		var weights:Variant=product.get("weights",[])
		if weights is Array and weights.size()>=4:ui._text(col,"%s%% необыч. · %s%% редк. · %s%% эпич."%[weights[1],weights[2],weights[3]],13,menu.MUTED)
		_action(line,"%s зол."%ui._fmt(product.price),"shop_buy:"+slot,"buy_gear",{"slot":slot},{"price":product.price},118,menu.GOLD)

func _number(parent:Control,key:String,maximum:int)->SpinBox:
	var field:=SpinBox.new();field.min_value=1;field.max_value=maxi(1,maximum);field.step=1;field.allow_greater=false;field.allow_lesser=false;field.rounded=true
	field.value=clampi(int(counts.get(key,1)),1,maxi(1,maximum));field.custom_minimum_size.x=85;field.get_line_edit().add_theme_font_size_override("font_size",16);parent.add_child(field)
	field.value_changed.connect(func(value):counts[key]=int(value))
	return field
func _money_name(currency:String)->String:return "зол." if currency=="gold" else ("кр." if currency=="crystals" else "бесплатно")
func _packs(v:Dictionary)->void:
	var packs:Array=_rows(v,"packs")
	if packs.is_empty():ui._text(rows,"Хозяин ещё не предоставил каталог и доступные количества паков.",16,menu.MUTED,true);return
	for row in packs:
		if not row is Dictionary or not row.get("id") is String or not row.get("open_max") is int or not row.get("buy_max") is int or not row.get("price") is int or not row.get("currency") in ["free","gold","crystals"]:continue
		var id:String=row.id;var card:PanelContainer=ui._panel(rows,Color("211e2a"),Color("746e46"),5);var c:VBoxContainer=ui._v(card,3)
		ui._text(c,str(row.get("name","Пак")),19,menu.GOLD)
		ui._text(c,"%s · доступно открытий: %d · цена за один: %s"%[str(row.get("description","")),row.get("available",0),"бесплатно" if row.currency=="free" else "%s %s"%[ui._fmt(row.price),_money_name(row.currency)]],15,menu.MUTED,true)
		var weights:Variant=row.get("weights",[])
		if weights is Array and weights.size()==6:
			var names:PackedStringArray=[]
			for rarity in 6:
				names.append("%s %s%%"%[ui._rarity_name(rarity),str(weights[rarity])])
			ui._text(c,"Следующее открытие: "+" · ".join(names),14,menu.MUTED,true)
			if row.get("pity") is int and row.get("pity_threshold") is int and row.get("pity_rarity") is int:
				ui._text(c,"Гарант %s: %d / %d · шансы меняются после каждого открытия."%[ui._rarity_name(row.pity_rarity),row.pity,row.pity_threshold],14,menu.MUTED,true)
		var line:HBoxContainer=ui._h(c,5);ui._text(line,"Количество",15,menu.MUTED)
		var field:SpinBox=_number(line,"pack:"+id,maxi(row.open_max,row.buy_max));var n:int=int(field.value);var buy:Dictionary={};var opened:Dictionary={}
		if row.currency!="free":buy=_action(line,"Купить %d · %s %s"%[n,ui._fmt(row.price*n),_money_name(row.currency)],"pack_buy:"+id,"pack_buy",{"pack_id":id,"count":n},{"price":row.price,"currency":row.currency},0,menu.GOLD)
		opened=_action(line,"Открыть %d"%n,"pack_open:"+id,"pack_open",{"pack_id":id,"count":n},{"weights":row.get("weights"),"pity":row.get("pity")},0,menu.TEAL)
		field.value_changed.connect(func(value):
			var count:int=int(value)
			if not buy.is_empty():buy.args["count"]=count;buy.button.text="Купить %d · %s %s"%[count,ui._fmt(row.price*count),_money_name(row.currency)]
			opened.args["count"]=count;opened.button.text="Открыть %d"%count
			var state:Dictionary=menu._status();_update_controls(state,_view(state))
		)
func _crystals(v:Dictionary)->void:
	ui._text(rows,"Только виртуальный бюджет героя. Настоящих платежей, банковских данных или внешней покупки нет.",16,menu.GOLD,true)
	var offers:Array=_rows(v,"crystal_offers")
	if offers.is_empty():ui._text(rows,"Хозяин ещё не предоставил виртуальные предложения.",16,menu.MUTED,true);return
	for row in offers:
		if not row is Dictionary or row.get("virtual_only")!=true or not row.get("id") is String or not row.get("max_count") is int or not row.get("price") is int or row.price<=0 or not row.get("crystals") is int or row.crystals<=0:continue
		var card:PanelContainer=ui._panel(rows,Color("211e2a"),Color("746e46"),5);var line:HBoxContainer=ui._h(card,6)
		var c:VBoxContainer=ui._v(line,2);c.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(c,str(row.get("name","Кристаллы")),18,menu.IVORY,true)
		ui._text(c,"%s кр. за %s виртуальных ₽ · максимум %d"%[ui._fmt(row.crystals),ui._fmt(row.price),row.max_count],15,menu.MUTED,true)
		var field:SpinBox=_number(line,"crystal:"+row.id,row.max_count);var n:int=int(field.value)
		var e:Dictionary=_action(line,"Купить · %s вирт. ₽"%ui._fmt(row.price*n),"buy_crystals:"+row.id,"buy_crystals",{"offer_id":row.id,"count":n},{"price":row.price,"crystals":row.crystals},0,menu.GOLD)
		field.value_changed.connect(func(value):
			var count:int=int(value);e.args["count"]=count;e.button.text="Купить · %s вирт. ₽"%ui._fmt(row.price*count)
			var state:Dictionary=menu._status();_update_controls(state,_view(state))
		)
func _reward_text(r:Dictionary)->String:
	var parts:PackedStringArray=[]
	if r.get("gold") is int:parts.append("%s зол."%ui._fmt(r.gold))
	if r.get("crystals") is int:parts.append("%s кр."%ui._fmt(r.crystals))
	for k in r.get("keys",{}):
		if int(r["keys"][k])>0:parts.append("%s × %d"%[str(k),int(r["keys"][k])])
	if not str(r.get("title","")).is_empty():parts.append("Звание: "+str(r.title))
	return " · ".join(parts)

func _rewards(v:Dictionary)->void:
	var quotes:Dictionary=v.get("action_quotes",{});var daily:Dictionary=quotes.get("daily",{})
	ui._text(rows,"Ежедневный подарок",20,menu.GOLD)
	if not daily.is_empty():
		var r:HBoxContainer=ui._h(rows,5);ui._text(r,_reward_text(daily.get("reward",{})),16,menu.IVORY,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_action(r,"Получить" if daily.get("available")==true else "Уже получен","daily","daily",{},{"day":quotes.get("day"),"reward":daily.get("reward")},128,menu.GOLD)
	else:ui._text(rows,"Календарные данные хозяина пока недоступны.",15,menu.MUTED,true)
	for key in ["collections","tower_rewards"]:
		ui._line(rows);ui._text(rows,"Коллекции" if key=="collections" else "Награды башни",20,menu.GOLD)
		var entries:Array=_rows(v,key)
		if entries.is_empty():ui._text(rows,"Подтверждённые награды пока недоступны.",15,menu.MUTED);continue
		for row in entries:
			if not row is Dictionary:continue
			var card:PanelContainer=ui._panel(rows,Color("17242b"),Color("4e605f"),4);var line:HBoxContainer=ui._h(card,5)
			var col:VBoxContainer=ui._v(line,2);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var title:String=str(row.get("name","Коллекция")) if key=="collections" else "Этаж %s"%row.get("floor","—")
			ui._text(col,"%s · %s/%s"%[title,row.get("progress","—"),row.get("total","—")],17,menu.IVORY,true)
			ui._text(col,_reward_text(row.get("rewards",{})),15,menu.MUTED,true)
			var action:String="collection_claim" if key=="collections" else "tower_claim"
			var args:Dictionary={"collection_id":row.get("id")} if key=="collections" else {"floor":row.get("floor")}
			var label:String="Получено" if row.get("claimed",false) else ("Получить" if row.get("can_claim_now",false) else ("Нет места" if row.get("can_claim",false) else "Не достигнуто"))
			_action(line,label,action+":"+str(args),action,args,{"row":row},120,menu.GOLD)
func _style(v:Dictionary)->void:
	ui._text(rows,"Звания",20,menu.GOLD)
	var titles:Variant=v.get("titles",[])
	if titles is Array:
		var clear:HBoxContainer=ui._h(rows,5);ui._text(clear,"Активное звание: "+str(v.get("active_title","")),16,menu.IVORY,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		_action(clear,"Снять","title_clear","title_equip",{"title":""},{},105)
		for title in titles:
			if not title is String:continue
			var line:HBoxContainer=ui._h(rows,5);ui._text(line,title,16,menu.IVORY,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
			_action(line,"Активно" if v.get("active_title")==title else "Выбрать","title:"+title,"title_equip",{"title":title},{},105)
	ui._line(rows);ui._text(rows,"Украшения · внешний вид",20,menu.GOLD)
	var entries:Array=_rows(v,"cosmetics")
	if entries.is_empty():ui._text(rows,"Хозяин ещё не предоставил каталог и подтверждённые права на украшения.",16,menu.MUTED,true);return
	for row in entries:
		if not row is Dictionary or not row.get("id") is String or not row.get("slot") is String:continue
		var card:PanelContainer=ui._panel(rows,Color("211e2a"),Color("746e46"),4);var line:HBoxContainer=ui._h(card,5)
		var col:VBoxContainer=ui._v(line,2);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(col,str(row.get("name","Украшение")),17,menu.IVORY,true)
		ui._text(col,str(row.get("requirement","")),14,menu.MUTED,true)
		_action(line,"Выбрано" if row.get("equipped",false) else ("Надеть" if row.get("unlocked",false) else "Не открыто"),"cosmetic:"+row.id,"cosmetic_equip",{"slot":row.slot,"cosmetic_id":row.id},{},112)
