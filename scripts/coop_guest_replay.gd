extends VBoxContainer
## Read-only guest replay surface. Owns only a locally authorized completed
## presentation. Networking, save proof, authenticated request and revocation
## live in CoopSession. No Game, Scheduler, world speed or combat mutation.
signal requested(reference:Dictionary)
const Render=preload("res://scripts/coop_battle_render.gd")
const TeamView=preload("res://scripts/team_battle_view.gd")
var _reference:Dictionary={}
var _opened_ref:Dictionary={}
var _opened:Dictionary={}
var _blocked:bool=true
var _awaiting:bool=false
var _battle:TeamView
var _content:VBoxContainer
var _stats:VBoxContainer
var _action:Button
var _status:Label
var _controls:HBoxContainer
var _progress:Label
var _speed:OptionButton
var _skip:Button
var _local_speed:float=1.0

func _ready()->void:
	_ensure()
	_refresh()

func _ensure()->void:
	if is_instance_valid(_content):return
	var heading:=Label.new();heading.text="Запись последнего боя"
	heading.add_theme_font_size_override("font_size",22);add_child(heading)
	var row:=HBoxContainer.new();add_child(row)
	_action=Button.new();_action.text="Открыть запись";row.add_child(_action)
	_action.pressed.connect(_request_or_replay)
	_status=Label.new();_status.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;_status.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.add_child(_status)
	_controls=HBoxContainer.new();add_child(_controls)
	var speed_text:=Label.new();speed_text.text="Скорость повтора";_controls.add_child(speed_text)
	_speed=OptionButton.new();_controls.add_child(_speed)
	for n in [1,2,4,8,16]:_speed.add_item("%d×"%n,n)
	_speed.item_selected.connect(func(i:int):
		_local_speed=float(_speed.get_item_id(i))
		if is_instance_valid(_battle):_battle.set_speed(_local_speed))
	_skip=Button.new();_skip.text="К итогам";_controls.add_child(_skip)
	_skip.pressed.connect(func():
		if is_instance_valid(_battle):_battle.skip())
	_progress=Label.new();_progress.size_flags_horizontal=Control.SIZE_EXPAND_FILL;_controls.add_child(_progress)
	_content=VBoxContainer.new();_content.size_flags_horizontal=Control.SIZE_EXPAND_FILL;add_child(_content)
	_stats=VBoxContainer.new();_stats.size_flags_horizontal=Control.SIZE_EXPAND_FILL;add_child(_stats)
	_controls.hide()

func _drop_battle()->void:
	if is_instance_valid(_battle):
		# Remove before freeing so stale private frame/score/HP never remains
		# visible through a deferred UI tick. Instance-bound tweens die with it.
		_battle.hide()
		if _battle.get_parent()!=null:_battle.get_parent().remove_child(_battle)
		_battle.queue_free()
	_battle=null
	if is_instance_valid(_stats):
		for child in _stats.get_children():
			_stats.remove_child(child);child.queue_free()
	if is_instance_valid(_controls):_controls.hide()

func _clear_packet()->void:
	_drop_battle();_opened_ref.clear();_opened.clear();_awaiting=false

func _refresh()->void:
	_ensure()
	_action.disabled=_blocked or _reference.is_empty() or _awaiting
	_action.text="Повторить" if not _opened.is_empty() and _opened_ref==_reference else "Открыть запись"
	if _blocked:_status.text="Ожидается подтверждённое сохранение."
	elif _reference.is_empty():_status.text="Нет доступной подтверждённой записи боя."
	elif _awaiting:_status.text="Запрашивается точная запись у хоста…"
	else:_status.text="Подтверждённая запись · %d событий"%int(_reference["event_count"])

## Called on every authoritative snapshot/cache change (including revocation
## while this panel is mounted). Empty, malformed, changed or custody-blocked
## reference purges the previous replay, its actual roster and score counters.
func apply_reference(reference:Dictionary,blocked:bool=false)->void:
	var safe:Dictionary=reference.duplicate(true) if not blocked and Render.valid_manifest(reference) else {}
	if blocked or safe!=_reference:_clear_packet()
	_reference=safe;_blocked=blocked
	_refresh()

## For Session failure or a denied/expired request. No fallback to a fake
## replay or old cached packet.
func request_failed()->void:
	_awaiting=false;_clear_packet();_refresh()
	if not _blocked and not _reference.is_empty():_status.text="Запись не подтверждена хостом. Обновите список."

func _request_or_replay()->void:
	if _blocked or _reference.is_empty():return
	if not _opened.is_empty() and _opened_ref==_reference:
		_start_view();return
	if _awaiting:return
	_awaiting=true;_refresh()
	requested.emit(_reference.duplicate(true))

