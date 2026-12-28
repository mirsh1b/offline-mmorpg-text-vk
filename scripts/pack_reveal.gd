class_name PackReveal
extends Control
## Consumes already-awarded inventory items. The spectacle never decides rarity or alters the economy.
signal finished
const Art=preload("res://scripts/art.gd")
const NAME=["Обычная","Необычная","Редкая","Эпическая","Легендарная","Мифическая"]
const GOLD=Color("#e4c078")
const PAGE_SIZE:int=20
var items: Array=[]
var highest: int=0
var running: bool=false
var complete: bool=false
var _revealed: int=0
var _generation: int=0
var _t: Tween
var _body: VBoxContainer
var _title: Label
var _subtitle: Label
var _grid: GridContainer
var _scroll: ScrollContainer
var _stage: ChestStage
var _skip_button: Button
var _cards: Array[Control]=[]
var _display_items:Array=[]
var _page:int=0
var _page_label:Label
var _page_prev:Button
var _page_next:Button
var _rare_bursts:int=0

class ChestStage extends Control:
	const Art=preload("res://scripts/art.gd")
	var rarity: int=0
	var opened: bool=false
	var chest_texture: Texture2D
	var shader_rect: ColorRect
	var chest: TextureRect
	var charge: float=0.0:
		set(value):
			charge=clampf(value,0.0,1.0)
			if is_instance_valid(shader_rect):
				shader_rect.material.set_shader_parameter("charge",charge)
	var _clock: float=0.0
	func _ready() -> void:
		mouse_filter=Control.MOUSE_FILTER_IGNORE
		texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
		shader_rect=ColorRect.new()
		shader_rect.mouse_filter=Control.MOUSE_FILTER_IGNORE
		shader_rect.show_behind_parent=true
		shader_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var shader:=Shader.new()
		shader.code="""shader_type canvas_item;
render_mode unshaded;
uniform vec4 tint:source_color=vec4(0.9,0.6,0.2,1.0);
uniform float charge=0.0;
uniform float rarity=0.0;
void fragment(){
	vec2 p=(UV-vec2(0.5,0.57))*vec2(2.6,1.0);
	float r=length(p);
	float angle=atan(p.y,p.x);
	float beam=pow(max(0.0,cos(angle*(10.0+rarity*2.0)-TIME*0.7)),13.0);
	float halo=exp(-r*r*14.0)*(0.38+charge*0.55);
	float rays=beam*max(0.0,1.0-r*1.6)*charge*(0.20+0.12*rarity);
	float ring=exp(-pow((r-(0.22+0.03*sin(TIME*1.7)))*21.0,2.0))*charge*0.17;
	vec3 back=vec3(0.07,0.055,0.09)+tint.rgb*(halo+rays+ring)*0.63;
	COLOR=vec4(back,1.0);
}"""
		var mat:=ShaderMaterial.new()
		mat.shader=shader
		shader_rect.material=mat
		add_child(shader_rect)
		chest=TextureRect.new()
		chest.mouse_filter=Control.MOUSE_FILTER_IGNORE
		chest.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		chest.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		chest.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
		add_child(chest)
		resized.connect(_fit)
		_fit()
		configure(rarity,false)
	func _fit() -> void:
		if not is_instance_valid(chest):
			return
		var h:float=minf(176.0,size.y-5.0)
		var w:float=h*1.33333
		chest.size=Vector2(w,h)
		chest.position=Vector2((size.x-w)*.5,(size.y-h)*.56)
		chest.pivot_offset=chest.size*.5
	func configure(r:int, is_open:bool) -> void:
		rarity=clampi(r,0,5)
		opened=is_open
		chest_texture=Art.chest(rarity,opened,288)
		if is_instance_valid(chest):
			chest.texture=chest_texture
			shader_rect.material.set_shader_parameter("tint",Art.rarity_color(rarity))
			shader_rect.material.set_shader_parameter("rarity",float(rarity))
			shader_rect.material.set_shader_parameter("charge",charge)
		queue_redraw()
	func _process(delta:float) -> void:
		_clock+=delta
		queue_redraw()
	func _draw() -> void:
		var col:Color=Art.rarity_color(rarity)
		# Ornamental frame, animated embers on the actual chest surround.
		draw_rect(Rect2(Vector2(1,1),size-Vector2(2,2)),col.darkened(.44),false,2)
		for p in [Vector2(6,6),Vector2(size.x-6,6),Vector2(6,size.y-6),size-Vector2(6,6)]:
			draw_rect(Rect2(p-Vector2(2,2),Vector2(4,4)),GOLD)
		var count:int=16+rarity*5
		for n in count:
			var a:float=float(n)*2.39996323+_clock*.14
			var radius:float=35.0+fmod(float(n)*17.0,102.0)
			var pos:Vector2=size*.5+Vector2(cos(a)*radius*1.65,sin(a)*radius*.56)
			var pulse:float=.15+.65*maxf(0.0,sin(float(n)*1.47+_clock*3.1))
			var c:Color=Color(col.r,col.g,col.b,pulse*(.35+.65*charge))
			var radius_px:float=4.5+float(rarity)*.38
			draw_texture_rect(Art.spark_texture(),Rect2(pos-Vector2.ONE*radius_px*.5,Vector2.ONE*radius_px),false,c)
	func burst() -> void:
		var count:int=42+rarity*20
		for n in range(2 if rarity>=4 else 1):
			var p:=GPUParticles2D.new()
			p.position=size*.5-Vector2(0,6)
			p.emitting=false
			p.amount=count if n==0 else count/2
			p.one_shot=true
			p.explosiveness=1.0
			p.lifetime=1.5 if rarity>=4 else .9
			p.z_index=4
			var mat:=ParticleProcessMaterial.new()
			mat.direction=Vector3(0,-1,0)
			mat.spread=100 if n==0 else 180
			mat.initial_velocity_min=75.0
			mat.initial_velocity_max=230.0+float(rarity)*20.0
			mat.gravity=Vector3(0,130,0)
			# 32px feathered glints replace the enlarged 2px opaque squares.
			mat.scale_min=.12
			mat.scale_max=.30 if rarity<4 else .40
			mat.color=Art.rarity_color(rarity).lightened(.38 if n==0 else .60)
			p.process_material=mat
			p.texture=Art.spark_texture()
			p.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
			p.material=Art.additive_material()
			add_child(p)
			p.emitting=true
			var t:=create_tween()
			t.tween_interval(1.7)
			t.tween_callback(p.queue_free)

