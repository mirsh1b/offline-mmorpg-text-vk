extends RefCounted
## A read-only dressing-room view, deliberately separate from equipment actions.
## Both panels go through the same actual silhouette, worn-slot, earned-wing,
## and weapon glow renderer as the live Hero / public profile.
const Economy=preload("res://scripts/economy.gd")
const Glow=preload("res://scripts/weapon_glow.gd")
const Art=preload("res://scripts/art.gd")
const RENDER_SIZE:int=720

static func _candidate(actor:Dictionary,item_id:String)->Dictionary:
	if item_id.is_empty() or not actor.get("inventory") is Array or not actor.get("equipment") is Dictionary:return {}
	var item:Dictionary={}
	for row in actor.inventory:
		if row is Dictionary and row.get("id","")==item_id:
			if not item.is_empty():return {}
			item=row
	if item.is_empty():return {}
	for row in actor.equipment.values():
		if row is Dictionary and row.get("id","")==item_id:return {}
	# Physical custody (including previously transferred items) must be exact;
	# malformed or legacy-only display entries do not get projected art.
	if not actor.get("id") is String or str(actor.id).is_empty() or item.get("owner_id")!=actor.id or item.get("ownership_assigned")!=true:return {}
	if not item.get("origin_owner") is String or not item.get("origin_raw_id") is String:return {}
	var origin:String=item.origin_owner
	var raw:String=item.origin_raw_id
	if origin.is_empty() or raw.is_empty() or not item_id.begins_with(origin+":") or not item_id.ends_with(":"+raw):return {}
	var serial:String=item_id.substr(origin.length()+1,item_id.length()-origin.length()-raw.length()-2)
	if not serial.is_valid_int() or int(serial)<=0 or str(int(serial))!=serial:return {}
	if not item.get("rarity") is int or int(item.rarity)<0 or int(item.rarity)>5 or not item.get("level") is int or int(item.level)<1:return {}
	if not item.get("stats") is Dictionary or item.stats.is_empty() or not Economy.equip_rejection(actor,item).is_empty():return {}
	return item

static func projected_actor(actor:Dictionary,item_id:String)->Dictionary:
	if _candidate(actor,item_id).is_empty():return {}
	# Economy.equip is deterministic dictionary custody movement; never Game.equip,
	# a scheduled action, receipt, save, unlock grant, or RNG call. Deep-copy
	# first so even mutable nested inventory/equipment cannot alias live state.
	var copied:Dictionary=actor.duplicate(true)
	if not Economy.equip(copied,item_id).get("ok",false):return {}
	return copied

static func add_current_button(ui,parent:Control,actor_id:String)->void:
	var button:Button=ui._button(parent,"Рассмотреть облик",func():
		var actor:Dictionary=ui._find_actor(actor_id)
		if actor.is_empty() or ui._hero_art_missing(actor):ui._show_notice("Облик недоступен.");return
		_show(ui,actor.duplicate(true),{},{}),0,30,ui.TEAL)
	button.set_meta("visual_inspector_current",actor_id)
	button.tooltip_text="Крупный вид реально надетой экипировки и достигнутых визуальных эффектов."

static func add_comparison_button(ui,parent:Control,actor:Dictionary,item_id:String)->void:
	if _candidate(actor,item_id).is_empty():return
	var actor_id:String=str(actor.get("id",""))
	var button:Button=ui._button(parent,"Сравнить внешний вид",func():
		var current:Dictionary=ui._actor()
		if str(current.get("id",""))!=actor_id or ui.current_tab!="inventory" or ui.selected_item!=item_id:
			ui._show_notice("Выбранный предмет изменился.");return
		var item:Dictionary=_candidate(current,item_id)
		var after:Dictionary=projected_actor(current,item_id)
		if item.is_empty() or after.is_empty() or ui._hero_art_missing(current) or ui._hero_art_missing(after):
			ui._show_notice("Этот облик больше недоступен для сравнения.");return
		_show(ui,current.duplicate(true),after,item.duplicate(true)),0,32,ui.TEAL)
	button.set_meta("visual_inspector_candidate",item_id)
	button.tooltip_text="Только примерка текущей выбранной вещи. Ничего не надевается."

