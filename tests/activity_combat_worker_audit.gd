extends SceneTree
## Independent worker audit. Build uses one genuine seeded 1000-resident world
## and actual main-thread enemy builders. Benchmark reads the exact same plain
## frozen snapshots from a bounded disk fixture in each fresh process.
## Usage: -- build /absolute/path/fixture.bin ; -- bench /absolute/path/fixture.bin 1|4|6|12
## Then -- verify /absolute/path/fixture.bin checks the independent mode proofs.
## Worker adapter belongs to the scheduler; this script never settles rewards,
## edits actor state, accesses Game from workers, or implements a second pool.
const GameScript=preload("res://scripts/game.gd")
const Combat=preload("res://scripts/combat.gd")
const Guild=preload("res://scripts/guilds.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const CASES_PER_BATCH:int=12
const BATCH_COUNT:int=3
var failures:int=0
var checks:int=0

func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL: ",msg)

func _team(npcs:Array,start:int,size:int)->Array:
	var result:Array=[]
	for i in size:result.append(npcs[(start+i)%npcs.size()])
	return result

func _request(id:String,seed_value:int,left:Array,right:Array,detailed:bool,rule:String="normal",controlled:Array=[],starting_hp:Array=[])->Dictionary:
	return {"id":id,"seed":seed_value,"left":left,"right":right,"detailed":detailed,"rule":rule,"controlled_ids":controlled,"starting_hp":starting_hp}

func _project(request:Dictionary)->Dictionary:
	var result:Dictionary=request.duplicate(false)
	for side in ["left","right"]:
		var actors:Array=[]
		for a in request[side]:
			var projected:Dictionary=Worker.project_actor(a)
			check(not projected.is_empty() and Worker.plain(projected),"actual actor projection is plain")
			actors.append(projected)
		result[side]=actors
	return result

func _projection_parity(full:Dictionary,projected:Dictionary)->void:
	var before:String=Worker.digest(full)
	var first:Dictionary=Worker.solve(full)
	var second:Dictionary=Worker.solve(projected)
	check(first.get("ok",false) and second.get("ok",false),"full and projected real fight accepted")
	if not bool(first.get("ok",false)) or not bool(second.get("ok",false)):return
	check(Worker.digest(first)==Worker.digest(second),"full actor versus exact projection session/result/RNG byte equality: "+str(full["id"]))
	check(before==Worker.digest(full),"Combat and projection did not mutate live source snapshots")
	if not first["result"].is_empty():
		check(float(first["result"]["canonical_duration"])==float(first["session"]["time"]) and str(first["result"]["duration_unit"])=="initiative","actual final logical duration")
		if bool(full["detailed"]) and not first["result"]["events"].is_empty():check(float(first["result"]["events"][-1]["time"])==float(first["result"]["canonical_duration"]),"last actual detailed event timestamp")
	else:
		# Only the main test thread resumes the genuine pending manual turn.
		var a:Dictionary=Combat.battle_auto(first["session"])
		var b:Dictionary=Combat.battle_auto(second["session"])
		check(Worker.digest(a)==Worker.digest(b) and first["session"]["rng_state"]==second["session"]["rng_state"],"projected pending manual resume exact result/RNG")

func _build(path:String)->void:
	check(path.is_absolute_path() and not FileAccess.file_exists(path),"fresh absolute isolated fixture destination")
	if failures>0:return
	var game=GameScript.new();game.save_enabled=false
	game.create_character("Worker QA",0,"warrior","Проверка потоков","f2p",7529931)
	game.offline_catchup_active=true
	game.advance_minutes(30,false)
	check(game.npcs.size()==1000,"genuine 1000 resident disposable world")
	var npcs:Array=game.npcs
	var highest:int=0;var donors:int=0;var cosmetics:int=0
	for actor in npcs:
		highest=maxi(highest,int(actor["level"]))
		if int(actor.get("donated",0))>0:donors+=1
		for selected in actor.get("cosmetic_equipped",{}).values():
			if not str(selected).ends_with("_none"):cosmetics+=1;break
	print("WORKER_FIXTURE actual_min=",game.time_min," NPC=",npcs.size()," highest_level=",highest," actual_spenders=",donors," actual_appearance=",cosmetics)
	# Main-thread builders are allowed to populate Combat's static dungeon
	# cache. They are never called by a worker. Prebuild real elite/heroic enemies.
	var mobs:Array=[Combat.enemy(0,1,"normal"),Combat.enemy(0,1,"elite"),Combat.enemy(0,1,"heroic")]
	var boss:Dictionary=Combat.raid_boss(Guild.raid_catalog()[0])
	var cases:Array=[];var meta:Dictionary={};var full_bytes:int=0;var projected_bytes:int=0
	for batch_no in BATCH_COUNT:
		for j in CASES_PER_BATCH:
			var ordinal:int=batch_no*CASES_PER_BATCH+j
			var start:int=(ordinal*71+13)%npcs.size();var left:Array=[];var right:Array=[]
			var size:int=1;var detailed:bool=false;var rule:String="normal";var controls:Array=[];var hp:Array=[]
			match j:
				0:size=1
				1:size=1;detailed=true
				2:size=2
				3:size=2;detailed=true
				4:size=5
				5:size=5;detailed=true
				6:size=30
				7:size=30;detailed=true
				8:left=[npcs[start]];right=[mobs[batch_no]]
				9:left=_team(npcs,start,5);right=[boss];rule="raid"
				10:left=[game.player];right=[npcs[start]];detailed=true;controls=[str(game.player["id"])]
				11:size=30
			if left.is_empty():left=_team(npcs,start,size);right=_team(npcs,start+size,size)
			# Exercise the existing starting-HP API with the actual stat max HP
			# in one case; no synthetic combat damage or recovery is introduced.
			if j==1:hp=[int(Combat.stats(left[0])["hp"]),-1]
			var id:String="%03d-%dx%d-%s%s"%[ordinal,left.size(),right.size(),"detailed" if detailed else "compact","-pending" if not controls.is_empty() else ""]
			var full:Dictionary=_request(id,935701+ordinal*7117,left,right,detailed,rule,controls,hp)
			var projected:Dictionary=_project(full)
			check(Worker.valid_request(projected),"valid exact immutable request "+id)
			full_bytes+=var_to_bytes(full).size();projected_bytes+=var_to_bytes(projected).size()
			if batch_no==0 or j==8:_projection_parity(full,projected)
			cases.append(projected)
			var shape:String="%dx%d"%[left.size(),right.size()];meta[shape]=int(meta.get(shape,0))+1
	# Fail closed on unsafe mutable input and duplicate identities; these are
	# rejected on main before any thread is started.
	var invalid:Dictionary=cases[0].duplicate(true);invalid["right"][0]["id"]=invalid["left"][0]["id"]
	check(not Worker.valid_request(invalid),"duplicate combat identities rejected")
	var malicious:Dictionary=cases[0].duplicate(true);malicious["left"][0]["bad_reference"]=game
	check(not Worker.valid_request(malicious),"live Node never passed to a worker")
	print("WORKER_PROJECTION full_bytes=",full_bytes," projected_bytes=",projected_bytes," shapes=",meta," projection_checks=",checks)
	game.free()
	if failures>0:return
	var payload:Dictionary={"schema":1,"cases":cases,"input_digest":Worker.digest(cases),"shapes":meta,"batches":BATCH_COUNT,"batch_size":CASES_PER_BATCH}
	var file:=FileAccess.open_compressed(path,FileAccess.WRITE,FileAccess.COMPRESSION_ZSTD)
	check(file!=null,"bounded compressed fixture created")
	if file==null:return
	file.store_var(payload,false);file.close()
	print("WORKER_FIXTURE_READY cases=",cases.size()," input_digest=",payload["input_digest"]," projection_failures=",failures)

func _peak_rss_kb()->int:
	# Linux-only process high watermark, on the benchmark main thread. A
	# non-Linux runner can report 0 and use external process metrics instead.
	if not FileAccess.file_exists("/proc/self/status"):return 0
	for line in FileAccess.get_file_as_string("/proc/self/status").split("\n"):
		if line.begins_with("VmHWM:"):
			return int(line.trim_prefix("VmHWM:").strip_edges().split(" ")[0])
	return 0

func _bench(path:String,requested:int)->void:
	check(path.is_absolute_path() and FileAccess.file_exists(path),"existing isolated fixture")
	var file:=FileAccess.open_compressed(path,FileAccess.READ,FileAccess.COMPRESSION_ZSTD)
	check(file!=null,"fixture opened read-only")
	if file==null:return
	var data:Variant=file.get_var(false);file.close()
	check(data is Dictionary and int(data.get("schema",0))==1,"valid exact fixture schema")
	if not data is Dictionary:return
	var cases:Array=data.get("cases",[])
	check(cases.size()==CASES_PER_BATCH*BATCH_COUNT and Worker.digest(cases)==str(data.get("input_digest","")),"input digest exactly matches build")
	var cache_before:String=Worker.digest(Combat._endgame_cache)
	var output_digests:Array=[];var output_ids:Array=[];var duration_sum:float=0.0;var complete:int=0;var pending_count:int=0
	var compute_usec:int=0;var digest_usec:int=0;var reported:int=0;var logical:int=0;var fallback:bool=false
	for batch_no in BATCH_COUNT:
		var subset:Array=cases.slice(batch_no*CASES_PER_BATCH,(batch_no+1)*CASES_PER_BATCH)
		var before:int=Time.get_ticks_usec()
		var response:Dictionary=Worker.run(subset,requested)
		compute_usec+=Time.get_ticks_usec()-before
		check(bool(response.get("ok",false)),"actual adapter batch completed "+str(batch_no))
		if not bool(response.get("ok",false)):
			printerr(response.get("error","missing error"));return
		reported=int(response["workers"]);logical=int(response["logical_processors"]);fallback=fallback or bool(response.get("serial_fallback",false))
		var outputs:Array=response["outputs"]
		check(outputs.size()==subset.size(),"one real result per request")
		before=Time.get_ticks_usec()
		for i in outputs.size():
			var output:Dictionary=outputs[i]
			check(str(output["id"])==str(subset[i]["id"]),"stable caller ordinal, not completion order")
			var digest:String=Worker.digest(output)
			check(not digest.is_empty(),"whole exact session/result/RNG digest")
			output_digests.append(digest);output_ids.append(str(output["id"]))
			if output["result"].is_empty():
				pending_count+=1
				check(not subset[i]["controlled_ids"].is_empty() and int(output["session"]["pending_actor"])>=0,"genuine worker returns pending manual session, not a result")
			else:
				complete+=1;duration_sum+=float(output["result"]["canonical_duration"])
				check(float(output["result"]["canonical_duration"])==float(output["session"]["time"]),"real canonical duration agrees with worker session")
				check(str(output["result"]["duration_unit"])=="initiative","same canonical duration unit")
		digest_usec+=Time.get_ticks_usec()-before
		# Bound the retained data to one 12-job chunk. Only small SHA digests
		# survive; full detailed replay dictionaries are released here.
		outputs.clear();response.clear()
	check(Worker.digest(cases)==str(data["input_digest"]),"frozen requests remain byte-identical after all worker completions")
	check(Worker.digest(Combat._endgame_cache)==cache_before,"no worker touched shared static dungeon metadata cache")
	check(complete+pending_count==cases.size(),"every ordinal included exactly once")
	var digest:String=Worker.digest({"ids":output_ids,"outputs":output_digests})
	var proof:Dictionary={"requested":requested,"reported":reported,"logical":logical,"fallback":fallback,"input_digest":data["input_digest"],"digest":digest,"ids":output_ids,"outputs":output_digests,"complete":complete,"pending":pending_count,"duration_sum":duration_sum,"compute_ms":float(compute_usec)/1000.0,"digest_ms":float(digest_usec)/1000.0,"peak_rss_kb":_peak_rss_kb(),"checks":checks,"failures":failures}
	print("WORKER_BENCH ",JSON.stringify(proof))
	# Small JSON evidence alongside the fixture, never original save data.
	var out_path:String=path+".workers-%d.json"%requested
	var out:=FileAccess.open(out_path,FileAccess.WRITE)
	check(out!=null,"measurement report created")
	if out!=null:out.store_string(JSON.stringify(proof,"  "));out.close()

func _verify(path:String)->void:
	check(path.is_absolute_path() and FileAccess.file_exists(path),"existing isolated immutable fixture")
	var first:Dictionary={}
	for n in [1,4,6,12]:
		var proof_path:String=path+".workers-%d.json"%n
		var parsed:Variant=JSON.parse_string(FileAccess.get_file_as_string(proof_path))
		check(parsed is Dictionary,"actual independent worker proof "+str(n))
		if not parsed is Dictionary:continue
		var proof:Dictionary=parsed
		check(int(proof.get("requested",0))==n and int(proof.get("reported",0))==n and not bool(proof.get("fallback",true)),"requested group task mode ran without serial fallback")
		check(int(proof.get("failures",-1))==0 and proof.get("ids",[]).size()==CASES_PER_BATCH*BATCH_COUNT and proof.get("outputs",[]).size()==CASES_PER_BATCH*BATCH_COUNT,"all independent ordinal results recorded")
		if first.is_empty():first=proof
		else:
			check(proof["input_digest"]==first["input_digest"] and proof["digest"]==first["digest"] and proof["ids"]==first["ids"] and proof["outputs"]==first["outputs"],"complete ordered byte digest equals serial across processes")
			check(proof["complete"]==first["complete"] and proof["pending"]==first["pending"] and proof["duration_sum"]==first["duration_sum"],"actual complete/pending/logical duration exact across workers")
	if not first.is_empty():print("WORKER_VERIFY digest=",first["digest"]," jobs=",first["ids"].size()," exact=",failures==0)

func _initialize()->void:
	var args:=OS.get_cmdline_user_args()
	if args.size()==2 and args[0]=="build":_build(str(args[1]))
	elif args.size()==3 and args[0]=="bench" and int(args[2]) in [1,4,6,12]:_bench(str(args[1]),int(args[2]))
	elif args.size()==2 and args[0]=="verify":_verify(str(args[1]))
	else:check(false,"usage: build fixture | bench fixture 1/4/6/12 | verify fixture")
	print("WORKER AUDIT ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
