class_name BattleView
extends Control
## Animated deterministic replay: reads the authoritative Combat result, never rolls RNG or changes rewards.
signal finished
signal target_selected(index:int)
signal visible_events_changed(count:int,terminal:bool)
signal tactical_camera_changed(camera:Dictionary)
const CameraMemory=preload("res://scripts/mass_camera_memory.gd")
var _manual_camera=CameraMemory.new()
var _camera_manual_mode:bool=false
const TeamView=preload("res://scripts/team_battle_view.gd")
var team_view: Control
var _actor_presentation:Dictionary={}
var _mass_nameplates_detailed:bool=false
const Art = preload("res://scripts/art.gd")
const CosmeticRigScript=preload("res://scripts/cosmetic_rig.gd")
const WeaponGlow=preload("res://scripts/weapon_glow.gd")
const BowVFX=preload("res://scripts/bow_projectile_fx.gd")
const HUD=preload("res://scripts/battle_hud_skin.gd")
const AbilityPresentation=preload("res://scripts/ability_event_presentation.gd")
const AbilityFX=preload("res://scripts/ability_fx.gd")
const Painterly=preload("res://scripts/ability_painterly_fx.gd")
const Choreography=preload("res://scripts/ability_choreography.gd")
const Grounded=preload("res://scripts/grounded_actor_visual.gd")
var _prototype_active_actor:int=-1
# Render-only one current Archer launch; never stored in Combat or saves.
var _solo_arrow_launch:Dictionary={}
var _ability_layer:Node2D
var _manual_fx_cursor=AbilityPresentation.new()
var _presentation_rows:Dictionary={}
var _presentation_count:int=0
const W: float = 960.0
const H: float = 476.0
const GOLD = Color("#dcb773")
const IVORY = Color("#f3dfb7")
const HEALTH = Color("#8e353d")
const FRIEND = Color("#70b09b")
const ENEMY = Color("#ed9a76")
var speed_multiplier: float = 1.0
var result: Dictionary = {}
var events: Array = []
var running: bool = false
var completed: bool = false
var index: int = 0
var elapsed: float = 0.0
var stage: ArenaStage
var _backfill:TextureRect
var fighters: Array[Node2D] = []
var group_sprites: Array = [[], []]
var event_tween: Tween
var time_tweens: Array[Tween] = []
var _readable_label_tweens:Array[Tween]=[]
var _generation: int = 0
var _impact_nodes: Array[Node] = []
var _background_key: String = "arena"

class ArenaStage extends Node2D:
	var host: BattleView
	var backdrop: Texture2D
	var font: Font
	var max_hp: Array[int] = [1,1]
	var hp: Array[int] = [1,1]
	var shown_hp: Array[float] = [1.0,1.0]
	var shields: Array[int] = [0,0]
	var effects: Array = [[], []]
	var alive: Array[int] = [1,1]
	var groups: Array[int] = [1,1]
	var names: Array[String] = ["Герой","Соперник"]
	var levels: Array[int] = [1,1]
	var round_n: int = 0
	var total_rounds: int = 0
	var skill_text: String = "Приготовьтесь к сражению"
	var log_text: String = ""
	var completed: bool = false
	var win: bool = false
	var winner: int = 0
	var final_reason: String = ""
	var energy: float = 0.0
	var _run_time: float = 0.0
	func _process(delta: float) -> void:
		_run_time += delta*maxf(0.5,host.speed_multiplier)
		for j in 2:
			shown_hp[j] = lerpf(shown_hp[j],float(hp[j]),minf(delta*8.0*host.speed_multiplier,1.0))
		energy = maxf(0.0,energy-delta*3.0)
		# Feet stay on their measured arena floor even during idle and
		# enemy actions. Local lean is applied atomically by the Tween
		# helper, not a vertical bob of the whole visible sprite.
		for j in 2:host._sync_contact_shadow(j)
		queue_redraw()
	func _label(text: String,pos: Vector2,px: int,c: Color,width: float=-1, align: HorizontalAlignment=HORIZONTAL_ALIGNMENT_LEFT) -> void:
		if font==null:
			return
		draw_string_outline(font,pos,text,align,width,px,2,Color("#101820"))
		draw_string(font,pos,text,align,width,px,c)
	func _center(text: String,y: float,px: int,c: Color,x: float=0.0,width: float=960.0) -> void:
		_label(text,Vector2(x,y),px,c,width,HORIZONTAL_ALIGNMENT_CENTER)
	func _panel(r: Rect2,c: Color,edge: Color=GOLD) -> void:
		HUD.plate(self,r,c,edge,true)
	func _effect_color(effect: String) -> Color:
		if effect.contains("Щит") or effect.contains("стойка") or effect.contains("кожа"):
			return Color("#81b9dd")
		if effect.contains("Тень"):
			return Color("#cfa6e8")
		if effect.contains("Кров"):
			return Color("#f16870")
		if effect.contains("Гор") or effect.contains("Ярость"):
			return Color("#efaa59")
		return Color("#e1c572")
	func _healthbar(j: int,x: float,y: float) -> void:
		var accent:Color=FRIEND if j==0 else ENEMY
		var r:=Rect2(x,y,300,46)
		_panel(r,HUD.INK,accent.darkened(.17))
		_label(names[j],Vector2(x+8,y+18),16,IVORY,218)
		_label("Ур. %d"%levels[j],Vector2(x+228,y+18),12,GOLD,64,HORIZONTAL_ALIGNMENT_RIGHT)
		var bar:=Rect2(x+8,y+24,284,14)
		var hp_ratio:float=clampf(shown_hp[j]/float(max_hp[j]),0.0,1.0)
		var shield_ratio:float=clampf(float(shields[j])/max_hp[j],0.0,1.0)
		HUD.health(self,bar,hp_ratio,accent,shield_ratio)
		_label("%d / %d"%[hp[j],max_hp[j]],Vector2(bar.position.x,y+35),11,IVORY,bar.size.x,HORIZONTAL_ALIGNMENT_CENTER)
		var tx:float=x+2.0
		var sy:float=y+49.0
		for e in effects[j]:
			var status:String=str(e)
			var col:Color=_effect_color(status)
			var width:float=minf(296.0,font.get_string_size(status,HORIZONTAL_ALIGNMENT_LEFT,-1,11).x+20.0)
			if tx+width>x+300:tx=x+2;sy+=18
			var chip:=Rect2(tx,sy,width,16)
			HUD.plate(self,chip,Color(.045,.065,.083,.87),col)
			draw_texture_rect(Art.status_icon(status,16),Rect2(tx+2,sy+2,12,12),false)
			_label(status,Vector2(tx+15,sy+12),11,col,width-15)
			tx+=width+3.0
		if groups[j]>1:
			if tx>x+2:sy+=18
			_label("Отряд %d/%d"%[alive[j],groups[j]],Vector2(x+6,sy+13),12,GOLD)
	func _draw() -> void:
		if backdrop!=null:
			draw_texture_rect(backdrop,Rect2(0,0,960,476),false)
		else:
			draw_rect(Rect2(0,0,960,476),Color("#252131"))
		draw_rect(Rect2(0,0,960,72),Color(.02,.03,.045,.28))
		draw_rect(Rect2(0,0,960,476),Color(0.04,0.032,0.05,.15))
		draw_rect(Rect2(1,1,958,474),Color(.40,.49,.48,.78),false,1.0)
		# Contact shadows are actual children of the animated actors, not
		# stale stage draw commands. They are drawn under those sprites.
		_healthbar(0,18,12)
		_healthbar(1,642,12)
		_panel(Rect2(408,12,144,42),HUD.INK,GOLD.darkened(.20))
		_center("РАУНД",27,11,GOLD,408,144)
		_center("%02d / %02d"%[round_n,total_rounds],46,17,IVORY,408,144)
		# The smaller narration plate leaves the illustrated arena visible.
		_panel(Rect2(18,425,924,36),Color(.045,.065,.083,.90),Color("#9a895f"))
		_center(skill_text,439,14,GOLD_LIGHT(),18,924)
		_center(log_text,455,11,IVORY,18,924)
		if energy>0.0:
			draw_rect(Rect2(10,10,940,456),Color(1.0,.7,.35,energy*.13),false,6)
	func GOLD_LIGHT() -> Color:
		return Color("#ffdea2")

