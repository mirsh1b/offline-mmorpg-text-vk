extends RefCounted
## Protocol3 shared battle offer. Actual authoritative offer only:
## no locally generated opponents, outcomes, energy reservations or consent.
## The source owner supplies canonical creation controls/actual choices; this
## panel displays and responds to the exact prepared digest for either human.
const Shared=preload("res://scripts/coop_shared_battle.gd")
const KIND_NAMES={"party_dungeon":"Групповое подземелье","guild_raid":"Гильдейский рейд","guild_war":"Война гильдий","guild_mass_war":"Массовая война","arena":"Дуэль игроков"}
var ui
var menu
var rows:VBoxContainer
var status_label:Label
var time_label:Label
var scroll:ScrollContainer
var rendered:Dictionary={}
var rendered_revision:int=-1
var controls:Array=[]
var request_seq:int=0
var host_result:Dictionary={}

func _init(owner,coop_menu)->void:
	ui=owner;menu=coop_menu

static func available(s:Dictionary)->bool:
	var actions:Variant=s.get("battle_actions",[])
	return actions is Array and s.get("mode") in ["host","guest"] and "battle_offer" in actions and "battle_respond" in actions and "battle_cancel" in actions and "battle_view" in actions

static func _has_access(s:Dictionary)->bool:
	return available(s) and bool(s.get("world_ready",false)) and bool(s.get("connected",false)) and not bool(s.get("pending_save",false)) and str(s.get("activity",{}).get("clock_error","")).is_empty() and not str(s.get("actor_id","")).is_empty()

static func _offer(s:Dictionary)->Dictionary:
	if not _has_access(s):return {}
	var v:Variant=s.get("battle_offer",{})
	if not v is Dictionary or v.is_empty() or not v.get("kind") in KIND_NAMES:return {}
	match str(v.get("state","")):
		"waiting":
			if not v.get("offer_id") is String or not v.get("digest") is String or not v.get("title") is String or not v.get("initiator") is String or not v.get("expires_ms") is int or not v.get("own_energy_cost") is int or not v.get("own_accepted") is bool or not v.get("answers") is Array or not v.get("left") is Array or not v.get("right") is Array:return {}
			if not Shared.valid_command("battle_respond",{"offer_id":v["offer_id"],"digest":v["digest"],"accept":true}):return {}
			if v["left"].is_empty() or v["right"].is_empty() or v["left"].size()>30 or v["right"].size()>30 or v["own_energy_cost"]<0 or v["expires_ms"]<0:return {}
			var own_count:int=0
			for a in v["answers"]:
				if not a is Dictionary or not a.get("own") is bool or not a.get("accepted") is bool or not a.get("nick") is String:return {}
				if a["own"]:
					own_count+=1
					if a["accepted"]!=v["own_accepted"]:return {}
			if own_count!=1 or v["answers"].is_empty() or v["answers"].size()>2:return {}
			var indices:Array=[]
			for side in range(2):
				for row in v["left"] if side==0 else v["right"]:
					if not row is Dictionary or not row.get("index") is int or row["index"] in indices or row.get("side")!=side or not row.get("nick") is String or not row.get("class_id") is String or not row.get("level") is int:return {}
					indices.append(row["index"])
			return v
		"booked","completed":
			if v.get("durable")!=true or not v.get("job_id") is String or v["job_id"].is_empty():return {}
			return v
	return {}

static func pending_offer(s:Dictionary)->bool:
	var v:Dictionary=_offer(s)
	return v.get("state")=="waiting" and not v.get("own_accepted",false)

func mount(parent:Control)->void:
	var box:VBoxContainer=ui._v(parent,4)
	status_label=ui._text(box,"Совместный бой",16,menu.MUTED,true);status_label.set_meta("coop_battle_status",true)
	time_label=ui._text(box,"",15,menu.GOLD,true);time_label.set_meta("coop_battle_deadline",true)
	scroll=ScrollContainer.new();scroll.set_meta("coop_battle_scroll",true);scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL;scroll.custom_minimum_size.y=clampi(roundi(ui.get_viewport_rect().size.y*.36),230,450)
	box.add_child(scroll);rows=ui._v(scroll,5);rows.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	refresh(menu._status())

