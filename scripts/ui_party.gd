extends RefCounted

const GOLD=Color("f6d590")
const IVORY=Color("f1f8fb")
const MUTED=Color("bfd2df")
const TEAL=Color("5ce4ed")
const GREEN=Color("a0dc8b")
const RED=Color("f29685")
const PANEL=Color("142c39")
const EDGE=Color("438da0")
const MODES={"normal":"Обычный","elite":"Элитный","heroic":"Героический"}
var ui
var Party
var goal_id=0
var goal_stage=1
var goal_mode="normal"
var filter_query=""
var page=0
const PAGE_SIZE=8

func render(owner)->void:
	ui=owner
	Party=load("res://scripts/parties.gd")
	if Party==null:return
	var p=ui._actor()
	var party=Party.party_of(ui.game,p)
	ui._scene_banner("dungeon","Группы и поиск союзников","Соберите настоящих бойцов сервера. Каждый член группы должен соответствовать требованиям этапа; награды и энергия честные.",180)
	if party.is_empty():_browse(p)
	else:_members(party,p)

func _pending(party:Dictionary)->bool:
	var v=party.get("pending_battle",null)
	if v is Dictionary or v is Array:return not v.is_empty()
	if v is bool:return v
	return v!=null and not str(v).is_empty()

func _is_leader(party:Dictionary,p:Dictionary)->bool:
	return str(party.get("leader_id",""))==str(p.get("id",""))

func _goal_text(mode:String,id:int,stage:int)->String:
	var ds=ui.Combat.dungeons(mode)
	if id<0 or id>=ds.size():return "Неизвестная цель"
	return "%s · %s · этап %d" % [MODES.get(mode,mode),ds[id].get("name","Подземелье"),stage]