func _ready() -> void:
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if custom_minimum_size.y<365:
		custom_minimum_size = Vector2(0,365)
	_ensure_stage()
	resized.connect(_fit)
	_fit()

func _ensure_stage() -> void:
	if is_instance_valid(stage):
		return
	_backfill=TextureRect.new()
	_backfill.mouse_filter=Control.MOUSE_FILTER_IGNORE
	_backfill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backfill.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
	_backfill.stretch_mode=TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_backfill.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	_backfill.modulate=Color(.44,.55,.64,.65)
	add_child(_backfill)
	stage = ArenaStage.new()
	stage.host = self
	stage.font = Art.battle_font()
	stage.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	add_child(stage)
	stage.z_index = 0
	_fit()

func _fit() -> void:
	if not is_instance_valid(stage):
		return
	var fit: float = maxf(.001,minf(size.x/W,size.y/H))
	stage.scale = Vector2(fit,fit)
	stage.position = (size-Vector2(W,H)*fit)*.5

func _scene_for(actor: Dictionary) -> String:
	var v: String = str(actor.get("art_variant",""))
	if v.contains("goblin"):
		return "forest"
	if v.contains("mine") or v in ["golem","miner"]:
		return "mine"
	if v in ["skeleton","ghoul","necromancer","lich"]:
		return "crypt"
	if v.contains("fire") or v=="sentinel":
		return "volcano"
	if v.contains("dragon") or v in ["drake","world_boss"]:
		return "boss"
	if v=="tower_guard":
		return "tower"
	return "arena"

func _clear_replay() -> void:
	_prototype_active_actor=-1
	_solo_arrow_launch.clear()
	_generation+=1
	if is_instance_valid(_ability_layer):_ability_layer.clear()
	_presentation_rows.clear();_presentation_count=0
	if is_instance_valid(event_tween):
		event_tween.kill()
	for t in time_tweens:
		if is_instance_valid(t):
			t.kill()
	time_tweens.clear();_readable_label_tweens.clear()
	for n in _impact_nodes:
		if is_instance_valid(n):
			n.queue_free()
	_impact_nodes.clear()
	for n in fighters:
		if is_instance_valid(n):
			n.queue_free()
	fighters.clear()
	group_sprites=[[], []]

func _team_field() -> Control:
	_camera_manual_mode=false
	_ensure_stage()
	_clear_replay()
	running=false
	completed=false
	stage.hide()
	_backfill.hide()
	if is_instance_valid(team_view):
		remove_child(team_view)
		team_view.queue_free()
	team_view=TeamView.new()
	team_view.set_actor_presentation(_actor_presentation)
	team_view.set_mass_nameplates_detailed(_mass_nameplates_detailed)
	team_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(team_view)
	team_view.set_speed(speed_multiplier)
	team_view.finished.connect(func():finished.emit())
	team_view.target_selected.connect(func(index:int):target_selected.emit(index))
	team_view.visible_events_changed.connect(func(count:int,terminal:bool):visible_events_changed.emit(count,terminal))
	team_view.camera_changed.connect(func(camera:Dictionary):
		if _camera_manual_mode:_manual_camera.remember(camera)
		tactical_camera_changed.emit(camera)
	)
	return team_view

func show_snapshot(snapshot:Dictionary,session_token:String="",presentation_start:int=-1) -> void:
	var camera:Dictionary=_manual_camera.advance(snapshot,session_token)
	var fx_start:int=presentation_start
	if fx_start<0:
		var token:String=session_token if not session_token.is_empty() else "standalone-view:%d"%get_instance_id()
		fx_start=_manual_fx_cursor.advance(snapshot,token,session_token.is_empty())
	var view:Control=_team_field()
	_camera_manual_mode=true
	view.show_snapshot(snapshot,fx_start)
	restore_tactical_camera(camera)

func restore_tactical_camera(camera:Dictionary)->void:
	if camera.has("zoom") and camera.has("focus") and is_instance_valid(team_view) and team_view.mass_mode:
		team_view.set_zoom(float(camera["zoom"]),camera["focus"])

func tactical_camera_state()->Dictionary:
	return team_view.camera_state() if is_instance_valid(team_view) and team_view.mass_mode else {}

func set_actor_presentation(metadata:Dictionary)->void:
	_actor_presentation=metadata.duplicate(true)
	if is_instance_valid(team_view):team_view.set_actor_presentation(_actor_presentation)

func set_mass_nameplates_detailed(enabled:bool)->void:
	_mass_nameplates_detailed=enabled
	if is_instance_valid(team_view):team_view.set_mass_nameplates_detailed(enabled)

func set_target(index:int) -> void:
	if is_instance_valid(team_view):team_view.set_target(index)

