extends RefCounted

const SocialSkin=preload("res://scripts/ui_social_skin.gd")
const GroupVisual=preload("res://scripts/ui_group_visual.gd")
const VaultVisual=preload("res://scripts/ui_vault_visual.gd")
const Present=preload("res://scripts/battle_stats_presenter.gd")
const Timing=preload("res://scripts/ui_group_timing.gd")
const GroupTiming=preload("res://scripts/group_timing.gd")
const Locks=preload("res://scripts/group_activity_lock.gd")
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
# Local, unsaved input state; the engine still chooses a real creation goal.
var create_name:String="Отряд Рубежа"
var create_size:int=3
var create_open:bool=true
var create_goal:Array=[]
var draft_job_id:String=""
var draft_party_id:String=""
var edit_party_id:String=""
var edit_goal:Array=[]
var edit_dirty:bool=false
var goal_apply_job:String=""
var world_token:String=""
var filter_query=""
var directory_filter:int=0
var inspected_party_id:String=""
var page=0
var draft_goal:Array=[]
const PAGE_SIZE=12

func render(owner)->void:
	ui=owner
	Party=load("res://scripts/parties.gd")
	if Party==null:return
	var p=ui._actor()
	var token:String=str(ui.game.world_nonce)
	if token!=world_token:
		world_token=token;create_name="Отряд Рубежа";create_size=3;create_open=true;create_goal.clear()
		draft_goal.clear();draft_job_id="";draft_party_id="";edit_goal.clear();edit_party_id="";edit_dirty=false;goal_apply_job=""
		inspected_party_id="";filter_query="";directory_filter=0;page=0
	var party=Party.party_of(ui.game,p)
	if str(party.get("id",""))!=draft_party_id and not draft_party_id.is_empty():draft_goal.clear();draft_party_id=""
	# Owned party has one focused scene masthead, not two stacked banners.
	if party.is_empty():ui._scene_banner("dungeon","Группы и поиск союзников","Соберите настоящих бойцов сервера. Каждый член группы должен соответствовать требованиям этапа; награды и энергия честные.",86)
	Timing.mount(ui,ui.center,party)
	if party.is_empty():
		var inspected:Dictionary=Party.get_party(ui.game,inspected_party_id)
		if not inspected.is_empty():_inspect(inspected,p)
		else:inspected_party_id="";_browse(p)
	else:inspected_party_id="";_members(party,p)

func signature()->String:
	if ui==null or Party==null:return ""
	var actor=ui._actor();var party=Party.party_of(ui.game,actor)
	if party.is_empty():
		# Retain the current inspection until a real departure/disband. The
		# timed refresh also tracks readiness and pending requests in the list.
		return str([str(actor.get("party_id","")),int(Time.get_ticks_msec()/5000.0),int(ui.game.time_min),actor.get("level",1),ui._energy(actor),hash(actor.get("progress",{})),Timing.busy(ui.game)])
	var member_states=[]
	for id in party.get("members",[]):
		var member=ui._find_actor(str(id));var job=Timing.actor_job(ui.game,str(id))
		member_states.append([id,member.get("online",false),ui._energy(member),job.get("job_id",""),job.get("status","")])
	return str([party.get("id",""),party.get("members",[]),hash(party.get("log",[])),hash(party.get("applications",[])),hash(party.get("invitations",[])),hash(party.get("last_result",{})),party.get("stage",1),party.get("difficulty","normal"),party.get("dungeon_id",0),party.get("target_size",3),party.get("open",true),party.get("next_dungeon_at",0),Timing.group_signature(ui.game,party),member_states,int(ui.game.time_min)])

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

func _goal_options(actor:Dictionary)->Array:
	var options:Array=[]
	for difficulty in ui.Combat.available_difficulties(actor):
		for dungeon in ui.Combat.dungeons(difficulty):
			for stage in range(1,dungeon.get("stages",[]).size()+1):
				if Party._gate(actor,str(difficulty),int(dungeon.id),stage).is_empty():options.append([int(dungeon.id),stage,str(difficulty)])
	return options

func _goal_picker(parent:Control,actor:Dictionary,desired:Array,automatic:bool,changed:Callable)->OptionButton:
	var choices:Array=_goal_options(actor)
	var picker=OptionButton.new();picker.size_flags_horizontal=Control.SIZE_EXPAND_FILL;picker.custom_minimum_size.x=260
	if automatic:
		var natural:Dictionary=Party._goal(ui.game,actor)
		picker.add_item("Авто · "+_goal_text(str(natural.difficulty),int(natural.dungeon_id),int(natural.stage)))
		picker.set_item_metadata(0,[])
		picker.tooltip_text="Автоматическая цель выбирается движком при создании; явная цель подтверждается после создания."
	for option in choices:
		var idx:int=picker.item_count
		picker.add_item(_goal_text(option[2],option[0],option[1]));picker.set_item_metadata(idx,option)
	var selected:int=choices.find(desired)
	picker.select(selected+1 if automatic else selected)
	picker.item_selected.connect(func(index):
		if index<0 or index>=picker.item_count:return
		var goal:Variant=picker.get_item_metadata(index)
		if goal is Array:changed.call(goal.duplicate())
	)
	parent.add_child(picker)
	return picker

