extends RefCounted

# Guild interface exclusively presents and invokes the persistent Guild/Game API.
const Timing=preload("res://scripts/ui_group_timing.gd")
const Heraldry=preload("res://scripts/ui_heraldry.gd")
const TacticsUI=preload("res://scripts/ui_tactics.gd")
const GOLD = Color("e4c28a")
const IVORY = Color("eee9df")
const MUTED = Color("adb8bd")
const GREEN = Color("9cd09b")
const RED = Color("ea9b8a")
const TEAL = Color("7dc5c8")
const PANEL = Color("1b2630")
const EDGE = Color("4b514c")
const RANK_COLOR = {"leader":GOLD,"officer":TEAL,"veteran":Color("b8a4d8"),"member":IVORY,"recruit":MUTED}
const RANK_INFO = {
	"leader":"Глава: определяет набор, назначает ранги, распределяет казну и трофеи, созывает рейды и войны.",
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
var mass_mode=false
var mass_members:Array[String]=[]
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
var public_section="roster"
var public_query=""
var public_filter=0
var public_sort=0
var public_page=0
var public_history_page=0
var treasury_page=0
var treasury_view="bank"
var row_material:ShaderMaterial
var member_page=0
var member_query=""
var member_filter=0
var member_sort=0
var invite_page=0
var war_page=0
var war_query=""
var log_page=0
var raid_ready_only=false
var delegation_mode:bool=false
var delegation_identity:String=""
var command_ui
const PAGE_SIZE = 16
const MEMBER_PAGE_SIZE=16

func render(owner) -> void:
	ui=owner
	Guild=load("res://scripts/guilds.gd")
	if Guild==null:return
	if command_ui==null:command_ui=TacticsUI.new(ui)
	var actor=ui._actor()
	var guild=Guild.guild_of(ui.game,actor)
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
	# Compact identity plate, then one persistent tab strip. Each panel below
	# is a real workspace: no giant decorative repeat or empty half-card.
	var header=ui._panel(ui.center,Color("202b32"),Color("776448"),8)
	var v=ui._v(header,4)
	var row=ui._h(v,14)
	ui._texture(row,Heraldry.crest(str(guild.get("id",""))),54,54)
	var info=ui._v(row,2)
	info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var name=ui._text(info,str(guild.get("name","Гильдия")),27,GOLD)
	name.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	name.tooltip_text=str(guild.get("name","Гильдия"))
	var leader=ui._find_actor(str(guild.get("leader_id","")))
	var strategy=str({"elite":"Элита","balanced":"Баланс","mass":"Массовый набор"}.get(str(guild.get("strategy","balanced")),"Баланс"))
	ui._text(info,"Гильдия · Ур. %d · глава %s · %s" % [guild.get("level",1),leader.get("nick","?"),strategy],15,MUTED,true)
	_guild_stat(row,"УЧАСТНИКИ","%d/%d" % [guild.get("members",[]).size(),Guild.capacity(guild)],"Цель набора: %d" % guild.get("recruit_target",Guild.capacity(guild)))
	_guild_stat(row,"РЕЙТИНГ",ui._fmt(guild.get("rating",1000)),"%d побед · %d поражений" % [guild.get("wins",0),guild.get("losses",0)])
	_guild_stat(row,"КАЗНА",ui._fmt(guild.get("treasury",0))+" зол.","Ваш взнос: "+ui._fmt(actor.get("guild_contrib",0)))
	var rank=str(actor.get("guild_rank","member"))
	_guild_stat(row,"ВАШЕ ЗВАНИЕ",Guild.rank_name(rank),str(RANK_INFO.get(rank,"")))
	ui._button(row,"Реестр",func():browse_mode=true;ui._render_center(),84,34,TEAL)
	ui._button(row,"Обновить",ui._render_center,100,34,TEAL)
	ui._button(row,"Выйти",func():_confirm_leave(),76,34,RED).disabled=not _available() or Timing.pending_record(guild)
	var xp_row=ui._h(v,8)
	var bar=ProgressBar.new();var level=int(guild.get("level",1))
	bar.max_value=maxi(1,int(Guild.xp_needed(level)));bar.value=guild.get("xp",0);bar.show_percentage=false;bar.custom_minimum_size.y=7;bar.size_flags_horizontal=Control.SIZE_EXPAND_FILL;bar.tooltip_text="Опыт до следующего уровня гильдии"
	xp_row.add_child(bar)
	ui._text(xp_row,"Опыт %s / %s" % [ui._fmt(guild.get("xp",0)),ui._fmt(bar.max_value)],13,MUTED)
	Timing.mount(ui,ui.center,guild)
	var tabs=ui._h(ui.center,5)
	var sections=[["members","Состав"],["recruit","Набор и заявки"],["raid","Боссы и рейды"],["war","Войны"],["treasury","Казна и трофеи"],["log","Хроника и отчёты"]]
	if Guild.has_method("career_snapshot"):
		var offers=_career_invitations(actor,guild)
		sections.insert(1,["career","Карьера" if offers.is_empty() else "Карьера · приглашения %d"%offers.size()])
	if Guild.has_method("upcoming_activities"):sections.insert(sections.size()-1,["calendar","Календарь"])
	for pair in sections:
		var button=ui._button(tabs,pair[1],func():section=pair[0];ui._render_center(),0,39)
		ui._nav_skin(button);button.toggle_mode=true;button.set_pressed_no_signal(section==pair[0]);button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	match section:
		"members":_render_members(guild,actor)
		"career":
			if Guild.has_method("career_snapshot"):_render_career(guild,actor)
			else:section="members";_render_members(guild,actor)
		"recruit":_render_recruit(guild,actor)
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
	var actor:Dictionary=ui._actor()
	var guild:Dictionary=Guild.get_guild(ui.game,public_guild_id) if not public_guild_id.is_empty() else Guild.guild_of(ui.game,actor)
	# Real presented state only. The previous wall-clock 5s bucket destroyed
	# live controls even while world time was paused and nothing had changed.
	var members:Array=[]
	for member in Guild.members(ui.game,str(guild.get("id",""))):
		var progress:Dictionary=member.get("tactics_experience",{})
		members.append([member.get("id",""),member.get("nick",""),member.get("guild_rank",""),member.get("level",1),member.get("online",false),ui._energy(member),Timing.busy(ui.game,str(member["id"])),member.get("rating",1000),hash(member.get("equipment",{})),member.get("guild_contrib",0),member.get("combat_formation","auto"),progress.get("xp",0),progress.get("battles",0)])
	var peers:Array=[]
	if public_guild_id.is_empty() and (guild.is_empty() or browse_mode or section in ["war","career"]):
		for rival in ui.game.guilds:
			var metrics:Array=[]
			if guild.is_empty() or browse_mode:
				for member in Guild.members(ui.game,str(rival.get("id",""))):
					metrics.append([member.get("id",""),member.get("nick",""),member.get("level",1),member.get("rating",1000),hash(member.get("equipment",{})),member.get("online",false)])
			elif section=="war" and mass_mode and int(rival.get("level",1))>=9:
				var ready:Dictionary=Guild.mass_ready(ui.game,str(rival.get("id","")),false)
				metrics=[ready.get("count",0),ready.get("ready",false)]
			peers.append([rival.get("id",""),rival.get("name",""),rival.get("leader_id",""),rival.get("level",0),rival.get("rating",1000),rival.get("mass_rating",1000),rival.get("wins",0),rival.get("open",false),rival.get("min_level",1),rival.get("recruit_target",0),hash(rival.get("members",[])),hash(rival.get("applications",[])),hash(rival.get("invitations",[])),Timing.pending_record(rival),rival.get("next_war_at",0),rival.get("next_mass_war_at",0),hash(metrics)])
	var own_display:Array=[guild.get("id",""),guild.get("name",""),guild.get("leader_id",""),guild.get("strategy",""),guild.get("level",0),guild.get("xp",0),guild.get("rating",1000),guild.get("treasury",0),guild.get("open",false),guild.get("min_level",1),guild.get("recruit_target",0),guild.get("loot_policy",""),guild.get("next_raid_at",0),guild.get("next_war_at",0),guild.get("next_mass_war_at",0),hash(guild.get("applications",[])),hash(guild.get("invitations",[])),hash(guild.get("bank",[])),hash(guild.get("log",[])),hash(guild.get("activity_plan",{})),hash(guild.get("members",[])),hash(guild.get("tactics_appointment",{}))]
	for key in ["last_raid","last_war","last_mass_war"]:
		own_display.append(hash(guild.get(key,{}).get("tactic_command",{})))
	# Cooldowns/calendar depend on actual game minutes, not elapsed wall time.
	var minute:int=int(ui.game.time_min) if section in ["raid","war","calendar","career"] and public_guild_id.is_empty() and not browse_mode else -1
	return str([own_display,Timing.group_signature(ui.game,guild),hash(members),hash(peers),minute,actor.get("gold",0),actor.get("level",1),actor.get("guild_rank",""),ui.game.activity_status().get("clock_error","")])

func _guild_stat(parent:Control,caption:String,value:String,tip:String)->void:
	var v=ui._v(parent,1)
	v.custom_minimum_size.x=125
	ui._text(v,caption,13,MUTED)
	var label=ui._text(v,value,18,GOLD)
	label.tooltip_text=tip
	label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS

func _catalog_rows_per_page()->int:
	return PAGE_SIZE-3 if bool(ui.chat_expanded) else PAGE_SIZE

func _table(parent:Control)->VBoxContainer:
	var panel=ui._panel(parent,Color("182129"),Color("3e474b"),0)
	return ui._v(panel,0)

func _table_row(parent:Control,index:int,header:bool=false,accent:Color=Color(0,0,0,0))->HBoxContainer:
	var card=PanelContainer.new()
	var bg=Color("283138") if header else (Color("202a32") if index%2==0 else Color("19242e"))
	if accent.a>0:bg=bg.lerp(accent,.08)
	var style=ui._flat_box(bg,accent if accent.a>0 else Color("3c4445"),7,2,true)
	style.border_width_bottom=1;style.border_width_left=3 if accent.a>0 else 0
	card.add_theme_stylebox_override("panel",style)
	card.custom_minimum_size.y=29 if header else 38
	parent.add_child(card)
	if row_material==null:
		var sh=Shader.new();sh.code="""shader_type canvas_item;
render_mode unshaded;
void fragment(){
 vec2 p=FRAGCOORD.xy;
 float grain=fract(sin(dot(p,vec2(12.9898,78.233)))*43758.5453);
 float bevel=(1.0-UV.y)*.035+smoothstep(.85,1.,UV.y)*.018;
 COLOR=vec4(.71,.81,.81,bevel+grain*.015);
}"""
		row_material=ShaderMaterial.new();row_material.shader=sh
	if not header:
		var fabric=ColorRect.new();fabric.mouse_filter=Control.MOUSE_FILTER_IGNORE;fabric.material=row_material;card.add_child(fabric)
	return ui._h(card,8)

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

func _is_leader(actor:Dictionary)->bool:
	return str(actor.get("guild_rank",""))=="leader"

func _is_manager(actor:Dictionary)->bool:
	return str(actor.get("guild_rank","")) in ["leader","officer"]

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
	ui._scene_banner("city","Братства Рубежа","%d гильдий · открытый набор в %d. Вступите в живое братство или основайте своё." % [all_guilds.size(),open_count],88)
	var controls=ui._panel(ui.center,PANEL,EDGE,5)
	var action_row=ui._h(controls,9)
	var own=Guild.guild_of(ui.game,actor)
	if not own.is_empty():
		ui._text(action_row,"Вы состоите в «%s» · сравнивайте составы, изучайте достижения."%own.get("name",""),17,IVORY).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._button(action_row,"Моя гильдия",func():browse_mode=false;public_guild_id="";ui._render_center(),155,34,GOLD)
	else:
		_render_catalog_join(action_row,actor,all_guilds)
	var filters=ui._h(ui.center,8)

	ui._text(filters,"Реестр гильдий",27,GOLD)
	var q=LineEdit.new();q.placeholder_text="Поиск: гильдия или глава";q.text=catalog_query;q.custom_minimum_size=Vector2(225,32);q.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	q.text_submitted.connect(func(value):catalog_query=value.strip_edges();catalog_page=0;ui._render_center())
	filters.add_child(q)
	ui._button(filters,"Найти",func():catalog_query=q.text.strip_edges();catalog_page=0;ui._render_center(),82,32,TEAL)
	if not catalog_query.is_empty():ui._button(filters,"Сброс",func():catalog_query="";catalog_page=0;ui._render_center(),76,32,MUTED)
	var admission=OptionButton.new()
	for text in ["Все гильдии","Открытые","Закрытые","Доступен набор","Мои заявки"]:admission.add_item(text)
	admission.select(catalog_filter);admission.custom_minimum_size.x=155
	admission.item_selected.connect(func(idx):catalog_filter=idx;catalog_page=0;ui._render_center());filters.add_child(admission)
	var sort=OptionButton.new()
	for text in ["По рейтингу","По уровню гильдии","По составу","По названию","По уровню главы","По среднему ГС","По среднему уровню","По среднему Elo"]:sort.add_item(text)
	sort.select(catalog_sort);sort.custom_minimum_size.x=210
	sort.item_selected.connect(func(idx):catalog_sort=idx;catalog_page=0;ui._render_center());filters.add_child(sort)
	ui._button(filters,"Обновить",ui._render_center,104,32)
	var guilds:Array=[]
	for g in all_guilds:
		var leader=ui._find_actor(str(g.get("leader_id","")))
		if not catalog_query.is_empty() and not (str(g.get("name",""))+" "+str(leader.get("nick",""))).to_lower().contains(catalog_query.to_lower()):continue
		var pending=_pending_application(g,actor)
		var eligible=_can_apply(g,actor)
		if catalog_filter==1 and not bool(g.get("open",false)):continue
		if catalog_filter==2 and bool(g.get("open",false)):continue
		if catalog_filter==3 and not eligible:continue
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
	_catalog_columns(header,["#","БРАТСТВО","ГЛАВА","ГЛАВА · УР./ГС","УР.","СОСТАВ","РЕЙТИНГ","СОСТАВ · УР./ГС","СР. ELO","НАБОР","ДЕЙСТВИЕ"],true)
	for idx in range(catalog_page*page_size,mini(guilds.size(),(catalog_page+1)*page_size)):
		var g=guilds[idx];var id=str(g.get("id",""))
		var leader=ui._find_actor(str(g.get("leader_id","")))
		var metrics:Dictionary=snapshots[id]
		var rank=int(order.get(id,idx+1))
		var accent=GOLD if rank==1 else (Color("c2d2db") if rank==2 else (Color("cca77e") if rank==3 else Color(0,0,0,0)))
		var row=_table_row(table,idx,false,accent)
		row.set_meta("guild_directory_row",id)
		if rank<=3:_chip(row,str(rank),43,accent)
		else:_column(row,str(rank),43,15,MUTED,false,true)
		var emblem=ui._h(row,7);emblem.custom_minimum_size.x=230;emblem.size_flags_horizontal=Control.SIZE_EXPAND_FILL;emblem.size_flags_stretch_ratio=1.6
		ui._texture(emblem,Heraldry.crest(id),32,32)
		var profile=ui._button(emblem,str(g.get("name","Гильдия")),func():_open_public(id),0,30,IVORY)
		profile.flat=true;profile.size_flags_horizontal=Control.SIZE_EXPAND_FILL;profile.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		profile.tooltip_text="Открыть публичный профиль «%s»"%g.get("name","");profile.set_meta("guild_profile_id",id)
		var leader_cell=ui._h(row,5);leader_cell.custom_minimum_size.x=155;leader_cell.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if not leader.is_empty():ui._portrait(leader_cell,leader,27)
		var leader_button=ui._button(leader_cell,str(leader.get("nick","?")),func():ui._profile(str(g.get("leader_id",""))),0,29,ui._class_color(str(leader.get("class_id","warrior"))))
		leader_button.flat=true;leader_button.size_flags_horizontal=Control.SIZE_EXPAND_FILL;leader_button.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;leader_button.tooltip_text=str(leader.get("nick","?"))+" · "+ui._class(leader)
		_chip(row,"%d / %s"%[metrics.leader_level,ui._fmt(metrics.leader_gs)],127,Color("a7c7e4"))
		_chip(row,str(g.get("level",1)),47,Color("c4d6e6"))
		_column(row,"%d/%d" % [metrics.count,Guild.capacity(g)],78,16,IVORY,false,true)
		_chip(row,ui._fmt(g.get("rating",1000)),90,GOLD)
		_column(row,"%.1f / %s"%[metrics.avg_level,ui._fmt(metrics.avg_gs)],142,15,TEAL,false,true)
		_column(row,ui._fmt(metrics.avg_rating),86,15,IVORY,false,true)
		var pending=_pending_application(g,actor)
		var room=g.get("members",[]).size()<mini(Guild.capacity(g),maxi(3,int(g.get("recruit_target",Guild.capacity(g)))))
		var eligible=_can_apply(g,actor)
		var status="Заявка" if pending else ("Мест нет" if not room else ("Ур. %d+"%g.get("min_level",1) if int(actor.get("level",1))<int(g.get("min_level",1)) else ("Открытый" if bool(g.get("open",false)) else "По заявке")))
		if str(actor.get("guild_id",""))==id:status="Ваше братство"
		var status_label=_column(row,status,128,15,GREEN if eligible and g.get("open",false) else MUTED,false,true)
		status_label.tooltip_text=status+" · цель набора %d" % g.get("recruit_target",Guild.capacity(g))
		if not own.is_empty():
			ui._button(row,"Открыть",func():_open_public(id),136,30,TEAL)
		else:
			var btn=ui._button(row,"Ожидание" if pending else ("Вступить" if g.get("open",false) else "Подать заявку"),func():section="members";member_page=0;ui._action("guild_apply",[id]),136,30,GREEN)
			btn.disabled=not eligible or not _available();btn.tooltip_text=status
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
	_column(action_row,"│",18,16,Color("7d7568"),false,true)
	if invited.is_empty():
		_column(action_row,"Приглашений нет",220,16,MUTED,true,true)
	else:
		var list=OptionButton.new();list.custom_minimum_size.x=210;list.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		for g in invited:list.add_item(str(g.get("name","Гильдия")))
		action_row.add_child(list)
		var accept=ui._button(action_row,"Принять приглашение · %d"%invited.size(),func():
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

func _can_apply(g:Dictionary,actor:Dictionary)->bool:
	var room=g.get("members",[]).size()<mini(Guild.capacity(g),maxi(3,int(g.get("recruit_target",Guild.capacity(g)))))
	return Guild.guild_of(ui.game,actor).is_empty() and room and int(actor.get("level",1))>=int(g.get("min_level",1)) and not _pending_application(g,actor)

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

func _command_role(parent:Control,actor:Dictionary)->void:
	if not _delegation_ready(actor):delegation_mode=false;delegation_identity=""
	command_ui.mount_role(parent,actor,_available())

func _delegated_preview(kind:String,target:Variant,members:Array)->void:
	command_ui.show_plan(kind,target,members,bool(ui.manual_mode))

func _delegation_key(actor:Dictionary)->String:
	var g:Dictionary=Guild.guild_of(ui.game,actor);var active:Dictionary=Guild.tactics_status(ui.game,actor).get("active",{})
	if g.is_empty() or active.is_empty() or not _is_leader(actor):return ""
	return str([g["id"],active["npc_id"],active["revision"]])

func _delegation_ready(actor:Dictionary)->bool:
	return not _delegation_key(actor).is_empty()

func _render_delegation_toggle(parent:Control,actor:Dictionary)->void:
	if not _delegation_ready(actor):
		delegation_mode=false;delegation_identity="";return
	var active:Dictionary=Guild.tactics_status(ui.game,actor)["active"]
	var key:String=_delegation_key(actor)
	if delegation_identity!=key:delegation_mode=false;delegation_identity=key
	var commander:Dictionary=ui._find_actor(str(active["npc_id"]))
	var toggle=CheckButton.new();toggle.text="План NPC · "+str(commander.get("nick","Командир"));toggle.add_theme_font_size_override("font_size",16);toggle.set_pressed_no_signal(delegation_mode);toggle.tooltip_text="Передать решения NPC-командиру только после добровольного подтверждения точного состава. Без переключателя действует обычный бой.";toggle.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;toggle.set_meta("tactics_delegation_toggle",true)
	toggle.disabled=not _available() or not str(ui.game.activity_status().get("clock_error","")).is_empty();toggle.toggled.connect(func(on):delegation_mode=on;ui._render_center(true));parent.add_child(toggle)

func _dispatch_battle(kind:String,target:Variant,members:Array)->void:
	if delegation_mode:
		if not _delegation_ready(ui._actor()) or _delegation_key(ui._actor())!=delegation_identity:ui._show_notice("Назначение изменилось. Обновите командование.");return
		_delegated_preview(kind,target,members)
	else:ui._battle_action(kind,[target,members])

func _render_members(guild:Dictionary,actor:Dictionary)->void:
	_command_role(ui.center,actor)
	var tools=ui._h(ui.center,7)
	ui._text(tools,"Состав братства",24,GOLD)
	var q=LineEdit.new();q.placeholder_text="Поиск участника";q.text=member_query;q.custom_minimum_size=Vector2(210,32);q.size_flags_horizontal=Control.SIZE_EXPAND_FILL;tools.add_child(q)
	q.text_submitted.connect(func(value):member_query=value.strip_edges();member_page=0;ui._render_center())
	ui._button(tools,"Найти",func():member_query=q.text.strip_edges();member_page=0;ui._render_center(),82,32,TEAL)
	if not member_query.is_empty():ui._button(tools,"Сброс",func():member_query="";member_page=0;ui._render_center(),72,32)
	var filter=OptionButton.new()
	for name in ["Все участники","В сети","Не в сети","Глава и офицеры","Ветераны","Новички"]:filter.add_item(name)
	var member_classes=ui._available_classes()
	for cls in member_classes:filter.add_item(_class_filter_label(cls))
	member_filter=clampi(member_filter,0,filter.item_count-1)
	filter.select(member_filter);filter.custom_minimum_size.x=168;filter.item_selected.connect(func(idx):member_filter=idx;member_page=0;ui._render_center());tools.add_child(filter)
	var sort=OptionButton.new()
	for name in ["По званию","По мощи","По уровню","По взносу","По нику"]:sort.add_item(name)
	sort.select(member_sort);sort.custom_minimum_size.x=140;sort.item_selected.connect(func(idx):member_sort=idx;member_page=0;ui._render_center());tools.add_child(sort)
	ui._button(tools,"Обязанности",func():_show_roles(),132,32,GOLD)
	var all_members=Guild.members(ui.game,str(guild.get("id","")))
	var members:Array=[]
	for a in all_members:
		var id=str(a.get("id",""));var rank=str(a.get("guild_rank","member"));var online=bool(a.get("online",id=="player"))
		if not member_query.is_empty() and not (str(a.get("nick",""))+" "+ui._class(a)+" "+Guild.rank_name(rank)).to_lower().contains(member_query.to_lower()):continue
		if member_filter==1 and not online or member_filter==2 and online:continue
		if member_filter==3 and rank not in ["leader","officer"] or member_filter==4 and rank!="veteran" or member_filter==5 and rank!="recruit":continue
		if member_filter>=6 and str(a.get("class_id",""))!=member_classes[member_filter-6]:continue
		members.append(a)
	members.sort_custom(func(a,b):
		match member_sort:
			0:
				if str(a.get("guild_rank","member"))!=str(b.get("guild_rank","member")):return Guild.RANKS.find(str(a.get("guild_rank","member")))<Guild.RANKS.find(str(b.get("guild_rank","member")))
			1:
				if ui._stat_power(a)!=ui._stat_power(b):return ui._stat_power(a)>ui._stat_power(b)
			2:
				if int(a.get("level",1))!=int(b.get("level",1)):return int(a.get("level",1))>int(b.get("level",1))
			3:
				if int(a.get("guild_contrib",0))!=int(b.get("guild_contrib",0)):return int(a.get("guild_contrib",0))>int(b.get("guild_contrib",0))
		return str(a.get("nick","")).nocasecmp_to(str(b.get("nick","")))<0)
	var limit=MEMBER_PAGE_SIZE-3 if ui.chat_expanded else MEMBER_PAGE_SIZE
	var pages=maxi(1,ceili(float(members.size())/float(limit)));member_page=clampi(member_page,0,pages-1)
	var online_total=all_members.filter(func(a):return bool(a.get("online",str(a.get("id",""))=="player"))).size()
	ui._text(ui.center,"%d в сети / %d участников · %d мест свободно" % [online_total,all_members.size(),maxi(0,Guild.capacity(guild)-all_members.size())],15,TEAL)
	var table=_table(ui.center);var header=_table_row(table,0,true)
	_column(header,"ГЕРОЙ",226,13,MUTED,true,false,1.5)
	for pair in [["КЛАСС",105],["ЗВАНИЕ",106],["СВЯЗЬ",91],["УР.",57],["ГС",86],["МОЩЬ",112],["ЭНЕРГИЯ",88],["ВЗНОС",96]]:_column(header,pair[0],pair[1],13,MUTED,false,true)
	_column(header,"УПРАВЛЕНИЕ",365,13,MUTED,false,true)
	for idx in range(member_page*limit,mini(members.size(),(member_page+1)*limit)):
		var a=members[idx]
		var id=str(a.get("id",""));var rank=str(a.get("guild_rank","member"));var online=bool(a.get("online",id=="player"))
		var row=_table_row(table,idx)
		row.set_meta("guild_member_row",id)
		var who=ui._h(row,6);who.custom_minimum_size.x=226;who.size_flags_horizontal=Control.SIZE_EXPAND_FILL;who.size_flags_stretch_ratio=1.5
		ui._portrait(who,a,30)
		_column(who,str(a.get("nick","?"))+(" · вы" if id==str(actor.get("id","")) else ""),175,17,ui._nick_color(a),true)
		_column(row,ui._class(a),105,15,ui._class_color(str(a.get("class_id","warrior"))),false,true)
		var rank_label=_column(row,Guild.rank_name(rank),106,15,RANK_COLOR.get(rank,MUTED),false,true);rank_label.tooltip_text=str(RANK_INFO.get(rank,""))
		var job=Timing.actor_job(ui.game,id)
		var connection=_column(row,"Занят" if online and not job.is_empty() else ("В сети" if online else "Офлайн"),91,15,GOLD if not job.is_empty() else (GREEN if online else MUTED),false,true)
		if not job.is_empty():connection.tooltip_text=("В сети" if online else "Офлайн")+" · "+Timing.job_caption(job,int(ui.game.time_scale)==0)
		_column(row,str(a.get("level",1)),57,16,IVORY,false,true)
		_column(row,ui._fmt(ui._gear_score(a)),86,15,TEAL,false,true)
		_column(row,ui._fmt(ui._stat_power(a)),112,16,GOLD,false,true)
		var energy=ui._energy(a)
		_column(row,str(energy),88,15,GREEN if energy>=50 else (GOLD if energy>=20 else RED),false,true)
		_column(row,ui._fmt(a.get("guild_contrib",0)),96,15,IVORY,false,true)
		var actions=ui._h(row,5);actions.custom_minimum_size.x=365
		ui._button(actions,"Профиль",func():ui._profile(id),80,29)
		if _is_leader(actor) and id!=str(actor.get("id","")):
			var option=OptionButton.new();var ranks=["recruit","member","veteran","officer"]
			for r in ranks:option.add_item(Guild.rank_name(r))
			option.select(maxi(0,ranks.find(rank)));option.custom_minimum_size=Vector2(112,29);actions.add_child(option)
			var assign=ui._button(actions,"Ранг",func():ui._action("guild_set_rank",[id,ranks[option.selected]]),72,29,TEAL);assign.disabled=not _available();assign.tooltip_text="Назначить выбранное звание"
		else:_space(actions,189)
		if ui.game.has_method("guild_kick") and id!=str(actor.get("id","")) and rank!="leader" and (_is_leader(actor) or (str(actor.get("guild_rank",""))=="officer" and rank in ["recruit","member"])):
			var kick=ui._button(actions,"Исключить",func():_confirm_kick(id,str(a.get("nick","?"))),98,29,RED);kick.disabled=not _available()
		else:_space(actions,98)
	if members.is_empty():_column(_table_row(table,0),"По этому фильтру участников нет.",0,17,MUTED,true)
	_pager(ui.center,member_page,pages,members.size(),limit,func(page):member_page=page;ui._render_center())

func _show_roles()->void:
	var dialogue=AcceptDialog.new()
	dialogue.title="Звания и обязанности"
	dialogue.ok_button_text="Понятно"
	var body=VBoxContainer.new();body.add_theme_constant_override("separation",8);dialogue.add_child(body)
	for rank in ["leader","officer","veteran","member","recruit"]:
		ui._text(body,Guild.rank_name(rank),18,RANK_COLOR[rank])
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
		accept.disabled=not eligible or _is_leader(actor) or not _available() or ui._manual_active()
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
	for pair in [["ВРЕМЯ МИРА",180],["СОБЫТИЕ",320],["СТАТУС",210],["ГОТОВЫ",120],["УЧАСТИЕ",155]]:
		_column(header,pair[0],pair[1],13,MUTED,pair[0]=="СОБЫТИЕ",pair[0]!="СОБЫТИЕ")
	for i in range(activities.size()):
		var activity=activities[i]
		if not activity is Dictionary:continue
		var row=_table_row(table,i)
		_column(row,ui._time_string(float(activity.get("calendar_min",ui._display_time()))),180,16,IVORY,false,true)
		var event=ui._v(row,2);event.custom_minimum_size.x=320;event.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(event,str(activity.get("title","Гильдейское событие")),18,GOLD,true)
		var details=str(activity.get("detail",""))
		if not details.is_empty():ui._text(event,details,15,MUTED,true)
		var planned=str(activity.get("state",""))=="planned"
		var status=_column(row,"Запланировано" if planned else "Доступно не раньше",210,15,GREEN if planned else MUTED,false,true)
		status.tooltip_text="Подтверждённое игровое окно" if planned else "Только окончание перезарядки, точное время события не обещано"
		_column(row,"%d/%d" % [activity.get("ready",0),activity.get("required",0)],120,16,TEAL,false,true)
		var reserved=bool(activity.get("reserved",false))
		if bool(activity.get("can_reserve",false)) and ui.game.has_method("guild_set_attendance"):
			var plan_id=str(activity.get("id",""))
			var button=ui._button(row,"Снять участие" if reserved else "Участвовать",func():ui._action("guild_set_attendance",[plan_id,not reserved]),155,32,TEAL if reserved else GREEN)
			button.disabled=not _available() or ui._manual_active()
			button.tooltip_text="Добровольная отметка участия; пропуск не штрафуется."
		else:
			_column(row,"Участие отмечено" if reserved else ("Добровольно" if bool(activity.get("optional",false)) else "—"),155,15,MUTED,false,true)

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
		ui._text(ui.center,"Принимать новых членов могут глава и офицеры. Ваша текущая роль: "+Guild.rank_name(str(actor.get("guild_rank","member"))),17,MUTED,true)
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
	var list_panel=ui._panel(split,PANEL,EDGE,7);list_panel.custom_minimum_size.x=565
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
		var btn=ui._button(row,"Выбран" if selected else "Выбрать",func():selected_raid=int(data.get("id",0));selected_members.clear();ui._render_center(),104,33);btn.toggle_mode=true;btn.set_pressed_no_signal(selected)
	var detail_panel=ui._panel(split,Color("1b2933"),EDGE,8);detail_panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var detail=ui._v(detail_panel,6)
	var headline=ui._h(detail,7)
	ui._text(headline,str(raid.get("boss_name","Босс рейда")),26,GOLD,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var remaining=maxi(0,ceili(float(guild.get("next_raid_at",0))-float(ui.game.time_min)))
	ui._text(headline,("Гильдия занята" if Timing.pending_record(guild) else ("Готов к рейду" if remaining==0 else "Перезарядка · %d мин."%remaining)),16,GREEN if remaining==0 and not Timing.pending_record(guild) else GOLD)
	ui._text(detail,str(raid.get("description","")),16,IVORY,true)
	if not str(raid.get("trait_description","")).is_empty():ui._text(detail,"Механики: "+str(raid.get("trait_description","")),15,TEAL,true)
	var rewards=ui._h(detail,10)
	for pair in [["НАГРАДА",ui._fmt(raid.get("gold",0))+" зол. · "+ui._fmt(raid.get("xp",0))+" XP"],["КАЗНА",ui._fmt(raid.get("treasury",0))+" зол."],["ТРОФЕИ",str(raid.get("loot_count",0))+" предмета"],["ЭНЕРГИЯ",str(raid.get("energy",20))]]:
		_guild_stat(rewards,pair[0],pair[1],"Реальная награда за победу")
	ui._line(detail)
	var members=Guild.members(ui.game,str(guild.get("id","")))
	var eligible:Array=[]
	for a in members:
		var id=str(a.get("id",""))
		var able=Guild._available(ui.game,a,int(raid.get("min_level",1)),int(raid.get("energy",20)),true)
		if able:eligible.append(id)
		else:selected_members.erase(id)
	var actor_ready=str(actor.get("id","")) in eligible
	if _is_manager(actor):
		var roster_head=ui._h(detail,8)
		ui._text(roster_head,"Готовые · %d / %d" % [eligible.size(),members.size()],21,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var filter=CheckButton.new();filter.text="Только готовые";filter.button_pressed=raid_ready_only;filter.toggled.connect(func(on):raid_ready_only=on;ui._render_center(true));roster_head.add_child(filter)
		ui._button(roster_head,"Автоподбор",func():selected_members.clear();ui._render_center(true),120,30,TEAL)
		ui._text(detail,"Выберите до %d союзников (+ вы) или оставьте список пустым для автоматического подбора." % (int(raid.get("max_members",5))-1),15,MUTED,true)
		var grid=GridContainer.new();grid.columns=3;grid.add_theme_constant_override("h_separation",5);grid.add_theme_constant_override("v_separation",3);detail.add_child(grid)
		for a in members:
			var id=str(a.get("id",""));var able=id in eligible
			if id==str(actor.get("id","")) or raid_ready_only and not able:continue
			var check=CheckButton.new();check.text="%s · %d эн." % [a.get("nick","?"),ui._energy(a)];check.add_theme_font_size_override("font_size",15);check.set_pressed_no_signal(id in selected_members);check.disabled=not able;check.tooltip_text="Ур. %d · %s · %s" % [a.get("level",1),ui._class(a),"Готов" if able else "Не готов"]
			check.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;check.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			check.toggled.connect(func(on):
				if on and selected_members.size()<int(raid.get("max_members",5))-1:selected_members.append(id)
				elif on:check.set_pressed_no_signal(false);ui._show_notice("Отряд уже полон.")
				else:selected_members.erase(id))
			grid.add_child(check)
		_render_delegation_toggle(detail,actor)
		var run=ui._button(detail,"Запросить план командира" if delegation_mode else ("Начать ручной рейд" if ui.manual_mode else "Собрать отряд и начать рейд"),func():_dispatch_battle("guild_raid",selected_raid,selected_members.duplicate()),0,45,GREEN)
		run.set_meta("tactics_plan_dispatch","guild_raid")
		run.disabled=not _available() or Timing.pending_record(guild) or remaining>0 or not actor_ready or eligible.size()<int(raid.get("min_members",2)) or int(guild.get("level",1))<int(raid.get("min_guild_level",1))
		if run.disabled:run.tooltip_text="Не все требования готовы: уровень гильдии, энергия, уровень участников и срок перезарядки."
	else:ui._text(detail,"Созвать рейд могут глава или офицеры. Вы сможете участвовать, когда вас включат в отряд.",17,MUTED,true)
	_render_result(guild.get("last_raid",{}),"Последний рейд")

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
	ui._text(summary,"Гильдия занята" if Timing.pending_record(guild) else ("Готов к войне" if remaining==0 else "Перезарядка · %d мин."%remaining),16,GREEN if remaining==0 and not Timing.pending_record(guild) else GOLD)
	if _is_manager(actor):
		var team_card=ui._panel(ui.center,PANEL,EDGE,5)
		var team_col=ui._v(team_card,4)
		var team_head=ui._h(team_col,6)
		ui._text(team_head,"Выберите до 4 союзников (+ вы) или используйте автоподбор.",15,MUTED,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._button(team_head,"Автоподбор",func():selected_war_members.clear();ui._render_center(true),120,30,TEAL)
		_render_delegation_toggle(team_col,actor)
		var team=GridContainer.new();team.columns=5;team.add_theme_constant_override("h_separation",6);team.add_theme_constant_override("v_separation",3);team_col.add_child(team)
		for a in Guild.members(ui.game,str(guild.get("id",""))):
			var member_id=str(a.get("id",""))
			if member_id==str(actor.get("id","")):continue
			var able=Guild._available(ui.game,a,1,15,true)
			if not able:selected_war_members.erase(member_id)
			var check=CheckButton.new();check.text="%s · %d эн." % [a.get("nick","?"),ui._energy(a)];check.add_theme_font_size_override("font_size",15);check.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;check.size_flags_horizontal=Control.SIZE_EXPAND_FILL;check.set_pressed_no_signal(member_id in selected_war_members);check.disabled=not able;team.add_child(check)
			check.toggled.connect(func(on):
				if on and selected_war_members.size()<4:selected_war_members.append(member_id)
				elif on:check.set_pressed_no_signal(false);ui._show_notice("Отряд уже полон.")
				else:selected_war_members.erase(member_id))
	else:ui._text(ui.center,"Объявлять войны могут глава и офицеры. Участники помогают в битвах.",16,MUTED,true)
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
		var rival=rivals[i];var id=str(rival.get("id",""));var row=_table_row(table,i)
		ui._texture(row,ui.Art.icon("amulet","rare",56) if ui.Art!=null else null,30,30)
		_column(row,str(rival.get("name","Братство")),270,17,IVORY,true)
		_column(row,"Ур. %d"%rival.get("level",1),110,15,MUTED,false,true)
		_column(row,"%d участников"%rival.get("members",[]).size(),145,15,IVORY,false,true)
		_column(row,"Elo "+ui._fmt(rival.get("rating",1000)),130,16,GOLD,false,true)
		_column(row,"Побед %d"%rival.get("wins",0),120,15,MUTED,false,true)
		var cooldown=maxi(0,ceili(float(rival.get("next_war_at",0))-float(ui.game.time_min)))
		_column(row,"Занята" if Timing.pending_record(rival) else ("Готов" if cooldown==0 else "Через %d мин."%cooldown),140,15,GREEN if cooldown==0 and not Timing.pending_record(rival) else MUTED,false,true)
		if _is_manager(actor):
			var attack=ui._button(row,"План командира" if delegation_mode else ("Ручная война" if ui.manual_mode else "Объявить войну"),func():_dispatch_battle("guild_war",id,selected_war_members.duplicate()),172,32,RED)
			attack.set_meta("tactics_plan_dispatch","guild_war");attack.set_meta("tactics_target_id",id)
			attack.disabled=Timing.pending_record(guild) or Timing.pending_record(rival) or remaining>0 or not _available() or ui._energy(actor)<15 or cooldown>0
	if rivals.is_empty():_column(_table_row(table,0),"Нет соперников по этому запросу.",0,16,MUTED,true)
	_pager(ui.center,war_page,pages,rivals.size(),limit,func(page):war_page=page;ui._render_center())
	_render_result(guild.get("last_war",{}),"Последняя война")

func _mass_ready(guild:Dictionary,allow_player:bool)->Array:
	var roster:Array=[]
	for member in Guild.members(ui.game,str(guild.get("id",""))):
		if Guild._available(ui.game,member,20,25,allow_player):roster.append(member)
	return roster

func _render_mass_war(guild:Dictionary,actor:Dictionary)->void:
	var own=_mass_ready(guild,true)
	var remaining=maxi(0,ceili(float(guild.get("next_mass_war_at",0))-float(ui.game.time_min)))
	var actor_ready=Guild._available(ui.game,actor,20,25,true)
	var own_status=Guild.mass_ready(ui.game,str(guild.get("id","")),true)
	var qualified=bool(own_status.get("ready",false)) and actor_ready
	var summary=ui._panel(ui.center,Color("193948"),Color("4caec3"),10);var v=ui._v(summary,5)
	ui._text(v,"ВЕЛИКАЯ ВОЙНА · 30 : 30",29,GOLD)
	ui._text(v,"Массовый рейтинг %s · победы %d · поражения %d" % [ui._fmt(guild.get("mass_rating",1000)),guild.get("mass_wins",0),guild.get("mass_losses",0)],20,IVORY)
	ui._text(v,"Требования: гильдия уровня 9+, герой уровня 20+, на каждой стороне 30 реальных онлайн-бойцов с 25 энергией. Интервал между войнами 6 игровых часов.",16,MUTED,true)
	ui._text(v,"Гильдия %d/9 · готовых бойцов %d/30 · ваша энергия %d/25" % [guild.get("level",1),own.size(),ui._energy(actor)],22,GREEN if qualified else RED,true)
	if remaining>0:ui._text(v,"Перезарядка: %d игровых мин." % remaining,16,GOLD)
	if not _is_manager(actor):ui._text(v,"Массовую войну объявляет глава или офицер.",17,MUTED)
	if _is_manager(actor):
		var controls=ui._h(v,6)
		ui._text(controls,"Состав: автоматический подбор" if mass_members.is_empty() else "Выбрано %d/29 союзников + вы" % mass_members.size(),18,IVORY).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._button(controls,"Автоподбор",func():mass_members.clear();ui._render_center(true),130,37,GREEN)
		_render_delegation_toggle(v,actor)
		var grid=GridContainer.new();grid.columns=5;grid.add_theme_constant_override("h_separation",6);grid.add_theme_constant_override("v_separation",4);v.add_child(grid)
		var ready_ids=own.map(func(a):return str(a.get("id","")))
		for member_id in mass_members.duplicate():
			if member_id not in ready_ids:mass_members.erase(member_id)
		for a in Guild.members(ui.game,str(guild.get("id",""))):
			var id=str(a.get("id",""))
			if id==str(actor.get("id","")):continue
			var able=id in ready_ids
			var check=CheckButton.new();check.text="%s · %d" % [a.get("nick","?"),a.get("level",1)];check.add_theme_font_size_override("font_size",14);check.set_pressed_no_signal(id in mass_members);check.disabled=not able;check.tooltip_text="Уровень %d · энергия %d · %s" % [a.get("level",1),ui._energy(a),"готов" if able else "не готов"];grid.add_child(check)
			check.toggled.connect(func(on):
				if on and mass_members.size()<29:mass_members.append(id)
				elif not on:mass_members.erase(id)
				ui._render_center(true)
			)
		ui._text(v,"Пустой список использует существующий алгоритм подбора. В ручной состав требуется ровно 29 готовых союзников.",15,MUTED,true)
	var rivals:Array=[]
	for rival in ui.game.guilds:
		if str(rival.get("id",""))==str(guild.get("id","")):continue
		if int(rival.get("level",1))<9:continue
		var status=Guild.mass_ready(ui.game,str(rival.get("id","")),false)
		rivals.append({"guild":rival,"ready":int(status.get("count",0)),"can_attack":bool(status.get("ready",false))})
	rivals.sort_custom(func(a,b):
		if int(a.ready)!=int(b.ready):return int(a.ready)>int(b.ready)
		return int(a.guild.get("mass_rating",1000))>int(b.guild.get("mass_rating",1000))
	)
	if rivals.is_empty():ui._text(ui.center,"Пока нет других гильдий уровня 9. Участники развивают реальные братства, противники появятся по мере их роста.",18,MUTED,true)
	else:
		var pages=maxi(1,ceili(float(rivals.size())/MASS_PAGE));mass_page=clampi(mass_page,0,pages-1)
		var h=ui._h(ui.center,6)
		var prev=ui._button(h,"‹",func():mass_page-=1;ui._render_center(),50,37);prev.disabled=mass_page==0
		ui._text(h,"Соперники · %d/%d · %d гильдий" % [mass_page+1,pages,rivals.size()],19,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var next=ui._button(h,"›",func():mass_page+=1;ui._render_center(),50,37);next.disabled=mass_page+1>=pages
		for entry in rivals.slice(mass_page*MASS_PAGE,mini((mass_page+1)*MASS_PAGE,rivals.size())):
			var rival=entry.guild;var id=str(rival.get("id",""));var ready=int(entry.ready)
			var card=ui._panel(ui.center,PANEL,EDGE,7);var row=ui._h(card,7)
			var col=ui._v(row,2);col.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			ui._text(col,str(rival.get("name","Гильдия")),22,GOLD)
			ui._text(col,"Уровень %d · участники %d · готовы %d/30 · рейтинг %d" % [rival.get("level",1),rival.get("members",[]).size(),ready,rival.get("mass_rating",1000)],16,GREEN if ready>=30 else MUTED,true)
			var rival_cooldown=maxi(0,ceili(float(rival.get("next_mass_war_at",0))-float(ui.game.time_min)))
			if rival_cooldown>0:ui._text(col,"Перезарядка соперника: %d мин." % rival_cooldown,14,MUTED)
			if _is_manager(actor):
				var start=ui._button(row,"План командира" if delegation_mode else ("Ручная война" if ui.manual_mode else "Война 30×30"),func():_dispatch_battle("guild_mass_war",id,mass_members.duplicate()),190,45,RED)
				start.set_meta("tactics_plan_dispatch","guild_mass_war");start.set_meta("tactics_target_id",id)
				start.disabled=Timing.pending_record(guild) or Timing.pending_record(rival) or not qualified or not entry.get("can_attack",false) or ready<30 or remaining>0 or rival_cooldown>0 or not _available() or (not mass_members.is_empty() and mass_members.size()!=29)
	_render_result(guild.get("last_mass_war",{}),"Последняя массовая война")

func _render_treasury(guild:Dictionary,actor:Dictionary)->void:
	ui._heading(ui.center,"Казна и банк трофеев","Только реальные взносы, заработанное золото и трофеи совместных боёв.")
	var audit:Dictionary={}
	if Guild.has_method("treasury_snapshot"):audit=Guild.treasury_snapshot(ui.game,str(guild.get("id","")),actor)
	if not audit.is_empty():
		var tabs=ui._h(ui.center,7)
		for pair in [["bank","Казна и трофеи"],["ledger","Журнал операций"]]:
			var button=ui._button(tabs,pair[1],func():treasury_view=pair[0];ui._render_center(),0,35)
			ui._nav_skin(button);button.toggle_mode=true;button.set_pressed_no_signal(treasury_view==pair[0]);button.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if treasury_view=="ledger":_render_treasury_ledger(audit);return
	var funds=ui._panel(ui.center,PANEL,EDGE,6);var v=ui._v(funds,5)
	var row=ui._h(v,12)
	_guild_stat(row,"КАЗНА ГИЛЬДИИ",ui._fmt(guild.get("treasury",0))+" зол.","Реальные накопления гильдии")
	_guild_stat(row,"ВАШ КОШЕЛЁК",ui._fmt(actor.get("gold",0))+" зол.","Личные средства")
	_guild_stat(row,"ЛИЧНЫЙ ВЗНОС",ui._fmt(actor.get("guild_contrib",0)),"Вклад в развитие братства")
	var spacer=ui._spacer(row,0,1);spacer.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var amount=SpinBox.new();amount.min_value=1;amount.max_value=maxi(1,int(actor.get("gold",0)));amount.value=mini(100,amount.max_value);amount.custom_minimum_size=Vector2(120,33);row.add_child(amount)
	var contribute=ui._button(row,"Внести в казну",func():ui._action("guild_contribute",[int(amount.value)]),152,35,GREEN);contribute.disabled=actor.get("gold",0)<=0 or not _available()
	var members=Guild.members(ui.game,str(guild.get("id","")))
	if _is_leader(actor) and not members.is_empty():
		ui._line(v)
		var admin=ui._h(v,7);ui._text(admin,"Выдать золото",18,GOLD)
		var target=OptionButton.new();target.custom_minimum_size.x=195
		for a in members:target.add_item(str(a.get("nick","?")))
		admin.add_child(target)
		var gold=SpinBox.new();gold.min_value=1;gold.max_value=maxi(1,int(guild.get("treasury",0)));gold.value=mini(100,gold.max_value);gold.custom_minimum_size.x=105;admin.add_child(gold)
		var grant=ui._button(admin,"Выдать",func():ui._action("guild_grant_treasury",[str(members[target.selected].get("id","")),int(gold.value)]),100,34);grant.disabled=guild.get("treasury",0)<=0 or not _available()
		var gap=ui._spacer(admin,0,0);gap.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if ui.game.has_method("guild_invest"):
			ui._text(admin,"Развитие братства",18,GOLD)
			var investment=SpinBox.new();investment.min_value=100;investment.max_value=maxi(100,mini(5000,int(guild.get("treasury",0))));investment.value=100;investment.custom_minimum_size.x=105;admin.add_child(investment)
			var invest=ui._button(admin,"Вложить в опыт",func():ui._action("guild_invest",[int(investment.value)]),146,34,GREEN);invest.disabled=guild.get("treasury",0)<100 or int(guild.get("level",1))>=20 or not _available();invest.tooltip_text="Безвозвратное вложение 100–5000 золота из казны. Каждые 8 золота дают 1 XP гильдии."
	if Guild.has_method("loot_policy_name"):
		var policy_row=ui._h(ui.center,8)
		ui._text(policy_row,"Правило трофеев",18,GOLD)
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
	var title=ui._h(ui.center,8)
	ui._text(title,"Банк добычи · %d предметов"%bank.size(),23,GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	if not _is_leader(actor):ui._text(title,"Выдачи разрешены только главе",15,MUTED)
	var table=_table(ui.center)
	if bank.is_empty():_column(_table_row(table,0),"Банк пуст. Рейды и гильдейские победы принесут настоящую добычу.",0,17,MUTED,true)
	else:
		var head=_table_row(table,0,true)
		_column(head,"ТРОФЕЙ",350,13,MUTED,true)
		_column(head,"УРОВЕНЬ",110,13,MUTED,false,true)
		_column(head,"РЕДКОСТЬ",170,13,MUTED,false,true)
		_column(head,"ГС",115,13,MUTED,false,true)
		if Guild.has_method("loot_candidates"):_column(head,"ОБСУЖДЕНИЕ",135,13,MUTED,false,true)
		if _is_leader(actor):_column(head,"ПОЛУЧАТЕЛЬ И ВЫДАЧА",310,13,MUTED,false,true)
		for i in range(bank.size()):
			var item=bank[i];var item_id=str(item.get("id",""));var row_item=_table_row(table,i)
			var trophy=ui._h(row_item,7);trophy.custom_minimum_size.x=350;trophy.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			ui._item_icon(trophy,item,34)
			var label=_column(trophy,str(item.get("name","Предмет")),290,17,ui._rarity_color(ui._rarity(item)),true);label.tooltip_text=ui._item_details(item)
			_column(row_item,str(item.get("level",1)),110,16,IVORY,false,true)
			_column(row_item,ui._rarity_name(ui._rarity(item)),170,16,ui._rarity_color(ui._rarity(item)),false,true)
			_column(row_item,ui._fmt(ui.Economy.gear_item_score(item)) if ui.Economy.has_method("gear_item_score") else "—",115,16,TEAL,false,true)
			if Guild.has_method("loot_candidates"):
				var candidates=Guild.loot_candidates(ui.game,str(guild.get("id","")),item_id)
				var inspect=ui._button(row_item,"Кандидаты · %d"%candidates.size(),func():_loot_candidates(guild,item,candidates),135,31,TEAL)
				inspect.tooltip_text="Подтверждённый вклад в бой, потребность и оценка по правилу на момент добычи."
			if _is_leader(actor) and not members.is_empty():
				var recipient=OptionButton.new();recipient.custom_minimum_size.x=195
				for a in members:recipient.add_item(str(a.get("nick","?")))
				row_item.add_child(recipient)
				var give=ui._button(row_item,"Выдать",func():ui._action("guild_allocate_loot",[item_id,str(members[recipient.selected].get("id",""))]),105,32,GREEN)
				give.disabled=not _available()
	_render_result(guild.get("last_raid",{}),"Последняя добыча рейда")

func _render_treasury_ledger(audit:Dictionary)->void:
	var labels={"player_choice":"Решения игрока","generous":"Щедрый","balanced":"Взвешенный","selfish":"Корыстный"}
	var plate=ui._panel(ui.center,Color("222c33"),Color("776448"),8);var v=ui._v(plate,5)
	var bar=ui._h(v,10)
	_guild_stat(bar,"ТЕКУЩАЯ КАЗНА",ui._fmt(audit.get("balance",0))+" зол.","Реальный баланс гильдии")
	_guild_stat(bar,"СТИЛЬ ГЛАВЫ",str(labels.get(str(audit.get("style","")),"—")),"Наблюдаемая политика игрового главы")
	_guild_stat(bar,"РЕЗЕРВ",ui._fmt(audit.get("reserve_target",0))+" зол.","Целевой резерв")
	_guild_stat(bar,"ПРАВИЛО ТРОФЕЕВ",str(audit.get("loot_policy_name","—")),"Объявленное правило; выдача вручную остаётся решением главы")
	ui._text(v,str(audit.get("reserve_rule","")),15,MUTED,true)
	ui._heading(ui.center,"История казны","Операции текущего братства: фактические поступления и расходы. Доступ членам; публично не раскрывается.")
	var ledger:Array=audit.get("ledger",[]).duplicate()
	ledger.sort_custom(func(a,b):return int(a.get("seq",0))>int(b.get("seq",0)))
	var limit=15 if not ui.chat_expanded else 12
	var pages=maxi(1,ceili(float(ledger.size())/float(limit)));treasury_page=clampi(treasury_page,0,pages-1)
	var table=_table(ui.center);var header=_table_row(table,0,true)
	for pair in [["ВРЕМЯ",100],["ОПЕРАЦИЯ",190],["КТО",250],["ПОЛУЧАТЕЛЬ",250],["ИЗМЕНЕНИЕ",135],["ДО",145],["ПОСЛЕ",145]]:
		_column(header,pair[0],pair[1],13,MUTED,pair[0] in ["КТО","ПОЛУЧАТЕЛЬ"],true)
	var kinds={"founding":"Основание","deposit":"Взнос","investment":"Развитие","grant":"Выдача","withdrawal":"Изъятие","raid_reward":"Награда рейда","war_reward":"Награда войны"}
	for i in range(treasury_page*limit,mini(ledger.size(),(treasury_page+1)*limit)):
		var entry=ledger[i];var row=_table_row(table,i);row.set_meta("guild_treasury_transaction",str(entry.get("receipt","")))
		_column(row,ui._short_time(float(entry.get("time",0))),100,15,MUTED,false,true)
		_column(row,str(kinds.get(str(entry.get("kind","")),"Операция")),190,16,IVORY,false,true)
		for key in ["actor_id","target_id"]:
			var id=str(entry.get(key,""));var a=ui._find_actor(id)
			_column(row,str(a.get("nick","—")),250,16,IVORY,true,true)
		var before=int(entry.get("before",0));var after=int(entry.get("after",0));var change=after-before
		_column(row,"%s%s"%["+" if change>0 else ("−" if change<0 else ""),ui._fmt(absi(change))],135,17,GREEN if change>0 else (RED if change<0 else MUTED),false,true)
		_column(row,ui._fmt(before),145,16,MUTED,false,true)
		_column(row,ui._fmt(after),145,16,GOLD,false,true)
	if ledger.is_empty():_column(_table_row(table,0),"В журнале ещё нет операций.",0,16,MUTED,true)
	_pager(ui.center,treasury_page,pages,ledger.size(),limit,func(page):treasury_page=page;ui._render_center())

func _loot_candidates(guild:Dictionary,item:Dictionary,rows:Array)->void:
	var dialog=AcceptDialog.new();dialog.title="Кандидаты на трофей · "+str(item.get("name","Предмет"));dialog.ok_button_text="Закрыть"
	var scroll=ScrollContainer.new();scroll.custom_minimum_size=Vector2(1030,550);scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;dialog.add_child(scroll)
	var body=ui._v(scroll,7);body.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var policy=str(item.get("guild_loot_policy",guild.get("loot_policy","need_contribution")))
	ui._text(body,"Правило при получении трофея: "+Guild.loot_policy_name(policy),21,GOLD,true)
	ui._text(body,"Вклад — доля подтверждённого участия в бою. Потребность — изменение оценки предмета. Выдачу определяет глава; рекомендация не является обещанием.",16,MUTED,true)
	var table=_table(body);var header=_table_row(table,0,true)
	for pair in [["ГЕРОЙ",210],["ПОТРЕБНОСТЬ",125],["ВКЛАД",90],["СЛУЖБА",90],["ОЦЕНКА",95],["УСЛОВИЯ",240]]:_column(header,pair[0],pair[1],13,MUTED,pair[0]=="УСЛОВИЯ",pair[0]!="ГЕРОЙ")
	if rows.is_empty():_column(_table_row(table,0),"Для этого трофея нет сохранённых данных вклада.",0,16,MUTED,true)
	for i in range(rows.size()):
		var c=rows[i];var row=_table_row(table,i)
		_column(row,str(c.get("nick","?")),210,16,IVORY)
		_column(row,"%+.1f%%"%(100.0*float(c.get("need",0))),125,15,TEAL,false,true)
		_column(row,"%.1f%%"%(100.0*float(c.get("contribution",0))),90,15,IVORY,false,true)
		_column(row,str(c.get("service",0)),90,15,MUTED,false,true)
		_column(row,"%.2f"%float(c.get("score",0)),95,16,GOLD,false,true)
		_column(row,"Подходит" if c.get("available",c.get("eligible",false)) else str(c.get("reason","Недоступен")),240,15,GREEN if c.get("available",c.get("eligible",false)) else MUTED,true)
	ui.add_child(dialog);dialog.confirmed.connect(dialog.queue_free);dialog.canceled.connect(dialog.queue_free);dialog.popup_centered(Vector2i(1070,590))

func _render_result(result, title:String)->void:
	if not result is Dictionary or result.is_empty() or Timing.status(ui.game).get("pending_save",false):return
	var card=ui._panel(ui.center,PANEL,GREEN if result.get("won",false) else RED,8)
	var v=ui._v(card,4)
	ui._text(v,title+" · "+("ПОБЕДА" if result.get("won",false) else "ПОРАЖЕНИЕ"),22,GREEN if result.get("won",false) else RED)
	ui._text(v,str(result.get("summary",result.get("title",""))),16,IVORY,true)
	var command:Dictionary=result.get("tactic_command",{})
	if not command.is_empty():
		var issuer:Dictionary=ui._find_actor(str(command["issuer_id"]))
		var reasons:Dictionary={"earned":"заслуженный опыт","forfeit":"сдача боя","inactive_issuer":"мало активного участия","weak_or_passive":"недостаточное противостояние или участие","no_effective_distinct_choice":"нет отдельных значимых решений","cap":"достигнут предел","repeat":"повтор цели","no_credit":"опыт не начислен"}
		var role:String="Ручные решения" if command["source"]=="human" else "Командир "+str(issuer.get("nick",command["issuer_id"]))
		ui._text(v,"%s · выполнено %d решений · +%d XP · %s"%[role,command["executed_count"],command["xp"],reasons.get(command["reason"],command["reason"])],15,TEAL,true)
		if command["ended_by"] in ["auto","timeout"]:ui._text(v,"Дальше обычный авторасчёт; команды после него не засчитываются.",14,MUTED,true)
	var tactic:Dictionary=result.get("tactics_receipt",{})
	if not tactic.is_empty():
		ui._text(v,"Тактика: +%d XP · %d выполненных отличных от обычного автобоя решений · квитанция %s"%[tactic["xp"],tactic["awards"].size(),tactic["id"]],15,TEAL,true)
	var participants=result.get("participants",[])
	var contributions=result.get("contributions",{})
	if ui._has_scoreboard(result):
		var report=result.duplicate(true);report["title"]=str(report.get("title",title));report["winner"]=int(report.get("winner",0 if result.get("won",false) else 1))
		ui._button(v,"Итоговая таблица боя · все участники",func():ui._show_scoreboard(report),0,40,GOLD)
	for id in participants.slice(0,10):
		var a=ui._find_actor(str(id))
		if a.is_empty():continue
		var value=contributions.get(str(id),0) if contributions is Dictionary else 0
		var details="Урон %s · лечение %s" % [ui._fmt(value.get("damage",0)),ui._fmt(value.get("healing",0))] if value is Dictionary else str(value)
		ui._text(v,"%s · %s" % [a.get("nick","?"),details],15,MUTED,true)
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
	var live=Guild.members(ui.game,public_guild_id).map(func(a):return [a.get("id",""),a.get("level",1),a.get("guild_rank",""),a.get("online",false),a.get("rating",1000),hash(a.get("equipment",{})),a.get("combat_formation","auto")])
	return str([g.get("level",1),g.get("leader_id",""),g.get("rating",1000),g.get("raid_count",0),g.get("war_count",0),g.get("mass_war_count",0),live])

func _render_public(guild:Dictionary,actor:Dictionary)->void:
	var m=_public_metrics(guild)
	var header=ui._panel(ui.center,Color("202b32"),Color("776448"),8)
	var v=ui._v(header,4)
	var row=ui._h(v,13)
	ui._texture(row,Heraldry.crest(str(guild.get("id",""))),54,54)
	var identity=ui._v(row,1);identity.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(identity,str(guild.get("name","Гильдия")),27,GOLD,true)
	var sub=ui._h(identity,4)
	ui._text(sub,"Публичный профиль · глава",15,MUTED)
	var chief=ui._button(sub,str(m.leader.get("nick","?")),func():ui._profile(str(guild.get("leader_id",""))),130,28,TEAL);chief.flat=true
	_guild_stat(row,"ГИЛЬДИЯ","Ур. %d"%guild.get("level",1),"%d / %d участников"%[m.count,Guild.capacity(guild)])
	_guild_stat(row,"РЕЙТИНГ",ui._fmt(guild.get("rating",1000)),"Elo обычных войн гильдий")
	_guild_stat(row,"ГЛАВА","Ур. %d · ГС %s"%[m.leader_level,ui._fmt(m.leader_gs)],"Уровень и экипировка главы")
	_guild_stat(row,"СР. УРОВЕНЬ","%.1f"%m.avg_level,"Среднее по действительному составу")
	_guild_stat(row,"СР. ГС",ui._fmt(m.avg_gs),"Средний показатель экипировки без искусственных бонусов")
	_guild_stat(row,"СР. ELO",ui._fmt(m.avg_rating),"Средний личный рейтинг участников")
	ui._button(row,"‹ Реестр",func():public_guild_id="";browse_mode=true;ui._render_center(),104,34,TEAL)
	var overview=ui._h(v,12)
	ui._text(overview,"%d/%d участников · %d в сети · %d свободных мест"%[m.count,Guild.capacity(guild),m.online,maxi(0,Guild.capacity(guild)-m.count)],16,TEAL).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(overview,"Войны: %d побед / %d поражений · 30×30: %d / %d · рейды: %d / %d побед"%[guild.get("wins",0),guild.get("losses",0),guild.get("mass_wins",0),guild.get("mass_losses",0),guild.get("raid_wins",0),guild.get("raid_count",0)],16,IVORY)
	if Guild.has_method("career_snapshot") and str(actor.get("guild_id",""))!=str(guild.get("id","")):
		var eligibility=Guild.career_snapshot(ui.game,actor,str(guild.get("id","")))
		if eligibility is Dictionary:
			var info=ui._h(v,6)
			_text_transfer_eligibility(info,eligibility)
			ui._text(info,"Личная оценка для отбора в это братство, не гарантия приглашения.",14,MUTED).size_flags_horizontal=Control.SIZE_EXPAND_FILL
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
	var tools=ui._h(ui.center,7)
	ui._text(tools,"Участники",24,GOLD)
	var q=LineEdit.new();q.placeholder_text="Ник, класс, звание, роль";q.text=public_query;q.custom_minimum_size=Vector2(230,32);q.size_flags_horizontal=Control.SIZE_EXPAND_FILL;tools.add_child(q)
	q.text_submitted.connect(func(value):public_query=value.strip_edges();public_page=0;ui._render_center())
	ui._button(tools,"Найти",func():public_query=q.text.strip_edges();public_page=0;ui._render_center(),82,32,TEAL)
	if not public_query.is_empty():ui._button(tools,"Сброс",func():public_query="";public_page=0;ui._render_center(),72,32)
	var filter=OptionButton.new()
	for name in ["Все участники","В сети","Не в сети","Глава и офицеры","Ветераны","Новички"]:filter.add_item(name)
	var public_classes=ui._available_classes()
	for cls in public_classes:filter.add_item(_class_filter_label(cls))
	public_filter=clampi(public_filter,0,filter.item_count-1)
	filter.select(public_filter);filter.custom_minimum_size.x=168;filter.item_selected.connect(func(idx):public_filter=idx;public_page=0;ui._render_center());tools.add_child(filter)
	var sort=OptionButton.new()
	for name in ["По званию","По уровню","По ГС","По мощи","По Elo","По нику"]:sort.add_item(name)
	sort.select(public_sort);sort.custom_minimum_size.x=155;sort.item_selected.connect(func(idx):public_sort=idx;public_page=0;ui._render_center());tools.add_child(sort)
	var all=Guild.members(ui.game,str(guild.get("id","")))
	var members:Array=[]
	var metrics:Dictionary={}
	for a in all:
		var id=str(a.get("id",""));var rank=str(a.get("guild_rank","member"));var online=bool(a.get("online",id=="player"))
		if not public_query.is_empty() and not (str(a.get("nick",""))+" "+ui._class(a)+" "+Guild.rank_name(rank)+" "+_public_role(a)).to_lower().contains(public_query.to_lower()):continue
		if public_filter==1 and not online or public_filter==2 and online:continue
		if public_filter==3 and rank not in ["leader","officer"] or public_filter==4 and rank!="veteran" or public_filter==5 and rank!="recruit":continue
		if public_filter>=6 and str(a.get("class_id",""))!=public_classes[public_filter-6]:continue
		members.append(a)
		metrics[id]={"gear":ui._gear_score(a),"power":ui._stat_power(a)}
	members.sort_custom(func(a,b):
		var aa=0;var bb=0
		match public_sort:
			0:aa=-Guild.RANKS.find(str(a.get("guild_rank","member")));bb=-Guild.RANKS.find(str(b.get("guild_rank","member")))
			1:aa=int(a.get("level",1));bb=int(b.get("level",1))
			2:aa=int(metrics[str(a.get("id",""))].gear);bb=int(metrics[str(b.get("id",""))].gear)
			3:aa=int(metrics[str(a.get("id",""))].power);bb=int(metrics[str(b.get("id",""))].power)
			4:aa=int(a.get("rating",1000));bb=int(b.get("rating",1000))
		if aa!=bb:return aa>bb
		return str(a.get("nick","")).nocasecmp_to(str(b.get("nick","")))<0)
	var limit=16 if not ui.chat_expanded else 13
	var pages=maxi(1,ceili(float(members.size())/float(limit)));public_page=clampi(public_page,0,pages-1)
	var table=_table(ui.center);var header=_table_row(table,0,true)
	_column(header,"ГЕРОЙ",240,13,MUTED,true,false,1.3)
	for pair in [["КЛАСС",120],["ЗВАНИЕ",125],["СВЯЗЬ",95],["УР.",60],["ГС",90],["МОЩЬ",115],["ELO",95],["БОЕВАЯ РОЛЬ · ПРЕДПОЧТЕНИЕ",270]]:_column(header,pair[0],pair[1],13,MUTED,pair[1]==270,true)
	_column(header,"ПРОФИЛЬ",140,13,MUTED,false,true)
	for idx in range(public_page*limit,mini(members.size(),(public_page+1)*limit)):
		var a=members[idx];var id=str(a.get("id",""));var rank=str(a.get("guild_rank","member"));var online=bool(a.get("online",id=="player"))
		var row=_table_row(table,idx);row.set_meta("guild_public_member_row",id)
		var who=ui._h(row,6);who.custom_minimum_size.x=240;who.size_flags_horizontal=Control.SIZE_EXPAND_FILL;who.size_flags_stretch_ratio=1.3
		ui._portrait(who,a,30)
		var nick=ui._button(who,str(a.get("nick","?"))+(" · вы" if id==str(actor.get("id","")) else ""),func():_open_member_equipment(id),0,29,ui._nick_color(a))
		nick.flat=true;nick.size_flags_horizontal=Control.SIZE_EXPAND_FILL;nick.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;nick.set_meta("guild_public_actor_id",id)
		_column(row,ui._class(a),120,16,ui._class_color(str(a.get("class_id","warrior"))),false,true)
		_column(row,Guild.rank_name(rank),125,16,RANK_COLOR.get(rank,MUTED),false,true)
		var job=Timing.actor_job(ui.game,id)
		var connection=_column(row,"Занят" if online and not job.is_empty() else ("В сети" if online else "Офлайн"),95,15,GOLD if not job.is_empty() else (GREEN if online else MUTED),false,true)
		if not job.is_empty():connection.tooltip_text=("В сети" if online else "Офлайн")+" · "+Timing.job_caption(job,int(ui.game.time_scale)==0)
		_column(row,str(a.get("level",1)),60,16,IVORY,false,true)
		_column(row,ui._fmt(metrics[id].gear),90,16,TEAL,false,true)
		_column(row,ui._fmt(metrics[id].power),115,16,GOLD,false,true)
		_column(row,ui._fmt(a.get("rating",1000)),95,16,IVORY,false,true)
		_column(row,_public_role(a),270,15,MUTED,true,true)
		ui._button(row,"Экипировка",func():_open_member_equipment(id),140,30,TEAL)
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
