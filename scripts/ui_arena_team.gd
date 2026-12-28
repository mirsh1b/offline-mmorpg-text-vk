extends RefCounted

# A presentation layer over Game.team_arena_*; no synthetic opponents, results,
# rating changes, readiness, NPC approval, scheduling or battle simulation.
const Timing=preload("res://scripts/ui_group_timing.gd")
const Heraldry=preload("res://scripts/ui_heraldry.gd")
const GOLD=Color("e4c28a")
const IVORY=Color("eee9df")
const MUTED=Color("adb8bd")
const GREEN=Color("9cd09b")
const RED=Color("ea9b8a")
const TEAL=Color("7dc5c8")
const PANEL=Color("1b2630")
const EDGE=Color("4b514c")
const PAGE_SIZE=12
var ui
var mode=1
var sections={2:"team",5:"team"}
var pages={2:0,5:0}
var recruit_pages={2:0,5:0}
var history_pages={2:0,5:0}
var queries={2:"",5:""}
var target_ids={2:"",5:""}
var form_roster={}
var form_values={}
var draft_schedule={}
var own_team:Dictionary={}

func render(owner)->void:
	ui=owner
	ui._scene_banner("arena","Арена Рубежа","Рейтинговые сражения с реальными постоянными жителями мира. Отдельные рейтинги и результаты форматов.",94)
	var enabled=ui.game.has_method("team_arena_state")
	if enabled:
		var bar=ui._h(ui.center,7)
		for pair in [[1,"1×1 · личный рейтинг"],[2,"2×2 · пара"],[5,"5×5 · команда"]]:
			var button=ui._button(bar,pair[1],func():mode=pair[0];ui._render_center(),0,37)
			ui._nav_skin(button);button.toggle_mode=true;button.set_pressed_no_signal(mode==pair[0]);button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if not enabled or mode==1:
		ui._screen_arena_solo();return
	var state=ui.game.team_arena_state(mode)
	if not state is Dictionary or not bool(state.get("ok",false)):
		ui._text(ui.center,str(state.get("error","Рейтинговый формат пока недоступен.")) if state is Dictionary else "Нет данных арены.",18,MUTED,true);return
	var team=state.get("team",{})
	if not team is Dictionary:team={}
	own_team=team
	_summary(state,team)
	Timing.mount(ui,ui.center,team,"team_arena_2v2" if mode==2 else "team_arena_5v5")
	var tabs=ui._h(ui.center,6)
	for pair in [["team","Команда и поиск"],["ladder","Рейтинг и команды"],["calendar","Расписание и защита"],["history","История боёв"]]:
		var button=ui._button(tabs,pair[1],func():sections[mode]=pair[0];ui._render_center(),0,35)
		ui._nav_skin(button);button.toggle_mode=true;button.set_pressed_no_signal(str(sections[mode])==pair[0]);button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	match str(sections[mode]):
		"ladder":_ladder(state,team)
		"calendar":_calendar(state,team)
		"history":_history(state,team)
		_:_team(state,team)

func signature()->String:
	# Rosters are genuine persistent world records; explicit refresh and the
	# selected combat result update the view without polling every server team.
	return str([mode,sections.get(mode,""),int(Time.get_ticks_msec()/5000.0)]) if ui!=null and mode in [2,5] else ""

func _action(method:String,args:Array=[],refresh:bool=true)->void:
	ui._action(method,args,refresh)

func _available()->bool:
	return not ui._catching_up() and not ui._manual_active() and not Timing.busy(ui.game) and not Timing.group_locked(ui.game,own_team,"team_arena_2v2" if mode==2 else "team_arena_5v5")

func _table(parent:Control)->VBoxContainer:
	var panel=ui._panel(parent,Color("182129"),Color("3e474b"),0)
	return ui._v(panel,0)

func _row(parent:Control,index:int,header:bool=false)->HBoxContainer:
	var card=PanelContainer.new()
	var bg=Color("2a3339") if header else (Color("1c2830") if index%2==0 else Color("18232c"))
	card.add_theme_stylebox_override("panel",ui._flat_box(bg,Color("39444a"),7,2,true));card.custom_minimum_size.y=29 if header else 38
	parent.add_child(card);return ui._h(card,8)

func _cell(parent:Control,value:String,width:int=0,size:int=16,color:Color=IVORY,expand:bool=false,center:bool=true)->Label:
	var label=ui._text(parent,value,size,color)
	label.custom_minimum_size.x=width;label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;label.tooltip_text=value;label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	if expand:label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if center:label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	return label

func _pager(parent:Control,page:int,count:int,limit:int,callback:Callable)->void:
	var total=maxi(1,ceili(float(count)/float(limit)))
	var bar=ui._h(parent,8)
	var before=ui._button(bar,"‹ Назад",func():callback.call(page-1),105,30,TEAL);before.disabled=page<=0
	_cell(bar,"%d–%d из %d · страница %d/%d"%[page*limit+1 if count>0 else 0,mini(count,(page+1)*limit),count,page+1,total],0,15,MUTED,true)
	var after=ui._button(bar,"Далее ›",func():callback.call(page+1),105,30,TEAL);after.disabled=page>=total-1