func dispose()->void:
	rendered={};rendered_revision=-1;controls.clear();request_seq=0;host_result={}
	rows=null;status_label=null;time_label=null;scroll=null

static func _identity(v:Dictionary)->Dictionary:
	if v.get("state")=="waiting":return {"state":"waiting","offer_id":v.get("offer_id"),"digest":v.get("digest")}
	if v.get("state") in ["booked","completed"]:return {"state":v.get("state"),"job_id":v.get("job_id"),"kind":v.get("kind")}
	return {}

func _redact()->void:
	rendered={};rendered_revision=-1;controls.clear()
	if is_instance_valid(rows):ui._clear(rows)
	if is_instance_valid(time_label):time_label.text=""

func revoke_if_needed(s:Dictionary)->void:
	if not is_instance_valid(rows):return
	var v:Dictionary=_offer(s)
	# Authority/scope loss and offer replacement clear immediately even
	# while the pointer is held. A different offer can NEVER inherit assent.
	if not _has_access(s) or (not rendered.is_empty() and _identity(rendered)!=_identity(v)):_redact()

static func _busy(s:Dictionary)->bool:
	var a:Dictionary=s.get("activity",{})
	return bool(s.get("pending_save",false)) or bool(s.get("pending_command",false)) or bool(a.get("busy",false)) or not a.get("active",{}).is_empty() or not str(a.get("clock_error","")).is_empty()

func _can(s:Dictionary,entry:Dictionary)->bool:
	var v:Dictionary=_offer(s)
	if v.get("state")!="waiting" or _identity(v)!=entry.get("identity") or s.get("actor_id")!=entry.get("actor_id") or s.get("mode")!=entry.get("mode") or bool(s.get("pending_command",false)):return false
	var action:String=entry.get("action","")
	if not action in s.get("battle_actions",[]):return false
	if action=="battle_cancel":return true
	if action=="battle_respond":
		if entry.get("accept",false):
			return not v["own_accepted"] and not _busy(s)
		return not v["own_accepted"]
	return false

func _dispatch(s:Dictionary,action:String,args:Dictionary)->Dictionary:
	if not _has_access(s) or not action in s.get("battle_actions",[]) or bool(s.get("pending_command",false)) or not Shared.valid_command(action,args):return {"ok":false,"error":"Предложение изменилось или недоступно."}
	if s.get("mode")=="host":
		if not menu.session.has_method("host_battle"):return {"ok":false,"error":"Совместный бой недоступен."}
		return menu.session.host_battle(action,args)
	if s.get("mode")=="guest":
		# battle_actions is the actual separate advertised protocol contract;
		# it is not the legacy supported_actions economy/social list.
		return menu.session.submit(action,args)
	return {"ok":false,"error":"Совместный бой недоступен."}

func _send(entry:Dictionary)->void:
	var s:Dictionary=menu._status()
	if not _can(s,entry):
		menu._error({"error":"Предложение или доступ изменились. Проверьте текущий состав."},"Решение не отправлено.");refresh(s);return
	var id:Dictionary=entry["identity"]
	var args:Dictionary={"offer_id":id["offer_id"],"digest":id["digest"]}
	if entry["action"]=="battle_respond":args["accept"]=entry["accept"]
	var r:Dictionary=_dispatch(s,entry["action"],args)
	_record(s,r)
	if is_instance_valid(rows):refresh(menu._status())

func _record(s:Dictionary,r:Dictionary)->void:
	if not r.get("ok",false):
		menu._error(r,"Хозяин отклонил совместный запрос.");return
	if s.get("mode")=="guest":request_seq=int(r.get("request_seq",0))
	else:host_result=r.duplicate(true)
	menu.local_error=""

