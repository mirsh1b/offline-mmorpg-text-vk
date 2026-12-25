extends SceneTree
const Pack=preload("res://scripts/pack_reveal.gd")
const Art=preload("res://scripts/art.gd")
var done: bool=false
func _initialize()->void:
	_run.call_deferred()
func _run()->void:
	var items:Array=[]
	for j in 17:
		items.append({"name":"Предмет %d"%j,"slot":["weapon","helmet","chest","gloves","boots","ring","amulet"][j%7],"rarity":j%6,"level":11,"stats":{"atk":12}})
	var p:=Pack.new()
	p.size=Vector2(940,510)
	root.add_child(p)
	p.finished.connect(func():done=true)
	p.play(items)
	for j in 85:
		if done:
			break
		await create_timer(.1).timeout
	assert(done and p._cards.size()==items.size())
	assert(p.highest==5)
	print("PACK AUTO-REVEAL: all ",p._cards.size()," actual rewards, mythic spectacle.")
	done=false
	p.play(items)
	await process_frame
	p.skip()
	assert(done and p._cards.size()==items.size())
	print("PACK SKIP: all ",p._cards.size()," rewards.")
	p.queue_free()
	await process_frame
	quit(0)