func _browse(p:Dictionary)->void:
	var split=ui._h(ui.center,8)
	var card=ui._panel(split,PANEL,EDGE,10);card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var v=ui._v(card,6)
	ui._text(v,"Создать группу",25,GOLD)
	var name=LineEdit.new();name.text="Отряд Рубежа";name.max_length=28;name.custom_minimum_size.y=41;v.add_child(name)
	var row=ui._h(v,6)
	var target=SpinBox.new();target.min_value=2;target.max_value=5;target.value=3;row.add_child(target)
	ui._text(row,"бойцов",16,MUTED)
	var open=CheckButton.new();open.text="Открытая";open.button_pressed=true;row.add_child(open)
	ui._text(v,"Цель: "+_goal_text(goal_mode,goal_id,goal_stage),16,TEAL,true)
	ui._button(v,"Основать группу",func():
		var result=ui.game.party_create(name.text.strip_edges(),open.button_pressed,int(target.value))
		if result is Dictionary and result.get("ok",false):ui.game.party_set_goal(goal_id,goal_stage,goal_mode,int(target.value),open.button_pressed)
		elif result is Dictionary:ui._show_notice(str(result.get("error","Не удалось создать группу")))
		ui._render_center()
	,0,45,GREEN)
	var inv=ui._panel(split,PANEL,EDGE,10);inv.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var vi=ui._v(inv,6);ui._text(vi,"Приглашения",25,GOLD)
	var found=0
	for g in ui.game.parties:
		for invitation in g.get("invitations",[]):
			if str(invitation.get("actor_id",""))!=str(p.get("id","")):continue
			found+=1
			var r=ui._h(vi,6)
			ui._text(r,str(g.get("name","Группа")),17,IVORY,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
			ui._button(r,"Вступить",func():ui._action("party_respond_invite",[str(g.get("id","")),true]),100,36,GREEN)
			ui._button(r,"Нет",func():ui._action("party_respond_invite",[str(g.get("id","")),false]),62,36,RED)
	if found==0:ui._text(vi,"Нет входящих приглашений.",16,MUTED,true)
	var title=ui._h(ui.center,6)
	ui._text(title,"Действующие группы",24,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._button(title,"Обновить",ui._render_center,114,37)
	var groups:Array=Party.list_open(ui.game,p)
	
	var pages=maxi(1,ceili(float(groups.size())/PAGE_SIZE));page=clampi(page,0,pages-1)
	for g in groups.slice(page*PAGE_SIZE,mini(groups.size(),(page+1)*PAGE_SIZE)):
		if g.has("party"):g=g.get("party",{})
		if not g is Dictionary or g.is_empty():continue
		var c=ui._panel(ui.center,PANEL,EDGE,7)
		var r=ui._h(c,8)
		var leader=ui._find_actor(str(g.get("leader_id","")))
		if not leader.is_empty():ui._portrait(r,leader,48)
		var info=ui._v(r,2);info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(info,str(g.get("name","Группа")),20,GOLD,true)
		ui._text(info,"Лидер: %s · %d/%d · %s" % [leader.get("nick","?"),g.get("members",[]).size(),g.get("target_size",3),_goal_text(str(g.get("difficulty","normal")),int(g.get("dungeon_id",0)),int(g.get("stage",1)))],15,MUTED,true)
		var pending=false
		for app in g.get("applications",[]):
			if str(app.get("actor_id",""))==str(p.get("id","")):pending=true;break
		var join=ui._button(r,"Заявка отправлена" if pending else ("Вступить" if g.get("open",false) else "Подать заявку"),func():ui._action("party_join",[str(g.get("id",""))]),165,41,GREEN)
		join.disabled=pending or g.get("members",[]).size()>=g.get("target_size",3) or _pending(g)
	if groups.is_empty():ui._text(ui.center,"Нет подходящих групп. Создайте свою, чтобы пригласить реальных союзников.",17,MUTED,true)
	var pager=ui._h(ui.center,6);var prev=ui._button(pager,"‹ Назад",func():page-=1;ui._render_center(),96,34);prev.disabled=page==0
	var label=ui._text(pager,"Страница %d / %d · %d групп" % [page+1,pages,groups.size()],16,MUTED);label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var next=ui._button(pager,"Далее ›",func():page+=1;ui._render_center(),96,34);next.disabled=page>=pages-1

func _members(party:Dictionary,p:Dictionary)->void:
	var leader=_is_leader(party,p)
	var head=ui._h(ui.center,8)
	ui._text(head,str(party.get("name","Отряд")),28,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._button(head,"Обновить",ui._render_center,111,40)
	ui._button(head,"Выйти",func():_confirm("Покинуть группу?","party_leave",[]),91,40,RED)
	if leader:ui._button(head,"Распустить",func():_confirm("Распустить группу?","party_disband",[]),120,40,RED)
	ui._text(ui.center,"Цель: "+_goal_text(str(party.get("difficulty","normal")),int(party.get("dungeon_id",0)),int(party.get("stage",1)))+" · %d/%d · побед %d" % [party.get("members",[]).size(),party.get("target_size",3),party.get("wins",0)],19,TEAL,true)
	var members=Party.members(ui.game,str(party.get("id","")))
	var grid=GridContainer.new();grid.columns=5;grid.add_theme_constant_override("h_separation",7);ui.center.add_child(grid)
	for a in members:
		var id=str(a.get("id",""))
		var c=ui._v(grid,3);c.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._roster_card(c,a,"ЛИДЕР" if id==str(party.get("leader_id","")) else ("ОНЛАЙН" if a.get("online",id=="player") else "ОФЛАЙН"),str(a.get("nick","?")),"Ур. %d · %s" % [a.get("level",1),Party.role(a)],"Мощь %s · %d эн." % [ui._fmt(ui._stat_power(a)),ui._energy(a)],func():ui._profile(id),id==str(p.get("id","")),215)
		var reason=Party._available(ui.game,a,str(party.get("difficulty","normal")),int(party.get("dungeon_id",0)),int(party.get("stage",1)))
		ui._text(c,"Готов" if reason.is_empty() else reason,14,GREEN if reason.is_empty() else RED,true)
		if leader and id!=str(p.get("id","")):ui._button(c,"Исключить",func():_confirm("Исключить "+str(a.get("nick","?"))+"?","party_kick",[id]),0,34,RED)
	if leader:
		_goal_controls(party)
		_start_controls(ui.center,party)
		ui._text(ui.center,"Заявки и подбор союзников",22,GOLD)
		for app in party.get("applications",[]):
			var id=str(app.get("actor_id",""));var a=ui._find_actor(id)
			if a.is_empty():continue
			var row=ui._h(ui.center,8);ui._text(row,"%s · ур. %d" % [a.get("nick","?"),a.get("level",1)],17,IVORY,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
			ui._button(row,"Принять",func():ui._action("party_decide_application",[id,true]),105,35,GREEN)
			ui._button(row,"Отклонить",func():ui._action("party_decide_application",[id,false]),111,35,RED)
		var candidates=Party.lfg_candidates(ui.game,p,str(party.get("difficulty","normal")),int(party.get("dungeon_id",0)),int(party.get("stage",1)),10)
		for c in candidates:
			var a=c.get("actor",{});var id=str(a.get("id",""))
			if id.is_empty():continue
			var row=ui._h(ui.center,7);ui._portrait(row,a,40)
			var v=ui._v(row,2);v.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			ui._text(v,"%s · %s · ур. %d" % [a.get("nick","?"),c.get("role",ui._class(a)),a.get("level",1)],18,ui._nick_color(a),true)
			ui._text(v,"%s · %s (×%.2f) · дружба %s" % [("Подходит" if str(c.get("reason","")).is_empty() else str(c.get("reason",""))),ui._power_line(a),float(c.get("power_ratio",1.0)),str(snappedf(float(c.get("friendship",0)),.01))],15,MUTED,true)
			var invite=ui._button(row,"Пригласить",func():ui._action("party_invite",[id]),128,38,GREEN)
			invite.disabled=not bool(c.get("eligible",false)) or party.get("members",[]).size()>=party.get("target_size",3)
	else:
		ui._text(ui.center,"Лидер группы выбирает цель. Вы можете начать назначенный поход вместе с готовыми членами.",18,MUTED,true)
		_start_controls(ui.center,party)
	var last=party.get("last_result",{})
	if not last.is_empty():
		var card=ui._panel(ui.center,PANEL,EDGE,8);var v=ui._v(card,5);ui._text(v,"Последний совместный поход",22,GOLD);ui._text(v,str(last.get("summary","")),17,IVORY,true)
		if ui._has_scoreboard(last):ui._button(v,"Подробная таблица участников",func():ui._show_scoreboard(last),0,40,TEAL)
		for id in last.get("participants",[]):
			var a=ui._find_actor(str(id));var contribution=last.get("contributions",{}).get(str(id),{})
			if not a.is_empty() and contribution is Dictionary:ui._text(v,"%s · урон %s · лечение %s" % [a.get("nick","?"),ui._fmt(contribution.get("damage",0)),ui._fmt(contribution.get("healing",0))],15,MUTED,true)
	var log=party.get("log",[])
	if not log.is_empty():
		ui._text(ui.center,"Хроника группы",22,GOLD)
		for idx in range(log.size()-1,maxi(-1,log.size()-7),-1):
			var entry=log[idx]
			if entry is Dictionary:ui._text(ui.center,ui._short_time(float(entry.get("time",0)))+" · "+str(entry.get("text","")),16,MUTED,true)

func _goal_controls(party:Dictionary)->void:
	var card=ui._panel(ui.center,PANEL,EDGE,9);var v=ui._v(card,6)
	ui._text(v,"Цель группы",23,GOLD)
	var row=ui._h(v,7)
	var mode=OptionButton.new()
	for k in MODES:mode.add_item(MODES[k])
	mode.select(maxi(0,MODES.keys().find(str(party.get("difficulty","normal")))));row.add_child(mode)
	var dungeon=OptionButton.new()
	for d in ui.Combat.dungeons():dungeon.add_item(str(d.get("name","Подземелье")))
	dungeon.select(clampi(int(party.get("dungeon_id",0)),0,dungeon.item_count-1));row.add_child(dungeon)
	var stage=SpinBox.new();stage.min_value=1;stage.max_value=4;stage.value=int(party.get("stage",1));stage.custom_minimum_size.x=80;row.add_child(stage)
	var size=SpinBox.new();size.min_value=2;size.max_value=5;size.value=int(party.get("target_size",3));size.custom_minimum_size.x=80;row.add_child(size)
	var open=CheckButton.new();open.text="Открытая";open.button_pressed=party.get("open",true);row.add_child(open)
	ui._button(row,"Применить",func():ui._action("party_set_goal",[dungeon.selected,int(stage.value),MODES.keys()[mode.selected],int(size.value),open.button_pressed]),120,40)
	
func _start_controls(parent:Control,party:Dictionary)->void:
	ui._formation_selector(parent)
	var card=ui._panel(parent,PANEL,EDGE,8);var v=ui._v(card,5)
	var remaining=maxi(0,ceili(float(party.get("next_dungeon_at",0))-float(ui.game.time_min)))
	var pending=_pending(party)
	var count=0
	for a in Party.members(ui.game,str(party.get("id",""))):
		if Party._available(ui.game,a,str(party.get("difficulty","normal")),int(party.get("dungeon_id",0)),int(party.get("stage",1))).is_empty():count+=1
	ui._text(v,"К выходу готово: %d / %d · 15 энергии на бойца" % [count,party.get("members",[]).size()],18,TEAL,true)
	var attack=ui._button(v,"Начать ручной поход" if ui.manual_mode else "Выйти в подземелье группой",func():ui._action("party_dungeon",[int(party.get("dungeon_id",0)),int(party.get("stage",1)),ui.manual_mode,str(party.get("difficulty","normal")),[]],false),0,49,GREEN)
	attack.disabled=remaining>0 or pending or count<2 or not Party._available(ui.game,ui._actor(),str(party.get("difficulty","normal")),int(party.get("dungeon_id",0)),int(party.get("stage",1))).is_empty()
	if remaining>0:ui._text(v,"Отдых группы: ещё %d мин." % remaining,16,MUTED)
	ui._text(v,"Все бойцы используют свою энергию и прогрессию. Награды не выдаются за отсутствие реального участия.",15,MUTED,true)

func _confirm(title:String,method:String,args:Array)->void:
	var d=ConfirmationDialog.new();d.title=title;d.dialog_text="Изменится действующая группа. Подтвердите действие.";d.ok_button_text="Подтвердить";d.cancel_button_text="Отмена"
	d.confirmed.connect(func():ui._action(method,args);d.queue_free());d.canceled.connect(d.queue_free);ui.add_child(d);d.popup_centered(Vector2i(530,210))
