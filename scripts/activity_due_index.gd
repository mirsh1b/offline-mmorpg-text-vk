extends RefCounted
## Derived runtime-only index of the exact earliest pending timestamp.
## Never determines a tie winner, validates reservations or settles rewards.
## Scheduler owns all actual job mutations and synchronizes this index after
## insert/delete/retime. A replaced jobs dictionary creates a fresh index.
## No actor snapshots, worker handles, RNG or derived rows enter the save.
var _jobs:Dictionary
var _entries:Array=[]
var _positions:Dictionary={}
var _healthy:bool=true

func _init(jobs:Dictionary)->void:
	_jobs=jobs
	for id in jobs:
		var entry:Array=_entry(jobs,id)
		if entry.is_empty():_healthy=false;return
		_positions[id]=_entries.size();_entries.append(entry)
	for i in range((_entries.size()>>1)-1,-1,-1):_sift_down(i)

static func _entry(jobs:Dictionary,id:Variant)->Array:
	var j:Variant=jobs.get(id)
	if not id is String or not j is Dictionary or j.get("id")!=id or not j.get("due_ms") is int or int(j["due_ms"])<0 or not j.get("seq") is int:return []
	return [j["due_ms"],j["seq"],id]

static func _earlier(a:Array,b:Array)->bool:
	if int(a[0])!=int(b[0]):return int(a[0])<int(b[0])
	return int(a[1])<int(b[1])

func matches(jobs:Dictionary)->bool:
	return _healthy and is_same(_jobs,jobs) and _entries.size()==jobs.size() and _positions.size()==jobs.size()

func healthy()->bool:return _healthy

func nearest_ms()->int:
	if not _healthy or _entries.is_empty():return -1
	var first:Array=_entries[0]
	# Check the actual live timestamp/sequence, not just a stored index row.
	if _entry(_jobs,first[2])!=first or int(_positions.get(first[2],-1))!=0:
		_healthy=false;return -1
	return int(first[0])

# Enumerate only possible live rows through the requested timestamp.
# The heap is ordered by due_ms first, so a later root excludes its entire
# subtree. Check every visited row (including pruning boundaries) against
# the actual map and its position. The caller still certifies completion
# order/coverage against Scheduler's authoritative full scan before mutation.
func candidates_through(at_ms:int)->Dictionary:
	if not matches(_jobs):return {"ok":false,"ids":[]}
	if _entries.is_empty():return {"ok":true,"ids":[]}
	var ids:Array=[];var stack:Array[int]=[0]
	while not stack.is_empty():
		var i:int=stack.pop_back();var entry:Array=_entries[i]
		if _entry(_jobs,entry[2])!=entry or int(_positions.get(entry[2],-1))!=i or (i>0 and _earlier(entry,_entries[(i-1)>>1])):
			_healthy=false;return {"ok":false,"ids":[]}
		if int(entry[0])>at_ms:continue
		ids.append(entry[2])
		var left:int=2*i+1;var right:int=left+1
		if right<_entries.size():stack.append(right)
		if left<_entries.size():stack.append(left)
	return {"ok":true,"ids":ids}

func _swap(a:int,b:int)->void:
	var temp:Array=_entries[a]
	_entries[a]=_entries[b];_entries[b]=temp
	_positions[_entries[a][2]]=a;_positions[_entries[b][2]]=b

func _sift_up(index:int)->void:
	var i:int=index
	while i>0:
		var parent:int=(i-1)>>1
		if not _earlier(_entries[i],_entries[parent]):return
		_swap(parent,i);i=parent

func _sift_down(index:int)->void:
	var i:int=index;var n:int=_entries.size()
	while true:
		var left:int=2*i+1
		if left>=n:return
		var best:int=left;var right:int=left+1
		if right<n and _earlier(_entries[right],_entries[left]):best=right
		if not _earlier(_entries[best],_entries[i]):return
		_swap(i,best);i=best

func _repair(index:int)->void:
	if index>0 and _earlier(_entries[index],_entries[(index-1)>>1]):_sift_up(index)
	else:_sift_down(index)

func sync(jobs:Dictionary,id:String)->bool:
	if not _healthy or not is_same(jobs,_jobs):return false
	var index:int=int(_positions.get(id,-1))
	if index>=0 and (index>=_entries.size() or _entries[index][2]!=id):return false
	if jobs.has(id):
		var entry:Array=_entry(jobs,id)
		if entry.is_empty():return false
		if index<0:
			_positions[id]=_entries.size();_entries.append(entry);_sift_up(_entries.size()-1)
		elif _entries[index]!=entry:
			_entries[index]=entry;_repair(index)
	elif index>=0:
		_positions.erase(id)
		var last:Array=_entries.pop_back()
		if index<_entries.size():
			_entries[index]=last;_positions[last[2]]=index;_repair(index)
	return matches(jobs)
