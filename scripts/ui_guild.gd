extends RefCounted

# Guild interface exclusively presents and invokes the persistent Guild/Game API.
const SocialSkin=preload("res://scripts/ui_social_skin.gd")
const GroupVisual=preload("res://scripts/ui_group_visual.gd")
const VaultVisual=preload("res://scripts/ui_vault_visual.gd")
const Present=preload("res://scripts/battle_stats_presenter.gd")
const Timing=preload("res://scripts/ui_group_timing.gd")
const CalendarRules=preload("res://scripts/ui_calendar.gd")
const Tactics=preload("res://scripts/guild_tactics.gd")
const TacticExperience=preload("res://scripts/tactics_experience.gd")
const Heraldry=preload("res://scripts/ui_heraldry.gd")
const GOLD = Color("e4c28a")
const IVORY = Color("eee9df")
const MUTED = Color("adb8bd")
const GREEN = Color("9cd09b")
const RED = Color("ea9b8a")
const TEAL = Color("7dc5c8")
const PANEL = Color("1b2630")
const EDGE = Color("4b514c")
const RANK_COLOR = {"leader":GOLD,"deputy":Color("d4b8ff"),"officer":TEAL,"veteran":Color("b8a4d8"),"member":IVORY,"recruit":MUTED}
const RANK_INFO = {
	"leader":"Глава: определяет набор, назначает ранги, распределяет казну и трофеи, созывает рейды и войны.",
	"deputy":"Заместитель: рабочие полномочия главы. Только сам глава передаёт руководство и назначает единственного заместителя; карьерное звание сохраняется.",
	"officer":"Офицер: приглашает, принимает заявки, исключает новичков и участников, созывает рейды и войны.",
	"veteran":"Ветеран: опытный участник, вносит вклад и участвует в совместных боях.",
	"member":"Участник: вносит вклад в казну и участвует в общих боях.",
	"recruit":"Новичок: может вносить вклад и участвовать в доступных совместных боях."
}
var ui
var Guild
var section = "members"
var selected_raid = 0
var selected_members: Array[String] = []
var selected_war_members: Array[String] = []
var war_manual_draft:bool=false
var war_scope:Array=[]
var mass_mode=false
var mass_members:Array[String]=[]
var mass_manual_draft:bool=false
var mass_scope:Array=[]
var mass_page=0
const MASS_PAGE=12
var search_query = ""
var selected_rival = ""
var catalog_page = 0
var catalog_query=""
var catalog_filter=0
var catalog_sort=0
var browse_mode=false
var public_guild_id=""
# UI-only navigation intent; only actual committed membership opens own workspace.
var public_join_target:String=""
var public_section="roster"
var public_query=""
var public_filter=0
var public_sort=0
var public_page=0
var public_history_page=0
var treasury_page=0
var treasury_view="bank"
var decision_filter:String="all"
var decision_page:int=0
# Drafts are UI-only, never part of a save or a queued action.
var treasury_scope:Array=[]
var treasury_draft:Dictionary={}
var member_page=0
var member_query=""
var member_filter=0
var member_sort=0
var invite_page=0
var war_page=0
var war_query=""
var log_page=0
var raid_ready_only=false
var raid_manual_draft:bool=false
var raid_scope:Array=[]
var raid_member_query:String=""
var raid_member_page:int=0
const RAID_MEMBER_PAGE:int=6
const PAGE_SIZE = 10
const MEMBER_PAGE_SIZE=12

func render(owner) -> void:
	ui=owner
	Guild=load("res://scripts/guilds.gd")
	if Guild==null:return
	var actor=ui._actor()
	var guild=Guild.guild_of(ui.game,actor)
	if not public_join_target.is_empty():
		if str(guild.get("id",""))==public_join_target:
			if public_guild_id==public_join_target:
				public_guild_id="";browse_mode=false;section="members";member_page=0
			public_join_target=""
		elif not Timing.busy(ui.game):public_join_target=""
	_treasury_scope_for(guild,actor)
	if not public_guild_id.is_empty():
		var inspected=Guild.get_guild(ui.game,public_guild_id)
		if not inspected.is_empty():
			Timing.mount(ui,ui.center,inspected)
			_render_public(inspected,actor)
			return
		public_guild_id=""
	if guild.is_empty() or browse_mode:
		Timing.mount(ui,ui.center)
		_render_catalog(actor)
		return
	# Art is a contained backdrop; hierarchy and all live information are
	# still ordinary native controls. The actual crest and chief stay first.
	var hero=GroupVisual.hero(ui,ui.center,true,134);hero.set_meta("guild_visual_masthead",true)
	VaultVisual.banner(hero,Heraldry.crest(str(guild.get("id",""))))
	var info=ui._v(hero,2);info.size_flags_horizontal=Control.SIZE_EXPAND_FILL;info.alignment=BoxContainer.ALIGNMENT_CENTER
	ui._text(info,"СВОЁ БРАТСТВО  ·  РУБЕЖ",13,GroupVisual.GOLD)
	GroupVisual.title(ui,info,str(guild.get("name","Гильдия")),32)
	var leader=ui._find_actor(str(guild.get("leader_id","")))
	var strategy=str({"elite":"Элита","balanced":"Баланс","mass":"Массовый набор"}.get(str(guild.get("strategy","balanced")),"Баланс"))
	var chief_row=ui._h(info,5)
	ui._text(chief_row,"Глава:",15,GroupVisual.MUTED)
	var chief=ui._button(chief_row,str(leader.get("nick","—")),func():ui._profile(str(guild.get("leader_id",""))),0,29,GOLD);chief.flat=true;chief.disabled=leader.is_empty()
	if not leader.is_empty():
		var leader_stats=ui._text(chief_row,"· ур. %d · ГС %s"%[leader.get("level",1),ui._fmt(ui._gear_score(leader))],15,TEAL)
		leader_stats.set_meta("guild_own_leader_summary",true)
	ui._text(info,"Гильдия · ур. %d · %s" % [guild.get("level",1),strategy],15,GroupVisual.IVORY,true)
	var management=ui._v(hero,4);management.alignment=BoxContainer.ALIGNMENT_CENTER
	var row=ui._h(management,6)
	GroupVisual.button(ui._button(row,"Реестр",func():browse_mode=true;ui._render_center(),84,36,TEAL))
	GroupVisual.button(ui._button(row,"Обновить",ui._render_center,100,36,TEAL))
	var leave=GroupVisual.button(ui._button(row,"Выйти",func():_confirm_leave(),76,36,RED),GroupVisual.RED);leave.disabled=not _available() or Timing.pending_record(guild)
	var rank:String=_role(guild,actor)
	var your_role=GroupVisual.badge(ui,management,"ВАША РОЛЬ · "+_role_name(rank),RANK_COLOR.get(rank,GroupVisual.GOLD),14)
	your_role.tooltip_text=str(RANK_INFO.get(rank,""))
	var header=GroupVisual.panel(ui.center,EDGE,5);var v=ui._v(header,4)
	var stats=ui._h(v,6);var total:int=guild.get("members",[]).size();var capacity:int=Guild.capacity(guild)
	var online:int=Guild.members(ui.game,str(guild.get("id",""))).filter(func(a):return bool(a.get("online",str(a.get("id",""))=="player"))).size()
	GroupVisual.metric(ui,stats,"УЧАСТНИКИ","%d/%d"%[total,capacity],"%d в сети · %d мест свободно"%[online,maxi(0,capacity-total)],GroupVisual.TEAL)
	GroupVisual.metric(ui,stats,"ELO",ui._fmt(guild.get("rating",1000)),"%d побед · %d поражений"%[guild.get("wins",0),guild.get("losses",0)])
	GroupVisual.metric(ui,stats,"КАЗНА",ui._fmt(guild.get("treasury",0))+" зол.","Ваш взнос: "+ui._fmt(actor.get("guild_contrib",0)))
	GroupVisual.metric(ui,stats,"РАЗВИТИЕ","Уровень %d"%guild.get("level",1),"Цель набора: %d"%guild.get("recruit_target",capacity),GroupVisual.TEAL)
	var xp_row=ui._h(v,8)
	var xp_max:int=maxi(1,int(Guild.xp_needed(int(guild.get("level",1)))))
	var bar=GroupVisual.meter(xp_row,float(guild.get("xp",0)),xp_max,GroupVisual.GOLD,7);bar.tooltip_text="Опыт до следующего уровня гильдии"
	ui._text(xp_row,"Опыт %s / %s" % [ui._fmt(guild.get("xp",0)),ui._fmt(xp_max)],14,GroupVisual.MUTED)
	_deputy_invitation(guild,actor)
	Timing.mount(ui,ui.center,guild)
	var tabs=ui._h(ui.center,7);tabs.set_meta("guild_visual_navigation",true)
	var sections=[["members","Состав"],["recruit","Набор и заявки"],["raid","Боссы и рейды"],["war","Войны"],["treasury","Казна и трофеи"],["log","Хроника и отчёты"]]
	if Guild.has_method("career_snapshot"):
		var offers=_career_invitations(actor,guild)
		sections.insert(1,["career","Карьера" if offers.is_empty() else "Карьера · приглашения %d"%offers.size()])
	if Guild.has_method("tactics_status"):
		var pending_tactic:Dictionary=Guild.tactics_status(ui.game,actor).get("offer",{})
		sections.insert(4,["tactics","Тактика · запрос" if _command_id(pending_tactic)==str(actor.get("id","")) else "Тактика"])
	if Guild.has_method("upcoming_activities"):sections.insert(sections.size()-1,["calendar","Календарь"])
	# Workspace groups replace two undifferentiated rows; exact labels and
	# routes stay intact for real actions and existing accessibility tests.
	for group in [["БРАТСТВО",["members","career","recruit","tactics"],GroupVisual.GOLD],["БОЕВЫЕ СОБЫТИЯ",["raid","war","calendar"],GroupVisual.TEAL],["РЕСУРСЫ И ИСТОРИЯ",["treasury","log"],GroupVisual.GOLD]]:
		var nav=GroupVisual.group_tabs(ui,tabs,group[0],group[2])
		for pair in sections:
			if not pair[0] in group[1]:continue
			var button=ui._button(nav,pair[1],func():section=pair[0];ui._render_center(),0,37)
			GroupVisual.button(button,group[2],true);button.toggle_mode=true;button.set_pressed_no_signal(section==pair[0]);button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	match section:
		"members":_render_members(guild,actor)
		"career":
			if Guild.has_method("career_snapshot"):_render_career(guild,actor)
			else:section="members";_render_members(guild,actor)
		"recruit":_render_recruit(guild,actor)
		"tactics":_render_tactics(guild,actor)
		"raid":_render_raid(guild,actor)
		"war":_render_war(guild,actor)
		"treasury":_render_treasury(guild,actor)
		"calendar":
			if Guild.has_method("upcoming_activities"):_render_calendar(guild,actor)
			else:section="members";_render_members(guild,actor)
		"log":_render_log(guild,actor)
		_:section="members";_render_members(guild,actor)

func timing_signature()->String:
	if ui==null or Guild==null:return ""
	var guild=Guild.get_guild(ui.game,public_guild_id) if not public_guild_id.is_empty() else Guild.guild_of(ui.game,ui._actor())
	return str([guild.get("id",""),Timing.group_signature(ui.game,guild),guild.get("level",0),guild.get("treasury",0),hash(guild.get("applications",[])),hash(guild.get("log",[])),hash(guild.get("activity_plan",{})),hash(guild.get("members",[])),guild.get("deputy_revision",0),hash(guild.get("tactics_appointment",{})),int(Time.get_ticks_msec()/5000.0)])

func _guild_stat(parent:Control,caption:String,value:String,tip:String)->void:
	SocialSkin.metric(ui,parent,caption,value,GOLD,tip,108)

func _catalog_rows_per_page()->int:
	return PAGE_SIZE-3 if bool(ui.chat_expanded) else PAGE_SIZE

func _table(parent:Control)->VBoxContainer:
	return ui._v(SocialSkin.surface(ui,parent,Color("53615e"),0),0)

func _table_row(parent:Control,index:int,header:bool=false,accent:Color=Color(0,0,0,0))->HBoxContainer:
	return SocialSkin.row(ui,parent,index,header,accent)

func _column(parent:Control,value:String,width:int,sz:int=16,color:Color=IVORY,expand:bool=false,center:bool=false,ratio:float=1.0)->Label:
	var label=ui._text(parent,value,sz,color)
	label.custom_minimum_size.x=width
	label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	label.tooltip_text=value
	label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	if center:label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	if expand:label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;label.size_flags_stretch_ratio=ratio
	return label

func _chip(parent:Control,value:String,width:int,accent:Color)->void:
	var panel=PanelContainer.new();panel.custom_minimum_size=Vector2(width,25);panel.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var tint=Color("15232c").lerp(accent,.065)
	var border=accent.darkened(.60)
	var box=ui._flat_box(tint,border,4,0);box.set_corner_radius_all(4)
	panel.add_theme_stylebox_override("panel",box);parent.add_child(panel)
	var label=ui._text(panel,value,15,accent);label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS

func _space(parent:Control,width:int)->void:
	ui._spacer(parent,width,0)

func _pager(parent:Control,page:int,pages:int,count:int,display_count:int,update:Callable)->void:
	var line=ui._h(parent,8)
	var prev=ui._button(line,"‹ Назад",func():update.call(page-1),105,30,TEAL);prev.disabled=page<=0
	_column(line,"%d–%d из %d · страница %d/%d" % [page*display_count+1 if count>0 else 0,mini(count,(page+1)*display_count),count,page+1,pages],0,15,MUTED,true,true)
	var next=ui._button(line,"Далее ›",func():update.call(page+1),105,30,TEAL);next.disabled=page>=pages-1

func _role(guild:Dictionary,actor:Dictionary)->String:
	return str(Guild.member_role(guild,actor)) if Guild.has_method("member_role") else str(actor.get("guild_rank","member"))

func _role_name(role:String)->String:return "Заместитель" if role=="deputy" else Guild.rank_name(role)

func _role_order(guild:Dictionary,actor:Dictionary)->int:
	return int(Guild.role_order(guild,actor)) if Guild.has_method("role_order") else Guild.RANKS.find(str(actor.get("guild_rank","member")))

func _chief(actor:Dictionary)->bool:
	var g:Dictionary=Guild.guild_of(ui.game,actor)
	return not g.is_empty() and g.get("leader_id")==actor.get("id") and actor.get("guild_rank")=="leader"

func _is_leader(actor:Dictionary)->bool:
	return bool(Guild.leader_operations(Guild.guild_of(ui.game,actor),actor)) if Guild.has_method("leader_operations") else _chief(actor)

func _is_manager(actor:Dictionary)->bool:
	return bool(Guild.member_rights(Guild.guild_of(ui.game,actor),actor).get("can_recruit",false)) if Guild.has_method("member_rights") else str(actor.get("guild_rank","")) in ["leader","officer"]

func _can_rank(guild:Dictionary,actor:Dictionary,target:Dictionary,rank:String)->bool:
	return bool(Guild._can_rank(guild,actor,target,rank)) if Guild.has_method("_can_rank") else _chief(actor) and actor.get("id")!=target.get("id") and target.get("guild_rank")!="leader"

func _can_kick(guild:Dictionary,actor:Dictionary,target:Dictionary)->bool:
	if Guild.has_method("_can_kick"):return bool(Guild._can_kick(guild,actor,target))
	return actor.get("id")!=target.get("id") and target.get("guild_rank")!="leader" and (_chief(actor) or (actor.get("guild_rank")=="officer" and target.get("guild_rank") in ["member","recruit"]))

func _available()->bool:
	return not ui._catching_up() and not ui._manual_active() and not Timing.busy(ui.game) and not Timing.pending_record(Guild.guild_of(ui.game,ui._actor()))

func _render_catalog(actor:Dictionary)->void:
	var all_guilds:Array=ui.game.guilds.duplicate()
	all_guilds.sort_custom(func(a,b):
		if int(a.get("rating",1000))!=int(b.get("rating",1000)):return int(a.get("rating",1000))>int(b.get("rating",1000))
		return str(a.get("id",""))<str(b.get("id","")))
	var order:Dictionary={}
	var snapshots:Dictionary={}
	for i in range(all_guilds.size()):
		var g=all_guilds[i];var id=str(g.get("id",""))
		order[id]=i+1
		snapshots[id]=_public_metrics(g)
	var open_count=all_guilds.filter(func(g):return bool(g.get("open",false))).size()
	SocialSkin.hall_banner(ui,ui.center,"Братства Рубежа","%d гильдий · открытый набор в %d. Вступите в живое братство или основайте своё." % [all_guilds.size(),open_count])
	var controls=SocialSkin.surface(ui,ui.center,GOLD,4)
	var action_body=ui._v(controls,5)
	var action_row=ui._h(action_body,9)
	var own=Guild.guild_of(ui.game,actor)
	if not own.is_empty():
		ui._text(action_row,"Вы состоите в «%s» · сравнивайте составы, изучайте достижения."%own.get("name",""),17,IVORY).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._button(action_row,"Моя гильдия",func():browse_mode=false;public_guild_id="";ui._render_center(),155,34,GOLD)
	else:
		_render_catalog_join(action_row,actor,all_guilds)
	var filters=SocialSkin.chapter(ui,ui.center,"Реестр гильдий")
	var q=LineEdit.new();q.placeholder_text="Поиск: гильдия или глава";q.text=catalog_query;q.custom_minimum_size=Vector2(225,32);q.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	q.text_submitted.connect(func(value):catalog_query=value.strip_edges();catalog_page=0;ui._render_center())
	filters.add_child(q)
	ui._button(filters,"Найти",func():catalog_query=q.text.strip_edges();catalog_page=0;ui._render_center(),82,32,TEAL)
	if not catalog_query.is_empty():ui._button(filters,"Сброс",func():catalog_query="";catalog_page=0;ui._render_center(),76,32,MUTED)
	var filters2=filters
	var admission_filter=OptionButton.new()
	for text in ["Все гильдии","Открытые","Закрытые","Доступен набор","Мои заявки"]:admission_filter.add_item(text)
	admission_filter.select(catalog_filter);admission_filter.custom_minimum_size.x=155
	admission_filter.item_selected.connect(func(idx):catalog_filter=idx;catalog_page=0;ui._render_center());filters2.add_child(admission_filter)
	var sort=OptionButton.new()
	for text in ["По рейтингу","По уровню гильдии","По составу","По названию","По уровню главы","По среднему ГС","По среднему уровню","По среднему Elo"]:sort.add_item(text)
	sort.select(catalog_sort);sort.custom_minimum_size.x=210
	sort.item_selected.connect(func(idx):catalog_sort=idx;catalog_page=0;ui._render_center());filters2.add_child(sort)
	admission_filter.size_flags_horizontal=Control.SIZE_SHRINK_CENTER;sort.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	ui._button(filters2,"Обновить",ui._render_center,104,32)
	var guilds:Array=[]
	var admissions:Dictionary={}
	for g in all_guilds:
		var leader=ui._find_actor(str(g.get("leader_id","")))
		if not catalog_query.is_empty() and not (str(g.get("name",""))+" "+str(leader.get("nick",""))).to_lower().contains(catalog_query.to_lower()):continue
		var pending=_pending_application(g,actor)
		if catalog_filter==3:
			var check:Dictionary=_admission(g,actor)
			admissions[str(g.get("id",""))]=check
			if not bool(check.get("eligible",false)):continue
		if catalog_filter==1 and not bool(g.get("open",false)):continue
		if catalog_filter==2 and bool(g.get("open",false)):continue
		if catalog_filter==4 and not pending:continue
		guilds.append(g)
	guilds.sort_custom(func(a,b):
		match catalog_sort:
			1:
				if int(a.get("level",1))!=int(b.get("level",1)):return int(a.get("level",1))>int(b.get("level",1))
			2:
				if a.get("members",[]).size()!=b.get("members",[]).size():return a.get("members",[]).size()>b.get("members",[]).size()
			3:
				if str(a.get("name",""))!=str(b.get("name","")):return str(a.get("name","")).nocasecmp_to(str(b.get("name","")))<0
			4,5,6,7:
				var key=["leader_level","avg_gs","avg_level","avg_rating"][catalog_sort-4]
				var aa=float(snapshots[str(a.get("id",""))].get(key,0));var bb=float(snapshots[str(b.get("id",""))].get(key,0))
				if aa!=bb:return aa>bb
		return int(order.get(str(a.get("id","")),999))<int(order.get(str(b.get("id","")),999)))
	var page_size=_catalog_rows_per_page()
	var pages=maxi(1,ceili(float(guilds.size())/float(page_size)))
	catalog_page=clampi(catalog_page,0,pages-1)
	var table=_table(ui.center)
	var header=_table_row(table,0,true)
	SocialSkin.cell_label(_column(header,"# / БРАТСТВО И ГЛАВА",195,14,MUTED),195,2.4)
	SocialSkin.cell_label(_column(header,"СОСТАВ",124,14,MUTED),124,1.0)
	SocialSkin.cell_label(_column(header,"УР. / ГС / ELO",156,14,MUTED),156,1.75)
	SocialSkin.cell_label(_column(header,"НАБОР",120,14,MUTED),120,1.0)
	_column(header,"ДЕЙСТВИЕ",268 if own.is_empty() else 140,14,MUTED,false,true)
	for idx in range(catalog_page*page_size,mini(guilds.size(),(catalog_page+1)*page_size)):
		var g:Dictionary=guilds[idx];var id:String=str(g.get("id",""))
		var leader:Dictionary=ui._find_actor(str(g.get("leader_id","")))
		var metrics:Dictionary=snapshots[id]
		var rank:int=int(order.get(id,idx+1))
		var accent:Color=GOLD if rank==1 else (Color("c2d2db") if rank==2 else (Color("cca77e") if rank==3 else Color(0,0,0,0)))
		var row=_table_row(table,idx,false,accent);row.custom_minimum_size.y=51
		row.set_meta("guild_directory_row",id)
		var who=ui._h(row,5);SocialSkin.cols(who,195,2.4)
		if rank<=3:_chip(who,str(rank),30,accent)
		else:_column(who,str(rank),30,15,MUTED,false,true)
		ui._texture(who,Heraldry.crest(id),36,36)
		var identity=ui._v(who,1);identity.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var profile=ui._button(identity,str(g.get("name","Гильдия")),func():_open_public(id),0,24,GOLD)
		profile.flat=true;profile.size_flags_horizontal=Control.SIZE_EXPAND_FILL;profile.alignment=HORIZONTAL_ALIGNMENT_LEFT;profile.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		profile.tooltip_text="Открыть публичный профиль «%s»"%g.get("name","");profile.set_meta("guild_profile_id",id)
		var chief=ui._button(identity,"Глава: "+str(leader.get("nick","—")),func():ui._profile(str(g.get("leader_id",""))),0,23,TEAL)
		chief.flat=true;chief.alignment=HORIZONTAL_ALIGNMENT_LEFT;chief.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;chief.tooltip_text="Глава: %s"%leader.get("nick","—");chief.disabled=leader.is_empty()
		var base=ui._v(row,1);SocialSkin.cols(base,124,1.0)
		ui._text(base,"%d/%d · %d онлайн"%[metrics.count,Guild.capacity(g),metrics.online],16,IVORY,true)
		ui._text(base,"Гильдия ур. %d"%g.get("level",1),14,MUTED,true)
		SocialSkin.segment_slots(ui,base,int(metrics.count),int(Guild.capacity(g)),TEAL)
		var power=ui._v(row,0);SocialSkin.cols(power,156,1.75)
		ui._text(power,"Глава: ур. %d / %s ГС"%[metrics.leader_level,ui._fmt(metrics.leader_gs)],15,TEAL,true)
		ui._text(power,"Ср.: %.1f / %s ГС"%[metrics.avg_level,ui._fmt(metrics.avg_gs)],15,IVORY,true)
		ui._text(power,"Elo %s · ср. %s"%[ui._fmt(g.get("rating",1000)),ui._fmt(metrics.avg_rating)],15,GOLD,true)
		var pending=_pending_application(g,actor)
		var admission:Dictionary=admissions[id] if admissions.has(id) else _admission(g,actor)
		var eligible:bool=bool(admission.get("eligible",false))
		var selective:bool=bool(admission.get("requires_career",false)) or not bool(g.get("open",false))
		var status="Заявка" if pending else ("По отбору" if eligible and selective else ("Открытый" if eligible else str(admission.get("reason","Недоступно"))))
		if str(actor.get("guild_id",""))==id:status="Ваше братство"
		var status_label=ui._text(row,status,15,GREEN if eligible else MUTED,true)
		SocialSkin.cols(status_label,120,1.0);status_label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;status_label.tooltip_text=_admission_detail(admission)+" · цель набора %d" % g.get("recruit_target",Guild.capacity(g))
		var actions=ui._h(row,5);actions.custom_minimum_size.x=268 if own.is_empty() else 140;actions.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		ui._button(actions,"Открыть состав",func():_open_public(id),140,31,TEAL)
		if own.is_empty():
			var btn=ui._button(actions,"Ожидание" if pending else ("Вступить" if g.get("open",false) else "Подать заявку"),func():
				var current:Dictionary=_admission(Guild.get_guild(ui.game,id),ui._actor())
				if not bool(current.get("eligible",false)):
					ui._show_notice(_admission_detail(current));ui._render_center();return
				section="members";member_page=0;ui._action("guild_apply",[id])
			,123,31,GREEN)
			btn.disabled=not eligible or not _available();btn.tooltip_text=_admission_detail(admission)
	if guilds.is_empty():
		var empty=_table_row(table,0)
		_column(empty,"Нет гильдий, соответствующих выбранным условиям." if not all_guilds.is_empty() else "В этом мире ещё нет гильдий. Вы можете основать первую.",0,17,MUTED,true)
	_pager(ui.center,catalog_page,pages,guilds.size(),page_size,func(page):catalog_page=page;ui._render_center())


