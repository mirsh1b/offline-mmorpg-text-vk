# Canonical timed economy adapter

Separate module from scheduler/Game staging e25f8bc9b9064e9f5df83d78a86b6487840d0f6c.
Game/World own the single clock, actor decision cadence, UI, durable saves and
notification; Scheduler owns job IDs, actor occupation, times, local reward
seed and completion receipts. EconomyTiming owns real economic preparation
and settlement. This staging slice **does not enable the production gate**.

## Contract

EconomyTiming.start_scheduled(game,actor,kind,args) validates the actual
owner and unique actor lock, exact existing economy price/availability, chosen
slots/items or listing, and reserves one actual scheduler job. Canonical
duration is one simulated second per real unit, not an animation or a number
of frames. For bulk pack/sale/equipment actions, actual quantity/changed slot
count is frozen and passed to Scheduler; -1 opens/buys the real available
quantity. A zero-change quick equip or empty rarity sale is an explicit no-op:
no job, elapsed time or RNG. Exact 1..10000 units are supported by the approved
scheduler; a larger action is rejected/split, never silently clamped.

A paid input is deducted **once at start** from available gold, crystals,
finite virtual budget or actual keys. A plain scheduler context plus matching
actor hold marker stores the integer escrow and actual promised output
headroom. The marker is present only while that actual job is pending.
Holding an input still occupies its refundable wallet/key cap; holding output
headroom prevents passive credits from consuming the promised room.
Passive auction credits at capped wallets remain the existing real pending
gold claim, not lost funds. Actual pending gold claim action removes only the
reserved portion from the pending claim until due. No actor is awarded gold,
keys, gear, VIP, rank or discovery from a pending job.

Physical held items are **not duplicated into escrow dictionaries**. Their
existing actual ID, source, owner, bag/slot location and digest are locked in
the context, with the whole actor occupied. Buy/equip, buy/open and
purchase/equip must be distinct actions. Quick equip and bulk sale use the
exact actual selected IDs from start; newly delivered passive items do not
silently join a prior action. Existing class restrictions, real item scores,
rarity tables, pity, cost/risk curve and no-break enhancement semantics are
unchanged.

EconomyTiming.settle_scheduled(game,packet) is called only from the actual
Scheduler settling job at its exact due millisecond; it validates packet,
receipt, local reward seed, job+actor marker, cap, exact quote, physical item
and listing identities before mutation. Ordinary input-consuming methods
execute the existing shared Economy code on the actual actor using only its
isolated prepaid amount, then restore the live available balance. Thus a
passive seller/bidder payment delivered during the hold is not overwritten
and no second debit occurs. Actual new gear/pack/upgrade rolls occur only at
due with RandomNumberGenerator.seed=packet.reward_seed, never the global
world reward RNG. A paid failed enhancement is an actual completed economic
transaction; gold is already spent, item and rank stay unchanged. Unexpected
invalid/corrupt reservations stop the job with escrow preserved, not released
or rerolled. No save, yield, callback into a second actor action or UI effect
occurs mid-settlement.

rollback_scheduled_start(game,job_id) restores the exact actual deducted
inputs, pending claim and marker as well as Scheduler sequence/seed/occupation,
only for the last same-tick unpublished reservation when the durable start
save fails. validate_loaded(activity_data,actors_by_id,auction_state) checks
all matching additive job/actor markers, exact quote, item identities, listing
locks and unique custody before a loader replaces live state. Old saves have
no marker or economy jobs and need no rewrite. A new snapshot preserves a
paid pending job and its seed; resuming/reloading cannot reroll or charge
again. Game saves after the job receipt is committed and actor lock released.

## Canonical market and passive services

Active auction_list, auction_bid, auction_buy, auction_cancel,
auction_claim have one actual actor interaction second. The old direct
active endpoints are rejected when the timing gate is enabled; the same
Game.activity_start_economy adapter serves NPC and player. A submitted rare
lot is not a market listing/history row. At due, the actual Auction transfer
uses the existing same physical object, real escrow/listing identity,
seller/buyer funds, listing/sale fee and previous bidder refund. Only the
actual matching scheduler settling token may apply prepaid funds.
No claim/sale fabricated from an ask. NPC purchased gear is not auto-equipped
instantaneously; a separate later equip action is necessary.

One pending active market action may hold a specific existing lot. An active
action must finish strictly before its actual expiry; no late reservation
can defer expiry or change a bid while another action is pending.
next_passive_ms(game) finds the next actual independent auction expiry,
pending-credit check or market-prune instant. settle_passive(game,at_ms)
acts only at that exact current canonical millisecond. Passive expiry is not
an actor activity and does not occupy/interrupt a busy owner or bidder.
Expirations use actual chronological expiry then listing serial order.
The canonical Game clock dispatches these service boundaries, not a second
coarse tick after advance. Same-time other active jobs and passive
settlements have deterministic order; a same-lot active/expiry tie was
already rejected at start.

## Game API

Game wraps start_scheduled as activity_start_economy(actor,kind,args) and
performs its atomic durable save before exposing pending action to UI. On
failed save use rollback_scheduled_start. Start returns
{ok,pending,job_id,started_ms,due_ms,units}; no output items/reward at start.
Settlement returns {ok,result,actor_id,action:{kind,args}}; result is the
actual underlying Economy/Auction result, including upgraded, rank_before,
rank_after, chance, cost for risk. Game/World update NPC metrics, loot
memory/VIP/news, and UI once at completion only, not at reservation.

Exact argument shapes:

- pack_buy, pack_open: {pack_id,count}.
- equip, sell, upgrade: {item_id}; unequip, buy_gear: {slot}.
- quick_equip: {}; sell_rarity: {rarity, item_ids?} (optional exact
  actual selected subset, for NPC vendor cleanup).
- buy_crystals: {offer_id,count} (existing virtual-only spending).
- daily: {}; collection_claim: {collection_id}; tower_claim: {floor}.
- auction_list: {item_id,start_price,buy_now,duration}; auction_bid:
  {listing_id,amount}; auction_buy, auction_cancel: {listing_id};
  auction_claim: {}.
- cosmetic_equip: {slot,cosmetic_id}; title_equip: {title}.
- Formation is the Game-only adapter, not this module.

Legacy untimed paths are retained for staging/gate-off tests, not as alternate
active paths once full canonical timing is enabled. Formation, combat,
rest/sleep, parties, guilds and social interactions remain other owners'
adapters. A guild/auction passive delivery cannot instantly change an already
busy actor's locked equipment; actual selection is a separate action.

## Actual QA

Command: godot --headless --path . --script res://tests/economy_timing_qa.gd

104 actual checks on staging e25: identical player/NPC duration, actual
currency/key reservation and rollback, no early results, exact RNG/item
IDs/pity on pending save roundtrip, real paid failure unchanged, selected
quick equip and sale with passive item arrival, prepaid auction bid/actual
buyer/seller/prior-bid escrow and fee conservation, reserved lot expiry
rejection, independent passive expiry while owner busy, cap/pending credit,
virtual budget and midnight/free gift, actual earned collection/tower and
NPC market routing. Staging e25 lacks the approved 1..10000 exact bulk range
and cosmetic/title whitelist; tests exercise those when the scheduler patch
is present, and explicitly mark the old staging skips. Legacy immediate
Berserker/prestige 1611 checks and economy_balance both passed unchanged.
Final integration must run the complete test with the new scheduler, real
Game wrappers, old actual save fixtures, World and all modes. The audit
runner instrumented disposable sources compile; rare posts are counted only
at actual listing creation (not actor_action reservation), and held input
escrow reported separately. No 1000-NPC final timing soak claimed here.