func play(battle_result: Dictionary) -> void:
	_manual_fx_cursor.reset()
	_ensure_stage()
	if bool(battle_result.get("team_mode",false)) or battle_result.get("initial_units",[]).size()>2:
		_team_field().play(battle_result)
		return
	if is_instance_valid(team_view):
		remove_child(team_view)
		team_view.queue_free()
		team_view=null
	stage.show()
	_backfill.show()
	_clear_replay()
	result=battle_result
	events=result.get("events",[])
	index=0
	elapsed=0.0
	running=true
	completed=false
	stage.completed=false
	stage.round_n=0
	stage.total_rounds=int(result.get("rounds",0))
	stage.skill_text="Сражение начинается"
	stage.log_text="Исход определяется боевым движком"
	stage.energy=0.0
	_presentation_rows=AbilityPresentation.initial_rows(result);_presentation_count=0
	var initial_a:Dictionary=AbilityPresentation.initial_unit(result,0)
	var initial_b:Dictionary=AbilityPresentation.initial_unit(result,1)
	stage.effects=[initial_a.get("effects",[]),initial_b.get("effects",[])]
	stage.shields=[int(initial_a.get("shield",0)),int(initial_b.get("shield",0))]
	var a: Dictionary = result.get("a",{})
	var b: Dictionary = result.get("b",{})
	stage.names=[str(a.get("nick",result.get("a_name","Герой"))),str(b.get("nick",result.get("b_name","Соперник")))]
	stage.levels=[int(a.get("level",1)),int(b.get("level",1))]
	stage.max_hp=[maxi(1,int(result.get("a_max_hp",1))),maxi(1,int(result.get("b_max_hp",1)))]
	stage.hp=[clampi(int(result.get("a_start_hp",stage.max_hp[0])),0,stage.max_hp[0]),clampi(int(result.get("b_start_hp",stage.max_hp[1])),0,stage.max_hp[1])]
	stage.shown_hp=[float(stage.hp[0]),float(stage.hp[1])]
	stage.groups=[clampi(int(a.get("group_size",1)),1,4),clampi(int(b.get("group_size",1)),1,4)]
	stage.alive=[clampi(ceili(float(stage.hp[0])*stage.groups[0]/stage.max_hp[0]),0,stage.groups[0]),clampi(ceili(float(stage.hp[1])*stage.groups[1]/stage.max_hp[1]),0,stage.groups[1])]
	_background_key = _scene_for(b)
	stage.backdrop=Art.background(_background_key)
	_backfill.texture=stage.backdrop
	Painterly.prepare()
	for j in 2:
		var actor: Dictionary = a if j==0 else b
		var container := Node2D.new()
		container.name = "Combatant%d"%j
		container.position = Vector2(305,358) if j==0 else Vector2(655,358)
		container.z_index=1
		stage.add_child(container)
		fighters.append(container)
		Grounded.attach_shadow(container,119.0 if bool(actor.get("boss",false)) else 94.0,FRIEND if j==0 else ENEMY)
		var groups: int = stage.groups[j]
		for g in groups:
			var sp := Sprite2D.new()
			var max_size: int = 188 if bool(actor.get("boss",false)) else 145 if groups==1 else 114
			sp.texture=Art.base_sprite(actor,max_size*2,int(actor.get("avatar",0)))
			sp.scale=Vector2(.5,.5)
			sp.centered=true
			sp.position=Vector2((g-(groups-1)*.5)*46.0,-(max_size*.5)+1.0+absf(g-(groups-1)*.5)*8)
			sp.flip_h = j==1
			sp.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
			sp.set_meta("pose_size",max_size*2)
			var floor:=Vector2((g-(groups-1)*.5)*46.0,absf(g-(groups-1)*.5)*8.0)
			Grounded.plant(sp,actor,max_size*2,"idle",floor)
			if g>=stage.alive[j]:sp.modulate.a=.15
			container.add_child(sp)
			WeaponGlow.attach(sp,actor,max_size*2,int(actor.get("avatar",0)),"idle",true)
			var rig=CosmeticRigScript.new()
			rig.position=Vector2(sp.get_meta("ground_floor",Vector2.ZERO))
			container.add_child(rig)
			rig.configure(actor,max_size*2,j==1)
			rig.scale=Vector2(.5,.5)
			rig.set_speed(speed_multiplier)
			group_sprites[j].append(sp)
		_sync_contact_shadow(j)
	_fit()
	visible_events_changed.emit(0,false)
	if events.is_empty():
		_complete()
	else:
		var g: int = _generation
		event_tween = create_tween().set_speed_scale(speed_multiplier)
		event_tween.tween_interval(.45)
		event_tween.tween_callback(func(): 
			if g==_generation and running:
				_step()
		)

func set_speed(mult: float) -> void:
	speed_multiplier = clampf(mult,0.25,16.0)
	if is_instance_valid(_ability_layer):_ability_layer.set_speed(speed_multiplier)
	if is_instance_valid(team_view):team_view.set_speed(speed_multiplier)
	for node in fighters:
		if is_instance_valid(node):
			for child in node.get_children():
				if child.has_method("set_speed"):child.set_speed(speed_multiplier)
	if is_instance_valid(event_tween) and event_tween.is_valid():
		event_tween.set_speed_scale(speed_multiplier)
	for t in time_tweens:
		if is_instance_valid(t) and t.is_valid():
			t.set_speed_scale(minf(speed_multiplier,4.0) if t in _readable_label_tweens else speed_multiplier)

func skip() -> void:
	if is_instance_valid(team_view):
		team_view.skip()
		return
	if running and not completed:
		if is_instance_valid(event_tween):
			event_tween.kill()
		for t in time_tweens:
			if is_instance_valid(t) and t.is_valid():
				t.kill()
		for n in _impact_nodes:
			if is_instance_valid(n):
				n.queue_free()
		_impact_nodes.clear()
		_complete()

func _track(t: Tween) -> Tween:
	time_tweens = time_tweens.filter(func(x): return is_instance_valid(x) and x.is_valid())
	time_tweens.append(t)
	return t

func _sync_contact_shadow(actor:int)->void:
	if actor<0 or actor>=fighters.size() or not is_instance_valid(fighters[actor]):return
	Grounded.sync_shadow(fighters[actor],group_sprites[actor],stage.shields[actor]>0,false,stage.hp[actor]>0)

func _lean_actor(actor:int,angle:float)->void:
	if actor<0 or actor>=group_sprites.size():return
	for sp in group_sprites[actor]:
		if is_instance_valid(sp) and sp.modulate.a>.15:Grounded.set_lean(sp,angle)
	if actor<fighters.size() and is_instance_valid(fighters[actor]):
		for child in fighters[actor].get_children():
			if child is Node2D and child.has_method("set_speed"):child.rotation=angle
	_sync_contact_shadow(actor)

func _berserker_pose(actor: int, pose: String) -> bool:
	if actor < 0 or actor >= fighters.size():return false
	var data:Dictionary=result.get("a",{}) if actor==0 else result.get("b",{})
	if not str(data.get("class_id","")) in ["berserker","archer"]:return false
	var skin:int=int(data.get("avatar",0))
	if pose!="idle" and not Art.has_pose(data,pose,skin):return false
	for sp in group_sprites[actor]:
		if not is_instance_valid(sp):continue
		var size:int=int(sp.get_meta("pose_size",290))
		sp.texture=Art.base_sprite(data,size,skin) if pose=="idle" else Art.sprite_pose(data,pose,size,skin)
		sp.set_meta("visual_pose",pose)
		if pose=="attack" and sp.has_meta("solo_release_event"):sp.remove_meta("solo_release_event")
		Grounded.replant(sp,data,size,pose)
		WeaponGlow.attach(sp,data,size,skin,pose,true)
	_sync_contact_shadow(actor)
	# The static cosmetic weapon overlay must not resemble a second blade
	# during a swing. Wings/aura and the actor's earned outfit are unaffected.
	for child in fighters[actor].get_children():
		if child.has_method("set_speed"):
			var weapon:Variant=child.get("weapon")
			if is_instance_valid(weapon):weapon.visible=false # exact owner weapon is already drawn
	return true

