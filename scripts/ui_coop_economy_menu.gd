extends RefCounted
## Guest presentation only. All displayed owned equipment, wallet and shop
## catalog come from the host's confirmed v5 economy section. Only explicit
## supported commands are sent. Never use a local Game.player or mutate gear.
const PAGE_SIZE=10
var ui
var menu
var section:String=""
var body:VBoxContainer
var status_label:Label
var wallet_label:Label
var scroll:ScrollContainer
var rows:VBoxContainer
var controls:Array=[]
var page_index:int=0
var rendered_page:int=-1
var rendered_view:Dictionary={}
var has_rendered:bool=false
var requested_revision:int=-2
var requested_at:int=-10000

func _init(owner,coop_menu)->void:
	ui=owner;menu=coop_menu

func mount(parent:Control,which:String)->void:
	section=which
	body=ui._v(parent,4)
	wallet_label=ui._text(body,"Ожидаем подтверждённый кошелёк…",17,menu.GOLD,true)
	wallet_label.set_meta("coop_economy_wallet",true)
	status_label=ui._text(body,"Запрашиваем личные данные у хозяина…",15,menu.MUTED,true)
	status_label.set_meta("coop_economy_status",true)
	scroll=ScrollContainer.new()
	scroll.set_meta("coop_economy_scroll",true)
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y=clampi(roundi(ui.get_viewport_rect().size.y*.31),215,420)
	body.add_child(scroll)
	rows=ui._v(scroll,5);rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	refresh(menu._status())

func _view(s:Dictionary)->Dictionary:
	# Fail closed on an exposed wrong actor or malformed physical ownership.
	var all_views:Variant=s.get("views",{})
	var v:Variant=all_views.get("economy",{}) if all_views is Dictionary else {}
	var id:String=str(s.get("actor_id",""))
	if id.is_empty() or not v is Dictionary or v.get("actor_id")!=id or not v.get("inventory") is Array or not v.get("equipment") is Dictionary:return {}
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
func _fresh(s:Dictionary,v:Dictionary)->bool:
	return not v.is_empty() and _advertised(s)>=0 and _received(s)==_advertised(s)
func _busy(s:Dictionary)->bool:
	var activity:Variant=s.get("activity",{})
	return bool(s.get("pending_save",false)) or bool(s.get("pending_command",false)) or not activity is Dictionary or bool(activity.get("busy",false)) or not activity.get("active",{}).is_empty() or not str(activity.get("clock_error","")).is_empty()

func _request(s:Dictionary,v:Dictionary)->void:
	if s.get("mode")!="guest" or not s.get("connected",false) or not s.get("world_ready",false) or not menu.session.has_method("request_view"):return
	var wanted:int=_advertised(s)
	var now:int=Time.get_ticks_msec()
	if _fresh(s,v) and requested_revision!=-2:return
	if requested_revision==wanted and now-requested_at<1300:return
	requested_revision=wanted;requested_at=now
	menu.session.request_view("economy")

func _actor_projection(s:Dictionary,v:Dictionary)->Dictionary:
	var actor:Dictionary=v.duplicate(true)
	var public_actor:Variant=s.get("actor",{})
	if public_actor is Dictionary and public_actor.get("id")==v.get("actor_id"):
		actor["id"]=v["actor_id"];actor["class_id"]=public_actor.get("class_id","")
	return actor

func _item(v:Dictionary,id:String)->Dictionary:
	for entry in v.get("inventory",[]):
		if entry is Dictionary and entry.get("id")==id and entry.get("owner_id")==v.get("actor_id"):return entry
	return {}
func _equipped(v:Dictionary,slot:String)->Dictionary:
	var entry:Variant=v.get("equipment",{}).get(slot,{})
	return entry if entry is Dictionary and entry.get("owner_id")==v.get("actor_id") else {}
func _product(v:Dictionary,slot:String)->Dictionary:
	var catalog:Variant=v.get("shop_catalog",[])
	if not catalog is Array:return {}
	for entry in catalog:
		if entry is Dictionary and entry.get("slot")==slot and entry.get("currency")=="gold" and entry.get("price") is int and int(entry["price"])>0:return entry
	return {}

