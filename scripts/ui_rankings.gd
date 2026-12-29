extends RefCounted

# Career and seasonal rankings share the shell's filters and navigation.
# Only presentation moved here; the leaderboard is always the Game's result.
const SocialSkin=preload("res://scripts/ui_social_skin.gd")
const TournamentUI=preload("res://scripts/ui_season_tournament.gd")
var ui
var tournament_ui
var season_panel="personal"
# UI-only anchor: retain the exact actor, not a stale ordinal, after a jump.
var rank_anchor_id=""
var rank_anchor_metric=""
var rank_anchor_pending=false
var rank_render_generation=0

func _init(owner)->void:
	ui=owner
	tournament_ui=TournamentUI.new(owner)

func _screen_rank() -> void:
	rank_render_generation+=1
	SocialSkin.hall_banner(ui,ui.center,"Зал славы","Рейтинги всех %d жителей, вычисленные по их настоящим достижениям." % (ui.game.npcs.size()+1))
	var tabs = ui._h(ui.center,5)
	var rank_tabs=[["rating","Арена"],["season_rating","Сезон"],["power","Мощь"],["level","Уровень"],["donated","Донат"],["vip","VIP"],["wins","Победы"]]
	if ui._has_gear_score():rank_tabs.insert(3,["gear_score","ГС"])
	for pair in rank_tabs:
		var b = ui._button(tabs,pair[1],func():_clear_rank_anchor();ui.ranking_by=pair[0];ui.ranking_page=0;ui._render_center(),0,44)
		ui._nav_skin(b)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.toggle_mode = true
		b.set_pressed_no_signal(ui.ranking_by==pair[0])
	ui._button(tabs,"Обновить",ui._render_center,114,44)
	var board = ui.game.leaderboard(ui.ranking_by,ui.game.npcs.size()+1)
	var player_id = str(ui._actor().get("id",""))
	var your_rank = 0
	var matching: Array = []
	for i in range(board.size()):
		var a = board[i]
		if str(a.get("id",""))==player_id: your_rank=i+1
		if ui.ranking_query.is_empty() or str(a.get("nick","")).to_lower().contains(ui.ranking_query.to_lower()): matching.append(i)
	var pages = maxi(1,ceili(float(matching.size())/ui.RANK_PAGE_SIZE))
	ui.ranking_page=clampi(ui.ranking_page,0,pages-1)
	# Pin the player's actual standing even if search hides that row. The
	# selected metric and the same underlying world leaderboard drive both
	# table and portraits, with no manufactured changes or scores.
	var summary=SocialSkin.surface(ui,ui.center,ui.GOLD,4)
	var summary_content=ui._v(summary,4)
	var summary_row=ui._h(summary_content,6)
	var own=ui._v(summary_row,1)
	SocialSkin.cols(own,170,1.15)
	ui._text(own,"ВАШЕ МЕСТО",13,ui.MUTED)
	var rank_text="#%d из %d" % [your_rank,board.size()] if your_rank>0 else "Нет места"
	ui._text(own,rank_text,25,ui.GOLD).set_meta("ranking_own_place",your_rank)
	var metric=SocialSkin.metric(ui,summary_row,_metric_title(ui.ranking_by).to_upper(),_metric_value(ui._actor(),ui.ranking_by),ui.TEAL,"",130)
	metric.get_child(1).set_meta("ranking_own_metric",ui.ranking_by)
	# Exact real podium; no fabricated leaders or scores.
	for i in mini(3,board.size()):
		var top:Dictionary=board[i]
		var accent:Color=ui.GOLD if i==0 else (Color("c2d2db") if i==1 else Color("caa17b"))
		var lead=ui._h(summary_row,5);SocialSkin.cols(lead,180,1.05)
		ui._portrait(lead,top,36)
		var winner=ui._v(lead,1);winner.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(winner,"#%d · %s"%[i+1,_metric_value(top,ui.ranking_by)],15,accent)
		var leader_button=ui._button(winner,str(top.get("nick","—")),func():ui._profile(str(top.get("id",""))),0,29,accent)
		leader_button.flat=true;leader_button.alignment=HORIZONTAL_ALIGNMENT_LEFT;leader_button.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		leader_button.tooltip_text=str(top.get("nick","—"))
	var search=ui._h(summary_content,5)
	ui._text(search,"Найдено: %d / %d" % [matching.size(),board.size()],15,ui.MUTED)
	var pager=ui._text(search,"%d / %d"%[ui.ranking_page+1,pages],15,ui.MUTED)
	pager.custom_minimum_size.x=54;pager.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	ui._button(search,"‹",func():_page_rank(maxi(0,ui.ranking_page-1)),47,30,ui.TEAL).disabled=ui.ranking_page<=0
	ui._button(search,"›",func():_page_rank(mini(pages-1,ui.ranking_page+1)),47,30,ui.TEAL).disabled=ui.ranking_page>=pages-1
	var input = LineEdit.new()
	input.placeholder_text = "Поиск по нику"
	input.text = ui.ranking_query
	input.custom_minimum_size = Vector2(200,34)
	input.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	input.text_submitted.connect(_search_rank)
	search.add_child(input)
	ui._button(search,"Найти",func():_search_rank(input.text),70,34)
	if not ui.ranking_query.is_empty():ui._button(search,"Сброс",func():_search_rank(""),87,36)
	# A place refers to the full selected leaderboard, never a filtered row.
	var place_caption:Label=ui._text(search,"Место №",15,ui.MUTED)
	var place_input=LineEdit.new();place_input.custom_minimum_size=Vector2(102,34)
	place_input.placeholder_text="1–%d"%board.size();place_input.set_meta("rank_jump_input",true)
	place_input.tooltip_text="Место в полном рейтинге: 1–%d. Перейти и снять поиск по нику."%board.size()
	if rank_anchor_metric==ui.ranking_by:
		for index in matching.slice(ui.ranking_page*ui.RANK_PAGE_SIZE,(ui.ranking_page+1)*ui.RANK_PAGE_SIZE):
			if str(board[index].get("id",""))==rank_anchor_id:place_input.text=str(index+1);break
	search.add_child(place_input)
	place_input.text_submitted.connect(func(value):_submit_rank_place(value,place_input,place_caption))
	place_input.text_changed.connect(func(_value):place_caption.text="Место №";place_caption.add_theme_color_override("font_color",ui.MUTED);place_input.remove_theme_color_override("font_color"))
	ui._button(search,"Перейти",func():_submit_rank_place(place_input.text,place_input,place_caption),86,34,ui.TEAL)
	ui._button(search,"Моё место",_jump_own_rank,105,34).disabled=your_rank<=0
	ui._button(search,"Таблица" if ui.ranking_portraits else "Портреты",func():rank_anchor_pending=not rank_anchor_id.is_empty();ui.ranking_portraits=not ui.ranking_portraits;ui._render_center(),118,34,ui.TEAL)
	if not ui.ranking_portraits:
		_rank_table(board,matching,player_id)
		_rank_pager(ui.center,pages,matching.size())
		return
	_rank_pager(ui.center,pages,matching.size())
	var grid=GridContainer.new()
	grid.columns=8
	grid.add_theme_constant_override("h_separation",8)
	grid.add_theme_constant_override("v_separation",8)
	ui.center.add_child(grid)
	if matching.is_empty():ui._text(ui.center,"По этому нику никого не найдено.",19,ui.MUTED)
	for index in matching.slice(ui.ranking_page*ui.RANK_PAGE_SIZE,mini(matching.size(),(ui.ranking_page+1)*ui.RANK_PAGE_SIZE)):
		var a=board[index]
		var id=str(a.get("id",""))
		var value="%s · %s" % [_metric_title(ui.ranking_by),_metric_value(a,ui.ranking_by)]
		var card:Button=ui._roster_card(grid,a,"#%d · VIP %d" % [index+1,a.get("vip",0)],str(a.get("nick","?"))+(" (вы)" if id==player_id else ""),"Ур. %d · %s" % [a.get("level",1),ui._class(a)],value,func():_rank_profile(id),id==player_id or _is_rank_anchor(id),245)
		card.set_meta("rank_portrait_actor_id",id);card.set_meta("rank_place",index+1)
		_mount_rank_anchor(card,id)

	_rank_pager(ui.center,pages,matching.size())