# Try-on uses only the existing earned-cosmetic validator on an isolated
# copy. Never force a cached unlock, grant an achievement, act or save.
# Full-body previews are only useful for effects the current body can render.
static func projected_cosmetic_actor(actor:Dictionary,slot:String,id:String)->Dictionary:
	if slot not in ["wing","aura"] or id.is_empty() or not actor.get("equipment") is Dictionary:return {}
	if slot=="wing" and Art._baked_wings(actor):return {}
	var current:Dictionary=Economy.cosmetic_visuals(actor).get(slot,{})
	if str(current.get("id",""))==id:return {}
	var copied:Dictionary=actor.duplicate(true)
	if not Economy.equip_cosmetic(copied,slot,id).get("ok",false):return {}
	return copied

static func add_cosmetic_button(ui,parent:Control,actor:Dictionary,item:Dictionary)->void:
	var slot:String=str(item.get("slot",""));var id:String=str(item.get("id",""))
	if slot not in ["wing","aura"] or not item.get("unlocked",false) or item.get("equipped",false) or (slot=="wing" and Art._baked_wings(actor)):return
	var actor_id:String=str(actor.get("id",""))
	var preview:Button=ui._button(parent,"Примерить",func():
		var current:Dictionary=ui._actor()
		if str(current.get("id",""))!=actor_id or ui.current_tab!="wardrobe" or ui.wardrobe_slot!=slot:
			ui._show_notice("Выбранный облик изменился.");return
		var after:Dictionary=projected_cosmetic_actor(current,slot,id)
		if after.is_empty() or ui._hero_art_missing(current) or ui._hero_art_missing(after):
			ui._show_notice("Этот облик недоступен для примерки.");return
		var chosen:Dictionary=Economy.cosmetic_visuals(after).get(slot,{})
		if str(chosen.get("id",""))!=id:return
		_show(ui,current.duplicate(true),after,chosen,true),0,38,ui.TEAL)
	preview.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	preview.set_meta("wardrobe_preview_cosmetic",id)
	preview.tooltip_text="Только примерка уже заслуженного эффекта на текущем герое. Ничего не надевается и не расходуется."