func _ability_cue(ev:Dictionary)->Dictionary:
	var actor:int=int(ev.get("actor",-1));var target:int=int(ev.get("target",-1))
	if actor not in [0,1] or target not in [0,1]:return {}
	var actor_row:Dictionary=result.get("a",{}) if actor==0 else result.get("b",{})
	var target_row:Dictionary=result.get("a",{}) if target==0 else result.get("b",{})
	# Only use pre-event HP/rage after the exact sequential visible prefix.
	if _presentation_count==index-1:
		actor_row=_presentation_rows.get(actor,actor_row);target_row=_presentation_rows.get(target,target_row)
	else:
		# Seeking a nonsequential source index never invents pre-event state.
		actor_row=actor_row.duplicate();target_row=target_row.duplicate()
		for k in ["hp","max_hp","rage"]:actor_row.erase(k);target_row.erase(k)
	var cue:Dictionary=AbilityPresentation.describe(ev,actor_row,target_row)
	if not cue.is_empty():
		cue["external_arrow"]=str(actor_row.get("class_id",""))=="archer"
		# Only solo actual direct cues and separately recorded statuses opt in.
		# Team and manual never set these flags. No inference from outcomes.
		cue["visual_event_index"]=index;cue["visual_facing"]=1.0 if actor==0 else -1.0
		if cue.direct and cue.style in Painterly.STYLES:
			cue["painterly"]=true
			var profile:Dictionary=Choreography.profile(str(cue.style))
			cue["visual_windup_span"]=float(profile.get("strike",.24))
			cue["visual_scale"]=float(profile.get("fx_scale",1.0))
		elif not cue.direct and cue.style in Painterly.STATUSES:cue["painterly_status"]=true
	return cue

func _prototype_sprite(actor:int)->Sprite2D:
	if actor not in [0,1] or group_sprites[actor].is_empty():return null
	return group_sprites[actor][0]

func _prototype_origin(actor:int,cue:Dictionary)->Vector2:
	var facing:float=float(cue.get("visual_facing",1.0 if actor==0 else -1.0))
	var body:Node2D=fighters[actor]
	var fallback:Vector2=body.position+Vector2(facing*23.0,-83.0)
	var sprite:Sprite2D=_prototype_sprite(actor)
	if not is_instance_valid(sprite):return fallback
	var data:Dictionary=result.get("a",{}) if actor==0 else result.get("b",{})
	var size:int=int(sprite.get_meta("pose_size",290))
	var pose:String=str(sprite.get_meta("visual_pose","idle"))
	var style:String=str(cue.style);var hero:bool=not bool(data.get("is_enemy",false))
	if (style in Painterly.BLADES or (style in Painterly.ARCHER and pose=="attack")) and hero:
		var mask_anchor:Dictionary=Painterly.weapon_anchor(stage,sprite,data,size,pose,"bow" if style in Painterly.ARCHER else "blade",fallback)
		if float(mask_anchor.alpha)>=.44:
			cue["visual_origin_alpha"]=float(mask_anchor.alpha);cue["visual_origin_source"]="weapon_mask"
			return mask_anchor.point
		# Fall through to explicit body contour fallback, never call a
		# transparent bounding midpoint the actual weapon release.

	if style in Painterly.RANGED and not style in Painterly.ARCHER:
		var hand:Dictionary=Painterly.casting_hand(stage,sprite,data,size,facing,fallback)
		cue["visual_release_alpha"]=float(hand.alpha);cue["visual_release_anchor"]=Vector2(hand.point)
		cue["visual_origin_source"]="arm_height_contour" if float(hand.alpha)>=.44 else "unverified"
		# A documented 2px outward launch offset avoids burying the core
		# in the sampled actual hand/forearm contour; alpha is the anchor.
		return Vector2(hand.point)+Vector2(facing*2.0,0)
	# Shield and genuine enemy rasters: opaque front of the actual sprite,
	# never a hero mask on the enemy or a sword mask claimed as shield.
	var torso:Vector2=Painterly.torso_point(stage,sprite,data,size,pose,facing,fallback)
	var contour:Dictionary=Painterly.silhouette_contact(stage,sprite,torso,-facing)
	cue["visual_origin_alpha"]=float(contour.alpha);cue["visual_origin_source"]="body_contour_fallback" if float(contour.alpha)>=.44 else "unverified"
	return contour.point

func _prototype_contact(target:int,cue:Dictionary)->Vector2:
	var facing:float=float(cue.get("visual_facing",1.0))
	var fallback:Vector2=fighters[target].position+Vector2(-facing*12.0,-88.0)
	var sprite:Sprite2D=_prototype_sprite(target)
	if not is_instance_valid(sprite):return fallback
	var data:Dictionary=result.get("a",{}) if target==0 else result.get("b",{})
	var size:int=int(sprite.get_meta("pose_size",290))
	var contact:Vector2=Painterly.torso_point(stage,sprite,data,size,str(sprite.get_meta("visual_pose","idle")),-facing*.7,fallback)
	if str(cue.style) in Painterly.BLADES:
		var foot:Vector2=stage.to_local(sprite.to_global(Vector2(sprite.get_meta("foot_offset",Vector2.ZERO))))
		var height:float=float(size)*absf(sprite.scale.y)
		var blade:Vector2=_prototype_origin(int(cue.actor),cue)
		contact.y=clampf(blade.y,foot.y-height*.67,foot.y-maxf(5.0,height*.04))
	var contour:Dictionary=Painterly.silhouette_contact(stage,sprite,contact,facing)
	if str(cue.kind)=="miss":
		var miss:Dictionary=Painterly.miss_endpoint(stage,sprite,contour.point,facing)
		cue["visual_contact_alpha"]=0.0;cue["visual_miss_alpha"]=float(miss.alpha)
		cue["visual_miss_clearance"]=float(miss.clearance);cue["visual_miss_verified"]=bool(miss.verified)
		return miss.point
	cue["visual_contact_alpha"]=float(contour.alpha)
	return contour.point

func _ability_emit(cue:Dictionary,phase:String)->void:
	if cue.is_empty():return
	if not is_instance_valid(_ability_layer):
		_ability_layer=AbilityFX.new();stage.add_child(_ability_layer)
	_ability_layer.set_speed(speed_multiplier)
	var a:Vector2=Vector2(305,265) if cue.actor==0 else Vector2(655,265)
	var b:Vector2=Vector2(305,265) if cue.target==0 else Vector2(655,265)
	var visual_body:Node2D=null;var visual_sprite:Sprite2D=null
	if Painterly.enabled(cue):
		var launch:Dictionary=_solo_arrow_launch
		if str(cue.style) in Painterly.ARCHER and not launch.is_empty() and int(launch.event)==int(cue.visual_event_index)-1 and int(launch.actor)==int(cue.actor) and int(launch.target)==int(cue.target):
			# In-flight shaft and later impact use exact prelaunch source and
			# endpoint. Idle art is deliberately shaft-free after release;
			# do not claim its body contour is the earlier opaque bow mask.
			a=launch.origin;b=launch.endpoint;cue.merge(launch.meta,true)
			cue["visual_prelaunch_pose"]=str(launch.pose);cue["visual_launch_event"]=int(launch.event)
			cue["visual_release_pose"]="idle" if bool(launch.released) else ""
		else:a=_prototype_origin(int(cue.actor),cue);b=_prototype_contact(int(cue.target),cue)
		if not str(cue.style) in Painterly.RANGED and phase=="windup":
			visual_body=fighters[int(cue.actor)];visual_sprite=_prototype_sprite(int(cue.actor))
	elif Painterly.status_enabled(cue):
		a=fighters[int(cue.actor)].position+Vector2(0,-70)
		b=fighters[int(cue.target)].position+Vector2(0,-70)
	_ability_layer.add_cue(cue,a,b,phase,float(cue.get("visual_scale",1.0)),visual_body,visual_sprite)

