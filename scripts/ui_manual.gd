extends RefCounted

# Manual mode consumes only the live Combat snapshot and permitted choices.
const Timing=preload("res://scripts/ui_group_timing.gd")
const BattleMetrics=preload("res://scripts/ui_battle_metrics_bridge.gd")
const ManualLiveMeter=preload("res://scripts/ui_manual_live_meter.gd")
const MassPresentation=preload("res://scripts/mass_actor_presentation.gd")
const CameraMemory=preload("res://scripts/mass_camera_memory.gd")
var _tactical_camera=CameraMemory.new()
const AbilityPresentation=preload("res://scripts/ability_event_presentation.gd")
const ChoicePresentation=preload("res://scripts/manual_choice_presentation.gd")
const CombatantCard=preload("res://scripts/manual_combatant_card.gd")
var _ability_prefix=AbilityPresentation.new()
const GOLD=Color("d8ac69")
const IVORY=Color("e6e0d0")
const MUTED=Color("9baab5")
const GREEN=Color("9cd09b")
const RED=Color("d77772")
const TEAL=Color("69bfc4")
var ui
var _duel:bool=false
var selected_target:int=-1
var targets:Array=[]
var state:Dictionary={}
var action_buttons:Array[Button]=[]
var skill_targets:Dictionary={}
var selected_label:Label
var target_detail:Label
var _target_card:Dictionary={}
var legal_targets:Dictionary={}
var _selection_session:String=""
var _render_epoch:int=0
var acting_name="Герой"
var acting_class=""
var actions_available=false
var target_widgets:Dictionary={}
var target_picker:OptionButton
var target_options:Array[int]=[]
var mass_visual=true
var mass_names_detailed:=false
var visual:Control
var catchup_label:Label
var tactical_visible=true
var hint_visible=false
var meter_visible=true # UI preference; explicit hide survives battle redraws.
var meter_preferences:Dictionary={}
var _meter_session:String=""
var battle_meter:Control
var timer_label:Label
var timer_bar:ProgressBar
var speed_control:Button
var auto_control:Button
var forfeit_control:Button
var timing_job_id=""

