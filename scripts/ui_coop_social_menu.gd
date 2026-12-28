extends RefCounted
## Actor-scoped social GUI for future co-op v6/protocol3. All view data and
## permissions come from the exact confirmed CoopSocial section. Host owns
## domain validation, reservation, consent and settlement. No local Game.
const GuildLabels=preload("res://scripts/guilds.gd")
const CommandUI=preload("res://scripts/ui_coop_guild_command.gd")
const DIFFICULTY={"normal":"Обычная","elite":"Элитная","heroic":"Героическая"}
const PAGE_SIZE=12
var ui
var menu
var section:String=""
var rows:VBoxContainer
var scroll:ScrollContainer
var status_label:Label
var confirmation:ConfirmationDialog
var confirmed_entry:Dictionary={}
var confirmed_args:Dictionary={}
var controls:Array=[]
var rendered:Dictionary={}
var revision:int=-1
var requested:int=-2
var asked_at:int=-10000
var pages:Dictionary={}
var search_text:String=""
var create_name:String=""
var page_key:String=""
var redraw:bool=true
var command_expanded:bool=false
var command_busy:bool=false

func _init(owner,coop_menu)->void:
	ui=owner;menu=coop_menu

func mount(parent:Control,which:String)->void:
	section=which
	var box:VBoxContainer=ui._v(parent,4)
	status_label=ui._text(box,"Запрашиваем подтверждённый состав…",15,menu.MUTED,true);status_label.set_meta("coop_social_status",which)
	scroll=ScrollContainer.new();scroll.set_meta("coop_social_scroll",which)
	scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL;scroll.custom_minimum_size.y=clampi(roundi(ui.get_viewport_rect().size.y*.34),220,450)
	box.add_child(scroll);rows=ui._v(scroll,5);rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	refresh(menu._status())

func _advertised(s:Dictionary)->int:return int(s.get("social_revision",-1))
func _received(s:Dictionary)->int:
	var versions:Variant=s.get("view_revisions",{})
	return int(versions.get(section,-1)) if versions is Dictionary else -1
func _view(s:Dictionary)->Dictionary:
	# Session invalidates these sections on any revision or live scope veto.
	# Do not display last-confirmed private rows after that invalidation.
	if s.get("mode")!="guest" or not s.get("connected",false) or bool(s.get("social_blocked",true)) or _advertised(s)<0 or _received(s)!=_advertised(s):return {}
	var views:Variant=s.get("views",{})
	var v:Variant=views.get(section,{}) if views is Dictionary else {}
	if not v is Dictionary or v.get("actor_id")!=s.get("actor_id") or not v.get("own") is Dictionary or not v.get("permissions") is Dictionary:return {}
	for key in ["catalog","candidates","goals","invitations","applications","requests","invited"]:
		if not v.get(key) is Array:return {}
	return v
func _scope(v:Dictionary)->Dictionary:
	var own:Dictionary=v.get("own",{})
	return {"id":own.get("id",""),"role":own.get("role",""),"rank":own.get("rank",""),"leader_id":own.get("leader_id",""),"joined_ms":own.get("joined_ms",0),"deputy_id":own.get("deputy_id",""),"deputy_revision":own.get("deputy_revision",0)}
func _busy(s:Dictionary)->bool:
	var a:Variant=s.get("activity",{})
	return bool(s.get("pending_save",false)) or bool(s.get("pending_command",false)) or bool(s.get("social_blocked",true)) or not a is Dictionary or bool(a.get("busy",false)) or not a.get("active",{}).is_empty() or not str(a.get("clock_error","")).is_empty()
func _request(s:Dictionary,v:Dictionary)->void:
	if s.get("mode")!="guest" or not s.get("connected",false) or not s.get("world_ready",false) or bool(s.get("social_blocked",true)):return
	var wanted:int=_advertised(s);var now:int=Time.get_ticks_msec()
	if wanted<0 or (not v.is_empty() and requested!=-2):return
	if requested==wanted and now-asked_at<1100:return
	requested=wanted;asked_at=now
	menu.session.request_view(section)
func _dismiss()->void:
	if is_instance_valid(confirmation):confirmation.hide();confirmation.queue_free()
	confirmation=null;confirmed_entry={};confirmed_args={}
func dispose()->void:
	_dismiss();rendered={};controls.clear();revision=-1