## Only call this with the actual authenticated host response and its exact
## accepted current reference, never a locally assembled combat result.
func show_packet(attachment:Variant,receipt:Dictionary,recipient_id:String,reference:Dictionary)->bool:
	if _blocked or _reference.is_empty() or reference!=_reference or not receipt.get("result") is Dictionary or receipt["result"].get("render_ref")!=_reference:return false
	if _opened_ref==_reference and not _opened.is_empty():return true
	var opened:Dictionary=Render.open_confirmed(attachment,receipt,recipient_id)
	if opened.get("ok")!=true or opened.get("renderer")!="team_battle_view" or not opened.get("view") is Dictionary:
		request_failed();return false
	_opened=opened["view"];_opened_ref=_reference.duplicate(true);_awaiting=false
	_start_view();return true

func _start_view()->void:
	if _blocked or _opened.is_empty() or _opened_ref!=_reference:return
	_ensure();_drop_battle()
	var battle=TeamView.new()
	battle.custom_minimum_size=Vector2(0,440)
	battle.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_battle=battle;_content.add_child(battle)
	_controls.show();_skip.disabled=false;_progress.text="0 / %d"%int(_reference["event_count"])
	battle.visible_events_changed.connect(func(count:int,terminal:bool):
		if _battle!=battle or _blocked or _opened_ref!=_reference:return
		_progress.text="%d / %d"%[count,int(_reference["event_count"])]
		_skip.disabled=terminal)
	battle.finished.connect(func():
		if _battle==battle and not _blocked and _opened_ref==_reference:_show_stats())
	battle.set_speed(_local_speed)
	battle.play(_opened)
	_refresh()

func _cell(grid:GridContainer,txt:String,width:int=68,tone:Color=Color("#eaf3f1"))->Label:
	var label:=Label.new();label.text=txt;label.custom_minimum_size.x=width
	label.add_theme_color_override("font_color",tone);grid.add_child(label);return label

# Detailed genuine completed combat counters (never inferred from FX).
# No report before replay ends/skip; no private actor/profile/equipment
# IDs. The actual viewer_side sets which side is the user's, not side 0.
func _show_stats()->void:
	if _opened_ref!=_reference or not is_instance_valid(_stats):return
	for child in _stats.get_children():
		_stats.remove_child(child);child.queue_free()
	var side:int=int(_opened["viewer_side"])
	var overall:=Label.new()
	var dmg_key:String="a_damage" if side==0 else "b_damage"
	var heal_key:String="a_healing" if side==0 else "b_healing"
	overall.text="%s · Урон стороны: %d · Лечение: %d"%["Победа" if _opened["viewer_won"] else "Поражение",int(_opened[dmg_key]),int(_opened[heal_key])]
	overall.add_theme_color_override("font_color",Color("#e5c783") if _opened["viewer_won"] else Color("#e79b91"));_stats.add_child(overall)
	var scroll:=ScrollContainer.new();scroll.custom_minimum_size.y=clampf(float(_opened["scoreboard"].size())*28.0+38.0,95.0,310.0)
	scroll.size_flags_horizontal=Control.SIZE_EXPAND_FILL;_stats.add_child(scroll)
	var grid:=GridContainer.new();grid.columns=9;grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL;scroll.add_child(grid)
	for pair in [["Сторона / боец",188],["ГС",70],["HP итог",118],["Урон",80],["ДПС",70],["Танк",80],["Щиты",80],["Крит",58],["Контр.",60]]:
		_cell(grid,str(pair[0]),int(pair[1]),Color("#e5c783"))
	var seconds:float=maxf(.001,float(_opened["canonical_duration_ms"])/1000.0)
	for row in _opened["scoreboard"]:
		var unit:Dictionary=_opened["units"][int(row["index"])]
		var friendly:bool=row["side"]==side
		var cell:=_cell(grid,("Свой · " if friendly else "Соп. · ")+str(row["nick"]),188,Color("#78d8cd") if friendly else Color("#e79b91"))
		cell.tooltip_text="Лечение %d · Поглощено %d · Получено урона %d · Попадания %d · Промахи %d · Устранения %d"%[int(row["healing"]),int(row["shield_absorbed"]),int(row["damage_taken"]),int(row["hits"]),int(row["misses"]),int(row["kills"])]
		_cell(grid,str(row.get("gear_score","—")),70)
		_cell(grid,"%d/%d"%[int(unit["hp"]),int(unit["max_hp"])],118)
		_cell(grid,str(row["damage"]),80)
		_cell(grid,str(roundi(float(row["damage"])/seconds)),70)
		_cell(grid,str(row["tanking"]),80)
		_cell(grid,str(row["shield_granted"]),80)
		_cell(grid,str(row["crits"]),58)
		_cell(grid,str(row["cc_turns"]),60)