func _ready() -> void:
	texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	theme=Art.theme()
	var old:Vector2=custom_minimum_size
	custom_minimum_size=Vector2(maxf(old.x,900),maxf(old.y,475))
	_build()
	if not items.is_empty() and not running and not complete:
		_start()

func _build() -> void:
	if is_instance_valid(_body):
		return
	_body=VBoxContainer.new()
	_body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_body.add_theme_constant_override("separation",8)
	add_child(_body)
	_title=Label.new()
	_title.text="СУНДУК ОТКРЫВАЕТСЯ"
	_title.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size",29)
	_title.add_theme_color_override("font_color",GOLD)
	_body.add_child(_title)
	_subtitle=Label.new()
	_subtitle.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_subtitle.add_theme_font_size_override("font_size",14)
	_subtitle.add_theme_color_override("font_color",Color("#b8aa96"))
	_body.add_child(_subtitle)
	_stage=ChestStage.new()
	_stage.custom_minimum_size=Vector2(0,184)
	_body.add_child(_stage)
	_scroll=ScrollContainer.new()
	_scroll.custom_minimum_size=Vector2(0,192)
	_scroll.size_flags_vertical=Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
	_body.add_child(_scroll)
	_grid=GridContainer.new()
	_grid.columns=5
	_grid.add_theme_constant_override("h_separation",7)
	_grid.add_theme_constant_override("v_separation",7)
	_grid.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	_scroll.add_child(_grid)
	_skip_button=Button.new()
	_skip_button.text="Пропустить анимацию"
	_skip_button.pressed.connect(skip)
	_body.add_child(_skip_button)
	var page_row:=HBoxContainer.new()
	page_row.alignment=BoxContainer.ALIGNMENT_CENTER
	_body.add_child(page_row)
	_page_prev=Button.new()
	_page_prev.text="‹ Назад"
	_page_prev.pressed.connect(func():_show_page(_page-1))
	page_row.add_child(_page_prev)
	_page_label=Label.new()
	_page_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	_page_label.custom_minimum_size.x=240
	_page_label.add_theme_color_override("font_color",GOLD)
	page_row.add_child(_page_label)
	_page_next=Button.new()
	_page_next.text="Вперёд ›"
	_page_next.pressed.connect(func():_show_page(_page+1))
	page_row.add_child(_page_next)
	_update_page_buttons()