func _legal(s:Dictionary,v:Dictionary,entry:Dictionary)->bool:
	if s.get("mode")!="guest" or not s.get("connected",false) or not _fresh(s,v) or _busy(s):return false
	var action:String=str(entry.get("action",""))
	if not action in s.get("supported_actions",[]):return false
	var args:Dictionary=entry.get("args",{})
	match action:
		"equip":
			var item:=_item(v,str(args.get("item_id","")))
			var actor:=_actor_projection(s,v)
			return not item.is_empty() and actor.get("id")==v.get("actor_id") and ui.Economy!=null and str(ui.Economy.equip_rejection(actor,item)).is_empty()
		"unequip":
			var item:=_equipped(v,str(args.get("slot","")))
			return not item.is_empty() and item.get("id")==entry.get("expected_item")
		"buy_gear":
			var product:=_product(v,str(args.get("slot","")))
			return not product.is_empty() and product.get("price")==entry.get("expected_price") and int(v.get("gold",-1))>=int(product["price"])
	return false

func _dispatch(entry:Dictionary)->void:
	# Re-resolve the exact fresh actor-owned row and quoted product at the
	# single actual click, never trust old cached controls or a client price.
	var s:Dictionary=menu._status();var v:=_view(s)
	if menu.page!="guest" or menu.guest_section!=section or not _legal(s,v,entry):
		menu._error({"error":"Данные изменились или действие недоступно. Дождитесь подтверждённого обновления."},"Действие недоступно.")
		refresh(s);return
	menu._submit(str(entry["action"]),entry["args"])

func _action(parent:Control,label:String,meta:String,action:String,args:Dictionary,expected_item:String="",expected_price:int=-1)->Button:
	var entry:Dictionary={"action":action,"args":args.duplicate(true),"expected_item":expected_item,"expected_price":expected_price}
	var b:Button=menu._button(parent,label,meta,func():_dispatch(entry),104,34,menu.TEAL)
	entry["button"]=b;controls.append(entry)
	return b

func _empty_view()->void:
	ui._clear(rows);controls.clear();has_rendered=false
	ui._text(rows,"Здесь появятся только подтверждённые предметы этого героя.",16,menu.MUTED,true)
func refresh(s:Dictionary)->void:
	if not is_instance_valid(rows) or not is_instance_valid(status_label):return
	var v:=_view(s);_request(s,v)
	if v.is_empty():
		wallet_label.text="Ожидаем подтверждённый кошелёк…"
		status_label.text="Личные данные ещё не подтверждены хозяином."
		if has_rendered or rows.get_child_count()==0:_empty_view()
		return
	wallet_label.text="%s зол. · %s кр. · ГС %s · в сумке %d"%[ui._fmt(v.get("gold",0)),ui._fmt(v.get("crystals",0)),ui._fmt(v.get("gear_score",0)),v["inventory"].size()]
	if bool(s.get("pending_save",false)):status_label.text="Сохранение хоста ожидает подтверждения · показаны последние подтверждённые данные."
	elif not _fresh(s,v):status_label.text="Обновляем подтверждённые данные · действия временно недоступны."
	elif _busy(s):status_label.text="Действие ещё выполняется · новые покупки и смена экипировки после завершения."
	else:status_label.text="Подтверждённое имущество вашего героя · изменения только на хозяине."
	if not has_rendered or rendered_view!=v or rendered_page!=page_index:
		# Never replace a pressed row merely because an unrelated view arrives.
		# Callback also checks the actual current revision and ownership.
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			rendered_view=v.duplicate(true);has_rendered=true
			_render(s,v);rendered_page=page_index
	for entry in controls:
		var b:Button=entry.get("button")
		if is_instance_valid(b):b.disabled=not _legal(s,v,entry)

func _render(s:Dictionary,v:Dictionary)->void:
	var last_scroll:int=scroll.scroll_vertical
	ui._clear(rows);controls.clear()
	if section=="inventory":_inventory(s,v)
	elif section=="shop":_shop(v)
	scroll.set_deferred("scroll_vertical",last_scroll)