static func _show(ui,current:Dictionary,after:Dictionary,item:Dictionary,cosmetic:bool=false)->void:
	if is_instance_valid(ui.modal):return
	var comparison:bool=not after.is_empty()
	var actors:Array[Dictionary]=[current]
	if comparison:actors.append(after)
	var textures:Array[Texture2D]=[]
	for actor in actors:
		var texture:Texture2D=Glow.hero(actor,RENDER_SIZE,int(actor.get("avatar",0)))
		if texture==null:ui._show_notice("Облик недоступен.");return
		textures.append(texture)
	# Own the existing UI modal slot so the live center is not rebuilt while
	# the user views a single truthful snapshot. This does not stop world time.
	var overlay=Control.new();overlay.z_index=9;overlay.mouse_filter=Control.MOUSE_FILTER_STOP
	overlay.set_meta("visual_inspector",true);overlay.set_meta("visual_inspector_actor",str(current.get("id","")))
	overlay.set_meta("visual_inspector_item","" if cosmetic else str(item.get("id","")))
	if cosmetic:overlay.set_meta("visual_inspector_cosmetic_id",str(item.get("id","")))
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.modal=overlay;ui.add_child(overlay)
	var fade=ColorRect.new();fade.color=Color("071017ed");fade.mouse_filter=Control.MOUSE_FILTER_STOP
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);overlay.add_child(fade)
	var cent=CenterContainer.new();cent.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);overlay.add_child(cent)
	var card:PanelContainer=ui._panel(cent,Color("17232d"),Color("a78958"),10)
	card.set_meta("visual_inspector_frame",true)
	var body:VBoxContainer=ui._v(card,6)
	var heading:HBoxContainer=ui._h(body,8)
	var title:Label=ui._text(heading,"Примерка · "+str(current.get("nick","Герой")) if comparison else "Облик · "+str(current.get("nick","Герой")),27,ui.GOLD,true)
	title.size_flags_horizontal=Control.SIZE_EXPAND_FILL
	var scroll_y:int=ui.center_scroll.scroll_vertical
	var close:Button=ui._button(heading,"Закрыть",func():
		if ui.modal!=overlay:return
		ui._close_modal()
		if is_instance_valid(ui.center_scroll):ui.center_scroll.set_deferred("scroll_vertical",scroll_y),112,34,ui.TEAL)
	close.set_meta("visual_inspector_close",true)
	var subtext:String="Вид на момент открытия. Надетые вещи и достижения не изменены."
	if cosmetic:subtext="Только примерка заслуженного украшения «%s». Не выбрано, ничего не расходуется. ГС, мощь и облик снаряжения не меняются."%str(item.get("name","Облик"))
	elif comparison:subtext="Только примерка предмета «%s». Не экипировано, ничего не расходуется."%str(item.get("name","Предмет"))
	ui._text(body,subtext,16,ui.IVORY,true)
	var row:HBoxContainer=ui._h(body,8)
	var stages:Array[Control]=[]
	var images:Array[TextureRect]=[]
	for i in actors.size():
		var actor:Dictionary=actors[i]
		var side:PanelContainer=ui._panel(row,Color("101a23"),Color("665842") if i==0 else ui.TEAL,5)
		side.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		var content:VBoxContainer=ui._v(side,3)
		var state_text:String=("СЕЙЧАС · ВЫБРАНО" if i==0 else "ПРИМЕРКА · НЕ ВЫБРАНО") if cosmetic else ("СЕЙЧАС · НАДЕТО" if i==0 else "ЕСЛИ НАДЕТЬ · НЕ ЭКИПИРОВАНО")
		var state:Label=ui._text(content,state_text,17,ui.GOLD if i==0 else ui.TEAL,true)
		state.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		if cosmetic:
			var slot:String=str(item.get("slot",""))
			var chosen:Dictionary=Economy.cosmetic_visuals(actor).get(slot,{})
			var choice:Label=ui._text(content,str(ui.COSMETIC_SLOTS.get(slot,slot))+": "+str(chosen.get("name","Без украшения")),15,ui.GOLD if i==0 else ui.TEAL,true)
			choice.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			choice.set_meta("visual_inspector_cosmetic_choice",str(chosen.get("id","")))
		elif comparison:
			var slot:String=str(item.get("slot",""))
			var physical:Dictionary=actor.get("equipment",{}).get(slot,{})
			var exact:String=str(ui.SLOT_NAMES.get(slot,slot))+": "+str(physical.get("name","Пустой слот"))
			if not physical.is_empty():exact+=" · %s · ур. %d · +%d"%[ui._rarity_name(ui._rarity(physical)),int(physical.get("level",1)),int(physical.get("upgrade",0))]
			var item_label:Label=ui._text(content,exact,15,ui._rarity_color(ui._rarity(physical)) if not physical.is_empty() else ui.MUTED,true)
			item_label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
			item_label.set_meta("visual_inspector_slot_item",str(physical.get("id","")))
		var stage=Control.new();stage.clip_contents=true;stage.size_flags_horizontal=Control.SIZE_EXPAND_FILL
		stage.mouse_filter=Control.MOUSE_FILTER_IGNORE;stage.set_meta("visual_inspector_stage",i)
		content.add_child(stage);stages.append(stage)
		var field=ColorRect.new();field.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);field.mouse_filter=Control.MOUSE_FILTER_IGNORE
		var shader=Shader.new()
		shader.code="""shader_type canvas_item;
render_mode unshaded;
uniform vec4 tone:source_color=vec4(.37,.25,.13,1.);
void fragment(){
 vec2 uv=UV;vec2 p=(uv-vec2(.5,.47))*vec2(1.0,1.2);
 float ambient=exp(-length(p)*3.3);
 float arc=length((uv-vec2(.5,.43))*vec2(1.0,.95));
 float rim=(exp(-pow((arc-.42)*130.,2.))+exp(-pow((arc-.445)*110.,2.)))*.023;
 float grain=fract(sin(dot(floor(FRAGCOORD.xy),vec2(12.9898,78.233)))*43758.5453)*.008;
 COLOR=vec4(vec3(.021,.031,.044)+tone.rgb*(ambient*.13+rim)+grain,1.0);
}"""
		var mat=ShaderMaterial.new();mat.shader=shader;mat.set_shader_parameter("tone",ui._class_color(str(actor.get("class_id","warrior"))))
		field.material=mat;stage.add_child(field)
		var hero=TextureRect.new();hero.texture=textures[i];hero.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		hero.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_CENTERED;hero.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR;hero.mouse_filter=Control.MOUSE_FILTER_IGNORE
		hero.set_meta("visual_inspector_texture",i);stage.add_child(hero);images.append(hero)
		var caption:String="%s · Облик %d/6: %s"%[ui._class(actor),ui._visual_tier(actor),ui._visual_tier_name(ui._visual_tier(actor))]
		var small:Label=ui._text(content,caption,16,ui.GOLD,true);small.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		var detail:PackedStringArray=[]
		for label in [ui._outfit_caption(actor),ui._enchant_caption(actor),ui._wing_caption(actor),ui._weapon_skin_caption(actor)]:
			if not str(label).is_empty():detail.append(str(label))
		var description:Label=ui._text(content," · ".join(detail),14,ui.MUTED,true);description.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
		# Retain a common baseline and actual source shape; never crop feathers
		# or make a smaller silhouette look stronger by scaling independently.
		stage.resized.connect(func():_fit(stages,images))
	if comparison:
		var same:bool=textures[0]==textures[1]
		if not same and textures[0].get_size()==textures[1].get_size():
			same=textures[0].get_image().get_data()==textures[1].get_image().get_data()
		if same:ui._text(body,"Этот выбор не меняет отображаемый облик." if cosmetic else "Эта замена не меняет отображаемый облик.",16,ui.MUTED,true)
		else:ui._text(body,"Показан заслуженный эффект на текущей экипировке. Это не результат действия." if cosmetic else "Предпросмотр создан из выбранной вещи и текущей экипировки. Это не результат действия.",15,ui.MUTED,true)
	_resize(overlay,card,stages,images)
	overlay.resized.connect(func():_resize(overlay,card,stages,images))
	close.grab_focus()
	close.focus_next=NodePath(".");close.focus_previous=NodePath(".")