func play(rewards:Array, _pack_type:String="") -> void:
	_generation+=1
	if is_instance_valid(_t) and _t.is_valid():
		_t.kill()
	items=rewards.duplicate(true)
	_display_items=items.duplicate()
	# Large batches highlight best actual rewards in the first page. All items are viewable,
	# and the game already awarded them. No item or rarity is generated here.
	if _display_items.size()>PAGE_SIZE:
		_display_items.sort_custom(func(a,b):return Art.rarity_index(a.get("rarity",0))>Art.rarity_index(b.get("rarity",0)))
	_page=0
	_rare_bursts=0
	highest=0
	for d in items:
		highest=maxi(highest,Art.rarity_index(d.get("rarity",0)))
	_revealed=0
	complete=false
	running=false
	if is_inside_tree():
		_build()
		_start()

func _start() -> void:
	if items.is_empty():
		_finish()
		return
	running=true
	complete=false
	_skip_button.disabled=false
	_skip_button.text="Пропустить анимацию"
	_title.text="СУНДУК ОТКРЫВАЕТСЯ"
	_title.add_theme_color_override("font_color",GOLD)
	_subtitle.text="Внутри %d предметов"%items.size()
	_stage.configure(highest,false)
	_stage.charge=0.0
	_stage.chest.scale=Vector2.ONE
	_stage.chest.rotation=0.0
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	_cards.clear()
	_grid.columns=mini(5,maxi(1,items.size()))
	_update_page_buttons()
	var g:int=_generation
	_t=create_tween()
	_t.tween_property(_stage,"charge",.48,.24)
	for j in 7:
		_t.tween_property(_stage.chest,"rotation",.075 if j%2==0 else -.075,.065)
	_t.parallel().tween_property(_stage,"charge",.88,.4)
	_t.tween_property(_stage.chest,"rotation",0.0,.07)
	_t.tween_property(_stage.chest,"scale",Vector2(1.10,1.10),.12)
	_t.parallel().tween_property(_stage,"charge",1.0,.12)
	_t.tween_callback(func():
		if g==_generation and running:
			_open()
	)