func render(owner,snapshot:Dictionary)->void:
	ui=owner
	state=snapshot
	_render_epoch+=1
	var epoch:int=_render_epoch
	if state.is_empty():
		_tactical_camera.reset();_ability_prefix.reset();_selection_session="";selected_target=-1;legal_targets.clear();return
	var choice=state.get("choice",{})
	var active:Dictionary=Timing.status(ui.game).get("active",{})
	var timed=bool(active.get("manual",false))
	timing_job_id=str(active.get("job_id","")) if timed else ""
	# Pure presentation identity: the existing canonical job or real legacy
	# nonce, never a new saved field, time estimate or guessed identity.
	var session_token=timing_job_id
	if session_token.is_empty() and ui.game.manual_pending is Dictionary:
		session_token=str(ui.game.manual_pending.get("nonce",""))
	if session_token!=_meter_session:
		_meter_session=session_token
		meter_preferences["selection"]={}
		meter_preferences["scroll"]={}
	var camera:Dictionary=_tactical_camera.advance(state,session_token)
	var presentation_start:int=_ability_prefix.advance(state,session_token)
	var manual_wait=not timed or active.get("status","")=="manual_wait"
	timer_label=null;timer_bar=null;speed_control=null;auto_control=null;forfeit_control=null
	targets=choice.get("targets",[])
	legal_targets=ChoicePresentation.legal_by_target(choice)
	var valid:Array=legal_targets.keys()
	# Indices are local to one battle; each actual actor/turn has new legal subsets.
	if session_token.is_empty() or session_token!=_selection_session:selected_target=-1
	_selection_session=session_token
	selected_target=ChoicePresentation.selected_target(choice,selected_target)
	var recap:Dictionary=ChoicePresentation.latest_personal_action(state)
	var mass=state.get("units",[]).size()>12
	_duel=state.get("units",[]).size()==2
	var header=ui._h(ui.center,8)
	header.name="BattleCommandHeader"
	var title=str(state.get("context",{}).get("title","Пошаговое сражение"))
	ui._text(header,title,27,GOLD,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(header,"ХОД %02d" % int(state.get("turn",state.get("rounds",state.get("events",[]).size()+1))),22,TEAL)
	var available=bool(choice.get("waiting",state.get("waiting",false))) and not ui._catching_up() and not ui.manual_auto_play and manual_wait
	actions_available=available
	if timed:
		timer_label=ui._text(header,"",16,TEAL)
		timer_label.set_meta("manual_timing_label",true)
		timer_bar=ProgressBar.new();timer_bar.max_value=60.0;timer_bar.show_percentage=false;timer_bar.custom_minimum_size=Vector2(80,10)
		timer_bar.set_meta("manual_timing_meter",true);header.add_child(timer_bar)
	else:ui._text(header,"АВТОХОДЫ" if ui.manual_auto_play else "РУЧНОЙ РЕЖИМ",16,GOLD)
	if mass:
		for view in [true,false]:
			var button=ui._button(header,"Поле боя" if view else "Тактика 3×10",func():mass_visual=view;ui._render_center(true),130,36,TEAL)
			button.toggle_mode=true;button.set_pressed_no_signal(mass_visual==view)
		if mass_visual:
			ui._text(header,"Колесо мыши · масштаб",14,MUTED)
			var plates=ui._button(header,"Имена −" if mass_names_detailed else "Имена +",func():
				mass_names_detailed=not mass_names_detailed
				if is_instance_valid(visual):visual.set_mass_nameplates_detailed(mass_names_detailed)
			,100,33,TEAL)
			plates.toggle_mode=true;plates.set_pressed_no_signal(mass_names_detailed)
			plates.toggled.connect(func(on):plates.text="Имена −" if on else "Имена +")
	catchup_label=null
	if ui._catching_up():
		catchup_label=ui._text(header,"",16,TEAL)
		refresh_catchup()
	var tactical=choice.has("turn_order") and choice.get("turn_order") is Array
	if tactical:
		var overview=ui._button(header,"Тактика" if tactical_visible else "Показать тактику",func():tactical_visible=not tactical_visible;ui._render_center(true),140,33,TEAL)
		overview.toggle_mode=true;overview.set_pressed_no_signal(tactical_visible)
		if choice.has("recommendation_reason"):
			var hints=ui._button(header,"Подсказка",func():hint_visible=not hint_visible;ui._render_center(true),112,33,TEAL)
			hints.toggle_mode=true;hints.set_pressed_no_signal(hint_visible)
	target_widgets.clear()
	if tactical and tactical_visible:_turn_order(choice,valid,available)
	var meter_button=ui._button(header,"Боевой метр",func():meter_visible=not meter_visible;ui._render_center(true),126,33,TEAL)
	meter_button.set_meta("manual_meter_toggle",true)
	meter_button.tooltip_text="Показать или скрыть отдельный боевой метр подтверждённых действий."
	meter_button.toggle_mode=true;meter_button.set_pressed_no_signal(meter_visible)
	var acting:Dictionary={}
	for unit in state.get("units",[]):
		if int(unit.get("index",-1))==int(choice.get("actor_index",-2)):acting=unit;break
	var arena_row=ui._h(ui.center,7)
	arena_row.name="BattleArenaRow"
	# Let the same VBox that owns the actual command dock give its remaining
	# height to the arena. Never size it from the previous tab's scroll rect.
	arena_row.size_flags_vertical=Control.SIZE_EXPAND_FILL
	var field_height:int=420 if tactical else 460
	_target_card={}
	var field=ui._panel(arena_row,Color("10151d"),Color("766044"),1)
	field.name="BattleArenaField"
	field.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	field.custom_minimum_size.y=field_height
	var script=load("res://scripts/battle_view.gd")
	visual=script.new() if script!=null and (not mass or mass_visual) else null
	if mass and (not mass_visual or not is_instance_valid(visual)):
		field.custom_minimum_size.y=420
		_mass_formation(field,valid,available,int(choice.get("actor_index",-1)))
	elif is_instance_valid(visual) and visual.has_method("show_snapshot"):
		visual.custom_minimum_size.y=field_height
		visual.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		visual.size_flags_vertical=Control.SIZE_EXPAND_FILL
		field.add_child(visual)
		if mass:
			visual.set_actor_presentation(MassPresentation.build(ui.game,state.get("initial_units",[])))
			visual.set_mass_nameplates_detailed(mass_names_detailed)
		visual.show_snapshot(state,session_token,presentation_start)
		if mass:
			visual.tactical_camera_changed.connect(func(moved:Dictionary):_tactical_camera.remember(moved))
			visual.restore_tactical_camera(camera)
		if visual.has_method("set_target"):visual.set_target(selected_target)
		if visual.has_signal("target_selected"):visual.target_selected.connect(func(index):
			if epoch!=_render_epoch:return
			if actions_available and int(index) in valid:_select_target(int(index),epoch)
			elif is_instance_valid(visual):visual.set_target(selected_target)
		)
	else:
		if is_instance_valid(visual):visual.free()
		visual=null
		var scene=Control.new()
		scene.custom_minimum_size.y=field_height
		scene.clip_contents=true
		field.add_child(scene)
		ui._background(scene,"arena" if str(state.get("context",{}).get("kind",""))=="arena" else "dungeon")
		ui._gradient_scrim(scene,false)
		var left:Array=[]
		var right:Array=[]
		for unit in state.get("units",[]):
			if int(unit.get("side",0))==0:left.append(unit)
			else:right.append(unit)
		_put_side(scene,left,0,valid,available,int(choice.get("actor_index",-1)))
		_put_side(scene,right,1,valid,available,int(choice.get("actor_index",-1)))
	battle_meter=null
	if meter_visible:
		var meter=ManualLiveMeter.new()
		arena_row.add_child(meter) # separate sibling, never an arena overlay
		battle_meter=meter
		if meter.begin(state.get("initial_units",[]),true):
			meter.restore_preferences(meter_preferences)
			meter.preferences_changed.connect(func(prefs:Dictionary):
				if epoch==_render_epoch:meter_preferences=prefs.duplicate(true))
			BattleMetrics.present_snapshot(meter,state)
		else:
			arena_row.remove_child(meter);meter.queue_free();battle_meter=null
	var choice_box=ui._panel(ui.center,Color("101a23"),Color("766044"),3)
	var body=ui._v(choice_box,3)
	choice_box.name="BattleDecisionDock"
	acting_name=str(acting.get("nick","Герой"))
	acting_class=ui._class(acting) if acting.has("class_id") else ""
	if str(acting.get("class_id",""))=="berserker" and (acting.has("rage") or choice.has("rage")):
		var rage=int(acting.get("rage",choice.get("rage",0)))
		var maximum=maxi(1,int(acting.get("rage_max",choice.get("rage_max",3))))
		var charge=ui._h(body,8)
		var rage_label=ui._text(charge,"Ярость %d/%d" % [rage,maximum],17,RED)
		rage_label.tooltip_text="Ресурс берсерка: Кровавый натиск требует заполнения ярости и окончания восстановления."
		var meter=ProgressBar.new()
		meter.max_value=maximum;meter.value=rage;meter.show_percentage=false;meter.custom_minimum_size=Vector2(105,12)
		meter.add_theme_stylebox_override("fill",ui._style(Color("bc5d4b"),RED,1,1))
		charge.add_child(meter)
		var utility_ready=false
		for skill in choice.get("skills",[]):
			if str(skill.get("id",""))=="utility":utility_ready=true;break
		var status="Кровавый натиск готов" if utility_ready else "Кровавый натиск: требуется полная ярость и готовность"
		ui._text(charge,status,15,TEAL if utility_ready else MUTED,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if bool(acting.get("exposed",choice.get("exposed",false))):ui._text(charge,"Уязвимость",15,RED)
	if str(acting.get("class_id",""))=="archer" and (choice.has("aim_active") or acting.has("aim_active")):
		var aimed=bool(choice.get("aim_active",acting.get("aim_active",false)))
		var target_name=str(choice.get("aim_target_name",acting.get("aim_target_name","")))
		var actions_left=maxi(0,int(choice.get("aim_actions_left",acting.get("aim_actions_left",0))))
		var tactical_aim=ui._h(body,7)
		var aim_label=ui._text(tactical_aim,"Личный прицел: "+(target_name if aimed and not target_name.is_empty() else "не установлен"),17,Color("a7ca83") if aimed else MUTED)
		aim_label.set_meta("archer_aim_state",true);aim_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		if aimed:
			ui._text(tactical_aim,"Осталось собственных атак: %d"%actions_left,15,TEAL)
		aim_label.tooltip_text=("Личный прицел: %s · ещё %d собственных атак. Следующее попадание по этой цели расходует прицел (+14 п.п. крит. шанса)."%[target_name,actions_left]) if aimed else "Прицел не установлен. Прицельный выстрел может отметить живую цель после попадания по здоровью."
	# Identity and selection share one compact native row. The arena's single
	# individual HP plate remains the source of exact visible combatant stats.
	var selection=ui._h(body,5)
	var actor_card:Dictionary=CombatantCard.create(ui,selection,"ХОД",TEAL,"manual_actor_card")
	CombatantCard.present(ui,actor_card,acting)
	_target_card=CombatantCard.create(ui,selection,"ЦЕЛЬ",GOLD,"manual_target_card",false)
	if _duel:_target_card.frame.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	_refresh_target_card()
	var chooser:HBoxContainer=_target_card.body
	selected_label=_target_card.caption
	selected_label.text="ЦЕЛЬ" if selected_target>=0 else "Нет доступной цели"
	selected_label.tooltip_text=_choice_title()
	selected_label.set_meta("manual_selected_target",selected_target)
	target_picker=null
	target_options.clear()
	if targets.size()>5:
		target_picker=OptionButton.new()
		target_picker.custom_minimum_size.x=300
		target_picker.disabled=not available
		for t in targets:
			var idx=int(t.get("index",-1));target_options.append(idx)
			var can_target:bool=legal_targets.has(idx)
			target_picker.add_item("%s · HP %d/%d%s" % [t.get("nick","Цель"),t.get("hp",0),t.get("max_hp",0),"" if can_target else " · защищён"])
			var item_index:int=target_picker.item_count-1
			target_picker.set_item_disabled(item_index,not can_target)
			target_picker.get_popup().set_item_tooltip(item_index,_target_tooltip(t))
		target_picker.select(target_options.find(selected_target))
		target_picker.set_meta("manual_target_picker",true)
		target_picker.item_selected.connect(func(index):
			if epoch==_render_epoch and index>=0 and index<target_options.size():_select_target(target_options[index],epoch)
		)
		chooser.add_child(target_picker)
		var recommended=int(choice.get("recommended_target",-1))
		if recommended in target_options:
			var b=ui._button(chooser,"Совет движка",func():_select_target(recommended,epoch),145,34,TEAL)
			b.disabled=not available or recommended not in valid
			b.tooltip_text="Выбрать цель рекомендованной пары; решение остаётся за вами."
			b.set_meta("manual_recommended_target",recommended)
	else:
		for t in targets:
			var idx=int(t.get("index",-1))
			var b=ui._button(chooser,str(t.get("nick","Цель"))+("" if idx in valid else " · защ."),func():_select_target(idx,epoch),0,34,TEAL)
			b.disabled=not available or idx not in valid;b.toggle_mode=true;b.set_pressed_no_signal(idx==selected_target);b.set_meta("target_index",idx)
			b.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
			b.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN if _duel else Control.SIZE_EXPAND_FILL
			if _duel:b.custom_minimum_size.x=270
			b.tooltip_text=_target_tooltip(t)
			if not target_widgets.has(idx):target_widgets[idx]=[]
			target_widgets[idx].append(b)
	if target_picker!=null:target_picker.size_flags_horizontal=Control.SIZE_EXPAND_FILL

	target_detail=ui._text(selection if _duel else body,_target_details(),14,IVORY,true)
	target_detail.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	target_detail.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	target_detail.set_meta("manual_target_details",true)
	if tactical and tactical_visible:_cooldowns(body,choice,acting)
	if tactical and hint_visible and not str(choice.get("recommendation_reason","")).is_empty():
		var hint=ui._text(body,str(choice.get("recommendation_reason","")),15,GOLD,true)
		hint.set_meta("tactic_recommendation",true);hint.tooltip_text="Рекомендация текущей логики автобоя, не обещание результата и не обязательное действие."
	var skill_row=ui._h(body,7)
	var single_ability:bool=choice.get("skills",[]).size()==1
	action_buttons.clear()
	skill_targets.clear()
	for skill in choice.get("skills",[]):
		var id=str(skill.get("id","basic"))
		var legal:Array=skill.get("target_indices",[])
		skill_targets[id]=legal
		var card=ui._panel(skill_row,Color("182630"),Color("52606b"),2)
		card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		# One available action should be an obvious compact CTA, not a
		# full-width button with its description on another wasted line.
		var lane:Control=ui._h(card,10) if single_ability else ui._v(card,3)
		var b=ui._button(lane,str(skill.get("name","Атака")),func():
			if epoch==_render_epoch and actions_available and selected_target in skill_targets.get(id,[]):ui._action("manual_step",[selected_target,id],false);refresh_timing()
		,272 if single_ability else 0,42,GOLD)
		b.add_theme_font_size_override("font_size",17)
		if ui.Art!=null and ui.Art.has_method("skill_icon"):
			b.icon=ui.Art.skill_icon(str(acting.get("class_id","warrior")),id,36)
			b.icon_alignment=HORIZONTAL_ALIGNMENT_LEFT
		b.set_meta("skill_id",id)
		b.set_meta("skill_description",str(skill.get("description","")))
		b.set_meta("skill_name",str(skill.get("name","Атака")))
		action_buttons.append(b)
		var description:Label=ui._text(lane,str(skill.get("description","")),14,MUTED,true)
		if single_ability:
			description.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			description.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
		b.tooltip_text=str(skill.get("description",""))
	_refresh_target_skills()
	var commands=ui._h(body,6)
	if timed:
		speed_control=ui._button(commands,"",func():ui._action("set_speed",[1 if int(ui.game.time_scale)==0 else 0],false);refresh_timing(),145,35,TEAL)
		speed_control.set_meta("manual_world_speed",true)
		speed_control.tooltip_text="Весь мир замедлен до ×1 на время ручного боя; после него прежний темп восстановится. Пауза останавливает все часы."
	else:
		var toggle=CheckButton.new();toggle.text="Авто по ходам";toggle.button_pressed=ui.manual_auto_play;toggle.disabled=ui._catching_up();toggle.toggled.connect(ui._set_manual_auto);commands.add_child(toggle)
		for speed in [1,2,4]:
			var b=ui._button(commands,"×%d" % speed,func():ui._set_manual_speed(speed),49,34,TEAL)
			b.toggle_mode=true;b.set_pressed_no_signal(ui.manual_auto_speed==speed)
	auto_control=ui._button(commands,"Завершить автобоем",func():ui._action("manual_auto",[],false);refresh_timing(),200,35,TEAL)
	auto_control.disabled=ui._catching_up() or not manual_wait
	forfeit_control=ui._button(commands,"Сдаться",_confirm_forfeit,106,35,RED)
	forfeit_control.disabled=ui._catching_up() or not manual_wait
	var command_note=ui._text(commands,"60 игровых секунд на решение · затем автобой" if timed else "NPC решают автоматически",14,MUTED,true)
	command_note.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	command_note.tooltip_text="60 игровых секунд на решение, далее автобой; итог в назначенный срок." if timed else "Решения NPC выполняются автоматически; результат боя не предрешён."
	refresh_timing()
	var log:Array=state.get("events",[])
	if not recap.is_empty():
		var own=ui._text(body,"Ваш последний ход · %d · %s"%[recap.round,recap.text],15,TEAL,true)
		if not str(recap.skill).is_empty() and not str(recap.skill) in str(recap.text):
			own.text="Ваш последний ход · %d · %s · %s"%[recap.round,recap.skill,recap.text]
		if recap.lines.size()>1:own.text+=" · +%d событий хода"%(recap.lines.size()-1)
		own.tooltip_text="\n".join(recap.lines);own.set_meta("manual_last_personal_action",recap.event_index)
	if not log.is_empty() and (recap.is_empty() or int(recap.event_index)!=log.size()-1):
		var latest_label:String="Последнее событие"
		if not recap.is_empty() and int(recap.later_events)>0:latest_label="После вашего хода · %d событий"%recap.later_events
		var latest=ui._text(body,latest_label+": "+_event_text(log.back()),14,MUTED,true)
		latest.set_meta("manual_latest_event",log.size()-1)

func refresh_timing()->void:
	if timing_job_id.is_empty() or ui==null or not is_instance_valid(timer_label):return
	var status=Timing.status(ui.game)
	var job:Dictionary=status.get("active",{})
	var same=str(job.get("job_id",""))==timing_job_id
	var waiting=same and job.get("status","")=="manual_wait" and int(job.get("remaining_ms",0))>0 and not status.get("pending_save",false) and str(status.get("clock_error","")).is_empty() and not ui._catching_up()
	var paused=int(ui.game.time_scale)==0
	if not str(status.get("clock_error","")).is_empty():
		timer_label.text="Мир остановлен"
	elif not same or status.get("pending_save",false):
		timer_label.text="Ожидаем подтверждения итога"
	else:
		var remaining=Timing.duration(int(job.get("remaining_ms",0)))
		match str(job.get("status","")):
			"manual_wait":timer_label.text="Решение "+remaining
			"manual_turn":timer_label.text="Следующий ход "+remaining
			"timed":timer_label.text="Итог через "+remaining
			_:timer_label.text="Бой рассчитывается"
		if paused:timer_label.text+=" · пауза"
	timer_label.tooltip_text=timer_label.text+" · только каноническое время."
	timer_bar.visible=waiting
	if waiting:timer_bar.value=float(job.get("remaining_ms",0))/1000.0
	if is_instance_valid(speed_control):
		speed_control.text="Продолжить ×1" if paused else "Ⅱ Пауза · ×1"
		speed_control.disabled=ui._catching_up()
	if is_instance_valid(auto_control):auto_control.disabled=not waiting
	if is_instance_valid(forfeit_control):forfeit_control.disabled=not waiting
	# When Game clears its mirror between turns, stale target/skill buttons
	# must never imply that the next decision is available before its boundary.
	if not waiting:
		actions_available=false
		for button in action_buttons:
			if is_instance_valid(button):button.disabled=true
		for widgets in target_widgets.values():
			for button in widgets:
				if is_instance_valid(button):button.disabled=true
		if is_instance_valid(target_picker):target_picker.disabled=true

func _ability_name(cls:String,id:String)->String:
	if id=="basic":return "Обычная атака"
	if ui.Combat!=null and ui.Combat.has_method("skills"):
		var active=ui.Combat.skills(cls).filter(func(skill):return str(skill.get("type",""))=="active")
		var index=0 if id=="primary" else 1
		if index<active.size():return str(active[index].get("name","Способность"))
	return "Способность"

func _turn_order(choice:Dictionary,valid:Array,available:bool)->void:
	var rows:Array=choice.get("turn_order",[])
	if rows.is_empty():return
	var plate=ui._panel(ui.center,Color("121c25"),Color("554b3c"),2);var bar=ui._h(plate,5)
	var label=ui._v(bar,0)
	ui._text(label,"ИНИЦИАТИВА",14,GOLD)
	ui._text(label,"%d вариантов"%int(choice.get("decision_options_count",0)),13,MUTED).tooltip_text="Прогноз: порядок может измениться из-за гибели, контроля и других событий боя."
	var limit=mini(8,rows.size())
	var epoch:int=_render_epoch
	for i in range(limit):
		var next=rows[i];var index=int(next.get("index",-1));var side=int(next.get("side",0));var stunned=bool(next.get("stunned",false))
		var a:Dictionary={}
		for fighter in state.get("units",[]):
			if int(fighter.get("index",-2))==index:a=fighter;break
		var current=bool(next.get("current",index==int(choice.get("actor_index",-1))))
		var accent=GOLD if current else (TEAL if side==0 else RED)
		var cell=ui._panel(bar,Color("16232d").lerp(accent,.07),accent.darkened(.53),2)
		cell.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN if _duel else Control.SIZE_EXPAND_FILL
		cell.custom_minimum_size.x=200 if _duel else 125
		cell.set_meta("tactic_turn_index",index)
		var h=ui._h(cell,4)
		if not a.is_empty():ui._portrait(h,a,25)
		var info=ui._v(h,0);info.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var name=str(next.get("name",a.get("nick","Боец")))
		var can_target=available and index in valid
		var nick:Control
		if can_target:
			var button=ui._button(info,"%d · %s"%[i+1,name],func():_select_target(index,epoch),0,24,accent)
			button.flat=true;button.size_flags_horizontal=Control.SIZE_EXPAND_FILL;button.add_theme_font_size_override("font_size",14);button.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
			button.toggle_mode=true;button.set_pressed_no_signal(index==selected_target)
			if not target_widgets.has(index):target_widgets[index]=[]
			target_widgets[index].append(button)
			nick=button
		else:
			var title=ui._text(info,"%d · %s"%[i+1,name],15,accent)
			title.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS;nick=title
		var ready:PackedStringArray=[]
		for skill in next.get("ready_skills",[]):ready.append(_ability_name(str(a.get("class_id","warrior")),str(skill)))
		var status="Оглушён" if stunned else ("Текущий ход" if current else ("%d готовых"%ready.size()))
		var icons=ui._h(info,3)
		var line=ui._text(icons,status,13,RED if stunned else MUTED);line.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		if ui.Art!=null and ui.Art.has_method("skill_icon") and not stunned:
			for skill in next.get("ready_skills",[]).slice(0,3):
				var icon=ui._texture(icons,ui.Art.skill_icon(str(a.get("class_id","warrior")),str(skill),24),15,15)
				icon.tooltip_text=_ability_name(str(a.get("class_id","warrior")),str(skill))
		var tip=name+" · "+status
		if next.has("eta"):tip+=" · через "+str(snappedf(float(next.get("eta",0)),.01))+" ед. инициативы (не секунды)"
		if not ready.is_empty():tip+=" · "+", ".join(ready)
		tip+=". Прогноз условный: гибель и контроль меняют инициативу."
		cell.tooltip_text=tip;nick.tooltip_text=tip;line.tooltip_text=tip
	if rows.size()>limit:ui._text(bar,"+%d"%(rows.size()-limit),15,MUTED).tooltip_text="Другие бойцы в очереди; отображены ближайшие."

func _cooldowns(parent:Control,choice:Dictionary,acting:Dictionary)->void:
	var records=choice.get("cooldowns",[])
	if not records is Array or records.is_empty():return
	var bar=ui._h(parent,6)
	ui._text(bar,"ВОССТАНОВЛЕНИЕ",13,MUTED)
	for cd in records:
		if not cd is Dictionary:continue
		var id=str(cd.get("id",""));var count=maxi(0,int(cd.get("actions_remaining",0)));var ready=bool(cd.get("ready",false))
		var name=str(cd.get("name",_ability_name(str(acting.get("class_id","warrior")),id)))
		var card=ui._panel(bar,Color("17242c"),Color("526b65") if ready else Color("4a5357"),1)
		card.size_flags_horizontal=Control.SIZE_EXPAND_FILL;card.set_meta("tactic_cooldown_id",id)
		var row=ui._h(card,5)
		if ui.Art!=null and ui.Art.has_method("skill_icon"):ui._texture(row,ui.Art.skill_icon(str(acting.get("class_id","warrior")),id,28),20,20)
		ui._text(row,name,15,IVORY).size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var status="Готова" if ready else ("Атак до готовности: %d"%count if count>0 else "Не готова")
		var requirement=int(cd.get("rage_required",0))
		if requirement>0 and not ready:status+=" · нужно %d ярости"%requirement
		var info=ui._text(row,status,15,GREEN if ready else GOLD);info.tooltip_text="Фактическая готовность; счётчик показывает оставшиеся собственные атаки до открытия способности. При необходимости действует отдельное требование ярости."

func refresh_catchup()->void:
	if not is_instance_valid(catchup_label):return
	var summary=ui.game.get("offline_summary")
	if summary is Dictionary:catchup_label.text="Мир догоняет %d мин." % int(summary.get("remaining_minutes",0))

func _mass_formation(parent:Control,valid:Array,available:bool,acting:int)->void:
	var body=ui._v(parent,8)
	ui._text(body,"ТАКТИЧЕСКАЯ СХЕМА · %d РЕАЛЬНЫХ БОЙЦОВ" % state.get("units",[]).size(),25,GOLD)
	var split=ui._h(body,11)
	var units=state.get("units",[])
	var epoch:int=_render_epoch
	for side in [0,1]:
		var card=ui._panel(split,Color("132633"),TEAL if side==0 else RED,8)
		card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var col=ui._v(card,5)
		var roster:Array=[]
		var alive=0;var total_hp=0;var max_hp=0
		for a in units:
			if int(a.get("side",0))!=side:continue
			roster.append(a);alive+=1 if int(a.get("hp",0))>0 else 0;total_hp+=int(a.get("hp",0));max_hp+=int(a.get("max_hp",0))
		ui._text(col,("СОЮЗНИКИ" if side==0 else "ПРОТИВНИКИ")+" · %d/%d живых · HP %s/%s" % [alive,roster.size(),ui._fmt(total_hp),ui._fmt(max_hp)],19,TEAL if side==0 else RED,true)
		var grid=GridContainer.new();grid.columns=10 if roster.size()>18 else 4;grid.add_theme_constant_override("h_separation",4);grid.add_theme_constant_override("v_separation",4);col.add_child(grid)
		roster.sort_custom(func(a,b):
			if int(a.get("formation_row",0))!=int(b.get("formation_row",0)):return int(a.get("formation_row",0))<int(b.get("formation_row",0))
			return int(a.get("formation_col",0))<int(b.get("formation_col",0)))
		for a in roster:
			var idx=int(a.get("index",-1));var health=int(a.get("hp",0));var edge=GOLD if idx==selected_target else (TEAL if idx==acting else Color("3b6878"))
			var unit_card=ui._panel(grid,Color("172e3b") if health>0 else Color("1b2028"),edge,3);unit_card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
			var v=ui._v(unit_card,1)
			var row=ui._h(v,3);row.alignment=BoxContainer.ALIGNMENT_CENTER;ui._portrait(row,a,31)
			var nick=ui._button(v,str(a.get("nick","?")),func():_select_target(idx,epoch),55,26,IVORY if health>0 else MUTED)
			nick.size_flags_horizontal=Control.SIZE_EXPAND_FILL;nick.add_theme_font_size_override("font_size",13);nick.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
			nick.tooltip_text="%s · уровень %d · ряд %d · позиция %d · HP %d/%d · %s" % [a.get("nick","?"),a.get("level",1),int(a.get("formation_row",0))+1,int(a.get("formation_col",0))+1,health,a.get("max_hp",0),", ".join(a.get("effects",[]))]
			if a.has("gear_score"):nick.tooltip_text+=" · ГС %s" % ui._fmt(a.gear_score)
			if a.has("power"):nick.tooltip_text+=" · Мощь %s" % ui._fmt(a.power)
			if a.has("rage"):nick.tooltip_text+=" · Ярость %d/%d" % [a.rage,a.get("rage_max",3)]
			if bool(a.get("exposed",false)):nick.tooltip_text+=" · Уязвимость"
			if bool(a.get("aim_active",false)):nick.tooltip_text+=" · Прицел: %s (%d атак)"%[a.get("aim_target_name",""),a.get("aim_actions_left",0)]
			if side==1 and health>0 and idx not in valid:nick.tooltip_text+=" · Защищён линией: нет доступной способности."
			nick.disabled=not available or idx not in valid;nick.toggle_mode=true;nick.set_pressed_no_signal(idx==selected_target)
			if idx in valid:
				if not target_widgets.has(idx):target_widgets[idx]=[]
				target_widgets[idx].append(nick)
			var hp=ProgressBar.new();hp.max_value=maxi(1,int(a.get("max_hp",1)));hp.value=maxi(0,health);hp.show_percentage=false;hp.custom_minimum_size.y=7;v.add_child(hp)
			var label=ui._text(v,"%d/%d" % [health,a.get("max_hp",0)],10,IVORY);label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			if not a.get("effects",[]).is_empty():label.tooltip_text=", ".join(a.get("effects",[]))

func _put_side(scene:Control,units:Array,side:int,valid:Array,available:bool,acting:int)->void:
	var count=units.size()
	var epoch:int=_render_epoch
	for i in range(count):
		var a=units[i]
		var id=int(a.get("index",i))
		var cols=mini(3,count)
		var col=i%cols
		var row=i/cols
		var base_x=.16 if side==0 else .60
		var spacing_x=.115
		var x=base_x+col*spacing_x
		if count==1:x=.24 if side==0 else .76
		var y=.30 if count<=3 else .22+row*.30
		var card=Control.new()
		card.anchor_left=x-.075
		card.anchor_right=x+.075
		card.anchor_top=y
		card.anchor_bottom=y+(.48 if count<=3 else .39)
		card.mouse_filter=Control.MOUSE_FILTER_IGNORE
		scene.add_child(card)
		var sprite=TextureRect.new()
		sprite.texture=ui.Art.sprite(a,300,int(a.get("avatar",0))) if ui.Art!=null else null
		sprite.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		sprite.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sprite.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
		sprite.anchor_left=0
		sprite.anchor_right=1
		sprite.anchor_top=.22
		sprite.anchor_bottom=1.0
		sprite.mouse_filter=Control.MOUSE_FILTER_IGNORE
		if int(a.get("hp",0))<=0:sprite.modulate=Color(.42,.42,.49,.5)
		card.add_child(sprite)
		var info=VBoxContainer.new()
		info.anchor_left=0
		info.anchor_right=1
		info.anchor_top=0
		info.anchor_bottom=.30
		info.add_theme_constant_override("separation",1)
		info.mouse_filter=Control.MOUSE_FILTER_IGNORE
		card.add_child(info)
		var name=ui._text(info,str(a.get("nick","?")),15,TEAL if id==acting else (GREEN if side==0 else RED))
		name.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		name.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
		name.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var hp=ProgressBar.new()
		hp.max_value=maxi(1,int(a.get("max_hp",1)))
		hp.value=maxi(0,int(a.get("hp",0)))
		hp.show_percentage=false
		hp.custom_minimum_size.y=10
		hp.mouse_filter=Control.MOUSE_FILTER_IGNORE
		hp.add_theme_stylebox_override("fill",ui._style(Color("469f79") if side==0 else Color("af534d"),GREEN if side==0 else RED,1,0))
		info.add_child(hp)
		var effects=a.get("effects",[])
		if not effects.is_empty():
			var effect=ui._text(info,", ".join(effects),10,TEAL,true);effect.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER;effect.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var hptext=ui._text(info,"%d/%d" % [a.get("hp",0),a.get("max_hp",0)]+(" · Щит %d" % a.get("shield",0) if a.get("shield",0)>0 else ""),12,IVORY)
		hptext.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		hptext.mouse_filter=Control.MOUSE_FILTER_IGNORE
		if id in valid:
			var select=Button.new()
			select.flat=true
			select.toggle_mode=true
			select.set_pressed_no_signal(id==selected_target)
			select.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			select.disabled=not available
			select.tooltip_text="Выбрать цель: "+str(a.get("nick","?"))
			select.add_theme_stylebox_override("normal",StyleBoxEmpty.new())
			select.add_theme_stylebox_override("hover",ui._style(Color(.2,.8,.9,.09),TEAL,2,0))
			select.add_theme_stylebox_override("pressed",ui._style(Color(.2,.8,.9,.10),GOLD,3,0))
			select.pressed.connect(func():_select_target(id,epoch))
			card.add_child(select)
			if not target_widgets.has(id):target_widgets[id]=[]
			target_widgets[id].append(select)

func _select_target(id:int,epoch:int=-1)->void:
	if epoch>=0 and epoch!=_render_epoch:return
	if not actions_available or not legal_targets.has(id):return
	selected_target=id
	if is_instance_valid(target_picker) and id in target_options:target_picker.select(target_options.find(id))
	if is_instance_valid(visual) and visual.has_method("set_target"):visual.set_target(id)
	for key in target_widgets:
		for button in target_widgets[key]:
			if is_instance_valid(button):button.set_pressed_no_signal(int(key)==id)
	if is_instance_valid(selected_label):
		selected_label.text="ЦЕЛЬ"
		selected_label.tooltip_text=_choice_title()
		selected_label.set_meta("manual_selected_target",id)
	if is_instance_valid(target_detail):target_detail.text=_target_details()
	_refresh_target_card()
	_refresh_target_skills()

func _refresh_target_card()->void:
	if _target_card.is_empty():return
	var row:Dictionary={}
	# The unit row carries actual appearance, side and class, while the legal
	# selected target row is the source of the decision detail.
	for unit in state.get("units",[]):
		if int(unit.get("index",-1))==selected_target:row=unit;break
	CombatantCard.present(ui,_target_card,row)

func _refresh_target_skills()->void:
	var choice:Dictionary=state.get("choice",{})
	for b in action_buttons:
		if not is_instance_valid(b):continue
		var id:String=str(b.get_meta("skill_id",""))
		var legal:bool=selected_target in skill_targets.get(id,[])
		var recommended:bool=legal and selected_target==int(choice.get("recommended_target",-1)) and id==str(choice.get("recommended_skill",""))
		b.disabled=not actions_available or ui.manual_auto_play or ui._catching_up() or not legal
		b.set_meta("manual_recommended_pair",recommended)
		b.text=("✓ " if recommended else "")+str(b.get_meta("skill_name","Атака"))
		var accent:Color=GREEN if recommended else GOLD
		b.add_theme_color_override("font_color",accent);ui._button_skin(b,accent)
		b.tooltip_text=("Рекомендация движка для этой цели. " if recommended else "")+str(b.get_meta("skill_description",""))
		if not legal:b.tooltip_text="Цель защищена от этой способности. Выберите доступную цель или дальний навык."

func _target_tooltip(target:Dictionary)->String:
	var idx:int=int(target.get("index",-1))
	var skills:PackedStringArray=[]
	for skill in state.get("choice",{}).get("skills",[]):
		if str(skill.get("id","")) in legal_targets.get(idx,[]):skills.append(str(skill.get("name","")))
	var text:String="%s · HP %d/%d · Щит %d"%[target.get("nick","Цель"),target.get("hp",0),target.get("max_hp",0),target.get("shield",0)]
	if not target.get("effects",[]).is_empty():text+="\n"+", ".join(target["effects"])
	text+="\n"+("Защищён линией: нет доступной способности." if skills.is_empty() else "Доступно: "+", ".join(skills))
	return text

func _target_details()->String:
	for t in targets:
		if int(t.get("index",-1))!=selected_target:continue
		var parts:PackedStringArray=["Щит: %d"%int(t.get("shield",0))]
		if not _duel and t.has("gear_score"):parts.append("ГС "+ui._fmt(t.gear_score))
		if t.has("power"):parts.append("Мощь "+ui._fmt(t.power))
		var effects:Array=t.get("effects",[])
		if not effects.is_empty():parts.append("Эффекты: "+", ".join(effects))
		var names:PackedStringArray=[]
		for skill in state.get("choice",{}).get("skills",[]):
			if str(skill.get("id","")) in legal_targets.get(selected_target,[]):names.append(str(skill.get("name","")))
		if not _duel and not names.is_empty():parts.append("Доступно: "+", ".join(names))
		return " · ".join(parts)
	return "Нет доступной цели."

func _choice_title()->String:
	return "Ход: %s%s · цель: %s" % [acting_name," ("+acting_class+")" if not acting_class.is_empty() else "",_target_name()]

func _target_name()->String:
	for t in targets:
		if int(t.get("index",-1))==selected_target:
			var title="%s · HP %d/%d" % [t.get("nick","Цель"),t.get("hp",0),t.get("max_hp",0)]
			return title
	return "не выбрана"

func _event_text(event)->String:
	if not event is Dictionary:return str(event)
	if event.has("text"):return str(event.text)
	var actor_name="Боец"
	var target_name="цель"
	for unit in state.get("units",[]):
		if int(unit.get("index",-1))==int(event.get("actor",-2)):actor_name=str(unit.get("nick","Боец"))
		if int(unit.get("index",-1))==int(event.get("target",-2)):target_name=str(unit.get("nick","Цель"))
	var amount=event.get("damage",event.get("amount",0))
	var kind=str(event.get("kind",event.get("type","действие")))
	return "%s → %s · %s%s" % [actor_name,target_name,kind," · %s" % amount if int(amount)>0 else ""]

func _confirm_forfeit()->void:
	var dialog=ConfirmationDialog.new()
	dialog.title="Сдаться в бою?"
	dialog.dialog_text="Сражение будет завершено поражением, а потраченная энергия не вернётся. В войне или арене также изменится настоящий рейтинг."
	dialog.ok_button_text="Сдаться"
	dialog.cancel_button_text="Продолжить"
	dialog.confirmed.connect(func():ui._action("manual_forfeit",[],false);refresh_timing();dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	ui.add_child(dialog)
	dialog.popup_centered(Vector2i(530,210))
