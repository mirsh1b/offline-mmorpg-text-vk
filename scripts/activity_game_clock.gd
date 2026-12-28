extends RefCounted
## Main-thread chronological dispatcher. The World/party/guild/market adapters
## must submit real jobs and call this at canonical actor/service boundaries.
## Pure workers only calculate immutable Combat requests, never settle loot.
const Scheduler=preload("res://scripts/activity_scheduler.gd")
const TimedEconomy=preload("res://scripts/economy_timing.gd")
const Seasons=preload("res://scripts/world_seasons.gd")
const World=preload("res://scripts/world.gd")
const SERVICE_MS=60000
const MAX_EVENTS:=100000

static func _fault(game)->String:
	var value:Variant=game.get("_activity_clock_error")
	return value if value is String else ""

static func process_until(game,target_ms:int)->Dictionary:
	if target_ms<Scheduler.now_ms(game):return {"ok":false,"error":"Некорректная граница времени."}
	var processed:=0
	while processed<MAX_EVENTS:
		var fault:String=_fault(game)
		if not fault.is_empty():return {"ok":false,"error":fault,"time_ms":Scheduler.now_ms(game)}
		var nearest:int=Scheduler.next_due_ms(game)
		var market_ms:int=TimedEconomy.next_passive_ms(game)
		var at:int=Scheduler.now_ms(game)
		# Overdue work in a malformed/stale state cannot rewind the world.
		if (nearest>=0 and nearest<at) or (market_ms>=0 and market_ms<at):return {"ok":false,"error":"Просроченная граница канонической очереди.","time_ms":at}
		# Passive expiry/prune/claims are an exact independent event. Same-ms
		# market expiry precedes active results: quotes may not cross expiry.
		if market_ms>=0 and market_ms<=target_ms and (nearest<0 or market_ms<=nearest):
			game.time_min=Scheduler.to_minutes(market_ms)
			Seasons.roll_to(game,game.time_min)
			var coop_before:Dictionary=game.coop_market_passive_before(market_ms) if game.has_method("coop_market_passive_before") else {}
			var market_result:=TimedEconomy.settle_passive(game,market_ms)
			if not bool(market_result.get("ok",false)):return market_result
			if game.has_method("coop_after_market_passive"):game.coop_after_market_passive(coop_before,market_ms)
			processed+=1
			continue
		if nearest<0 or nearest>target_ms:
			game.time_min=Scheduler.to_minutes(target_ms)
			Seasons.roll_to(game,game.time_min)
			return {"ok":true,"processed":processed,"time_ms":target_ms}
		# Step exactly to the pending event. World will call at each chronological
		# actor/finance/service boundary, so worker speed cannot shift rewards.
		game.time_min=Scheduler.to_minutes(nearest)
		Seasons.roll_to(game,game.time_min)
		var events:Array=Scheduler.due_jobs(game,nearest)
		if events.is_empty():return {"ok":false,"error":"Пустая очередь на занятой границе."}
		var first:Dictionary=events[0];var id:String=str(first["job_id"])
		var response:Dictionary={}
		match str(first["event"]):
			"compute":
				# All independently reserved jobs at this exact timestamp are
				# pure disjoint snapshots. Scheduler validates no shared actors.
				var batch:Array=[]
				for event in events:
					if int(event["due_ms"])==nearest and event["event"]=="compute":batch.append(str(event["job_id"]))
				response=Scheduler.resolve_batch(game,batch,int(game.activity_worker_count))
				if not bool(response.get("ok",false)) and int(game.activity_worker_count)!=1:
					response=Scheduler.resolve_batch(game,batch,1)
			"compute_pending":
				# Synchronous bridge has no live worker handle here: recovered
				# unfinished compute jobs have the exact seed and request persisted.
				Scheduler.recover_computations(game)
				response={"ok":true}
			"manual_ready":
				response=Scheduler.activate_manual_turn(game,id)
				if response.get("ok",false):game._activity_sync_manual(id,true)
			"manual_timeout":
				response=Scheduler.manual_auto(game,id,true)
				if response.get("ok",false):
					game._activity_sync_manual(id,false)
					game.notice.emit("Время ручного решения истекло: бой продолжается автоматически.")
			"complete":
				response=Scheduler.complete(game,id,Callable(game,"_activity_settle"))
				if response.get("ok",false):game._activity_after_complete(response)
			_:
				response={"ok":false,"error":"Неизвестный тип канонического события."}
		if not bool(response.get("ok",false)):
			# No silently skipped rewards, unlocked actors or escaped time on failure.
			return {"ok":false,"job_id":id,"time_ms":nearest,"error":str(response.get("error","Действие не завершилось."))}
		processed+=1
	return {"ok":false,"time_ms":Scheduler.now_ms(game),"error":"Превышено безопасное число событий одной границы."}


static func validate_loaded(data:Dictionary,clock_ms:int)->bool:
	if not data.has("service_next_ms"):return true # additive old v4 migration
	var next:Variant=data["service_next_ms"]
	return next is int and int(next)>=clock_ms and int(next)<=clock_ms+SERVICE_MS and int(next)%SERVICE_MS==0

static func advance_world(game,minutes:float,allow_farm:bool)->Dictionary:
	if not is_finite(minutes) or minutes<=0.0:return {"ok":false,"error":"Некорректный интервал мира."}
	var fault:String=_fault(game)
	if not fault.is_empty():return {"ok":false,"error":fault,"time_ms":Scheduler.now_ms(game)}
	var current:int=Scheduler.now_ms(game)
	var end:int=current+Scheduler.to_ms(minutes)
	var data:Dictionary=Scheduler.ensure_data(game)
	if not data.has("service_next_ms"):
		data["service_next_ms"]=(current/SERVICE_MS+1)*SERVICE_MS
	while current<end or int(data["service_next_ms"])==current:
		var epoch:int=int(data["service_next_ms"])
		if epoch<current:return {"ok":false,"error":"Устарела граница обслуживания мира."}
		var boundary:int=mini(end,epoch)
		if boundary>current:
			# World.tick receives the exact requested endpoint and reconstructs
			# its chronological actor/finance queue from the preceding instant.
			game.time_min=Scheduler.to_minutes(boundary)
			World.tick(game,Scheduler.to_minutes(boundary-current))
			var world_fault:String=_fault(game)
			if not world_fault.is_empty():return {"ok":false,"error":world_fault,"time_ms":Scheduler.now_ms(game)}
			if Scheduler.now_ms(game)!=boundary:return {"ok":false,"error":"Не подтверждён переход очереди NPC.","time_ms":Scheduler.now_ms(game)}
		var prior:=process_until(game,boundary)
		if not bool(prior.get("ok",false)):return prior
		current=boundary
		if current==epoch:
			# Advance the durable service marker before any start may save.
			data["service_next_ms"]=epoch+SERVICE_MS
			game._activity_service_boundary(allow_farm)
			var service_fault:String=_fault(game)
			if not service_fault.is_empty():return {"ok":false,"error":service_fault,"time_ms":Scheduler.now_ms(game)}
			var after:=process_until(game,current)
			if not bool(after.get("ok",false)):return after
	return {"ok":true,"time_ms":current}
