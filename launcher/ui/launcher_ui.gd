extends Control
## The presentation layer only. Downloading, verification, installation,
## launch and replacing the running executable belong to the updater module.

const LauncherStyle=preload("res://ui/launcher_theme.gd")
const BACKDROP=preload("res://assets/art/volcano.png")
const GUARDIAN=preload("res://assets/art/guardian.png")
const CREST=preload("res://assets/art/crest.svg")
const UPDATER_PATH="res://updater/launcher_updater.gd"

var updater:Node
var updater_script:Script
var snapshot:Dictionary={}
var progress_tick:int=0
var progress_previous:int=0
var measured_speed:int=0
var main_stack:VBoxContainer
var body:HBoxContainer
var hero_panel:PanelContainer
var news_panel:PanelContainer
var control_panel:PanelContainer
var footer_panel:PanelContainer
var beta_badge:PanelContainer
var network_badge:PanelContainer
var network_label:Label
var status_label:Label
var status_detail:Label
var installed_game:Label
var available_game:Label
var installed_launcher:Label
var available_launcher:Label
var news_title:Label
var news_text:Label
var progress:ProgressBar
var bytes_label:Label
var speed_label:Label
var progress_state_label:Label
var play_button:Button
var old_play_button:Button
var game_button:Button
var launcher_button:Button
var retry_button:Button
var cancel_button:Button
var install_path_label:Label

func _ready()->void:
	# A self-update helper invocation must not create/initialize a second
	# launcher window or start a competing download.
	hide()
	if ResourceLoader.exists(UPDATER_PATH):
		updater_script=load(UPDATER_PATH)
		if updater_script!=null and updater_script.has_method("handle_helper_startup") and updater_script.handle_helper_startup():return
	theme=LauncherStyle.make_theme()
	texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	get_window().min_size=Vector2i(1050,590)
	_build_ui()
	_render_state({"state":"starting","network":"unknown","launcher_version":_local_version()})
	show()
	call_deferred("_connect_updater")
	var qa_args=OS.get_cmdline_user_args()
	if OS.has_feature("rubezh_launcher_qa") and (qa_args.has("--launcher-capture") or qa_args.has("--launcher-layout-check")):
		var qa=load("res://ui/qa/launcher_capture.gd")
		if qa!=null:qa.capture(self)

func _is_beta()->bool:
	return OS.has_feature("rubezh_launcher_beta")

func _local_version()->String:
	return str(ProjectSettings.get_setting_with_override("application/config/version"))

func _text(parent:Node,value:String="",font_size:int=17,color:Color=LauncherStyle.WHITE,bold:bool=false,wrap:bool=false,serif:bool=false)->Label:
	var label:=Label.new()
	label.text=value
	label.add_theme_font_override("font",LauncherStyle.TITLE_FONT if serif else (LauncherStyle.BOLD_FONT if bold else LauncherStyle.BODY_FONT))
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",color)
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	if wrap:
		label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
		label.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	parent.add_child(label)
	return label

func _stack(parent:Node,gap:int=8)->VBoxContainer:
	var node:=VBoxContainer.new()
	node.add_theme_constant_override("separation",gap)
	parent.add_child(node)
	return node

func _row(parent:Node,gap:int=8)->HBoxContainer:
	var node:=HBoxContainer.new()
	node.add_theme_constant_override("separation",gap)
	parent.add_child(node)
	return node

func _panel(parent:Node,fill:Color,edge:Color,padding:int=13,radius:int=5,border:int=1)->PanelContainer:
	var p:=PanelContainer.new()
	p.add_theme_stylebox_override("panel",LauncherStyle.box(fill,edge,radius,padding,border))
	parent.add_child(p)
	return p

func _anchor_texture(parent:Control,tex:Texture2D,stretch:int)->TextureRect:
	var rect:=TextureRect.new()
	rect.texture=tex
	rect.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode=stretch
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	rect.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(rect)
	return rect

func _divider(parent:Node,color:Color=LauncherStyle.LINE)->ColorRect:
	var line:=ColorRect.new()
	line.color=color
	line.custom_minimum_size.y=1
	line.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	line.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(line)
	return line