func _value(parent:Control,title:String,value:String,tip:String="")->void:
	var col=ui._v(parent,1)
	col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(col,title,13,MUTED)
	var lbl=ui._text(col,value,20,GOLD);lbl.tooltip_text=tip;lbl.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS

func _summary(state:Dictionary,team:Dictionary)->void:
	var panel=ui._panel(ui.center,Color("222c33"),Color("776448"),7)
	var row=ui._h(panel,13)
	ui._texture(row,Heraldry.crest(str(team.get("id","arena-%d"%mode))),48,48)
	if team.is_empty():
		var col=ui._v(row,2);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(col,"Нет команды %d×%d"%[mode,mode],23,GOLD)
		ui._text(col,"Создайте свою постоянную команду или подайте заявку существующей.",16,MUTED,true)
	else:
		var col=ui._v(row,2);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(col,str(team.get("name","Команда")),24,GOLD,true)
		var captain=ui._find_actor(str(team.get("captain_id","")))
		ui._text(col,"Капитан: %s · формат %d×%d"%[captain.get("nick","—"),mode,mode],15,MUTED,true)
		_value(row,"ELO",ui._fmt(team.get("rating",1000)))
		_value(row,"ПОБЕДЫ / ПОРАЖЕНИЯ","%d / %d"%[team.get("wins",0),team.get("losses",0)])
		_value(row,"СОСТАВ","%d/%d"%[state.get("members",[]).size(),mode])
		var ready=state.get("members",[]).filter(func(m):return bool(m.get("ready",false))).size()
		_value(row,"ГОТОВЫ","%d/%d"%[ready,mode],"Только реальные готовые участники")
		_value(row,"СЫГРАННОСТЬ / СПОРЫ","%d%% / %d%%"%[roundi(float(team.get("cohesion",0))*100.0),roundi(float(team.get("conflict",0))*100.0)],"Фактические показатели постоянной команды; серии побед, неудач, споры и совместные сессии меняют их.")
		_value(row,"ПРОПУСКИ",str(team.get("missed_sessions",0)),"Пропущенные совместные сессии, учтённые движком")
	ui._button(row,"Обновить",ui._render_center,114,34,TEAL)

func _team(state:Dictionary,team:Dictionary)->void:
	if team.is_empty():
		var card=ui._panel(ui.center,PANEL,EDGE,8);var v=ui._v(card,5)
		var row=ui._h(v,8)
		ui._text(row,"Основать %d×%d"%[mode,mode],22,GOLD)
		var name=LineEdit.new();name.placeholder_text="Название постоянной команды";name.max_length=32;name.custom_minimum_size=Vector2(280,34);name.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.add_child(name)
		var create=ui._button(row,"Создать",func():
			if name.text.strip_edges().is_empty():ui._show_notice("Введите название команды.")
			else:_action("team_arena_create",[mode,name.text.strip_edges()])
		,125,34,GREEN);create.disabled=not bool(state.get("can_create",false)) or not _available()
		ui._text(v,"Ваш рейтинг, состав и история будут отделены от других форматов. NPC принимают решения по реальным условиям.",16,MUTED,true)
		_ladder(state,team);return
	_match_controls(state)
	_roster(state,team)
	var apps=team.get("applications",[])
	var captain=str(team.get("captain_id",""))==str(ui._actor().get("id",""))
	if captain and apps is Array and not apps.is_empty():_applications(apps)
	if bool(state.get("can_recruit",false)):_recruit(state)
	var tools=ui._h(ui.center,8)
	ui._text(tools,"Управление членством",16,MUTED).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if bool(state.get("can_leave",false)):ui._button(tools,"Покинуть команду",func():_confirm("Покинуть команду?","Вы выйдете из постоянного состава.","Покинуть","team_arena_leave",[mode]),180,34,RED).disabled=not _available()
	if bool(state.get("can_disband",false)):ui._button(tools,"Распустить команду",func():_confirm("Распустить команду?","Состав команды будет распущен.","Распустить","team_arena_disband",[mode]),190,34,RED).disabled=not _available()

func _confirm(title:String,message:String,button:String,method:String,args:Array)->void:
	var dialog=ConfirmationDialog.new();dialog.title=title;dialog.dialog_text=message;dialog.ok_button_text=button;dialog.cancel_button_text="Отмена"
	dialog.confirmed.connect(func():_action(method,args);dialog.queue_free());dialog.canceled.connect(dialog.queue_free)
	ui.add_child(dialog);dialog.popup_centered(Vector2i(530,200))

