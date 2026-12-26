#!/usr/bin/env python3
"""Run true 1000-NPC audit on a disposable disk copy. Inject read-only event
observers only into that copy so all acquisition source/rank/sale counts are
complete without modifying the production save schema or consuming RNG.
"""
import argparse
import os
from pathlib import Path
import shutil
import subprocess
import sys

def replace_once(text, old, new, label):
    if text.count(old)!=1:
        raise RuntimeError(f"Audit hook {label} does not match the reviewed source")
    return text.replace(old,new)

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root",type=Path,required=True)
    parser.add_argument("--scratch",type=Path,required=True)
    parser.add_argument("--godot",default="godot")
    parser.add_argument("--seed",type=int,default=20261227)
    parser.add_argument("--minutes",type=int,default=10080)
    parser.add_argument("--resume",default="")
    args=parser.parse_args()
    args.scratch.mkdir(parents=True,exist_ok=False)
    project=args.scratch/"project"
    project.mkdir()
    for name in ["project.godot","export_presets.cfg"]:
        shutil.copy2(args.root/name,project/name)
    for name in ["scripts","tests","scenes","assets"]:
        shutil.copytree(args.root/name,project/name,ignore=shutil.ignore_patterns(".godot","__pycache__","*.save","*.exe"))
    economy=project/"scripts/economy.gd"
    src=economy.read_text()
    src=replace_once(src,"extends RefCounted\n","extends RefCounted\nconst RarityAudit=preload(\"res://tests/economy_rarity_telemetry.gd\")\n","economy observer")
    marker='''	if p.has("class_id") and p.has("equipment"):
		_record_discovery(p,item)

static func _has_owned_id'''
    src=replace_once(src,marker,marker.replace("\n\nstatic", "\n\tRarityAudit.award(p,item)\n\nstatic"),"actual initial item acquisition")
    # Old deterministic upgrade path; the later probabilistic implementation
    # will provide paid success/failure hooks at the same actual debit.
    old='''	item["upgrade"] = int(item.get("upgrade", 0)) + 1
	_recompute_item(item)
	return _success({"item":item, "cost":cost, "gold":-cost, "items":[item]})'''
    if old in src:
        src=replace_once(src,old,old.replace("\n\treturn _success","\n\tRarityAudit.upgrade(p,item,cost,true,int(item[\"upgrade\"])-1)\n\treturn _success"),"actual paid old enhancement")
    else:
        marker='''	# A paid unsuccessful attempt is a completed economic transaction and
	# must be persisted too. Item identity, rank and stats otherwise stay exact.
	return _success({"item":item, "cost":cost, "gold":-cost, "items":[item],'''
        src=replace_once(src,marker,marker.replace("\n\treturn _success","\n\tRarityAudit.upgrade(p,item,cost,upgraded,rank_before)\n\treturn _success"),"actual risky paid enhancement")
    economy.write_text(src)
    auction=project/"scripts/auction.gd"
    src=auction.read_text()
    src=replace_once(src,"extends RefCounted\n","extends RefCounted\nconst RarityAudit=preload(\"res://tests/economy_rarity_telemetry.gd\")\n","auction observer")
    marker='''	state["history"].append(row)
	if status == "sold":'''
    src=replace_once(src,marker,marker.replace("\n\tif status", "\n\tRarityAudit.sale(row,item,game.get_actor(str(row[\"seller_id\"])),buyer)\n\tif status"),"actual settled trade")
    # Updated NPC policy records only an actual successful posting (not a
    # quote, attempted action, or fictional market sample).
    if "static func _timing_context(" in src:
        # In a timed world actor_action returns a reservation, NOT a listing.
        # Count only the validated actual escrow/listing creation at due.
        marker='''	state["listings"].append(listing)
	var nearest: float = float(state["next_expiry"])'''
        src=replace_once(src,marker,marker.replace("\n\tvar nearest", "\n\tif str(actor.get(\"id\",\"\"))!=\"player\":RarityAudit.post(actor,transferred[\"item\"],start_price,buy_now,bool(ctx.get(\"cash_need\",false)) if prepaid else int(actor[\"gold\"])+fee<Economy.npc_gold_reserve(actor))\n\tvar nearest"),"actual canonical NPC rare posting")
    elif "static func npc_rare_quote(" in src:
        marker='''				if posted.get("ok",false):
					actor["activity"] = "Продаёт редкий трофей ради золота" if rare and cash_need else "Выставляет трофей на аукцион"'''
        src=replace_once(src,marker,marker.replace("\n\t\t\t\t\tactor", "\n\t\t\t\t\tRarityAudit.post(actor,selected,start_price,buy_price,cash_need)\n\t\t\t\t\tactor"),"actual NPC rare posting")
    auction.write_text(src)
    env={**os.environ,"XDG_DATA_HOME":str(args.scratch/"data")}
    command=[args.godot,"--headless","--path",str(project),"--script","res://tests/economy_rarity_audit.gd","--",str(args.seed),str(args.minutes)]
    if args.resume:command.append(args.resume)
    print("AUDIT:",command,flush=True)
    sys.exit(subprocess.call(command,env=env))
if __name__=="__main__":main()