func _clear_rank_anchor()->void:
	rank_anchor_id="";rank_anchor_metric="";rank_anchor_pending=false

func _page_rank(page:int)->void:
	_clear_rank_anchor();ui.ranking_page=page;ui._render_center()

func _search_rank(value:String)->void:
	_clear_rank_anchor();ui.ranking_query=value.strip_edges();ui.ranking_page=0;ui._render_center()

func _is_rank_anchor(id:String)->bool:
	return not id.is_empty() and rank_anchor_id==id and rank_anchor_metric==ui.ranking_by

func _remember_rank_anchor(id:String)->void:
	rank_anchor_id=id;rank_anchor_metric=ui.ranking_by;rank_anchor_pending=true

func _mount_rank_anchor(control:Control,id:String)->void:
	if not _is_rank_anchor(id):return
	control.set_meta("rank_jump_anchor",id)
	if rank_anchor_pending:_reveal_rank_anchor.call_deferred(weakref(control),rank_render_generation,id)

func _reveal_rank_anchor(ref:WeakRef,generation:int,id:String)->void:
	# A freshly mounted container needs its real layout before scrolling.
	await ui.get_tree().process_frame
	var control=ref.get_ref()
	if not is_instance_valid(control) or ui.current_tab!="ranking" or generation!=rank_render_generation or not _is_rank_anchor(id) or not rank_anchor_pending:return
	ui.center_scroll.ensure_control_visible(control)
	rank_anchor_pending=false

