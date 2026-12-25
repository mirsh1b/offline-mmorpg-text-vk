extends SceneTree
const Art = preload("res://scripts/art.gd")
const View = preload("res://scripts/battle_view.gd")
const Combat = preload("res://scripts/combat.gd")
var replay_done: bool=false
func _initialize() -> void:
	_run.call_deferred()
func _run() -> void:
	var th: Theme=Art.theme()
	assert(th.default_font_size>10)
	var atlas: Image=Image.create_empty(960,720,false,Image.FORMAT_RGBA8)
	atlas.fill(Color("#17111c"))
	for j in 3:
		var b: Image=Art.background(["city","arena","forest"][j]).get_image()
		if b.is_compressed():b.decompress()
		b.convert(Image.FORMAT_RGBA8)
		b.resize(320,180,Image.INTERPOLATE_LANCZOS)
		atlas.blit_rect(b,Rect2i(0,0,320,180),Vector2i(j*320,0))
	for j in 3:
		var b: Image=Art.background(["packs","volcano","crypt"][j]).get_image()
		if b.is_compressed():b.decompress()
		b.convert(Image.FORMAT_RGBA8)
		b.resize(320,180,Image.INTERPOLATE_LANCZOS)
		atlas.blit_rect(b,Rect2i(0,0,320,180),Vector2i(j*320,180))
	var variants: Array=["warrior","assassin","mage","goblin","goblin_shaman","golem","skeleton","fire_hound","dragon_boss","world_boss"]
	for j in variants.size():
		var s: Image=Art.sprite(variants[j],96,j).get_image()
		atlas.blend_rect(s,Rect2i(0,0,96,96),Vector2i(j*96,368))
		var p: Image=Art.portrait(variants[j],92,j).get_image()
		atlas.blit_rect(p,Rect2i(0,0,92,92),Vector2i(j*96+2,468))
	for row in 2:
		for j in range(7):
			var item: Image=Art.icon(["weapon","helmet","chest","gloves","boots","ring","amulet"][j],(j+row*3)%6,64).get_image()
			atlas.blit_rect(item,Rect2i(Vector2i.ZERO,Vector2i(64,64)),Vector2i(j*67+row*480,584))
	var path: String="/tmp/rubezh_art_atlas.png"
	atlas.save_png(path)
	print("ART ATLAS OK: ",path)
	var v=View.new()
	v.size=Vector2(960,476)
	root.add_child(v)
	v.finished.connect(func(): replay_done=true)
	v.set_speed(8)
	var hero={"id":"test","nick":"Маг Рубежа","class_id":"mage","level":4,"avatar":1,"equipment":{}}
	var enemy: Dictionary=Combat.enemy(0,0)
	var rng=RandomNumberGenerator.new()
	rng.seed=58
	var result: Dictionary=Combat.fight(hero,enemy,rng,true)
	assert(result.events.size()>0)
	v.play(result)
	for t in 140:
		if replay_done:
			break
		await create_timer(.10).timeout
	assert(replay_done)
	assert(v.stage.hp[0]==result.a_hp and v.stage.hp[1]==result.b_hp)
	print("REPLAY COMPLETE: ",result.events.size()," actual events. Winner ",result.winner)
	replay_done=false
	v.play(result)
	await process_frame
	v.skip()
	assert(replay_done)
	assert(v.stage.hp[0]==result.a_hp and v.stage.hp[1]==result.b_hp)
	print("REPLAY SKIP OK")
	v.queue_free()
	await process_frame
	quit(0)