func on_activity_completed(outcome:Dictionary)->void:
	if not outcome.get("durable",false) or outcome.get("actor_id")!="player":return
	var kind:String=str(outcome.get("action",{}).get("kind",""));var job:String=str(outcome.get("job_id",""))
	var result:Dictionary=outcome.get("result",{})
	if kind=="party_create" and not draft_job_id.is_empty() and job==draft_job_id:
		draft_job_id=""
		var actual:Dictionary=Party.party_of(ui.game,ui._actor())
		var created:Dictionary=result.get("party",{})
		if result.get("ok",false) and not actual.is_empty() and actual.get("id")==created.get("id") and actual.get("leader_id")==ui._actor().get("id"):
			draft_party_id=str(actual.id) if not draft_goal.is_empty() else ""
			create_goal.clear()
		else:draft_goal.clear();draft_party_id=""
	if kind=="party_set_goal" and not goal_apply_job.is_empty() and job==goal_apply_job:
		goal_apply_job=""
		if result.get("ok",false):edit_dirty=false;draft_goal.clear();draft_party_id=""

func _invite_reason(party:Dictionary,actor:Dictionary,accept:bool)->String:
	var actor_id:String=str(actor.get("id",""))
	if party.is_empty() or Party._find(party.get("invitations",[]),actor_id)<0:return "Приглашение больше недоступно."
	if not Party._online(ui.game,actor) or not _available():return "Герой занят; дождитесь завершения текущего действия."
	if _pending(party) or Timing.group_locked(ui.game,party):return "Группа занята или согласует состав."
	if Locks.enabled(ui.game):
		var args:Dictionary={"party_id":str(party.id),"accept":accept}
		var scope:Dictionary=GroupTiming._scope("party_respond_invite",actor_id,args,ui.game.parties,ui.game.team_arena_data,GroupTiming._actor_ids(ui.game,actor_id,args))
		if not scope.get("ok",false):return str(scope.get("error","Приглашение недоступно."))
		for key in scope.get("group_keys",[]):
			if Locks.occupied(ui.game,key):return "Другая групповая операция ещё выполняется."
	if accept:
		if not Party._free_member(ui.game,actor) or party.get("members",[]).size()>=int(party.get("target_size",3)):return "Группа заполнена или герой уже в пати."
		return Party._gate(actor,str(party.get("difficulty","normal")),int(party.get("dungeon_id",0)),int(party.get("stage",1)))
	return ""

func _respond_invite(id:String,accept:bool)->void:
	var actual:Dictionary=Party.get_party(ui.game,id)
	var reason:String=_invite_reason(actual,ui._actor(),accept)
	if not reason.is_empty():ui._show_notice(reason);ui._render_center(true);return
	ui._action("party_respond_invite",[id,accept])

func _party_invitations(p:Dictionary)->void:
	var invitations:Array=[]
	for g in ui.game.parties:
		for invitation in g.get("invitations",[]):
			if str(invitation.get("actor_id",""))==str(p.get("id","")):invitations.append([g,invitation])
	ui._text(ui.center,"Приглашения · %d"%invitations.size(),20,GOLD)
	if invitations.is_empty():ui._text(ui.center,"Нет входящих приглашений",15,MUTED);return
	for pair in invitations:
		var g:Dictionary=pair[0];var request:Dictionary=pair[1];var id:String=str(g.id)
		var card=SocialSkin.surface(ui,ui.center,TEAL,4);var row=ui._h(card,7)
		var leader:Dictionary=ui._find_actor(str(g.get("leader_id","")))
		if not leader.is_empty():ui._portrait(row,leader,35)
		var info=ui._v(row,2);info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(info,"%s · %d/%d · Лидер: %s"%[g.get("name","Группа"),g.get("members",[]).size(),g.get("target_size",3),leader.get("nick","—")],17,GOLD,true)
		var sender:Dictionary=ui._find_actor(str(request.get("by","")))
		var caption:String=_goal_text(str(g.get("difficulty","normal")),int(g.get("dungeon_id",0)),int(g.get("stage",1)))
		if not sender.is_empty():caption+=" · От "+str(sender.get("nick",""))
		var reason:String=_invite_reason(g,p,true)
		var detail=ui._text(info,caption+" · "+("Можно вступить" if reason.is_empty() else reason),15,GREEN if reason.is_empty() else MUTED,true)
		detail.set_meta("party_invitation_detail",id)
		var yes=ui._button(row,"Вступить",func():_respond_invite(id,true),116,34,GREEN)
		yes.disabled=not reason.is_empty();yes.tooltip_text=reason;yes.set_meta("party_invite_accept",id)
		var refuse:String=_invite_reason(g,p,false)
		var no=ui._button(row,"Отклонить",func():_respond_invite(id,false),126,34,RED)
		no.disabled=not refuse.is_empty();no.tooltip_text=refuse;no.set_meta("party_invite_decline",id)