func _jump_rank(board:Array,place:int)->void:
	if place<1 or place>board.size():return
	_remember_rank_anchor(str(board[place-1].get("id","")))
	ui.ranking_query="";ui.ranking_page=(place-1)/ui.RANK_PAGE_SIZE;ui._render_center()

func _jump_own_rank()->void:
	var board:Array=ui.game.leaderboard(ui.ranking_by,ui.game.npcs.size()+1)
	var own_id:String=str(ui._actor().get("id",""))
	for index in board.size():
		if str(board[index].get("id",""))==own_id:_jump_rank(board,index+1);return

func _submit_rank_place(value:String,input:LineEdit,caption:Label)->void:
	var board:Array=ui.game.leaderboard(ui.ranking_by,ui.game.npcs.size()+1)
	var raw:String=value.strip_edges()
	var place:int=raw.to_int() if raw.is_valid_int() else 0
	if place<1 or place>board.size():
		caption.text="1–%d !"%board.size();caption.add_theme_color_override("font_color",ui.RED)
		input.add_theme_color_override("font_color",ui.RED);input.grab_focus();return
	_jump_rank(board,place)

func _rank_profile(id:String)->void:
	_remember_rank_anchor(id);ui._profile(id)

func _metric_title(key:String)->String:
	return str({"rating":"Elo","season_rating":"Сезонный Elo","power":"Мощь","level":"Уровень","donated":"Вирт. донат","vip":"VIP","wins":"Победы","gear_score":"ГС"}.get(key,key))

func _metric_value(a:Dictionary,key:String)->String:
	match key:
		"season_rating":return ui._fmt(a.get("season",{}).get("rating",1000))
		"power":return ui._fmt(ui._stat_power(a))
		"gear_score":return ui._fmt(ui._gear_score(a))
		"donated":return ui._fmt(a.get("donated",0))+" ₽"
		"rating":return ui._fmt(a.get("rating",1000))
		_:return ui._fmt(a.get(key,0))