func _redact()->void:
	# Privacy wins over a pressed pointer or frozen presentation.
	dispose();page_key="";redraw=true
	if is_instance_valid(rows):ui._clear(rows)
	if is_instance_valid(status_label):status_label.text="Состав обновляется; личные данные скрыты до подтверждения."
func revoke_if_needed(s:Dictionary)->void:
	if not is_instance_valid(rows):return
	var v:=_view(s)
	if (v.is_empty() and (revision>=0 or not rendered.is_empty() or is_instance_valid(confirmation))) or (revision>=0 and revision!=_received(s)):
		_redact()
	elif is_instance_valid(confirmation) and not _legal(s,v,confirmed_entry,confirmed_args):_dismiss()
func refresh(s:Dictionary)->void:
	if not is_instance_valid(rows):return
	revoke_if_needed(s)
	var v:=_view(s);_request(s,v)
	if v.is_empty():
		status_label.text="Состав ожидает сохранения; личные данные скрыты." if bool(s.get("social_blocked",true)) else "Запрашиваем актуальный подтверждённый состав…"
		if rows.get_child_count()==0:ui._text(rows,"Действия появятся после подтверждения хозяином.",16,menu.MUTED,true)
		return
	status_label.text="Действие выполняется; следующая команда после подтверждения." if _busy(s) else "Подтверждённый состав · каждое вступление и согласие явное."
	var key:String=str([pages,search_text])
	if redraw or revision!=_received(s) or rendered!=v or page_key!=key or command_busy!=_busy(s):
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
			rendered=v.duplicate(true);revision=_received(s);page_key=key;redraw=false;command_busy=_busy(s)
			_render(s,v)
	for e in controls:
		var b:Button=e.get("button")
		if is_instance_valid(b):b.disabled=not _legal(s,v,e,_args(e))

func _row(v:Dictionary,bucket:String,key:String,id:String)->Dictionary:
	var source:Variant=v.get(bucket,[])
	if bucket in ["members","bank"]:source=v.get("own",{}).get(bucket,[])
	if source is Array:
		for item in source:
			if item is Dictionary and str(item.get(key,""))==id:return item
	return {}
func _perm(v:Dictionary,key:String)->bool:return bool(v.get("permissions",{}).get(key,false))
func _goal(v:Dictionary,args:Dictionary)->bool:
	for g in v.get("goals",[]):
		if g.get("dungeon_id")==args.get("dungeon_id") and g.get("stage")==args.get("stage") and g.get("difficulty")==args.get("difficulty"):return true
	return false
func _args(e:Dictionary)->Dictionary:
	var builder:Variant=e.get("builder")
	if builder is Callable and builder.is_valid():
		var a:Variant=builder.call()
		return a if a is Dictionary else {}
	return e.get("args",{}).duplicate(true)
func _legal(s:Dictionary,v:Dictionary,e:Dictionary,args:Dictionary)->bool:
	if v.is_empty() or _busy(s) or menu.page!="guest" or menu.guest_section!=section or e.get("revision")!=_received(s) or e.get("scope")!=_scope(v):return false
	var action:String=str(e.get("action",""))
	if not action in s.get("supported_actions",[]):return false
	if not str(e.get("perm","")).is_empty() and not _perm(v,str(e["perm"])):return false
	var bucket:String=str(e.get("bucket",""))
	if not bucket.is_empty():
		var actual:=_row(v,bucket,str(e.get("row_key","")),str(e.get("row_id","")))
		if actual.is_empty() or actual!=e.get("row",{}):return false
		if not str(e.get("row_perm","")).is_empty() and not bool(actual.get(e["row_perm"],false)):return false
	var own:Dictionary=v["own"]
	match action:
		"guild_create","party_create":
			return own.is_empty() and not str(args.get("name","")).is_empty() and (action=="guild_create" or int(args.get("target_size",0)) in range(2,6))
		"guild_join":
			return own.get("role","")!="leader" and not str(args.get("guild_id","")).is_empty()
		"party_respond_invite":
			return not args.get("accept",false) or own.is_empty()
		"guild_decide_application","party_decide_application":
			if args.get("accept",false):return own.get("member_ids",[]).size()<int(own.get("capacity" if section=="guild" else "target_size",0))
		"guild_contribute":
			return int(args.get("gold",0))>0 and int(args["gold"])<=int(s.get("actor",{}).get("gold",0))
		"guild_rank":
			var member:=_row(v,"members","id",str(args.get("target_id","")))
			return not member.is_empty() and args.get("rank") in member.get("allowed_ranks",[])
		"guild_deputy":
			var member:=_row(v,"members","id",str(args.get("target_id","")))
			return not member.is_empty() and bool(member.get("can_appoint_deputy" if args.get("appoint",false) else "can_revoke_deputy",false))
		"guild_invest":
			var amount:int=int(args.get("amount",0))
			return amount>=100 and amount<=5000 and amount<=int(own.get("treasury",0)) and int(own.get("level",0))<GuildLabels.MAX_GUILD_LEVEL
		"guild_grant_treasury":
			return not _row(v,"members","id",str(args.get("target_id",""))).is_empty() and int(args.get("gold",0))>0 and int(args["gold"])<=int(own.get("treasury",0))
		"guild_allocate_loot":
			return not _row(v,"bank","id",str(args.get("item_id",""))).is_empty() and not _row(v,"members","id",str(args.get("target_id",""))).is_empty()
		"guild_policy":
			return int(args.get("target",0)) in range(3,int(own.get("max_capacity",0))+1) and args.get("strategy") in ["elite","balanced","mass"] and args.get("open_guild") is bool and int(args.get("min_level",0)) in range(1,101)
		"guild_loot_policy":
			return args.get("policy") in ["need_contribution","need","contribution","leader_share"]
		"party_set_goal":
			return _goal(v,args) and int(args.get("target_size",0)) in range(2,6)
	return true