func _browse(p:Dictionary)->void:
	var create_card=SocialSkin.surface(ui,ui.center,GOLD,6)
	var v=ui._v(create_card,4)
	SocialSkin.chapter(ui,v,"Создать группу","Цель и доступность задаёт реальный герой")
	var row=ui._h(v,8)
	var name=LineEdit.new();name.text=create_name;name.max_length=28;name.custom_minimum_size=Vector2(220,32);name.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	name.text_changed.connect(func(value):create_name=value);name.set_meta("party_create_name",true);row.add_child(name)
	ui._text(row,"Бойцов",15,MUTED)
	var target=SpinBox.new();target.min_value=2;target.max_value=5;target.value=create_size;target.custom_minimum_size.x=92
	target.value_changed.connect(func(value):create_size=int(value));target.set_meta("party_create_size",true);row.add_child(target)
	var open=CheckButton.new();open.text="Открытая";open.button_pressed=create_open
	open.toggled.connect(func(value):create_open=value);open.set_meta("party_create_open",true);row.add_child(open)
	var create=ui._button(row,"Основать группу",func():
		if not _available():return
		var explicit:Array=create_goal.duplicate()
		if not explicit.is_empty() and not Party._gate(p,explicit[2],explicit[0],explicit[1]).is_empty():
			ui._show_notice("Выбранная цель больше недоступна.");ui._render_center(true);return
		var result:Variant=ui._action("party_create",[create_name.strip_edges(),create_open,create_size],false)
		if not result is Dictionary or not result.get("ok",false):return
		draft_goal=[] if explicit.is_empty() else explicit+[create_size,create_open]
		draft_party_id="";draft_job_id=str(result.get("job_id",""))
		if draft_job_id.is_empty() and result.get("party") is Dictionary:
			var actual:Dictionary=Party.party_of(ui.game,p)
			if actual.get("id")==result["party"].get("id") and not draft_goal.is_empty():draft_party_id=str(actual.id)
		ui._render_center(true)
		,174,35,GREEN)
	create.disabled=not _available();create.set_meta("party_create_submit",true)
	var goal_row=ui._h(v,6);ui._text(goal_row,"Цель",15,MUTED)
	if not create_goal.is_empty() and not create_goal in _goal_options(p):create_goal.clear()
	var pick=_goal_picker(goal_row,p,create_goal,true,func(value):create_goal=value)
	pick.set_meta("party_create_goal",true)
	ui._text(v,"Авто — текущая цель движка. Явную цель подтвердите отдельно после создания.",15,TEAL,true)
	_party_invitations(p)
	var title=SocialSkin.chapter(ui,ui.center,"Действующие группы")
	var q=LineEdit.new();q.placeholder_text="Поиск группы, лидера или цели";q.text=filter_query;q.size_flags_horizontal=Control.SIZE_EXPAND_FILL;q.custom_minimum_size.y=32
	q.text_submitted.connect(func(value):filter_query=value.strip_edges();page=0;ui._render_center());title.add_child(q)
	ui._button(title,"Найти",func():filter_query=q.text.strip_edges();page=0;ui._render_center(),92,32,TEAL)
	if not filter_query.is_empty():ui._button(title,"Сброс",func():filter_query="";page=0;ui._render_center(),75,32)
	ui._button(title,"Обновить",ui._render_center,114,32)
	var filters=ui._h(ui.center,8)
	var filter=OptionButton.new();filter.set_meta("party_directory_filter",true)
	for value in ["Все группы","Доступно вступление","Мои заявки"]:filter.add_item(value)
	filter.select(directory_filter);filter.custom_minimum_size.x=195;filters.add_child(filter)
	filter.item_selected.connect(func(idx):directory_filter=idx;page=0;ui._render_center())
	ui._text(filters,"Состав и готовность видны даже в полной группе или пока герой отдыхает.",15,MUTED,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var groups:Array=[]
	var reasons:Dictionary={}
	var actor_id:String=str(p.get("id",""))
	for g in ui.game.parties:
		if not g is Dictionary or g.is_empty():continue
		var leader=ui._find_actor(str(g.get("leader_id","")))
		var goal=_goal_text(str(g.get("difficulty","normal")),int(g.get("dungeon_id",0)),int(g.get("stage",1)))
		if not filter_query.is_empty() and not (str(g.get("name",""))+" "+str(leader.get("nick",""))+" "+goal).to_lower().contains(filter_query.to_lower()):continue
		var gid:String=str(g.get("id",""))
		reasons[gid]=_join_reason(g,p)
		if directory_filter==1 and not str(reasons[gid]).is_empty():continue
		if directory_filter==2 and Party._find(g.get("applications",[]),actor_id)<0:continue
		groups.append(g)
	# Useful groups first; stable tie-break by actual creation id.
	groups.sort_custom(func(a,b):
		var pa:bool=Party._find(a.get("applications",[]),actor_id)>=0;var pb:bool=Party._find(b.get("applications",[]),actor_id)>=0
		if pa!=pb:return pa
		var ja:bool=str(reasons[str(a.get("id",""))]).is_empty();var jb:bool=str(reasons[str(b.get("id",""))]).is_empty()
		if ja!=jb:return ja
		return str(a.get("id",""))<str(b.get("id","")))
	var pages=maxi(1,ceili(float(groups.size())/PAGE_SIZE));page=clampi(page,0,pages-1)
	var table=SocialSkin.surface(ui,ui.center,EDGE,0);var rows=ui._v(table,0)
	var header=SocialSkin.row(ui,rows,0,true)
	SocialSkin.cell_label(ui._text(header,"ГРУППА · ЛИДЕР",14,MUTED),176,1.35)
	SocialSkin.cell_label(ui._text(header,"ЦЕЛЬ",14,MUTED),193,1.5)
	SocialSkin.cell_label(ui._text(header,"СОСТАВ · ГОТОВЫ",14,MUTED),136,.8)
	var act=ui._text(header,"СОСТАВ И ВСТУПЛЕНИЕ",14,MUTED);act.custom_minimum_size.x=238;act.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	for i in range(page*PAGE_SIZE,mini(groups.size(),(page+1)*PAGE_SIZE)):
		var g=groups[i];var leader=ui._find_actor(str(g.get("leader_id","")))
		var r=SocialSkin.row(ui,rows,i);r.set_meta("social_party_directory_row",str(g.get("id","")))
		var identity=ui._h(r,8);SocialSkin.cols(identity,176,1.35)
		if not leader.is_empty():ui._portrait(identity,leader,35)
		var caption=ui._v(identity,0);caption.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(caption,str(g.get("name","Группа")),18,GOLD,true)
		ui._text(caption,"Лидер: "+str(leader.get("nick","?")),14,MUTED,true)
		var goal=ui._text(r,_goal_text(str(g.get("difficulty","normal")),int(g.get("dungeon_id",0)),int(g.get("stage",1))),16,IVORY,true)
		SocialSkin.cols(goal,193,1.5);goal.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		var size_col=ui._v(r,1);SocialSkin.cols(size_col,136,.8)
		var roster: Array=Party.members(ui.game,str(g.get("id","")))
		var filled:int=roster.size();var capacity:int=int(g.get("target_size",3))
		var ready:int=_ready_count(g,roster)
		var count=ui._text(size_col,"%d/%d · гот.: %d" % [filled,capacity,ready],16,TEAL,true)
		count.set_meta("party_directory_ready",str(g.get("id","")))
		count.tooltip_text="Готовность участников к этапу; отдых группы и текущий поход проверяются отдельно."
		SocialSkin.segment_slots(ui,size_col,filled,capacity)
		var actions=ui._v(r,1);actions.custom_minimum_size.x=238
		var buttons=ui._h(actions,4);var gid:String=str(g.get("id",""))
		var inspect=ui._button(buttons,"Состав",func():inspected_party_id=gid;ui._render_center(),98,32,TEAL)
		inspect.set_meta("party_directory_inspect",gid)
		_add_join_button(buttons,g,p)
		var why:String=str(reasons[gid])
		var state=ui._text(actions,why if not why.is_empty() else ("Открытая группа" if g.get("open",false) else "По решению лидера"),14,MUTED if not why.is_empty() else GREEN,true)
		state.set_meta("party_directory_join_state",gid)
	if groups.is_empty():ui._text(rows,"По выбранным условиям групп нет." if not ui.game.parties.is_empty() else "В мире пока нет групп. Создайте свою, чтобы пригласить реальных союзников.",17,MUTED,true)
	var pager=ui._h(ui.center,6);var prev=ui._button(pager,"‹ Назад",func():page-=1;ui._render_center(),96,32);prev.disabled=page==0
	var label=ui._text(pager,"Страница %d / %d · %d групп" % [page+1,pages,groups.size()],16,MUTED);label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var next=ui._button(pager,"Далее ›",func():page+=1;ui._render_center(),96,32);next.disabled=page>=pages-1

# Membership permissions and combat readiness are separate. Joining is an
# actual canonical action; the presentation only checks the same gate/scope.
func _join_reason(g:Dictionary,p:Dictionary)->String:
	if g.is_empty():return "Группа больше не существует."
	if Party._find(g.get("applications",[]),str(p.get("id","")))>=0:return "Заявка ожидает решения."
	if g.get("members",[]).size()>=int(g.get("target_size",3)):return "Группа заполнена."
	if _pending(g) or Timing.group_locked(ui.game,g):return "Группа занята."
	if not _available() or not Party._free_member(ui.game,p):return "Герой занят или уже в группе."
	if Locks.enabled(ui.game):
		var aid:String=str(p.get("id",""));var args:Dictionary={"party_id":str(g.get("id",""))}
		var scope:Dictionary=GroupTiming._scope("party_join",aid,args,ui.game.parties,ui.game.team_arena_data,GroupTiming._actor_ids(ui.game,aid,args))
		if not scope.get("ok",false):return str(scope.get("error","Группа недоступна."))
		for key in scope.get("group_keys",[]):
			if Locks.occupied(ui.game,key):return "Другая групповая операция ещё выполняется."
	return Party._gate(p,str(g.get("difficulty","normal")),int(g.get("dungeon_id",0)),int(g.get("stage",1)))

func _add_join_button(parent:Control,g:Dictionary,p:Dictionary)->void:
	var gid:String=str(g.get("id",""));var reason:String=_join_reason(g,p)
	var waiting:bool=Party._find(g.get("applications",[]),str(p.get("id","")))>=0
	var button=ui._button(parent,"Ожидание" if waiting else ("Вступить" if g.get("open",false) else "Подать заявку"),func():
		var actual:Dictionary=Party.get_party(ui.game,gid)
		var denied:String=_join_reason(actual,ui._actor())
		if not denied.is_empty():ui._show_notice(denied);ui._render_center(true);return
		ui._action("party_join",[gid])
	,136,32,GREEN)
	button.disabled=not reason.is_empty();button.tooltip_text=reason
	button.set_meta("party_directory_join",gid)

func _ready_count(g:Dictionary,roster:Array)->int:
	var count:int=0
	for actor in roster:
		if Party._available(ui.game,actor,str(g.get("difficulty","normal")),int(g.get("dungeon_id",0)),int(g.get("stage",1))).is_empty():count+=1
	return count

func _inspect(g:Dictionary,p:Dictionary)->void:
	var gid:String=str(g.get("id",""));var members:Array=Party.members(ui.game,gid)
	var card=SocialSkin.surface(ui,ui.center,GOLD,6);var v=ui._v(card,5);var head=ui._h(v,8)
	var chief:Dictionary=ui._find_actor(str(g.get("leader_id","")))
	var title=ui._v(head,1);title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(title,str(g.get("name","Группа")),25,GOLD,true)
	ui._text(title,"Лидер: %s · ур. %d · ГС %s"%[chief.get("nick","—"),chief.get("level",0),ui._fmt(ui._gear_score(chief)) if not chief.is_empty() else "—"],15,TEAL,true)
	var back=ui._button(head,"‹ Реестр",func():inspected_party_id="";ui._render_center(),105,34,TEAL);back.set_meta("party_directory_back",true)
	_add_join_button(head,g,p)
	var metric=ui._h(v,6)
	var goal=SocialSkin.metric(ui,metric,"ЦЕЛЬ",_goal_text(str(g.get("difficulty","normal")),int(g.get("dungeon_id",0)),int(g.get("stage",1))),TEAL,"",230)
	(goal.get_parent() as Control).size_flags_stretch_ratio=2.2
	SocialSkin.metric(ui,metric,"СОСТАВ", "%d/%d"%[members.size(),int(g.get("target_size",3))],IVORY)
	SocialSkin.metric(ui,metric,"ГОТОВЫ", "%d/%d"%[_ready_count(g,members),members.size()],GREEN,"Индивидуальная готовность к текущему этапу")
	SocialSkin.metric(ui,metric,"ПОБЕДЫ / ПОХОДЫ", "%d/%d"%[g.get("wins",0),g.get("fights",0)],GOLD)
	var reason:String=_join_reason(g,p)
	ui._text(v,"Вступление: "+(reason if not reason.is_empty() else ("открыто" if g.get("open",false) else "по решению лидера")),16,MUTED if not reason.is_empty() else GREEN,true).set_meta("party_inspect_join_state",gid)
	var remaining:int=maxi(0,ceili(float(g.get("next_dungeon_at",0))-float(ui.game.time_min)))
	if remaining>0:ui._text(v,"Отдых группы: ещё %d мин."%remaining,15,MUTED)
	Timing.mount(ui,ui.center,g)
	SocialSkin.chapter(ui,ui.center,"Текущий состав","Обновляется по фактическим участникам")
	var table=ui._v(SocialSkin.surface(ui,ui.center,EDGE,0),0)
	var header=SocialSkin.row(ui,table,0,true)
	for spec in [["ГЕРОЙ · РОЛЬ",178,1.5],["МОЩЬ / ГС",125,.8],["ЭНЕРГИЯ",90,.55],["ГОТОВНОСТЬ",190,1.5]]:
		SocialSkin.cell_label(ui._text(header,spec[0],14,MUTED),spec[1],spec[2])
	var label=ui._text(header,"ПРОФИЛЬ",14,MUTED);label.custom_minimum_size.x=110
	for index in members.size():
		var a:Dictionary=members[index];var id:String=str(a.get("id",""));var leading:bool=id==str(g.get("leader_id",""))
		var r=SocialSkin.row(ui,table,index,false,GOLD if leading else Color(0,0,0,0));r.set_meta("party_inspect_member",id)
		var identity=ui._h(r,7);SocialSkin.cols(identity,178,1.5);ui._portrait(identity,a,42)
		var info=ui._v(identity,1);info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(info,str(a.get("nick","—"))+ (" · лидер" if leading else ""),17,ui._nick_color(a),true)
		ui._text(info,"Ур. %d · %s"%[a.get("level",1),Party.role(a)],14,MUTED,true)
		var power=ui._v(r,1);SocialSkin.cols(power,125,.8)
		ui._text(power,"Мощь "+ui._fmt(ui._stat_power(a)),16,IVORY,true)
		ui._text(power,"ГС "+ui._fmt(ui._gear_score(a)),15,TEAL,true)
		var energy:int=ui._energy(a)
		var amount=ui._text(r,str(energy),17,GREEN if energy>=15 else RED);SocialSkin.cols(amount,90,.55)
		var readiness:String=Party._available(ui.game,a,str(g.get("difficulty","normal")),int(g.get("dungeon_id",0)),int(g.get("stage",1)))
		var state=ui._text(r,"Готов" if readiness.is_empty() else readiness,15,GREEN if readiness.is_empty() else MUTED,true);SocialSkin.cols(state,190,1.5);state.set_meta("party_inspect_readiness",id)
		var profile=ui._button(r,"Профиль",func():ui._profile(id),110,32,TEAL);profile.set_meta("party_inspect_profile",id)

func _members(party:Dictionary,p:Dictionary)->void:
	var leader=_is_leader(party,p)
	var head=GroupVisual.hero(ui,ui.center,false,124);head.set_meta("party_visual_masthead",true)
	var leader_actor:Dictionary=ui._find_actor(str(party.get("leader_id","")))
	if not leader_actor.is_empty():
		var portrait=VaultVisual.portrait(ui,head,leader_actor,GroupVisual.GOLD,72);portrait.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var words=ui._v(head,2);words.size_flags_horizontal=Control.SIZE_EXPAND_FILL;words.alignment=BoxContainer.ALIGNMENT_CENTER
	ui._text(words,"ПОСТОЯННЫЙ ОТРЯД  ·  СОВМЕСТНЫЙ ПОХОД",13,GroupVisual.GOLD)
	GroupVisual.title(ui,words,str(party.get("name","Отряд")),31)
	ui._text(words,"Лидер: "+str(leader_actor.get("nick","—"))+(" · вы" if leader else ""),16,GroupVisual.TEAL,true)
	ui._text(words,_goal_text(str(party.get("difficulty","normal")),int(party.get("dungeon_id",0)),int(party.get("stage",1))),15,GroupVisual.IVORY,true)
	var control_box=ui._v(head,4);control_box.alignment=BoxContainer.ALIGNMENT_CENTER
	var actions=ui._h(control_box,5);GroupVisual.button(ui._button(actions,"Обновить",ui._render_center,111,35))
	GroupVisual.button(ui._button(actions,"Выйти",func():_confirm("Покинуть группу?","party_leave",[]),91,35,RED),GroupVisual.RED).disabled=not _available(party)
	if leader:GroupVisual.button(ui._button(actions,"Распустить",func():_confirm("Распустить группу?","party_disband",[]),120,35,RED),GroupVisual.RED).disabled=not _available(party)
	GroupVisual.badge(ui,control_box,"ВАША РОЛЬ · "+("Лидер" if leader else "Участник"),GroupVisual.GOLD,14)
	var filled:int=party.get("members",[]).size();var target:int=int(party.get("target_size",3))
	var members=Party.members(ui.game,str(party.get("id","")))
	var summary=ui._h(ui.center,6)
	GroupVisual.metric(ui,summary,"СОСТАВ","%d/%d"%[filled,target],"%d свободных мест"%maxi(0,target-filled),GroupVisual.TEAL)
	GroupVisual.metric(ui,summary,"ПОБЕД",str(party.get("wins",0)),"Завершённые совместные походы")
	GroupVisual.metric(ui,summary,"НАБОР","Открыт" if party.get("open",true) else "Закрыт","Решение лидера",GroupVisual.TEAL)
	# Real group participants are a small formation, not another wide list.
	# Cards reveal class/role and readiness at normal play scale.
	SocialSkin.chapter(ui,ui.center,"Боевой состав","Реальные участники · %d свободных мест"%maxi(0,target-filled))
	var holder=ui._h(ui.center,7);holder.set_meta("party_visual_cards",true)
	for i in members.size():
		var a:Dictionary=members[i];var id:String=str(a.get("id",""))
		var is_chief:bool=id==str(party.get("leader_id",""))
		var tint:Color=GroupVisual.GOLD if is_chief else ui._class_color(str(a.get("class_id","warrior")))
		var card=GroupVisual.panel(holder,tint,7,GroupVisual.ELEVATED);card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		card.custom_minimum_size.x=220;card.set_meta("social_party_member_row",id);card.set_meta("party_visual_member",id)
		var r=ui._v(card,5);var identity=ui._h(r,6)
		VaultVisual.portrait(ui,identity,a,tint,62)
		var who=ui._v(identity,1);who.size_flags_horizontal=Control.SIZE_EXPAND_FILL;who.alignment=BoxContainer.ALIGNMENT_CENTER
		var nickname=ui._text(who,str(a.get("nick","?"))+(" · вы" if id==str(p.get("id","")) else ""),18,ui._nick_color(a))
		nickname.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;nickname.tooltip_text=str(a.get("nick","?"))
		ui._text(who,"Ур. %d · %s"%[a.get("level",1),ui._class(a)],14,tint,true)
		var role:Label=GroupVisual.badge(ui,who,Party.role(a)+(" · Лидер" if is_chief else ""),tint,14);role.set_meta("party_visual_role",id)
		var stat=ui._h(r,7);var gs=ui._v(stat,0);gs.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(gs,"ГС",13,GroupVisual.MUTED);ui._text(gs,ui._fmt(ui._gear_score(a)),21,GroupVisual.TEAL).set_meta("party_visual_gs",id)
		var power=ui._v(stat,0);power.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(power,"МОЩЬ",13,GroupVisual.MUTED);ui._text(power,ui._fmt(ui._stat_power(a)),21,GroupVisual.IVORY)
		var current_energy:int=ui._energy(a);var energy_color:Color=GroupVisual.GREEN if current_energy>=15 else GroupVisual.RED
		ui._text(r,"Энергия %d/%d"%[current_energy,int(ui.game.ENERGY_MAX)],15,energy_color)
		GroupVisual.meter(r,current_energy,float(ui.game.ENERGY_MAX),energy_color,6)
		var reason=Party._available(ui.game,a,str(party.get("difficulty","normal")),int(party.get("dungeon_id",0)),int(party.get("stage",1)))
		var job=Timing.actor_job(ui.game,id)
		var status=Timing.job_caption(job,int(ui.game.time_scale)==0) if not job.is_empty() else ("Готов" if reason.is_empty() else reason)
		var ready:bool=reason.is_empty() and job.is_empty()
		var status_box=GroupVisual.panel(r,GroupVisual.GREEN if ready else GroupVisual.RED,4,GroupVisual.INK)
		var readiness=ui._text(status_box,status,15,GroupVisual.GREEN if ready else GroupVisual.RED,true)
		readiness.set_meta("party_visual_readiness",id)
		var breathe=Control.new();breathe.size_flags_vertical=Control.SIZE_EXPAND_FILL;r.add_child(breathe)
		var row=ui._h(r,4)
		var profile=GroupVisual.button(ui._button(row,"Профиль",func():ui._profile(id),96,31,TEAL));profile.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if leader and id!=str(p.get("id","")):GroupVisual.button(ui._button(row,"Исключить",func():_confirm("Исключить "+str(a.get("nick","?"))+"?","party_kick",[id]),107,31,RED),GroupVisual.RED).disabled=not _available(party)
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
		var pending_ids:Array=[]
		for invite_record in party.get("invitations",[]):
			var pending_id:String=str(invite_record.get("actor_id",""))
			var invited:Dictionary=ui._find_actor(pending_id)
			if invited.is_empty():continue
			pending_ids.append(pending_id)
			var waiting_row=ui._h(ui.center,7);ui._portrait(waiting_row,invited,32)
			var pending_line=ui._text(waiting_row,"%s · %s · Ожидает ответа"%[invited.get("nick","?"),Party.role(invited)],16,MUTED,true)
			pending_line.set_meta("party_outgoing_pending",pending_id)
		var candidates=Party.lfg_candidates(ui.game,p,str(party.get("difficulty","normal")),int(party.get("dungeon_id",0)),int(party.get("stage",1)),10)
		for c in candidates:
			var a=c.get("actor",{});var id=str(a.get("id",""))
			if id.is_empty() or id in pending_ids:continue
			var row=ui._h(ui.center,7);ui._portrait(row,a,32)
			var v=ui._v(row,2);v.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			ui._text(v,"%s · %s · ур. %d" % [a.get("nick","?"),c.get("role",ui._class(a)),a.get("level",1)],17,ui._nick_color(a),true)
			ui._text(v,"%s · %s (×%.2f) · дружба %d%% · вклад %d%%" % [("Подходит" if str(c.get("reason","")).is_empty() else str(c.get("reason",""))),ui._power_line(a),float(c.get("power_ratio",1.0)),roundi(100.0*float(c.get("friendship",0))),roundi(100.0*float(c.get("real_merit",0)))],15,MUTED,true)
			var invite=ui._button(row,"Пригласить",func():
				var current:Dictionary=Party.party_of(ui.game,ui._actor())
				if current.get("id")!=party.get("id") or Party._find(current.get("invitations",[]),id)>=0:return
				ui._action("party_invite",[id])
			,128,38,GREEN)
			invite.set_meta("party_outgoing_invite",id)
			invite.disabled=not _available(party) or not bool(c.get("eligible",false)) or party.get("members",[]).size()>=party.get("target_size",3)
	else:
		ui._text(ui.center,"Лидер группы выбирает цель. Вы можете начать назначенный поход вместе с готовыми членами.",18,MUTED,true)
		_start_controls(ui.center,party)
	var last=party.get("last_result",{})
	if not last.is_empty() and not Timing.status(ui.game).get("pending_save",false):
		var card=ui._panel(ui.center,PANEL,EDGE,8);var v=ui._v(card,5);ui._text(v,"Последний совместный поход",22,GOLD);ui._text(v,str(last.get("summary","")),17,IVORY,true)
		if ui._has_scoreboard(last):ui._button(v,"Подробная таблица участников",func():ui._show_scoreboard(last),0,40,TEAL)
		var ms:int=Present.group_duration_ms(last,Callable(ui.game,"battle_report_archive"),str(p.get("id","player")))
		for id in last.get("participants",[]):
			var actor_id:String=str(id);var a=ui._find_actor(actor_id)
			if a.is_empty():continue
			var contribution_label=ui._text(v,"%s · %s"%[a.get("nick","?"),Present.group_contribution(last,actor_id,ms)],15,MUTED,true)
			contribution_label.set_meta("group_contribution_summary",actor_id)
	var log=party.get("log",[])
	if not log.is_empty():
		ui._text(ui.center,"Хроника группы",22,GOLD)
		for idx in range(log.size()-1,maxi(-1,log.size()-7),-1):
			var entry=log[idx]
			if entry is Dictionary:ui._text(ui.center,ui._short_time(float(entry.get("time",0)))+" · "+str(entry.get("text","")),16,MUTED,true)

func _goal_controls(party:Dictionary)->void:
	var actual:Array=[int(party.get("dungeon_id",0)),int(party.get("stage",1)),str(party.get("difficulty","normal")),int(party.get("target_size",3)),bool(party.get("open",true))]
	var id:String=str(party.get("id",""))
	if edit_party_id!=id or not edit_dirty:
		edit_party_id=id;edit_goal=actual.duplicate();edit_dirty=false
		if draft_party_id==id and draft_goal.size()==5 and draft_goal!=actual:
			edit_goal=draft_goal.duplicate();edit_dirty=true
	if edit_goal.size()!=5:edit_goal=actual.duplicate()
	if edit_goal==actual:edit_dirty=false;draft_goal.clear();draft_party_id=""
	var card=SocialSkin.surface(ui,ui.center,GOLD,6);var body=ui._v(card,4);var row=ui._h(body,7)
	ui._text(row,"Цель группы",19,GOLD)
	var picker=_goal_picker(row,ui._actor(),edit_goal.slice(0,3),false,func(value):
		edit_goal[0]=value[0];edit_goal[1]=value[1];edit_goal[2]=value[2];edit_dirty=true
	)
	picker.set_meta("party_edit_goal",true)
	ui._text(row,"Бойцов",15,MUTED)
	var size=SpinBox.new();size.min_value=maxi(2,party.get("members",[]).size());size.max_value=5;size.value=clampi(int(edit_goal[3]),int(size.min_value),5);size.custom_minimum_size.x=80
	size.value_changed.connect(func(value):edit_goal[3]=int(value);edit_dirty=true);row.add_child(size)
	var open=CheckButton.new();open.text="Открытая";open.button_pressed=bool(edit_goal[4])
	open.toggled.connect(func(value):edit_goal[4]=value;edit_dirty=true);row.add_child(open)
	var apply=ui._button(row,"Применить",func():
		if not _available(party) or picker.selected<0:return
		var fresh:Dictionary=Party.party_of(ui.game,ui._actor())
		if str(fresh.get("id",""))!=id or not _is_leader(fresh,ui._actor()):return
		var selected:Variant=picker.get_item_metadata(picker.selected)
		if not selected is Array or selected.size()!=3:return
		edit_goal=selected.duplicate()+[int(size.value),open.button_pressed];edit_dirty=true
		if not Party._gate(ui._actor(),str(edit_goal[2]),int(edit_goal[0]),int(edit_goal[1])).is_empty():
			ui._show_notice("Цель больше недоступна.");return
		var result:Variant=ui._action("party_set_goal",edit_goal.duplicate(),false)
		if result is Dictionary and result.get("ok",false):goal_apply_job=str(result.get("job_id",""))
		ui._render_center(true)
		,120,34)
	apply.disabled=not _available(party) or picker.selected<0;apply.set_meta("party_apply_goal",true)
	picker.item_selected.connect(func(_index):apply.disabled=not _available(party) or picker.selected<0)
	if draft_party_id==id and draft_goal.size()==5 and draft_goal!=actual:
		var hint=ui._text(body,"Черновик выбран до создания именно этой группы. Текущая цель ещё не изменена.",15,TEAL,true)
		hint.set_meta("party_explicit_draft",id)
	elif picker.selected<0:ui._text(body,"Текущая цель недоступна. Выберите допустимый этап.",15,MUTED,true)

func _start_controls(parent:Control,party:Dictionary)->void:
	ui._formation_selector(parent)
	var card=SocialSkin.surface(ui,parent,TEAL,6);var row=ui._h(card,8)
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