func _rank_table(board:Array,matching:Array,player_id:String)->void:
	# A leaderboard should answer one question: who stands where in the
	# selected metric. Keep the other real metrics in their own tabs and
	# actor profile rather than displaying a wall of unrelated numbers.
	var metric_title:String=_metric_title(ui.ranking_by)
	SocialSkin.chapter(ui,ui.center,"Таблица лидеров",metric_title+" · "+str(matching.size())+" героев")
	var surface=SocialSkin.surface(ui,ui.center,Color("414a4d"),0);var table=ui._v(surface,0)
	var h=SocialSkin.row(ui,table,0,true)
	_rank_cell(h,"#",72,14,ui.MUTED,true)
	var hero_header=ui._h(h,8);SocialSkin.cols(hero_header,390,2.4)
	_rank_cell(hero_header,"ГЕРОЙ",200,14,ui.MUTED,false,true)
	_rank_cell(hero_header,"КЛАСС · УРОВЕНЬ",188,14,ui.MUTED,true)
	var metric_header=_rank_cell(h,metric_title.to_upper(),220,14,ui.TEAL,true)
	SocialSkin.cols(metric_header,220,1.0)
	_rank_cell(h,"ИСТОРИЯ И ПРОФИЛЬ",252,14,ui.MUTED,true)
	for index in matching.slice(ui.ranking_page*ui.RANK_PAGE_SIZE,mini(matching.size(),(ui.ranking_page+1)*ui.RANK_PAGE_SIZE)):
		var a:Dictionary=board[index];var id:String=str(a.get("id",""));var own:bool=id==player_id
		var award:Color=ui.GOLD if index==0 else (Color("c2d2db") if index==1 else Color("caa17b") if index==2 else Color(0,0,0,0))
		var anchored:bool=_is_rank_anchor(id)
		var row=SocialSkin.row(ui,table,index,false,ui.GOLD if own else (ui.TEAL if anchored else award))
		row.custom_minimum_size.y=34;row.set_meta("rank_actor_id",id)
		row.set_meta("rank_place",index+1)
		if index<3 or anchored:_rank_chip(row,str(index+1),72,ui.GOLD if own else (ui.TEAL if anchored else award))
		else:_rank_cell(row,str(index+1),72,18,ui.IVORY,true)
		var who=ui._h(row,8);SocialSkin.cols(who,390,2.4)
		ui._portrait(who,a,30)
		var name=_rank_cell(who,str(a.get("nick","?"))+(" · вы" if own else ""),162,18,ui._nick_color(a),false,true)
		name.set_meta("rank_identity_id",id)
		_rank_cell(who,"%s · ур. %s"%[ui._class(a),str(a.get("level",1))],188,15,ui._class_color(str(a.get("class_id","warrior"))),true)
		var metric_value:String=_metric_value(a,ui.ranking_by)
		var metric_plate=PanelContainer.new()
		SocialSkin.cols(metric_plate,220,1.0)
		metric_plate.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		var accent:Color=ui.GOLD if own else ui.TEAL
		metric_plate.add_theme_stylebox_override("panel",ui._flat_box(Color("17252e").lerp(accent,.06),accent.darkened(.68),9,1))
		row.add_child(metric_plate)
		var metric=ui._text(metric_plate,metric_value,19,accent)
		metric.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;metric.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		metric.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		metric.tooltip_text=metric_title+" · "+metric_value
		metric.set_meta("rank_metric_key",ui.ranking_by);metric.set_meta("rank_metric_value",metric_value)
		var actions=ui._h(row,6);actions.custom_minimum_size.x=252;actions.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		var history=ui._button(actions,"История",func():_rank_history(id),123,29,ui.TEAL)
		history.tooltip_text="История сражений арены героя "+str(a.get("nick","?"));history.set_meta("rank_history_id",id)
		var profile=ui._button(actions,"Профиль",func():_rank_profile(id),123,29,ui.TEAL)
		profile.tooltip_text="Экипировка, ГС, мощь и профиль героя "+str(a.get("nick","?"))
		_mount_rank_anchor(row,id)
	if matching.is_empty():ui._text(table,"По этому нику никого не найдено.",17,ui.MUTED,true)

func _rank_history(id:String)->void:
	# Use the existing exact history and profile-return machinery; the
	# selected leaderboard's search/page stay untouched on navigation.
	if ui._find_actor(id).is_empty():return
	_remember_rank_anchor(id)
	if id==str(ui._actor().get("id","")):
		ui.history_actor_id=id;ui.history_filter="arena";ui.history_page=0
		ui._go("history")
		return
	ui._profile(id)
	if ui.current_tab!="profile" or ui.selected_profile!=id:return
	ui.history_actor_id=id;ui.history_filter="arena";ui.history_page=0
	ui._go("history",ui._profile_context(id))

func _rank_chip(parent:Control,value:String,width:int,accent:Color)->void:
	var plate=PanelContainer.new();plate.custom_minimum_size=Vector2(width,27);plate.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	plate.add_theme_stylebox_override("panel",ui._flat_box(Color("18222b").lerp(accent,.08),accent.darkened(.55),3,0))
	parent.add_child(plate)
	var label=ui._text(plate,value,17,accent);label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER;label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS

func _rank_cell(parent:Control,value:String,width:int,sz:int,color:Color,centered:bool=false,expand:bool=false)->Label:
	var label=ui._text(parent,value,sz,color);label.custom_minimum_size.x=width
	label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;label.tooltip_text=value;label.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	if centered:label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	if expand:label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	return label

func _rank_pager(parent:Control,pages:int,count:int)->void:
	var bar = ui._h(parent,6)
	var prev = ui._button(bar,"‹ Назад",func():_page_rank(maxi(0,ui.ranking_page-1)),115,33)
	prev.disabled=ui.ranking_page==0
	var label = ui._text(bar,"Страница %d / %d · игроков: %d" % [ui.ranking_page+1,pages,count],16,ui.MUTED)
	label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	var next = ui._button(bar,"Далее ›",func():_page_rank(mini(pages-1,ui.ranking_page+1)),115,33)
	next.disabled=ui.ranking_page>=pages-1

