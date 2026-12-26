extends "res://tests/coop_stageB_ui_qa.gd"
## Exact integrated early-beta extension. Existing actual StageB host/guest pair
## supplies the registered peer + paid item. No new world, role or event.
## Corruption is written only as intentionally invalid detached synthetic copies
## in the harness's already-verified XDG profile, never to the active save.
const ChatPolicy=preload("res://scripts/world_chat.gd")
const Custody=preload("res://scripts/market_provenance.gd")

func world_bytes()->PackedByteArray:
	return var_to_bytes(game._capture_save_state(0.0))

func snapshot_same(before:PackedByteArray,original_hash:String,gen:int,committed:int)->bool:
	return world_bytes()==before and game._save_generation==gen and game._save_committed_generation==committed and FileAccess.get_sha256(game._save_absolute())==original_hash

func host_confirm(id:String,actor_id:String,kind:String,name:String)->bool:
	if not await super.host_confirm(id,actor_id,kind,name):return false
	if kind!="buy_gear" or name!="b_buy_done":return true
	var peer:Dictionary=game.get_actor(actor_id)
	if not check(game.coop_real_human(actor_id) and game.coop_controls_actor(actor_id) and state().get("connected",false) and peer.get("online",false),"actual online registered peer, not an NPC target"):return false
	var before:=world_bytes();var hash:=FileAccess.get_sha256(game._save_absolute())
	var g:int=game._save_generation;var c:int=game._save_committed_generation
	if not check(not before.is_empty() and not hash.is_empty(),"exact nonempty live/durable baseline"):return false
	if not check(game.chat_replies("Мир",actor_id).is_empty() and ChatPolicy.replies(game,"Мир",actor_id).is_empty(),"real online peer never offered fabricated NPC dialogue"):return false
	if not check(not game.chat_reply("greet",actor_id,"Мир").get("ok",false) and not ChatPolicy.reply(game,"greet",actor_id,"Мир").get("ok",false),"direct generic reply denied before actual actor reaction"):return false
	if not check(not game.activity_start_simple(game.player,"chat_reply",{"target_id":actor_id}).get("ok",false),"direct timed reply reserve denied before scheduler"):return false
	if not check(not game.arena_opponents().any(func(a):return a.get("id","")==actor_id) and not game.player_arena(actor_id).get("ok",false),"real peer not offered or silently booked as unsupported NPC arena"):return false
	if not check(not game.chat.any(func(row):return row.get("actor_id","")==actor_id and (row.get("channel","")!="Система" or row.get("nick","")!="Система")),"no actual unauthorized raw peer speech"):return false
	return check(snapshot_same(before,hash,g,c),"all online-peer refusals exact world, RNG, clock, reservation, generation and disk no-op")

func actor_map(data:Dictionary)->Dictionary:
	var map:Dictionary={}
	for a in [data["player"]]+data["npcs"]+data["peer_actors"]:map[a["id"]]=a
	return map

func reject_detached(data:Dictionary,label:String,expected_error:String,before:PackedByteArray,original_hash:String,g:int,c:int)->bool:
	var path:=ProjectSettings.globalize_path("user://c03_bad_integrated_"+label+".save")
	if not check(path!=game._save_absolute() and not FileAccess.file_exists(path),"fresh detached corruption path "+label):return false
	var file:=FileAccess.open_compressed(path,FileAccess.WRITE,FileAccess.COMPRESSION_ZSTD)
	if not check(file!=null,"write detached copy "+label):return false
	file.store_var(data);file.flush();file=null
	var h:=FileAccess.get_sha256(path)
	if not check(not h.is_empty() and h!=original_hash,"actual detached bytes "+label):return false
	var old_error:String=game.save_load_error
	var accepted:bool=game._load_game_checked(false,false,path,h,"missing")
	var error:String=game.save_load_error
	if accepted:
		# Never authorize or persist a failed staged-validation test world.
		game.save_enabled=false
		return check(false,"staged load unexpectedly accepted "+label)
	game.save_load_error=old_error
	return check(error==expected_error and FileAccess.get_sha256(path)==h and snapshot_same(before,original_hash,g,c),"exact staged rejection "+label+"; unchanged active world/disk and corrupt copy")

func open_host(fresh:bool)->bool:
	if not await super.open_host(fresh):return false
	if fresh:return true
	var disk:=host_disk()
	if not check(int(disk.get("version",0))==5 and peers(disk).size()==1,"actual restarted v5 fixture with one real peer"):return false
	var id:String=str(peers(disk)[0].get("id",""));var actor:Dictionary=saved_actor(disk,id)
	var item:Dictionary=actor.get("equipment",{}).get("weapon",{})
	var custody:Dictionary=Custody.custody(actor_map(disk),disk.get("guilds",[]),disk.get("auction_state",{}))
	if not check(game.coop_real_human(id) and not item.is_empty() and item.get("owner_id")==id and custody.get("ok",false) and custody["index"].get(item["id"],{}).get("custodian")==id,"actual paid/equipped guest item in lawful staged physical custody"):return false
	var before:=world_bytes();var hash:=FileAccess.get_sha256(game._save_absolute())
	var g:int=game._save_generation;var c:int=game._save_committed_generation
	if not check(not game.item_provenance(str(item["id"])).get("ok",false) and not game.market_observation(str(item["id"])).get("ok",false) and snapshot_same(before,hash,g,c),"host cannot read real peer-owned private item through provenance/market APIs"):return false
	var poisoned:=disk.duplicate(true)
	# Intentionally invalid raw speaker solely in a detached test copy: no
	# actual message generation, relationship update or fake factual event.
	poisoned["chat"].append({"time":disk["time_min"],"nick":actor["nick"],"text":"QA invalid attributed speaker","channel":"Мир","actor_id":id})
	if not reject_detached(poisoned,"peer_speaker","Неподтверждённая реплика реального игрока.",before,hash,g,c):return false
	var listings:Array=disk.get("auction_state",{}).get("listings",[])
	if listings.is_empty():
		print("C03_INTEGRATED_BLOCKED_ESCROW_NOT_EXERCISED: no actual lot in fixed restarted world")
		return true
	var corrupt:=disk.duplicate(true)
	var lot:Dictionary=corrupt["auction_state"]["listings"][0]
	lot["status"]="blocked"
	lot["item"]=item.duplicate(true);lot["item"]["owner_id"]="auction_escrow:"+str(lot["id"])
	if not check(not Custody.custody(actor_map(corrupt),corrupt["guilds"],corrupt["auction_state"]).get("ok",false),"detached blocked escrow duplicate of real paid physical item refused"):return false
	return reject_detached(corrupt,"blocked_escrow","Некорректное владение предметами совместного мира.",before,hash,g,c)
