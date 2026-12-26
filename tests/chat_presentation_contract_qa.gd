extends SceneTree
## Pure future presentation contract. Synthetic formatter rows only, not game
## events/real actor consent. Requires no live world and claims no runtime pass
## until actually invoked by the resource owner.
const Presentation=preload("res://scripts/chat_presentation.gd")
var checks:int=0
var failures:int=0
func _initialize()->void:_run.call_deferred()
func check(ok:bool,msg:String)->void:
	checks+=1
	if not ok:failures+=1;printerr("FAIL "+msg)
func primary(raw:String,channel:String,kind:String,i:int,focus:String="")->Dictionary:
	var aid:String="qa_actor_%03d"%i
	var ctx:Dictionary={"kind":kind,"actor_id":aid,"source_time":1.0}
	if not focus.is_empty():ctx["focus"]=focus
	return {"nick":"qa speaker","text":raw,"channel":channel,"actor_id":aid,"thread_id":"chat_%s_1000"%aid,"time":1.0,"guild_id":"qa_guild" if channel=="Гильдия" else "","context":ctx}
func row_for(f:String,i:int)->Dictionary:
	var raw:String=Presentation.VARIANTS[f][0]
	match f:
		"trade_generic":return primary(raw,"Торговля","trade",i)
		"session_login","session_logout":return primary(raw,"Мир","session",i)
		"guild_team_plan","guild_preparation_plan":return primary(raw,"Гильдия","plan",i,"Гильдия")
		"ordinary_ack":
			var r:Dictionary=primary(raw,"Торговля","reaction",i)
			r["context"]={"kind":"reaction","target_id":"qa_peer","source":{"kind":"trade","actor_id":r["actor_id"],"source_time":r["time"]}}
			return r
	return {}
func raw_check(row:Dictionary,label:String)->void:
	var copy:Dictionary=row.duplicate(true);var actual:Dictionary=Presentation.project_visible(row,true)
	check(actual.get("ok")==true and actual.get("text")==row.get("text") and not bool(actual.get("changed",true)) and str(actual.get("family","x")).is_empty() and row==copy,label)