func _screen_seasons()->void:
	ui._scene_banner("arena","Сезоны мира","Отдельный сезонный рейтинг и реальные турниры. Герой, имущество и карьерный Elo сохраняются.",105)
	var tabs=ui._h(ui.center,5)
	for pair in [["personal","Личный сезон"],["guild_war","Турнир 5×5"],["guild_mass_war","Турнир 30×30"]]:
		var b=ui._button(tabs,pair[1],func():season_panel=pair[0];ui._render_center(),0,39)
		ui._nav_skin(b);b.size_flags_horizontal=Control.SIZE_EXPAND_FILL;b.toggle_mode=true;b.set_pressed_no_signal(season_panel==pair[0]);b.set_meta("season_panel",pair[0])
	if season_panel!="personal":
		tournament_ui.render(season_panel)
		return
	var state=ui.game.get("season_state")
	if not state is Dictionary or state.is_empty():
		ui._text(ui.center,"Сезон только начинается. Рейтинг будет сформирован реальными матчами.",18,ui.MUTED,true)
		return
	var p=ui._actor()
	var own=p.get("season",{})
	# Use one real full seasonal leaderboard for both the personal standing
	# and the podium. A current place is not a finalized season result.
	var board:Array=ui.game.leaderboard("season_rating",ui.game.npcs.size()+1)
	var place:int=0
	for index in board.size():
		if str(board[index].get("id",""))==str(p.get("id","")):place=index+1;break
	var start:float=float(state.get("start",0));var end:float=float(state.get("end",0))
	var duration:float=maxf(0.0,end-start)
	var elapsed:float=clampf(float(ui.game.time_min)-start,0.0,duration)
	var left:int=maxi(0,ceili(end-float(ui.game.time_min)))
	var card=SocialSkin.surface(ui,ui.center,ui.GOLD,6)
	var v=ui._v(card,6)
	var heading=ui._h(v,8)
	ui._text(heading,"СЕЗОН %d" % (int(state.get("index",0))+1),30,ui.GOLD).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var remaining:String="до конца: %d д. %d ч. %d мин." % [left/1440,(left%1440)/60,left%60]
	var timeline:String="До конца"+remaining.trim_prefix("до конца")
	if state.has("start") and duration>0.0:
		var days:int=ceili(duration/1440.0)
		var day:int=mini(days,floori(elapsed/1440.0)+1)
		timeline="День %d из %d · %s"%[day,days,remaining]
	var countdown:Label=ui._text(heading,timeline,18,ui.TEAL)
	countdown.set_meta("season_calendar_caption",true)
	if state.has("start") and duration>0.0:
		var progress=ProgressBar.new();progress.custom_minimum_size.y=8;progress.show_percentage=false
		progress.step=0.0;progress.max_value=duration;progress.value=elapsed
		progress.add_theme_stylebox_override("background",ui._flat_box(Color("15212c"),Color("414a4d"),0,0))
		progress.add_theme_stylebox_override("fill",ui._flat_box(ui.GOLD,ui.GOLD,0,0))
		progress.tooltip_text="Прошло %d д. %d ч. %d мин. · до конца %d д. %d ч. %d мин."%[floori(elapsed)/1440,(floori(elapsed)%1440)/60,floori(elapsed)%60,left/1440,(left%1440)/60,left%60]
		progress.set_meta("season_calendar_progress",true);v.add_child(progress)
	if state.get("calendar_epoch")=="legacy7":ui._text(v,"Прежний семидневный сезон завершается в свой срок. Следующий — 30 дней.",14,ui.MUTED,true)
	var metrics=ui._h(v,5)
	var position=SocialSkin.metric(ui,metrics,"ТЕКУЩЕЕ МЕСТО","#%d из %d"%[place,board.size()] if place>0 else "Нет места",ui.GOLD,"Не итог сезона · место по сезонному Elo и победам",170)
	position.get_child(1).set_meta("season_own_place",place)
	SocialSkin.metric(ui,metrics,"СЕЗОННЫЙ ELO",str(own.get("rating",1000)),ui.TEAL)
	SocialSkin.metric(ui,metrics,"ПОБЕД",str(own.get("wins",0)),ui.TEAL)
	SocialSkin.metric(ui,metrics,"ПОРАЖЕНИЙ",str(own.get("losses",0)),ui.IVORY)
	SocialSkin.metric(ui,metrics,"КАРЬЕРНЫЙ ELO",str(p.get("rating",1000)),ui.GOLD)
	ui._text(v,"Добыто мифических: %d · открыто паков %d · PvE боёв %d · траты %s виртуальных ₽" % [own.get("mythic_drops",0),own.get("pack_opened",0),own.get("pve_attempts",0),ui._fmt(maxi(0,int(p.get("donated",0))-int(own.get("spent_start",0))))],16,ui.MUTED,true)
	var actions=ui._h(v,6)
	var mine:Button=ui._button(actions,"Моё место в сезоне",func():_open_personal_season_rank(true),0,42,ui.GOLD)
	mine.size_flags_horizontal=Control.SIZE_EXPAND_FILL;mine.disabled=place<=0
	mine.tooltip_text="Открыть вашу фактическую строку текущего сезонного рейтинга"
	ui._button(actions,"Рейтинг текущего сезона",func():_open_personal_season_rank(false),0,42,ui.TEAL).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	SocialSkin.chapter(ui,ui.center,"Лидеры сезона")
	var grid=GridContainer.new()
	grid.columns=4
	grid.add_theme_constant_override("h_separation",7)
	ui.center.add_child(grid)
	for i in mini(4,board.size()):
		var a=board[i]
		var leader:Button=ui._roster_card(grid,a,"#%d" % (i+1),str(a.get("nick","?")),"Ур. %d · VIP %d" % [a.get("level",1),a.get("vip",0)],"Elo %d · %d побед" % [a.get("season",{}).get("rating",1000),a.get("season",{}).get("wins",0)],func():ui._profile(str(a.get("id",""))),false,210)
		leader.set_meta("season_leader_actor_id",str(a.get("id","")))
	SocialSkin.chapter(ui,ui.center,"Архив завершённых сезонов")
	var history: Array=state.get("history",[])
	if history.is_empty():ui._text(ui.center,"Первый сезон ещё не завершён. Архив появится после настоящих результатов.",17,ui.MUTED,true)
	for i in range(history.size()-1,-1,-1):
		var season=history[i]
		var idx=int(season.get("index",i))
		var box=ui._panel(ui.center,Color("142c39"),Color("36768a"),8)
		var content=ui._v(box,5)
		var row=ui._h(content,8)
		var info=ui._v(row,2)
		info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		ui._text(info,"Сезон %d%s · %d матчей арены" % [idx+1," · прежние 7 дней" if season.get("calendar_epoch")=="legacy7" else "",season.get("matches",0)],21,ui.GOLD)
		ui._text(info,"Траты %s ₽ · PvE %d · мифических %d" % [ui._fmt(season.get("spent",0)),season.get("pve_attempts",0),season.get("mythic_drops",0)],16,ui.MUTED,true)
		ui._button(row,"Скрыть" if ui.expanded_season==idx else "Топ 20",func():ui.expanded_season=-1 if ui.expanded_season==idx else idx;ui._render_center(true),105,36)
		if ui.expanded_season==idx:
			var leaders=season.get("leaders",[])
			for n in range(leaders.size()):
				var old=leaders[n]
				var r=ui._h(content,6)
				ui._text(r,"#%d" % (n+1),16,ui.GOLD)
				var label=ui._text(r,str(old.get("nick","?")),17,ui.IVORY)
				label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
				ui._text(r,"Elo %d · Побед %d · %s ₽" % [old.get("rating",1000),old.get("wins",0),ui._fmt(old.get("spent",0))],16,ui.MUTED)
				if not ui._find_actor(str(old.get("id",""))).is_empty():ui._button(r,"Профиль",func():ui._profile(str(old.get("id",""))),95,31)


# Both links keep the existing full Elo board; the personal link additionally
# anchors today's exact hero row, recomputed at the moment of the click.
func _open_personal_season_rank(own_place:bool)->void:
	_clear_rank_anchor();ui.ranking_by="season_rating";ui.ranking_page=0;ui.ranking_query=""
	if own_place:
		var board:Array=ui.game.leaderboard("season_rating",ui.game.npcs.size()+1)
		var id:String=str(ui._actor().get("id",""))
		for index in board.size():
			if str(board[index].get("id",""))==id:
				_remember_rank_anchor(id);ui.ranking_page=index/ui.RANK_PAGE_SIZE;break
	ui._go("ranking")
