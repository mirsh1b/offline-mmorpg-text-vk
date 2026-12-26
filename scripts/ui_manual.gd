extends RefCounted

# Manual mode consumes only the live Combat snapshot and permitted choices.
const GOLD=Color("e4c28a")
const IVORY=Color("eee9df")
const MUTED=Color("adb8bd")
const GREEN=Color("9cd09b")
const RED=Color("ea9b8a")
const TEAL=Color("7dc5c8")
var ui
var selected_target:int=-1
var targets:Array=[]
var state:Dictionary={}
var action_buttons:Array[Button]=[]
var skill_targets:Dictionary={}
var selected_label:Label
var acting_name="Герой"
var acting_class=""
var actions_available=false
var target_widgets:Dictionary={}
var target_picker:OptionButton
var target_options:Array[int]=[]
var mass_visual=true
var visual:Control
var catchup_label:Label

func render(owner,snapshot:Dictionary)->void:
	ui=owner
	state=snapshot
	if state.is_empty():return
	var choice=state.get("choice",{})
	targets=choice.get("targets",[])
	var valid:Array=[]
	for t in targets:valid.append(int(t.get("index",-1)))
	if selected_target not in valid:selected_target=int(choice.get("recommended_target",valid.front() if not valid.is_empty() else -1))
	var mass=state.get("units",[]).size()>12
	var header=ui._h(ui.center,8)
	var title=str(state.get("context",{}).get("title","Пошаговое сражение"))
	ui._text(header,title,29,GOLD,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	ui._text(header,"ХОД %02d" % int(state.get("turn",state.get("rounds",state.get("events",[]).size()+1))),22,TEAL)
	var available=bool(choice.get("waiting",state.get("waiting",false))) and not ui._catching_up() and not ui.manual_auto_play
	actions_available=available
	var mode=ui._text(header,"АВТОХОДЫ" if ui.manual_auto_play else "РУЧНОЙ РЕЖИМ",16,GOLD)
	if mass:
		for view in [true,false]:
			var button=ui._button(header,"Поле боя" if view else "Тактика 3×10",func():mass_visual=view;ui._render_center(true),130,36,TEAL)
			button.toggle_mode=true;button.set_pressed_no_signal(mass_visual==view)
		if mass_visual:ui._text(header,"Колесо мыши · масштаб",14,MUTED)
	catchup_label=null
	if ui._catching_up():
		catchup_label=ui._text(header,"",16,TEAL)
		refresh_catchup()
	var field=ui._panel(ui.center,Color("18242d"),Color("5a6156"),3)
	# Reserve room for the actual skill descriptions, target and action dock
	# even when rage becomes available; keep every action visible in 1080p.
	var logical_height=maxf(980.0,ui.center_scroll.size.y)
	var field_height=clampi(int(logical_height)-338,560,710)
	field.custom_minimum_size.y=field_height
	target_widgets.clear()
	var script=load("res://scripts/battle_view.gd")
	visual=script.new() if script!=null and (not mass or mass_visual) else null
	if mass and (not mass_visual or not is_instance_valid(visual)):
		field.custom_minimum_size.y=420
		_mass_formation(field,valid,available,int(choice.get("actor_index",-1)))
	elif is_instance_valid(visual) and visual.has_method("show_snapshot"):
		visual.custom_minimum_size.y=field_height
		visual.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		field.add_child(visual)
		visual.show_snapshot(state)
		if visual.has_method("set_target"):visual.set_target(selected_target)
		if visual.has_signal("target_selected"):visual.target_selected.connect(func(index):
			if available and int(index) in valid:_select_target(int(index))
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
	var choice_box=ui._panel(ui.center,Color("1b2932"),Color("5a6156"),5)
	var body=ui._v(choice_box,4)
	var acting={}
	for unit in state.get("units",[]):
		if int(unit.get("index",-1))==int(choice.get("actor_index",-2)):acting=unit;break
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
	var chooser=ui._h(body,5)
	selected_label=ui._text(chooser,_choice_title(),18,TEAL,true)
	selected_label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	target_picker=null
	target_options.clear()
	if targets.size()>8:
		target_picker=OptionButton.new()
		target_picker.custom_minimum_size.x=300
		target_picker.disabled=not available
		for t in targets:
			var idx=int(t.get("index",-1));target_options.append(idx)
			target_picker.add_item("%s · HP %d/%d" % [t.get("nick","Цель"),t.get("hp",0),t.get("max_hp",0)])
		target_picker.select(maxi(0,target_options.find(selected_target)))
		target_picker.item_selected.connect(func(index):_select_target(target_options[index]))
		chooser.add_child(target_picker)
		var recommended=int(choice.get("recommended_target",-1))
		if recommended in target_options:
			var b=ui._button(chooser,"Рекомендация движка",func():_select_target(recommended),160,34,TEAL);b.disabled=not available
	else:
		for t in targets:
			var idx=int(t.get("index",-1))
			var b=ui._button(chooser,str(t.get("nick","Цель")),func():_select_target(idx),0,34,TEAL)
			b.disabled=not available;b.toggle_mode=true;b.set_pressed_no_signal(idx==selected_target);b.set_meta("target_index",idx)
			if not target_widgets.has(idx):target_widgets[idx]=[]
			target_widgets[idx].append(b)

	var skill_row=ui._h(body,7)
	action_buttons.clear()
	skill_targets.clear()
	for skill in choice.get("skills",[]):
		var id=str(skill.get("id","basic"))
		var legal:Array=skill.get("target_indices",valid)
		skill_targets[id]=legal
		var card=ui._panel(skill_row,Color("1b2932"),Color("485954"),4)
		card.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var v=ui._v(card,3)
		var b=ui._button(v,str(skill.get("name","Атака")),func():
			if selected_target in skill_targets.get(id,[]):ui._action("manual_step",[selected_target,id],false)
		,0,43,GREEN if id==str(choice.get("recommended_skill","")) else GOLD)
		if ui.Art!=null and ui.Art.has_method("skill_icon"):
			b.icon=ui.Art.skill_icon(str(acting.get("class_id","warrior")),id,36)
			b.icon_alignment=HORIZONTAL_ALIGNMENT_LEFT
		b.set_meta("skill_id",id)
		b.set_meta("skill_description",str(skill.get("description","")))
		b.disabled=not available or selected_target not in legal
		b.tooltip_text="Эта способность недоступна для выбранной цели." if selected_target not in legal else str(skill.get("description",""))
		action_buttons.append(b)
		ui._text(v,str(skill.get("description","")),14,MUTED,true)
	var commands=ui._h(body,6)
	var toggle=CheckButton.new();toggle.text="Авто по ходам";toggle.button_pressed=ui.manual_auto_play;toggle.disabled=ui._catching_up();toggle.toggled.connect(ui._set_manual_auto);commands.add_child(toggle)
	for speed in [1,2,4]:
		var b=ui._button(commands,"×%d" % speed,func():ui._set_manual_speed(speed),49,34,TEAL)
		b.toggle_mode=true;b.set_pressed_no_signal(ui.manual_auto_speed==speed)
	var auto=ui._button(commands,"Завершить автобоем",func():ui._action("manual_auto",[],false),200,39,TEAL)
	auto.disabled=ui._catching_up()
	var quit=ui._button(commands,"Сдаться",_confirm_forfeit,106,39,RED)
	quit.disabled=ui._catching_up()
	ui._text(commands,"Решения NPC выполняются автоматически; результат боя не предрешён.",15,MUTED,true).size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var log:Array=state.get("events",[])
	if not log.is_empty():ui._text(body,"Последнее действие: "+_event_text(log.back()),14,MUTED,true)

func refresh_catchup()->void:
	if not is_instance_valid(catchup_label):return
	var summary=ui.game.get("offline_summary")
	if summary is Dictionary:catchup_label.text="Мир догоняет %d мин." % int(summary.get("remaining_minutes",0))

func _mass_formation(parent:Control,valid:Array,available:bool,acting:int)->void:
	var body=ui._v(parent,8)
	ui._text(body,"ТАКТИЧЕСКАЯ СХЕМА · %d РЕАЛЬНЫХ БОЙЦОВ" % state.get("units",[]).size(),25,GOLD)
	var split=ui._h(body,11)
	var units=state.get("units",[])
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
			var nick=ui._button(v,str(a.get("nick","?")),func():_select_target(idx),55,26,IVORY if health>0 else MUTED)
			nick.size_flags_horizontal=Control.SIZE_EXPAND_FILL;nick.add_theme_font_size_override("font_size",13);nick.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
			nick.tooltip_text="%s · уровень %d · ряд %d · позиция %d · HP %d/%d · %s" % [a.get("nick","?"),a.get("level",1),int(a.get("formation_row",0))+1,int(a.get("formation_col",0))+1,health,a.get("max_hp",0),", ".join(a.get("effects",[]))]
			if a.has("gear_score"):nick.tooltip_text+=" · ГС %s" % ui._fmt(a.gear_score)
			if a.has("power"):nick.tooltip_text+=" · Мощь %s" % ui._fmt(a.power)
			if a.has("rage"):nick.tooltip_text+=" · Ярость %d/%d" % [a.rage,a.get("rage_max",3)]
			if bool(a.get("exposed",false)):nick.tooltip_text+=" · Уязвимость"
			nick.disabled=not available or idx not in valid;nick.toggle_mode=true;nick.set_pressed_no_signal(idx==selected_target)
			if idx in valid:
				if not target_widgets.has(idx):target_widgets[idx]=[]
				target_widgets[idx].append(nick)
			var hp=ProgressBar.new();hp.max_value=maxi(1,int(a.get("max_hp",1)));hp.value=maxi(0,health);hp.show_percentage=false;hp.custom_minimum_size.y=7;v.add_child(hp)
			var label=ui._text(v,"%d/%d" % [health,a.get("max_hp",0)],10,IVORY);label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			if not a.get("effects",[]).is_empty():label.tooltip_text=", ".join(a.get("effects",[]))

func _put_side(scene:Control,units:Array,side:int,valid:Array,available:bool,acting:int)->void:
	var count=units.size()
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
			select.pressed.connect(func():_select_target(id))
			card.add_child(select)
			if not target_widgets.has(id):target_widgets[id]=[]
			target_widgets[id].append(select)

func _select_target(id:int)->void:
	selected_target=id
	if is_instance_valid(target_picker) and id in target_options:target_picker.select(target_options.find(id))
	if is_instance_valid(visual) and visual.has_method("set_target"):visual.set_target(id)
	for key in target_widgets:
		for button in target_widgets[key]:
			if is_instance_valid(button):button.set_pressed_no_signal(int(key)==id)
	if is_instance_valid(selected_label):selected_label.text=_choice_title()
	for b in action_buttons:
		if is_instance_valid(b):
			var legal:Array=skill_targets.get(str(b.get_meta("skill_id","")),[])
			b.disabled=not actions_available or ui.manual_auto_play or ui._catching_up() or id not in legal
			b.tooltip_text="Эта способность недоступна для выбранной цели." if id not in legal else str(b.get_meta("skill_description",""))

func _choice_title()->String:
	return "Ход: %s%s · цель: %s" % [acting_name," ("+acting_class+")" if not acting_class.is_empty() else "",_target_name()]

func _target_name()->String:
	for t in targets:
		if int(t.get("index",-1))==selected_target:
			var title="%s · HP %d/%d" % [t.get("nick","Цель"),t.get("hp",0),t.get("max_hp",0)]
			if t.has("gear_score"):title+=" · ГС %s" % ui._fmt(t.gear_score)
			if t.has("power"):title+=" · Мощь %s" % ui._fmt(t.power)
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
	dialog.confirmed.connect(func():ui._action("manual_forfeit",[],false);dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	ui.add_child(dialog)
	dialog.popup_centered(Vector2i(530,210))