func _render_catalog_join(action_row:Control,actor:Dictionary,all_guilds:Array)->void:
	ui._text(action_row,"Основать братство",19,GOLD)
	var input=LineEdit.new();input.placeholder_text="Название гильдии";input.max_length=28
	input.custom_minimum_size=Vector2(230,31);input.size_flags_horizontal=Control.SIZE_EXPAND_FILL;action_row.add_child(input)
	var open=CheckButton.new();open.text="Открытый набор";open.button_pressed=true;action_row.add_child(open)
	var create=ui._button(action_row,"Основать · 200 зол.",func():
		if input.text.strip_edges().is_empty():ui._show_notice("Введите название гильдии.")
		else:section="members";member_page=0;ui._action("guild_create",[input.text.strip_edges(),open.button_pressed])
	,184,34,GOLD)
	create.disabled=actor.get("gold",0)<200 or not _available()
	create.tooltip_text="Вы станете главой: управляйте набором, казной, трофеями и отрядами. Стоимость 200 золота."
	var invited:Array=[]
	for g in all_guilds:
		for invitation in g.get("invitations",[]):
			if str(invitation.get("actor_id",""))==str(actor.get("id","")):invited.append(g)
	var invite_row=ui._h(action_row.get_parent(),8)
	if invited.is_empty():
		var empty_invites=ui._text(invite_row,"Приглашений нет",16,MUTED)
		empty_invites.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		empty_invites.set_meta("guild_invites_empty",true)
	else:
		var list=OptionButton.new();list.custom_minimum_size.x=190;list.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		for g in invited:list.add_item(str(g.get("name","Гильдия")))
		invite_row.add_child(list)
		var accept=ui._button(invite_row,"Принять приглашение · %d"%invited.size(),func():
			section="members";member_page=0;ui._action("guild_accept_invite",[str(invited[list.selected].get("id",""))])
		,182,34,GREEN)
		var update_invite=func(index):
			accept.disabled=not _available()
			if Guild.has_method("career_snapshot"):
				var actual=Guild.career_snapshot(ui.game,actor,str(invited[index].get("id","")))
				if actual is Dictionary and actual.has("can_accept_invite"):
					accept.disabled=accept.disabled or not bool(actual.get("can_accept_invite",false))
					accept.tooltip_text=str(actual.get("invite_reason",""))
		list.item_selected.connect(update_invite);update_invite.call(list.selected)

func _catalog_columns(row:Control,labels:Array,header:bool)->void:
	var size=13 if header else 16
	var color=MUTED if header else IVORY
	_column(row,labels[0],43,size,color,false,true)
	_column(row,labels[1],230,size,color,true,false,1.6)
	_column(row,labels[2],155,size,color,true,true)
	for pair in [[3,127],[4,47],[5,78],[6,90],[7,142],[8,86],[9,128],[10,136]]:_column(row,labels[pair[0]],pair[1],size,color,false,true)

func _pending_application(g:Dictionary,actor:Dictionary)->bool:
	for application in g.get("applications",[]):
		if str(application.get("actor_id",""))==str(actor.get("id","")):return true
	return false

func _admission(g:Dictionary,actor:Dictionary)->Dictionary:
	if g.is_empty() or not Guild.has_method("admission_status"):
		return {"eligible":false,"reason":"Текущие условия набора недоступны."}
	var result:Dictionary=Guild.admission_status(ui.game,actor,g)
	if _pending_application(g,actor):
		result=result.duplicate();result["eligible"]=false;result["reason"]="Заявка уже ожидает решения."
	return result

func _can_apply(g:Dictionary,actor:Dictionary)->bool:
	return bool(_admission(g,actor).get("eligible",false))

func _admission_detail(data:Dictionary)->String:
	var reason:String=str(data.get("reason",""))
	var text:String=reason if not reason.is_empty() else ("Текущие условия набора выполнены." if data.get("eligible",false) else "Условия набора недоступны.")
	var career:Dictionary=data.get("career",{})
	if data.get("requires_career",false) and career.has("score") and career.has("threshold"):
		text+=" · оценка %d / %d"%[int(career["score"]),int(career["threshold"])]
	return text

func _confirm_leave()->void:
	var dialog=ConfirmationDialog.new()
	dialog.title="Покинуть гильдию?"
	dialog.dialog_text="Вы потеряете членство и право на общие рейды. Внесённое золото останется в казне."
	dialog.ok_button_text="Покинуть"
	dialog.cancel_button_text="Остаться"
	dialog.confirmed.connect(func():ui._action("guild_leave");dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	ui.add_child(dialog)
	dialog.popup_centered(Vector2i(530,200))

func _render_members(guild:Dictionary,actor:Dictionary)->void:
	var leadership=ui._h(ui.center,7);leadership.set_meta("guild_visual_leadership",true)
	_deputy_controls(guild,actor,leadership)
	_command_overview(leadership,guild,false)
	var tactic_id:String=_command_id(Tactics.active(ui.game,guild))
	var tools=SocialSkin.chapter(ui,ui.center,"Состав братства")
	var q=LineEdit.new();q.placeholder_text="Поиск участника";q.text=member_query;q.custom_minimum_size=Vector2(210,32);q.size_flags_horizontal=Control.SIZE_EXPAND_FILL;tools.add_child(q)
	q.text_submitted.connect(func(value):member_query=value.strip_edges();member_page=0;ui._render_center())
	ui._button(tools,"Найти",func():member_query=q.text.strip_edges();member_page=0;ui._render_center(),82,32,TEAL)
	if not member_query.is_empty():ui._button(tools,"Сброс",func():member_query="";member_page=0;ui._render_center(),72,32)
	var filter_row=tools
	var filter=OptionButton.new()
	for name in ["Все участники","В сети","Не в сети","Руководство","Ветераны","Новички"]:filter.add_item(name)
	var member_classes=ui._available_classes()
	for cls in member_classes:filter.add_item(_class_filter_label(cls))
	var tactic_filter:int=filter.item_count;filter.add_item("Тактик")
	filter.set_meta("guild_own_role_filter",tactic_filter)
	member_filter=clampi(member_filter,0,filter.item_count-1)
	filter.select(member_filter);filter.custom_minimum_size.x=168;filter.item_selected.connect(func(idx):member_filter=idx;member_page=0;ui._render_center());filter_row.add_child(filter)
	var sort=OptionButton.new()
	for name in ["По званию","По мощи","По уровню","По взносу","По нику","По ГС","По опыту тактики"]:sort.add_item(name)
	sort.select(member_sort);sort.custom_minimum_size.x=164;sort.set_meta("guild_own_tactics_sort",6);sort.item_selected.connect(func(idx):member_sort=idx;member_page=0;ui._render_center());filter_row.add_child(sort)
	filter.size_flags_horizontal=Control.SIZE_SHRINK_CENTER;sort.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	ui._button(filter_row,"Обязанности",func():_show_roles(),132,32,GOLD)
	var all_members=Guild.members(ui.game,str(guild.get("id","")))
	var members:Array=[];var tactic_scores:Dictionary={}
	for a in all_members:
		var id=str(a.get("id",""));var rank:String=_role(guild,a);var online=bool(a.get("online",id=="player"))
		if not member_query.is_empty() and not (str(a.get("nick",""))+" "+ui._class(a)+" "+_role_name(rank)+" "+str(a.get("guild_rank",""))+(" Тактик" if id==tactic_id else "")).to_lower().contains(member_query.to_lower()):continue
		if member_filter==1 and not online or member_filter==2 and online:continue
		if member_filter==3 and rank not in ["leader","deputy","officer"] or member_filter==4 and rank!="veteran" or member_filter==5 and rank!="recruit":continue
		if member_filter==tactic_filter and id!=tactic_id:continue
		if member_filter>=6 and member_filter<tactic_filter and str(a.get("class_id",""))!=member_classes[member_filter-6]:continue
		members.append(a)
		if member_sort==6:tactic_scores[id]=TacticExperience.view(a)["xp"]
	members.sort_custom(func(a,b):
		match member_sort:
			0:
				if _role_order(guild,a)!=_role_order(guild,b):return _role_order(guild,a)<_role_order(guild,b)
			1:
				if ui._stat_power(a)!=ui._stat_power(b):return ui._stat_power(a)>ui._stat_power(b)
			2:
				if int(a.get("level",1))!=int(b.get("level",1)):return int(a.get("level",1))>int(b.get("level",1))
			3:
				if int(a.get("guild_contrib",0))!=int(b.get("guild_contrib",0)):return int(a.get("guild_contrib",0))>int(b.get("guild_contrib",0))
			5:
				if ui._gear_score(a)!=ui._gear_score(b):return ui._gear_score(a)>ui._gear_score(b)
			6:
				var ax:int=tactic_scores[str(a.get("id",""))];var bx:int=tactic_scores[str(b.get("id",""))]
				if ax!=bx:return ax>bx
		return str(a.get("nick","")).nocasecmp_to(str(b.get("nick","")))<0)
	var limit=MEMBER_PAGE_SIZE-3 if ui.chat_expanded else MEMBER_PAGE_SIZE
	var pages=maxi(1,ceili(float(members.size())/float(limit)));member_page=clampi(member_page,0,pages-1)
	var online_total=all_members.filter(func(a):return bool(a.get("online",str(a.get("id",""))=="player"))).size()
	ui._text(ui.center,"%d в сети / %d участников · %d мест свободно" % [online_total,all_members.size(),maxi(0,Guild.capacity(guild)-all_members.size())],15,TEAL)
	var table=_table(ui.center);var header=_table_row(table,0,true)
	_roster_header(header,false)
	for idx in range(member_page*limit,mini(members.size(),(member_page+1)*limit)):
		var member:Dictionary=members[idx]
		var id:String=str(member.get("id",""));var rank:String=_role(guild,member)
		var row=_table_row(table,idx,false,GOLD if id==str(actor.get("id","")) else Color(0,0,0,0));row.custom_minimum_size.y=47;row.set_meta("guild_member_row",id)
		_roster_identity(row,member,id,actor,false)
		_roster_rank(row,guild,member,rank,tactic_id)
		_roster_stats(row,member)
		_roster_tactic_experience(row,member)
		var resources=ui._v(row,1);SocialSkin.cols(resources,124,1.15)
		var energy:int=ui._energy(member)
		var tint:Color=GroupVisual.GREEN if energy>=50 else (GroupVisual.GOLD if energy>=20 else GroupVisual.RED)
		ui._text(resources,"Энергия %d"%energy,14,tint,true)
		GroupVisual.meter(resources,energy,float(ui.game.ENERGY_MAX),tint,4)
		ui._text(resources,"Взнос "+ui._fmt(member.get("guild_contrib",0)),14,GroupVisual.IVORY,true)
		var actions=ui._h(row,4);actions.custom_minimum_size.x=240;actions.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		ui._button(actions,"Профиль",func():ui._profile(id),118,30,TEAL)
		if _can_kick(guild,actor,member) or ["recruit","member","veteran","officer","leader"].any(func(r):return _can_rank(guild,actor,member,r)):
			var manage=ui._button(actions,"Управление",func():_member_manage(id),118,30,GOLD)
			manage.disabled=not _available()
	if members.is_empty():_column(_table_row(table,0),"По этому фильтру участников нет.",0,17,MUTED,true)
	_pager(ui.center,member_page,pages,members.size(),limit,func(page):member_page=page;ui._render_center())

func _roster_header(header:Control,public_view:bool)->void:
	SocialSkin.cell_label(_column(header,"ГЕРОЙ · КЛАСС",180,14,MUTED),180,2.2)
	SocialSkin.cell_label(_column(header,"РОЛЬ · СТАТУС",128,14,MUTED),128,1.15)
	SocialSkin.cell_label(_column(header,"УР. · ГС · МОЩЬ",125,14,MUTED),125,1.15)
	SocialSkin.cell_label(_column(header,"ТАКТИКА · ОПЫТ",122,14,MUTED),122,1.1)
	SocialSkin.cell_label(_column(header,"ELO · СТРОЙ" if public_view else "ЭНЕРГИЯ · ВЗНОС",124,14,MUTED),124,1.15)
	_column(header,"ДЕЙСТВИЯ",240,14,MUTED,false,true)

func _roster_identity(row:Control,a:Dictionary,id:String,viewer:Dictionary,public_view:bool)->void:
	var who=ui._h(row,5);SocialSkin.cols(who,180,2.2)
	ui._portrait(who,a,42)
	var identity=ui._v(who,1);identity.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var name=ui._button(identity,str(a.get("nick","?"))+(" · вы" if id==str(viewer.get("id","")) else ""),func():
		if public_view:_open_member_equipment(id)
		else:ui._profile(id)
	,0,29,ui._nick_color(a))
	name.flat=true;name.size_flags_horizontal=Control.SIZE_EXPAND_FILL;name.alignment=HORIZONTAL_ALIGNMENT_LEFT;name.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	name.tooltip_text=str(a.get("nick","?"));name.set_meta("guild_public_actor_id" if public_view else "guild_actor_id",id)
	ui._text(identity,ui._class(a)+" · ур. %s"%a.get("level",1),15,ui._class_color(str(a.get("class_id","warrior"))),true)

func _roster_rank(row:Control,guild:Dictionary,a:Dictionary,rank:String,tactic_id:String)->void:
	var col=ui._v(row,0);SocialSkin.cols(col,128,1.15)
	var rank_label=GroupVisual.badge(ui,col,_role_name(rank),RANK_COLOR.get(rank,MUTED),14);rank_label.tooltip_text=str(RANK_INFO.get(rank,""))
	rank_label.set_meta("guild_roster_rank",str(a.get("id","")))
	if rank=="deputy":ui._text(col,"Звание: "+Guild.rank_name(str(a.get("guild_rank","member"))),14,MUTED,true)
	var id:String=str(a.get("id",""))
	var job=Timing.actor_job(ui.game,id);var online:bool=bool(a.get("online",id=="player"))
	var status=ui._text(col,"Занят" if online and not job.is_empty() else ("В сети" if online else "Офлайн"),15,GOLD if online and not job.is_empty() else (GREEN if online else MUTED),true)
	if not job.is_empty():status.tooltip_text=Timing.job_caption(job,int(ui.game.time_scale)==0)
	# Human records use commander_id; NPC records use npc_id. Both identities
	# originate in the same validated active appointment.
	if not tactic_id.is_empty() and id==tactic_id:
		var badge=GroupVisual.badge(ui,col,"Тактик",GroupVisual.TEAL,13);badge.set_meta("guild_roster_tactician",id)
		badge.tooltip_text="Действующая отдельная роль командования, не карьерное звание и не доступ к казне."

func _roster_stats(row:Control,a:Dictionary)->void:
	var col=ui._v(row,0);SocialSkin.cols(col,125,1.15)
	ui._text(col,"ГС "+ui._fmt(ui._gear_score(a)),19,GroupVisual.TEAL,true)
	ui._text(col,"Мощь "+ui._fmt(ui._stat_power(a))+" · ур. %s"%a.get("level",1),14,GroupVisual.IVORY,true)

# Only earned progress totals, no private receipt details or simulated results.
func _roster_tactic_experience(row:Control,a:Dictionary)->void:
	var xp:Dictionary=TacticExperience.view(a);var id:String=str(a.get("id",""))
	var col=ui._v(row,0);SocialSkin.cols(col,122,1.1)
	var score=ui._text(col,"Ур. %d · %s XP"%[int(xp["level"]),ui._fmt(xp["xp"])],16,TEAL if int(xp["xp"])>0 else MUTED,true)
	score.set_meta("guild_roster_tactics_xp",id)
	var battles=ui._text(col,"Боёв с опытом: %d"%int(xp["qualified_battles"]),14,MUTED,true)
	battles.set_meta("guild_roster_tactics_battles",id)

func _command_overview(parent:Control,guild:Dictionary,public_view:bool)->void:
	var status:Dictionary=Tactics.status(ui.game,guild)
	var commander:Dictionary=ui._find_actor(_command_id(status.get("active",{})))
	var row=ui._h(parent,6);row.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if public_view:
		var deputy:Dictionary=ui._find_actor(str(guild.get("deputy_id","")))
		var deputy_card=GroupVisual.panel(row,Color("b8a4d8"),6);SocialSkin.cols(deputy_card,190)
		var d=ui._h(deputy_card,5)
		if not deputy.is_empty() and _role(guild,deputy)=="deputy":VaultVisual.portrait(ui,d,deputy,Color("b8a4d8"),42)
		var words=ui._v(d,1);words.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(words,"ЗАМЕСТИТЕЛЬ",14,MUTED)
		if not deputy.is_empty() and _role(guild,deputy)=="deputy":
			var did:String=str(deputy.get("id",""));var name=ui._button(words,str(deputy.get("nick","—")),func():ui._profile(did),0,29,Color("d4b8ff"));name.flat=true;name.alignment=HORIZONTAL_ALIGNMENT_LEFT;name.set_meta("guild_public_deputy",did)
			ui._text(words,"Карьерное звание: "+Guild.rank_name(str(deputy.get("guild_rank","member"))),14,MUTED,true)
		else:ui._text(words,"Не назначен",16,MUTED)
	var tactic_card=GroupVisual.panel(row,GroupVisual.TEAL,6);SocialSkin.cols(tactic_card,240)
	var t=ui._h(tactic_card,8)
	if not commander.is_empty():VaultVisual.portrait(ui,t,commander,GroupVisual.TEAL,42)
	var details=ui._v(t,1);details.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(details,"ТАКТИК · ОТДЕЛЬНАЯ РОЛЬ",14,MUTED)
	if not commander.is_empty():
		var cid:String=str(commander.get("id",""));var portfolio:Dictionary=TacticExperience.view(commander)
		var name=ui._button(details,str(commander.get("nick","—"))+(" · вы" if cid==str(ui._actor().get("id","")) else ""),func():ui._profile(cid),0,29,TEAL)
		name.flat=true;name.alignment=HORIZONTAL_ALIGNMENT_LEFT;name.set_meta("guild_tactician_overview",cid)
		ui._text(details,"Тактика ур. %d · %s XP · боёв с опытом %d"%[int(portfolio["level"]),ui._fmt(portfolio["xp"]),int(portfolio["qualified_battles"])],15,TEAL,true).set_meta("guild_tactician_overview_xp",cid)
	else:
		var caption:String="Ожидается ответ на предложение" if not public_view and not status.get("offer",{}).is_empty() else "Не назначен"
		ui._text(details,caption,16,MUTED,true).set_meta("guild_tactician_unassigned",str(guild.get("id","")))
	if not public_view:
		var open=ui._button(t,"Тактика",func():section="tactics";ui._render_center(),104,33,TEAL)
		open.size_flags_vertical=Control.SIZE_SHRINK_CENTER;open.set_meta("guild_tactics_overview_open",true)

func _member_manage(target_id:String)->void:
	var actor:Dictionary=ui._actor();var guild:Dictionary=Guild.guild_of(ui.game,actor)
	var target:Dictionary=ui._find_actor(target_id)
	if target.is_empty() or guild.is_empty() or str(target.get("guild_id",""))!=str(guild.get("id","")):return
	var dialog=AcceptDialog.new();dialog.title="Управление участником";dialog.ok_button_text="Закрыть"
	var body=VBoxContainer.new();body.add_theme_constant_override("separation",7);dialog.add_child(body)
	ui._text(body,str(target.get("nick","Герой")),23,GOLD,true)
	ui._text(body,_role_name(_role(guild,target))+" · карьерное звание: "+Guild.rank_name(str(target.get("guild_rank","member"))),17,IVORY,true)
	var allowed:Array=[]
	for rank in ["recruit","member","veteran","officer"]:
		if _can_rank(guild,actor,target,rank):allowed.append(rank)
	if not allowed.is_empty():
		var choice=OptionButton.new()
		for rank in allowed:choice.add_item(Guild.rank_name(rank))
		var current_rank:int=allowed.find(str(target.get("guild_rank","member")))
		if current_rank>=0:choice.select(current_rank)
		body.add_child(choice)
		var assign=ui._button(body,"Назначить выбранное звание",func():
			var live_actor:Dictionary=ui._actor();var live_guild:Dictionary=Guild.guild_of(ui.game,live_actor);var live_target:Dictionary=ui._find_actor(target_id)
			var rank:String=allowed[choice.selected]
			if live_target.is_empty() or not _available() or not _can_rank(live_guild,live_actor,live_target,rank):return
			dialog.queue_free()
			ui._action("guild_set_rank",[target_id,rank])
		,0,42,TEAL);assign.disabled=not _available()
	if _chief(actor) and _can_rank(guild,actor,target,"leader"):
		var transfer=ui._button(body,"Передать руководство",func():dialog.queue_free();_confirm_leadership(target_id,str(target.get("nick","?"))),0,42,GOLD);transfer.disabled=not _available()
	if _can_kick(guild,actor,target):
		var kick=ui._button(body,"Исключить из гильдии",func():dialog.queue_free();_confirm_kick(target_id,str(target.get("nick","?"))),0,42,RED);kick.disabled=not _available()
	ui.add_child(dialog);dialog.confirmed.connect(dialog.queue_free);dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(530,250))