func propose(kind:String,parameters:Dictionary,manual:bool=false)->Dictionary:
	# Called only from actual authoritative activity choices/current local
	# domain roster controls. This does not auto-accept or reserve anything.
	# Server freshly prepares the exact real combat request.
	var s:Dictionary=menu._status()
	if not _has_access(s) or _busy(s) or _offer(s).get("state")=="waiting" or not kind in KIND_NAMES:return {"ok":false,"error":"Совместное предложение сейчас недоступно."}
	var args:Dictionary={"kind":kind,"parameters":parameters.duplicate(true),"manual":manual}
	var r:Dictionary=_dispatch(s,"battle_offer",args)
	_record(s,r)
	if is_instance_valid(rows):refresh(menu._status())
	return r

func refresh(s:Dictionary)->void:
	if not is_instance_valid(rows):return
	revoke_if_needed(s)
	var v:Dictionary=_offer(s)
	if not _has_access(s):
		status_label.text="Совместный бой ожидает подтверждённого состояния хозяина." if bool(s.get("pending_save",false)) else "Нет готового подключения или доступ к предложению закрыт."
		return
	var state:String=v.get("state","")
	var disputed:bool=false
	var ack:Dictionary=s.get("last_ack",{})
	if s.get("mode")=="guest" and request_seq>0 and ack.get("request_seq")==request_seq and ack.has("battle") and not ack.get("ok",false):
		status_label.text="Запрос отклонён: "+str(ack.get("error","Условия изменились."))
		disputed=true
	if not disputed:
		status_label.text="Предложение · резерв появится только после обоих явных согласий." if state=="waiting" else ("Совместный резерв подтверждён в сохранении." if state=="booked" else ("Совместный бой завершён и сохранён." if state=="completed" else "Нет активного предложения совместного боя."))
	if bool(s.get("pending_command",false)):status_label.text="Запрос отправлен; ожидаем фактический ответ хозяина."
	if state=="waiting":
		var now:Variant=s.get("world",{}).get("now_ms")
		var remaining:String=""
		if now is int:remaining=" · осталось %s сек. мира"%maxi(0,ceili(float(v["expires_ms"]-now)/1000.0))
		time_label.text="До отметки %.2f игров. мин%s · скорость задаёт хозяин"%[float(v["expires_ms"])/60000.0,remaining]
	else:time_label.text=""
	if rendered!=v or rows.get_child_count()==0 or rendered_revision!=int(s.get("battle_revision",-1)):
		# Stable real controls during held input if same offer/digest.
		# Revoked or replaced offers were already immediately cleared above.
		if not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or rendered.is_empty():
			rendered=v.duplicate(true);rendered_revision=int(s.get("battle_revision",-1));_render(s,v)
	for e in controls:
		var b:Button=e.get("button")
		if is_instance_valid(b):b.disabled=not _can(s,e)

func _panel(parent:Control)->VBoxContainer:
	var card:PanelContainer=ui._panel(parent,Color("17242b"),Color("4e605f"),4)
	return ui._v(card,3)

func _team(parent:Control,title:String,team:Array)->void:
	var col:VBoxContainer=_panel(parent);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(col,"%s · %d"%[title,team.size()],17,menu.GOLD,true)
	for row in team:
		var l:Label=ui._text(col,"%s · %s · ур. %s"%[row["nick"],ui._class(row),row["level"]],15,menu.IVORY,true)
		l.set_meta("coop_battle_roster_index",row["index"])

func _decision(parent:Control,s:Dictionary,v:Dictionary,label:String,action:String,accept:bool,color:Color)->void:
	var e:Dictionary={"action":action,"accept":accept,"identity":_identity(v),"actor_id":s.get("actor_id"),"mode":s.get("mode")}
	var b:Button=menu._button(parent,label,"coop_"+action+("_yes" if accept else "_no"),func():_send(e),0,40,color)
	e["button"]=b;controls.append(e);b.disabled=not _can(s,e)

func _own_receipt(s:Dictionary,v:Dictionary)->Dictionary:
	if s.get("mode")!="guest":return {}
	var r:Variant=s.get("last_receipt",{})
	if not r is Dictionary or r.get("durable")!=true or r.get("actor_id")!=s.get("actor_id") or r.get("id")!=v.get("job_id") or r.get("kind")!=v.get("kind") or not r.get("battle") is Dictionary or not s.get("actor_id") in r["battle"].get("humans",[]) or not r.get("result") is Dictionary:return {}
	return r

