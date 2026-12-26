extends SceneTree
## Bounded actual mode/API fixture, no real user save. The independent Game
## owner tests its durable save and World clock bridge separately.
const Previous=preload("res://tests/timed_group_adapters_qa.gd")
const Group=preload("res://scripts/group_timing.gd")
const Lock=preload("res://scripts/group_activity_lock.gd")
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const Worker=preload("res://scripts/activity_combat_worker.gd")
const Party=preload("res://scripts/parties.gd")
const Arena=preload("res://scripts/team_arena.gd")
class Fixture extends Previous.Fixture:
	func group_start_scheduled(actor:Dictionary,kind:String,args:Dictionary)->Dictionary:return Group.start_scheduled(self,actor,kind,args)
	func settle(packet:Dictionary)->Dictionary:
		if Group.handles(packet["kind"]):return Group.settle_scheduled(self,packet)
		if packet["kind"]=="pack_open":return {"ok":true} # occupied interval only; no fictional rewards
		return super.settle(packet)
var checks:int=0
var failures:int=0
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:failures+=1;push_error(label)
func valid(g:Fixture)->bool:
	return Scheduler.validate_loaded(g.activity_data,g.ids(),g.manual_pending) and Group.validate_loaded(g.activity_data,g.parties,g.team_arena_data,g.ids()) and Arena.validate_loaded(g.team_arena_data,g.ids(),g.manual_pending,g.activity_data) and Party.validate_scheduled(g.parties,g.activity_data,g.ids(),g.manual_pending)
func finish(g:Fixture,j:Dictionary,expect_ok:bool=true)->Dictionary:
	ck(j.get("ok",false) and j.get("scheduled",false),"actual canonical group reservation: "+str(j))
	if not j.get("ok",false):return {}
	var id:String=j["job_id"];var job=Scheduler.job(g,id)
	ck(int(job["end_ms"])-int(job["start_ms"])==1000 and not Scheduler.complete(g,id,g.settle)["ok"],"real 1s elapsed, no direct/eager completion")
	var at:int=job["end_ms"];var done:Dictionary={}
	# More than one independent same-time action may be queued. Complete only
	# ordered due events up to the target, preserving all other reservations.
	while Scheduler.next_due_ms(g)>=0 and Scheduler.next_due_ms(g)<=at:
		g.stamp(Scheduler.next_due_ms(g));var due=Scheduler.due_jobs(g,Scheduler.now_ms(g))
		if due.is_empty():break
		var r=Scheduler.complete(g,due[0]["job_id"],g.settle)
		ck(r.get("ok",false),"actual due canonical completion: "+str(r.get("error","")))
		if not r.get("ok",false):break
		if r["job_id"]==id:done=r;break
	ck(not done.is_empty() and bool(done.get("outcome",{}).get("action_ok",false))==expect_ok,"expected actual domain result: "+str(done.get("outcome",{})))
	ck(not Scheduler.complete(g,id,g.settle)["ok"],"completed group action not replayable")
	ck(valid(g),"group jobs, exact lock index, real roster and canonical scheduler save compatible")
	return done.get("outcome",{}).get("action",{})
