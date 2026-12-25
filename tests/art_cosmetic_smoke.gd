extends SceneTree
const Art=preload("res://scripts/art.gd")
const Economy=preload("res://scripts/economy.gd")
const Rig=preload("res://scripts/cosmetic_rig.gd")
const Combat=preload("res://scripts/combat.gd")
func _initialize()->void:_run.call_deferred()
func _run()->void:
	var novice:Dictionary={"id":"test","nick":"Не заслужил","class_id":"warrior","level":4,"avatar":0,"equipment":{},"donated":0,"vip":10,"cosmetic_equipped":{"wing":"wing_vip10","aura":"aura_vip8","weapon_skin":"weapon_vip6","frame":"frame_vip8"}}
	assert(Art.cosmetic_layers(novice,200).is_empty())
	var patron:Dictionary={"id":"fixture","nick":"Тестовый покровитель","class_id":"mage","level":40,"avatar":1,"equipment":{},"donated":90000,"vip":8}
	for pair in [["wing","wing_vip8"],["aura","aura_vip8"],["weapon_skin","weapon_vip6"],["frame","frame_vip8"]]:
		assert(Economy.equip_cosmetic(patron,pair[0],pair[1]).ok)
	var visuals:Dictionary=Economy.cosmetic_visuals(patron)
	print("VALIDATED COSMETIC ROWS: ",visuals.keys())
	var layers:Dictionary=Art.cosmetic_layers(patron,224)
	print("ART LAYERS: ",layers.keys())
	assert(layers.size()==4)
	var base:Texture2D=Art.base_sprite(patron,224,1)
	var composite:Texture2D=Art.sprite(patron,224,1)
	assert(base!=composite)
	var portrait_base:Texture2D=Art.portrait("mage",96,1)
	var portrait_fx:Texture2D=Art.portrait(patron,96,1)
	assert(portrait_fx!=portrait_base)
	var node:=Rig.new()
	root.add_child(node)
	node.configure(patron,224)
	assert(node.get_child_count()==3)
	await process_frame
	await process_frame
	assert(is_instance_valid(node.wing) and is_instance_valid(node.aura) and is_instance_valid(node.weapon))
	node.queue_free()
	await process_frame
	var atlas:=Image.create_empty(896,448,false,Image.FORMAT_RGBA8)
	atlas.fill(Color("#112634"))
	for j in 4:
		var key:String=["wing","aura","weapon_skin","frame"][j]
		var im:Image=layers[key].get_image()
		atlas.blend_rect(im,Rect2i(Vector2i.ZERO,im.get_size()),Vector2i(j*224,0))
	atlas.blend_rect(base.get_image(),Rect2i(0,0,224,224),Vector2i(0,224))
	atlas.blend_rect(composite.get_image(),Rect2i(0,0,224,224),Vector2i(224,224))
	atlas.blend_rect(portrait_fx.get_image(),Rect2i(0,0,96,96),Vector2i(480,224))
	atlas.save_png("/tmp/rubezh_cosmetic_smoke.png")
	print("COSMETIC LAYERS PASS: unearned fake VIP rejected; actual virtual spend fixture 4 visuals, animated 3 layers, cache keys distinct")
	quit()
