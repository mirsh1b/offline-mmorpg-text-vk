class_name CosmeticRig
extends Node2D
## Cosmetic-only layered renderer. It never grants effects or modifies combat/aura statistics.
const Art=preload("res://scripts/art.gd")
var wing:Sprite2D
var aura:Sprite2D
var weapon:Sprite2D
var clock:float=0.0
var speed:float=1.0
var _offset:float=0.0
var _enabled:bool=true

func configure(actor:Variant, size:int, flipped:bool=false)->void:
	for child in get_children():
		remove_child(child)
		child.queue_free()
	var layers:Dictionary=Art.cosmetic_layers(actor,size)
	wing=null
	aura=null
	weapon=null
	_offset=-size*.5
	if layers.has("aura"):
		aura=_make(layers["aura"],flipped,-4,true)
		aura.position.y=_offset
	if layers.has("wing"):
		wing=_make(layers["wing"],flipped,-3,false)
		wing.position.y=_offset
	if layers.has("weapon_skin"):
		weapon=_make(layers["weapon_skin"],flipped,2,true)
		weapon.position.y=_offset
	_enabled=not layers.is_empty()
	set_process(_enabled)

func _make(texture:Texture2D, flipped:bool, depth:int, additive:bool)->Sprite2D:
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

func _process(delta:float)->void:
	clock+=delta*minf(speed,2.6)
	var wave:float=sin(clock*1.9)
	if is_instance_valid(wing):
		# Gentle opening / closing motion and breathing without distorting the actor itself.
		wing.scale=Vector2(1.02+wave*.075,1.0+sin(clock*1.9+.7)*.025)
		wing.position.y=_offset+sin(clock*1.9+.4)*2.6
		wing.modulate.a=.84+.14*maxf(0.0,sin(clock*2.7+.3))
	if is_instance_valid(aura):
		var pulse:float=sin(clock*2.5)
		aura.scale=Vector2(1.02+pulse*.055,1.00+pulse*.018)
		aura.modulate.a=.65+.22*maxf(0.0,pulse)
	if is_instance_valid(weapon):
		weapon.modulate.a=.69+.28*maxf(0.0,sin(clock*3.2))
		weapon.scale=Vector2.ONE*(1.0+sin(clock*2.8)*.035)