func _spacer(parent:Node)->Control:
	var node:=Control.new()
	node.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	node.mouse_filter=Control.MOUSE_FILTER_IGNORE
	parent.add_child(node)
	return node

func _button(parent:Node,label:String,height:int,variant:String,method:String)->Button:
	var b:=Button.new()
	b.text=label
	b.custom_minimum_size.y=height
	b.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	b.disabled=true
	LauncherStyle.set_button(b,variant)
	b.pressed.connect(func():_perform(method,b))
	parent.add_child(b)
	return b

func _build_ui()->void:
	_anchor_texture(self,BACKDROP,TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	var veil:=ColorRect.new()
	veil.color=Color(0.045,0.065,0.08,.94)
	veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter=Control.MOUSE_FILTER_IGNORE
	add_child(veil)
	var margin:=MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["top","bottom"]:margin.add_theme_constant_override("margin_"+side,23)
	for side in ["left","right"]:margin.add_theme_constant_override("margin_"+side,31)
	add_child(margin)
	main_stack=_stack(margin,17)
	main_stack.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var header=_row(main_stack,14)
	header.custom_minimum_size.y=65
	var crest:=TextureRect.new()
	crest.texture=CREST
	crest.custom_minimum_size=Vector2(61,61)
	crest.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	crest.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	crest.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	header.add_child(crest)
	var brand=_stack(header,0)
	brand.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	_text(brand,"РУБЕЖ",32,LauncherStyle.GOLD_LIGHT,true,false,true)
	_text(brand,"БЕТА-ЛАУНЧЕР  /  ОТДЕЛЬНЫЙ КАНАЛ" if _is_beta() else "ИГРОВОЙ ЛАУНЧЕР  /  WINDOWS",14,LauncherStyle.MUTED,true)
	_spacer(header)
	if _is_beta():
		beta_badge=_panel(header,Color("#392624"),Color("#bd835c"),8,4,1)
		beta_badge.size_flags_vertical=Control.SIZE_SHRINK_CENTER
		var beta_label=_text(beta_badge,"BETA  ·  ГРАФИКА В РАБОТЕ",15,LauncherStyle.GOLD_LIGHT,true)
		beta_label.tooltip_text="Публичная тестовая версия; возможны ошибки и визуальные доработки. Бета использует отдельную установку и сохранения."
		beta_label.mouse_filter=Control.MOUSE_FILTER_PASS
	network_badge=_panel(header,Color("#17242b"),Color("#3a5158"),8,4,1)
	network_badge.size_flags_vertical=Control.SIZE_SHRINK_CENTER
	network_label=_text(network_badge,"●  Сеть: неизвестно",16,LauncherStyle.MUTED,true)
	network_label.custom_minimum_size.x=238
	network_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_divider(main_stack,Color("#554634"))
	body=_row(main_stack,21)
	body.size_flags_vertical=Control.SIZE_EXPAND_FILL
	var left=_stack(body,15)
	left.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	hero_panel=_build_hero(left)
	_build_news(left)
	_build_controls(body)
	_build_footer(main_stack)

func _build_hero(parent:Node)->PanelContainer:
	var panel=_panel(parent,Color("#151922"),Color("#887253"),1,6,1)
	panel.custom_minimum_size.y=392
	panel.size_flags_vertical=Control.SIZE_EXPAND_FILL
	var stage:=Control.new()
	stage.clip_contents=true
	stage.custom_minimum_size.y=392
	panel.add_child(stage)
	_anchor_texture(stage,BACKDROP,TextureRect.STRETCH_KEEP_ASPECT_COVERED)
	var shade:=ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var shader:=Shader.new()
	shader.code="""shader_type canvas_item;
render_mode unshaded;
void fragment(){
 vec2 uv=UV;
 float x=smoothstep(.22,.84,uv.x);
 float shade=mix(.92,.24,x);
 float lower=smoothstep(.48,1.,uv.y)*.37;
 float upper=(1.-smoothstep(0.,.20,uv.y))*.12;
 float edge=smoothstep(.32,.75,length((uv-.5)*vec2(.70,1.)));
 COLOR=vec4(.052,.073,.092,clamp(shade+lower+upper+edge*.11,0.,.98));
}"""
	var material:=ShaderMaterial.new()
	material.shader=shader
	shade.material=material
	stage.add_child(shade)
	var figure:=TextureRect.new()
	figure.texture=GUARDIAN
	figure.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	figure.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	figure.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	figure.anchor_left=.54;figure.anchor_right=.98
	figure.anchor_top=.015;figure.anchor_bottom=.98
	figure.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stage.add_child(figure)
	var copy:=MarginContainer.new()
	copy.anchor_left=.035;copy.anchor_right=.65
	copy.anchor_top=.085;copy.anchor_bottom=.94
	copy.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stage.add_child(copy)
	var content=_stack(copy,11)
	_text(content,"◈  ХРОНИКИ ЖИВОГО МИРА  /  BETA" if _is_beta() else "◈  ХРОНИКИ ЖИВОГО МИРА",16,LauncherStyle.GOLD_LIGHT,true)
	var gold_line:=ColorRect.new()
	gold_line.color=LauncherStyle.GOLD
	gold_line.custom_minimum_size=Vector2(82,2)
	gold_line.size_flags_horizontal=Control.SIZE_SHRINK_BEGIN
	content.add_child(gold_line)
	_text(content,"ВСТУПИ\nВ РУБЕЖ",53,Color("#f8ecd5"),true,false,true)
	var blurb=_text(content,"Один мир. Тысяча соперников.\nТвоя история начинается здесь.",22,LauncherStyle.WHITE,false,true)
	blurb.custom_minimum_size.x=420
	var foot:=Label.new()
	foot.text="ТЕСТОВЫЙ КАНАЛ  ·  ГРАФИКА И АНИМАЦИИ В РАБОТЕ" if _is_beta() else "ОДИНОЧНАЯ MMORPG  ·  ЛОКАЛЬНЫЙ МИР"
	foot.add_theme_font_override("font",LauncherStyle.BOLD_FONT)
	foot.add_theme_font_size_override("font_size",14)
	foot.add_theme_color_override("font_color",LauncherStyle.GOLD)
	foot.size_flags_vertical=Control.SIZE_EXPAND_FILL
	foot.vertical_alignment=VERTICAL_ALIGNMENT_BOTTOM
	content.add_child(foot)
	var frame:=Panel.new()
	frame.add_theme_stylebox_override("panel",LauncherStyle.box(Color(0,0,0,0),Color("#887253"),4,0,1))
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stage.add_child(frame)
	return panel

func _build_news(parent:Node)->void:
	news_panel=_panel(parent,Color("#15212b"),Color("#43525a"),13,5,1)
	news_panel.custom_minimum_size.y=188
	var stack=_stack(news_panel,7)
	var heading=_row(stack,8)
	_text(heading,"ЛЕТОПИСЬ",17,LauncherStyle.GOLD,true)
	_spacer(heading)
	_text(heading,"НОВОСТИ И ОБНОВЛЕНИЯ",13,LauncherStyle.MUTED,true)
	_divider(stack)
	news_title=_text(stack,"Новости игры",22,LauncherStyle.WHITE,true,true)
	news_title.max_lines_visible=2
	var scroller:=ScrollContainer.new()
	scroller.custom_minimum_size.y=60
	scroller.size_flags_vertical=Control.SIZE_EXPAND_FILL
	scroller.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	stack.add_child(scroller)
	news_text=_text(scroller,"Новости ещё не получены. После проверки сети здесь появится информация о доступной версии.",17,LauncherStyle.MUTED,false,true)
	news_text.size_flags_horizontal=Control.SIZE_EXPAND_FILL

func _version_row(parent:Node,heading:String)->Array[Label]:
	var row_panel=_panel(parent,Color("#16222c"),Color("#354452"),7,4,1)
	var row=_row(row_panel,10)
	var version_type=_stack(row,1)
	version_type.custom_minimum_size.x=106
	_text(version_type,heading,18,LauncherStyle.GOLD,true)
	var current=_stack(row,0)
	current.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_text(current,"Установлена",12,LauncherStyle.MUTED,true)
	var current_label=_text(current,"—",18,LauncherStyle.WHITE,true)
	current_label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	var next=_stack(row,0)
	next.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_text(next,"Доступна",12,LauncherStyle.MUTED,true)
	var next_label=_text(next,"—",18,LauncherStyle.WHITE,true)
	next_label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	return [current_label,next_label]

func _build_controls(parent:Node)->void:
	control_panel=_panel(parent,Color("#111b24"),Color("#76664f"),15,6,1)
	control_panel.custom_minimum_size.x=498
	var stack=_stack(control_panel,8)
	_text(stack,"ЦЕНТР УПРАВЛЕНИЯ",15,LauncherStyle.GOLD,true)
	status_label=_text(stack,"Подготовка",29,LauncherStyle.WHITE,true,true)
	status_label.max_lines_visible=2
	status_detail=_text(stack,"Проверяем состояние локальных файлов.",16,LauncherStyle.MUTED,false,true)
	status_detail.max_lines_visible=3
	status_detail.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	status_detail.mouse_filter=Control.MOUSE_FILTER_PASS
	_divider(stack,Color("#4a4b45"))
	var game_versions=_version_row(stack,"Игра")
	installed_game=game_versions[0];available_game=game_versions[1]
	var launcher_versions=_version_row(stack,"Лаунчер")
	installed_launcher=launcher_versions[0];available_launcher=launcher_versions[1]
	var progress_header=_row(stack,8)
	progress_state_label=_text(progress_header,"ПЕРЕДАЧА ФАЙЛОВ",14,LauncherStyle.MUTED,true)
	_spacer(progress_header)
	speed_label=_text(progress_header,"—",14,LauncherStyle.TEAL,true)
	progress=ProgressBar.new()
	LauncherStyle.style_progress(progress)
	progress.max_value=1
	progress.value=0
	stack.add_child(progress)
	bytes_label=_text(stack,"—",15,LauncherStyle.MUTED)
	bytes_label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	var play_row=_row(stack,8)
	play_button=_button(play_row,"ИГРАТЬ",58,"primary","update_and_play")
	play_button.size_flags_stretch_ratio=1.6
	old_play_button=_button(play_row,"Без обновления",58,"secondary","launch_game")
	old_play_button.visible=false
	var update_row=_row(stack,8)
	game_button=_button(update_row,"Обновить игру",47,"secondary","install_game")
	launcher_button=_button(update_row,"Обновить лаунчер",47,"secondary","update_launcher")
	var command_row=_row(stack,8)
	cancel_button=_button(command_row,"Отмена",40,"muted","cancel")
	retry_button=_button(command_row,"Повторить",40,"muted","retry")
	install_path_label=_text(stack,"Папка игры определяется лаунчером.",13,LauncherStyle.MUTED,false,true)
	install_path_label.max_lines_visible=2
	install_path_label.text_overrun_behavior=TextServer.OVERRUN_TRIM_ELLIPSIS
	install_path_label.mouse_filter=Control.MOUSE_FILTER_PASS

func _build_footer(parent:Node)->void:
	footer_panel=_panel(parent,Color("#15212a"),Color("#3b4b55"),12,4,1)
	var row=_row(footer_panel,24)
	var portable=_stack(row,3)
	portable.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_text(portable,"ПОРТАТИВНАЯ УСТАНОВКА",15,LauncherStyle.GOLD,true)
	_text(portable,"Поместите RubezhLauncher.exe (бета) в отдельную пустую папку. Обычная установка не заменяется, права администратора не нужны." if _is_beta() else "Поместите RubezhLauncher.exe в папку с правом записи. Файлы игры скачиваются рядом, установка от имени администратора не нужна.",15,LauncherStyle.WHITE,false,true)
	var saves=_stack(row,3)
	saves.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_text(saves,"СОХРАНЕНИЯ ОТДЕЛЬНО",15,LauncherStyle.GOLD,true)
	_text(saves,"Прогресс беты хранится отдельно от обычного мира (AppData). Обновление меняет игровые файлы, не сохранения." if _is_beta() else "Мир и прогресс хранятся отдельно, в каталоге данных пользователя (AppData). Лаунчер обновляет только игровые файлы.",15,LauncherStyle.WHITE,false,true)

func _connect_updater()->void:
	if is_instance_valid(updater):return
	if updater_script==null:
		_render_state({"state":"error","network":"unknown","status":"Недоступен модуль обновления","error":"Установите полную сборку лаунчера. Проверка файлов и запуск игры недоступны.","launcher_version":_local_version()})
		return
	var instance=updater_script.new()
	if not instance is Node or not instance.has_signal("state_changed") or not instance.has_method("get_state") or not instance.has_method("initialize"):
		if instance is Node:instance.queue_free()
		_render_state({"state":"error","network":"unknown","status":"Несовместимый модуль","error":"Версии лаунчера и модуля обновления не совпадают.","launcher_version":_local_version()})
		return
	updater=instance
	updater.connect("state_changed",_render_state)
	if updater.has_signal("progress_changed"):updater.connect("progress_changed",_on_progress)
	if updater.has_signal("operation_finished"):updater.connect("operation_finished",_on_operation_finished)
	add_child(updater)
	updater.call("initialize")
	var initial:Variant=updater.call("get_state")
	if initial is Dictionary:_render_state(initial)

func _on_operation_finished(_ok:bool,_error:String)->void:
	if not is_instance_valid(updater):return
	var current:Variant=updater.call("get_state")
	if current is Dictionary:_render_state(current)

func _perform(method:String,button:Button)->void:
	if button.disabled or not is_instance_valid(updater):return
	var action=method
	if method=="retry" and not bool(snapshot.get("can_retry",false)):action="check_updates"
	if updater.has_method(action):updater.call(action)

func _capable(method:String,flag:String)->bool:
	return is_instance_valid(updater) and updater.has_method(method) and bool(snapshot.get(flag,false))

func _version_text(value:Variant,empty:String="—")->String:
	var result="" if value==null else str(value).strip_edges()
	return empty if result.is_empty() else result

func _set_version(label:Label,value:Variant,fallback:String="—")->void:
	label.text=_version_text(value,fallback)
	label.tooltip_text=label.text
	label.mouse_filter=Control.MOUSE_FILTER_PASS

func _state_caption(key:String)->String:
	return {
		"starting":"Подготовка лаунчера","idle":"Готов к проверке","checking":"Проверка обновлений",
		"offline":"Сеть недоступна","ready":"Рубеж готов","update_available":"Доступно обновление",
		"not_installed":"Игра не установлена","downloading":"Загрузка файлов",
		"verifying":"Проверка файлов","installing":"Установка обновления","cancelled":"Загрузка отменена","canceled":"Загрузка отменена",
		"launching":"Запуск игры","running":"Игра запущена","restarting":"Перезапуск лаунчера","error":"Не удалось выполнить операцию"
	}.get(key,"Состояние лаунчера")

func _network(network:String)->void:
	var words="Сеть: неизвестно"
	var color:Color=LauncherStyle.MUTED
	match network:
		"online":words="Сеть: подключена";color=LauncherStyle.TEAL
		"offline":words="Сеть: недоступна";color=LauncherStyle.RED
		"checking":words="Сеть: проверка";color=LauncherStyle.GOLD
	network_label.text="●  "+words
	network_label.add_theme_color_override("font_color",color)
	network_badge.add_theme_stylebox_override("panel",LauncherStyle.box(Color("#17242b"),color.darkened(.62),4,8,1))

func _format_bytes(raw:int)->String:
	var value=float(maxi(0,raw))
	var units=["Б","КиБ","МиБ","ГиБ","ТиБ"]
	var unit=0
	while value>=1024.0 and unit<units.size()-1:
		value/=1024.0
		unit+=1
	return ("%d %s" % [int(value),units[unit]]) if unit==0 else ("%.1f %s" % [value,units[unit]])

func _render_news(raw:Variant)->void:
	var entries:Array=[]
	if raw is Array:entries=raw
	elif raw is Dictionary:entries=[raw]
	elif raw is String and not raw.strip_edges().is_empty():entries=[{"title":"Новости игры","body":raw}]
	var titles:PackedStringArray=[]
	var bodies:PackedStringArray=[]
	var first_body=""
	for entry in entries:
		if entry is String:entry={"body":entry}
		if not entry is Dictionary:continue
		var title=str(entry.get("title","")).strip_edges()
		var date=str(entry.get("date","")).strip_edges()
		var article=str(entry.get("body",entry.get("text",entry.get("description","")))).strip_edges()
		if title.is_empty() and article.is_empty():continue
		if not title.is_empty():titles.append(title)
		var heading=title if date.is_empty() else date+" · "+title
		if bodies.is_empty():first_body=(date+"\n" if not date.is_empty() else "")+article
		bodies.append((heading+"\n" if not heading.is_empty() else "")+article)
	if bodies.is_empty():
		news_title.text="Новости игры"
		news_text.text="Новости ещё не получены. После успешной проверки сети здесь появится информация о доступной версии."
	else:
		news_title.text=titles[0] if titles.size()>0 else "Новости игры"
		news_text.text=(first_body if bodies.size()==1 else "\n\n".join(bodies)).left(16000)

func _render_state(data:Dictionary)->void:
	snapshot=data.duplicate(true)
	var state_key=str(snapshot.get("state","starting"))
	var network=str(snapshot.get("network","unknown"))
	_network(network)
	var detail=_version_text(snapshot.get("status"),"")
	var error=_version_text(snapshot.get("error"),"")
	var installed=bool(snapshot.get("game_installed",false))
	var can_play=_capable("launch_game","can_play") and installed
	status_label.text=_state_caption(state_key)
	if state_key=="ready":
		if installed and bool(snapshot.get("can_install",false)):status_label.text="Доступно обновление"
		elif can_play:status_label.text="Рубеж готов к игре"
		elif not installed and bool(snapshot.get("can_install",false)):status_label.text="Установите игру"
		else:status_label.text="Проверка завершена"
	if network=="offline" and can_play:status_label.text="Доступна игра без сети"
	elif network=="offline" and state_key in ["ready","offline"]:status_label.text="Сеть недоступна"
	status_detail.text=error if not error.is_empty() else (detail if not detail.is_empty() else "Ожидаем проверку состояния.")
	status_detail.tooltip_text=status_detail.text
	status_detail.add_theme_color_override("font_color",LauncherStyle.RED if not error.is_empty() else LauncherStyle.MUTED)
	status_label.add_theme_color_override("font_color",LauncherStyle.RED if state_key=="error" and not can_play else LauncherStyle.WHITE)
	var actual_version=_version_text(snapshot.get("installed_version",snapshot.get("game_version")),"")
	var no_version="Проверяем…" if state_key in ["starting","checking","idle"] else ("—" if installed else "Не установлена")
	if not actual_version.is_empty() and not installed:actual_version+=" · не проверена"
	_set_version(installed_game,actual_version,no_version)
	_set_version(available_game,snapshot.get("latest_version",snapshot.get("game_available")))
	_set_version(installed_launcher,snapshot.get("launcher_version"),_local_version())
	_set_version(available_launcher,snapshot.get("latest_launcher_version",snapshot.get("launcher_available")))
	_render_progress()
	var game_update=_capable("install_game","can_install") or _capable("install_game","can_install_game")
	var launcher_update=_capable("update_launcher","can_update_launcher")
	var pending=bool(snapshot.get("play_pending",false))
	play_button.disabled=not _capable("update_and_play","can_update_and_play")
	if pending:play_button.text="ОБНОВЛЕНИЕ…"
	elif not installed:play_button.text="УСТАНОВИТЬ И ИГРАТЬ"
	elif game_update or launcher_update:play_button.text="ОБНОВИТЬ И ИГРАТЬ"
	elif network!="online":play_button.text="ПРОВЕРИТЬ И ИГРАТЬ"
	else:play_button.text="ИГРАТЬ"
	old_play_button.visible=installed and (pending or game_update or launcher_update or network!="online" or state_key in ["error","canceled","cancelled"])
	old_play_button.disabled=not can_play
	old_play_button.text="Без сети" if network=="offline" else "Без обновления"
	game_button.disabled=not game_update
	game_button.text="Обновить игру" if installed else "Установить игру"
	launcher_button.disabled=not launcher_update
	cancel_button.disabled=not _capable("cancel","can_cancel")
	retry_button.disabled=not (_capable("retry","can_retry") or _capable("check_updates","can_check"))
	retry_button.text="Повторить" if bool(snapshot.get("can_retry",false)) or state_key in ["error","offline","canceled","cancelled"] else "Проверить"
	play_button.tooltip_text="Проверить релиз, установить известные обновления игры и лаунчера, затем запустить проверенную игру."
	old_play_button.tooltip_text="Явно запустить установленную проверенную версию без проверки нового релиза."
	game_button.tooltip_text="Скачать и проверить игровой пакет."
	launcher_button.tooltip_text="Скачать проверенное обновление лаунчера."
	cancel_button.tooltip_text="Остановить текущую передачу файлов."
	retry_button.tooltip_text="Снова проверить релиз, установить известные обновления и запустить проверенную игру." if bool(snapshot.get("retry_update_and_play",false)) else "Повторить доступную операцию."
	var folder=_version_text(snapshot.get("install_dir"),"")
	var installed_path=_version_text(snapshot.get("installed_path"),"")
	install_path_label.text="Папка: "+folder if not folder.is_empty() else ("Файл игры: "+installed_path if not installed_path.is_empty() else "Папка игры определяется лаунчером.")
	install_path_label.tooltip_text=install_path_label.text
	_render_news(snapshot.get("news"))

# Speed is never guessed. Use the updater's reported rate or the actual change
# in transferred bytes across consecutive progress events.
func _on_progress(downloaded:int,total:int,phase:String)->void:
	var stamp=Time.get_ticks_msec()
	if downloaded<progress_previous or phase!=str(snapshot.get("phase","")):
		progress_tick=stamp
		progress_previous=downloaded
		measured_speed=0
	elif progress_tick==0:
		progress_tick=stamp
		progress_previous=downloaded
	elif stamp-progress_tick>=250:
		measured_speed=maxi(0,roundi(float(downloaded-progress_previous)*1000.0/float(stamp-progress_tick)))
		progress_tick=stamp
		progress_previous=downloaded
	snapshot["downloaded"]=downloaded
	snapshot["total"]=total
	snapshot["phase"]=phase
	_render_progress()

func _render_progress()->void:
	var state_key=str(snapshot.get("state",""))
	var phase=str(snapshot.get("phase",""))
	var got=maxi(0,int(snapshot.get("downloaded",snapshot.get("downloaded_bytes",0))))
	var total=maxi(0,int(snapshot.get("total",snapshot.get("total_bytes",0))))
	var speed=maxi(0,int(snapshot.get("speed_bps",measured_speed)))
	if state_key!="downloading" and phase!="downloading":speed=0
	progress.max_value=float(maxi(1,total))
	progress.value=float(mini(got,total)) if total>0 else 0.0
	if total>0:
		bytes_label.text="%s / %s  ·  %.0f%%" % [_format_bytes(got),_format_bytes(total),clampf(float(got)*100.0/float(total),0,100)]
	elif got>0:bytes_label.text="%s / неизвестно" % _format_bytes(got)
	else:bytes_label.text="—"
	speed_label.text=_format_bytes(speed)+"/с" if speed>0 else "—"
	progress_state_label.text="ПЕРЕДАЧА ФАЙЛОВ"
	if state_key=="verifying" or phase=="verifying":progress_state_label.text="ПРОВЕРКА ЗАГРУЗКИ"
	if state_key=="installing" or phase=="installing":progress_state_label.text="УСТАНОВКА"