func _send(e:Dictionary,args:Dictionary)->void:
	var s:Dictionary=menu._status();var v:=_view(s)
	if not _legal(s,v,e,args):
		_dismiss();menu._error({"error":"Состав или право действия изменились. Обновите подтверждённые данные."},"Действие недоступно.");refresh(s);return
	var envelope:Dictionary=args.duplicate(true);envelope["view_revision"]=_received(s)
	menu._submit(str(e["action"]),envelope)
func _activate(e:Dictionary)->void:
	var s:Dictionary=menu._status();var v:=_view(s);var args:=_args(e)
	if not _legal(s,v,e,args):
		menu._error({"error":"Действие больше недоступно. Обновите состав."},"Действие недоступно.");refresh(s);return
	var title:String=str(e.get("confirm",""))
	var target:=_row(v,"members","id",str(args.get("target_id","")))
	match str(e["action"]):
		"guild_contribute":title="Внести %s золота в казну?"%ui._fmt(args.get("gold",0))
		"guild_rank":title="Передать руководство «%s»? Это изменит ваши полномочия."%target.get("nick","") if args.get("rank")=="leader" else "Назначить «%s» звание «%s»?"%[target.get("nick",""),_rank(str(args.get("rank","")))]
		"guild_invest":title="Необратимо потратить %s золота из казны на развитие?"%ui._fmt(args.get("amount",0))
		"guild_grant_treasury":title="Выдать %s из казны %s золота?"%[target.get("nick",""),ui._fmt(args.get("gold",0))]
		"guild_allocate_loot":title="Передать «%s» из банка герою «%s»?"%[_row(v,"bank","id",str(args.get("item_id",""))).get("name","Предмет"),target.get("nick","")]
	if title.is_empty():_send(e,args);return
	_dismiss();confirmation=ConfirmationDialog.new()
	confirmation.title="Подтвердите действие";confirmation.dialog_text=title
	confirmation.ok_button_text="Подтвердить";confirmation.cancel_button_text="Отмена"
	confirmed_entry=e.duplicate();confirmed_args=args.duplicate(true)
	confirmation.confirmed.connect(func():
		var original:Dictionary=confirmed_entry.duplicate();var original_args:Dictionary=confirmed_args.duplicate(true)
		_dismiss()
		if not original.is_empty():_send(original,original_args)
	)
	confirmation.canceled.connect(_dismiss);ui.add_child(confirmation);confirmation.popup_centered(Vector2i(530,210))
func _button(parent:Control,label:String,meta:String,action:String,args:Dictionary,perm:String="",bucket:String="",key:String="",row:Dictionary={},row_perm:String="",confirm:String="",builder:Callable=Callable())->Button:
	var e:Dictionary={"action":action,"args":args.duplicate(true),"perm":perm,"bucket":bucket,"row_key":key,"row_id":str(row.get(key,"")),"row":row.duplicate(true),"row_perm":row_perm,"confirm":confirm,"builder":builder,"revision":revision,"scope":_scope(rendered)}
	var b:Button=menu._button(parent,label,meta,func():_activate(e),118,32,menu.GREEN)
	e["button"]=b;controls.append(e);return b