func _render(s:Dictionary,v:Dictionary)->void:
	ui._clear(rows);controls.clear()
	match str(v.get("state","")):
		"waiting":
			var intro:VBoxContainer=_panel(rows)
			ui._text(intro,str(KIND_NAMES.get(v["kind"],"Совместный бой"))+" · "+v["title"],20,menu.IVORY,true)
			ui._text(intro,"Предложил: %s · ваша энергия при резерве: %d · %s"%[v["initiator"],v["own_energy_cost"],"Ручной бой" if bool(v.get("manual",false)) else "Автобой"],16,menu.GOLD,true)
			var answer_row:HBoxContainer=ui._h(intro,8)
			for a in v["answers"]:
				var text:String=("%s (вы)"%a["nick"] if a["own"] else str(a["nick"]))+" · "+("согласие" if a["accepted"] else "ждём")
				var l:Label=ui._text(answer_row,text,16,menu.GREEN if a["accepted"] else menu.MUTED,true);l.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var actions:HBoxContainer=ui._h(intro,8)
			if not v["own_accepted"]:
				_decision(actions,s,v,"Подтвердить этот состав","battle_respond",true,menu.GREEN)
				_decision(actions,s,v,"Отклонить","battle_respond",false,menu.RED)
			else:_decision(actions,s,v,"Отозвать согласие","battle_cancel",false,menu.RED)
			ui._text(intro,"Согласие относится только к этому точному составу. При изменении условий хозяин потребует новое согласие.",15,menu.MUTED,true)
			var teams:HBoxContainer=ui._h(rows,6)
			_team(teams,"Сторона 1",v["left"]);_team(teams,"Сторона 2",v["right"])
		"booked":
			var p:VBoxContainer=_panel(rows)
			ui._text(p,str(KIND_NAMES.get(v["kind"],"Совместный бой"))+" · резерв записан",20,menu.GREEN,true)
			ui._text(p,"Каноническая запись: "+v["job_id"],15,menu.MUTED,true)
			ui._text(p,"Бой завершится по единым часам хозяина. Ваш итог появится только после сохранения.",16,menu.IVORY,true)
		"completed":
			var p:VBoxContainer=_panel(rows)
			ui._text(p,str(KIND_NAMES.get(v["kind"],"Совместный бой"))+" · завершён",20,menu.GREEN,true)
			ui._text(p,"Каноническая запись: "+v["job_id"],15,menu.MUTED,true)
			var r:Dictionary=_own_receipt(s,v)
			if not r.is_empty():
				var outcome:Dictionary=r["result"]
				if outcome.get("viewer_side") is int and outcome.get("won") is bool:
					ui._text(p,"Ваш итог: "+("победа" if outcome["won"] else "поражение"),20,menu.GREEN if outcome["won"] else menu.RED,true)
				var reward:Variant=outcome.get("reward",{})
				if reward is Dictionary and not reward.is_empty():
					var parts:PackedStringArray=[]
					if reward.has("gold"):parts.append("%s зол."%ui._fmt(reward["gold"]))
					if reward.has("xp"):parts.append("%s опыта"%ui._fmt(reward["xp"]))
					if reward.has("item_count"):parts.append("%s предметов"%reward["item_count"])
					if not parts.is_empty():ui._text(p,"Ваша сохранённая награда: "+" · ".join(parts),16,menu.GOLD,true)
			elif s.get("mode")=="host":ui._text(p,"Ваш личный исход — в сохранённом отчёте боя мира.",16,menu.MUTED,true)
			else:ui._text(p,"Личная квитанция этого боя пока недоступна.",16,menu.MUTED,true)
		_:
			ui._text(rows,"Когда игрок предложит реальный совместный состав, здесь появятся его участники и ваше явное решение. Неподтверждённый бой не резервирует энергию.",16,menu.MUTED,true)