func party(g:Fixture)->void:
	var p=g.player;var n=g.npcs;var target=n[0];var tid:String=target["id"]
	g.activity_data=Scheduler.new_state(7311)
	var before=Worker.digest([g.activity_data,g.parties,g.player,g.npcs,g.rng.state])
	var first=Party.create(g,p,"Actual consent",false,3)
	ck(first.get("ok",false) and g.parties.is_empty() and before!=Worker.digest([g.activity_data,g.parties,g.player,g.npcs,g.rng.state]),"only scheduler reservation before actual group creation")
	ck(not Party.create(g,p,"Duplicate",true,3)["ok"] and Group.rollback_scheduled_start(g,first["job_id"]) and before==Worker.digest([g.activity_data,g.parties,g.player,g.npcs,g.rng.state]),"unpublished durable save rollback exact game RNG, roster, actor energy, lock and sequence")
	first=Party.create(g,p,"Actual consent",false,3)
	var concurrent=Party.create(g,n[5],"Independent NPC party",true,2)
	ck(first["ok"] and concurrent["ok"] and g.parties.is_empty(),"disjoint actual group decisions may start at one instant")
	ck(valid(g),"both exact pending group jobs save valid")
	var forged=g.activity_data.duplicate(true);forged["group_locks"][Lock.party_member("player")]="ghost"
	ck(not Group.validate_loaded(forged,g.parties,g.team_arena_data,g.ids()),"forged persisted group lease rejected")
	g.activity_data=bytes_to_var(var_to_bytes(g.activity_data));ck(valid(g),"actual group reservations survive byte roundtrip")
	var made=finish(g,first);var pid:String=str(made.get("party",{}).get("id",""))
	if pid.is_empty():return
	# Both due at the same instant, NPC job still follows canonical first.
	g.stamp(Scheduler.next_due_ms(g));var nr=Scheduler.complete(g,concurrent["job_id"],g.settle)
	ck(nr.get("outcome",{}).get("action_ok",false) and Party.party_of(g,n[5]).size()>0,"actual NPC same one-second rule as human")
	var row=Party.get_party(g,pid)
	ck(not Party.invite(g,p,"ghost")["ok"] and not Party.kick(g,n[5],tid)["ok"],"ghost/foreign target or permission rejected")
	var invite=Party.invite(g,p,tid)
	ck(invite.get("ok",false) and row["invitations"].is_empty() and not Scheduler.active_busy(g,tid),"invitation occupies only actual author, no forced recipient action")
	ck(not Party.join(g,target,pid)["ok"],"pending membership lease prevents conflicting join")
	var busy=Scheduler.reserve_activity(g,"pack_open",{},[tid],{},2)
	ck(busy["ok"],"recipient's unrelated own activity not preempted by invitation")
	finish(g,invite,false);ck(row["invitations"].is_empty() and Lock.occupied(g,Lock.party_key(pid))==false,"busy recipient genuine refusal completes without leaked lock")
	g.stamp(Scheduler.next_due_ms(g));ck(Scheduler.complete(g,busy["job_id"],g.settle)["ok"],"recipient's separate activity completes normally")
	finish(g,Party.invite(g,p,tid));ck(row["invitations"].size()==1 and row["members"]==["player"],"actual invitation receipt only, not membership")
	var consent=Party.respond_invite(g,target,pid,true)
	ck(consent.get("ok",false) and row["members"]==["player"] and not Party.set_goal(g,p,0,1,"normal",3,false)["ok"],"actual consent pending, shared roster lock rejects conflicting leader edit")
	ck(not Party.start_scheduled(g,p,0,1,"normal",[],false)["ok"],"cannot start party combat on pending roster mutation")
	finish(g,consent);ck(row["members"]==["player",tid] and str(target["party_id"])==pid,"only actual explicit invite response adds real member")
	finish(g,Party.join(g,n[1],pid));ck(row["applications"].size()==1 and row["members"].size()==2,"private group application not automatic membership")
	var accept=Party.decide_application(g,p,n[1]["id"],true)
	ck(accept["ok"] and Scheduler.active_busy(g,n[1]["id"]) and row["members"].size()==2,"actual earlier application and leader acceptance reserve both consent participants")
	finish(g,accept);ck(row["members"].size()==3,"actual applicant enters on due only")
	ck(not Party.set_goal(g,target,0,1,"normal",3,true)["ok"] and not Party.disband(g,target)["ok"],"ordinary member cannot change goal or disband")
	finish(g,Party.set_goal(g,p,0,1,"normal",3,true));ck(row["open"]==true,"real leader goal updated on due")
	finish(g,Party.kick(g,p,n[1]["id"]));ck(n[1]["party_id"]=="" and row["members"].size()==2,"actual captain kick no phantom member")
	finish(g,Party.leave(g,target));ck(target["party_id"]=="" and row["members"]==["player"],"actual member leave canonical")
	finish(g,Party.disband(g,p));ck(p["party_id"]=="" and Party.get_party(g,pid).is_empty(),"leader disband canonical and unrelated group preserved")
	ck(not Party.party_of(g,n[5]).is_empty() and g.activity_data.get("group_locks",{}).is_empty(),"separate NPC group survives and no leaked leases")
