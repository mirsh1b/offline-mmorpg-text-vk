extends RefCounted
## Actor-controlled real manual decisions from host-authoritative pending
## turn projection. No client RNG, NPC decision, timed job or reward here.
var ui
var menu
var rows:VBoxContainer
var title_label:Label
var status_label:Label
var rendered:Dictionary={}
var buttons:Array=[]
var selected_skill:String=""
var request_seq:int=0

func _init(owner,coop_menu)->void:
	ui=owner;menu=coop_menu

static func _view(s:Dictionary)->Dictionary:
	if not s.get("mode") in ["host","guest"] or not bool(s.get("connected",false)) or not bool(s.get("world_ready",false)) or bool(s.get("pending_save",false)) or not "battle_turn" in s.get("battle_actions",[]):return {}
	var v:Variant=s.get("manual",{})
	if not v is Dictionary or not v.get("job_id") is String or v["job_id"].is_empty() or not v.get("waiting") is bool or not v.get("own_turn") is bool:return {}
	if not v["own_turn"]:return v
	if not v.get("turn_ms") is int or not v.get("deadline_ms") is int or not v.get("turn_digest") is String or v["turn_digest"].is_empty() or not v.get("skills") is Array or not v.get("targets") is Array:return {}
	for skill in v["skills"]:
		if not skill is Dictionary or not skill.get("id") is String or not skill.get("name") is String or not skill.get("target_indices") is Array:return {}
		for idx in skill["target_indices"]:
			if not idx is int or idx<0:return {}
	for target in v["targets"]:
		if not target is Dictionary or not target.get("index") is int or not target.get("nick") is String or not target.get("side") is int:return {}
	return v

static func _identity(v:Dictionary)->Dictionary:
	return {"job_id":v.get("job_id"),"turn_ms":v.get("turn_ms"),"turn_digest":v.get("turn_digest"),"own_turn":v.get("own_turn")} if not v.is_empty() else {}

static func active(s:Dictionary)->bool:return not _view(s).is_empty()

func mount(parent:Control)->void:
	title_label=ui._text(parent,"Ручное управление",18,menu.IVORY,true);title_label.set_meta("coop_manual_title",true)
	status_label=ui._text(parent,"Ожидание боя…",16,menu.MUTED,true);status_label.set_meta("coop_manual_status",true)
	var scroll:=ScrollContainer.new();scroll.custom_minimum_size.y=clampi(roundi(ui.get_viewport_rect().size.y*.40),250,470);scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	parent.add_child(scroll);rows=ui._v(scroll,5);rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	refresh(menu._status())

func dispose()->void:
	rendered={};buttons.clear();selected_skill="";request_seq=0;rows=null;title_label=null;status_label=null

func revoke_if_needed(s:Dictionary)->void:
	if not is_instance_valid(rows):return
	var v:Dictionary=_view(s)
	if v.is_empty() or (not rendered.is_empty() and _identity(rendered)!=_identity(v)):
		rendered={};buttons.clear();selected_skill="";ui._clear(rows)

func _can(s:Dictionary,v:Dictionary,id:Dictionary,skill_id:String,target_index:int,automatic:bool)->bool:
	if v.is_empty() or not v.get("own_turn",false) or bool(s.get("pending_command",false)) or _identity(v)!=id:return false
	if automatic:return true
	for skill in v["skills"]:
		if skill["id"]==skill_id and target_index in skill["target_indices"]:
			return v["targets"].any(func(target):return target["index"]==target_index)
	return false

func _send(id:Dictionary,actor_id:String,skill_id:String,target_index:int,automatic:bool)->void:
	var s:Dictionary=menu._status();var v:Dictionary=_view(s)
	if s.get("actor_id")!=actor_id or not _can(s,v,id,skill_id,target_index,automatic):
		menu._error({"error":"Ход изменился. Выберите действие в текущем ходе."},"Ход не принят.");return
	var args:Dictionary={"job_id":v["job_id"],"turn_ms":v["turn_ms"],"turn_digest":v["turn_digest"],"action":"auto" if automatic else "step","target_index":-1 if automatic else target_index,"skill_id":"" if automatic else skill_id}
	var reply:Dictionary=menu.session.host_battle("battle_turn",args) if s.get("mode")=="host" else menu.session.submit("battle_turn",args)
	if not reply.get("ok",false):menu._error(reply,"Ход не принят хозяином.")
	else:
		request_seq=int(reply.get("request_seq",0));menu.local_error=""
	if is_instance_valid(rows):refresh(menu._status())