func _match_controls(state:Dictionary)->void:
	var card=ui._panel(ui.center,Color("233136"),Color("60786d"),8)
	var v=ui._v(card,5)
	var row=ui._h(v,8)
	ui._text(row,"Рейтинговый матч",21,GOLD)
	var rivals:Array=state.get("rivals",state.get("teams",[]))
	var choices:Array=[{"id":"","name":"Автопоиск"}]
	for rival in rivals:
		if bool(rival.get("matchable",false)) or bool(rival.get("attackable",false)):
			choices.append(rival)
	var picker=OptionButton.new();picker.custom_minimum_size.x=330;picker.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var current=0
	for i in range(choices.size()):
		var rival=choices[i]
		var status="" if i==0 else (" · онлайн" if bool(rival.get("matchable",false)) else " · защита")
		picker.add_item(str(rival.get("name","Команда"))+status)
		if str(rival.get("id",""))==str(target_ids[mode]):current=i
	picker.select(current);target_ids[mode]=str(choices[current].get("id",""));row.add_child(picker)
	var online=ui._button(row,"Матч · %d эн."%state.get("energy_cost",0),func():_action("team_arena_match",[mode,str(choices[picker.selected].get("id","")),ui.manual_mode,false],false),165,35,GREEN)
	var defense=ui._button(row,"Атаковать защиту",func():_action("team_arena_match",[mode,str(choices[picker.selected].get("id","")),ui.manual_mode,true],false),185,35,GOLD)
	var reason=ui._text(v,"",15,MUTED,true)
	var update=func(index):
		var target=choices[index]
		target_ids[mode]=str(target.get("id",""))
		var live=bool(state.get("can_match",false)) and (index==0 or bool(target.get("matchable",false)))
		var async_ok=bool(state.get("can_async",false)) and index>0 and bool(target.get("attackable",false))
		online.disabled=not live or not _available();defense.disabled=not async_ok or not _available()
		online.tooltip_text=str(state.get("match_reason","")) if index==0 else str(target.get("active_reason",state.get("match_reason","")))
		defense.tooltip_text=str(state.get("async_reason","")) if index==0 else str(target.get("async_reason",state.get("async_reason","")))
		var text=str(state.get("match_reason",""))
		if index>0 and not live:text=str(target.get("active_reason",text))
		var async_text=str(state.get("async_reason","")) if index==0 else str(target.get("async_reason",state.get("async_reason","")))
		reason.text=("Онлайн: готов к поиску" if live else "Онлайн: "+(text if not text.is_empty() else "матч недоступен"))+"  ·  "+("Защита: доступна" if async_ok else "Защита: "+(async_text if not async_text.is_empty() else "выберите доступного защитника"))
	picker.item_selected.connect(update);update.call(current)
	var formation:Dictionary=state.get("formation_preference",{})
	var labels:Dictionary={"auto":"Авто по классу","front":"Авангард","back":"Тыл"}
	if not formation.is_empty():
		var source:String="Согласованный строй" if formation.get("agreed",false) else "Личный строй"
		ui._text(v,"%s: %s · личное: %s. Фактический ряд зависит от состава."%[source,labels.get(formation.get("effective","auto"),"Авто по классу"),labels.get(formation.get("personal","auto"),"Авто по классу")],15,MUTED,true)

func _roster(state:Dictionary,team:Dictionary)->void:
	var members:Array=state.get("members",[])
	ui._text(ui.center,"Постоянный состав",22,GOLD)
	var table=_table(ui.center);var header=_row(table,0,true)
	for pair in [["ГЕРОЙ",245],["КЛАСС",120],["РОЛЬ",145],["УР.",60],["ГС",90],["МОЩЬ",115],["В СЕТИ",90],["ЭНЕРГИЯ",90],["НАДЁЖНОСТЬ",105],["СЕЙЧАС",220],["ПРОФИЛЬ",105]]:
		_cell(header,pair[0],pair[1],13,MUTED,pair[0] in ["ГЕРОЙ","СЕЙЧАС"],pair[0]!="ГЕРОЙ")
	for i in range(members.size()):
		var m=members[i];var id=str(m.get("id",""));var online=bool(m.get("online",false));var ready=bool(m.get("ready",false))
		var actor=ui._find_actor(id);var row=_row(table,i);row.set_meta("arena_team_member",id)
		var who=ui._h(row,5);who.custom_minimum_size.x=245;who.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if not actor.is_empty():ui._portrait(who,actor,30)
		_cell(who,str(m.get("nick","?"))+(" · кап." if id==str(team.get("captain_id","")) else ""),0,17,IVORY,true,false)
		_cell(row,ui._class(m),120,16,ui._class_color(str(m.get("class_id",""))))
		_cell(row,_role(m),145,15,MUTED)
		_cell(row,str(m.get("level",1)),60)
		_cell(row,ui._fmt(m.get("gear_score",0)),90,16,TEAL)
		_cell(row,ui._fmt(m.get("power",0)),115,16,GOLD)
		_cell(row,"В сети" if online else "Офлайн",90,15,GREEN if online else MUTED)
		_cell(row,str(m.get("energy",0)),90,15,IVORY)
		var reliability=roundi(float(m.get("reliability",0))*100.0)
		var trust=_cell(row,"%d%%"%reliability,105,15,GREEN if reliability>=75 else MUTED)
		trust.tooltip_text="Надёжность: %d%% · заслуги %d%% · участвовал %d · пропустил %d"%[reliability,roundi(float(m.get("merit",0))*100.0),m.get("attended",0),m.get("missed",0)]
		var job=Timing.actor_job(ui.game,id)
		var availability=Timing.job_caption(job,int(ui.game.time_scale)==0) if not job.is_empty() else ("Готов" if ready else str(m.get("reason","Не готов")))
		_cell(row,availability,220,15,GREEN if ready and job.is_empty() else MUTED,true)
		var profile=ui._button(row,"Профиль",func():ui._profile(id),105,30,TEAL);profile.disabled=actor.is_empty()
	if members.size()<mode:
		_cell(_row(table,members.size()),"Свободных мест: %d"%(mode-members.size()),0,16,MUTED,true,false)

