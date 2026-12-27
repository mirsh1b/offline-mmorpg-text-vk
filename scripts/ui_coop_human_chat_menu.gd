extends RefCounted
## Human chat only. NPC contextual replies remain in their original domain.
## All visible history is the host-confirmed scoped view, not Game.chat or
## guest-side optimistic text. Text is plain Label content, never BBCode.
const Chat=preload("res://scripts/coop_human_chat.gd")
const NAMES={"world":"Мир","direct":"Личное","guild":"Гильдия","party":"Группа"}
const PAGE_SIZE=24
var ui
var menu
var channel:String="world"
var recipient_id:String=""
var rows:VBoxContainer
var status_label:Label
var scope_label:Label
var recipient_choice:OptionButton
var input:LineEdit
var send_button:Button
var count_label:Label
var scroll:ScrollContainer
var tabs:Dictionary={}
var rendered:Dictionary={}
var contact_key:Array=[]
var displayed_scope:String=""
var draft_scope:String=""
var draft:String=""
var syncing:bool=false
var requested:int=-2
var asked_at:int=-10000
var page_from_latest:int=0
var request_seq:int=0
var pending_text:String=""
var pending_scope:String=""
var pending_channel:String=""
var local_ack:String=""
var shown_ack:String=""

func _init(owner,coop_menu)->void:
	ui=owner;menu=coop_menu

static func available(s:Dictionary)->bool:
	return s.get("mode") in ["host","guest"] and s.get("human_chat_actions",[]) is Array and "human_chat_send" in s["human_chat_actions"]

static func _received(s:Dictionary)->int:
	var versions:Variant=s.get("view_revisions",{})
	return int(versions.get("human_chat",-1)) if versions is Dictionary else -1

static func _advertised(s:Dictionary)->int:return int(s.get("human_chat_revision",-1))

static func _access(s:Dictionary)->bool:
	# Active combat/rest and paused world do not block genuine human chat.
	# An unresolved durable save/clock failure still blocks the transaction.
	return available(s) and bool(s.get("world_ready",false)) and _advertised(s)>=0 and not bool(s.get("human_chat_blocked",true)) and not bool(s.get("pending_save",false)) and str(s.get("activity",{}).get("clock_error","")).is_empty() and not str(s.get("actor_id","")).is_empty()

static func _view(s:Dictionary)->Dictionary:
	if not _access(s) or _received(s)!=_advertised(s):return {}
	var views:Variant=s.get("views",{})
	var v:Variant=views.get("human_chat",{}) if views is Dictionary else {}
	if not v is Dictionary or v.get("actor_id")!=s.get("actor_id") or v.get("revision")!=_received(s) or not v.get("seq") is int or not v.get("contacts") is Array or not v.get("channels") is Dictionary:return {}
	var seen:Array=[]
	for contact in v["contacts"]:
		if not contact is Dictionary or not contact.get("id") is String or contact["id"].is_empty() or contact["id"]==v["actor_id"] or contact["id"] in seen or not contact.get("nick") is String or not contact.get("online") is bool:return {}
		seen.append(contact["id"])
	for key in NAMES:
		var c:Variant=v["channels"].get(key)
		if not c is Dictionary or not c.get("can_send") is bool or not c.get("scope_key") is String or c["scope_key"].is_empty() or not c.get("rows") is Array:return {}
		for row in c["rows"]:
			if not row is Dictionary or not row.get("seq") is int or row["seq"]<1 or row["seq"]>v["seq"] or row.get("id")!="human_chat:%d"%row["seq"] or row.get("channel")!=key or not row.get("author_id") is String or not row.get("author_nick") is String or not row.get("text") is String or Chat.clean_text(row["text"])!=row["text"] or row["text"].is_empty() or not row.get("world_ms") is int or not row.get("own") is bool or row["own"]!=(row["author_id"]==v["actor_id"]):return {}
			if key=="direct" and (not row.get("recipient_id") is String or (row["author_id"]!=v["actor_id"] and row["recipient_id"]!=v["actor_id"])):return {}
	return v

