extends RefCounted
## Ephemeral chronological world decision heap. Entries retain their actual
## canonical actor references; this structure never mutates actors or RNG.
## Exact order matches World's historical descending _due_order/pop_back:
## (due timestamp, stable NPC array index, finance before decision).
var _entries:Array=[]

func _init(events:Array=[])->void:
	_entries=events.duplicate(false)
	for i in range((_entries.size()>>1)-1,-1,-1):_sift_down(i)

static func _earlier(a:Array,b:Array)->bool:
	if float(a[0])!=float(b[0]):return float(a[0])<float(b[0])
	if int(a[1])!=int(b[1]):return int(a[1])<int(b[1])
	return int(a[3])<int(b[3])

func is_empty()->bool:return _entries.is_empty()
func size()->int:return _entries.size()

func _swap(a:int,b:int)->void:
	var item:Variant=_entries[a]
	_entries[a]=_entries[b];_entries[b]=item

func _sift_down(index:int)->void:
	var i:int=index;var n:int=_entries.size()
	while true:
		var left:int=2*i+1
		if left>=n:return
		var best:int=left;var right:int=left+1
		if right<n and _earlier(_entries[right],_entries[left]):best=right
		if not _earlier(_entries[best],_entries[i]):return
		_swap(i,best);i=best

func push(event:Array)->void:
	_entries.append(event)
	var i:int=_entries.size()-1
	while i>0:
		var parent:int=(i-1)>>1
		if not _earlier(_entries[i],_entries[parent]):break
		_swap(i,parent);i=parent

func pop_earliest()->Array:
	if _entries.is_empty():return []
	var first:Array=_entries[0]
	var last:Array=_entries.pop_back()
	if not _entries.is_empty():
		_entries[0]=last;_sift_down(0)
	return first