func _role(m:Dictionary)->String:
	var role=str(m.get("role",""))
	if role in ["tank","defender"]:return "Защитник"
	if role in ["caster","mage"]:return "Маг"
	if role in ["striker","damage","dps"]:return "Урон"
	if role=="captain":return "Капитан"
	if not role.is_empty():return role
	return str({"warrior":"Защитник","assassin":"Дуэлянт","mage":"Заклинатель","berserker":"Фронтовой боец","archer":"Дальний физический урон"}.get(str(m.get("class_id","")),"Боец"))

func _applications(apps:Array)->void:
	ui._text(ui.center,"Заявки",22,GOLD)
	var table=_table(ui.center)
	for i in range(apps.size()):
		var app=apps[i];var id=str(app.get("actor_id",app.get("id","")));var a=ui._find_actor(id)
		if a.is_empty():continue
		var row=_row(table,i);ui._portrait(row,a,30)
		_cell(row,str(a.get("nick","?")),180,17,IVORY,true,false)
		_cell(row,ui._class(a),120,15,MUTED)
		_cell(row,"Ур. %d · ГС %s"%[a.get("level",1),ui._fmt(ui._gear_score(a))],170,15,TEAL)
		ui._button(row,"Профиль",func():ui._profile(id),105,30,TEAL)
		ui._button(row,"Принять",func():_action("team_arena_decide_application",[mode,id,true]),105,30,GREEN).disabled=not _available()
		ui._button(row,"Отклонить",func():_action("team_arena_decide_application",[mode,id,false]),115,30,RED).disabled=not _available()