func mount(parent:Control)->void:
	var box:VBoxContainer=ui._v(parent,4)
	status_label=ui._text(box,"Запрашиваем подтверждённый чат…",16,menu.MUTED,true);status_label.set_meta("coop_human_chat_status",true)
	var tab_row:HBoxContainer=ui._h(box,5)
	for key in NAMES:
		var c:String=key
		var b:Button=menu._button(tab_row,NAMES[c],"coop_human_chat_"+c,func():_switch(c),0,34,menu.TEAL)
		b.toggle_mode=true;b.set_pressed_no_signal(channel==c);tabs[c]=b
	var scope_row:HBoxContainer=ui._h(box,6)
	scope_label=ui._text(scope_row,"",15,menu.MUTED,true);scope_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	recipient_choice=OptionButton.new();recipient_choice.custom_minimum_size=Vector2(190,32);recipient_choice.set_meta("coop_human_chat_recipient",true)
	recipient_choice.item_selected.connect(func(index:int):
		if syncing or channel!="direct":return
		var v:Dictionary=_view(menu._status())
		var id:Variant=recipient_choice.get_item_metadata(index)
		if not id is String or not _has_contact(v,id):return
		recipient_id=id;page_from_latest=0;rendered={};_bind_draft("");refresh(menu._status())
	);scope_row.add_child(recipient_choice);recipient_choice.hide()
	scroll=ScrollContainer.new();scroll.set_meta("coop_human_chat_scroll",true);scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL;scroll.custom_minimum_size.y=clampi(roundi(ui.get_viewport_rect().size.y*.30),180,370)
	box.add_child(scroll);rows=ui._v(scroll,4);rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var compose:HBoxContainer=ui._h(box,6)
	input=LineEdit.new();input.placeholder_text="Сообщение реальному игроку…";input.max_length=Chat.MAX_CHARS;input.custom_minimum_size.y=38;input.size_flags_horizontal=Control.SIZE_EXPAND_FILL;input.set_meta("coop_human_chat_input",true);compose.add_child(input)
	input.text_changed.connect(func(value:String):
		if syncing:return
		draft=value;_update_composer(menu._status(),_view(menu._status()))
	)
	input.text_submitted.connect(func(_value:String):_send())
	send_button=menu._button(compose,"Отправить","coop_human_chat_send",_send,112,38,menu.GREEN)
	count_label=ui._text(box,"",14,menu.MUTED,true)
	refresh(menu._status())

func dispose()->void:
	tabs.clear();rendered={};contact_key=[];displayed_scope="";draft_scope="";draft="";pending_text="";pending_scope="";pending_channel="";request_seq=0;local_ack="";shown_ack=""
	rows=null;status_label=null;scope_label=null;recipient_choice=null;input=null;send_button=null;count_label=null;scroll=null

func _has_contact(v:Dictionary,id:String)->bool:
	for contact in v.get("contacts",[]):
		if contact.get("id")==id:return true
	return false

func _name(nick:Variant,id:String)->String:
	var safe:String=Chat.clean_text(nick)
	return safe if not safe.is_empty() else "Игрок · "+id

func _switch(which:String)->void:
	if not which in NAMES or channel==which:return
	channel=which;page_from_latest=0;rendered={};displayed_scope="";_bind_draft("")
	refresh(menu._status())

func _scope(v:Dictionary)->String:
	if v.is_empty() or not v["channels"].has(channel):return ""
	var key:String=v["channels"][channel]["scope_key"]
	if channel=="direct":
		if not _has_contact(v,recipient_id):return ""
		key+="#"+recipient_id
	return key

func _bind_draft(key:String)->void:
	# Same actor's own unsent draft may survive a brief pending generation
	# while the exact own scope is unchanged. Never carry it to new tenure.
	if key==draft_scope:return
	draft_scope=key;draft=""
	if is_instance_valid(input):
		syncing=true;input.text="";syncing=false

func _request(s:Dictionary,v:Dictionary)->void:
	if s.get("mode")!="guest" or not _access(s) or not bool(s.get("connected",false)) or not menu.session.has_method("request_view"):return
	var wanted:int=_advertised(s);var now:int=Time.get_ticks_msec()
	if not v.is_empty():return
	if requested==wanted and now-asked_at<1100:return
	requested=wanted;asked_at=now
	menu.session.request_view("human_chat")

func _redact()->void:
	# No history, contacts or pending displayed private snapshot survives a
	# live scope veto, even if a pointer is held. Only own unsent text remains
	# locally disabled until the identical confirmed scope returns.
	rendered={};contact_key=[];displayed_scope=""
	if is_instance_valid(rows):ui._clear(rows)
	if is_instance_valid(recipient_choice):
		syncing=true;recipient_choice.clear();recipient_choice.hide();syncing=false
	if is_instance_valid(scope_label):scope_label.text="Доступ к каналу подтверждается."
	if is_instance_valid(input):input.editable=false
	if is_instance_valid(send_button):send_button.disabled=true

func revoke_if_needed(s:Dictionary)->void:
	if not is_instance_valid(rows):return
	var v:Dictionary=_view(s)
	if v.is_empty() or (not displayed_scope.is_empty() and displayed_scope!=_scope(v)):_redact()

