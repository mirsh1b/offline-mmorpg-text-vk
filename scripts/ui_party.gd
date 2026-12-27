extends RefCounted

const Timing=preload("res://scripts/ui_group_timing.gd")
const GOLD=Color("e4c28a")
const IVORY=Color("eee9df")
const MUTED=Color("adb8bd")
const TEAL=Color("7dc5c8")
const GREEN=Color("9cd09b")
const RED=Color("ea9b8a")
const PANEL=Color("1b2932")
const EDGE=Color("485751")
const MODES={"normal":"Обычный","elite":"Элитный","heroic":"Героический"}
var ui
var Party
var goal_id=0
var goal_stage=1
var goal_mode="normal"
var filter_query=""
var page=0
var draft_goal:Array=[]
const PAGE_SIZE=12

func render(owner)->void:
	ui=owner
	Party=load("res://scripts/parties.gd")
	if Party==null:return
	var p=ui._actor()
	var party=Party.party_of(ui.game,p)
	ui._scene_banner("dungeon","Группы и поиск союзников","Соберите настоящих бойцов сервера. Каждый член группы должен соответствовать требованиям этапа; награды и энергия честные.",180)
	Timing.mount(ui,ui.center,party)
	if party.is_empty():_browse(p)
	else:_members(party,p)

func signature()->String:
	if ui==null or Party==null:return ""
	var actor=ui._actor();var party=Party.party_of(ui.game,actor)
	if party.is_empty():return str([str(actor.get("party_id","")),int(Time.get_ticks_msec()/5000.0)])
	var member_states=[]
	for id in party.get("members",[]):
		var member=ui._find_actor(str(id));var job=Timing.actor_job(ui.game,str(id))
		member_states.append([id,member.get("online",false),ui._energy(member),job.get("job_id",""),job.get("status","")])
	return str([party.get("id",""),party.get("members",[]),hash(party.get("applications",[])),hash(party.get("invitations",[])),hash(party.get("last_result",{})),party.get("stage",1),party.get("difficulty","normal"),party.get("dungeon_id",0),party.get("target_size",3),party.get("open",true),party.get("next_dungeon_at",0),Timing.group_signature(ui.game,party),member_states,int(ui.game.time_min)])

func _pending(party:Dictionary)->bool:
	var v=party.get("pending_battle",null)
	if v is Dictionary or v is Array:return not v.is_empty()
	if v is bool:return v
	return v!=null and not str(v).is_empty()

func _available(party:Dictionary={})->bool:
	return not ui._catching_up() and not ui._manual_active() and not Timing.busy(ui.game) and not _pending(party) and not Timing.group_locked(ui.game,party)

func _is_leader(party:Dictionary,p:Dictionary)->bool:
	return str(party.get("leader_id",""))==str(p.get("id",""))

func _goal_text(mode:String,id:int,stage:int)->String:
	var ds=ui.Combat.dungeons(mode)
	if id<0 or id>=ds.size():return "Неизвестная цель"
	return "%s · %s · этап %d" % [MODES.get(mode,mode),ds[id].get("name","Подземелье"),stage]