func _card(parent:Control)->VBoxContainer:
	var panel:PanelContainer=ui._panel(parent,Color("17242b"),Color("4e605f"),4)
	return ui._v(panel,4)

func _action(parent:Control,s:Dictionary,v:Dictionary,label:String,skill_id:String,target_index:int,automatic:bool)->void:
	var identity:Dictionary=_identity(v);var actor_id:String=s.get("actor_id","")
	var b:Button=menu._button(parent,label,"coop_manual_auto" if automatic else "coop_manual_target_%d"%target_index,func():_send(identity,actor_id,skill_id,target_index,automatic),0,42,menu.TEAL)
	b.disabled=not _can(s,v,identity,skill_id,target_index,automatic)
	buttons.append({"button":b,"id":identity,"skill":skill_id,"target":target_index,"auto":automatic})

func _render(s:Dictionary,v:Dictionary)->void:
	ui._clear(rows);buttons.clear()
	if v.is_empty():
		ui._text(rows,"Ручного хода сейчас нет. Выберите ручной режим в разрешённой активности или дождитесь настоящего совместного боя.",16,menu.MUTED,true);return
	if not v.get("own_turn",false):
		ui._text(rows,"Ожидаем ход другого настоящего участника или расчёт боя хозяином. Чужие действия недоступны.",16,menu.MUTED,true);return
	var id_list:Array=[]
	var skill_bar:HBoxContainer=ui._h(rows,5)
	for skill in v["skills"]:
		id_list.append(skill["id"])
	if not selected_skill in id_list:selected_skill=str(id_list[0]) if not id_list.is_empty() else ""
	for skill in v["skills"]:
		var id:String=skill["id"]
		var b:Button=menu._button(skill_bar,str(skill["name"]),"coop_manual_skill_"+id,func():
			selected_skill=id;rendered={};refresh(menu._status())
		,0,38,menu.TEAL)
		b.tooltip_text=str(skill.get("description",""));b.toggle_mode=true;b.set_pressed_no_signal(id==selected_skill)
	var current:Dictionary={}
	for skill in v["skills"]:
		if skill["id"]==selected_skill:current=skill;break
	var teams:HBoxContainer=ui._h(rows,6)
	for side in [0,1]:
		var col:VBoxContainer=_card(teams);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(col,"Сторона %d"%(side+1),17,menu.GOLD,true)
		for target in v["targets"]:
			if target["side"]!=side:continue
			var idx:int=target["index"]
			var card:VBoxContainer=_card(col)
			ui._text(card,"%s · HP %s / %s"%[target["nick"],target.get("hp","—"),target.get("max_hp","—")],16,menu.IVORY,true)
			if float(target.get("shield",0.0))>0.0:ui._text(card,"Щит: %s"%target["shield"],15,menu.TEAL)
			if not current.is_empty() and idx in current["target_indices"]:_action(card,s,v,"Применить: "+str(current["name"]),selected_skill,idx,false)
	_action(rows,s,v,"Авто для моего героя","",-1,true)
	ui._text(rows,"Автоматизация относится только к вашему управлению; не завершает бой за другого игрока.",15,menu.MUTED,true)

func refresh(s:Dictionary)->void:
	if not is_instance_valid(rows):return
	revoke_if_needed(s)
	var v:Dictionary=_view(s)
	title_label.text="Ручное управление" if v.is_empty() else "Ручной бой · "+str(v.get("kind",""))
	if v.is_empty():status_label.text="Ожидаем настоящий ход или подтверждённое сохранение."
	elif v.get("own_turn",false):
		status_label.text="%s · осталось %d сек. игрового времени · часы хозяина"%[v.get("actor_name","Ваш герой"),maxi(0,ceili(float(v.get("remaining_ms",0))/1000.0))]
	else:status_label.text="Ожидаем другого участника или следующий ход."
	if bool(s.get("pending_command",false)):status_label.text="Ваш выбор отправлен; ожидаем подтверждение."
	var comparison:Dictionary=v.duplicate(true);comparison.erase("remaining_ms")
	if rendered!=comparison or rows.get_child_count()==0:
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or rendered.is_empty():
			rendered=comparison;_render(s,v)
	for entry in buttons:
		var b:Button=entry["button"]
		if is_instance_valid(b):b.disabled=not _can(s,v,entry["id"],entry["skill"],entry["target"],entry["auto"])