func _rank(role:String)->String:return GuildLabels.rank_name(role) if section=="guild" else ("Лидер" if role=="leader" else "Участник")
func _panel(parent:Control)->VBoxContainer:
	var card:PanelContainer=ui._panel(parent,Color("17242b"),Color("4e605f"),4);return ui._v(card,3)
func _paged(parent:Control,key:String,title:String,items:Array)->Array:
	var total:int=maxi(1,ceili(float(items.size())/PAGE_SIZE));var index:int=clampi(int(pages.get(key,0)),0,total-1);pages[key]=index
	var head:HBoxContainer=ui._h(parent,4);ui._text(head,"%s · %d"%[title,items.size()],19,menu.GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if total>1:
		var prev=menu._button(head,"‹","social_"+section+"_"+key+"_prev",func():pages[key]=maxi(0,int(pages[key])-1);redraw=true;refresh(menu._status()),36,30,menu.MUTED);prev.disabled=index==0
		ui._text(head,"%d / %d"%[index+1,total],15,menu.MUTED)
		var next=menu._button(head,"›","social_"+section+"_"+key+"_next",func():pages[key]=mini(total-1,int(pages[key])+1);redraw=true;refresh(menu._status()),36,30,menu.MUTED);next.disabled=index>=total-1
	return items.slice(index*PAGE_SIZE,mini(items.size(),(index+1)*PAGE_SIZE))
func _spin(parent:Control,low:int,high:int,value:int)->SpinBox:
	var x:=SpinBox.new();x.min_value=low;x.max_value=maxi(low,high);x.step=1;x.value=clampi(value,low,maxi(low,high));x.custom_minimum_size.x=76;parent.add_child(x);return x
func _check(parent:Control,text:String,value:bool)->CheckButton:
	var b:=CheckButton.new();b.text=text;b.button_pressed=value;b.add_theme_font_size_override("font_size",15);parent.add_child(b);return b
func _options(parent:Control,choices:Array,labels:Array,selected:Variant)->OptionButton:
	var b:=OptionButton.new();b.custom_minimum_size.y=32;b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for i in choices.size():
		b.add_item(str(labels[i]));b.set_item_metadata(i,choices[i])
		if choices[i]==selected:b.select(i)
	parent.add_child(b);return b
func _selected(b:OptionButton)->Variant:return b.get_item_metadata(b.selected) if is_instance_valid(b) and b.selected>=0 else null
func _member_options(parent:Control,v:Dictionary)->OptionButton:
	var ids:Array=[];var names:Array=[]
	for member in v["own"].get("members",[]):
		ids.append(str(member["id"]));names.append(str(member.get("nick","Герой"))+(" · вы" if member.get("id")==v.get("actor_id") else ""))
	return _options(parent,ids,names,ids[0] if not ids.is_empty() else "")

func _render(s:Dictionary,v:Dictionary)->void:
	var old:int=scroll.scroll_vertical
	ui._clear(rows);controls.clear()
	var own:Dictionary=v["own"]
	if own.is_empty():_create(v)
	else:
		_own(s,v)
		if section=="guild":_command_panel(s,v)
	_invites(v)
	if own.is_empty():_catalog(v)
	else:
		_requests(v);_candidates(v)
	scroll.set_deferred("scroll_vertical",old)
func _command_panel(s:Dictionary,v:Dictionary)->void:
	var current:Dictionary=v.get("guild_command",{})
	if current.is_empty():return
	var toggle:Button=menu._button(rows,"Командование и турниры "+("▾" if command_expanded else "▸"),"guild_command_toggle",func():
		command_expanded=not command_expanded;redraw=true;refresh(menu._status()),0,34,menu.TEAL)
	toggle.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if not command_expanded:return
	var view_revision:int=_received(s)
	var submit:=func(action:String,args:Dictionary):
		var state:Dictionary=menu._status();var fresh:Dictionary=_view(state)
		if _busy(state) or fresh.is_empty() or _received(state)!=view_revision or fresh.get("guild_command",{})!=current or not action in state.get("supported_actions",[]):
			menu._error({"error":"Командование или состав изменились. Обновите раздел."},"Действие недоступно.");refresh(state);return
		menu._submit(action,args)
	var battle:=func(kind:String,params:Dictionary):
		var state:Dictionary=menu._status();var fresh:Dictionary=_view(state)
		if _busy(state) or fresh.is_empty() or _received(state)!=view_revision or fresh.get("guild_command",{})!=current:return
		var result:Dictionary=menu.session.submit("battle_offer",{"kind":kind,"parameters":params,"manual":false})
		if result.get("ok",false):menu.open_battle_consent()
		else:menu._error(result,"Совместный матч недоступен.")
	CommandUI.render(ui,rows,current,_busy(s),view_revision,submit,battle)

func _create(v:Dictionary)->void:
	ui._text(rows,"Вы не состоите в гильдии" if section=="guild" else "Вы не состоите в группе",20,menu.GOLD)
	if section=="guild":ui._text(rows,"Создание: %s зол. по правилам мира; хозяин проверяет средства."%ui._fmt(GuildLabels.CREATE_COST),15,menu.MUTED,true)
	if not _perm(v,"create"):return
	var form:=_panel(rows);var row:HBoxContainer=ui._h(form,5)
	var name:=LineEdit.new();name.text=create_name;name.placeholder_text="Название";name.max_length=32;name.size_flags_horizontal=Control.SIZE_EXPAND_FILL;name.custom_minimum_size.y=34
	name.text_changed.connect(func(t):create_name=t);row.add_child(name)
	var opened:=_check(row,"Открытая",true)
	if section=="guild":_button(row,"Создать","social_guild_create","guild_create",{},"create","","",{},"","",func():return {"name":name.text.strip_edges(),"open":opened.button_pressed})
	else:
		var size:=_spin(row,2,5,3)
		_button(row,"Создать","social_party_create","party_create",{},"create","","",{},"","",func():return {"name":name.text.strip_edges(),"open_party":opened.button_pressed,"target_size":int(size.value)})

func _own(s:Dictionary,v:Dictionary)->void:
	var own:Dictionary=v["own"];var head:HBoxContainer=ui._h(rows,5)
	ui._text(head,str(own.get("name","")),22,menu.GOLD,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if _perm(v,"leave"):_button(head,"Выйти","social_"+section+"_leave",section+"_leave",{},"leave","","",{},"","Покинуть «%s»?"%own.get("name",""))
	if section=="party" and _perm(v,"disband"):_button(head,"Распустить","social_party_disband","party_disband",{},"disband","","",{},"","Распустить настоящую группу?")
	var role:String=_rank(str(own.get("role","")))
	if section=="guild" and own.get("rank","")!=own.get("role",""):role+=" · звание "+_rank(str(own.get("rank","")))
	ui._text(rows,"%s · %d/%d · %s"%[role,own.get("member_ids",[]).size(),int(own.get("capacity" if section=="guild" else "target_size",0)),"Открытая" if own.get("open",false) else "Закрытая"],16,menu.TEAL,true)
	if section=="guild":
		ui._text(rows,"Уровень %s · мин. ур. %s · казна %s зол."%[own.get("level","—"),own.get("min_level","—"),ui._fmt(own.get("treasury",0))],16,menu.IVORY,true)
		var deputy:=_row(v,"members","id",str(own.get("deputy_id","")))
		if not deputy.is_empty():ui._text(rows,"Заместитель: "+str(deputy.get("nick","")),15,menu.TEAL,true)
		if _perm(v,"contribute"):
			var row:HBoxContainer=ui._h(rows,5);ui._text(row,"Вклад в казну",16,menu.MUTED).size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var gold:=_spin(row,1,maxi(1,int(s.get("actor",{}).get("gold",0))),1)
			_button(row,"Внести","social_guild_contribute","guild_contribute",{},"contribute","","",{},"","",func():return {"gold":int(gold.value)})
	else:
		ui._text(rows,"Цель: %s · подземелье %s · этап %s"%[DIFFICULTY.get(str(own.get("difficulty","")),"—"),own.get("dungeon_id","—"),own.get("stage","—")],16,menu.IVORY,true)
		if _perm(v,"set_goal"):_goal_controls(v)
	for member in _paged(rows,"members","Состав",own.get("members",[])):
		if not member is Dictionary:continue
		var card:=_panel(rows);var row:HBoxContainer=ui._h(card,5)
		var role_name:String=_rank(str(member.get("role",""))) if section=="guild" else ("Лидер" if member.get("id")==own.get("leader_id") else "Участник")
		if section=="guild" and member.get("rank","")!=member.get("role",""):role_name+=" · "+_rank(str(member.get("rank","")))
		ui._text(row,"%s · %s · ур. %s · %s"%[member.get("nick","Герой"),ui._class(member),member.get("level","—"),role_name],16,menu.IVORY,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if member.get("id")==v.get("actor_id"):ui._text(row,"Вы",15,menu.TEAL)
		if _perm(v,"kick") and member.get("can_kick",false):_button(row,"Исключить","social_"+section+"_kick:"+str(member["id"]),section+"_kick",{"target_id":str(member["id"])},"kick","members","id",member,"can_kick","Исключить «%s»?"%member.get("nick",""))
		if section=="guild":
			if _perm(v,"set_rank") and not member.get("allowed_ranks",[]).is_empty():
				var actions:HBoxContainer=ui._h(card,5);var allowed:Array=member["allowed_ranks"];var labels:Array=[];var id:String=str(member["id"])
				for rank in allowed:labels.append(_rank(str(rank)))
				var picker:=_options(actions,allowed,labels,allowed[0])
				_button(actions,"Звание","social_guild_rank:"+id,"guild_rank",{},"set_rank","members","id",member,"","",func():return {"target_id":id,"rank":str(_selected(picker))})
			if _perm(v,"set_deputy") and member.get("can_appoint_deputy",false):_button(card,"Заместитель","social_guild_deputy_appoint:"+str(member["id"]),"guild_deputy",{"target_id":str(member["id"]),"appoint":true},"set_deputy","members","id",member,"can_appoint_deputy","Назначить «%s» заместителем главы?"%member.get("nick",""))
			if _perm(v,"set_deputy") and member.get("can_revoke_deputy",false):_button(card,"Снять зама","social_guild_deputy_revoke:"+str(member["id"]),"guild_deputy",{"target_id":str(member["id"]),"appoint":false},"set_deputy","members","id",member,"can_revoke_deputy","Снять полномочия заместителя у «%s»?"%member.get("nick",""))
	if section=="guild":
		if _perm(v,"treasury"):_treasury(v)
		if _perm(v,"allocate_loot"):_bank(v)
		if _perm(v,"policy"):_policy(v)

func _goal_controls(v:Dictionary)->void:
	var goals:Array=v["goals"];var own:Dictionary=v["own"]
	if goals.is_empty():ui._text(rows,"Нет подтверждённых допустимых целей.",15,menu.MUTED,true);return
	var card:=_panel(rows);ui._text(card,"Назначить реальную цель",18,menu.GOLD)
	var row:HBoxContainer=ui._h(card,5);var labels:Array=[];var selected:Dictionary=goals[0]
	for goal in goals:
		labels.append("%s · %s · этап %s"%[goal.get("name",""),DIFFICULTY.get(str(goal.get("difficulty","")),"—"),goal.get("stage","—")])
		if goal.get("dungeon_id")==own.get("dungeon_id") and goal.get("stage")==own.get("stage") and goal.get("difficulty")==own.get("difficulty"):selected=goal
	var picker:=_options(row,goals,labels,selected);var size:=_spin(row,2,5,int(own.get("target_size",3)));var opened:=_check(row,"Открытая",bool(own.get("open",false)))
	_button(card,"Применить","social_party_set_goal","party_set_goal",{},"set_goal","","",{},"","",func():
		var goal:Dictionary=_selected(picker)
		return {"dungeon_id":int(goal["dungeon_id"]),"stage":int(goal["stage"]),"difficulty":str(goal["difficulty"]),"target_size":int(size.value),"open_party":opened.button_pressed}
	)

func _treasury(v:Dictionary)->void:
	var own:Dictionary=v["own"];var gold:int=maxi(0,int(own.get("treasury",0)))
	ui._line(rows);ui._text(rows,"Распоряжение казной",20,menu.GOLD)
	var row:HBoxContainer=ui._h(rows,5);ui._text(row,"Развитие · 100–5000 зол.",15,menu.MUTED,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var invest:=_spin(row,100,mini(gold,5000),100)
	_button(row,"Вложить","social_guild_invest","guild_invest",{},"treasury","","",{},"","",func():return {"amount":int(invest.value)})
	var grant:HBoxContainer=ui._h(rows,5);ui._text(grant,"Выдача золота",15,menu.MUTED)
	var target:=_member_options(grant,v);var amount:=_spin(grant,1,gold,1)
	_button(grant,"Выдать","social_guild_grant","guild_grant_treasury",{},"treasury","","",{},"","",func():return {"target_id":str(_selected(target)),"gold":int(amount.value)})
func _bank(v:Dictionary)->void:
	ui._line(rows);ui._text(rows,"Трофеи банка",20,menu.GOLD)
	var pick:HBoxContainer=ui._h(rows,5);ui._text(pick,"Получатель",15,menu.MUTED)
	var target:=_member_options(pick,v);var bank:Array=v["own"].get("bank",[])
	if bank.is_empty():ui._text(rows,"Банк пуст.",15,menu.MUTED,true);return
	for item in _paged(rows,"bank","Предметы",bank):
		if not item is Dictionary:continue
		var card:=_panel(rows);var row:HBoxContainer=ui._h(card,5)
		ui._item_icon(row,item,34);var col:VBoxContainer=ui._v(row,1);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(col,str(item.get("name","Предмет")),16,ui._rarity_color(ui._rarity(item)),true)
		ui._text(col,"%s · ур. %s · +%s"%[ui.SLOT_NAMES.get(item.get("slot",""),item.get("slot","")),item.get("level","—"),item.get("upgrade",0)],14,menu.MUTED,true)
		var id:String=str(item["id"])
		_button(row,"Выдать","social_guild_loot:"+id,"guild_allocate_loot",{},"allocate_loot","bank","id",item,"","",func():return {"target_id":str(_selected(target)),"item_id":id})
func _policy(v:Dictionary)->void:
	var own:Dictionary=v["own"];ui._line(rows);ui._text(rows,"Политика набора и трофеев",19,menu.GOLD)
	var card:=_panel(rows);var row:HBoxContainer=ui._h(card,5)
	ui._text(row,"Цель",15,menu.MUTED)
	var target:=_spin(row,3,int(own.get("max_capacity",3)),int(own.get("recruit_target",3)))
	var strategy:=_options(row,["elite","balanced","mass"],["Элита","Баланс","Массовый набор"],own.get("strategy","balanced"))
	var opened:=_check(row,"Открытая",bool(own.get("open",false)))
	var row2:HBoxContainer=ui._h(card,5);ui._text(row2,"Мин. уровень",15,menu.MUTED).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var level:=_spin(row2,1,100,int(own.get("min_level",1)))
	_button(row2,"Применить","social_guild_policy","guild_policy",{},"policy","","",{},"","",func():return {"target":int(target.value),"strategy":str(_selected(strategy)),"open_guild":opened.button_pressed,"min_level":int(level.value)})
	var loot:HBoxContainer=ui._h(card,5);ui._text(loot,"Трофеи",15,menu.MUTED)
	var policies=["need_contribution","need","contribution","leader_share"];var names:Array=[]
	for policy in policies:names.append(GuildLabels.loot_policy_name(policy))
	var picker:=_options(loot,policies,names,own.get("loot_policy","need_contribution"))
	_button(loot,"Установить","social_guild_loot_policy","guild_loot_policy",{},"policy","","",{},"","",func():return {"policy":str(_selected(picker))})

func _invites(v:Dictionary)->void:
	var own:Dictionary=v["own"]
	for invite in _paged(rows,"invitations","Ваши приглашения",v.get("invitations",[])):
		if not invite is Dictionary:continue
		var card:=_panel(rows);var row:HBoxContainer=ui._h(card,5)
		ui._text(row,str(invite.get("name","")),17,menu.IVORY,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var id:String=str(invite["id"])
		if section=="guild":
			if own.get("role","")!="leader":
				var confirm:String="Перейти из «%s» в «%s»? Казна, банк и прежние гильдейские очки не переносятся."%[own.get("name",""),invite.get("name","")] if not own.is_empty() else ""
				_button(row,"Принять","social_guild_join:"+id,"guild_join",{"guild_id":id},"","invitations","id",invite,"",confirm)
			else:ui._text(row,"Глава не может перейти",15,menu.MUTED,true)
		else:
			if own.is_empty():_button(row,"Принять","social_party_accept:"+id,"party_respond_invite",{"party_id":id,"accept":true},"","invitations","id",invite)
			_button(row,"Отклонить","social_party_decline:"+id,"party_respond_invite",{"party_id":id,"accept":false},"","invitations","id",invite)
	if not v.get("applications",[]).is_empty():
		for app in _paged(rows,"applications","Ваши заявки",v["applications"]):
			if app is Dictionary:ui._text(rows,"%s · ожидает решения"%app.get("name",""),15,menu.MUTED,true)
func _catalog(v:Dictionary)->void:
	for item in _paged(rows,"catalog","Гильдии мира" if section=="guild" else "Группы мира",v["catalog"]):
		if not item is Dictionary:continue
		var card:=_panel(rows);var row:HBoxContainer=ui._h(card,5);var col:VBoxContainer=ui._v(row,1);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(col,str(item.get("name","")),17,menu.IVORY,true)
		var details:String="%s · %s/%s · %s"%[item.get("leader_nick",""),item.get("count",0),item.get("capacity" if section=="guild" else "target_size","—"),"Открытая" if item.get("open",false) else "Закрытая"]
		if section=="guild":details+=" · ур. %s · мин. %s"%[item.get("level","—"),item.get("min_level","—")]
		else:details+=" · %s, этап %s"%[DIFFICULTY.get(str(item.get("difficulty","")),"—"),item.get("stage","—")]
		ui._text(col,details,14,menu.MUTED,true)
		if _perm(v,"apply") and item.get("can_apply",false):
			var id:String=str(item["id"]);var action:String="guild_apply" if section=="guild" else "party_join"
			var args:Dictionary={"guild_id":id} if section=="guild" else {"party_id":id}
			_button(row,"Вступить" if item.get("open",false) else "Подать заявку","social_"+action+":"+id,action,args,"apply","catalog","id",item,"can_apply")
func _requests(v:Dictionary)->void:
	if _perm(v,"decide"):
		for request in _paged(rows,"requests","Заявки на вступление",v["requests"]):
			if not request is Dictionary:continue
			var card:=_panel(rows);var row:HBoxContainer=ui._h(card,5)
			ui._text(row,str(request.get("nick","")),17,menu.IVORY,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var id:String=str(request["actor_id"]);var action:String=section+"_decide_application"
			_button(row,"Принять","social_"+section+"_app_accept:"+id,action,{"applicant_id":id,"accept":true},"decide","requests","actor_id",request)
			_button(row,"Отклонить","social_"+section+"_app_decline:"+id,action,{"applicant_id":id,"accept":false},"decide","requests","actor_id",request)
	if _perm(v,"invite") and not v["invited"].is_empty():
		for request in _paged(rows,"invited","Отправленные приглашения",v["invited"]):
			if request is Dictionary:ui._text(rows,"%s · решение принимает герой"%request.get("nick",""),15,menu.MUTED,true)
func _candidates(v:Dictionary)->void:
	if not _perm(v,"invite"):return
	var search:HBoxContainer=ui._h(rows,5);var input:=LineEdit.new();input.text=search_text;input.placeholder_text="Ник героя";input.max_length=60;input.size_flags_horizontal=Control.SIZE_EXPAND_FILL;input.custom_minimum_size.y=32;search.add_child(input)
	var run:=func():
		search_text=input.text.strip_edges();pages["candidates"]=0;redraw=true;refresh(menu._status())
	input.text_submitted.connect(func(_value):run.call());menu._button(search,"Найти","social_"+section+"_search",run,88,32,menu.TEAL)
	var candidates:Array=[]
	for c in v["candidates"]:
		if c is Dictionary and (search_text.is_empty() or str(c.get("nick","")).to_lower().contains(search_text.to_lower())):candidates.append(c)
	for candidate in _paged(rows,"candidates","Доступные герои",candidates):
		var card:=_panel(rows);var row:HBoxContainer=ui._h(card,5);var col:VBoxContainer=ui._v(row,1);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(col,str(candidate.get("nick","Герой")),17,menu.IVORY,true);ui._text(col,"%s · ур. %s"%[ui._class(candidate),candidate.get("level","—")],14,menu.MUTED,true)
		if candidate.get("can_invite",false):
			var id:String=str(candidate["id"])
			_button(row,"Пригласить","social_"+section+"_invite:"+id,section+"_invite",{"target_id":id},"invite","candidates","id",candidate,"can_invite")