func _receipt(s:Dictionary)->Dictionary:
	var r:Variant=s.get("human_chat_receipt",{})
	if not r is Dictionary or r.get("durable")!=true or r.get("author_id")!=s.get("actor_id") or not r.get("seq") is int or r["seq"]<1 or r.get("id")!="human_chat:%d"%r["seq"] or not r.get("channel") in NAMES or not r.get("digest") is String or r["digest"].is_empty():return {}
	return r

func _ack(s:Dictionary)->void:
	if request_seq<=0:return
	var a:Variant=s.get("last_ack",{})
	if not a is Dictionary or a.get("request_seq")!=request_seq:
		# Network timeout is not a rejection or success. Preserve the own
		# draft and require an explicit new send after checking history.
		if not bool(s.get("pending_command",false)):
			local_ack="Ответ не подтверждён. Проверьте историю перед повторной отправкой.";request_seq=0;pending_text="";pending_scope="";pending_channel=""
		return
	if not a.get("ok",false):
		local_ack="Сообщение не отправлено: "+str(a.get("error","Хозяин отклонил запрос."));request_seq=0;pending_text="";pending_scope="";pending_channel="";return
	var r:Dictionary=_receipt(s)
	# Exact command ACK explicitly carries its durable chat receipt identity.
	# A previous own chat or ordinary game receipt is not a successful send.
	if not a.get("human_chat") is Dictionary or a["human_chat"]!=r or r.is_empty() or r.get("channel")!=pending_channel:return
	_finish(r)

func _finish(r:Dictionary)->void:
	if r.is_empty():return
	local_ack="Сообщение сохранено хозяином · № %d"%r["seq"];shown_ack=r["id"]
	if draft_scope==pending_scope and draft==pending_text:
		draft=""
		if is_instance_valid(input):
			syncing=true;input.text="";syncing=false
	request_seq=0;pending_text="";pending_scope="";pending_channel=""

func _sync_contacts(v:Dictionary)->void:
	var list:Array=v.get("contacts",[])
	if channel!="direct":
		recipient_choice.hide();return
	recipient_choice.show()
	if contact_key!=list:
		syncing=true;recipient_choice.clear()
		for c in list:
			recipient_choice.add_item("%s · %s"%[_name(c["nick"],c["id"]),"онлайн" if c["online"] else "вне сети"])
			recipient_choice.set_item_metadata(recipient_choice.item_count-1,c["id"])
		contact_key=list.duplicate(true);syncing=false
	if not _has_contact(v,recipient_id):recipient_id=str(list[0]["id"]) if list.size()==1 else ""
	var index:int=-1
	for i in recipient_choice.item_count:
		if recipient_choice.get_item_metadata(i)==recipient_id:index=i;break
	syncing=true;recipient_choice.select(index);syncing=false
	recipient_choice.disabled=list.is_empty()

func _can_send(s:Dictionary,v:Dictionary)->bool:
	if v.is_empty() or bool(s.get("pending_command",false)) or request_seq>0 or not v["channels"][channel]["can_send"] or _scope(v)!=displayed_scope or draft_scope!=displayed_scope or displayed_scope.is_empty():return false
	return not Chat.clean_text(draft).is_empty()

func _update_composer(s:Dictionary,v:Dictionary)->void:
	if not is_instance_valid(input):return
	var can_compose:bool=not v.is_empty() and v["channels"][channel]["can_send"] and not displayed_scope.is_empty() and displayed_scope==_scope(v) and not bool(s.get("pending_command",false)) and request_seq<=0
	input.editable=can_compose;send_button.disabled=not _can_send(s,v)
	count_label.text="%d/%d · без автоматического ответа NPC · запись не продвигает часы мира"%[draft.length(),Chat.MAX_CHARS]