func _recruit(state:Dictionary)->void:
	var candidates:Array=state.get("candidates",[])
	var title=ui._h(ui.center,8)
	ui._text(title,"Набор постоянного состава",22,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(title,"Только реальные NPC · согласие зависит от условий",15,MUTED)
	if candidates.is_empty():ui._text(ui.center,"Нет доступных кандидатов.",16,MUTED,true);return
	var limit=5 if mode==5 else 7
	var page=clampi(int(recruit_pages[mode]),0,maxi(0,ceili(float(candidates.size())/float(limit))-1));recruit_pages[mode]=page
	var table=_table(ui.center);var h=_row(table,0,true)
	for pair in [["КАНДИДАТ",240],["КЛАСС",110],["УР.",55],["ГС",85],["МОЩЬ",110],["В СЕТИ",90],["ОЦЕНКА / ПОРОГ",125],["УСЛОВИЯ",240],["ДЕЙСТВИЕ",130]]:
		_cell(h,pair[0],pair[1],13,MUTED,pair[0] in ["КАНДИДАТ","УСЛОВИЯ"],pair[0]!="КАНДИДАТ")
	for i in range(page*limit,mini(candidates.size(),(page+1)*limit)):
		var c=candidates[i];var id=str(c.get("id",""));var actor=ui._find_actor(id);var eligible=bool(c.get("eligible",false))
		var row=_row(table,i);row.set_meta("arena_team_candidate",id)
		var who=ui._h(row,6);who.custom_minimum_size.x=240;who.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if not actor.is_empty():ui._portrait(who,actor,30)
		var nick=ui._button(who,str(c.get("nick","?")),func():ui._profile(id),0,29,IVORY);nick.flat=true;nick.size_flags_horizontal=Control.SIZE_EXPAND_FILL;nick.disabled=actor.is_empty()
		_cell(row,ui._class(c),110,15,ui._class_color(str(c.get("class_id",""))))
		_cell(row,str(c.get("level",1)),55)
		_cell(row,ui._fmt(c.get("gear_score",0)),85,15,TEAL)
		_cell(row,ui._fmt(c.get("power",0)),110,16,GOLD)
		_cell(row,"В сети" if c.get("online",false) else "Офлайн",90,15,GREEN if c.get("online",false) else MUTED)
		var score=_cell(row,"%.2f / %.2f"%[float(c.get("score",0)),float(c.get("threshold",0))],125,15,GREEN if eligible else MUTED)
		score.tooltip_text="Реальная оценка отбора %.2f / %.2f · надёжность %d%% · активный вклад %d%% · ближайший знакомый %d%%"%[float(c.get("score",0)),float(c.get("threshold",0)),roundi(100.0*float(c.get("reliability",0))),roundi(100.0*float(c.get("merit",0))),roundi(100.0*float(c.get("closest_friendship",0)))]
		_cell(row,str(c.get("reason","")),240,15,GREEN if eligible else MUTED,true)
		var invite=ui._button(row,"Пригласить",func():_action("team_arena_recruit",[mode,id]),130,30,GREEN);invite.disabled=not eligible or not _available();invite.tooltip_text=str(c.get("reason",""))
	_pager(ui.center,page,candidates.size(),limit,func(n):recruit_pages[mode]=n;ui._render_center())

func _ladder(state:Dictionary,team:Dictionary)->void:
	var teams:Array=state.get("standings",state.get("teams",[])).duplicate()
	var all_rivals:Array=state.get("rivals",state.get("teams",[]))
	var rival_by_id:Dictionary={}
	for rival in all_rivals:rival_by_id[str(rival.get("id",""))]=rival
	teams.sort_custom(func(a,b):
		if int(a.get("rating",1000))!=int(b.get("rating",1000)):return int(a.get("rating",1000))>int(b.get("rating",1000))
		if int(a.get("wins",0))!=int(b.get("wins",0)):return int(a.get("wins",0))>int(b.get("wins",0))
		return str(a.get("id",""))<str(b.get("id","")))
	var rank:Dictionary={}
	for i in range(teams.size()):rank[str(teams[i].get("id",""))]=i+1
	var title=ui._h(ui.center,8);ui._text(title,"Рейтинг %d×%d"%[mode,mode],22,GOLD)
	var search=LineEdit.new();search.placeholder_text="Название или капитан";search.text=str(queries[mode]);search.custom_minimum_size=Vector2(240,32);search.size_flags_horizontal=Control.SIZE_EXPAND_FILL;title.add_child(search)
	search.text_submitted.connect(func(value):queries[mode]=value.strip_edges();pages[mode]=0;ui._render_center())
	ui._button(title,"Найти",func():queries[mode]=search.text.strip_edges();pages[mode]=0;ui._render_center(),82,32,TEAL)
	if not str(queries[mode]).is_empty():ui._button(title,"Сброс",func():queries[mode]="";pages[mode]=0;ui._render_center(),76,32)
	if not str(queries[mode]).is_empty():teams=teams.filter(func(t):return (str(t.get("name",""))+" "+str(ui._find_actor(str(t.get("captain_id",""))).get("nick",""))).to_lower().contains(str(queries[mode]).to_lower()))
	var limit=PAGE_SIZE-3 if ui.chat_expanded else PAGE_SIZE
	var page=clampi(int(pages[mode]),0,maxi(0,ceili(float(teams.size())/float(limit))-1));pages[mode]=page
	var table=_table(ui.center);var header=_row(table,0,true)
	for pair in [["#",42],["КОМАНДА",245],["КАПИТАН",180],["ELO",100],["П / П",100],["СОСТАВ",92],["ГОТОВЫ",90],["СТАТУС",210],["ДЕЙСТВИЕ",175]]:
		_cell(header,pair[0],pair[1],13,MUTED,pair[0] in ["КОМАНДА","СТАТУС"],pair[0]!="КОМАНДА")
	for i in range(page*limit,mini(teams.size(),(page+1)*limit)):
		var t=teams[i];var id=str(t.get("id",""));var rival:Dictionary=rival_by_id.get(id,t);var own=id==str(team.get("id",""));var row=_row(table,i);row.set_meta("arena_team_standing",id)
		_cell(row,str(rank.get(id,i+1)),42,15,GOLD)
		_cell(row,str(t.get("name","Команда"))+(" · вы" if own else ""),245,17,GOLD if own else IVORY,true,false)
		var captain=str(t.get("captain_id",""));var actor=ui._find_actor(captain)
		var profile=ui._button(row,str(actor.get("nick","—")),func():ui._profile(captain),180,29,MUTED);profile.flat=true;profile.disabled=actor.is_empty();profile.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		_cell(row,ui._fmt(t.get("rating",1000)),100,16,GOLD)
		_cell(row,"%d / %d"%[t.get("wins",0),t.get("losses",0)],100)
		_cell(row,"%d/%d"%[t.get("members_count",t.get("members",[]).size()),mode],92)
		_cell(row,str(rival.get("ready_count",0)),90,15,TEAL)
		var matchable=bool(rival.get("matchable",false));var attackable=bool(rival.get("attackable",false))
		_cell(row,"Ваша команда" if own else ("Онлайн матч" if matchable else ("Защита доступна" if attackable else str(rival.get("active_reason","Недоступна")))),210,15,GREEN if matchable or attackable else MUTED,true)
		if team.is_empty():
			var apply=ui._button(row,"Подать заявку",func():_action("team_arena_apply",[mode,id]),175,30,GREEN)
			apply.disabled=not bool(rival.get("can_apply",false)) or not _available();apply.tooltip_text=str(rival.get("apply_reason",""))
		elif not own:
			var challenge=ui._button(row,"Выбрать соперника",func():target_ids[mode]=id;sections[mode]="team";ui._render_center(),175,30,TEAL);challenge.disabled=not (matchable or attackable)
		else:_cell(row,"—",175,15,MUTED)
	if teams.is_empty():_cell(_row(table,0),"Команд по выбранным условиям нет.",0,16,MUTED,true,false)
	_pager(ui.center,page,teams.size(),limit,func(n):pages[mode]=n;ui._render_center())

func _slot_ranges(slots:Array)->String:
	# Absolute weekly half-hour masks come from TeamArena, with actual work
	# already excluded. Display the real available ranges, not whole outer hours.
	var days:PackedStringArray=["Д1","Д2","Д3","Д4","Д5","Д6","Д7"]
	var lines:PackedStringArray=[]
	for day in range(7):
		var ranges:PackedStringArray=[];var n:int=0
		while n<48:
			if not day*48+n in slots:n+=1;continue
			var start:int=n
			while n<48 and day*48+n in slots:n+=1
			ranges.append("%02d:%02d–%02d:%02d"%[start/2,30*(start%2),n/2,30*(n%2)])
		if not ranges.is_empty():lines.append(days[day]+": "+", ".join(ranges))
	return " · ".join(lines)

func _calendar(state:Dictionary,team:Dictionary)->void:
	if team.is_empty():
		ui._heading(ui.center,"Расписание команды","Чтобы согласовывать совместное время и состав защиты, сначала вступите в постоянную команду.")
		return
	var schedule=team.get("schedule",{})
	var defense=team.get("defense",{})
	if not schedule is Dictionary:schedule={}
	if not defense is Dictionary:defense={}
	var split=ui._h(ui.center,8)
	var left=ui._v(split,7);left.size_flags_horizontal=Control.SIZE_EXPAND_FILL;left.size_flags_stretch_ratio=1.35
	var right=ui._v(split,7);right.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var card=ui._panel(left,PANEL,EDGE,8);var v=ui._v(card,6)
	ui._text(v,"Игровое окно совместных матчей",22,GOLD)
	ui._text(v,"5×5: согласованное окно обязательно. 2×2: играют, когда оба участника готовы; окно добровольно.",16,MUTED,true)
	var row=ui._h(v,9)
	var start_hour=clampi(int(schedule.get("start_hour",18)),0,23);var end_hour=clampi(int(schedule.get("end_hour",21)),0,23)
	var approved=schedule.get("approved_by",[]);var approval_count=approved.size() if approved is Array else 0
	_value(row,"ВНЕШНИЙ ИНТЕРВАЛ","%02d:00 – %02d:00"%[start_hour,end_hour] if not schedule.is_empty() else "Не согласовано","Фактическая доступность внутри интервала показана отдельно.")
	_value(row,"СОГЛАСИЕ","%d/%d"%[approval_count,mode],_names(approved))
	_value(row,"СТАТУС","Утверждено" if schedule.get("approved",false) else "Ожидает согласия")
	if not schedule.is_empty():
		var slot_text:String=_slot_ranges(schedule.get("slots",[]))
		ui._text(v,"Действительные общие отрезки: "+(slot_text if not slot_text.is_empty() else "нет"),15,TEAL,true)
		ui._text(v,"Подтверждение окна не означает будущую явку и не гарантирует матч.",14,MUTED,true)
	var captain=str(team.get("captain_id",""))==str(ui._actor().get("id",""))
	if bool(state.get("can_schedule",false)) and not captain:
		var approval=ui._button(v,"Подтвердить предложенное окно",func():_action("team_arena_schedule",[mode,start_hour,end_hour]),0,34,GREEN)
		approval.disabled=schedule.is_empty() or not _available()
		approval.tooltip_text="Капитан предлагает время, участник подтверждает только текущее предложение."
	if bool(state.get("can_schedule",false)) and captain:
		var form=ui._h(v,6)
		ui._text(form,"Окно",16,GOLD)
		var start=OptionButton.new();var finish=OptionButton.new()
		for hour in range(24):start.add_item("%02d:00"%hour);finish.add_item("%02d:00"%hour)
		start.custom_minimum_size.x=112;finish.custom_minimum_size.x=112;form.add_child(start);ui._text(form,"—",18,MUTED);form.add_child(finish)
		var draft=draft_schedule.get(mode,[start_hour,end_hour]);start.select(int(draft[0]));finish.select(int(draft[1]))
		var approve=ui._button(form,"Согласовать",func():_action("team_arena_schedule",[mode,start.selected,finish.selected]),165,34,GREEN)
		var hint=ui._text(v,"",15,MUTED,true)
		var TeamArena=load("res://scripts/team_arena.gd")
		var update=func(_idx):
			draft_schedule[mode]=[start.selected,finish.selected]
			var duration:int=posmod(finish.selected-start.selected,24)
			var preview:Dictionary={}
			if duration>=1 and duration<=6 and TeamArena!=null and TeamArena.has_method("schedule_preview"):
				preview=TeamArena.schedule_preview(ui.game,ui._actor(),mode,start.selected,finish.selected)
			approve.disabled=not bool(preview.get("ok",false)) or not _available()
			if duration<1 or duration>6:hint.text="Выберите окно от 1 до 6 часов."
			elif not bool(preview.get("ok",false)):hint.text=str(preview.get("reason","Общие отрезки недоступны."))
			else:
				var slots:Array=preview.get("proposal",{}).get("slots",[])
				hint.text="Общие отрезки черновика: "+_slot_ranges(slots)+". Изменение требует согласования."
		start.item_selected.connect(update);finish.item_selected.connect(update);update.call(0)
		var suggestions=state.get("schedule_suggestions",[])
		if suggestions is Array and not suggestions.is_empty():
			ui._text(v,"Подходящие интервалы · фактические отрезки и пересечения",16,MUTED,true)
			for choice in suggestions.slice(0,4):
				var line=ui._h(v,6)
				var a=int(choice.get("start_hour",0));var b=int(choice.get("end_hour",0))
				var suggestion=ui._button(line,"%02d:00–%02d:00"%[a,b],func():start.select(a);finish.select(b);update.call(0),126,30,TEAL)
				var summary:String="По 30 мин.: %d · пересечений с отмеченным: %d"%[choice.get("slots",[]).size(),choice.get("guild_conflicts",0)]
				var label=ui._text(line,summary,14,RED if int(choice.get("guild_conflicts",0))>0 else MUTED,true);label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
				suggestion.tooltip_text=_slot_ranges(choice.get("slots",[]))
	var upcoming:Array=state.get("attendance_windows",state.get("upcoming",[])).duplicate()
	for event in upcoming:
		if event.has("end_calendar_min"):event["end_min"]=event["end_calendar_min"]
	upcoming.append_array(state.get("guild_upcoming",[]))
	upcoming.sort_custom(func(a,b):return float(a.get("calendar_min",0))<float(b.get("calendar_min",0)))
	if not upcoming.is_empty():
		ui._text(left,"Ближайшие события",21,GOLD)
		var table=_table(left)
		for i in range(mini(5,upcoming.size())):
			var e=upcoming[i];var line=_row(table,i)
			_cell(line,ui._time_string(float(e.get("calendar_min",ui._display_time()))),157,15,TEAL)
			var col=ui._v(line,1);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			ui._text(col,str(e.get("title","Событие")),16,IVORY,true)
			var reserved=bool(e.get("reserved",false))
			var is_window=e.has("window_key")
			var caption="Запланировано" if e.get("state","")=="planned" else "Доступно с этого времени"
			if is_window:
				caption="Ваше участие отмечено" if reserved else "Окно согласовано, вы не записаны"
				caption+=" · до "+ui._time_string(float(e.get("end_calendar_min",ui._calendar())))
				var count:int=0
				for id in team.get("members",[]):
					if str(team.get("rsvp",{}).get(str(id),{}).get("window_key",""))==str(e.get("window_key","")):count+=1
				caption+=" · записаны %d/%d"%[count,team.get("members",[]).size()]
			ui._text(col,caption,14,MUTED,true)
			var reason:String=str(e.get("reason",""))
			if not reason.is_empty():ui._text(col,reason,14,RED,true)
			elif bool(e.get("conflict",false)):_cell(line,"Пересечение",108,14,RED)
			if is_window and ui.game.has_method("team_arena_set_attendance"):
				var window_key=str(e["window_key"])
				var button=ui._button(line,"Снять" if reserved else "Участвовать",func():
					if not _available():return
					var fresh:Dictionary=ui.game.team_arena_state(mode)
					for current in fresh.get("attendance_windows",[]):
						if str(current.get("window_key",""))==window_key and bool(current.get("reserved",false))==reserved and bool(current.get("can_cancel" if reserved else "can_reserve",false)):
							_action("team_arena_set_attendance",[window_key,not reserved]);return
					ui._show_notice("Окно или условия участия изменились.");ui._render_center()
				,115,32,TEAL if reserved else GREEN)
				button.disabled=not bool(e.get("can_cancel" if reserved else "can_reserve",false)) or not _available()
				button.tooltip_text=reason if not reason.is_empty() else "Добровольная отметка действует после завершения операции. Матч не гарантирован."
		ui._button(left,"Все события · общий календарь",func():ui._go("calendar"),0,33,TEAL)
	_defense(state,team,defense,right)

func _names(ids)->String:
	if not ids is Array:return ""
	var names:Array=[]
	for id in ids:
		var a=ui._find_actor(str(id));names.append(str(a.get("nick","?")))
	return ", ".join(names)

func _defense(state:Dictionary,team:Dictionary,defense:Dictionary,parent:Control)->void:
	var card=ui._panel(parent,PANEL,EDGE,8);var v=ui._v(card,5)
	var h=ui._h(v,8);ui._text(h,"Состав защиты",22,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var approved=defense.get("approved_by",[]);var count=approved.size() if approved is Array else 0
	ui._text(h,"%d/%d согласий · %s"%[count,mode,"утверждён" if defense.get("approved",false) else "не утверждён"],16,GREEN if defense.get("approved",false) else MUTED).tooltip_text=_names(approved)
	ui._text(v,"Утверждённый строй используется в активных матчах и асинхронной защите вместо личных предпочтений. Изменение командного строя требует нового согласования.",15,MUTED,true)
	var ids:Array=team.get("members",[]).duplicate()
	var stored=defense.get("member_ids",[])
	if stored is Array and stored.size()==ids.size() and stored.all(func(id):return id in ids):ids=stored.duplicate()
	var formations:Array=["auto","front","back"]
	var previous=defense.get("formation",[])
	if not form_roster.has(mode) or form_roster[mode]!=ids:
		form_roster[mode]=ids.duplicate();form_values[mode]=[]
		for i in range(ids.size()):
			var actor=ui._find_actor(str(ids[i]))
			form_values[mode].append(str(previous[i]) if previous is Array and previous.size()==ids.size() else str(actor.get("combat_formation","auto")))
	var captain=str(team.get("captain_id",""))==str(ui._actor().get("id",""))
	if not captain and previous is Array and previous.size()==ids.size():form_values[mode]=previous.duplicate()
	var can=bool(state.get("can_approve_defense",false)) and ids.size()==mode and _available() and (captain or not defense.is_empty())
	var table=_table(v)
	for i in range(ids.size()):
		var id=str(ids[i]);var actor=ui._find_actor(id);var row=_row(table,i)
		if not actor.is_empty():ui._portrait(row,actor,30)
		_cell(row,str(actor.get("nick","?")),145,17,IVORY,true,false)
		_cell(row,ui._class(actor),100,15,MUTED)
		var order=OptionButton.new();for label in ["Авто по классу","Авангард","Тыл"]:order.add_item(label)
		order.select(maxi(0,formations.find(str(form_values[mode][i]))));order.custom_minimum_size.x=180;order.disabled=not can or not captain;row.add_child(order)
		order.item_selected.connect(func(idx):form_values[mode][i]=formations[idx])
	var submit=ui._button(v,"Предложить / подтвердить состав" if captain else "Подтвердить состав",func():_action("team_arena_approve_defense",[mode,ids.duplicate(),form_values[mode].duplicate()]),0,35,GREEN)
	submit.disabled=not can;submit.tooltip_text="Подтверждение возможно только для полного действительного состава."

func _history(state:Dictionary,team:Dictionary)->void:
	var events:Array=state.get("history",team.get("history",[])).duplicate()
	events.sort_custom(func(a,b):return float(a.get("time",0))>float(b.get("time",0)))
	ui._heading(ui.center,"История рейтинговых матчей %d×%d"%[mode,mode],"Каждая запись отражает завершённое сражение и фактическое изменение Elo.")
	var limit=15 if not ui.chat_expanded else 12
	var page=clampi(int(history_pages[mode]),0,maxi(0,ceili(float(events.size())/float(limit))-1));history_pages[mode]=page
	var table=_table(ui.center);var header=_row(table,0,true)
	for pair in [["ВРЕМЯ",95],["СОПЕРНИК",245],["РЕЖИМ",160],["ИСХОД",130],["ELO ДО",95],["ELO ПОСЛЕ",110],["ИЗМЕНЕНИЕ",105],["СОСТАВ",270]]:
		_cell(header,pair[0],pair[1],13,MUTED,pair[0] in ["СОПЕРНИК","СОСТАВ"],pair[0]!="СОПЕРНИК")
	for i in range(page*limit,mini(events.size(),(page+1)*limit)):
		var e=events[i];var won=bool(e.get("won",false));var row=_row(table,i);row.set_meta("arena_team_history",str(e.get("receipt","")))
		_cell(row,ui._short_time(float(e.get("time",0))),95,15,MUTED)
		_cell(row,str(e.get("opponent_name","Команда")),245,17,IVORY,true,false)
		_cell(row,("Атака защиты" if e.get("attacking",false) else "Защита") if e.get("asynchronous",false) else "Онлайн",160,15,TEAL)
		_cell(row,("Победа" if won else "Поражение")+(" · отказ" if e.get("forfeit",false) else ""),130,15,GREEN if won else RED)
		_cell(row,ui._fmt(e.get("rating_before",1000)),95)
		_cell(row,ui._fmt(e.get("rating_after",1000)),110,16,GOLD)
		_cell(row,"%+d"%e.get("delta",0),105,16,GREEN if int(e.get("delta",0))>=0 else RED)
		_cell(row,_names(e.get("members",[])),270,15,MUTED,true,false)
	if events.is_empty():_cell(_row(table,0),"Пока нет завершённых матчей.",0,17,MUTED,true,false)
	_pager(ui.center,page,events.size(),limit,func(n):history_pages[mode]=n;ui._render_center())
	var logs=team.get("log",[])
	if logs is Array and not logs.is_empty():
		ui._button(ui.center,"Хроника состава · %d событий"%logs.size(),func():_show_log(logs),0,34,TEAL)

func _show_log(logs:Array)->void:
	var dialog=AcceptDialog.new();dialog.title="Хроника постоянной команды";dialog.ok_button_text="Закрыть"
	var scroll=ScrollContainer.new();scroll.custom_minimum_size=Vector2(900,480);scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;dialog.add_child(scroll)
	var body=ui._v(scroll,6);body.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(body,"Только фактические изменения состава, согласования и события совместной игры.",16,MUTED,true)
	for i in range(logs.size()-1,-1,-1):
		var entry=logs[i];var r=ui._h(body,8)
		_cell(r,ui._short_time(float(entry.get("time",0))),100,15,TEAL)
		ui._text(r,str(entry.get("text","")),16,IVORY,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui.add_child(dialog);dialog.confirmed.connect(dialog.queue_free);dialog.canceled.connect(dialog.queue_free);dialog.popup_centered(Vector2i(940,530))