func _open() -> void:
	_stage.configure(highest,true)
	_stage.burst()
	_stage.chest.scale=Vector2(1.18,1.18)
	_title.add_theme_color_override("font_color",Art.rarity_color(highest))
	if highest==5:
		_title.text="МИФИЧЕСКАЯ НАХОДКА!"
	elif highest==4:
		_title.text="ЛЕГЕНДАРНАЯ НАХОДКА!"
	else:
		_title.text="ДОБЫЧА · %d ПРЕДМЕТОВ"%items.size()
	_subtitle.text="Полученные предметы уже в инвентаре"
	var t:=create_tween()
	t.tween_property(_stage.chest,"scale",Vector2.ONE,.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	var g:int=_generation
	_t=create_tween()
	_t.tween_interval(.30 if highest>=4 else .16)
	_t.tween_callback(func():
		if g==_generation and running:
			_next()
	)

func _card(d:Dictionary, animate:bool) -> void:
	var r:int=Art.rarity_index(d.get("rarity",0))
	var col:Color=Art.rarity_color(r)
	var panel:=PanelContainer.new()
	panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size=Vector2(120,147)
	panel.add_theme_stylebox_override("panel",Art.box(Color("#241d2a"),col,2,7))
	var v:=VBoxContainer.new()
	v.add_theme_constant_override("separation",3)
	panel.add_child(v)
	var tex:=TextureRect.new()
	tex.texture=Art.icon(d,r,72)
	tex.custom_minimum_size=Vector2(72,72)
	tex.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.texture_filter=CanvasItem.TEXTURE_FILTER_NEAREST
	v.add_child(tex)
	var label:=Label.new()
	label.text=str(d.get("name","Предмет"))
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size",15)
	label.add_theme_color_override("font_color",col.lightened(.12))
	v.add_child(label)
	var sub:=Label.new()
	sub.text="%s · Ур. %d"%[NAME[r],int(d.get("level",1))]
	sub.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size",13)
	sub.add_theme_color_override("font_color",Color("#d1c5ad"))
	v.add_child(sub)
	var details:PackedStringArray=[str(d.get("name","Предмет")),NAME[r],"Уровень %d"%int(d.get("level",1))]
	for k in d.get("stats",{}).keys():
		details.append("%s +%s"%[str(k),str(d.stats[k])])
	panel.tooltip_text="\n".join(details)
	_grid.add_child(panel)
	_cards.append(panel)
	if animate:
		panel.modulate.a=0
		create_tween().tween_property(panel,"modulate:a",1.0,.23)
		if r>=4 and _rare_bursts<3:
			_rare_bursts+=1
			_stage.burst()
			var t:=create_tween()
			panel.modulate=col.lightened(.44)
			t.tween_property(panel,"modulate",Color.WHITE,.46)

func _next() -> void:
	if not running:
		return
	var limit:int=mini(PAGE_SIZE,items.size())
	if _revealed>=limit:
		_finish()
		return
	var per_frame:int=1 if limit<=10 else 2
	for n in per_frame:
		if _revealed>=limit:
			break
		_card(_display_items[_revealed],true)
		_revealed+=1
	_subtitle.text="Раскрытие наград %d/%d · Всего %d предметов"%[_revealed,limit,items.size()]
	var g:int=_generation
	_t=create_tween()
	_t.tween_interval(.19 if items.size()<=5 else .10)
	_t.tween_callback(func():
		if g==_generation and running:
			_next()
	)

func skip() -> void:
	if complete:
		return
	if not is_instance_valid(_stage):
		return
	_generation+=1
	if is_instance_valid(_t) and _t.is_valid():
		_t.kill()
	_stage.charge=1.0
	_stage.configure(highest,true)
	_stage.chest.rotation=0.0
	_stage.chest.scale=Vector2.ONE
	_stage.burst()
	_title.add_theme_color_override("font_color",Art.rarity_color(highest))
	_title.text="МИФИЧЕСКАЯ НАХОДКА!" if highest==5 else "ЛЕГЕНДАРНАЯ НАХОДКА!" if highest==4 else "ДОБЫЧА · %d ПРЕДМЕТОВ"%items.size()
	while _revealed<mini(PAGE_SIZE,items.size()):
		_card(_display_items[_revealed],false)
		_revealed+=1
	_finish()

func _finish() -> void:
	if complete:
		return
	running=false
	complete=true
	if is_instance_valid(_skip_button):
		_skip_button.disabled=true
		_skip_button.text="Все предметы открыты"
		_subtitle.text=_summary()
		_update_page_buttons()
	finished.emit()

func _summary()->String:
	var counts:Array[int]=[0,0,0,0,0,0]
	for row in items:counts[Art.rarity_index(row.get("rarity",0))]+=1
	var parts:PackedStringArray=[]
	for j in range(5,-1,-1):
		if counts[j]>0:parts.append("%s %d"%[NAME[j],counts[j]])
	return "Получено %d · %s"%[items.size()," · ".join(parts)]

func _page_total()->int:
	return maxi(1,ceili(float(items.size())/PAGE_SIZE))

func _update_page_buttons()->void:
	if not is_instance_valid(_page_label):return
	var n:int=_page_total()
	_page_label.text="Страница %d из %d"%[_page+1,n] if n>1 else "%d предметов"%items.size()
	_page_prev.disabled=not complete or _page<=0
	_page_next.disabled=not complete or _page>=n-1

func _show_page(n:int)->void:
	if not complete:return
	_page=clampi(n,0,_page_total()-1)
	for c in _grid.get_children():
		_grid.remove_child(c)
		c.queue_free()
	_cards.clear()
	for k in range(_page*PAGE_SIZE,mini(items.size(),(_page+1)*PAGE_SIZE)):
		_card(_display_items[k],false)
	_scroll.scroll_vertical=0
	_update_page_buttons()