func _browse(p:Dictionary)->void:
	var create_card=ui._panel(ui.center,PANEL,EDGE,6)
	var v=ui._v(create_card,4);var row=ui._h(v,8)
	ui._text(row,"Создать группу",21,GOLD)
	var name=LineEdit.new();name.text="Отряд Рубежа";name.max_length=28;name.custom_minimum_size=Vector2(220,32);name.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.add_child(name)
	ui._text(row,"Бойцов",15,MUTED)
	var target=SpinBox.new();target.min_value=2;target.max_value=5;target.value=3;target.custom_minimum_size.x=92;row.add_child(target)
	var open=CheckButton.new();open.text="Открытая";open.button_pressed=true;row.add_child(open)
	var create=ui._button(row,"Основать группу",func():
		if not _available():return
		if Timing.status(ui.game).get("ok",false):
			# Creation and changing the goal are separate canonical activities.
			# Retain a visible draft, never submit the second job before the
			# first is saved or report its desired goal as a completed change.
			draft_goal=[goal_id,goal_stage,goal_mode,int(target.value),open.button_pressed]
			ui._action("party_create",[name.text.strip_edges(),open.button_pressed,int(target.value)])
		else:
			var result=ui.game.party_create(name.text.strip_edges(),open.button_pressed,int(target.value))
			if result is Dictionary and result.get("ok",false):ui.game.party_set_goal(goal_id,goal_stage,goal_mode,int(target.value),open.button_pressed)
			elif result is Dictionary:ui._show_notice(str(result.get("error","Не удалось создать группу")))
			ui._render_center()
	,174,35,GREEN)
	create.disabled=not _available()
	ui._text(v,("Черновик цели (примените после создания): " if Timing.status(ui.game).get("ok",false) else "Цель: ")+_goal_text(goal_mode,goal_id,goal_stage),15,TEAL,true)
	var invitations:Array=[]
	for g in ui.game.parties:
		for invitation in g.get("invitations",[]):
			if str(invitation.get("actor_id",""))==str(p.get("id","")):invitations.append(g)
	var invite_row=ui._h(ui.center,8)
	ui._text(invite_row,"Приглашения · %d"%invitations.size(),20,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if invitations.is_empty():ui._text(invite_row,"Нет входящих приглашений",15,MUTED)
	else:
		var list=OptionButton.new();list.custom_minimum_size.x=220
		for g in invitations:list.add_item(str(g.get("name","Группа")))
		invite_row.add_child(list)
		ui._button(invite_row,"Вступить",func():ui._action("party_respond_invite",[str(invitations[list.selected].get("id","")),true]),105,32,GREEN).disabled=not _available()
		ui._button(invite_row,"Отклонить",func():ui._action("party_respond_invite",[str(invitations[list.selected].get("id","")),false]),110,32,RED).disabled=not _available()
	var title=ui._h(ui.center,7)
	ui._text(title,"Действующие группы",23,GOLD)
	var q=LineEdit.new();q.placeholder_text="Поиск группы, лидера или цели";q.text=filter_query;q.size_flags_horizontal=Control.SIZE_EXPAND_FILL;q.custom_minimum_size.y=32
	q.text_submitted.connect(func(value):filter_query=value.strip_edges();page=0;ui._render_center());title.add_child(q)
	ui._button(title,"Найти",func():filter_query=q.text.strip_edges();page=0;ui._render_center(),92,32,TEAL)
	if not filter_query.is_empty():ui._button(title,"Сброс",func():filter_query="";page=0;ui._render_center(),75,32)
	ui._button(title,"Обновить",ui._render_center,114,32)
	var groups:Array=[]
	for a in Party.list_open(ui.game,p):
		var g=a.get("party",a)
		if not g is Dictionary or g.is_empty():continue
		var leader=ui._find_actor(str(g.get("leader_id","")))
		var goal=_goal_text(str(g.get("difficulty","normal")),int(g.get("dungeon_id",0)),int(g.get("stage",1)))
		if not filter_query.is_empty() and not (str(g.get("name",""))+" "+str(leader.get("nick",""))+" "+goal).to_lower().contains(filter_query.to_lower()):continue
		groups.append(g)
	var pages=maxi(1,ceili(float(groups.size())/PAGE_SIZE));page=clampi(page,0,pages-1)
	var table=ui._panel(ui.center,PANEL,EDGE,0);var rows=ui._v(table,0)
	for i in range(page*PAGE_SIZE,mini(groups.size(),(page+1)*PAGE_SIZE)):
		var g=groups[i];var leader=ui._find_actor(str(g.get("leader_id","")))
		var c=PanelContainer.new();c.custom_minimum_size.y=38;c.add_theme_stylebox_override("panel",ui._flat_box(Color("1d2b34") if i%2==0 else Color("18252e"),Color("3e4a50"),8,3,true));rows.add_child(c)
		var r=ui._h(c,8)
		if not leader.is_empty():ui._portrait(r,leader,32)
		var caption=ui._v(r,1);caption.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(caption,str(g.get("name","Группа")),18,GOLD,true)
		ui._text(caption,"Лидер: "+str(leader.get("nick","?")),14,MUTED)
		ui._text(r,_goal_text(str(g.get("difficulty","normal")),int(g.get("dungeon_id",0)),int(g.get("stage",1))),16,IVORY,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var count=ui._text(r,"%d/%d" % [g.get("members",[]).size(),g.get("target_size",3)],16,TEAL);count.custom_minimum_size.x=86
		var pending=false
		for app in g.get("applications",[]):
			if str(app.get("actor_id",""))==str(p.get("id","")):pending=true;break
		var join=ui._button(r,"Заявка отправлена" if pending else ("Вступить" if g.get("open",false) else "Подать заявку"),func():ui._action("party_join",[str(g.get("id",""))]),172,32,GREEN)
		join.disabled=not _available() or pending or g.get("members",[]).size()>=g.get("target_size",3) or _pending(g) or Timing.group_locked(ui.game,g)
	if groups.is_empty():ui._text(rows,"Нет подходящих групп. Создайте свою, чтобы пригласить реальных союзников.",17,MUTED,true)
	var pager=ui._h(ui.center,6);var prev=ui._button(pager,"‹ Назад",func():page-=1;ui._render_center(),96,32);prev.disabled=page==0
	var label=ui._text(pager,"Страница %d / %d · %d групп" % [page+1,pages,groups.size()],16,MUTED);label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var next=ui._button(pager,"Далее ›",func():page+=1;ui._render_center(),96,32);next.disabled=page>=pages-1

func _members(party:Dictionary,p:Dictionary)->void:
	var leader=_is_leader(party,p)
	var head=ui._h(ui.center,8)
	ui._text(head,str(party.get("name","Отряд")),28,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._button(head,"Обновить",ui._render_center,111,40)
	ui._button(head,"Выйти",func():_confirm("Покинуть группу?","party_leave",[]),91,40,RED).disabled=not _available(party)
	if leader:ui._button(head,"Распустить",func():_confirm("Распустить группу?","party_disband",[]),120,40,RED).disabled=not _available(party)
	ui._text(ui.center,"Цель: "+_goal_text(str(party.get("difficulty","normal")),int(party.get("dungeon_id",0)),int(party.get("stage",1)))+" · %d/%d · побед %d" % [party.get("members",[]).size(),party.get("target_size",3),party.get("wins",0)],19,TEAL,true)
	var members=Party.members(ui.game,str(party.get("id","")))
	var grid=GridContainer.new();grid.columns=5;grid.add_theme_constant_override("h_separation",7);ui.center.add_child(grid)
	for a in members:
		var id=str(a.get("id",""))
		var c=ui._v(grid,3);c.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._roster_card(c,a,"ЛИДЕР" if id==str(party.get("leader_id","")) else ("ОНЛАЙН" if a.get("online",id=="player") else "ОФЛАЙН"),str(a.get("nick","?")),"Ур. %d · %s" % [a.get("level",1),Party.role(a)],"Мощь %s · %d эн." % [ui._fmt(ui._stat_power(a)),ui._energy(a)],func():ui._profile(id),id==str(p.get("id","")),215)
		var reason=Party._available(ui.game,a,str(party.get("difficulty","normal")),int(party.get("dungeon_id",0)),int(party.get("stage",1)))
		var job=Timing.actor_job(ui.game,id)
		var status=Timing.job_caption(job,int(ui.game.time_scale)==0) if not job.is_empty() else ("Готов" if reason.is_empty() else reason)
		ui._text(c,status,14,GREEN if reason.is_empty() and job.is_empty() else RED,true)
		if leader and id!=str(p.get("id","")):ui._button(c,"Исключить",func():_confirm("Исключить "+str(a.get("nick","?"))+"?","party_kick",[id]),0,34,RED).disabled=not _available(party)
	if leader:
		_goal_controls(party)
		_start_controls(ui.center,party)
		ui._text(ui.center,"Заявки и подбор союзников",22,GOLD)
		for app in party.get("applications",[]):
			var id=str(app.get("actor_id",""));var a=ui._find_actor(id)
			if a.is_empty():continue
			var row=ui._h(ui.center,8);ui._text(row,"%s · ур. %d" % [a.get("nick","?"),a.get("level",1)],17,IVORY,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
			ui._button(row,"Принять",func():ui._action("party_decide_application",[id,true]),105,35,GREEN).disabled=not _available(party)
			ui._button(row,"Отклонить",func():ui._action("party_decide_application",[id,false]),111,35,RED).disabled=not _available(party)
		_render_real_peer_candidates(party,p)
		var candidates=Party.lfg_candidates(ui.game,p,str(party.get("difficulty","normal")),int(party.get("dungeon_id",0)),int(party.get("stage",1)),10)
		for c in candidates:
			var a=c.get("actor",{});var id=str(a.get("id",""))
			if id.is_empty():continue
			var row=ui._h(ui.center,7);ui._portrait(row,a,32)
			var v=ui._v(row,2);v.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			ui._text(v,"%s · %s · ур. %d" % [a.get("nick","?"),c.get("role",ui._class(a)),a.get("level",1)],17,ui._nick_color(a),true)
			ui._text(v,"%s · %s (×%.2f) · дружба %s" % [("Подходит" if str(c.get("reason","")).is_empty() else str(c.get("reason",""))),ui._power_line(a),float(c.get("power_ratio",1.0)),str(snappedf(float(c.get("friendship",0)),.01))],15,MUTED,true)
			var invite=ui._button(row,"Пригласить",func():ui._action("party_invite",[id]),128,38,GREEN)
			invite.disabled=not _available(party) or not bool(c.get("eligible",false)) or party.get("members",[]).size()>=party.get("target_size",3)
	else:
		ui._text(ui.center,"Лидер группы выбирает цель. Вы можете начать назначенный поход вместе с готовыми членами.",18,MUTED,true)
		_start_controls(ui.center,party)
	var last=party.get("last_result",{})
	if not last.is_empty() and not Timing.status(ui.game).get("pending_save",false):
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

func _render_real_peer_candidates(party:Dictionary,actor:Dictionary)->void:
	if not ui.has_method("_coop_peer_actors"):return
	var peers:Array=ui._coop_peer_actors().filter(func(a):return a.get("id")!=actor.get("id") and not a.get("id") in party.get("members",[]))
	if peers.is_empty():return
	ui._text(ui.center,"Игроки вашего совместного мира",19,GOLD)
	for a in peers:
		var id:String=str(a["id"]);var row=ui._h(ui.center,7);ui._portrait(row,a,32)
		var v=ui._v(row,2);v.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(v,"%s · игрок · %s · ур. %d"%[a.get("nick","Герой"),ui._class(a),a.get("level",1)],17,ui._nick_color(a),true)
		var reason:String=Party._gate(a,str(party.get("difficulty","normal")),int(party.get("dungeon_id",0)),int(party.get("stage",1)))
		if not Party._free_member(ui.game,a):reason="Не в сети, занят или уже в группе."
		var pending:bool=Party._find(party.get("invitations",[]),id)>=0
		ui._text(v,"Решение принимает настоящий игрок." if reason.is_empty() else reason,15,MUTED,true)
		var invite=ui._button(row,"Приглашён" if pending else "Пригласить",func():ui._action("party_invite",[id]),128,38,GREEN)
		invite.disabled=pending or not _available(party) or not reason.is_empty() or party.get("members",[]).size()>=int(party.get("target_size",3))

func _goal_controls(party:Dictionary)->void:
	var card=ui._panel(ui.center,PANEL,EDGE,6)
	var row=ui._h(card,7)
	ui._text(row,"Цель группы",21,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var has_draft=draft_goal.size()==5
	if has_draft and draft_goal==[party.get("dungeon_id",0),party.get("stage",1),party.get("difficulty","normal"),party.get("target_size",3),party.get("open",true)]:
		draft_goal.clear();has_draft=false
	if has_draft:
		ui._text(ui.center,"Черновик выбран до создания группы. Примените его отдельным действием.",15,TEAL,true)
	var mode=OptionButton.new()
	for k in MODES:mode.add_item(MODES[k])
	mode.select(maxi(0,MODES.keys().find(str(draft_goal[2] if has_draft else party.get("difficulty","normal")))));row.add_child(mode)
	var dungeon=OptionButton.new()
	for d in ui.Combat.dungeons():dungeon.add_item(str(d.get("name","Подземелье")))
	dungeon.select(clampi(int(draft_goal[0] if has_draft else party.get("dungeon_id",0)),0,dungeon.item_count-1));row.add_child(dungeon)
	ui._text(row,"Этап",15,MUTED)
	var stage=SpinBox.new();stage.min_value=1;stage.max_value=4;stage.value=int(draft_goal[1] if has_draft else party.get("stage",1));stage.custom_minimum_size.x=80;row.add_child(stage)
	ui._text(row,"Бойцов",15,MUTED)
	var size=SpinBox.new();size.min_value=2;size.max_value=5;size.value=int(draft_goal[3] if has_draft else party.get("target_size",3));size.custom_minimum_size.x=80;row.add_child(size)
	var open=CheckButton.new();open.text="Открытая";open.button_pressed=bool(draft_goal[4] if has_draft else party.get("open",true));row.add_child(open)
	var apply=ui._button(row,"Применить",func():
		if not _available(party):return
		draft_goal=[dungeon.selected,int(stage.value),MODES.keys()[mode.selected],int(size.value),open.button_pressed]
		ui._action("party_set_goal",draft_goal.duplicate())
	,120,34)
	apply.disabled=not _available(party)

func _start_controls(parent:Control,party:Dictionary)->void:
	ui._formation_selector(parent)
	var card=ui._panel(parent,PANEL,EDGE,6);var row=ui._h(card,8)
	var info=ui._v(row,2);info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var remaining=maxi(0,ceili(float(party.get("next_dungeon_at",0))-float(ui.game.time_min)));var pending=_pending(party);var count=0
	for a in Party.members(ui.game,str(party.get("id",""))):
		if Party._available(ui.game,a,str(party.get("difficulty","normal")),int(party.get("dungeon_id",0)),int(party.get("stage",1))).is_empty():count+=1
	ui._text(info,"К выходу готово: %d / %d · 15 энергии на бойца" % [count,party.get("members",[]).size()],18,TEAL,true)
	if remaining>0:ui._text(info,"Отдых группы: ещё %d мин."%remaining,15,MUTED)
	ui._text(info,"Каждый герой получает собственную награду только за реальное участие.",15,MUTED,true)
	var attack=ui._button(row,"Начать ручной поход" if ui.manual_mode else "Выйти в подземелье группой",func():ui._action("party_dungeon",[int(party.get("dungeon_id",0)),int(party.get("stage",1)),ui.manual_mode,str(party.get("difficulty","normal")),[]],false),265,44,GREEN)
	attack.disabled=not _available(party) or remaining>0 or pending or count<2 or not Party._available(ui.game,ui._actor(),str(party.get("difficulty","normal")),int(party.get("dungeon_id",0)),int(party.get("stage",1))).is_empty()

func _confirm(title:String,method:String,args:Array)->void:
	var d=ConfirmationDialog.new();d.title=title;d.dialog_text="Изменится действующая группа. Подтвердите действие.";d.ok_button_text="Подтвердить";d.cancel_button_text="Отмена"
	d.confirmed.connect(func():ui._action(method,args);d.queue_free());d.canceled.connect(d.queue_free);ui.add_child(d);d.popup_centered(Vector2i(530,210))