func team(g:Fixture)->void:
	var p=g.player;var n=g.npcs;var a=n[2];var aid:String=a["id"]
	var left=finish(g,Arena.create(g,p,2,"Actual pair"));var l:String=str(left.get("team_id",""))
	var right=finish(g,Arena.create(g,n[3],2,"Actual rival"));var r:String=str(right.get("team_id",""))
	if l.is_empty() or r.is_empty():return
	var t=g.team_arena_data["teams"]["2"][l];var opp=g.team_arena_data["teams"]["2"][r]
	ck(not Arena.recruit(g,p,2,"ghost")["ok"] and not Arena.recruit(g,n[3],2,"player")["ok"],"no ghost or forced human recruit")
	var j=Arena.recruit(g,p,2,aid)
	ck(j["ok"] and Scheduler.active_busy(g,aid) and t["members"]==["player"] and not Arena.recruit(g,n[3],2,aid)["ok"],"actual recruited NPC reserved once, no duplicate concurrent membership")
	finish(g,j);ck(t["members"]==["player",aid],"real pair after canonical consent")
	finish(g,Arena.recruit(g,n[3],2,n[4]["id"]));ck(opp["members"].size()==2,"same actual NPC pair rule")
	var proposal=Arena.schedule(g,p,2,18,20)
	ck(proposal["ok"] and t["schedule"].is_empty() and not Arena.approve_defense(g,a,2,t["members"],[])["ok"],"pending schedule is a real group mutation, read-only roster still available")
	var view=Arena.view(g,p,2);ck(view.get("ok",false),"read-only group view available during pending roster interaction")
	finish(g,proposal);ck(t["schedule"]["approved_by"]==["player"] and not t["schedule"]["approved"],"captain proposal does not invent NPC approval")
	Arena._auto_propose(g,g.team_arena_data,t)
	var approval_id:String=str(g.activity_data["busy"].get(aid,""));ck(not approval_id.is_empty() and not t["schedule"]["approved"],"actual NPC autonomous approval is a separate canonical job")
	if not approval_id.is_empty():finish(g,{"ok":true,"scheduled":true,"job_id":approval_id})
	ck(t["schedule"]["approved"] and t["schedule"]["approved_by"].size()==2,"actual online NPC approval recorded at due")
	var def=Arena.approve_defense(g,p,2,t["members"].duplicate(),[]);ck(def["ok"] and t["defense"].is_empty(),"defense proposal waits full canonical second")
	finish(g,def);ck(not t["defense"]["approved"] and t["defense"]["approved_by"]==["player"],"real defender consent not synthesized")
	finish(g,Arena.approve_defense(g,a,2,t["defense"]["member_ids"],t["defense"]["formation"]));ck(t["defense"]["approved"],"actual NPC explicit defense approval")
	var attend=Arena.attendance_windows(g,"player",180)[0]
	finish(g,Arena.set_attendance(g,p,attend["window_key"],true));ck(Arena.reserved_energy(g,p)==10,"actual user RSVP through shared one-second gateway")
	# Team defense still uses genuine combat, lock group roster for its duration.
	var defense=Arena.start_scheduled(g,n[3],2,l,true,false)
	ck(defense["ok"] and not Arena.leave(g,a,2)["ok"] and not Arena.disband(g,p,2)["ok"],"actual asynchronous roster lock prevents edits until battle completes")
	ck(Arena.attendance_windows(g,"player",180).size()>0,"read-only schedule remains accessible during actual defense")
	if defense["ok"]:
		ck(Scheduler.resolve_batch(g,[defense["job_id"]],1)["ok"],"actual Combat defense result")
		while Scheduler.next_due_ms(g)>=0:
			g.stamp(Scheduler.next_due_ms(g));var due=Scheduler.due_jobs(g,Scheduler.now_ms(g));var done=Scheduler.complete(g,due[0]["job_id"],g.settle);ck(done["ok"],"actual defense due");if not done["ok"]:break
		ck(t["matches"]==1 and opp["matches"]==1 and Arena.reserved_energy(g,p)==10,"actual passive defense retains voluntary active RSVP")
	var five=finish(g,Arena.create(g,n[7],5,"Actual five"));var fid:String=str(five.get("team_id",""))
	if fid.is_empty():return
	var f=g.team_arena_data["teams"]["5"][fid]
	finish(g,Arena.apply(g,p,5,fid));ck(f["applications"].size()==1 and f["members"]==[n[7]["id"]],"human actual application, no NPC instant scripted acceptance")
	var decision=Arena.decide_application(g,n[7],5,"player",true)
	ck(decision["ok"] and Scheduler.active_busy(g,"player") and f["members"].size()==1,"actual captain acceptance of earlier explicit human application occupies both consenting actors")
	finish(g,decision);ck(f["members"].has("player") and t["members"].has("player"),"independent real 2x2/5x5 membership")
	finish(g,Arena.leave(g,p,5));ck(not f["members"].has("player") and t["members"].has("player"),"actual 5x5 departure preserves 2x2 roster")
	finish(g,Arena.disband(g,n[7],5));ck(not f["active"] and t["active"],"actual captain disband separate format")
	ck(valid(g) and g.activity_data["group_locks"].is_empty(),"actual canonical group timelines finish with valid save and no lease leaks")