func _confirm_leadership(id:String,nick:String)->void:
	var dialog=ConfirmationDialog.new();dialog.title="Передать руководящие полномочия?"
	dialog.dialog_text="%s станет главой гильдии. Вы потеряете исключительные права главы."%nick
	dialog.ok_button_text="Передать";dialog.cancel_button_text="Остаться"
	dialog.confirmed.connect(func():
		var actor:Dictionary=ui._actor();var g:Dictionary=Guild.guild_of(ui.game,actor);var target:Dictionary=ui._find_actor(id)
		if not target.is_empty() and _chief(actor) and _can_rank(g,actor,target,"leader") and _available():ui._action("guild_set_rank",[id,"leader"])
		dialog.queue_free()
	)
	dialog.canceled.connect(dialog.queue_free);ui.add_child(dialog);dialog.popup_centered(Vector2i(530,230))

func _deputy_invitation(guild:Dictionary,actor:Dictionary)->void:
	if not Guild.has_method("deputy_offer_status") or not ui.game.has_method("guild_respond_deputy"):return
	var offer:Dictionary=Guild.deputy_offer_status(ui.game,actor)
	if offer.is_empty() or offer.get("target_id")!=actor.get("id") or not offer.get("id") is String:return
	var row=ui._h(ui.center,6)
	var chief=ui._find_actor(str(offer.get("leader_id","")))
	var text=ui._text(row,"Глава %s предлагает роль заместителя. Решение за вами."%chief.get("nick","Гильдия"),17,GOLD,true);text.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for accepted in [true,false]:
		var yes:bool=accepted
		ui._button(row,"Принять" if yes else "Отказаться",func():
			var current:Dictionary=Guild.deputy_offer_status(ui.game,ui._actor())
			if current==offer:ui._action("guild_respond_deputy",[offer["id"],yes])
		,104,34,GREEN if yes else RED).disabled=not _available()

func _deputy_controls(guild:Dictionary,actor:Dictionary,parent:Control=null)->void:
	if not Guild.has_method("member_role"):return
	if parent==null:parent=ui.center
	var card=GroupVisual.panel(parent,Color("a995c4"),6);card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var body=ui._v(card,3);var head=ui._h(body,7)
	var deputy:Dictionary=ui._find_actor(str(guild.get("deputy_id","")))
	var current:bool=not deputy.is_empty() and _role(guild,deputy)=="deputy"
	if current:VaultVisual.portrait(ui,head,deputy,Color("b8a4d8"),42)
	var col=ui._v(head,1);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(col,"ЗАМЕСТИТЕЛЬ",13,Color("b8a4d8"))
	ui._text(col,str(deputy.get("nick","")) if current else "Не назначен",19,GroupVisual.IVORY,true)
	ui._text(col,"Единственная роль · рабочие права главы; назначение не меняет карьерное звание.",13,GroupVisual.MUTED,true)
	var row=ui._h(body,4)
	if _role(guild,actor)=="deputy" and ui.game.has_method("guild_resign_deputy"):
		var revision:int=int(guild.get("deputy_revision",0))
		ui._button(row,"Сложить полномочия",func():
			var live:Dictionary=Guild.guild_of(ui.game,ui._actor())
			if _role(live,ui._actor())=="deputy" and int(live.get("deputy_revision",0))==revision and _available():ui._action("guild_resign_deputy",[revision])
		,174,34,RED).disabled=not _available()
	if not _chief(actor) or not ui.game.has_method("guild_set_deputy"):return
	var authority:Variant=load("res://scripts/guild_authority.gd") if ResourceLoader.exists("res://scripts/guild_authority.gd") else null
	var candidates:Array=Guild.members(ui.game,str(guild.get("id",""))).filter(func(a):return authority.eligible(guild,a,float(ui.game.time_min)) if authority!=null else a.get("id")!=actor.get("id"))
	var can_appoint:bool=authority.can_appoint(guild) if authority!=null else true
	if not candidates.is_empty():
		var picker=OptionButton.new();picker.custom_minimum_size.x=142
		for a in candidates:picker.add_item(str(a.get("nick","Герой")))
		row.add_child(picker)
		var appoint=ui._button(row,"Назначить",func():
			var a:Dictionary=candidates[picker.selected];_confirm_deputy(str(a["id"]),str(a.get("nick","Герой")),true)
		,103,34,TEAL);appoint.set_meta("guild_deputy_appoint",true)
		appoint.disabled=not can_appoint or not _available() or candidates[picker.selected].get("id")==guild.get("deputy_id","")
		picker.item_selected.connect(func(idx):appoint.disabled=not can_appoint or not _available() or candidates[idx].get("id")==guild.get("deputy_id",""))
	if current:
		var revoke=ui._button(row,"Отозвать",func():_confirm_deputy(str(deputy["id"]),str(deputy.get("nick","Герой")),false),100,34,RED)
		revoke.set_meta("guild_deputy_revoke",true);revoke.disabled=not _available()

func _confirm_deputy(id:String,nick:String,appoint:bool)->void:
	var dialog=ConfirmationDialog.new()
	dialog.title="Назначить заместителя?" if appoint else "Отозвать роль заместителя?"
	dialog.dialog_text=("%s получит рабочие права главы. Действующий заместитель потеряет роль."%nick) if appoint else ("%s сохраняет карьерное звание, но потеряет права заместителя."%nick)
	dialog.ok_button_text="Подтвердить";dialog.cancel_button_text="Назад"
	dialog.confirmed.connect(func():ui._action("guild_set_deputy",[id,appoint]);dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free);ui.add_child(dialog);dialog.popup_centered(Vector2i(540,230))

func _show_roles()->void:
	var dialogue=AcceptDialog.new()
	dialogue.title="Звания и обязанности"
	dialogue.ok_button_text="Понятно"
	var body=VBoxContainer.new();body.add_theme_constant_override("separation",8);dialogue.add_child(body)
	for rank in ["leader","deputy","officer","veteran","member","recruit"]:
		ui._text(body,_role_name(rank),18,RANK_COLOR[rank])
		ui._text(body,str(RANK_INFO[rank]),16,IVORY,true)
		if Guild.has_method("rank_rights"):
			var rights=Guild.rank_rights(rank)
			var labels={"can_recruit":"набор","can_schedule":"созыв боёв","can_treasury":"казна","can_allocate_loot":"выдача трофеев","can_change_policy":"политика трофеев","can_set_rank":"назначение рангов","can_kick":"исключение","veteran_priority":"заслуженный приоритет","can_participate":"участие"}
			var actual:PackedStringArray=[]
			for key in labels:
				if bool(rights.get(key,false)):actual.append(labels[key])
			ui._text(body,"Права: "+", ".join(actual)+(" · "+str(rights.get("kick_scope","")) if rights.get("can_kick",false) else ""),14,TEAL,true)
	ui.add_child(dialogue)
	dialogue.confirmed.connect(dialogue.queue_free);dialogue.canceled.connect(dialogue.queue_free)
	dialogue.popup_centered(Vector2i(720,580))

func _career_invitations(actor:Dictionary,guild:Dictionary)->Array:
	var result:Array=[]
	for target in ui.game.guilds:
		if str(target.get("id",""))==str(guild.get("id","")):continue
		for invitation in target.get("invitations",[]):
			if str(invitation.get("actor_id",""))==str(actor.get("id","")):result.append(target);break
	return result

func _render_career(guild:Dictionary,actor:Dictionary)->void:
	var data=Guild.career_snapshot(ui.game,actor)
	if not data is Dictionary or data.is_empty():
		ui._text(ui.center,"Для этой гильдии пока нет данных карьеры.",17,MUTED,true);return
	ui._heading(ui.center,"Гильдейская карьера","Прогресс основан на реальных действиях, командной игре и надёжности. Виртуальный VIP сам по себе не даёт звания.")
	var rank=str(data.get("current_rank",actor.get("guild_rank","member")))
	var next_rank=str(data.get("next_rank",""))
	var score=float(data.get("score",0))
	var threshold=float(data.get("threshold",0))
	var summary=ui._panel(ui.center,Color("222e35"),Color("776448"),8);var v=ui._v(summary,5)
	var row=ui._h(v,9)
	_guild_stat(row,"ТЕКУЩЕЕ ЗВАНИЕ",Guild.rank_name(rank),str(RANK_INFO.get(rank,"")))
	_guild_stat(row,"СЛЕДУЮЩЕЕ",Guild.rank_name(next_rank) if not next_rank.is_empty() else "—","Ранг зависит от реальной карьеры и доступных условий повышения.")
	_guild_stat(row,"ЗАСЛУГИ","%d/100"%int(data.get("merit",0)),"Заслуги гильдейской карьеры.")
	_guild_stat(row,"ОЦЕНКА","%d/100"%int(score),"Порог допуска: %d/100"%int(threshold))
	var status=ui._text(row,"Готов к повышению" if bool(data.get("promotion_ready",false)) else "Повышение ещё не готово",17,GREEN if bool(data.get("promotion_ready",false)) else MUTED,true)
	status.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if threshold>0.0:
		var progress=ProgressBar.new();progress.max_value=100;progress.value=clampf(score,0.0,100.0);progress.show_percentage=false;progress.custom_minimum_size.y=8;v.add_child(progress)
		ui._text(v,"Оценка допуска %d/100 · порог братства %d/100. Повышение звания оценивается отдельно." % [int(score),int(threshold)],15,MUTED,true)
	ui._text(v,"Служба: %s · бои за период %d · командные %d · гильдейские %d" % [ui._fmt(data.get("service",0)),data.get("recent_battles",0),data.get("team_battles",0),data.get("guild_battles",0)],16,IVORY,true)
	var component_labels={"gear":"Экипировка","activity":"Активность","skill":"Мастерство","reliability":"Надёжность","team":"Командная игра","trust":"Доверие","role":"Роль","loyalty":"Лояльность"}
	var components=data.get("components",{})
	if components is Dictionary and not components.is_empty():
		ui._text(ui.center,"Что учитывается",22,GOLD)
		var grid=GridContainer.new();grid.columns=4;grid.add_theme_constant_override("h_separation",7);grid.add_theme_constant_override("v_separation",6);ui.center.add_child(grid)
		for key in component_labels:
			if not components.has(key):continue
			var value=clampi(int(components[key]),0,100)
			var card=ui._panel(grid,PANEL,EDGE,5);card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var content=ui._v(card,3);var line=ui._h(content,5)
			ui._text(line,component_labels[key],16,MUTED).size_flags_horizontal=Control.SIZE_EXPAND_FILL
			ui._text(line,"%d/100"%value,17,TEAL)
			var bar=ProgressBar.new();bar.max_value=100;bar.value=value;bar.show_percentage=false;bar.custom_minimum_size.y=7;content.add_child(bar)
	var split=ui._h(ui.center,8)
	var unlock_panel=ui._panel(split,PANEL,EDGE,7);unlock_panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var unlocked=ui._v(unlock_panel,4)
	ui._text(unlocked,"Доступ к рейдам",21,GOLD)
	ui._text(unlocked,"Гильдия ур. %s · сила %s" % [data.get("guild_level",guild.get("level",1)),str(snappedf(float(data.get("guild_strength",0)),.01))],16,TEAL,true)
	for raid in data.get("raid_unlocks",[]):
		var r=ui._h(unlocked,5);_column(r,str(raid.get("name","Рейд")),0,16,IVORY,true)
		var access=bool(raid.get("unlocked",false));_column(r,"Открыт" if access else "Закрыт",94,15,GREEN if access else MUTED,false,true)
	ui._button(unlocked,"Боссы и рейды",func():section="raid";ui._render_center(),0,34,TEAL)
	var transfer_panel=ui._panel(split,PANEL,EDGE,7);transfer_panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var transfers=ui._v(transfer_panel,5);ui._text(transfers,"Приглашения в другие братства",21,GOLD)
	var offers=_career_invitations(actor,guild)
	if offers.is_empty():ui._text(transfers,"Новых приглашений нет. Поддерживайте репутацию участием в реальных боях.",16,MUTED,true)
	for target in offers:
		var id=str(target.get("id",""));var row_offer=ui._h(transfers,6)
		var col=ui._v(row_offer,2);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(col,str(target.get("name","Гильдия")),18,GOLD,true)
		var target_state=Guild.career_snapshot(ui.game,actor,id)
		ui._text(col,"Ур. %s · рейтинг %s · сила %s" % [target.get("level",1),target.get("rating",1000),str(snappedf(float(target_state.get("guild_strength",0)),.01)) if target_state is Dictionary else "—"],15,MUTED,true)
		var eligible=target_state is Dictionary and bool(target_state.get("can_accept_invite",false))
		if target_state is Dictionary:_text_transfer_eligibility(col,target_state)
		var accept=ui._button(row_offer,"Принять приглашение",func():_confirm_transfer(id,str(target.get("name","Гильдия")),str(guild.get("name","Текущее братство"))),185,33,GREEN)
		accept.disabled=not eligible or _chief(actor) or not _available() or ui._manual_active()
		accept.tooltip_text=str(target_state.get("invite_reason","Переход разрешается по реальному приглашению и действующим условиям мира.")) if target_state is Dictionary else "Нет данных приглашения."

func _text_transfer_eligibility(parent:Control,data:Dictionary)->void:
	var eligible=bool(data.get("score_passes",data.get("eligible",false)))
	var text="Оценка отбора: %d / %d · %s" % [int(data.get("score",0)),int(data.get("threshold",0)),"порог пройден" if eligible else "ниже порога"]
	if str(data.get("admission_mode",""))=="open":text+=" · открытый набор"
	var label=ui._text(parent,text,14,GREEN if eligible else MUTED,not parent is HBoxContainer)
	if parent is HBoxContainer:
		label.size_flags_horizontal=Control.SIZE_EXPAND_FILL;label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;label.tooltip_text=text
	if bool(data.get("can_accept_invite",false)):ui._text(parent,"Есть действительное приглашение",14,GREEN,not parent is HBoxContainer)