static func _resize(overlay:Control,card:PanelContainer,stages:Array[Control],images:Array[TextureRect])->void:
	if not is_instance_valid(overlay) or not is_instance_valid(card):return
	var view:Vector2=overlay.size
	if view.x<=0 or view.y<=0:view=overlay.get_viewport_rect().size
	var count:int=stages.size()
	var card_w:float=minf(view.x-52,1520 if count==2 else 1040)
	var stage_w:float=maxf(200,floorf((card_w-48-8*(count-1))/count))
	var stage_h:float=maxf(240,minf(760,view.y-222))
	for stage in stages:
		stage.custom_minimum_size=Vector2(stage_w,stage_h)
	_fit(stages,images)

static func _fit(stages:Array[Control],images:Array[TextureRect])->void:
	if stages.is_empty() or stages.size()!=images.size():return
	var common:float=1.0
	for i in stages.size():
		if not is_instance_valid(stages[i]) or not is_instance_valid(images[i]):return
		var canvas_size:Vector2=images[i].texture.get_size()
		if stages[i].size.x<=16 or stages[i].size.y<=16:return
		common=minf(common,minf((stages[i].size.x-16)/canvas_size.x,(stages[i].size.y-16)/canvas_size.y))
	for i in stages.size():
		var display:Vector2=images[i].texture.get_size()*common
		images[i].position=(stages[i].size-display)*.5
		images[i].size=display
		images[i].set_meta("visual_inspector_scale",common)
