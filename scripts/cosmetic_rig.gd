class_name CosmeticRig
extends Node2D
## Presentation only: one genuinely equipped wing pair is hinged on the actual
## rendered back/shoulder of the current pose. No second weapon or altered stats.
const Art=preload("res://scripts/art.gd")
const WardrobeWing=preload("res://scripts/wardrobe_wing_layout.gd")
var wing:Sprite2D
var aura:Sprite2D
var weapon:Sprite2D
var clock:float=0.0
var speed:float=1.0
var _offset:float=0.0
var _enabled:bool=true
var _actor:Variant
var _size:int=0
var _skin:int=0
var _body:Sprite2D
var _pose:String=""
var _wing_root:Vector2=Vector2.ZERO
var _aura_root:Vector2=Vector2.ZERO

func configure(actor:Variant,size:int,flipped:bool=false,actor_sprite:Sprite2D=null)->void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var layers:Dictionary=Art.cosmetic_layers(actor,size)
	_actor=actor
	_size=size
	_skin=int(actor.get("avatar",0)) if actor is Dictionary else 0
	_body=actor_sprite
	_pose=""
	wing=null
	aura=null
	weapon=null
	_offset=-size*.5
	if layers.has("aura"):
		aura=_make(layers["aura"],flipped,-1,true)
		aura.position.y=_offset
	if layers.has("wing"):
		wing=_make(layers["wing"],flipped,-1,false)
		wing.position.y=_offset
	if layers.has("weapon_skin"):
		weapon=_make(layers["weapon_skin"],flipped,2,true)
		weapon.position.y=_offset
	_enabled=is_instance_valid(wing) or is_instance_valid(aura) or is_instance_valid(weapon)
	set_process(_enabled)
	_sync_body()

func _make(texture:Texture2D,flipped:bool,depth:int,additive:bool)->Sprite2D:
	var sprite:=Sprite2D.new()
	sprite.texture=texture
	sprite.flip_h=flipped
	sprite.z_index=depth
	sprite.texture_filter=CanvasItem.TEXTURE_FILTER_LINEAR
	if additive:
		var mat:=CanvasItemMaterial.new()
		mat.blend_mode=CanvasItemMaterial.BLEND_MODE_ADD
		sprite.material=mat
	add_child(sprite)
	return sprite

func set_speed(mult:float)->void:
	speed=clampf(mult,.25,16.0)

## Siblings share the same parent. Copy the complete transformed sprite,
## including its planted translation, rather than animate a second floor pivot.
## The two component anchors are refreshed only on an actual new pose.
func _sync_body()->void:
	if not is_instance_valid(_body):return
	transform=_body.transform
	var pose:String=str(_body.get_meta("ground_pose","idle"))
	if pose!=_pose:
		_pose=pose
		if is_instance_valid(wing):
			var frame:Dictionary=Art.wardrobe_wing_frame(_actor,_size,_skin,pose)
			wing.visible=not frame.is_empty()
			if not frame.is_empty():
				wing.texture=frame.texture
				_wing_root=Vector2(frame.root_canvas)-Vector2(frame.canvas_size)*.5
		if is_instance_valid(aura):
			var layout:Dictionary=Art.hero_render_layout(_actor,_size,_skin,pose)
			if not layout.is_empty():
				_aura_root=Vector2(layout.body_x_canvas,layout.feet_y)-Vector2(layout.canvas_size)*.5
	if is_instance_valid(wing):
		wing.flip_h=_body.flip_h
		wing.flip_v=_body.flip_v
		wing.position=Vector2(-_wing_root.x if _body.flip_h else _wing_root.x,-_wing_root.y if _body.flip_v else _wing_root.y)
	if is_instance_valid(aura):
		aura.flip_h=_body.flip_h
		aura.position=Vector2(-_aura_root.x if _body.flip_h else _aura_root.x,_aura_root.y)-Vector2(0,float(_size)*(WardrobeWing.AURA_CONTACT-.5)*aura.scale.y)
	modulate.a=_body.modulate.a

func _process(delta:float)->void:
	clock+=delta*minf(speed,2.6)
	var wave:float=sin(clock*1.9)
	if is_instance_valid(wing):
		# Origin is exactly the opaque clasp; open/close bends only the wing,
		# never translate its root or stretch the character itself.
		wing.scale=Vector2(1.0+wave*.055,1.0+sin(clock*1.9+.7)*.016)
		wing.modulate.a=.96
	if is_instance_valid(aura):
		var pulse:float=sin(clock*2.5)
		aura.scale=Vector2(1.02+pulse*.055,1.00+pulse*.018)
		aura.modulate.a=.65+.22*maxf(0.0,pulse)
	if is_instance_valid(weapon):
		weapon.modulate.a=.69+.28*maxf(0.0,sin(clock*3.2))
	_sync_body()