func _inventory(s:Dictionary,v:Dictionary)->void:
	ui._text(rows,"Экипировка",20,menu.GOLD)
	var gear:=GridContainer.new();gear.columns=2;gear.add_theme_constant_override("h_separation",5);gear.add_theme_constant_override("v_separation",5);rows.add_child(gear)
	for slot in ui.SLOT_KEYS:
		var item:=_equipped(v,str(slot));var c:PanelContainer=ui._panel(gear,Color("17242b"),Color("4e605f"),4);c.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var row:HBoxContainer=ui._h(c,5)
		if not item.is_empty():ui._item_icon(row,item,36)
		var col:VBoxContainer=ui._v(row,1);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(col,str(ui.SLOT_NAMES.get(slot,slot)),14,menu.MUTED)
		if item.is_empty():ui._text(col,"Пусто",16,menu.MUTED)
		else:
			var title:Label=ui._text(col,str(item.get("name","Предмет")),16,ui._rarity_color(ui._rarity(item)),true)
			title.tooltip_text=ui._item_details(item)
			var b:=_action(row,"Снять","unequip:"+str(slot),"unequip",{"slot":str(slot)},str(item["id"]))
			b.set_meta("coop_physical_item_id",str(item["id"]))
	ui._line(rows)
	var inv:Array=v["inventory"];var pages:int=maxi(1,ceili(float(inv.size())/PAGE_SIZE))
	page_index=clampi(page_index,0,pages-1)
	var head:HBoxContainer=ui._h(rows,5)
	ui._text(head,"Сумка · %d предметов"%inv.size(),20,menu.GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var prev:Button=menu._button(head,"‹","inventory_prev",func():page_index=maxi(0,page_index-1);refresh(menu._status()),36,30,menu.MUTED);prev.disabled=page_index==0
	ui._text(head,"%d / %d"%[page_index+1,pages],15,menu.MUTED)
	var next:Button=menu._button(head,"›","inventory_next",func():page_index=mini(pages-1,page_index+1);refresh(menu._status()),36,30,menu.MUTED);next.disabled=page_index>=pages-1
	if inv.is_empty():ui._text(rows,"Сумка пуста.",16,menu.MUTED);return
	for i in range(page_index*PAGE_SIZE,mini(inv.size(),(page_index+1)*PAGE_SIZE)):
		var it:Dictionary=inv[i];var c:PanelContainer=ui._panel(rows,Color("17242b"),Color("4e605f"),4)
		var row:HBoxContainer=ui._h(c,7);ui._item_icon(row,it,40)
		var col:VBoxContainer=ui._v(row,1);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var title:Label=ui._text(col,str(it.get("name","Предмет")),17,ui._rarity_color(ui._rarity(it)),true);title.tooltip_text=ui._item_details(it)
		ui._text(col,"%s · ур. %s · +%s"%[ui.SLOT_NAMES.get(it.get("slot",""),it.get("slot","")),it.get("level","—"),it.get("upgrade",0)],14,menu.MUTED)
		var b:=_action(row,"Надеть","equip:"+str(it["id"]),"equip",{"item_id":str(it["id"])},str(it["id"]))
		b.set_meta("coop_physical_item_id",str(it["id"]))
		var actor:=_actor_projection(s,v)
		if ui.Economy!=null:
			var reason:String=str(ui.Economy.equip_rejection(actor,it))
			if not reason.is_empty():b.tooltip_text=reason
		else:b.tooltip_text=ui._item_details(it)

func _shop(v:Dictionary)->void:
	ui._text(rows,"Оружейная лавка · золото",20,menu.GOLD)
	ui._text(rows,"Цена и ассортимент подтверждены хозяином. Покупка случайного предмета; настоящих платежей нет.",15,menu.MUTED,true)
	var catalog:Variant=v.get("shop_catalog",[])
	if not catalog is Array or catalog.is_empty():ui._text(rows,"Ассортимент ещё не подтверждён хозяином.",16,menu.MUTED);return
	var grid:=GridContainer.new();grid.columns=2;grid.add_theme_constant_override("h_separation",6);grid.add_theme_constant_override("v_separation",5);rows.add_child(grid)
	for p in catalog:
		if not p is Dictionary:continue
		var slot:String=str(p.get("slot",""));var product:=_product(v,slot)
		if product.is_empty():continue
		var c:PanelContainer=ui._panel(grid,Color("211e2a"),Color("746e46"),4);c.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var row:HBoxContainer=ui._h(c,5)
		# This is the existing generic catalog slot icon, not a received item.
		ui._item_icon(row,{"slot":slot,"rarity":1},38)
		var col:VBoxContainer=ui._v(row,1);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(col,str(product.get("name",ui.SLOT_NAMES.get(slot,slot))),16,menu.IVORY,true)
		var chance:Variant=product.get("weights",[])
		if chance is Array and chance.size()>=4:ui._text(col,"%s%% необыч. · %s%% редк. · %s%% эпич."%[chance[1],chance[2],chance[3]],13,menu.MUTED,true)
		var price:int=int(product["price"])
		var b:=_action(row,"%s зол."%ui._fmt(price),"shop_buy:"+slot,"buy_gear",{"slot":slot},"",price)
		b.tooltip_text="Купить один предмет по подтверждённому каталогу. Хозяин проверяет цену и сохранение."
