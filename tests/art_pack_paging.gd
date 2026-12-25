extends SceneTree
const Pack=preload("res://scripts/pack_reveal.gd")
func _initialize()->void:_run.call_deferred()
func _run()->void:
	var items:Array=[]
	for j in 1000:
		items.append({"id":"fixture_%d"%j,"name":"Предмет %d"%j,"slot":["weapon","helmet","chest","ring"][j%4],"rarity":j%6,"level":11,"stats":{"atk":12}})
	var p:=Pack.new()
	p.size=Vector2(940,510)
	root.add_child(p)
	p.play(items)
	await process_frame
	p.skip()
	assert(p.complete)
	assert(p._cards.size()==20)
	assert(p._page_total()==50)
	# Validate every actual input fixture appears exactly once in the display order.
	var seen:Dictionary={}
	for i in range(p._page_total()):
		p._show_page(i)
		assert(p._cards.size()==20)
		for j in range(i*20,i*20+20):
			var id:String=str(p._display_items[j].id)
			assert(not seen.has(id))
			seen[id]=true
		await process_frame
	assert(seen.size()==1000)
	print("PACK LARGE PAGE PASS: ",seen.size()," supplied rewards across ",p._page_total()," pages; max 20 live cards.")
	p.queue_free()
	await process_frame
	quit(0)
