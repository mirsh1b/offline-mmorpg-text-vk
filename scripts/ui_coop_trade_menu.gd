extends RefCounted
## Direct trade presentation only. Both human roles use the same host-authored
## revision/consent model; no local transfer, wallet edit, reward or receipt.
const Trade=preload("res://scripts/peer_trade.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Economy=preload("res://scripts/economy.gd")
const PAGE_SIZE:=8
var ui
var menu
var body:VBoxContainer
var offer_status:Label
var wallet:Label
var own_rows:VBoxContainer
var peer_rows:VBoxContainer
var own_accept:Label
var peer_accept:Label
var own_gold:Label
var peer_gold:Label
var bag_rows:VBoxContainer
var bag_scroll:ScrollContainer
var search:LineEdit
var gold_input:LineEdit
var selected_label:Label
var receipt_label:Label
var receipt_input:LineEdit
var status_label:Label
var open_button:Button
var edit_button:Button
var accept_button:Button
var cancel_button:Button
var clear_button:Button
var receipt_button:Button
var latest_button:Button
var last_consent_offer:String=""
var prev_button:Button
var next_button:Button
var page_label:Label
var bag_buttons:Dictionary={}
var offer:Dictionary={}
var offer_generation:int=-1
var has_view:bool=false
var draft_ids:Array=[]
var draft_gold:String="0"
var last_receipt:Dictionary={}
var local_message:String=""
var inventory_page:int=0
var item_filter:String=""
var rendered_offer:String=""
var rendered_inventory:String=""
var rendered_page:int=-1
var rendered_filter:String=""
var seen_guest_response:String=""
var last_view_request:int=-10000
var last_confirmed_view:int=-10000
const OFFER_RECHECK_MS:=4000
var last_economy_request:int=-10000
var pending_seq:int=0
var pending_action:String=""
var calling:bool=false
var refreshing:bool=false

func _init(owner,coop_menu)->void:
	ui=owner;menu=coop_menu

func _active()->bool:
	return menu.trade_ui==self and is_instance_valid(body) and is_instance_valid(menu.overlay) and menu.overlay.visible and (menu.page=="host_trade" or (menu.page=="guest" and menu.guest_section=="trade"))

func _button(parent:Control,text:String,key:String,callback:Callable,width:int=0,height:int=37,color:Color=Color("78c9c4"))->Button:
	var b:Button=menu._button(parent,text,"trade_"+key,callback,width,height,color)
	return b

func mount(parent:Control)->void:
	body=ui._v(parent,5);body.set_meta("coop_trade_panel",true)
	offer_status=ui._text(body,"Ожидаем текущее предложение хозяина…",16,menu.GOLD,true)
	var pair:HBoxContainer=ui._h(body,8)
	var left:PanelContainer=ui._panel(pair,Color("17242b"),Color("4e605f"),6);left.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var right:PanelContainer=ui._panel(pair,Color("211e2a"),Color("746e46"),6);right.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var lv:VBoxContainer=ui._v(left,3);var rv:VBoxContainer=ui._v(right,3)
	ui._text(lv,"ВАШЕ ПРЕДЛОЖЕНИЕ",17,menu.GOLD)
	ui._text(rv,"ПРЕДЛОЖЕНИЕ ПАРТНЁРА",17,menu.GOLD)
	own_accept=ui._text(lv,"",15,menu.MUTED,true);peer_accept=ui._text(rv,"",15,menu.MUTED,true)
	own_gold=ui._text(lv,"",15,menu.GOLD);peer_gold=ui._text(rv,"",15,menu.GOLD)
	var h:int=clampi(roundi(ui.get_viewport_rect().size.y*.13),92,150)
	own_rows=_scroll_rows(lv,h);peer_rows=_scroll_rows(rv,h)
	ui._line(body)
	var draft:HBoxContainer=ui._h(body,6)
	wallet=ui._text(draft,"Подтверждённое имущество…",16,menu.GOLD,true);wallet.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(draft,"Золото в предложении:",15,menu.IVORY)
	gold_input=LineEdit.new();gold_input.text="0";gold_input.max_length=13;gold_input.custom_minimum_size=Vector2(128,34);gold_input.add_theme_font_size_override("font_size",19)
	gold_input.set_meta("coop_trade_gold_draft",true);draft.add_child(gold_input)
	gold_input.text_changed.connect(func(value:String):
		draft_gold=value;var st:Dictionary=menu._status();_render_offer(st);_buttons(st,_owned(st))
	)
	clear_button=_button(draft,"Очистить","clear_draft",_clear_draft,100,34,menu.MUTED)
	var filters:HBoxContainer=ui._h(body,6)
	selected_label=ui._text(filters,"Выбрано 0/8",15,menu.TEAL)
	search=LineEdit.new();search.placeholder_text="Поиск по своей сумке";search.max_length=48;search.custom_minimum_size.y=33;search.size_flags_horizontal=Control.SIZE_EXPAND_FILL;search.set_meta("coop_trade_item_filter",true);filters.add_child(search)
	search.text_changed.connect(func(value:String):
		item_filter=value;inventory_page=0;_rerender_bag()
	)
	prev_button=_button(filters,"‹","prev",func():inventory_page=maxi(0,inventory_page-1);_rerender_bag(),35,32,menu.MUTED)
	page_label=ui._text(filters,"1 / 1",15,menu.MUTED)
	next_button=_button(filters,"›","next",func():inventory_page+=1;_rerender_bag(),35,32,menu.MUTED)
	bag_scroll=ScrollContainer.new();bag_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;bag_scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	bag_scroll.custom_minimum_size.y=clampi(roundi(ui.get_viewport_rect().size.y*.20),128,205);body.add_child(bag_scroll)
	bag_rows=ui._v(bag_scroll,3);bag_rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL;bag_rows.set_meta("coop_trade_owned_bag",true)
	var actions:HBoxContainer=ui._h(body,6)
	open_button=_button(actions,"Начать обмен","open",func():_click("trade_open"),0,42,menu.TEAL)
	edit_button=_button(actions,"Сохранить предложение","edit",func():_click("trade_edit"),0,42,menu.TEAL)
	accept_button=_button(actions,"Подтвердить обмен","consent",func():_click("trade_consent"),0,42,menu.GOLD)
	cancel_button=_button(actions,"Отменить обмен","cancel",func():_click("trade_cancel"),0,42,menu.MUTED)
	var receipts:HBoxContainer=ui._h(body,6)
	receipt_label=ui._text(receipts,"Подтверждённая квитанция появится после записи обмена.",15,menu.GREEN,true);receipt_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	receipt_input=LineEdit.new();receipt_input.placeholder_text="ID квитанции";receipt_input.max_length=40;receipt_input.custom_minimum_size=Vector2(158,32);receipts.add_child(receipt_input)
	receipt_button=_button(receipts,"По ID","receipt",func():_click("trade_receipt"),72,34,menu.MUTED)
	latest_button=_button(receipts,"Последняя","latest_receipt",func():_click("trade_latest_receipt"),100,34,menu.TEAL)
	receipt_input.text_changed.connect(func(_value:String):_buttons(menu._status(),_owned(menu._status())))
	status_label=ui._text(body,"",15,menu.MUTED,true);status_label.set_meta("coop_trade_status",true)
	refresh(menu._status())

func _scroll_rows(parent:Control,height:int)->VBoxContainer:
	var scroll:=ScrollContainer.new();scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y=height;scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL;parent.add_child(scroll)
	var rows:VBoxContainer=ui._v(scroll,3);rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	return rows

func _available(s:Dictionary)->bool:
	return s.get("mode") in ["host","guest"] and bool(s.get("connected",false)) and bool(s.get("world_ready",false)) and bool(s.get("trade_available",false)) and not bool(s.get("pending_save",false))
func _pending(s:Dictionary)->bool:return calling or pending_seq>0 or bool(s.get("pending_command",false))
func _busy(s:Dictionary)->bool:
	var a:Variant=s.get("activity",{})
	return not a is Dictionary or bool(a.get("busy",false)) or not a.get("active",{}).is_empty() or not str(a.get("clock_error","")).is_empty()
func _id(s:Dictionary)->String:return str(s.get("actor_id",""))
func _peer(s:Dictionary)->String:
	if s.get("mode")=="guest":return "player"
	var a:Variant=s.get("guest_actor",{})
	return str(a.get("id","")) if a is Dictionary else ""
func _generation(s:Dictionary)->int:return int(s.get("trade_revision",-1))
func _fresh(s:Dictionary)->bool:return _available(s) and has_view and offer_generation==_generation(s)
func _money(v:Variant)->bool:return v is int and v>=0 and v<=Economy.MAX_BALANCE

func _owned(s:Dictionary)->Dictionary:
	# The host reads only its actual local canonical bag, never the guest's.
	# Guest inventory must be the exact current confirmed economy projection.
	if not _available(s):return {}
	var actor_id:String=_id(s);var a:Variant={}
	if s.get("mode")=="host":
		if actor_id!="player" or not is_instance_valid(ui.game):return {}
		a=ui.game.player
		if not a is Dictionary or a.get("id")!=actor_id:return {}
	else:
		var views:Variant=s.get("views",{});var versions:Variant=s.get("view_revisions",{})
		if not views is Dictionary or not versions is Dictionary or int(s.get("economy_revision",-1))<0 or int(versions.get("economy",-2))!=int(s.get("economy_revision",-1)):return {}
		a=views.get("economy",{})
		if not a is Dictionary or a.get("actor_id")!=actor_id:return {}
	if not a.get("inventory") is Array or not a.get("equipment") is Dictionary or not _money(a.get("gold")):return {}
	var seen:Dictionary={};var bag:Array=[]
	for it in a["inventory"]+a["equipment"].values():
		if not it is Dictionary:return {}
		if it.is_empty():
			if it in a["inventory"]:return {}
			continue
		if not it.get("id") is String or it.id.is_empty() or (it.has("owner_id") and it.get("owner_id")!=actor_id) or seen.has(it.id):return {}
		seen[it.id]=true
	for it in a["inventory"]:
		if Trade._tradeable(it,actor_id):bag.append(it)
	return {"actor_id":actor_id,"gold":a["gold"],"items":bag,"bag_count":a["inventory"].size()}

func _request_inventory(s:Dictionary,owned:Dictionary)->void:
	if s.get("mode")!="guest" or not _available(s) or not menu.session.has_method("request_view") or not owned.is_empty():return
	var now:int=Time.get_ticks_msec()
	if now-last_economy_request<1200:return
	last_economy_request=now;menu.session.request_view("economy")

func _own_side(o:Dictionary,s:Dictionary)->Dictionary:
	return o.get("give_a",{}) if o.get("actor_a")==_id(s) else o.get("give_b",{})
func _other_side(o:Dictionary,s:Dictionary)->Dictionary:
	return o.get("give_b",{}) if o.get("actor_a")==_id(s) else o.get("give_a",{})
func _accepted(o:Dictionary,s:Dictionary,own:bool)->bool:
	var is_a:bool=o.get("actor_a")==_id(s)
	return bool(o.get("accepted_a",false)) if is_a==own else bool(o.get("accepted_b",false))
func _ids(side:Dictionary)->Array:
	var out:Array=[]
	for it in side.get("items",[]):
		if it is Dictionary and it.get("id") is String:out.append(it.id)
	out.sort();return out
func _side_shape(side:Variant,own:bool)->bool:
	if not side is Dictionary or side.size()!=2 or not _money(side.get("gold")) or not side.get("items") is Array or side.items.size()>Trade.MAX_ITEMS:return false
	var seen:Dictionary={}
	for it in side.items:
		if not it is Dictionary or not it.get("name") is String or not it.get("slot") in Economy.SLOTS or not it.get("level") is int or not it.get("rarity") is int or not it.get("stats") is Dictionary:return false
		if own:
			if not it.get("id") is String or it.id.is_empty() or seen.has(it.id):return false
			seen[it.id]=true
		elif it.has("id") or it.has("owner_id") or it.has("origin_owner") or it.has("origin_raw_id"):return false
	return true

func _valid_offer(raw:Variant,s:Dictionary)->bool:
	if not raw is Dictionary:return false
	if raw.is_empty():return true
	var viewer:String=_id(s);var peer:String=_peer(s)
	if viewer.is_empty() or peer.is_empty() or viewer==peer or not viewer in [raw.get("actor_a"),raw.get("actor_b")] or not peer in [raw.get("actor_a"),raw.get("actor_b")]:return false
	if not Trade._offer_id(raw.get("offer_id")) or not raw.get("revision") is int or raw.revision<1 or not Trade._hex(raw.get("digest"),64):return false
	for field in ["accepted_a","accepted_b","assets_current","can_accept"]:
		if not raw.get(field) is bool:return false
	if not raw.get("give_a") is Dictionary or not raw.get("give_b") is Dictionary:return false
	return _side_shape(_own_side(raw,s),true) and _side_shape(_other_side(raw,s),false)

func _adopt_offer(raw:Variant,s:Dictionary,generation:int)->void:
	if not _available(s) or generation!=_generation(s) or not _valid_offer(raw,s):
		has_view=false;return
	var old_id:String=str(offer.get("offer_id",""));var old_rev:int=int(offer.get("revision",0));var old_digest:String=str(offer.get("digest",""))
	offer=raw.duplicate(true);has_view=true;offer_generation=generation;last_confirmed_view=Time.get_ticks_msec()
	if offer.is_empty():
		draft_ids.clear();draft_gold="0";gold_input.text="0"
		if not old_id.is_empty() and last_receipt.get("offer_id")!=old_id:local_message="Предложение закрыто. Обмен не считаем выполненным без квитанции."
	elif old_id!=offer.offer_id or old_rev!=offer.revision or old_digest!=offer.digest:
		# A fresh server revision, not a local toggle, resets both badges.
		# Never carry a draft or an old explicit consent into changed terms.
		var side:Dictionary=_own_side(offer,s)
		draft_ids=_ids(side);draft_gold=str(side.gold);gold_input.text=draft_gold
		if not old_id.is_empty() and old_id==offer.offer_id:local_message="Условия изменены. Проверьте новое предложение; старые согласия не действуют."
		rendered_inventory=""

func _receipt_valid(r:Variant,s:Dictionary)->bool:
	if not r is Dictionary or not r.get("id") is String or not r.id.begins_with("peer_trade:") or not r.get("seq") is int or r.seq<1 or r.id!="peer_trade:%d"%r.seq:return false
	if not _id(s) in [r.get("actor_a"),r.get("actor_b")] or not _peer(s) in [r.get("actor_a"),r.get("actor_b")] or r.get("actor_a")==r.get("actor_b") or not Trade._hex(r.get("receipt_digest"),64):return false
	if not _money(r.get("own_gold_before")) or not _money(r.get("own_gold_after")):return false
	for side in [r.get("give_a"),r.get("give_b")]:
		if not side is Dictionary or not _money(side.get("gold")) or not side.get("items") is Array or side.items.size()>Trade.MAX_ITEMS:return false
	return true

func _adopt_result(r:Variant,s:Dictionary,generation:int)->void:
	if not r is Dictionary or r.is_empty():return
	if not r.get("ok",false):
		local_message=_error_text(str(r.get("error","unavailable")));has_view=false
		return
	if r.has("receipt") and _receipt_valid(r.receipt,s):
		last_receipt=r.receipt.duplicate(true)
		receipt_input.text=str(last_receipt.id)
		if not last_consent_offer.is_empty() and last_receipt.get("offer_id")!=last_consent_offer:
			local_message="Получена более ранняя квитанция. Текущий обмен ещё не подтверждён."
		else:local_message="Квитанция подтверждена хозяином. Повторной передачи нет." if r.get("already_committed",false) else "Подтверждённая квитанция обмена получена."
		if r.get("committed",false):has_view=false
	if r.has("latest_receipt") and _receipt_valid(r.latest_receipt,s):
		# Optional read-only capability in a combined core. It is not a
		# mutation/consent, and receipt identity is checked before display.
		last_receipt=r.latest_receipt.duplicate(true);receipt_input.text=str(last_receipt.id)
	if r.has("offer"):
		_adopt_offer(r.offer,s,generation)
		if _fresh(s) and not offer.is_empty() and _accepted(offer,s,true):local_message="Ваше согласие принято для текущей редакции. Передача ещё не подтверждена."
	elif r.get("cancelled",false):
		offer={};has_view=false;draft_ids.clear();draft_gold="0";gold_input.text="0";local_message="Предложение отменено, передачи не было."

func _error_text(code:String)->String:
	match code:
		"stale_offer","assets_changed":return "Условия или имущество изменились. Обновите предложение и подтвердите заново."
		"save_failed":return "Запись не удалась. Хозяин вернул имущество и золото; оба согласия сброшены."
		"commit_indeterminate":return "Исход сохранения не подтверждён. Не повторяйте обмен; требуется проверка после перезапуска хозяина."
		"invalid_assets","invalid_custody":return "Выбранное имущество недоступно для обмена."
		"no_receipt":return "Для этой пары пока нет сохранённой квитанции."
		"trade_busy":return "У этой пары уже есть предложение. Обновляем его."
		"trade_limit":return "Предел обмена достигнут."
		"unavailable","trade_unavailable","invalid_offer","invalid_pair":return "Обмен сейчас недоступен. Проверьте соединение и текущее состояние."
	return "Хозяин отклонил запрос: "+code

func _read_guest(s:Dictionary)->void:
	if s.get("mode")!="guest":return
	var r:Variant=s.get("trade_response",{})
	var revision:int=int(s.get("trade_response_revision",-1))
	var last_ack:Variant=s.get("last_ack",{})
	# Exact repeated view responses have identical terms/digest but a new
	# authenticated request sequence. Never treat an ordinary command ACK
	# or an older cache as a fresh trade response.
	if last_ack is Dictionary and last_ack.get("trade_revision")==revision and last_ack.get("request_seq") is int and r is Dictionary and not r.is_empty() and (revision==_generation(s) or r.has("receipt")):
		var key:String=Worker.digest([last_ack.request_seq,revision,r])
		if key!=seen_guest_response:
			seen_guest_response=key;_adopt_result(r,s,revision)
	if pending_seq>0 and not bool(s.get("pending_command",false)):
		var ack:Variant=s.get("last_ack",{})
		if not ack is Dictionary or ack.get("request_seq")!=pending_seq:
			if pending_action!="trade_view":local_message="Ответ не подтверждён. Не повторяем запрос автоматически; проверьте текущее предложение или квитанцию."
			has_view=false
		elif not ack.get("ok",false):
			local_message=_error_text(str(ack.get("error","unavailable")));has_view=false
		pending_seq=0;pending_action=""

func _send(action:String,args:Dictionary,quiet:bool=false)->void:
	if not _active() or calling:return
	var s:Dictionary=menu._status()
	if not _available(s) or _pending(s) or not action in s.get("trade_actions",[]):return
	calling=true
	if s.get("mode")=="host":
		var r:Dictionary=menu.session.host_trade(action,args)
		var after:Dictionary=menu._status()
		if _active():_adopt_result(r,after,_generation(after))
	else:
		var r:Dictionary=menu.session.submit(action,args)
		if r.get("ok",false) and r.get("request_seq") is int:
			pending_seq=r.request_seq;pending_action=action
			if not quiet:local_message="Запрос отправлен хозяину; результат ещё не подтверждён."
		else:
			if not quiet:local_message=_error_text(str(r.get("error","unavailable")))
	calling=false
	if not refreshing:refresh(menu._status())

func _request_offer(s:Dictionary)->void:
	if not _available(s) or _pending(s):return
	var now:int=Time.get_ticks_msec()
	# Actual assets can change without a proposal revision (e.g. gameplay or
	# passive market settlement). Re-check an active proposal on a bounded
	# 4-second cadence, never heartbeat-spam or auto-submit a consent.
	if _fresh(s) and (offer.is_empty() or now-last_confirmed_view<OFFER_RECHECK_MS):return
	if now-last_view_request<850:return
	last_view_request=now;_send("trade_view",{},true)

func _draft_value()->int:
	var t:String=draft_gold.strip_edges()
	if t.is_empty():return 0
	if not t.is_valid_int() or t.begins_with("-") or t.begins_with("+"):return -1
	var value:int=int(t)
	return value if _money(value) else -1
func _dirty(s:Dictionary)->bool:
	if offer.is_empty():return false
	var ids:Array=draft_ids.duplicate();ids.sort()
	var side:Dictionary=_own_side(offer,s)
	return ids!=_ids(side) or _draft_value()!=side.get("gold")
func _draft_valid(owned:Dictionary)->bool:
	if owned.is_empty() or draft_ids.size()>Trade.MAX_ITEMS or _draft_value()<0 or _draft_value()>owned.gold:return false
	var available:Dictionary={}
	for it in owned.items:available[it.id]=true
	for id in draft_ids:
		if not available.has(id):return false
	return true

func _allowed(action:String,s:Dictionary,owned:Dictionary)->bool:
	if not _active() or not _available(s) or _pending(s) or not action in s.get("trade_actions",[]):return false
	if action=="trade_receipt":
		var id:String=receipt_input.text.strip_edges()
		return id.begins_with("peer_trade:") and id.trim_prefix("peer_trade:").is_valid_int() and int(id.trim_prefix("peer_trade:"))>0
	if action=="trade_latest_receipt":return true
	if not _fresh(s):return false
	if action=="trade_open":return offer.is_empty() and not owned.is_empty() and not _busy(s)
	if offer.is_empty():return false
	if action=="trade_cancel":return true
	if _busy(s) or not _draft_valid(owned):return false
	if action=="trade_edit":return _dirty(s)
	if action=="trade_consent":return Time.get_ticks_msec()-last_confirmed_view<OFFER_RECHECK_MS and not _dirty(s) and offer.assets_current and offer.can_accept and not _accepted(offer,s,true)
	return false

func _click(action:String)->void:
	var s:Dictionary=menu._status();var owned:Dictionary=_owned(s)
	if not _allowed(action,s,owned):
		local_message="Данные изменились или действие недоступно. Дождитесь актуального предложения."
		refresh(s);return
	var args:Dictionary={}
	match action:
		"trade_edit":args={"offer_id":offer.offer_id,"revision":offer.revision,"item_ids":draft_ids.duplicate(),"gold":_draft_value()}
		"trade_consent":
			last_consent_offer=offer.offer_id
			args={"offer_id":offer.offer_id,"revision":offer.revision,"digest":offer.digest}
		"trade_cancel":args={"offer_id":offer.offer_id,"revision":offer.revision}
		"trade_receipt":args={"receipt_id":receipt_input.text.strip_edges()}
	_send(action,args)

func _clear_draft()->void:
	var s:Dictionary=menu._status()
	if not _fresh(s) or offer.is_empty() or _pending(s):return
	draft_ids.clear();draft_gold="0";gold_input.text="0";_render_offer(s);_buttons(s,_owned(s))
func _toggle_item(id:String)->void:
	var s:Dictionary=menu._status();var owned:Dictionary=_owned(s)
	if not _fresh(s) or offer.is_empty() or _pending(s) or _busy(s) or owned.is_empty():return
	var found:bool=false
	for it in owned.items:
		if it.id==id:found=true;break
	if not found:return
	if id in draft_ids:draft_ids.erase(id)
	elif draft_ids.size()<Trade.MAX_ITEMS:draft_ids.append(id)
	_render_offer(s);_buttons(s,owned)

func _item_text(it:Dictionary)->String:
	return "%s · ур. %s · %s · +%s"%[it.get("name","Предмет"),it.get("level","—"),ui._rarity_name(ui._rarity(it)),it.get("upgrade",0)]
func _item_tip(it:Dictionary)->String:
	# Only actual selected display fields. Do not invent a missing sell price,
	# estimate market value, or use local actor stats for the other party.
	var lines:PackedStringArray=[_item_text(it),str(ui.SLOT_NAMES.get(it.get("slot",""),it.get("slot","")))]
	for key in it.get("stats",{}):lines.append("%s: %s"%[ui._stat_name(key),ui._stat_value(key,it.stats[key])])
	if not str(it.get("set_name","")).is_empty():lines.append(str(it.set_name))
	var affix:Variant=it.get("special_affix",{})
	if affix is Dictionary and not str(affix.get("name","")).is_empty():lines.append(str(affix.name))
	return "\n".join(lines)

func _offered_rows(rows:VBoxContainer,side:Dictionary)->void:
	ui._clear(rows)
	if side.get("items",[]).is_empty():ui._text(rows,"Нет предметов",15,menu.MUTED);return
	for it in side.items:
		var r:HBoxContainer=ui._h(rows,5);ui._item_icon(r,it,34)
		var label:Label=ui._text(r,_item_text(it),15,ui._rarity_color(ui._rarity(it)),true);label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;label.tooltip_text=_item_tip(it)

func _render_offer(s:Dictionary)->void:
	var visible:bool=_fresh(s)
	var tag:String=Worker.digest([visible,offer if visible else {}])
	if tag!=rendered_offer:
		rendered_offer=tag
		if not visible or offer.is_empty():
			_offered_rows(own_rows,{});_offered_rows(peer_rows,{})
		else:
			_offered_rows(own_rows,_own_side(offer,s));_offered_rows(peer_rows,_other_side(offer,s))
	own_accept.text="—";peer_accept.text="—";own_gold.text="—";peer_gold.text="—"
	if not visible:
		offer_status.text="Ожидаем актуальные условия. Старое предложение скрыто.";return
	if offer.is_empty():
		offer_status.text="Нет активного предложения. Нажмите «Начать обмен».";return
	var own:Dictionary=_own_side(offer,s);var peer:Dictionary=_other_side(offer,s)
	own_accept.text="Вы подтвердили" if _accepted(offer,s,true) else "Вы ещё не подтвердили"
	peer_accept.text="Партнёр подтвердил" if _accepted(offer,s,false) else "Партнёр ещё не подтвердил"
	own_accept.add_theme_color_override("font_color",menu.GREEN if _accepted(offer,s,true) else menu.MUTED)
	peer_accept.add_theme_color_override("font_color",menu.GREEN if _accepted(offer,s,false) else menu.MUTED)
	own_gold.text="%s зол."%ui._fmt(own.gold);peer_gold.text="%s зол."%ui._fmt(peer.gold)
	var gift:bool=own.gold==0 and peer.gold==0 and (own.items.is_empty()!=peer.items.is_empty())
	var label:String="Подарок · без золота" if gift else "Обмен предметами / золотом"
	if own.items.is_empty() and peer.items.is_empty():label="Добавьте хотя бы один предмет"
	offer_status.text="%s · редакция %d · %s"%[label,offer.revision,"Проверены хозяином" if offer.assets_current else "Имущество изменилось — обновите условия"]
	if _dirty(s):offer_status.text+=" · Черновик ещё не передан"

func _rerender_bag()->void:
	var s:Dictionary=menu._status();var owned:Dictionary=_owned(s)
	_render_inventory(s,owned,true);_buttons(s,owned)

func _render_inventory(s:Dictionary,owned:Dictionary,force:bool=false)->void:
	if not is_instance_valid(bag_rows):return
	# A stale confirmed snapshot is not the current bag.
	var key:String=Worker.digest(owned)
	if not force and key==rendered_inventory and rendered_page==inventory_page and rendered_filter==item_filter:return
	rendered_inventory=key;rendered_filter=item_filter
	ui._clear(bag_rows);bag_buttons.clear()
	if owned.is_empty():
		rendered_page=0;inventory_page=0;page_label.text="—";prev_button.disabled=true;next_button.disabled=true
		ui._text(bag_rows,"Актуальная собственная сумка ещё недоступна.",15,menu.MUTED,true);return
	var found:Array=[];var query:String=item_filter.strip_edges().to_lower()
	for it in owned.items:
		if query.is_empty() or _item_text(it).to_lower().contains(query) or str(ui.SLOT_NAMES.get(it.slot,it.slot)).to_lower().contains(query):found.append(it)
	var pages:int=maxi(1,ceili(float(found.size())/PAGE_SIZE));inventory_page=clampi(inventory_page,0,pages-1);rendered_page=inventory_page
	page_label.text="%d / %d"%[inventory_page+1,pages];prev_button.disabled=inventory_page==0;next_button.disabled=inventory_page>=pages-1
	if found.is_empty():
		ui._text(bag_rows,"Нет подходящих предметов в сумке. Экипированные и недоступные предметы не включены.",15,menu.MUTED,true);return
	for i in range(inventory_page*PAGE_SIZE,mini(found.size(),(inventory_page+1)*PAGE_SIZE)):
		var it:Dictionary=found[i];var id:String=it.id
		var r:HBoxContainer=ui._h(bag_rows,5);ui._item_icon(r,it,36)
		var title:Label=ui._text(r,_item_text(it),16,ui._rarity_color(ui._rarity(it)),true);title.size_flags_horizontal=Control.SIZE_EXPAND_FILL;title.tooltip_text=_item_tip(it)
		var b:Button=_button(r,"Выбрать","item:"+id,func():_toggle_item(id),92,32,menu.TEAL)
		b.toggle_mode=true;b.set_meta("coop_trade_own_item_id",id);bag_buttons[id]=b
	bag_scroll.scroll_vertical=0

func _buttons(s:Dictionary,owned:Dictionary)->void:
	if not is_instance_valid(accept_button):return
	var editing:bool=_fresh(s) and not offer.is_empty() and not _pending(s) and not _busy(s) and not owned.is_empty()
	open_button.disabled=not _allowed("trade_open",s,owned);edit_button.disabled=not _allowed("trade_edit",s,owned)
	accept_button.disabled=not _allowed("trade_consent",s,owned);cancel_button.disabled=not _allowed("trade_cancel",s,owned)
	accept_button.text="Вы подтвердили" if _fresh(s) and not offer.is_empty() and _accepted(offer,s,true) and not _dirty(s) else "Подтвердить обмен"
	clear_button.disabled=not editing;gold_input.editable=editing
	receipt_button.disabled=not _allowed("trade_receipt",s,owned)
	latest_button.visible="trade_latest_receipt" in s.get("trade_actions",[])
	latest_button.disabled=not _allowed("trade_latest_receipt",s,owned)
	var draft_visible:bool=_fresh(s) and not offer.is_empty()
	selected_label.text="Выбрано %d/%d"%[draft_ids.size() if draft_visible else 0,Trade.MAX_ITEMS]
	wallet.text="Подтверждённая сумка недоступна" if owned.is_empty() else "Ваше золото: %s · доступно предметов %d/%d"%[ui._fmt(owned.gold),owned.items.size(),owned.bag_count]
	for id in bag_buttons:
		var b:Button=bag_buttons[id]
		if not is_instance_valid(b):continue
		b.disabled=not editing or (draft_ids.size()>=Trade.MAX_ITEMS and not id in draft_ids)
		b.set_pressed_no_signal(draft_visible and id in draft_ids);b.text="Убрать" if draft_visible and id in draft_ids else "Выбрать"
	gold_input.visible=draft_visible;clear_button.visible=draft_visible

func _receipt_text(s:Dictionary)->void:
	if last_receipt.is_empty() or not _receipt_valid(last_receipt,s):
		receipt_label.text="Подтверждённая квитанция появится после записи обмена.";return
	var sent:Dictionary=_own_side(last_receipt,s);var received:Dictionary=_other_side(last_receipt,s)
	receipt_label.text="СОХРАНЕНО · %s\nПередано: %d предм. / %s зол. · Получено: %d предм. / %s зол.\nВаш кошелёк: %s → %s зол."%[last_receipt.id,sent.items.size(),ui._fmt(sent.gold),received.items.size(),ui._fmt(received.gold),ui._fmt(last_receipt.own_gold_before),ui._fmt(last_receipt.own_gold_after)]

func revoke_if_needed(s:Dictionary)->void:
	# No new RPC or acknowledgement here. Render revocation immediately on
	# authenticated network signals, including pending save/disconnect.
	if not _active() or not is_instance_valid(own_rows) or not is_instance_valid(accept_button):return
	if not _available(s) or offer_generation!=_generation(s):has_view=false
	var owned:Dictionary=_owned(s)
	if not _fresh(s):_render_offer(s)
	if owned.is_empty():_render_inventory(s,{})
	_buttons(s,owned);_receipt_text(s)

func refresh(s:Dictionary)->void:
	if not _active() or refreshing or calling:return
	refreshing=true
	if not bool(s.get("connected",false)):
		offer={};has_view=false;draft_ids.clear();draft_gold="0";gold_input.text="0";last_receipt={};last_consent_offer="";receipt_input.text="";seen_guest_response="";last_confirmed_view=-10000;pending_seq=0;pending_action="";local_message="Партнёр отключён. Незавершённое предложение больше не действует."
	elif not _available(s):has_view=false
	_read_guest(s)
	var owned:Dictionary=_owned(s);_request_inventory(s,owned)
	_request_offer(s)
	# A host synchronous read may change the advertised revision.
	s=menu._status();owned=_owned(s)
	_render_offer(s);_render_inventory(s,owned);_buttons(s,owned);_receipt_text(s)
	if not _available(s):status_label.text="Хост сохраняет результат или обмен недоступен. Не повторяйте неподтверждённое действие. "+str(s.get("message",""))
	elif _pending(s):status_label.text="Ожидаем ответ хозяина. Ни одно согласие само по себе не означает передачу."
	elif not _fresh(s):status_label.text="Обновляем условия. "+local_message
	elif not offer.is_empty() and not _draft_valid(owned):status_label.text="Проверьте выбранные предметы и сумму: доступ только к собственной сумке. "+local_message
	else:status_label.text=local_message if not local_message.is_empty() else "Изменение условий сбрасывает оба согласия. Передача происходит только после двух подтверждений и сохранения хозяином."
	refreshing=false