func _render_calendar(guild:Dictionary,actor:Dictionary)->void:
	ui._heading(ui.center,"Календарь братства","Ближайшие 6 игровых часов. Запланированное окно и самая ранняя доступность не одно и то же; участие добровольное.")
	var title=ui._h(ui.center,8)
	ui._text(title,ui._time_string(ui._display_time()),22,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._button(title,"Обновить",ui._render_center,114,32,TEAL)
	var activities=Guild.upcoming_activities(ui.game,actor,360)
	if not activities is Array or activities.is_empty():
		ui._text(ui.center,"На ближайшие часы нет доступных или запланированных событий.",17,MUTED,true);return
	var table=_table(ui.center)
	var header=_table_row(table,0,true)
	for pair in [["ВРЕМЯ",132],["СОБЫТИЕ",180],["ГОТОВНОСТЬ",146],["УЧАСТИЕ",130]]:
		_column(header,pair[0],pair[1],14,MUTED,pair[0]=="СОБЫТИЕ",false)
	for i in range(activities.size()):
		var activity=activities[i]
		if not activity is Dictionary:continue
		activity=CalendarRules.guild_attendance_row(ui.game,actor,activity)
		var row=_table_row(table,i);row.custom_minimum_size.y=54
		var when=ui._v(row,2);when.custom_minimum_size.x=132
		ui._text(when,ui._time_string(float(activity.get("calendar_min",ui._display_time()))),16,IVORY,true)
		var left:int=maxi(0,ceili(float(activity.get("calendar_min",ui._display_time()))-float(ui._calendar())))
		ui._text(when,"Через %d мин."%left if left>0 else "Сейчас",14,TEAL,true)
		var event=ui._v(row,2);event.custom_minimum_size.x=180;event.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(event,str(activity.get("title","Гильдейское событие")),18,GOLD,true)
		var details=str(activity.get("detail",""))
		if not details.is_empty():ui._text(event,details,15,MUTED,true)
		var ready=ui._v(row,2);ready.custom_minimum_size.x=146
		var planned:bool=str(activity.get("state",""))=="planned"
		var status=ui._text(ready,"Запланировано" if planned else "Не раньше",15,GREEN if planned else MUTED,true)
		status.tooltip_text="Подтверждённое игровое окно" if planned else "Только окончание перезарядки, точное время события не обещано"
		ui._text(ready,"Готовы %d · нужно %d"%[activity.get("ready",0),activity.get("required",0)],15,TEAL,true)
		var reserved=bool(activity.get("reserved",false))
		if planned and activity.has("can_reserve") and ui.game.has_method("guild_set_attendance") and (not reserved or activity.get("can_cancel",false) or not str(activity.get("reason","")).is_empty()):
			var button=ui._button(row,"Снять участие" if reserved else "Участвовать",func():_guild_calendar_attend(activity,not reserved),130,34,TEAL if reserved else GREEN)
			button.disabled=not _available() or ui._manual_active() or not bool(activity.get("can_cancel",false) if reserved else activity.get("can_reserve",false))
			button.tooltip_text=str(activity.get("reason",""));button.set_meta("guild_calendar_attendance_action",str(activity.get("id","")))
			button.size_flags_vertical=Control.SIZE_SHRINK_CENTER
			if not button.tooltip_text.is_empty():
				var reason=ui._text(event,button.tooltip_text,14,RED,true);reason.set_meta("guild_calendar_attendance_reason",str(activity.get("id","")))
		else:
			var label=ui._text(row,"Отмечено" if reserved else ("Добровольно" if bool(activity.get("optional",false)) else "—"),15,MUTED,true);label.custom_minimum_size.x=130
	ui._button(ui.center,"Открыть общий календарь",func():ui._go("calendar"),0,34,TEAL)

func _guild_calendar_attend(prior:Dictionary,desired:bool)->void:
	if not _available():return
	for current in Guild.upcoming_activities(ui.game,ui._actor(),360):
		if current.get("id")!=prior.get("id"):continue
		var actual:Dictionary=CalendarRules.guild_attendance_row(ui.game,ui._actor(),current)
		if actual.get("calendar_min")!=prior.get("calendar_min") or bool(actual.get("reserved",false))==desired:break
		if not bool(actual.get("can_reserve",false) if desired else actual.get("can_cancel",false)):
			ui._show_notice(str(actual.get("reason","Участие недоступно.")));ui._render_center();return
		ui._action("guild_set_attendance",[str(actual["id"]),desired]);return
	ui._show_notice("Окно или ваша отметка изменились. Проверьте текущий календарь.");ui._render_center()

func _confirm_transfer(guild_id:String,target_name:String,source_name:String)->void:
	var dialogue=ConfirmationDialog.new()
	dialogue.title="Перейти в другое братство?"
	dialogue.dialog_text="Вы покидаете «%s» и принимаете настоящее приглашение в «%s». Внесённое в казну золото не переносится. Условия перехода повторно проверит игра." % [source_name,target_name]
	dialogue.ok_button_text="Подтвердить переход";dialogue.cancel_button_text="Остаться"
	dialogue.confirmed.connect(func():section="career";member_page=0;ui._action("guild_accept_invite",[guild_id]);dialogue.queue_free())
	dialogue.canceled.connect(dialogue.queue_free);ui.add_child(dialogue);dialogue.popup_centered(Vector2i(610,235))

func _confirm_kick(id:String,nick:String)->void:
	var d=ConfirmationDialog.new()
	d.title="Исключить участника?"
	d.dialog_text="%s покинет гильдию. Его предыдущие взносы и история останутся в хронике." % nick
	d.ok_button_text="Исключить"
	d.cancel_button_text="Отмена"
	d.confirmed.connect(func():ui._action("guild_kick",[id]);d.queue_free())
	d.canceled.connect(d.queue_free)
	ui.add_child(d)
	d.popup_centered(Vector2i(530,210))

func _render_recruit(guild:Dictionary,actor:Dictionary)->void:
	ui._heading(ui.center,"Набор и заявки","Набирайте реальные свободные герои сервера. Вступление зависит от установленной политики и свободных мест.")
	if not _is_manager(actor):
		ui._text(ui.center,"Принимать новых членов могут глава, заместитель и офицеры. Ваша текущая роль: "+_role_name(_role(guild,actor)),17,MUTED,true)
		return
	if _is_leader(actor) and ui.game.has_method("guild_set_recruit_policy"):
		var policy=ui._panel(ui.center,PANEL,EDGE,6)
		var v=ui._v(policy,5)
		var row=ui._h(v,9)
		ui._text(row,"Политика набора",20,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(row,"Цель",15,MUTED)
		var count=SpinBox.new();count.min_value=3;count.max_value=Guild.capacity(guild);count.value=clampi(int(guild.get("recruit_target",Guild.capacity(guild))),3,int(count.max_value));count.custom_minimum_size.x=96;row.add_child(count)
		var strategy=OptionButton.new()
		var strategies=["elite","balanced","mass"]
		for name in ["Элита","Баланс","Массовый набор"]:strategy.add_item(name)
		strategy.select(maxi(0,strategies.find(str(guild.get("strategy","balanced")))));strategy.custom_minimum_size.x=158;row.add_child(strategy)
		var open=CheckButton.new();open.text="Открытый";open.button_pressed=guild.get("open",true);row.add_child(open)
		ui._text(row,"Мин. ур.",15,MUTED)
		var minlevel=SpinBox.new();minlevel.min_value=1;minlevel.max_value=100;minlevel.value=guild.get("min_level",1);minlevel.custom_minimum_size.x=90;minlevel.tooltip_text="Минимальный уровень участника";row.add_child(minlevel)
		var apply=ui._button(row,"Применить",func():ui._action("guild_set_recruit_policy",[int(count.value),strategies[strategy.selected],open.button_pressed,int(minlevel.value)]),114,34,GREEN);apply.disabled=not _available()
		ui._text(v,"Вместимость %d · следующий уровень %d мест. Снижение цели не исключает действующих членов." % [Guild.capacity(guild),Guild.capacity({"level":int(guild.get("level",1))+1})],15,MUTED,true)
	var applications:Array=guild.get("applications",[])
	var app_head=ui._h(ui.center,8)
	ui._text(app_head,"Заявки на вступление · %d" % applications.size(),21,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if applications.is_empty():ui._text(app_head,"Нет ожидающих заявок",15,MUTED)
	else:
		var table=_table(ui.center)
		for i in range(applications.size()):
			var id=str(applications[i].get("actor_id",""));var a=ui._find_actor(id)
			if a.is_empty():continue
			var row=_table_row(table,i);ui._portrait(row,a,29)
			_column(row,str(a.get("nick","?")),260,17,ui._nick_color(a),true)
			_column(row,ui._class(a),130,15,TEAL,false,true)
			_column(row,"Ур. %d"%a.get("level",1),100,15,IVORY,false,true)
			_column(row,ui._power_line(a),210,16,GOLD,false,true)
			ui._button(row,"Профиль",func():ui._profile(id),96,30)
			var yes=ui._button(row,"Принять",func():ui._action("guild_decide_application",[id,true]),105,30,GREEN)
			var no=ui._button(row,"Отклонить",func():ui._action("guild_decide_application",[id,false]),110,30,RED)
			yes.disabled=not _available() or guild.get("members",[]).size()>=mini(Guild.capacity(guild),maxi(3,int(guild.get("recruit_target",Guild.capacity(guild)))))
			no.disabled=not _available()
	var search=ui._h(ui.center,7)
	ui._text(search,"Свободные игроки",21,GOLD)
	var input=LineEdit.new();input.placeholder_text="Ник игрока";input.text=search_query;input.custom_minimum_size=Vector2(240,32);input.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	input.text_submitted.connect(func(value):search_query=value.strip_edges();invite_page=0;ui._render_center());search.add_child(input)
	ui._button(search,"Найти",func():search_query=input.text.strip_edges();invite_page=0;ui._render_center(),93,32,TEAL)
	if not search_query.is_empty():ui._button(search,"Сброс",func():search_query="";invite_page=0;ui._render_center(),80,32)
	var candidates:Array=[]
	for a in ui.game.npcs:
		if not str(a.get("guild_id","")).is_empty():continue
		if not search_query.is_empty() and not str(a.get("nick","")).to_lower().contains(search_query.to_lower()):continue
		candidates.append(a)
	candidates.sort_custom(func(a,b):
		if bool(a.get("online",false))!=bool(b.get("online",false)):return bool(a.get("online",false))
		if int(a.get("level",1))!=int(b.get("level",1)):return int(a.get("level",1))>int(b.get("level",1))
		return str(a.get("nick",""))<str(b.get("nick","")))
	var page_size=12 if not ui.chat_expanded else 10
	var pages=maxi(1,ceili(float(candidates.size())/float(page_size)));invite_page=clampi(invite_page,0,pages-1)
	var table=_table(ui.center)
	for i in range(invite_page*page_size,mini(candidates.size(),(invite_page+1)*page_size)):
		var a=candidates[i];var id=str(a.get("id",""));var row=_table_row(table,i);ui._portrait(row,a,30)
		_column(row,str(a.get("nick","?")),280,17,ui._nick_color(a),true)
		_column(row,ui._class(a),130,15,TEAL,false,true)
		_column(row,"Ур. %d"%a.get("level",1),100,15,IVORY,false,true)
		_column(row,"В сети" if a.get("online",false) else "Офлайн",108,15,GREEN if a.get("online",false) else MUTED,false,true)
		_column(row,ui._power_line(a),225,15,GOLD,false,true)
		var pending=false
		for invite in guild.get("invitations",[]):
			if str(invite.get("actor_id",""))==id:pending=true;break
		ui._button(row,"Профиль",func():ui._profile(id),96,30)
		var invite=ui._button(row,"Приглашён" if pending else "Пригласить",func():ui._action("guild_invite",[id]),135,30,GREEN)
		invite.disabled=pending or not _available() or guild.get("members",[]).size()>=mini(Guild.capacity(guild),maxi(3,int(guild.get("recruit_target",Guild.capacity(guild)))))
	if candidates.is_empty():_column(_table_row(table,0),"Свободных игроков по запросу нет.",0,17,MUTED,true)
	_pager(ui.center,invite_page,pages,candidates.size(),page_size,func(page):invite_page=page;ui._render_center())

func _command_id(record:Dictionary)->String:
	return Tactics.commander_id(record)

func _render_tactics(guild:Dictionary,actor:Dictionary)->void:
	if not Guild.has_method("tactics_status"):return
	ui._heading(ui.center,"Тактика братства","Отдельная роль командира. Глава управляет гильдией, тактик отвечает за решения в подтверждённом бою.")
	var status:Dictionary=Guild.tactics_status(ui.game,actor)
	var active:Dictionary=status.get("active",{});var offer:Dictionary=status.get("offer",{});var last:Dictionary=status.get("last",{})
	var box=ui._panel(ui.center,Color("202e35"),Color("786f53"),8);var col=ui._v(box,5)
	var commander:Dictionary=ui._find_actor(_command_id(active))
	ui._text(col,"Действующий тактик: "+str(commander.get("nick","—")) if not active.is_empty() else "Нет принятого назначения",22,GOLD,true)
	if not commander.is_empty():
		var experience:Variant=load("res://scripts/tactics_experience.gd")
		if experience!=null and experience.has_method("view"):
			var xp:Dictionary=experience.view(commander)
			ui._text(col,"Тактика · уровень %s · опыт %s"%[xp.get("level","—"),ui._fmt(xp.get("xp",0))],18,TEAL,true)
		if _command_id(active)!="player":
			var profile:Dictionary=ui.Combat.tactical_profile(commander)
			ui._text(col,"Стиль решений: "+str(profile.get("skill_label","—")),16,MUTED,true)
		ui._button(col,"Профиль командира",func():ui._profile(str(commander["id"])),0,34,TEAL)
	if not offer.is_empty():
		var invited=ui._find_actor(_command_id(offer))
		ui._text(col,"Ожидает ответа: "+str(invited.get("nick","—")),17,IVORY,true)
		if _command_id(offer)==str(actor.get("id","")) and ui.game.has_method("guild_tactics_respond"):
			var buttons=ui._h(col,6)
			for value in [true,false]:
				var accept:bool=value
				ui._button(buttons,"Принять назначение" if accept else "Отказаться",func():
					var now:Dictionary=Guild.tactics_status(ui.game,ui._actor())
					if now.get("offer",{})==offer and now.get("revision")==status.get("revision"):ui._action("guild_tactics_respond",[accept,int(status.get("revision",-1))])
				,0,38,GREEN if accept else RED).disabled=not _available()
	if _command_id(active)==str(actor.get("id","")) and ui.game.has_method("guild_tactics_resign"):
		ui._button(col,"Сложить полномочия тактика",func():
			var now:Dictionary=Guild.tactics_status(ui.game,ui._actor())
			if now.get("active",{})==active and now.get("revision")==status.get("revision"):ui._action("guild_tactics_resign",[int(status.get("revision",-1))])
		,0,36,RED).disabled=not _available()
	if _is_leader(actor) and ui.game.has_method("guild_tactics_revoke") and (not active.is_empty() or not offer.is_empty()):
		ui._button(col,"Отозвать назначение для будущих боёв",func():ui._action("guild_tactics_revoke"),0,36,RED).disabled=not _available()
	if not last.is_empty():
		var state:String=str({"offered":"Предложение отправлено","accepted":"Назначение принято","declined":"Отказ","resigned":"Полномочия сложены","revoked":"Назначение отозвано"}.get(last.get("kind"),"Изменение роли"))
		ui._text(col,state+" · "+ui._short_time(float(last.get("time",0))),15,MUTED,true)
	ui._text(col,"Опыт и результаты тактики начисляет только настоящий бой. Назначение не меняет карьерное звание, казну или права на трофеи.",15,MUTED,true)
	var experience_module:Variant=load("res://scripts/tactics_experience.gd")
	if experience_module!=null and experience_module.has_method("view"):
		var own:Dictionary=experience_module.view(actor)
		var your=ui._panel(ui.center,Color("192a32"),Color("536961"),7);var your_body=ui._v(your,4)
		ui._text(your_body,"Ваш опыт тактики · ур. %s"%own.get("level","—"),20,GOLD,true)
		var xp_bar=ProgressBar.new();xp_bar.max_value=maxi(1,int(own.get("level_span",1)));xp_bar.value=int(own.get("since_level",0));xp_bar.show_percentage=false;xp_bar.custom_minimum_size.y=8;your_body.add_child(xp_bar)
		ui._text(your_body,"Опыт %s / %s · подтверждённые бои %d"%[ui._fmt(own.get("xp",0)),ui._fmt(own.get("next_xp",0)),own.get("qualified_battles",0)],16,TEAL,true)
		ui._text(your_body,"Тренируйтесь в настоящих ручных гильдейских боях. Глава может предложить роль по вашим результатам; назначение не гарантировано.",15,MUTED,true)
		var links=ui._h(your_body,6)
		ui._button(links,"Боссы и рейды",func():section="raid";ui._render_center(),0,34,TEAL).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._button(links,"Войны",func():section="war";ui._render_center(),0,34,TEAL).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if not _is_leader(actor) or not Guild.has_method("tactics_candidates") or not ui.game.has_method("guild_tactics_offer"):return
	var candidates:Array=Guild.tactics_candidates(ui.game,actor)
	ui._text(ui.center,"Кандидаты из действительного состава",21,GOLD)
	if candidates.is_empty():ui._text(ui.center,"Нет доступных кандидатов.",16,MUTED,true);return
	var roster=ui._h(ui.center,5)
	var picker=OptionButton.new();picker.size_flags_horizontal=Control.SIZE_EXPAND_FILL;picker.custom_minimum_size.y=36
	for candidate in candidates:
		picker.add_item("%s · тактика ур. %s · %s"%[candidate.get("nick","—"),candidate.get("level","—"),"онлайн" if candidate.get("online",false) else "офлайн"])
	roster.add_child(picker)
	var details=ui._text(ui.center,"",16,TEAL,true)
	var nominate=ui._button(roster,"Предложить роль",func():
		var chosen:Dictionary=candidates[picker.selected]
		var available:bool=Guild.tactics_candidates(ui.game,ui._actor()).any(func(current):return current.get("id")==chosen.get("id"))
		if available and _available():ui._action("guild_tactics_offer",[str(chosen["id"])])
	,155,38,GOLD)
	var sync=func(index:int):
		var candidate:Dictionary=candidates[index]
		details.text="%s · XP %s · решения: %s"%[candidate.get("nick","—"),ui._fmt(candidate.get("xp",0)),candidate.get("decisions","—")]
		nominate.disabled=not _available() or _command_id(active)==candidate.get("id") or _command_id(offer)==candidate.get("id")
	picker.item_selected.connect(sync);sync.call(picker.selected)

func _tactical_available(actor:Dictionary)->bool:
	if not _is_leader(actor) or not Guild.has_method("tactics_status") or not ui.game.has_method("guild_tactics_preview") or not ui.game.has_method("guild_tactics_book"):return false
	var active:Dictionary=Guild.tactics_status(ui.game,actor).get("active",{})
	return not _command_id(active).is_empty() and _command_id(active)!="player"

func _tactical_preview(kind:String,target:Variant,members:Array)->void:
	if not _available() or not _tactical_available(ui._actor()):return
	var actual_members:Array=members.duplicate()
	# Read-only actual preparation: no reservation, RNG or energy. A sealed
	# preview is only a proposal; booking checks the same exact plan again.
	var preview:Dictionary=ui.game.guild_tactics_preview(kind,target,actual_members,false)
	if not preview.get("ok",false):ui._show_notice(str(preview.get("error","План недоступен.")));return
	var plan:Dictionary=preview.get("plan",{})
	if not plan.get("seal") is String or plan["seal"].is_empty() or not plan.get("consents") is Dictionary or not plan.get("left_ids") is Array or not plan.get("right_ids") is Array:return
	var dialog=ConfirmationDialog.new()
	dialog.title="Подтвердить точный план тактика";dialog.ok_button_text="Подтвердить и начать";dialog.cancel_button_text="Отмена"
	var body=VBoxContainer.new();body.add_theme_constant_override("separation",5);dialog.add_child(body)
	ui._text(body,str(preview.get("title","Гильдейский бой")),23,GOLD,true)
	ui._text(body,"Командир: %s · согласившихся %d / %d · автоматический бой"%[preview.get("commander","—"),plan["consents"].values().count(true),plan["left_ids"].size()],16,TEAL,true)
	var scroll=ScrollContainer.new();scroll.custom_minimum_size.y=240;body.add_child(scroll)
	var teams=ui._h(scroll,10);teams.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for side in [0,1]:
		var team=ui._v(teams,3);team.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(team,"Наша сторона" if side==0 else "Соперники",18,GOLD,true)
		for id in plan["left_ids"] if side==0 else plan["right_ids"]:
			var a:Dictionary=ui._find_actor(str(id));var nick:String=str(a.get("nick",id)) if not a.is_empty() else ("Босс рейда" if kind=="guild_raid" and side==1 else str(id))
			var label:String=nick
			if side==0:label+=" · согласие" if plan["consents"].get(id,false) else " · обычное управление"
			ui._text(team,label,15,GREEN if side==0 and plan["consents"].get(id,false) else IVORY,true)
	ui._text(body,"Подтверждение относится к этому точному составу и решению. Если мир или состав изменятся, потребуется заново подготовить план.",15,MUTED,true)
	dialog.confirmed.connect(func():
		if _available():ui._action("guild_tactics_book",[kind,target,actual_members,false,plan["seal"]],false)
		dialog.queue_free()
	)
	dialog.canceled.connect(dialog.queue_free);ui.add_child(dialog);dialog.popup_centered(Vector2i(700,470))

func _render_raid(guild:Dictionary,actor:Dictionary)->void:
	ui._heading(ui.center,"Боссы и совместные рейды","Совместный бой, настоящие участники и общая добыча в гильдейском банке.")
	ui._formation_selector(ui.center)
	var catalog=Guild.raid_catalog()
	var raid:Dictionary={}
	for data in catalog:
		if int(data.get("id",0))==selected_raid:raid=data
	if raid.is_empty() and not catalog.is_empty():raid=catalog[0];selected_raid=int(raid.get("id",0))
	if raid.is_empty():return
	var split=ui._h(ui.center,10)
	var list_panel=ui._panel(split,PANEL,EDGE,7);list_panel.custom_minimum_size.x=315
	var list=ui._v(list_panel,5)
	ui._text(list,"Рейдовые боссы",21,GOLD)
	for data in catalog:
		var selected=int(data.get("id",0))==selected_raid
		var card=ui._panel(list,Color("26343d") if selected else Color("1b2831"),GOLD if selected else EDGE,5)
		var row=ui._h(card,9)
		var enemy=ui.Combat.raid_boss(data)
		ui._portrait(row,enemy,55)
		var col=ui._v(row,2);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(col,str(data.get("name","Рейд")),20,GOLD if selected else IVORY,true)
		ui._text(col,"Босс · ур. %d · мощь %s" % [data.get("boss_level",1),ui._fmt(data.get("boss_power",0))],15,MUTED,true)
		ui._text(col,"Герой %d+ · гильдия %d+ · %d–%d" % [data.get("min_level",1),data.get("min_guild_level",1),data.get("min_members",2),data.get("max_members",5)],14,TEAL,true)
		var btn=ui._button(row,"Выбран" if selected else "Выбрать",func():selected_raid=int(data.get("id",0));selected_members.clear();raid_manual_draft=false;raid_member_page=0;ui._render_center(),104,33);btn.toggle_mode=true;btn.set_pressed_no_signal(selected)
	var detail_panel=ui._panel(split,Color("1b2933"),EDGE,8);detail_panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var detail=ui._v(detail_panel,6)
	var headline=ui._h(detail,7)
	ui._text(headline,str(raid.get("boss_name","Босс рейда")),26,GOLD,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var remaining=maxi(0,ceili(float(guild.get("next_raid_at",0))-float(ui.game.time_min)))
	# This badge describes only the boss cooldown, not the availability of
	# the chosen lineup. Exact booking eligibility is displayed below.
	var cooldown_badge=ui._text(headline,("Гильдия занята" if Timing.pending_record(guild) else ("Перезарядка завершена" if remaining==0 else "Перезарядка · %d мин."%remaining)),16,TEAL if remaining==0 and not Timing.pending_record(guild) else GOLD)
	cooldown_badge.set_meta("raid_cooldown_status",true)
	ui._text(detail,str(raid.get("description","")),16,IVORY,true)
	if not str(raid.get("trait_description","")).is_empty():ui._text(detail,"Механики: "+str(raid.get("trait_description","")),15,TEAL,true)
	var rewards=GridContainer.new();rewards.columns=2;rewards.add_theme_constant_override("h_separation",10);rewards.add_theme_constant_override("v_separation",4);detail.add_child(rewards)
	for pair in [["НАГРАДА",ui._fmt(raid.get("gold",0))+" зол. · "+ui._fmt(raid.get("xp",0))+" XP"],["КАЗНА",ui._fmt(raid.get("treasury",0))+" зол."],["ТРОФЕИ",str(raid.get("loot_count",0))+" предмета"],["ЭНЕРГИЯ",str(raid.get("energy",20))]]:
		_guild_stat(rewards,pair[0],pair[1],"Реальная награда за победу")
	ui._line(detail)
	if _is_manager(actor):_render_raid_assembly(detail,guild,actor,raid)
	else:ui._text(detail,"Созвать рейд могут глава, заместитель или офицеры. Вы сможете участвовать, когда вас включат в отряд.",17,MUTED,true)
	_render_result(guild.get("last_raid",{}),"Последний рейд")

# Availability is the actual guild battle rule, including the same denied
# confirmed team windows as canonical booking. The explanatory label never
# makes an unavailable member eligible.
func _group_member_status(a:Dictionary,raid:Dictionary,denied:Array)->String:
	var id:String=str(a.get("id",""))
	if id in denied:return "Запись команды"
	var level:int=int(raid.get("min_level",1));var energy:int=int(raid.get("energy",20))
	if Guild._available(ui.game,a,level,energy,true):return "Готов"
	if int(a.get("level",1))<level:return "Нужен ур. %d"%level
	if ui.game.energy_of(a)-Guild._team_energy(ui.game,a)<energy:return "Мало свободной энергии"
	if Guild._actor_busy(ui.game,a):return "Занят"
	if id!="player" and not a.get("online",false):return "Офлайн"
	return "Сейчас недоступен"

func _raid_plan(actor:Dictionary)->Dictionary:
	# Empty manual draft is intentionally NOT the automatic roster.
	if raid_manual_draft and selected_members.is_empty():return {"ok":false,"error":"Выберите союзников или явно включите автоподбор."}
	if not _available():return {"ok":false,"error":"Дождитесь завершения текущего действия."}
	# This is the exact read-only canonical preparation used by booking.
	# Nothing is reserved, consumed, started or promised by this preview.
	return Guild.prepare_scheduled(ui.game,actor,"guild_raid",{"raid_id":selected_raid,"member_ids":selected_members.duplicate()},ui.manual_mode)

func _render_raid_assembly(detail:Control,guild:Dictionary,actor:Dictionary,raid:Dictionary)->void:
	var scope:Array=[str(guild.get("id","")),str(actor.get("id",""))]
	if scope!=raid_scope:
		raid_scope=scope;selected_members.clear();raid_manual_draft=false;raid_member_query="";raid_member_page=0
	var members:Array=Guild.members(ui.game,scope[0]);var denied:Array=Guild._team_window_denied(ui.game,guild,float(ui.game.time_min))
	var available:Dictionary={};var statuses:Dictionary={}
	for a in members:
		var id:String=str(a.get("id",""));var status:String=_group_member_status(a,raid,denied)
		statuses[id]=status
		if status=="Готов":available[id]=true
	var head=ui._h(detail,7)
	ui._text(head,"Состав · готовы %d / %d"%[available.size(),members.size()],19,GOLD,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var auto=ui._button(head,"Автоподбор",func():selected_members.clear();raid_manual_draft=false;ui._render_center(true),118,32,TEAL)
	auto.set_meta("raid_auto",true);auto.toggle_mode=true;auto.set_pressed_no_signal(not raid_manual_draft)
	var required:int=int(raid.get("min_members",2));var cap:int=int(raid.get("max_members",5))
	var mode=ui._text(detail,("Ручной состав · %d / %d · минимум %d (включая вас)"%[selected_members.size()+1,cap,required]) if raid_manual_draft else ("Автоподбор · %d–%d бойцов (включая вас)"%[required,cap]),16,TEAL,true)
	mode.set_meta("raid_draft_mode",true)
	var lost:PackedStringArray=[]
	for id in selected_members:
		if available.has(id):continue
		var member:Dictionary=ui._find_actor(id)
		lost.append("%s (%s)"%[member.get("nick",id),statuses.get(id,"уже не в гильдии")])
	if not lost.is_empty():
		var stale=ui._h(detail,6)
		var bad=ui._text(stale,"Выбранный состав изменился: "+", ".join(lost),15,RED,true);bad.size_flags_horizontal=Control.SIZE_EXPAND_FILL;bad.set_meta("raid_stale_picks",true)
		ui._button(stale,"Убрать",func():
			selected_members.assign(selected_members.filter(func(id):return available.has(id)))
			ui._render_center(true),80,30,RED).set_meta("raid_remove_stale",true)
	var quote:Dictionary=_raid_plan(actor)
	var proposed:PackedStringArray=[]
	if quote.get("ok",false):
		for id in quote.get("context",{}).get("left_ids",[]):
			var a:Dictionary=ui._find_actor(str(id));proposed.append(str(a.get("nick",id)))
	var message:String=("Состав сейчас: "+", ".join(proposed)+" · ещё не забронирован.") if quote.get("ok",false) else str(quote.get("error","Рейд пока недоступен."))
	if raid_manual_draft and selected_members.size()+1<required:message="Нужно ещё %d союзника(ов) для ручного состава. "%(required-selected_members.size()-1)+message
	var projection=ui._text(detail,message,15,GREEN if quote.get("ok",false) else RED,true)
	projection.set_meta("raid_plan_reason",true)
	projection.set_meta("raid_plan_ids",quote.get("context",{}).get("left_ids",[]))
	var filters=ui._h(detail,6)
	var query=LineEdit.new();query.text=raid_member_query;query.placeholder_text="Имя или класс";query.size_flags_horizontal=Control.SIZE_EXPAND_FILL;filters.add_child(query)
	var find=func():raid_member_query=query.text.strip_edges();raid_member_page=0;ui._render_center(true)
	query.text_submitted.connect(func(_value):find.call());ui._button(filters,"Найти",find,72,30,TEAL)
	var filter=CheckButton.new();filter.text="Готовые";filter.button_pressed=raid_ready_only;filter.toggled.connect(func(on):raid_ready_only=on;raid_member_page=0;ui._render_center(true));filters.add_child(filter)
	var table=_table(detail);var header=_table_row(table,0,true)
	for pair in [["СОЮЗНИК",112],["КЛАСС / УР.",112],["ГС",65],["ЭН.",42],["СОСТОЯНИЕ",112]]:
		_column(header,pair[0],pair[1],12,MUTED,pair[0]=="СОЮЗНИК",pair[0] in ["ГС","ЭН."])
	var filtered:Array=[];var q:String=raid_member_query.to_lower()
	for a in members:
		var id:String=str(a.get("id",""))
		if id==str(actor.get("id","")):continue
		if not id in selected_members and ((raid_ready_only and not available.has(id)) or (not q.is_empty() and not (str(a.get("nick",""))+" "+ui._class(a)).to_lower().contains(q))):continue
		filtered.append(a)
	filtered.sort_custom(func(a,b):
		var aid:String=str(a.get("id",""));var bid:String=str(b.get("id",""))
		if (aid in selected_members)!=(bid in selected_members):return aid in selected_members
		if available.has(aid)!=available.has(bid):return available.has(aid)
		return ui.Combat.power(a)>ui.Combat.power(b))
	var pages:int=maxi(1,ceili(float(filtered.size())/RAID_MEMBER_PAGE));raid_member_page=clampi(raid_member_page,0,pages-1)
	for i in range(raid_member_page*RAID_MEMBER_PAGE,mini(filtered.size(),(raid_member_page+1)*RAID_MEMBER_PAGE)):
		var a:Dictionary=filtered[i];var id:String=str(a.get("id",""));var able:bool=available.has(id);var selected:bool=id in selected_members
		var row=_table_row(table,i,false,TEAL if selected else Color(0,0,0,0))
		var check=CheckButton.new();check.text=str(a.get("nick","?"));check.custom_minimum_size.x=112;check.add_theme_font_size_override("font_size",14);check.set_pressed_no_signal(selected);check.disabled=not able and not selected
		check.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;check.size_flags_horizontal=Control.SIZE_EXPAND_FILL;check.tooltip_text="%s · мощь %s"%[a.get("nick","?"),ui._fmt(ui.Combat.power(a))];check.set_meta("raid_member_pick",id)
		check.toggled.connect(func(on):
			if on and selected_members.size()<cap-1:selected_members.append(id);raid_manual_draft=true
			elif on:check.set_pressed_no_signal(false);ui._show_notice("Отряд уже полон.");return
			else:selected_members.erase(id)
			ui._render_center(true))
		row.add_child(check)
		_column(row,"%s / %d"%[ui._class(a),a.get("level",1)],112,14,IVORY)
		_column(row,ui._fmt(ui._gear_score(a)),65,14,TEAL,false,true).set_meta("raid_member_gs",id)
		_column(row,str(ui._energy(a)),42,14,IVORY,false,true)
		var state=_column(row,str(statuses[id]),112,13,GREEN if able else RED);state.set_meta("raid_member_status",id)
	if filtered.is_empty():_column(_table_row(table,0),"По этому фильтру нет союзников.",0,15,MUTED,true)
	if pages>1:_pager(detail,raid_member_page,pages,filtered.size(),RAID_MEMBER_PAGE,func(page):raid_member_page=page;ui._render_center(true))
	var run=ui._button(detail,"Начать ручной рейд" if ui.manual_mode else "Собрать отряд и начать рейд",func():
		var current:Dictionary=_raid_plan(ui._actor())
		if not current.get("ok",false):ui._show_notice(str(current.get("error","Рейд пока недоступен.")));ui._render_center(true);return
		ui._battle_action("guild_raid",[selected_raid,selected_members.duplicate()]),0,45,GREEN)
	run.set_meta("raid_start",true);run.disabled=not quote.get("ok",false);run.tooltip_text=message
	if _tactical_available(actor):
		var tactical=ui._button(detail,"План тактика · авто",func():
			var current:Dictionary=_raid_plan(ui._actor())
			if not current.get("ok",false):ui._show_notice(str(current.get("error","Рейд пока недоступен.")));ui._render_center(true);return
			_tactical_preview("guild_raid",selected_raid,selected_members),0,42,GOLD)
		tactical.disabled=run.disabled

func _small_war_plan(actor:Dictionary,target_id:String)->Dictionary:
	# Empty after explicit deselection is never an implicit auto draft.
	if war_manual_draft and selected_war_members.is_empty():return {"ok":false,"error":"Выберите союзников или явно включите автоподбор."}
	if not _available():return {"ok":false,"error":"Дождитесь завершения текущего действия."}
	# Exact target, both teams' confirmed windows and the maximum supported
	# by that rival are checked by the real canonical preparation.
	return Guild.prepare_scheduled(ui.game,actor,"guild_war",{"target_guild_id":target_id,"member_ids":selected_war_members.duplicate()},ui.manual_mode)

func _small_war_tooltip(plan:Dictionary)->String:
	var context:Dictionary=plan.get("context",{});var sides:PackedStringArray=[]
	for key in ["left_ids","right_ids"]:
		var names:PackedStringArray=[]
		for id in context.get(key,[]):
			var member:Dictionary=ui._find_actor(str(id));names.append(str(member.get("nick",id)))
		sides.append(("Наши: " if key=="left_ids" else "Соперники: ")+", ".join(names))
	return "\n".join(sides)+"\nЭто текущий подбор, ещё не бронь."

func _render_war(guild:Dictionary,actor:Dictionary)->void:
	ui._heading(ui.center,"Войны гильдий","Реальные составы, рейтинг и заслуженные награды. Выберите соперника и соберите отряд.")
	ui._formation_selector(ui.center)
	if ui.game.has_method("guild_mass_war") and Guild.has_method("mass_war"):
		var choice=ui._h(ui.center,8)
		for mode in [false,true]:
			var button=ui._button(choice,"3–5 бойцов · Малая война" if not mode else "30 × 30 · Массовая война",func():mass_mode=mode;mass_page=0;war_page=0;ui._render_center(),260,40,GOLD)
			button.toggle_mode=true;button.set_pressed_no_signal(mass_mode==mode);button.size_flags_horizontal=Control.SIZE_EXPAND_FILL;ui._nav_skin(button)
		if mass_mode:_render_mass_war(guild,actor);return
	var remaining=maxi(0,ceili(float(guild.get("next_war_at",0))-float(ui.game.time_min)))
	var summary=ui._h(ui.center,8)
	ui._text(summary,"Отряд войны · 3–5 бойцов · 15 энергии",21,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(summary,"Гильдия занята" if Timing.pending_record(guild) else ("Перезарядка завершена" if remaining==0 else "Перезарядка · %d мин."%remaining),16,TEAL if remaining==0 and not Timing.pending_record(guild) else GOLD)
	if _is_manager(actor):
		var scope:Array=[str(guild.get("id","")),str(actor.get("id",""))]
		if scope!=war_scope:
			war_scope=scope;selected_war_members.clear();war_manual_draft=false
		var members:Array=Guild.members(ui.game,scope[0]);var denied:Array=Guild._team_window_denied(ui.game,guild,float(ui.game.time_min))
		var available:Dictionary={};var statuses:Dictionary={}
		for member in members:
			var member_id:String=str(member.get("id",""));var status:String=_group_member_status(member,{"min_level":1,"energy":15},denied)
			statuses[member_id]=status
			if status=="Готов":available[member_id]=true
		var team_card=GroupVisual.panel(ui.center,EDGE,5)
		var team_col=ui._v(team_card,4);var team_head=ui._h(team_col,6)
		var caption=ui._text(team_head,("Ручной состав · %d / 5 · минимум 3 (включая вас)"%[selected_war_members.size()+1]) if war_manual_draft else "Автоподбор · 3–5 бойцов (включая вас)",16,TEAL,true)
		caption.set_meta("small_war_draft_mode",true);caption.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(team_head,"Готовы %d / %d"%[available.size(),members.size()],16,GOLD)
		var auto=ui._button(team_head,"Автоподбор",func():selected_war_members.clear();war_manual_draft=false;ui._render_center(true),120,30,TEAL)
		auto.set_meta("small_war_auto",true);auto.toggle_mode=true;auto.set_pressed_no_signal(not war_manual_draft)
		var lost:PackedStringArray=[]
		for id in selected_war_members:
			if available.has(id):continue
			var missing:Dictionary=ui._find_actor(id);lost.append("%s (%s)"%[missing.get("nick",id),statuses.get(id,"уже не в гильдии")])
		if not lost.is_empty():
			var stale=ui._h(team_col,6)
			var bad=ui._text(stale,"Выбранные бойцы недоступны: "+", ".join(lost),15,RED,true)
			bad.size_flags_horizontal=Control.SIZE_EXPAND_FILL;bad.set_meta("small_war_stale",true)
			var remove=ui._button(stale,"Убрать недоступных",func():
				selected_war_members.assign(selected_war_members.filter(func(id):return available.has(id)))
				ui._render_center(true),150,30,RED);remove.set_meta("small_war_remove_stale",true)
		if war_manual_draft and selected_war_members.size()<2:
			ui._text(team_col,"Не хватает союзников: %d. Добавьте их или явно включите автоподбор."%(2-selected_war_members.size()),15,RED,true)
		var team=GridContainer.new();team.columns=5;team.add_theme_constant_override("h_separation",6);team.add_theme_constant_override("v_separation",3);team_col.add_child(team)
		for a in members:
			var member_id:String=str(a.get("id",""))
			if member_id==str(actor.get("id","")):continue
			var able:bool=available.has(member_id);var chosen:bool=member_id in selected_war_members
			var check=CheckButton.new();check.text="%s · %s"%[a.get("nick","?"),"%d эн."%ui._energy(a) if able else statuses[member_id]]
			check.add_theme_font_size_override("font_size",15);check.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;check.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			check.set_pressed_no_signal(chosen);check.disabled=not able and not chosen;check.set_meta("small_war_pick",member_id)
			check.set_meta("small_war_member_status",statuses[member_id]);check.tooltip_text="%s · ур. %d · ГС %s · %s"%[ui._class(a),a.get("level",1),ui._fmt(ui._gear_score(a)),statuses[member_id]]
			GroupVisual.choice(check);team.add_child(check)
			check.toggled.connect(func(on):
				if on and selected_war_members.size()<4:selected_war_members.append(member_id);war_manual_draft=true
				elif on:check.set_pressed_no_signal(false);ui._show_notice("Отряд уже полон.");return
				else:selected_war_members.erase(member_id)
				ui._render_center(true))
	else:ui._text(ui.center,"Объявлять войны могут глава, заместитель и офицеры. Участники помогают в битвах.",16,MUTED,true)
	var filters=ui._h(ui.center,8)
	ui._text(filters,"Соперники",21,GOLD)
	var search=LineEdit.new();search.placeholder_text="Название братства";search.text=war_query;search.size_flags_horizontal=Control.SIZE_EXPAND_FILL;search.custom_minimum_size.y=32
	search.text_submitted.connect(func(value):war_query=value.strip_edges();war_page=0;ui._render_center())
	filters.add_child(search);ui._button(filters,"Найти",func():war_query=search.text.strip_edges();war_page=0;ui._render_center(),92,32,TEAL)
	if not war_query.is_empty():ui._button(filters,"Сброс",func():war_query="";war_page=0;ui._render_center(),80,32)
	var rivals:Array=[]
	for rival in ui.game.guilds:
		if str(rival.get("id",""))==str(guild.get("id","")):continue
		if not war_query.is_empty() and not str(rival.get("name","")).to_lower().contains(war_query.to_lower()):continue
		rivals.append(rival)
	rivals.sort_custom(func(a,b):return int(a.get("rating",1000))>int(b.get("rating",1000)))
	var roster_rows=ceili(float(maxi(0,guild.get("members",[]).size()-1))/5.0)
	var limit=clampi(11-roster_rows-(2 if ui.chat_expanded else 0),5,11)
	var pages=maxi(1,ceili(float(rivals.size())/float(limit)));war_page=clampi(war_page,0,pages-1);var table=_table(ui.center)
	for i in range(war_page*limit,mini(rivals.size(),(war_page+1)*limit)):
		var rival=rivals[i];var id=str(rival.get("id",""));var row=_table_row(table,i);row.custom_minimum_size.y=54
		ui._texture(row,Heraldry.crest(id),36,36)
		var identity=ui._v(row,2);identity.size_flags_horizontal=Control.SIZE_EXPAND_FILL;identity.custom_minimum_size.x=155
		var inspect=ui._button(identity,str(rival.get("name","Братство")),func():_open_public(id),0,29,IVORY);inspect.flat=true;inspect.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		ui._text(identity,"Гильдия ур. %d · %d участников"%[rival.get("level",1),rival.get("members",[]).size()],15,MUTED,true)
		var rating=ui._v(row,2);rating.custom_minimum_size.x=128
		ui._text(rating,"Elo "+ui._fmt(rival.get("rating",1000)),16,GOLD,true)
		ui._text(rating,"Побед %d"%rival.get("wins",0),15,MUTED,true)
		var cooldown=maxi(0,ceili(float(rival.get("next_war_at",0))-float(ui.game.time_min)))
		if _is_manager(actor):
			var plan:Dictionary=_small_war_plan(actor,id);var ready:bool=plan.get("ok",false)
			var context:Dictionary=plan.get("context",{});var left:Array=context.get("left_ids",[]);var right:Array=context.get("right_ids",[])
			var message:String=("Доступно сейчас: %d×%d · не бронь"%[left.size(),right.size()]) if ready else str(plan.get("error","Война пока недоступна."))
			var status=ui._text(row,message,15,GREEN if ready else RED,true);status.custom_minimum_size.x=345;status.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			status.set_meta("small_war_target_status",id);status.set_meta("small_war_target_left",left);status.set_meta("small_war_target_right",right)
			status.tooltip_text=_small_war_tooltip(plan) if ready else message
			var controls=ui._v(row,2);controls.custom_minimum_size.x=150
			var attack=ui._button(controls,"Ручная война" if ui.manual_mode else "Объявить войну",func():
				var current:Dictionary=_small_war_plan(ui._actor(),id)
				if not current.get("ok",false):ui._show_notice(str(current.get("error","Война пока недоступна.")));ui._render_center(true);return
				ui._battle_action("guild_war",[id,selected_war_members.duplicate()]),150,32,RED)
			attack.set_meta("small_war_start",id);attack.disabled=not ready;attack.tooltip_text=status.tooltip_text
			if _tactical_available(actor):
				var tactical=ui._button(controls,"План тактика · авто",func():
					var current:Dictionary=_small_war_plan(ui._actor(),id)
					if not current.get("ok",false):ui._show_notice(str(current.get("error","Война пока недоступна.")));ui._render_center(true);return
					_tactical_preview("guild_war",id,selected_war_members),150,32,GOLD)
				tactical.disabled=attack.disabled
		else:
			var status=ui._text(row,"Занята" if Timing.pending_record(rival) else ("КД завершён" if cooldown==0 else "Через %d мин."%cooldown),15,TEAL if cooldown==0 and not Timing.pending_record(rival) else MUTED,true)
			status.custom_minimum_size.x=108
	if rivals.is_empty():_column(_table_row(table,0),"Нет соперников по этому запросу.",0,16,MUTED,true)
	_pager(ui.center,war_page,pages,rivals.size(),limit,func(page):war_page=page;ui._render_center())
	_render_result(guild.get("last_war",{}),"Последняя война")

func _mass_ready(guild:Dictionary,allow_player:bool)->Array:
	var roster:Array=[];var denied:Array=Guild._team_window_denied(ui.game,guild,float(ui.game.time_min))
	for member in Guild.members(ui.game,str(guild.get("id",""))):
		if not str(member.get("id","")) in denied and Guild._available(ui.game,member,20,25,allow_player):roster.append(member)
	return roster

func _mass_war_plan(actor:Dictionary,target_id:String)->Dictionary:
	# A completely emptied manual choice must never implicitly fill 29 seats.
	if mass_manual_draft and mass_members.is_empty():return {"ok":false,"error":"Выберите 29 союзников или явно включите автоподбор."}
	if not _available():return {"ok":false,"error":"Дождитесь завершения текущего действия."}
	# Real canonical target, fixed 30×30, scheduled enemy window and both
	# sides' individual team commitments. This preparation is read-only.
	return Guild.prepare_scheduled(ui.game,actor,"guild_mass_war",{"target_guild_id":target_id,"member_ids":mass_members.duplicate()},ui.manual_mode)

func _mass_roster_preview(target_id:String)->void:
	var quote:Dictionary=_mass_war_plan(ui._actor(),target_id)
	if not quote.get("ok",false):ui._show_notice(str(quote.get("error","Состав изменился.")));ui._render_center(true);return
	var ctx:Dictionary=quote.get("context",{});var left:Array=ctx.get("left_ids",[]);var right:Array=ctx.get("right_ids",[])
	if left.size()!=30 or right.size()!=30:return
	var rival:Dictionary=Guild.get_guild(ui.game,target_id)
	var dialog=AcceptDialog.new();dialog.title="Текущий состав 30×30 · "+str(rival.get("name","Соперник"));dialog.ok_button_text="Закрыть"
	dialog.set_meta("mass_roster_dialog",target_id);GroupVisual.popup(ui,dialog)
	# Keep scrolling as the direct dialog content, so all 60 names never
	# inflate the window beyond the viewport or hide its close control.
	var scroll=ScrollContainer.new();scroll.custom_minimum_size=Vector2(890,450);scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;dialog.add_child(scroll)
	var body=ui._v(scroll,7);body.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	GroupVisual.title(ui,body,"Две реальные команды · 60 бойцов",26)
	ui._text(body,"Текущий канонический подбор, ещё не бронь. Перед началом доступность и состав проверяются заново.",15,MUTED,true)
	var split=ui._h(body,10);split.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	for side in [0,1]:
		var column=ui._v(split,3);column.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var heading=GroupVisual.panel(column,GroupVisual.TEAL if side==0 else GroupVisual.RED,5)
		ui._text(heading,"НАШИ · 30" if side==0 else "СОПЕРНИКИ · 30",16,GroupVisual.TEAL if side==0 else GroupVisual.RED)
		var ids:Array=left if side==0 else right
		for i in ids.size():
			var id:String=str(ids[i]);var a:Dictionary=ui._find_actor(id)
			var line=GroupVisual.table_line(ui,column,i)
			var label=ui._text(line,str(a.get("nick",id))+" · "+ui._class(a),15,GroupVisual.IVORY,true)
			label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			label.set_meta("mass_roster_actor",id);label.set_meta("mass_roster_side",side)
			ui._text(line,"Ур. %d · ГС %s"%[a.get("level",0),ui._fmt(ui._gear_score(a))],15,GroupVisual.TEAL)
	ui.add_child(dialog);dialog.confirmed.connect(dialog.queue_free);dialog.canceled.connect(dialog.queue_free);dialog.popup_centered(Vector2i(930,490))

func _render_mass_war(guild:Dictionary,actor:Dictionary)->void:
	var scope:Array=[str(guild.get("id","")),str(actor.get("id",""))]
	if scope!=mass_scope:
		mass_scope=scope;mass_members.clear();mass_manual_draft=false
	var members:Array=Guild.members(ui.game,scope[0]);var own:Array=_mass_ready(guild,true)
	var ready_ids:Array=own.map(func(a):return str(a.get("id","")))
	var remaining=maxi(0,ceili(float(guild.get("next_mass_war_at",0))-float(ui.game.time_min)))
	var own_ready:bool=int(guild.get("level",1))>=9 and own.size()>=30 and scope[1] in ready_ids
	var summary=GroupVisual.panel(ui.center,GroupVisual.TEAL,8,GroupVisual.ELEVATED);var v=ui._v(summary,5)
	GroupVisual.title(ui,v,"ВЕЛИКАЯ ВОЙНА · 30 : 30",31)
	var war_facts=ui._h(v,6)
	GroupVisual.metric(ui,war_facts,"МАССОВЫЙ ELO",ui._fmt(guild.get("mass_rating",1000)),"%d побед · %d поражений"%[guild.get("mass_wins",0),guild.get("mass_losses",0)])
	GroupVisual.metric(ui,war_facts,"УРОВЕНЬ ГИЛЬДИИ","%d/9"%guild.get("level",1),"Минимальный уровень 9",GroupVisual.TEAL if int(guild.get("level",1))>=9 else GroupVisual.RED)
	var availability=GroupVisual.metric(ui,war_facts,"ДОСТУПНЫЕ БОЙЦЫ","%d/30"%own.size(),"Без подтверждённых конфликтов",GroupVisual.TEAL if own_ready else GroupVisual.RED)
	availability.set_meta("mass_own_available",ready_ids)
	GroupVisual.metric(ui,war_facts,"ВАША ЭНЕРГИЯ","%d/25"%ui._energy(actor),"Цена на каждого бойца",GroupVisual.TEAL if scope[1] in ready_ids else GroupVisual.RED)
	ui._text(v,"Требования: гильдия уровня 9+, герой уровня 20+, на каждой стороне 30 реальных онлайн-бойцов с 25 энергией. Интервал между войнами 6 игровых часов.",16,MUTED,true)
	ui._text(v,"Гильдия занята" if Timing.pending_record(guild) else ("Перезарядка завершена" if remaining==0 else "Перезарядка: %d игровых мин."%remaining),16,TEAL if remaining==0 and not Timing.pending_record(guild) else GOLD)
	if not _is_manager(actor):ui._text(v,"Массовую войну объявляет глава, заместитель или офицер.",17,MUTED)
	if _is_manager(actor):
		var controls=ui._h(v,6)
		var caption=ui._text(controls,"Ручной состав · %d / 30 (включая вас)"%(mass_members.size()+1) if mass_manual_draft else "Автоподбор · 30 бойцов (включая вас)",18,IVORY,true)
		caption.size_flags_horizontal=Control.SIZE_EXPAND_FILL;caption.set_meta("mass_war_draft_mode",true)
		var auto=ui._button(controls,"Автоподбор",func():mass_members.clear();mass_manual_draft=false;ui._render_center(true),130,37,TEAL)
		auto.set_meta("mass_war_auto",true);auto.toggle_mode=true;auto.set_pressed_no_signal(not mass_manual_draft)
		var denied:Array=Guild._team_window_denied(ui.game,guild,float(ui.game.time_min));var statuses:Dictionary={}
		for member in members:statuses[str(member.get("id",""))]=_group_member_status(member,{"min_level":20,"energy":25},denied)
		var lost:PackedStringArray=[]
		for id in mass_members:
			if id in ready_ids:continue
			var missing:Dictionary=ui._find_actor(id);lost.append("%s (%s)"%[missing.get("nick",id),statuses.get(id,"уже не в гильдии")])
		if not lost.is_empty():
			var stale=ui._h(v,6)
			var bad=ui._text(stale,"Выбранные бойцы недоступны: "+", ".join(lost),15,RED,true)
			bad.size_flags_horizontal=Control.SIZE_EXPAND_FILL;bad.set_meta("mass_war_stale",true)
			var remove=ui._button(stale,"Убрать недоступных",func():
				mass_members.assign(mass_members.filter(func(id):return id in ready_ids))
				ui._render_center(true),160,32,RED);remove.set_meta("mass_war_remove_stale",true)
		if mass_manual_draft and mass_members.size()<29:ui._text(v,"Не хватает союзников: %d. Добавьте их или явно включите автоподбор."%(29-mass_members.size()),15,RED,true)
		var grid=GridContainer.new();grid.columns=5;grid.add_theme_constant_override("h_separation",6);grid.add_theme_constant_override("v_separation",4);v.add_child(grid)
		for a in members:
			var id:String=str(a.get("id",""))
			if id==str(actor.get("id","")):continue
			var able:bool=id in ready_ids;var chosen:bool=id in mass_members
			var check=CheckButton.new();check.text="%s · %s"%[a.get("nick","?"),"ур. %d"%a.get("level",1) if able else statuses[id]];check.add_theme_font_size_override("font_size",14)
			check.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;check.size_flags_horizontal=Control.SIZE_EXPAND_FILL;check.set_pressed_no_signal(chosen);check.disabled=not able and not chosen
			check.tooltip_text="%s · ур. %d · ГС %s · энергия %d · %s"%[ui._class(a),a.get("level",1),ui._fmt(ui._gear_score(a)),ui._energy(a),statuses[id]]
			check.set_meta("mass_war_pick",id);check.set_meta("mass_war_member_status",statuses[id]);GroupVisual.choice(check);grid.add_child(check)
			check.toggled.connect(func(on):
				if on and mass_members.size()<29:mass_members.append(id);mass_manual_draft=true
				elif on:check.set_pressed_no_signal(false);ui._show_notice("Отряд уже полон.");return
				else:mass_members.erase(id)
				ui._render_center(true))
	var rivals:Array=[]
	for rival in ui.game.guilds:
		if str(rival.get("id",""))==scope[0] or int(rival.get("level",1))<9:continue
		rivals.append({"guild":rival,"ready":_mass_ready(rival,false).size()})
	rivals.sort_custom(func(a,b):
		if int(a.ready)!=int(b.ready):return int(a.ready)>int(b.ready)
		return int(a.guild.get("mass_rating",1000))>int(b.guild.get("mass_rating",1000)))
	if rivals.is_empty():ui._text(ui.center,"Пока нет других гильдий уровня 9. Участники развивают реальные братства, противники появятся по мере их роста.",18,MUTED,true)
	else:
		var pages=maxi(1,ceili(float(rivals.size())/MASS_PAGE));mass_page=clampi(mass_page,0,pages-1)
		var h=ui._h(ui.center,6)
		var prev=ui._button(h,"‹",func():mass_page-=1;ui._render_center(),50,37);prev.disabled=mass_page==0
		ui._text(h,"Соперники · %d/%d · %d гильдий" % [mass_page+1,pages,rivals.size()],19,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var next=ui._button(h,"›",func():mass_page+=1;ui._render_center(),50,37);next.disabled=mass_page+1>=pages
		for entry in rivals.slice(mass_page*MASS_PAGE,mini((mass_page+1)*MASS_PAGE,rivals.size())):
			var rival=entry.guild;var id:String=str(rival.get("id",""));var ready:int=int(entry.ready)
			var card=GroupVisual.panel(ui.center,EDGE,7,GroupVisual.ELEVATED);var row=ui._h(card,9)
			var col=ui._v(row,2);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			ui._text(col,str(rival.get("name","Гильдия")),22,GOLD)
			ui._text(col,"Уровень %d · участников %d · доступных %d/30 · рейтинг %d" % [rival.get("level",1),rival.get("members",[]).size(),ready,rival.get("mass_rating",1000)],16,TEAL if ready>=30 else MUTED,true)
			var rival_cooldown=maxi(0,ceili(float(rival.get("next_mass_war_at",0))-float(ui.game.time_min)))
			if rival_cooldown>0:ui._text(col,"Перезарядка соперника: %d мин." % rival_cooldown,14,MUTED)
			if _is_manager(actor):
				var plan:Dictionary=_mass_war_plan(actor,id);var valid:bool=plan.get("ok",false)
				var ctx:Dictionary=plan.get("context",{});var left:Array=ctx.get("left_ids",[]);var right:Array=ctx.get("right_ids",[])
				var message:String=("Доступно сейчас: %d×%d · не бронь"%[left.size(),right.size()]) if valid else str(plan.get("error","Война пока недоступна."))
				var status=ui._text(col,message,15,GREEN if valid else RED,true)
				status.set_meta("mass_war_target_status",id);status.set_meta("mass_war_target_left",left);status.set_meta("mass_war_target_right",right)
				var controls=ui._v(row,3)
				var start=ui._button(controls,"Ручная война" if ui.manual_mode else "Война 30×30",func():
					var current:Dictionary=_mass_war_plan(ui._actor(),id)
					if not current.get("ok",false):ui._show_notice(str(current.get("error","Война пока недоступна.")));ui._render_center(true);return
					ui._battle_action("guild_mass_war",[id,mass_members.duplicate()]),190,40,RED)
				start.set_meta("mass_war_start",id);start.disabled=not valid;start.tooltip_text=message
				var preview=ui._button(controls,"Состав сейчас · 60",func():_mass_roster_preview(id),190,34,TEAL)
				preview.set_meta("mass_war_preview",id);preview.disabled=not valid
				if _tactical_available(actor):
					var tactical=ui._button(controls,"План тактика · авто",func():
						var current:Dictionary=_mass_war_plan(ui._actor(),id)
						if not current.get("ok",false):ui._show_notice(str(current.get("error","Война пока недоступна.")));ui._render_center(true);return
						_tactical_preview("guild_mass_war",id,mass_members),190,34,GOLD)
					tactical.disabled=start.disabled
	_render_result(guild.get("last_mass_war",{}),"Последняя массовая война")

func _treasury_scope_for(guild:Dictionary,actor:Dictionary)->Array:
	var scope:Array=[str(actor.get("id","")),str(guild.get("id",""))]
	if scope!=treasury_scope:
		treasury_scope=scope.duplicate()
		treasury_draft.clear();treasury_view="bank";treasury_page=0;decision_filter="all";decision_page=0
	return scope

func _treasury_amount(parent:Control,key:String,floor_value:int,live_max:int,width:int)->SpinBox:
	var spin=SpinBox.new();spin.min_value=floor_value
	# Keep an old amount visible, even if a world update made it unaffordable.
	# The canonical quote will disable that draft; do not silently clamp it.
	var value:int=int(treasury_draft.get(key,clampi(100,floor_value,maxi(floor_value,live_max))))
	treasury_draft[key]=value
	var identity:Array=treasury_scope.duplicate()
	spin.max_value=maxi(maxi(floor_value,live_max),value)
	spin.value=value;spin.custom_minimum_size=Vector2(width,33)
	spin.set_meta("treasury_draft_key",key)
	parent.add_child(spin)
	spin.value_changed.connect(func(changed):
		if identity==treasury_scope:treasury_draft[key]=int(changed))
	return spin

func _treasury_picker(parent:Control,key:String,members:Array)->OptionButton:
	var picker=OptionButton.new();picker.custom_minimum_size.x=195
	picker.add_item("Выберите получателя");picker.set_item_metadata(0,"")
	var wanted:String=str(treasury_draft.get(key,""));var selected:int=0
	for member in members:
		var id:String=str(member.get("id",""))
		if id.is_empty():continue
		picker.add_item(str(member.get("nick","?")))
		var i:int=picker.item_count-1;picker.set_item_metadata(i,id)
		if id==wanted:selected=i
	# A member who left is never replaced with the first available recipient.
	if selected==0:treasury_draft.erase(key)
	picker.select(selected);picker.set_meta("treasury_recipient_key",key)
	var identity:Array=treasury_scope.duplicate()
	parent.add_child(picker)
	picker.item_selected.connect(func(i):
		if identity==treasury_scope:treasury_draft[key]=str(picker.get_item_metadata(i)))
	return picker

func _treasury_target(picker:OptionButton)->String:
	return str(picker.get_item_metadata(picker.selected)) if picker.selected>=0 else ""

func _treasury_quote(scope:Array,kind:String,args:Dictionary)->Dictionary:
	var actor:Dictionary=ui._actor();var guild:Dictionary=Guild.guild_of(ui.game,actor)
	if scope!=[str(actor.get("id","")),str(guild.get("id",""))] or guild.is_empty():
		return {"ok":false,"error":"Гильдия или герой изменились. Проверьте решение снова."}
	if not _available():return {"ok":false,"error":"Дождитесь окончания текущего действия."}
	if kind in ["guild_grant_treasury","guild_allocate_loot"] and str(args.get("target_id","")).is_empty():
		return {"ok":false,"error":"Выберите получателя."}
	return Guild._quote_action(ui.game,actor,kind,args)

func _treasury_button_state(button:Button,scope:Array,kind:String,args:Dictionary,description:String)->void:
	var quote:Dictionary=_treasury_quote(scope,kind,args)
	button.disabled=not bool(quote.get("ok",false))
	button.tooltip_text=description if not button.disabled else str(quote.get("error","Решение недоступно."))

func _treasury_dispatch(scope:Array,kind:String,args:Dictionary)->void:
	# Quote is checked again after the modal, using the same exact IDs and
	# amount. The regular Game method reserves and settles the real action.
	var quote:Dictionary=_treasury_quote(scope,kind,args)
	if not quote.get("ok",false):
		ui._show_notice(str(quote.get("error","Условия решения изменились.")));ui._render_center();return
	match kind:
		"guild_contribute":ui._action("guild_contribute",[int(args["gold"])])
		"guild_grant_treasury":ui._action("guild_grant_treasury",[str(args["target_id"]),int(args["gold"])])
		"guild_invest":ui._action("guild_invest",[int(args["amount"])])
		"guild_allocate_loot":ui._action("guild_allocate_loot",[str(args["item_id"]),str(args["target_id"])])

func _confirm_treasury(scope:Array,kind:String,args:Dictionary)->void:
	var frozen:Dictionary=args.duplicate(true);var identity:Array=scope.duplicate()
	var quote:Dictionary=_treasury_quote(identity,kind,frozen)
	if not quote.get("ok",false):
		ui._show_notice(str(quote.get("error","Условия решения изменились.")));ui._render_center();return
	var guild:Dictionary=Guild.guild_of(ui.game,ui._actor())
	var dialog=ConfirmationDialog.new();dialog.title="Подтвердить решение казны"
	dialog.ok_button_text="Подтвердить";dialog.cancel_button_text="Отмена";dialog.min_size=Vector2i(565,200)
	dialog.dialog_autowrap=true
	var lines:PackedStringArray=[str(guild.get("name","Гильдия"))]
	var target:Dictionary=ui._find_actor(str(frozen.get("target_id","")))
	if not target.is_empty():
		lines.append("Получатель: %s · %s · ур. %s"%[target.get("nick","Герой"),_role_name(_role(guild,target)),target.get("level",1)])
	match kind:
		"guild_grant_treasury":
			lines.append("Передать %s золота из казны точному получателю."%ui._fmt(frozen["gold"]))
			lines.append("Казна после выдачи по текущему остатку: %s зол."%ui._fmt(int(guild.get("treasury",0))-int(frozen["gold"])))
		"guild_invest":
			var amount:int=int(frozen["amount"])
			lines.append("Безвозвратно вложить %s золота из казны · +%s опыта."%[ui._fmt(amount),ui._fmt(maxi(1,floori(float(amount)/8.0)))])
		"guild_allocate_loot":
			var item:Dictionary=Guild._find_bank_item(guild,str(frozen["item_id"]))
			lines.append("Трофей: %s · ур. %s · %s"%[item.get("name","Предмет"),item.get("level",1),ui._rarity_name(ui._rarity(item))])
			if item.has("guild_loot_policy"):lines.append("Правило при добыче: "+Guild.loot_policy_name(str(item["guild_loot_policy"])))
			var evidence:Dictionary={}
			for candidate in Guild.loot_candidates(ui.game,str(guild["id"]),str(frozen["item_id"])):
				if candidate.get("actor_id")==frozen["target_id"]:evidence=candidate;break
			if evidence.is_empty():
				lines.append("Для этого получателя нет сохранённого вклада именно в этот бой.")
			else:
				lines.append("Подтверждённый вклад %.1f%% · потребность сейчас %+.1f%% · служба %s"%[float(evidence.get("contribution",0))*100.0,float(evidence.get("need",0))*100.0,evidence.get("service",0)])
				if not str(evidence.get("reason","")).is_empty():lines.append(str(evidence["reason"]))
			lines.append("Рекомендация не ограничивает право главы или заместителя решить, кому передать трофей.")
	lines.append("Если получатель, полномочия или доступность перестанут соответствовать условиям, решение не будет выполнено.")
	dialog.dialog_text="\n".join(lines)
	dialog.set_meta("treasury_review",frozen.duplicate(true))
	dialog.confirmed.connect(func():dialog.queue_free();_treasury_dispatch(identity,kind,frozen))
	dialog.canceled.connect(dialog.queue_free);dialog.close_requested.connect(dialog.queue_free)
	ui.add_child(dialog);dialog.popup_centered(Vector2i(565,200))

func _render_treasury(guild:Dictionary,actor:Dictionary)->void:
	var scope:Array=_treasury_scope_for(guild,actor)
	var chapter=ui._h(ui.center,12)
	GroupVisual.title(ui,chapter,"Казна и банк трофеев",30).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(chapter,"ХРАНИЛИЩЕ БРАТСТВА · ВНУТРЕННИЙ УЧЁТ",13,VaultVisual.GOLD)
	ui._text(ui.center,"Только реальные взносы, заработанное золото и трофеи совместных боёв.",15,GroupVisual.MUTED,true)
	var audit:Dictionary={}
	if Guild.has_method("treasury_snapshot"):audit=Guild.treasury_snapshot(ui.game,str(guild.get("id","")),actor)
	if not audit.is_empty():
		var nav_outer=ui._h(ui.center,7);var tabs=GroupVisual.group_tabs(ui,nav_outer,"КАЗНА · ВНУТРЕННИЙ УЧЁТ",GroupVisual.GOLD)
		for pair in [["bank","Казна и трофеи"],["ledger","Журнал операций"],["decisions","Выдачи и споры"]]:
			var button=ui._button(tabs,pair[1],func():treasury_view=pair[0];ui._render_center(),0,35)
			GroupVisual.button(button,GroupVisual.GOLD,true);button.toggle_mode=true;button.set_pressed_no_signal(treasury_view==pair[0]);button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if treasury_view=="ledger":_render_treasury_ledger(audit);return
		if treasury_view=="decisions":_render_treasury_decisions(guild,actor);return
	var workspace=ui._h(ui.center,8);workspace.set_meta("guild_vault_workspace",true)
	VaultVisual.vault(ui,workspace,guild,actor,audit)
	var v=VaultVisual.operation_panel(ui,workspace)
	var row=ui._h(v,7);ui._text(row,"Личный взнос",16,GroupVisual.IVORY).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var amount:SpinBox=_treasury_amount(row,"contribute_amount",1,int(actor.get("gold",0)),120)
	var contribute=GroupVisual.button(ui._button(row,"Внести в казну",func():_treasury_dispatch(scope,"guild_contribute",{"gold":int(amount.value)}),152,35,GREEN),GroupVisual.GREEN)
	var sync_contribute=func():_treasury_button_state(contribute,scope,"guild_contribute",{"gold":int(amount.value)},"Личный взнос: "+ui._fmt(amount.value)+" зол.")
	amount.value_changed.connect(func(_value):sync_contribute.call());sync_contribute.call()
	var members=Guild.members(ui.game,str(guild.get("id","")))
	if _is_leader(actor) and not members.is_empty():
		ui._line(v)
		var admin=ui._h(v,7);ui._text(admin,"Выдать золото",16,GroupVisual.IVORY).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var target:OptionButton=_treasury_picker(admin,"grant_target",members)
		var gold:SpinBox=_treasury_amount(admin,"grant_amount",1,int(guild.get("treasury",0)),105)
		var grant=GroupVisual.button(ui._button(admin,"Проверить",func():_confirm_treasury(scope,"guild_grant_treasury",{"target_id":_treasury_target(target),"gold":int(gold.value)}),100,34),GroupVisual.GOLD)
		grant.set_meta("treasury_operation","guild_grant_treasury")
		var sync_grant=func():_treasury_button_state(grant,scope,"guild_grant_treasury",{"target_id":_treasury_target(target),"gold":int(gold.value)},"Проверить точного получателя и сумму.")
		target.item_selected.connect(func(_index):sync_grant.call());gold.value_changed.connect(func(_value):sync_grant.call());sync_grant.call()
		if ui.game.has_method("guild_invest"):
			var invest_row=ui._h(v,7);ui._text(invest_row,"Развитие братства",16,GroupVisual.IVORY).size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var investment:SpinBox=_treasury_amount(invest_row,"invest_amount",100,mini(5000,int(guild.get("treasury",0))),105)
			var invest=GroupVisual.button(ui._button(invest_row,"Вложить в опыт",func():_confirm_treasury(scope,"guild_invest",{"amount":int(investment.value)}),146,34,GREEN),GroupVisual.GREEN)
			invest.set_meta("treasury_operation","guild_invest")
			var sync_invest=func():_treasury_button_state(invest,scope,"guild_invest",{"amount":int(investment.value)},"Безвозвратное вложение 100–5000 золота из казны. Каждые 8 золота дают 1 XP гильдии.")
			investment.value_changed.connect(func(_value):sync_invest.call());sync_invest.call()
		ui._text(v,"Рабочие распоряжения главы и заместителя · каждое решение проверяется перед расходом.",14,GroupVisual.MUTED,true)
	else:ui._text(v,"Выдачи, распределение трофеев и развитие доступны главе и заместителю. Ваш личный взнос сохраняется.",15,GroupVisual.MUTED,true)
	if Guild.has_method("loot_policy_name"):
		var policy_panel=GroupVisual.panel(ui.center,GroupVisual.GOLD,6,GroupVisual.ELEVATED)
		var policy_row=ui._h(policy_panel,8)
		GroupVisual.title(ui,policy_row,"Правило трофеев",19)
		var policy=str(guild.get("loot_policy","need_contribution"))
		ui._text(policy_row,Guild.loot_policy_name(policy),17,TEAL).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if _is_leader(actor) and ui.game.has_method("guild_set_loot_policy"):
			var policies=["need_contribution","need","contribution"]
			if Guild.loot_policy_name("leader_share")!=Guild.loot_policy_name("need_contribution"):policies.append("leader_share")
			var picker=OptionButton.new()
			for policy_id in policies:picker.add_item(Guild.loot_policy_name(policy_id))
			picker.select(maxi(0,policies.find(policy)));picker.custom_minimum_size.x=238;policy_row.add_child(picker)
			var set=ui._button(policy_row,"Установить",func():ui._action("guild_set_loot_policy",[policies[picker.selected]]),126,33,TEAL)
			set.disabled=not _available() or ui._manual_active()
	var bank:Array=guild.get("bank",[])
	var item_keys:Array=bank.map(func(item):return "loot:"+str(item.get("id","")))
	for key in treasury_draft.keys():
		if str(key).begins_with("loot:") and not key in item_keys:treasury_draft.erase(key)
	var title=ui._h(ui.center,8)
	GroupVisual.title(ui,title,"Банк добычи · %d предметов"%bank.size(),27).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if not _is_leader(actor):ui._text(title,"Выдачи разрешены главе и заместителю",15,GroupVisual.MUTED)
	if bank.is_empty():
		var empty=GroupVisual.panel(ui.center,EDGE,8);ui._text(empty,"Банк пуст. Рейды и гильдейские победы принесут настоящую добычу.",17,GroupVisual.MUTED,true)
	else:
		var grid=GridContainer.new();grid.columns=2;grid.add_theme_constant_override("h_separation",8);grid.add_theme_constant_override("v_separation",7);ui.center.add_child(grid)
		grid.set_meta("guild_vault_trophies",true)
		for item in bank:
			var item_id:String=str(item.get("id",""));var rarity=ui._rarity(item);var tint:Color=ui._rarity_color(rarity)
			var card=VaultVisual.trophy_card(ui,grid,tint);card.set_meta("guild_vault_trophy",item_id)
			var identity=ui._h(card,9)
			var art=GroupVisual.panel(identity,tint,4,GroupVisual.INK);art.size_flags_vertical=Control.SIZE_SHRINK_CENTER
			ui._item_icon(art,item,56)
			var details=ui._v(identity,2);details.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var label=ui._text(details,str(item.get("name","Предмет")),20,tint);label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
			label.tooltip_text=ui._item_details(item);label.set_meta("guild_vault_trophy_name",item_id)
			var facts=ui._h(details,7)
			GroupVisual.badge(ui,facts,ui._rarity_name(rarity),tint,14)
			ui._text(facts,"Ур. %s · ГС %s"%[item.get("level",1),ui._fmt(ui.Economy.gear_item_score(item)) if ui.Economy.has_method("gear_item_score") else "—"],15,GroupVisual.TEAL,true)
			var row_item=ui._h(card,5)
			if Guild.has_method("loot_candidates"):
				var candidates=Guild.loot_candidates(ui.game,str(guild.get("id","")),item_id)
				var inspect=GroupVisual.button(ui._button(row_item,"Кандидаты · %d"%candidates.size(),func():_loot_candidates(scope,item_id),135,31,TEAL),GroupVisual.TEAL)
				inspect.set_meta("guild_loot_candidate_button",item_id)
				inspect.tooltip_text="Сохранённый вклад и правило добычи; потребность и доступность проверяются сейчас."
			if _is_leader(actor) and not members.is_empty():
				var recipient:OptionButton=_treasury_picker(row_item,"loot:"+item_id,members);recipient.size_flags_horizontal=Control.SIZE_EXPAND_FILL
				var give=GroupVisual.button(ui._button(row_item,"Проверить",func():_confirm_treasury(scope,"guild_allocate_loot",{"item_id":item_id,"target_id":_treasury_target(recipient)}),105,32,GREEN),GroupVisual.GREEN)
				give.set_meta("treasury_operation","guild_allocate_loot");give.set_meta("treasury_item_id",item_id)
				var sync_give=func():_treasury_button_state(give,scope,"guild_allocate_loot",{"item_id":item_id,"target_id":_treasury_target(recipient)},"Проверить этот трофей, получателя и сохранённый вклад.")
				recipient.item_selected.connect(func(_index):sync_give.call());sync_give.call()
	_render_result(guild.get("last_raid",{}),"Последняя добыча рейда")

func _render_treasury_ledger(audit:Dictionary)->void:
	var labels={"player_choice":"Решения игрока","generous":"Щедрый","balanced":"Взвешенный","selfish":"Корыстный"}
	var ledger:Array=audit.get("ledger",[]).duplicate()
	ledger.sort_custom(func(a,b):return int(a.get("seq",0))>int(b.get("seq",0)))
	var inflow:int=0;var outflow:int=0
	for entry in ledger:
		var delta:int=int(entry.get("after",0))-int(entry.get("before",0))
		if delta>0:inflow+=delta
		elif delta<0:outflow-=delta
	var plate=GroupVisual.panel(ui.center,VaultVisual.GOLD,9,VaultVisual.WARM);var v=ui._v(plate,5);plate.set_meta("guild_vault_ledger",true)
	var heading=ui._h(v,12);GroupVisual.title(ui,heading,"Книга казны",29).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var balance=GroupVisual.title(ui,heading,ui._fmt(audit.get("balance",0))+" зол.",31);balance.set_meta("guild_vault_ledger_balance",int(audit.get("balance",0)))
	var bar=ui._h(v,6)
	GroupVisual.metric(ui,bar,"ПОСТУПЛЕНИЯ","+"+ui._fmt(inflow)+" зол.","Сохранённые операции",GroupVisual.GREEN)
	GroupVisual.metric(ui,bar,"РАСХОДЫ","−"+ui._fmt(outflow)+" зол.","Сохранённые операции",GroupVisual.RED)
	GroupVisual.metric(ui,bar,"РЕЗЕРВ",ui._fmt(audit.get("reserve_target",0))+" зол.","Целевой ориентир",GroupVisual.GOLD)
	GroupVisual.metric(ui,bar,"СТИЛЬ ГЛАВЫ",str(labels.get(str(audit.get("style","")),"—")),"Наблюдаемая политика",GroupVisual.TEAL)
	ui._text(v,"Правило трофеев: "+str(audit.get("loot_policy_name","—"))+" · "+str(audit.get("reserve_rule","")),15,GroupVisual.IVORY,true)
	ui._text(v,"Поступления и расходы суммированы только по сохранённым строкам журнала, не за всё время.",14,GroupVisual.MUTED,true)
	ui._heading(ui.center,"История казны","Фактические поступления и расходы. Доступ членам; публично не раскрывается.")
	var limit=15 if not ui.chat_expanded else 12
	var pages=maxi(1,ceili(float(ledger.size())/float(limit)));treasury_page=clampi(treasury_page,0,pages-1)
	var table=ui._v(ui.center,1);var header=VaultVisual.ledger_row(ui,table,0,true)
	for pair in [["ВРЕМЯ",100],["ОПЕРАЦИЯ",190],["КТО",250],["ПОЛУЧАТЕЛЬ",250],["ИЗМЕНЕНИЕ",135],["ДО",145],["ПОСЛЕ",145]]:
		_column(header,pair[0],pair[1],13,MUTED,pair[0] in ["КТО","ПОЛУЧАТЕЛЬ"],true)
	var kinds={"founding":"Основание","deposit":"Взнос","investment":"Развитие","grant":"Выдача","withdrawal":"Изъятие","raid_reward":"Награда рейда","war_reward":"Награда войны"}
	for i in range(treasury_page*limit,mini(ledger.size(),(treasury_page+1)*limit)):
		var entry=ledger[i];var delta:int=int(entry.get("after",0))-int(entry.get("before",0));var row=VaultVisual.ledger_row(ui,table,i,false,GroupVisual.GREEN if delta>0 else (GroupVisual.RED if delta<0 else GroupVisual.GOLD));row.set_meta("guild_treasury_transaction",str(entry.get("receipt","")))
		_column(row,ui._short_time(float(entry.get("time",0))),100,15,MUTED,false,true)
		_column(row,str(kinds.get(str(entry.get("kind","")),"Операция")),190,16,IVORY,false,true)
		for key in ["actor_id","target_id"]:
			var id=str(entry.get(key,""));var a=ui._find_actor(id)
			_column(row,str(a.get("nick","—")),250,16,IVORY,true,true)
		var before=int(entry.get("before",0));var after=int(entry.get("after",0));var change=after-before
		_column(row,"%s%s"%["+" if change>0 else ("−" if change<0 else ""),ui._fmt(absi(change))],135,17,GREEN if change>0 else (RED if change<0 else MUTED),false,true)
		_column(row,ui._fmt(before),145,16,MUTED,false,true)
		_column(row,ui._fmt(after),145,16,GOLD,false,true)
	if ledger.is_empty():_column(VaultVisual.ledger_row(ui,table,0),"В журнале ещё нет операций.",0,16,MUTED,true)
	_pager(ui.center,treasury_page,pages,ledger.size(),limit,func(page):treasury_page=page;ui._render_center())

# Only already-recorded private guild announcements. A complaint is an
# actual statement made in the game, not a retrospective objective verdict.
func _recorded_decisions(guild:Dictionary)->Array:
	var rows:Array=[];var log:Array=guild.get("log",[])
	for index in range(log.size()-1,-1,-1):
		var event:Dictionary=log[index]
		if str(event.get("category","")) not in ["Трофеи","Спор о трофеях","Спор о казне"]:continue
		rows.append({"index":index,"event":event.duplicate(true)})
	return rows

func _render_treasury_decisions(guild:Dictionary,actor:Dictionary)->void:
	if Guild.guild_of(ui.game,actor)!=guild:return
	var all:Array=_recorded_decisions(guild)
	var trophy_count:int=all.filter(func(row):return row.event.get("category")=="Трофеи").size()
	var loot_disputes:int=all.filter(func(row):return row.event.get("category")=="Спор о трофеях").size()
	var gold_disputes:int=all.filter(func(row):return row.event.get("category")=="Спор о казне").size()
	var plate=GroupVisual.panel(ui.center,VaultVisual.GOLD,8,VaultVisual.WARM);var v=ui._v(plate,5)
	GroupVisual.title(ui,v,"Решения хранителей",27)
	var summary=ui._h(v,6)
	_guild_stat(summary,"ТРОФЕИ · ЗАПИСИ",str(trophy_count),"Сохранённые выдачи и объявления правил, не количество предметов за всё время.")
	_guild_stat(summary,"СПОРЫ О ТРОФЕЯХ",str(loot_disputes),"Только фактически объявленные споры.")
	_guild_stat(summary,"СПОРЫ О КАЗНЕ",str(gold_disputes),"Только фактически объявленные споры.")
	ui._text(v,"Закрытая хроника братства. Здесь только сохранённые решения и объявленные возражения; отсутствие записи не доказывает справедливость. Старые записи могут вытесняться.",15,MUTED,true)
	var controls=ui._h(ui.center,6)
	for pair in [["all","Все записи"],["loot","Трофеи"],["disputes","Споры"]]:
		var button=ui._button(controls,pair[1],func():decision_filter=pair[0];decision_page=0;ui._render_center(),0,34,TEAL)
		ui._nav_skin(button);button.toggle_mode=true;button.set_pressed_no_signal(decision_filter==pair[0]);button.size_flags_horizontal=Control.SIZE_EXPAND_FILL;button.set_meta("guild_decision_filter",pair[0])
	var rows:Array=all.filter(func(row):return decision_filter=="all" or (decision_filter=="loot" and row.event.get("category")=="Трофеи") or (decision_filter=="disputes" and str(row.event.get("category","")) in ["Спор о трофеях","Спор о казне"]))
	var limit:int=12 if not ui.chat_expanded else 9;var pages:int=maxi(1,ceili(float(rows.size())/float(limit)));decision_page=clampi(decision_page,0,pages-1)
	var table=ui._v(ui.center,1);var header=VaultVisual.ledger_row(ui,table,0,true)
	_column(header,"ВРЕМЯ",145,14,MUTED);_column(header,"ЗАПИСЬ",188,14,MUTED);_column(header,"ТОЧНЫЙ ТЕКСТ ХРОНИКИ",300,14,MUTED,true)
	if rows.is_empty():_column(VaultVisual.ledger_row(ui,table,0),"Нет сохранённых объявлений спора." if decision_filter=="disputes" else "Записей о трофеях пока нет.",0,17,MUTED,true)
	for index in range(decision_page*limit,mini(rows.size(),(decision_page+1)*limit)):
		var entry:Dictionary=rows[index];var event:Dictionary=entry.event;var category:String=str(event.get("category",""));var dispute:bool=category!="Трофеи"
		var row=VaultVisual.ledger_row(ui,table,index,false,GroupVisual.RED if dispute else GroupVisual.TEAL);row.set_meta("guild_decision_record",int(entry.index))
		_column(row,ui._time_string(float(ui.game.clock_origin_min)+float(event.get("time",0))),145,15,MUTED)
		_column(row,category,188,16,RED if dispute else TEAL)
		var text=ui._text(row,str(event.get("text","")),16,IVORY,true);text.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		text.set_meta("guild_decision_text",int(entry.index))
	_pager(ui.center,decision_page,pages,rows.size(),limit,func(page):decision_page=page;ui._render_center())

func _loot_candidates(scope:Array,item_id:String)->void:
	# Re-read exact custody and membership after the click; never keep an old
	# candidate list captured when the table was constructed.
	var actor:Dictionary=ui._actor();var guild:Dictionary=Guild.guild_of(ui.game,actor)
	if scope!=[str(actor.get("id","")),str(guild.get("id",""))] or guild.is_empty():
		ui._show_notice("Гильдия или герой изменились. Проверьте текущий банк.");ui._render_center();return
	var item:Dictionary=Guild._find_bank_item(guild,item_id)
	if item.is_empty():ui._show_notice("Трофей больше не находится в банке.");ui._render_center();return
	var rows:Array=Guild.loot_candidates(ui.game,str(guild.get("id","")),item_id)
	var dialog=AcceptDialog.new();dialog.title="Кандидаты на трофей · "+str(item.get("name","Предмет"));dialog.ok_button_text="Закрыть";dialog.set_meta("guild_loot_candidate_dialog",item_id);GroupVisual.popup(ui,dialog)
	var body_height:int=clampi(190+rows.size()*38,280,550)
	var scroll=ScrollContainer.new();scroll.custom_minimum_size=Vector2(1030,body_height);scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;dialog.add_child(scroll)
	var body=ui._v(scroll,7);body.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var policy:String=str(item.get("guild_loot_policy",guild.get("loot_policy","need_contribution")))
	ui._text(body,("Правило при получении трофея: " if item.has("guild_loot_policy") else "Текущее правило (историческое не сохранено): ")+Guild.loot_policy_name(policy),21,GOLD,true).set_meta("guild_loot_policy_at_drop",item_id)
	ui._text(body,"Вклад сохранён из боя. Потребность, доступность и оценка пересчитаны на момент открытия. Выдачу определяет глава или заместитель; рекомендация не обещает получение.",16,MUTED,true)
	if not rows.is_empty() and rows[0].get("available",false):
		var best:Dictionary=rows[0];var top=ui._text(body,"Текущая рекомендация: %s · оценка %.2f"%[best.get("nick","?"),float(best.get("score",0))],18,GREEN,true);top.set_meta("guild_loot_recommendation",str(best.get("actor_id","")))
	else:ui._text(body,"Среди сохранённых участников сейчас нет доступного кандидата.",16,MUTED,true)
	var table=_table(body);var header=_table_row(table,0,true)
	for pair in [["ГЕРОЙ",210],["ПОТРЕБНОСТЬ",125],["ВКЛАД",90],["СЛУЖБА",90],["ОЦЕНКА",95],["УСЛОВИЯ",240]]:_column(header,pair[0],pair[1],13,MUTED,pair[0]=="УСЛОВИЯ",pair[0]!="ГЕРОЙ")
	if rows.is_empty():_column(_table_row(table,0),"Для этого трофея нет сохранённых данных вклада.",0,16,MUTED,true)
	for i in range(rows.size()):
		var c=rows[i];var row=_table_row(table,i);row.set_meta("guild_loot_candidate",str(c.get("actor_id","")))
		_column(row,str(c.get("nick","?")),210,16,IVORY)
		_column(row,"%+.1f%%"%(100.0*float(c.get("need",0))),125,15,TEAL,false,true)
		_column(row,"%.1f%%"%(100.0*float(c.get("contribution",0))),90,15,IVORY,false,true)
		_column(row,str(c.get("service",0)),90,15,MUTED,false,true)
		_column(row,"%.2f"%float(c.get("score",0)),95,16,GOLD,false,true)
		var available:bool=c.get("available",false);var condition=_column(row,"Подходит" if available else str(c.get("reason","Недоступен")),240,15,GREEN if available else MUTED,true)
		condition.set_meta("guild_loot_candidate_condition",str(c.get("actor_id","")))
	# Read-only snapshot; if membership/custody disappears, close rather than
	# keep presenting a bank entry the member no longer has access to inspect.
	var watch=Timer.new();watch.wait_time=0.5;dialog.add_child(watch)
	watch.timeout.connect(func():
		var a:Dictionary=ui._actor();var g:Dictionary=Guild.guild_of(ui.game,a)
		if scope!=[str(a.get("id","")),str(g.get("id",""))] or Guild._find_bank_item(g,item_id).is_empty():dialog.queue_free())
	ui.add_child(dialog);dialog.confirmed.connect(dialog.queue_free);dialog.canceled.connect(dialog.queue_free);dialog.popup_centered(Vector2i(1070,body_height+40));watch.start()

func _render_result(result, title:String)->void:
	if not result is Dictionary or result.is_empty() or Timing.status(ui.game).get("pending_save",false):return
	var card=ui._panel(ui.center,PANEL,GREEN if result.get("won",false) else RED,8)
	var v=ui._v(card,4)
	ui._text(v,title+" · "+("ПОБЕДА" if result.get("won",false) else "ПОРАЖЕНИЕ"),22,GREEN if result.get("won",false) else RED)
	ui._text(v,str(result.get("summary",result.get("title",""))),16,IVORY,true)
	var participants=result.get("participants",[])
	var ms:int=Present.group_duration_ms(result,Callable(ui.game,"battle_report_archive"),str(ui._actor().get("id","player")))
	if ui._has_scoreboard(result):
		var report=result.duplicate(true);report["title"]=str(report.get("title",title));report["winner"]=int(report.get("winner",0 if result.get("won",false) else 1))
		ui._button(v,"Итоговая таблица боя · все участники",func():ui._show_scoreboard(report),0,40,GOLD)
	for id in participants.slice(0,10):
		var a=ui._find_actor(str(id))
		if a.is_empty():continue
		var actor_id:String=str(id)
		var contribution_label=ui._text(v,"%s · %s"%[a.get("nick","?"),Present.group_contribution(result,actor_id,ms)],15,MUTED,true)
		contribution_label.set_meta("group_contribution_summary",actor_id)
	if participants.size()>10:ui._text(v,"И ещё %d участников в таблице." % (participants.size()-10),15,MUTED)

func _render_log(guild:Dictionary,_actor:Dictionary)->void:
	ui._heading(ui.center,"Хроника и отчёты","Действия участников и результаты, основанные на состоявшихся событиях.")
	var log:Array=guild.get("log",[]).duplicate()
	log.reverse()
	var limit=16 if not ui.chat_expanded else 13
	var pages=maxi(1,ceili(float(log.size())/float(limit)));log_page=clampi(log_page,0,pages-1)
	var table=_table(ui.center)
	if log.is_empty():_column(_table_row(table,0),"Хроника только начинается.",0,17,MUTED,true)
	for i in range(log_page*limit,mini(log.size(),(log_page+1)*limit)):
		var event=log[i];var row=_table_row(table,i)
		_column(row,ui._short_time(float(event.get("time",0))),85,15,MUTED,false,true)
		_column(row,str(event.get("category","Гильдия")),165,15,TEAL)
		ui._text(row,str(event.get("text","")),16,IVORY,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_pager(ui.center,log_page,pages,log.size(),limit,func(page):log_page=page;ui._render_center())
	_render_result(guild.get("last_raid",{}),"Последний рейд")
	_render_result(guild.get("last_war",{}),"Последняя война")
	_render_result(guild.get("last_mass_war",{}),"Последняя массовая война")

# Public guild pages deliberately use real members and public battle outcomes.
# Never reuse the private treasury, application, or management panels here.
func _public_metrics(guild:Dictionary)->Dictionary:
	var leader=ui._find_actor(str(guild.get("leader_id","")))
	var members=Guild.members(ui.game,str(guild.get("id","")))
	var levels:float=0;var gear:float=0;var ratings:float=0;var online:int=0
	for a in members:
		levels+=float(a.get("level",1))
		gear+=float(ui._gear_score(a))
		ratings+=float(a.get("rating",1000))
		if bool(a.get("online",str(a.get("id",""))=="player")):online+=1
	var denom=maxi(1,members.size())
	return {"count":members.size(),"online":online,"leader":leader,"leader_level":int(leader.get("level",0)),"leader_gs":ui._gear_score(leader) if not leader.is_empty() else 0,"avg_level":levels/denom,"avg_gs":roundi(gear/denom),"avg_rating":roundi(ratings/denom)}

func _open_public(id:String)->void:
	public_guild_id=id;public_section="roster";public_query="";public_filter=0;public_sort=0;public_page=0;public_history_page=0
	browse_mode=true
	ui._render_center()

func public_signature()->String:
	if public_guild_id.is_empty() or Guild==null or ui==null:return ""
	var g=Guild.get_guild(ui.game,public_guild_id)
	if g.is_empty():return "guild_removed"
	var live=Guild.members(ui.game,public_guild_id).map(func(a):return [a.get("id",""),a.get("level",1),_role(g,a),a.get("guild_rank",""),a.get("online",false),a.get("rating",1000),hash(a.get("equipment",{})),a.get("combat_formation","auto"),int(a.get("tactics_experience",{}).get("xp",0)),int(a.get("tactics_experience",{}).get("battles",0))])
	return str([g.get("level",1),g.get("leader_id",""),g.get("deputy_revision",0),hash(g.get("tactics_appointment",{})),g.get("rating",1000),g.get("raid_count",0),g.get("war_count",0),g.get("mass_war_count",0),live,_public_recruit_signature(g,ui._actor())])

# Only the player's request state belongs in the publicly inspected profile.
# Expiry, policy, rank, level and affected lock state are live, not inferred
# from a once-rendered score or a stale invitation button.
func _public_recruit_signature(g:Dictionary,actor:Dictionary)->Array:
	var current:Dictionary=Guild.guild_of(ui.game,actor)
	var aid:String=str(actor.get("id",""))
	return [str(current.get("id","")),actor.get("level",1),actor.get("guild_rank",""),g.get("open",false),g.get("min_level",1),g.get("recruit_target",0),g.get("strategy",""),_pending_application(g,actor),Guild._active_invitation_index(ui.game,g,aid),g.get("pending_action",""),current.get("pending_action",""),Timing.busy(ui.game),int(ui.game.time_min)]

func _public_recruit_status(g:Dictionary,actor:Dictionary)->Dictionary:
	if g.is_empty():return {"method":"","reason":"Гильдия больше не существует."}
	var current:Dictionary=Guild.guild_of(ui.game,actor)
	var invitation:bool=Guild._active_invitation_index(ui.game,g,str(actor.get("id","")))>=0
	if not current.is_empty():
		if current.get("id")==g.get("id"):return {"method":"own","reason":"Это ваше братство.","label":"Моя гильдия"}
		if invitation:
			var state:Dictionary=Guild.career_snapshot(ui.game,actor,str(g.get("id","")))
			var message:String="Есть приглашение к переходу. Подтверждение — в карьере." if state.get("can_accept_invite",false) else str(state.get("invite_reason","Условия приглашения больше не выполнены."))
			return {"method":"career","reason":message,"label":"Открыть карьеру"}
		return {"method":"","reason":"Вы состоите в «%s». Переход возможен только по действительному приглашению."%current.get("name","Гильдия")}
	var method:String="guild_accept_invite" if invitation else "guild_apply"
	var label:String="Принять приглашение" if invitation else ("Вступить" if g.get("open",false) else "Подать заявку")
	var reason:String=""
	if invitation:
		var state:Dictionary=Guild.career_snapshot(ui.game,actor,str(g.get("id","")))
		if not state.get("can_accept_invite",false):reason=str(state.get("invite_reason","Приглашение недоступно."))
	else:
		var admission:Dictionary=_admission(g,actor)
		if not admission.get("eligible",false):reason=_admission_detail(admission)
		if _pending_application(g,actor):label="Заявка на рассмотрении"
	if reason.is_empty() and (not _available() or ui._timing_blocked(method,[str(g.get("id",""))])):reason="Герой занят; дождитесь завершения действия."
	if reason.is_empty() and Guild._timed(ui.game):
		var quote:Dictionary=Guild._quote_action(ui.game,actor,"guild_join" if invitation else "guild_apply",{"guild_id":str(g.get("id",""))})
		if not quote.get("ok",false):reason=str(quote.get("error","Действие недоступно."))
	return {"method":method,"label":label,"reason":reason,"invitation":invitation}

func _public_recruit_dispatch(id:String,expected:String)->void:
	var current:Dictionary=Guild.get_guild(ui.game,id)
	var state:Dictionary=_public_recruit_status(current,ui._actor())
	if expected!=str(state.get("method","")) or not str(state.get("reason","")).is_empty():
		ui._show_notice(str(state.get("reason","Условия изменились. Проверьте текущий набор.")) if not str(state.get("reason","")).is_empty() else "Условия изменились. Проверьте текущий набор.")
		ui._render_center(true);return
	# Stay on the inspected guild for a queued application or failed request.
	# A reservation is never claimed to be membership.
	var result:Variant=ui._action(expected,[id],false)
	if result is Dictionary and result.get("ok",false) and (expected=="guild_accept_invite" or current.get("open",false)):
		public_join_target=id
	ui._render_center(true)

func _public_recruitment(parent:Control,g:Dictionary,actor:Dictionary)->void:
	var status:Dictionary=_public_recruit_status(g,actor)
	var method:String=str(status.get("method",""));var reason:String=str(status.get("reason",""));var gid:String=str(g.get("id",""))
	var panel=SocialSkin.surface(ui,parent,TEAL,4);var row=ui._h(panel,8);var words=ui._v(row,1);words.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(words,"НАБОР В БРАТСТВО",14,MUTED)
	var detail:String=reason if not reason.is_empty() else ("Действительное приглашение · решение за вами." if status.get("invitation",false) else ("Открытый набор · вступление после подтверждённого действия." if g.get("open",false) else "Закрытый набор · заявку рассмотрит руководство."))
	var label=ui._text(words,detail,16,GREEN if reason.is_empty() else MUTED,true);label.set_meta("guild_public_recruit_status",gid)
	if method in ["own","career"]:
		var go=ui._button(row,str(status.get("label","Моя гильдия")),func():public_guild_id="";browse_mode=false;section="career" if method=="career" else "members";ui._render_center(),188,36,TEAL)
		go.set_meta("guild_public_recruit_navigation",gid)
	elif not method.is_empty():
		var apply=ui._button(row,str(status.get("label","Вступить")),func():_public_recruit_dispatch(gid,method),200,36,GREEN)
		apply.disabled=not reason.is_empty();apply.tooltip_text=detail;apply.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		apply.set_meta("guild_public_recruit_action",gid)

func _render_public(guild:Dictionary,actor:Dictionary)->void:
	var m=_public_metrics(guild)
	var row=GroupVisual.hero(ui,ui.center,true,128);row.set_meta("guild_public_visual_masthead",true)
	VaultVisual.banner(row,Heraldry.crest(str(guild.get("id",""))))
	var identity=ui._v(row,1);identity.size_flags_horizontal=Control.SIZE_EXPAND_FILL;identity.alignment=BoxContainer.ALIGNMENT_CENTER
	ui._text(identity,"ПУБЛИЧНОЕ БРАТСТВО  ·  РЕЕСТР",13,GroupVisual.GOLD)
	GroupVisual.title(ui,identity,str(guild.get("name","Гильдия")),30)
	var sub=ui._h(identity,4)
	ui._text(sub,"Глава:",15,MUTED)
	var chief=ui._button(sub,str(m.leader.get("nick","—")),func():ui._profile(str(guild.get("leader_id",""))),0,29,GOLD);chief.flat=true;chief.disabled=m.leader.is_empty()
	var leader_stats=ui._text(sub,"· ур. %d · ГС %s"%[m.leader_level,ui._fmt(m.leader_gs)],15,TEAL)
	leader_stats.set_meta("guild_public_leader_summary",true)
	ui._text(identity,"Публичный профиль · гильдия ур. %d"%guild.get("level",1),15,MUTED,true)
	GroupVisual.button(ui._button(row,"‹ Реестр",func():public_guild_id="";browse_mode=true;ui._render_center(),104,36,TEAL)).size_flags_vertical=Control.SIZE_SHRINK_CENTER
	var header=GroupVisual.panel(ui.center,EDGE,5);var v=ui._v(header,4)
	var stats=ui._h(v,6)
	GroupVisual.metric(ui,stats,"СОСТАВ","%d/%d"%[m.count,Guild.capacity(guild)],"%d онлайн · %d мест свободно"%[m.online,maxi(0,Guild.capacity(guild)-m.count)],GroupVisual.TEAL)
	GroupVisual.metric(ui,stats,"ELO",ui._fmt(guild.get("rating",1000)),"Обычные войны")
	GroupVisual.metric(ui,stats,"СР. УР. / ГС","%.1f / %s"%[m.avg_level,ui._fmt(m.avg_gs)],"Действительный состав",GroupVisual.TEAL)
	GroupVisual.metric(ui,stats,"СР. ELO",ui._fmt(m.avg_rating),"Личный рейтинг участников")
	ui._text(v,"Войны: %d побед / %d поражений · 30×30: %d / %d · рейды: %d / %d побед"%[guild.get("wins",0),guild.get("losses",0),guild.get("mass_wins",0),guild.get("mass_losses",0),guild.get("raid_wins",0),guild.get("raid_count",0)],16,IVORY,true)
	if Guild.has_method("career_snapshot") and str(actor.get("guild_id",""))!=str(guild.get("id","")):
		var eligibility=Guild.career_snapshot(ui.game,actor,str(guild.get("id","")))
		if eligibility is Dictionary:
			var info=ui._h(v,6)
			_text_transfer_eligibility(info,eligibility)
			ui._text(info,"Личная оценка для отбора в это братство, не гарантия приглашения.",14,MUTED).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if Guild.guild_of(ui.game,actor).is_empty():
			var admission:Dictionary=_admission(guild,actor)
			var career:Dictionary=admission.get("career",{})
			var components:Dictionary=career.get("components",{})
			if admission.get("requires_career",false) and not components.is_empty():
				var facts=ui._h(v,6)
				for pair in [["activity","Активность"],["skill","Мастерство"],["reliability","Надёжность"],["team","Командная игра"],["trust","Доверие"]]:
					if components.has(pair[0]):_guild_stat(facts,pair[1],"%d/100"%int(components[pair[0]]),"Подтверждённая составляющая отбора, не бонус от доната.")
	_command_overview(v,guild,true)
	_public_recruitment(v,guild,actor)
	var tools=ui._h(ui.center,8)
	for pair in [["roster","Состав"],["history","Войны, рейды и достижения"]]:
		var button=ui._button(tools,pair[1],func():public_section=pair[0];ui._render_center(),0,36)
		ui._nav_skin(button);button.toggle_mode=true;button.set_pressed_no_signal(public_section==pair[0]);button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if not Guild.guild_of(ui.game,actor).is_empty():ui._button(tools,"Моя гильдия",func():public_guild_id="";browse_mode=false;ui._render_center(),155,36,GOLD)
	ui._button(tools,"Обновить",ui._render_center,114,36,TEAL)
	if public_section=="history":_public_history(guild)
	else:_public_roster(guild,actor)

func _public_role(a:Dictionary)->String:
	var role=str({"warrior":"Защитник","assassin":"Дуэлянт","mage":"Заклинатель","berserker":"Фронтовой боец","archer":"Дальний физический урон"}.get(str(a.get("class_id","")),"Боец"))
	var formation=str(a.get("combat_formation","auto"))
	return role+(" · авангард" if formation=="front" else (" · тыл" if formation=="back" else " · авто"))

func _class_filter_label(class_id:String)->String:
	return str({"warrior":"Воины","assassin":"Убийцы","mage":"Маги","berserker":"Берсерки","archer":"Лучники"}.get(class_id,ui.CLASS_NAMES.get(class_id,"Герои")))

func _public_roster(guild:Dictionary,actor:Dictionary)->void:
	var tactic_id:String=_command_id(Tactics.active(ui.game,guild))
	var tools=SocialSkin.chapter(ui,ui.center,"Участники")
	var q=LineEdit.new();q.placeholder_text="Ник, класс, звание, роль";q.text=public_query;q.custom_minimum_size=Vector2(230,32);q.size_flags_horizontal=Control.SIZE_EXPAND_FILL;tools.add_child(q)
	q.text_submitted.connect(func(value):public_query=value.strip_edges();public_page=0;ui._render_center())
	ui._button(tools,"Найти",func():public_query=q.text.strip_edges();public_page=0;ui._render_center(),82,32,TEAL)
	if not public_query.is_empty():ui._button(tools,"Сброс",func():public_query="";public_page=0;ui._render_center(),72,32)
	var filter_row=tools
	var filter=OptionButton.new()
	for name in ["Все участники","В сети","Не в сети","Руководство","Ветераны","Новички"]:filter.add_item(name)
	var public_classes=ui._available_classes()
	for cls in public_classes:filter.add_item(_class_filter_label(cls))
	var tactic_filter:int=filter.item_count;filter.add_item("Тактик")
	filter.set_meta("guild_public_role_filter",tactic_filter)
	public_filter=clampi(public_filter,0,filter.item_count-1)
	filter.select(public_filter);filter.custom_minimum_size.x=168;filter.item_selected.connect(func(idx):public_filter=idx;public_page=0;ui._render_center());filter_row.add_child(filter)
	var sort=OptionButton.new()
	for name in ["По званию","По уровню","По ГС","По мощи","По Elo","По нику","По опыту тактики"]:sort.add_item(name)
	sort.select(public_sort);sort.custom_minimum_size.x=164;sort.set_meta("guild_public_tactics_sort",6);sort.item_selected.connect(func(idx):public_sort=idx;public_page=0;ui._render_center());filter_row.add_child(sort)
	filter.size_flags_horizontal=Control.SIZE_SHRINK_CENTER;sort.size_flags_horizontal=Control.SIZE_SHRINK_CENTER
	var all=Guild.members(ui.game,str(guild.get("id","")))
	var members:Array=[]
	var metrics:Dictionary={}
	for a in all:
		var id=str(a.get("id",""));var rank:String=_role(guild,a);var online=bool(a.get("online",id=="player"))
		if not public_query.is_empty() and not (str(a.get("nick",""))+" "+ui._class(a)+" "+_role_name(rank)+" "+_public_role(a)+(" Тактик" if id==tactic_id else "")).to_lower().contains(public_query.to_lower()):continue
		if public_filter==1 and not online or public_filter==2 and online:continue
		if public_filter==3 and rank not in ["leader","deputy","officer"] or public_filter==4 and rank!="veteran" or public_filter==5 and rank!="recruit":continue
		if public_filter==tactic_filter and id!=tactic_id:continue
		if public_filter>=6 and public_filter<tactic_filter and str(a.get("class_id",""))!=public_classes[public_filter-6]:continue
		members.append(a)
		metrics[id]={"gear":ui._gear_score(a),"power":ui._stat_power(a),"tactics":TacticExperience.view(a)["xp"]}
	members.sort_custom(func(a,b):
		var aa=0;var bb=0
		match public_sort:
			0:aa=-_role_order(guild,a);bb=-_role_order(guild,b)
			1:aa=int(a.get("level",1));bb=int(b.get("level",1))
			2:aa=int(metrics[str(a.get("id",""))].gear);bb=int(metrics[str(b.get("id",""))].gear)
			3:aa=int(metrics[str(a.get("id",""))].power);bb=int(metrics[str(b.get("id",""))].power)
			4:aa=int(a.get("rating",1000));bb=int(b.get("rating",1000))
			6:aa=int(metrics[str(a.get("id",""))]["tactics"]);bb=int(metrics[str(b.get("id",""))]["tactics"])
		if aa!=bb:return aa>bb
		return str(a.get("nick","")).nocasecmp_to(str(b.get("nick","")))<0)
	var limit=12 if not ui.chat_expanded else 9
	var pages=maxi(1,ceili(float(members.size())/float(limit)));public_page=clampi(public_page,0,pages-1)
	var table=_table(ui.center);var header=_table_row(table,0,true)
	_roster_header(header,true)
	for idx in range(public_page*limit,mini(members.size(),(public_page+1)*limit)):
		var member:Dictionary=members[idx];var id:String=str(member.get("id",""));var rank:String=_role(guild,member)
		var row=_table_row(table,idx,false,GOLD if rank=="leader" else Color(0,0,0,0));row.custom_minimum_size.y=47;row.set_meta("guild_public_member_row",id)
		_roster_identity(row,member,id,actor,true)
		_roster_rank(row,guild,member,rank,tactic_id)
		_roster_stats(row,member)
		_roster_tactic_experience(row,member)
		var role=ui._v(row,1);SocialSkin.cols(role,124,1.15)
		ui._text(role,"Elo "+ui._fmt(member.get("rating",1000)),16,IVORY)
		ui._text(role,_public_role(member),15,MUTED,true)
		var actions=ui._h(row,4);actions.custom_minimum_size.x=240;actions.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		ui._button(actions,"Экипировка",func():_open_member_equipment(id),118,30,TEAL)
		ui._button(actions,"Профиль",func():ui._profile(id),118,30,TEAL)
	if members.is_empty():_column(_table_row(table,0),"По этому условию участников нет.",0,17,MUTED,true)
	_pager(ui.center,public_page,pages,members.size(),limit,func(page):public_page=page;ui._render_center())

func _open_member_equipment(id:String)->void:
	ui._profile(id)
	if ui.current_tab=="profile":
		ui.profile_section="gear"
		ui._render_center()

func _public_history(guild:Dictionary)->void:
	var bar=ui._h(ui.center,8)
	for data in [["Рейды",guild.get("raid_wins",0),guild.get("raid_count",0)],["Войны",guild.get("wins",0),guild.get("war_count",0)],["Войны 30×30",guild.get("mass_wins",0),guild.get("mass_war_count",0)]]:
		var card=ui._panel(bar,PANEL,EDGE,8);card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var col=ui._v(card,3)
		ui._text(col,data[0],18,GOLD)
		ui._text(col,"%d побед · %d боёв"%[data[1],data[2]],23,IVORY)
		ui._text(col,"Доля побед: %.1f%%"%(100.0*float(data[1])/float(data[2])) if int(data[2])>0 else "Нет завершённых боёв",15,MUTED)
	var latest=ui._h(ui.center,8)
	for pair in [["last_raid","Последний рейд"],["last_war","Последняя война"],["last_mass_war","Последняя война 30×30"]]:
		var result:Dictionary=guild.get(pair[0],{})
		var card=ui._panel(latest,PANEL,EDGE,8);card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var col=ui._v(card,3);ui._text(col,pair[1],18,GOLD)
		if result.is_empty():ui._text(col,"Нет завершённого события.",16,MUTED,true);continue
		var won=bool(result.get("won",false))
		ui._text(col,"Победа" if won else "Поражение",22,GREEN if won else RED)
		var detail=str(result.get("title","Рейд")) if pair[0]=="last_raid" else ("Против «%s» · Elo %+d"%[result.get("opponent_name","?"),result.get("rating_delta",0)])
		ui._text(col,detail,16,IVORY,true)
		ui._text(col,"%s · бойцов %d"%[ui._short_time(float(result.get("time",0))),result.get("participants",[]).size()],15,MUTED,true)
	ui._heading(ui.center,"Публичная хроника","Состоявшиеся сражения и вехи развития. Казна, вклады, заявки, распределение трофеев и управление не публикуются.")
	var events:Array=[]
	for event in guild.get("log",[]):
		var category=str(event.get("category",""))
		# Explicit public category allowlist; even new internal record types remain private.
		if category not in ["Рейд","Война гильдий","Война 30×30","Уровень"]:continue
		var detail=str(event.get("text",""))
		if category=="Рейд":
			var cut=detail.find(", трофеев ")
			if cut>=0:detail=detail.substr(0,cut)+"."
		events.append({"time":event.get("time",0),"category":category,"text":detail})
	events.reverse()
	var limit=12 if not ui.chat_expanded else 9
	var pages=maxi(1,ceili(float(events.size())/float(limit)));public_history_page=clampi(public_history_page,0,pages-1)
	var table=_table(ui.center)
	if events.is_empty():_column(_table_row(table,0),"Пока нет публичных событий в хронике.",0,16,MUTED,true)
	for i in range(public_history_page*limit,mini(events.size(),(public_history_page+1)*limit)):
		var e=events[i];var row=_table_row(table,i);row.set_meta("guild_public_event",e.category)
		_column(row,ui._short_time(float(e.time)),94,15,MUTED,false,true)
		_column(row,str(e.category),165,15,TEAL)
		ui._text(row,str(e.text),16,IVORY,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_pager(ui.center,public_history_page,pages,events.size(),limit,func(page):public_history_page=page;ui._render_center())