func social_help()->void:
	var g=Fixture.new(891178);g.physiology_enabled=true;g.activity_data=Scheduler.new_state(7312)
	var p=g.player;var n=g.npcs[0];var nid:String=n["id"]
	var low=Party.offer_help(g,n,p)
	ck(low["ok"] and Scheduler.active_busy(g,nid) and Scheduler.active_busy(g,"player") and g.parties.is_empty(),"explicit low-trust request reserves actual participants, no fake invitation")
	var refused=finish(g,low);ck(not refused.get("accepted",true) and g.parties.is_empty(),"genuine NPC low-trust refusal, no forced friend group")
	# Explicit test fixture of an already-established trusted friendship,
	# not a claim of naturally earned progress. Same real social implementation
	# and its actual deterministic willingness draw still choose the response.
	p["relations"]={nid:{"trust":0.94,"interaction_days":[0,1]}};n["relations"]={"player":{"trust":0.94,"interaction_days":[0,1]}}
	n["session_end"]=g.time_min+120.0
	# Deterministic branch-coverage fixture only: select a seed whose first
	# uniform draw is below the documented minimum willingness 0.10. The
	# real interaction consumes that draw once; this is not natural play.
	var preview=RandomNumberGenerator.new()
	for seed in range(1,1001):
		preview.seed=seed
		if preview.randf()<0.04:g.rng.seed=seed;break
	var help=Party.offer_help(g,n,p)
	ck(help["ok"] and g.parties.is_empty(),"trusted actual help request not instant group")
	var response=finish(g,help)
	ck(response.get("accepted",false),"real accepted friend response in deterministic successful branch fixture")
	if response.get("accepted",false):
		var group=Party.party_of(g,n)
		ck(not group.is_empty() and group["members"]==[nid] and p["party_id"]=="" and group["invitations"].size()==1,"accepted help creates real NPC group and explicit invitation, never force-joins human")
		finish(g,Party.respond_invite(g,p,group["id"],true));ck(p["party_id"]==group["id"],"actual separate human consent joins trusted friend's group")
	else:ck(g.parties.is_empty(),"real declined willingness draw creates no phantom group")
	g.dispose()
func npc_decision_paths()->void:
	var g=Fixture.new(891179);g.physiology_enabled=true;g.activity_data=Scheduler.new_state(7313)
	var n=g.npcs;var made=finish(g,Party.create(g,n[0],"Actual autonomous invitation",true,2));var pid:String=str(made.get("party",{}).get("id",""))
	if not pid.is_empty():
		finish(g,Party.invite(g,n[0],n[1]["id"]))
		var row=Party.get_party(g,pid);ck(Party.actor_action(g,n[1]) and row["members"].size()==1 and row["invitations"].size()==1,"autonomous actual NPC invitation decision enqueued, no inline recruitment")
		var jid:String=str(g.activity_data["busy"].get(n[1]["id"],""))
		if not jid.is_empty():finish(g,{"ok":true,"scheduled":true,"job_id":jid})
		ck(row["invitations"].is_empty(),"actual NPC response settles exactly once, acceptance or refusal")
	Arena.tick(g,5.0);var queued:Array=[]
	for j in g.activity_data["jobs"].values():
		if j["kind"]=="team_create":queued.append(j["id"])
	ck(not queued.is_empty() and g.team_arena_data["teams"]["2"].is_empty() and g.team_arena_data["teams"]["5"].is_empty(),"actual independent NPC team tick queues creation instead of inline phantom composition")
	while Scheduler.next_due_ms(g)>=0:
		g.stamp(Scheduler.next_due_ms(g));var due=Scheduler.due_jobs(g,Scheduler.now_ms(g));var done=Scheduler.complete(g,due[0]["job_id"],g.settle);ck(done["ok"],"actual tick job completion");if not done["ok"]:break
	ck(g.team_arena_data["teams"]["2"].size()+g.team_arena_data["teams"]["5"].size()==queued.size() and valid(g),"actual NPC team creations have real captain and valid saved lock/membership")
	g.dispose()
func _initialize()->void:
	var g=Fixture.new(891177);g.physiology_enabled=true
	party(g);team(g);g.dispose();social_help();npc_decision_paths()
	print("GROUP TIMING QA ","PASS" if failures==0 else "FAIL"," checks=",checks," failures=",failures)
	quit(0 if failures==0 else 1)