func _send()->void:
	var s:Dictionary=menu._status();var v:Dictionary=_view(s)
	if not _can_send(s,v):
		menu._error({"error":"Канал или доступ изменились. Обновите подтверждённое окно."},"Сообщение не отправлено.");refresh(s);return
	var normalized:String=Chat.clean_text(draft)
	var args:Dictionary={"channel":channel,"text":normalized,"view_revision":_received(s)}
	if channel=="direct":args["recipient_id"]=recipient_id
	pending_text=draft;pending_scope=draft_scope;pending_channel=channel;local_ack=""
	var r:Dictionary={}
	if s.get("mode")=="host" and menu.session.has_method("host_human_chat"):
		r=menu.session.host_human_chat("human_chat_send",args)
	elif s.get("mode")=="guest":
		r=menu.session.submit("human_chat_send",args)
	if not r.get("ok",false):
		local_ack="Сообщение не отправлено: "+str(r.get("error","Чат недоступен."));pending_text="";pending_scope="";pending_channel=""
	elif s.get("mode")=="guest":
		request_seq=int(r.get("request_seq",0))
		if request_seq<=0:local_ack="Отправка не подтверждена."
	else:
		var confirmed:Dictionary=_receipt(menu._status())
		if r.get("receipt")==confirmed and not confirmed.is_empty() and confirmed.get("channel")==pending_channel:_finish(confirmed)
		else:local_ack="Сохранение сообщения не подтверждено."
	if is_instance_valid(rows):refresh(menu._status())

func refresh(s:Dictionary)->void:
	if not is_instance_valid(rows):return
	_ack(s);revoke_if_needed(s)
	var v:Dictionary=_view(s)
	_request(s,v)
	for key in tabs:
		var b:Button=tabs[key]
		if is_instance_valid(b):b.set_pressed_no_signal(channel==key);b.disabled=v.is_empty()
	if v.is_empty():
		status_label.text="Чат ожидает сохранения хозяина; личные сообщения скрыты." if bool(s.get("human_chat_blocked",true)) or bool(s.get("pending_save",false)) else "Запрашиваем подтверждённый чат…"
		_update_composer(s,v);return
	_sync_contacts(v)
	var key:String=_scope(v)
	if key!=displayed_scope:displayed_scope=key;_bind_draft(key);rendered={}
	var section:Dictionary=v["channels"][channel]
	scope_label.text=str(NAMES[channel])+" · "+("реальные игроки, подтверждённый канал" if section["can_send"] else "нет другого реального игрока для отправки")
	status_label.text="Запрос отправлен; ждём подтверждённую запись." if bool(s.get("pending_command",false)) and request_seq>0 else ("Только сохранённые сообщения реальных людей." if local_ack.is_empty() else local_ack)
	var shown:Dictionary={"channel":channel,"recipient":recipient_id,"page":page_from_latest,"revision":v["revision"],"rows":section["rows"]}
	if rendered!=shown or rows.get_child_count()==0:
		# Revoked data already erased above; unrelated incoming rows don't
		# destroy a held pager control. Exact composer press revalidates view.
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or rendered.is_empty():
			rendered=shown.duplicate(true);_render(v,section)
	_update_composer(s,v)

func _render(v:Dictionary,section:Dictionary)->void:
	ui._clear(rows)
	var visible:Array=[]
	for row in section["rows"]:
		if channel=="direct" and (recipient_id.is_empty() or (row["author_id"]!=recipient_id and row.get("recipient_id")!=recipient_id)):continue
		visible.append(row)
	var total:int=maxi(1,ceili(float(visible.size())/PAGE_SIZE))
	page_from_latest=clampi(page_from_latest,0,total-1)
	var end:int=maxi(0,visible.size()-page_from_latest*PAGE_SIZE)
	var start:int=maxi(0,end-PAGE_SIZE)
	var pager:HBoxContainer=ui._h(rows,5)
	var older:Button=menu._button(pager,"Раньше","coop_human_chat_older",func():
		page_from_latest+=1;rendered={};refresh(menu._status())
	,90,30,menu.MUTED);older.disabled=page_from_latest>=total-1
	var center:Label=ui._text(pager,"%d–%d / %d сообщений"%[start+1 if end>0 else 0,end,visible.size()],15,menu.MUTED,true);center.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var later:Button=menu._button(pager,"Позже","coop_human_chat_later",func():
		page_from_latest=maxi(0,page_from_latest-1);rendered={};refresh(menu._status())
	,90,30,menu.MUTED);later.disabled=page_from_latest<=0
	if visible.is_empty():ui._text(rows,"В этом канале пока нет сохранённых сообщений.",16,menu.MUTED,true)
	for row in visible.slice(start,end):
		var card:PanelContainer=ui._panel(rows,Color("17242b") if row["own"] else Color("152027"),Color("4e605f"),4)
		var col:VBoxContainer=ui._v(card,2)
		var author:String=_name(row["author_nick"],row["author_id"])+(" (вы)" if row["own"] else "")
		ui._text(col,"%s · %.2f игров. мин · №%d"%[author,float(row["world_ms"])/60000.0,row["seq"]],15,menu.TEAL,true)
		var message:Label=ui._text(col,row["text"],17,menu.IVORY,true);message.set_meta("coop_human_chat_message_id",row["id"])