func _run()->void:
	# Explicit contract-only execution; no result for a missing approval.
	if OS.get_environment("A5_CHAT_PRESENTATION_CLEARANCE")!="confirmed":printerr("Not authorized to run chat presentation QA");quit(2);return
	check(Presentation.ordinal("trade_generic","qa_actor_003","chat_qa_actor_003_1000",9)==7,"portable SHA-256 selector reference vector")
	var independent_rng=RandomNumberGenerator.new();independent_rng.seed=8263401;var rng_before:int=independent_rng.state
	for f in Presentation.VARIANTS:
		var seen:Dictionary={};var originals:Dictionary={}
		for i in 128:
			var row:Dictionary=row_for(str(f),i);var raw:Dictionary=row.duplicate(true)
			var a:Dictionary=Presentation.project_visible(row,true);var b:Dictionary=Presentation.project_visible(raw.duplicate(true),true)
			check(a.get("ok")==true and a.get("family")==f and a.get("text") in Presentation.VARIANTS[f] and a==b,"stable deterministic family "+str(f))
			check(row==raw and a.get("changed")==bool(a.get("text")!=raw["text"]),"exact raw row unchanged "+str(f))
			seen[a.get("text","")]=true;originals[row["text"]]=true
		check(originals.size()==1 and seen.size()>=mini(6,Presentation.VARIANTS[f].size()),"bounded curated wording diversity "+str(f))
	check(independent_rng.state==rng_before,"no interaction with independent RNG")
	var private_row:Dictionary=row_for("guild_team_plan",1);var source:Dictionary=private_row.duplicate(true)
	var captured_row:Dictionary=private_row.duplicate(true);captured_row["guild_audience_tenure"]={"qa_peer":0.0};captured_row["guild_audience_tenure"][captured_row["actor_id"]]=0.0
	var captured_before:Dictionary=captured_row.duplicate(true);var captured_display:Dictionary=Presentation.project_visible(captured_row,true)
	check(captured_display.get("family")=="guild_team_plan" and captured_display.get("text")==Presentation.project_visible(private_row,true).get("text") and captured_row==captured_before,"captured guild tenure retains stable wording only after caller authorization")
	for stale in [private_row,captured_row,{"text":"qa private typed marker","dialogue_receipt":"qa_receipt","channel":"Личное"}]:
		var hidden:Dictionary=Presentation.project_visible(stale,false)
		check(hidden=={"ok":false,"text":"","changed":false,"family":""},"revoked/unverified visibility returns no text")
	check(private_row==source,"revoked projection untouched")
	var malformed:Dictionary=private_row.duplicate(true);malformed["guild_id"]=""
	check(Presentation.family(malformed).is_empty() and not Presentation.project_visible(malformed,false)["ok"],"missing guild provenance cannot vary and revoked visibility returns no text")
	var typed:Dictionary=private_row.duplicate(true);typed["dialogue_receipt"]="qa_receipt";raw_check(typed,"actual typed row remains exact")
	var user_row:Dictionary=row_for("trade_generic",2);user_row["actor_id"]="player";raw_check(user_row,"player text never varies")
	var fact:Dictionary=row_for("trade_generic",3);fact["context"]["receipt"]="qa_actual_receipt";raw_check(fact,"richer factual transaction context remains exact")
	var session_return:Dictionary=row_for("session_login",4);session_return["context"]["away_minutes"]=100.0;raw_check(session_return,"actual return duration remains exact")
	var quoted:Dictionary=row_for("guild_team_plan",5);quoted["text"]="План: фактически сохранённое окно";quoted["context"]["plan_id"]="qa_plan";raw_check(quoted,"actual guild plan/factual text remains exact")
	var battle:Dictionary=primary("qa fact", "Гильдия", "combat_report",6);battle["context"]["receipt"]="qa_battle_receipt";raw_check(battle,"structured combat report remains exact")
	var loot:Dictionary=primary("qa item fact","Мир","loot",7);raw_check(loot,"actual loot/quote remains exact")
	var acknowledgement:Dictionary=row_for("ordinary_ack",8);acknowledgement["context"]["source"]["kind"]="combat_report";raw_check(acknowledgement,"report acknowledgement remains exact")
	for source_kind in ["session","trade","guild"]:
		for key in ["plan_id","lot_id","item_id","receipt","source_id","guild_id","target_id","focus","future_fact"]:
			var richer:Dictionary=row_for("ordinary_ack",13)
			richer["context"]["source"]["kind"]=source_kind;richer["context"]["source"][key]="qa actual source fact"
			raw_check(richer,"richer nested acknowledgement source remains exact "+source_kind+"/"+key)
	for f in Presentation.VARIANTS:
		for key in ["plan_id","lot_id","item_id","receipt","source_id","target_id","dialogue_receipt","future_fact"]:
			var richer_row:Dictionary=row_for(str(f),14);richer_row[key]="qa actual row fact"
			raw_check(richer_row,"additional top-level factual metadata remains exact "+str(f)+"/"+key)
	var extra_ack:Dictionary=row_for("ordinary_ack",15);extra_ack["context"]["actual_fact"]="qa fact";raw_check(extra_ack,"extra reaction context remains exact")
	var missing_nick:Dictionary=row_for("trade_generic",16);missing_nick.erase("nick");raw_check(missing_nick,"incomplete ordinary row remains exact")
	var bad_audience:Dictionary=captured_row.duplicate(true);bad_audience["guild_audience_tenure"]="bad";raw_check(bad_audience,"malformed guild audience metadata remains exact")
	var public_audience:Dictionary=row_for("session_login",17);public_audience["guild_audience_tenure"]={"qa_peer":0.0};raw_check(public_audience,"unexpected public audience metadata remains exact")
	var dynamic_goal:Dictionary=row_for("ordinary_ack",9);dynamic_goal["text"]="Спасибо. Сейчас цель: проверить сборку.";raw_check(dynamic_goal,"actual captured goal remains exact")
	var stale_time:Dictionary=row_for("session_login",10);stale_time["context"]["source_time"]=0.0;raw_check(stale_time,"inconsistent source time remains exact")
	var public_system:Dictionary=row_for("session_login",11);public_system["channel"]="Система";raw_check(public_system,"system announcements remain exact")
	var wrong_author:Dictionary=row_for("trade_generic",12);wrong_author["context"]["actor_id"]="qa_other";raw_check(wrong_author,"inconsistent actor remains exact")
	print("CHAT PRESENTATION CONTRACT checks=",checks," failures=",failures," fixture_only=true")
	quit(failures)