func _painted_melee(cue:Dictionary,ev:Dictionary,actor:int,target:int,start:Vector2,direction:float,g:int)->void:
	var p:Dictionary=Choreography.profile(str(cue.style));var body:Node2D=fighters[actor]
	var data:Dictionary=result.get("a",{}) if actor==0 else result.get("b",{})
	var exact_pose:bool=not bool(data.get("is_enemy",false)) and str(data.get("class_id",""))=="berserker" and Art.has_pose(data,"attack",int(data.get("avatar",0)))
	var key:Dictionary={"from":start,"to":start,"posed":false}
	var back_lean:float=0.0 if exact_pose else -direction*float(p.lean_back)
	var forward_lean:float=0.0 if exact_pose else direction*float(p.lean_forward)
	_prototype_active_actor=actor
	# Gather weight on the real floor. No floating/stretching or early hit.
	event_tween.tween_property(body,"position",start-Vector2(direction*float(p.back),0),float(p.anticipation)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if not exact_pose:event_tween.parallel().tween_method(func(v:float):_lean_actor(actor,v),0.0,back_lean,float(p.anticipation))
	event_tween.tween_callback(func():
		if g!=_generation or not running:return
		key.posed=_berserker_pose(actor,"attack") if exact_pose else false
		# Synchronous final-lean pose measurement; restore anticipation
		# before the next rendered frame. True contact is measured against
		# the actual weapon/body front and actual opponent alpha silhouette.
		if not exact_pose:_lean_actor(actor,forward_lean)
		var origin:Vector2=_prototype_origin(actor,cue);var contact:Vector2=_prototype_contact(target,cue)
		if not exact_pose:_lean_actor(actor,back_lean)
		var whiff:bool=str(cue.kind)=="miss"
		var gap:float=maxf(40.0,float(p.gap)) if whiff else float(p.gap)
		var distance:float=clampf((contact.x-origin.x)*direction-gap,0.0 if whiff else 18.0,295.0)
		key.from=body.position;key.to=body.position+Vector2(direction*distance,0)
		_ability_emit(cue,"windup")
	)
	# Weighted two-beat advance: accelerate to a planted weight transfer,
	# then the last contact beat. It is still a cutout, not invented limbs.
	# The real fitted Sprite2D anchor carries the brush during the lean.
	event_tween.tween_method(func(u:float):
		if g!=_generation or not is_instance_valid(body):return
		var q:float=smoothstep(0.0,.62,u)*.72+smoothstep(.48,1.0,u)*.28
		body.position=Vector2(key.from).lerp(Vector2(key.to),q)
		if not exact_pose:_lean_actor(actor,lerpf(back_lean,forward_lean,q))
	,0.0,1.0,float(p.strike)).set_trans(Tween.TRANS_LINEAR)
	event_tween.tween_callback(func():
		if g==_generation and running:_impact(ev)
	)
	event_tween.tween_interval(float(p.hold))
	event_tween.tween_method(func(u:float):
		if g!=_generation or not is_instance_valid(body):return
		body.position=Vector2(key.to).lerp(start,u)
		if not exact_pose:_lean_actor(actor,lerpf(forward_lean,0.0,u))
	,0.0,1.0,float(p.recovery)).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	event_tween.tween_callback(func():
		if g==_generation and running and bool(key.posed):_berserker_pose(actor,"idle")
	)
	event_tween.tween_interval(float(p.rest))

# The approved draw raster contains a baked nocked shaft. Preserve that
# actual anticipation, then immediately replant the existing shaft-free idle
# raster when its one real projectile is airborne. No invented pose/art.
func _release_solo_archer_pose(actor:int,event_index:int)->bool:
	var sprite:Sprite2D=_prototype_sprite(actor)
	if not is_instance_valid(sprite) or str(sprite.get_meta("visual_pose","idle"))!="attack":return false
	var data:Dictionary=result.get("a",{}) if actor==0 else result.get("b",{})
	if str(data.get("class_id",""))!="archer":return false
	if not _berserker_pose(actor,"idle"):return false
	for sp in group_sprites[actor]:
		if is_instance_valid(sp):sp.set_meta("solo_release_event",event_index)
	return true

func _painted_ranged(cue:Dictionary,ev:Dictionary,actor:int,target:int,start:Vector2,direction:float,g:int)->void:
	var p:Dictionary=Choreography.profile(str(cue.style));var body:Node2D=fighters[actor]
	var archer:bool=str(cue.style) in Painterly.ARCHER
	var shot:Dictionary={"arrow":null,"end":Vector2.ZERO}
	var draw_pose:bool=_berserker_pose(actor,"attack") if archer else false
	var back_lean:float=-direction*float(p.lean_back);var cast_lean:float=direction*float(p.lean_forward)
	_prototype_active_actor=actor
	if archer:event_tween.tween_interval(float(p.anticipation))
	else:
		event_tween.tween_property(body,"position",start-Vector2(direction*float(p.back),0),float(p.anticipation)).set_trans(Tween.TRANS_SINE)
		event_tween.parallel().tween_method(func(v:float):_lean_actor(actor,v),0.0,back_lean,float(p.anticipation))
	event_tween.tween_callback(func():
		if g!=_generation or not running:return
		if not archer:_lean_actor(actor,cast_lean*.42)
		if archer:
			var a:Vector2=_prototype_origin(actor,cue);var b:Vector2=_prototype_contact(target,cue)
			var launch_meta:Dictionary={}
			for k in ["visual_origin_alpha","visual_origin_source","visual_contact_alpha","visual_miss_alpha","visual_miss_clearance","visual_miss_verified"]:
				if cue.has(k):launch_meta[k]=cue[k]
			var source_sprite:Sprite2D=_prototype_sprite(actor)
			var source_pose:String=str(source_sprite.get_meta("visual_pose","idle")) if is_instance_valid(source_sprite) else "unknown"
			_solo_arrow_launch={"event":index-1,"actor":actor,"target":target,"origin":a,"endpoint":b,"pose":source_pose,"meta":launch_meta,"released":false}
			# Exactly one real existing arrow per recorded direct event;
			# same release/target/span as painted tail, no future crit color.
			var arrow:Node2D=BowVFX.make(a,b,false)
			# Render-node proof identity only, never persisted combat metadata.
			arrow.set_meta("solo_arrow_event",index-1)
			arrow.set_meta("solo_arrow_from",a);arrow.set_meta("solo_arrow_to",b)
			arrow.set_meta("solo_arrow_prelaunch_pose",source_pose);arrow.set_meta("solo_arrow_origin_alpha",float(cue.get("visual_origin_alpha",0.0)))
			stage.add_child(arrow);_impact_nodes.append(arrow);shot.arrow=arrow;shot.end=b
			var t:Tween=_track(create_tween().set_speed_scale(speed_multiplier))
			t.tween_property(arrow,"position",b,float(p.strike))
		_ability_emit(cue,"windup")
		# The prelaunch callback above can independently sample actual draw
		# mask and shaft endpoints before the visible shaft-free release.
		# Both happen synchronously before the next rendered flight frame.
		if archer and draw_pose:
			var released:bool=_release_solo_archer_pose(actor,index-1)
			_solo_arrow_launch.released=released
			var filmed_arrow:Node2D=shot.get("arrow") as Node2D
			if is_instance_valid(filmed_arrow):filmed_arrow.set_meta("solo_arrow_released",released)
	)
	if archer:event_tween.tween_interval(float(p.strike))
	else:
		event_tween.tween_property(body,"position",start+Vector2(direction*6,0),float(p.strike)).set_trans(Tween.TRANS_SINE)
		event_tween.parallel().tween_method(func(v:float):_lean_actor(actor,v),cast_lean*.42,cast_lean,float(p.strike))
	event_tween.tween_callback(func():
		if g!=_generation or not running:return
		# Retire the actual shaft at its authored endpoint on the SAME
		# current event boundary, independent of separate Tween order.
		var arrow:Node2D=shot.get("arrow") as Node2D
		if is_instance_valid(arrow):arrow.position=Vector2(shot.end);arrow.queue_free()
		_impact(ev)
	)
	event_tween.tween_interval(float(p.hold))
	if archer:
		event_tween.tween_interval(float(p.recovery))
		event_tween.tween_callback(func():
			if g==_generation and running and draw_pose:_berserker_pose(actor,"idle")
		)
	else:
		event_tween.tween_property(body,"position",start,float(p.recovery)).set_trans(Tween.TRANS_SINE)
		event_tween.parallel().tween_method(func(v:float):_lean_actor(actor,v),cast_lean,0.0,float(p.recovery))
	event_tween.tween_interval(float(p.rest))

func _step() -> void:
	if not running or completed:
		return
	_solo_arrow_launch.clear() # previous actual event is fully recovered
	if index>=events.size():
		_complete()
		return
	var ev: Dictionary = events[index]
	index+=1
	var actor: int = clampi(int(ev.get("actor",0)),0,1)
	var target: int = clampi(int(ev.get("target",1-actor)),0,1)
	var kind: String = str(ev.get("kind","attack"))
	var skill: String = str(ev.get("skill","Удар"))
	var crit: bool = bool(ev.get("crit",false))
	stage.round_n=int(ev.get("round",stage.round_n))
	stage.skill_text="%s · %s"%[stage.names[actor],skill]
	var start: Vector2 = Vector2(305,358) if actor==0 else Vector2(655,358)
	var direction: float = 1.0 if actor==0 else -1.0
	var actor_data: Dictionary = result.get("a",{}) if actor==0 else result.get("b",{})
	var caster: bool = str(actor_data.get("class_id","warrior"))=="mage"
	var archer:bool = str(actor_data.get("class_id",""))=="archer"
	var ranged:bool = caster or archer
	event_tween=create_tween().set_speed_scale(speed_multiplier)
	var g: int = _generation
	var posed:bool=false
	var cue:Dictionary=_ability_cue(ev)
	var prototype:bool=Painterly.enabled(cue)
	if not prototype:_ability_emit(cue,"windup")
	if prototype and not ranged:_painted_melee(cue,ev,actor,target,start,direction,g)
	elif prototype and ranged:_painted_ranged(cue,ev,actor,target,start,direction,g)
	elif kind in ["attack","miss"] and actor!=target and not ranged:
		posed=_berserker_pose(actor,"attack")
		event_tween.tween_property(fighters[actor],"position",start-Vector2(5*direction,0),.055).set_trans(Tween.TRANS_SINE)
		if not posed:event_tween.parallel().tween_method(func(v:float):_lean_actor(actor,v),0.0,-direction*.055,.055)
		event_tween.tween_property(fighters[actor],"position",start+Vector2(64*direction*float(cue.get("motion",1.0)),0),.12).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		if not posed:event_tween.parallel().tween_method(func(v:float):_lean_actor(actor,v),-direction*.055,direction*.095,.12)
		event_tween.tween_callback(func(): 
			if g==_generation and running:
				_impact(ev)
		)
		event_tween.tween_property(fighters[actor],"position",start,.19).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		if not posed:event_tween.parallel().tween_method(func(v:float):_lean_actor(actor,v),direction*.095,0.0,.19)
		event_tween.tween_interval(.16 if crit else .08)
	elif kind in ["attack","miss"] and actor!=target and ranged:
		if archer:posed=_berserker_pose(actor,"attack")
		event_tween.tween_callback(func():
			if g==_generation and running:
				if archer:_bow_projectile(actor,target,crit)
				elif str(cue.get("style","hit"))=="hit":_projectile(actor,target,crit)
		)
		if archer:event_tween.tween_interval(.14) # actual ranged stance, no melee dash
		else:
			event_tween.tween_property(fighters[actor],"position",start+Vector2(10*direction,0),.14).set_trans(Tween.TRANS_QUAD)
			event_tween.parallel().tween_method(func(v:float):_lean_actor(actor,v),0.0,direction*.06,.14)
		event_tween.tween_interval(.10)
		event_tween.tween_callback(func(): 
			if g==_generation and running:
				_impact(ev)
		)
		if archer:event_tween.tween_interval(.14)
		else:
			event_tween.tween_property(fighters[actor],"position",start,.14)
			event_tween.parallel().tween_method(func(v:float):_lean_actor(actor,v),direction*.06,0.0,.14)
		event_tween.tween_interval(.1)
	else:
		event_tween.tween_callback(func(): 
			if g==_generation and running:
				_impact(ev)
		)
		event_tween.tween_interval(.31 if kind in ["status","shield","heal","stun"] else .23)
	event_tween.tween_callback(func():
		if g==_generation and running:
			if posed:_berserker_pose(actor,"idle")
			_lean_actor(actor,0.0)
			_prototype_active_actor=-1
			_step()
	)

func _fx_color(kind: String,crit: bool) -> Color:
	if crit:
		return Color("#fed47c")
	match kind:
		"heal": return Color("#8de0a0")
		"shield": return Color("#92cdff")
		"miss": return Color("#c9d5ea")
		"status","stun": return Color("#c2a3ec")
		"dot": return Color("#f28072")
		"reflect": return Color("#f5bd6d")
	return Color("#e8a177")

func _apply_snapshots(ev: Dictionary) -> void:
	stage.hp=[int(ev.get("a_hp",stage.hp[0])),int(ev.get("b_hp",stage.hp[1]))]
	stage.shields=[int(ev.get("a_shield",stage.shields[0])),int(ev.get("b_shield",stage.shields[1]))]
	stage.effects=[ev.get("a_effects",[]),ev.get("b_effects",[])]
	stage.alive=[int(ev.get("a_alive",1 if stage.hp[0]>0 else 0)),int(ev.get("b_alive",1 if stage.hp[1]>0 else 0))]
	for j in 2:
		for n in group_sprites[j].size():
			var sp: Sprite2D = group_sprites[j][n]
			if n>=stage.alive[j] and sp.modulate.a>.5:
				_track(create_tween().set_speed_scale(speed_multiplier)).tween_property(sp,"modulate:a",.14,.28)
				_track(create_tween().set_speed_scale(speed_multiplier)).tween_method(func(v:float):Grounded.set_lean(sp,v),sp.rotation,-.60 if j==0 else .60,.24)
			elif n<stage.alive[j]:
				sp.modulate.a=1.0

func _impact(ev: Dictionary) -> void:
	var cue:Dictionary=_ability_cue(ev)
	var target:int=clampi(int(ev.get("target",0)),0,1)
	var at:Vector2=Vector2(305,265) if target==0 else Vector2(655,265)
	stage.log_text=str(ev.get("text",""))
	stage.energy=(.9 if bool(cue.get("crit",false)) else .28) if bool(cue.get("contact",false)) else 0.0
	_apply_snapshots(ev)
	if _presentation_count==index-1:
		AbilityPresentation.observe(_presentation_rows,ev);_presentation_count=index
	visible_events_changed.emit(index,false)
	if cue.is_empty():return
	_ability_emit(cue,"impact")
	if not str(cue.label).is_empty():_damage_label(cue.label,at,cue.label_color,cue.crit)
	# Only real HP loss flinches the target; a block/miss/forfeit never hurts.
	if int(cue.damage)>0 and stage.hp[target]>0:
		var p:Vector2=fighters[target].position
		var t:Tween=_track(create_tween().set_speed_scale(speed_multiplier))
		if Painterly.status_enabled(cue) and str(cue.kind) in ["dot","reflect"]:
			t.tween_property(fighters[target],"modulate",Color(1.0,.84,.80,1),.065)
			t.tween_property(fighters[target],"modulate",Color.WHITE,.14)
		elif Painterly.enabled(cue):
			# Honest HP contact only. A compact horizontal recoil and weight
			# shift replace airborne displacement; shield-only and miss skip.
			var push:float=17.0 if cue.crit else 12.0
			t.tween_property(fighters[target],"position",p+Vector2(-push if target==0 else push,0),.055).set_trans(Tween.TRANS_EXPO)
			t.parallel().tween_method(func(v:float):_lean_actor(target,v),0.0,-.055 if target==0 else .055,.055)
			t.parallel().tween_property(fighters[target],"modulate",Color(1.0,.78,.69,1),.055)
			t.tween_property(fighters[target],"position",p,.15).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			t.parallel().tween_method(func(v:float):_lean_actor(target,v),-.055 if target==0 else .055,0.0,.15)
			t.parallel().tween_property(fighters[target],"modulate",Color.WHITE,.15)
		else:
			t.tween_property(fighters[target],"position",p+Vector2(-10 if target==0 else 10,0),.065)
			t.parallel().tween_property(fighters[target],"modulate",Color(1.0,.55,.44,1),.065)
			t.tween_property(fighters[target],"position",p,.13)
			t.parallel().tween_property(fighters[target],"modulate",Color.WHITE,.14)

func _damage_label(value: String, at: Vector2, col: Color, crit: bool) -> void:
	_impact_nodes=_impact_nodes.filter(func(n):return is_instance_valid(n) and not n.is_queued_for_deletion())
	var live:Array=_impact_nodes.filter(func(n):return n is Label and n.has_meta("combat_cue_label"))
	if live.size()>=8:
		var oldest:Label=live.front();oldest.hide();oldest.queue_free()
	var label := Label.new();label.set_meta("combat_cue_label",true)
	label.text=value
	label.add_theme_font_override("font",stage.font)
	label.add_theme_font_size_override("font_size",32 if crit else 25)
	label.add_theme_color_override("font_color",col)
	label.add_theme_color_override("font_outline_color",Color("#160f1d"))
	label.add_theme_constant_override("outline_size",3)
	label.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	label.position=at+Vector2(-140,-105)
	label.size=Vector2(280,44)
	label.z_index=9
	label.mouse_filter=Control.MOUSE_FILTER_IGNORE
	stage.add_child(label)
	_impact_nodes.append(label)
	var t: Tween = _track(create_tween().set_speed_scale(minf(speed_multiplier,4.0)))
	_readable_label_tweens=_readable_label_tweens.filter(func(x):return is_instance_valid(x) and x.is_valid());_readable_label_tweens.append(t)
	t.tween_property(label,"position:y",label.position.y-48,.62).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(label,"modulate:a",0.0,.4).set_delay(.22)
	t.tween_callback(label.queue_free)

func _particles(at: Vector2,col: Color,count: int) -> void:
	var p := GPUParticles2D.new()
	p.position=at
	p.amount=count
	p.lifetime=.55
	p.one_shot=true
	p.explosiveness=1.0
	p.emitting=false
	p.z_index=5
	var mat := ParticleProcessMaterial.new()
	mat.direction=Vector3(0,-1,0)
	mat.spread=180.0
	mat.initial_velocity_min=68.0
	mat.initial_velocity_max=175.0
	mat.gravity=Vector3(0,160,0)
	mat.scale_min=.13
	mat.scale_max=.34
	mat.color=col
	p.process_material=mat
	p.texture=Art.spark_texture()
	p.material=Art.additive_material()
	p.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	stage.add_child(p)
	p.speed_scale=speed_multiplier
	p.emitting=true
	_impact_nodes.append(p)
	var t: Tween = _track(create_tween().set_speed_scale(speed_multiplier))
	t.tween_interval(.8)
	t.tween_callback(p.queue_free)

func _slash(at: Vector2,actor: int,col: Color) -> void:
	var line := Line2D.new()
	var arc:=PackedVector2Array()
	for j in 23:
		var u:float=float(j)/22.0
		arc.append(Vector2(lerpf(-49,49,u),lerpf(-37,32,u)-sin(u*PI)*21.0))
	line.points=arc
	line.width=9
	line.width_curve=Art.slash_curve()
	line.default_color=Color(col.r,col.g,col.b,.9)
	line.antialiased=true
	line.position=at
	line.rotation=.32 if actor==0 else -.8
	line.z_index=6
	stage.add_child(line)
	_impact_nodes.append(line)
	var t: Tween = _track(create_tween().set_speed_scale(speed_multiplier))
	t.tween_property(line,"scale",Vector2(1.35,1.35),.23)
	t.parallel().tween_property(line,"modulate:a",0.0,.28)
	t.tween_callback(line.queue_free)

func _ring(at: Vector2,col: Color) -> void:
	var ring := Line2D.new()
	var pts := PackedVector2Array()
	for n in range(25):
		var rad: float = TAU*float(n)/24.0
		pts.append(Vector2(cos(rad)*56,sin(rad)*18))
	ring.points=pts
	ring.default_color=col
	ring.width=4
	ring.antialiased=true
	ring.position=at
	ring.z_index=6
	ring.scale=Vector2(.6,.6)
	stage.add_child(ring)
	_impact_nodes.append(ring)
	var t: Tween = _track(create_tween().set_speed_scale(speed_multiplier))
	t.tween_property(ring,"scale",Vector2(1.8,1.8),.4)
	t.parallel().tween_property(ring,"modulate:a",0.0,.4)
	t.tween_callback(ring.queue_free)

func _bow_projectile(actor:int,target:int,crit:bool)->void:
	var sprite:Sprite2D=group_sprites[actor][0] if not group_sprites[actor].is_empty() else null
	var data:Dictionary=result.get("a",{}) if actor==0 else result.get("b",{})
	var size:int=int(sprite.get_meta("pose_size",290)) if is_instance_valid(sprite) else 290
	var from:=BowVFX.origin(stage,sprite,data,size,Vector2(305,245) if actor==0 else Vector2(655,245))
	var prelaunch:String=str(sprite.get_meta("visual_pose","idle")) if is_instance_valid(sprite) else "unknown"
	var anchor_alpha:float=0.0
	if prelaunch=="attack" and not bool(data.get("is_enemy",false)):
		var anchor:Dictionary=Painterly.weapon_anchor(stage,sprite,data,size,"attack","bow",from)
		if float(anchor.alpha)>=.44:from=anchor.point;anchor_alpha=float(anchor.alpha)
	var to:=Vector2(655,265) if target==1 else Vector2(305,265)
	var arrow:=BowVFX.make(from,to,crit)
	arrow.set_meta("solo_arrow_event",index-1);arrow.set_meta("solo_arrow_from",from);arrow.set_meta("solo_arrow_to",to)
	arrow.set_meta("solo_arrow_prelaunch_pose",prelaunch);arrow.set_meta("solo_arrow_origin_alpha",anchor_alpha)
	stage.add_child(arrow);_impact_nodes.append(arrow)
	var t:=_track(create_tween().set_speed_scale(speed_multiplier))
	t.tween_property(arrow,"position",to,.24);t.tween_callback(arrow.queue_free)
	# Ordinary/legacy solo replay also should not display a baked nocked
	# shaft during actual flight. Its existing event/timing/target path is
	# unchanged; no group or manual route comes through this helper.
	if prelaunch=="attack":arrow.set_meta("solo_arrow_released",_release_solo_archer_pose(actor,index-1))

func _projectile(actor: int,target: int,crit: bool) -> void:
	var orb:=Sprite2D.new()
	orb.texture=Art.spark_texture()
	orb.material=Art.additive_material()
	orb.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	orb.modulate=Color("#ffe29b") if crit else Color("#a1eeff")
	orb.scale=Vector2(1.45,1.45)
	orb.position=Vector2(305,245) if actor==0 else Vector2(655,245)
	orb.z_index=7
	var tail:=Line2D.new()
	var sign_dir:float=-1.0 if actor==0 else 1.0
	tail.points=PackedVector2Array([Vector2(sign_dir*45,0),Vector2.ZERO])
	tail.width=8
	tail.width_curve=Art.slash_curve()
	tail.default_color=Color(orb.modulate,.6)
	tail.antialiased=true
	tail.material=Art.additive_material()
	orb.add_child(tail)
	stage.add_child(orb)
	_impact_nodes.append(orb)
	var t:Tween=_track(create_tween().set_speed_scale(speed_multiplier))
	t.tween_property(orb,"position",Vector2(655,265) if target==1 else Vector2(305,265),.24)
	t.tween_callback(orb.queue_free)

func _complete() -> void:
	_prototype_active_actor=-1
	_solo_arrow_launch.clear()
	if is_instance_valid(_ability_layer):_ability_layer.clear()
	if completed:
		return
	running=false
	completed=true
	stage.completed=true
	stage.winner=int(result.get("winner",0))
	stage.win=stage.winner==0
	stage.round_n=int(result.get("rounds",stage.round_n))
	stage.hp=[int(result.get("a_hp",stage.hp[0])),int(result.get("b_hp",stage.hp[1]))]
	stage.shown_hp=[float(stage.hp[0]),float(stage.hp[1])]
	stage.shields=[int(result.get("a_shield",0)),int(result.get("b_shield",0))]
	var final_units:Array=result.get("units",[])
	if final_units.size()==2:
		stage.effects=[final_units[0].get("effects",[]),final_units[1].get("effects",[])]
	for j in 2:
		var count: int=clampi(ceili(float(stage.hp[j])*stage.groups[j]/stage.max_hp[j]),0,stage.groups[j])
		stage.alive[j]=count
		fighters[j].position=Vector2(305,358) if j==0 else Vector2(655,358)
		fighters[j].rotation=0.0
		fighters[j].scale=Vector2.ONE
		_berserker_pose(j,"idle")
		fighters[j].modulate=Color.WHITE
		for n in group_sprites[j].size():
			var sp: Sprite2D=group_sprites[j][n]
			sp.modulate.a=1.0 if n<count else .15
			Grounded.set_lean(sp,0 if n<count else -.60 if j==0 else .60)
		_sync_contact_shadow(j)
	var champion: String=stage.names[stage.winner]
	stage.skill_text="ПОБЕДА" if stage.win else "ПОРАЖЕНИЕ"
	stage.log_text="%s · %d раундов · нанесено %d урона"%[champion,stage.round_n,int(result.get("a_damage",0))]
	var card := PanelContainer.new()
	card.position=Vector2(310,171)
	card.size=Vector2(340,126)
	card.add_theme_stylebox_override("panel",HUD.result_style(GOLD if stage.win else Color("#a65d57"),10))
	card.z_index=10
	card.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var content := VBoxContainer.new()
	content.mouse_filter=Control.MOUSE_FILTER_IGNORE
	card.add_child(content)
	var heading := Label.new()
	heading.text=stage.skill_text
	heading.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_override("font",stage.font)
	heading.add_theme_font_size_override("font_size",30)
	heading.add_theme_color_override("font_color",GOLD if stage.win else Color("#e68a81"))
	content.add_child(heading)
	var sub := Label.new()
	sub.text="%s · %d раундов"%[champion,stage.round_n]
	sub.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size",16)
	sub.add_theme_color_override("font_color",IVORY)
	content.add_child(sub)
	var metric := Label.new()
	metric.text="Ваш урон: %d    Лечение: %d"%[int(result.get("a_damage",0)),int(result.get("a_healing",0))]
	metric.horizontal_alignment=HORIZONTAL_ALIGNMENT_CENTER
	metric.add_theme_font_size_override("font_size",13)
	metric.add_theme_color_override("font_color",Color("#b7ad99"))
	content.add_child(metric)
	stage.add_child(card)
	_impact_nodes.append(card)
	card.modulate.a=0.0
	_track(create_tween().set_speed_scale(speed_multiplier)).tween_property(card,"modulate:a",1.0,.24)
	if stage.win:
		_particles(Vector2(480,195),GOLD,33)
	visible_events_changed.emit(events.size(),true)
	finished.emit()

func _magic_sigil(at:Vector2,col:Color)->void:
	var ring:=Node2D.new()
	ring.position=at
	ring.z_index=7
	for j in 3:
		var ln:=Line2D.new()
		var pts:=PackedVector2Array()
		var radius:float=28.0+float(j)*11.0
		for n in range(41):
			var a:float=TAU*float(n)/40.0+float(j)*.25
			pts.append(Vector2(cos(a)*radius,sin(a)*radius*.72))
		ln.points=pts
		ln.width=2.0 if j==1 else 1.5
		ln.default_color=Color(col.r,col.g,col.b,.84)
		ln.antialiased=true
		ring.add_child(ln)
	var diamond:=Line2D.new()
	diamond.points=PackedVector2Array([Vector2(0,-39),Vector2(32,0),Vector2(0,39),Vector2(-32,0),Vector2(0,-39)])
	diamond.width=2
	diamond.default_color=col.lightened(.29)
	diamond.antialiased=true
	ring.add_child(diamond)
	stage.add_child(ring)
	_impact_nodes.append(ring)
	ring.scale=Vector2(.6,.6)
	var t:=_track(create_tween().set_speed_scale(speed_multiplier))
	t.tween_property(ring,"scale",Vector2(1.45,1.45),.38).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(ring,"rotation",.55,.40)
	t.parallel().tween_property(ring,"modulate:a",0.0,.38)
	t.tween_callback(ring.queue_free)

func _fire_burst(at:Vector2,critical:bool)->void:
	for n in 3:
		_particles(at+Vector2((n-1)*18,-8),Color("#ffb76a").lightened(float(n)*.1),18 if critical else 12)
	_ring(at+Vector2(0,25),Color("#e79a57"))
	_magic_sigil(at,Color("#f7b976"))
