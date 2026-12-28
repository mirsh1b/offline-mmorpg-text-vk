# Future beta.4 guest economy controls (source-only)

Base: the separately approved Trade UI source and exact StageB host API. This branch is not main/beta.3 and does not change Game/Session networking, Actor ownership, Scheduler settlement, RNG, rewards or price formulas. No parser/runtime/native/QA was executed for these files.

## Actual host quote boundaries

- In the existing `CoopEconomy.frozen_views`, `action_quotes` is produced from the exact captured peer actor and canonical captured calendar. Upgrade rank/cost/chance use existing Economy functions; pack catalog/available count/effective weights/pity/actual limits, simulated-only crystal offers and actual maximum, daily eligibility/exact capped reward, collection and tower claim eligibility/reward capacity, and cosmetics entitlement/selection use actual existing APIs. Cosmetic enumeration operates on detached evidence, never refreshes the live actor. Quote map capped at 10,000 actual owned items; truncation declared. No manufacture of loot/credits/entitlement or local prices. Missing clock/quote => no action that requires it.
- Market projection uses existing public lots and exact confirmed own wallet+bag/equipment/pending funds matched to the actual live actor. A changed/pending/busy actor gets no actionable quote. No new state initialization or Scheduler mutation: read actual jobs for market reservations, actual escrow/seller/bidder/current wallet eligibility, count/limits, minimum bid, own current bid credit, maximum affordable bid, buy-now debit, cancel legality and actual expiry with completion-time margin. Listing uses the actual eligible owned bag IDs, host rule limits, exact max affordable user ask using the existing fee function; user chooses start, optional buy-now and duration. Fee policy is host-sourced (not a local market estimate or price suggestion), and the real host planner computes the actual fee at reserve. Only the player's own pending funds and actual receipt histories are surfaced. No other wallet, private item ID or origin metadata added. Public market quote arrays bounded by actual existing limits; per-item lists bounded at 10,000.
- Guest UI requires the exact advertised/received own economy revision; market also requires existing combined market/economy revision and actual world-clock expiry/age. Rechecks via the existing `request_view`, no new RPC. Every actual command re-resolves current own items/quotes and submits only the existing typed args via the authenticated Session. Host's existing reservation/settlement/save proof remains final authority. Prior read-only confirmed wallet is explicitly labeled during pending; actions disabled. Stale market terms hidden.

## Actual command coverage (source, not runtime)

| Section | Existing typed commands |
|---|---|
| Inventory | equip, quick_equip, unequip, upgrade, sell, sell_rarity (explicit exact own-item sale confirmation, max 10k batch) |
| Shop | buy_gear, pack_buy, pack_open, buy_crystals (virtual budget only; exact host catalog/quantities) |
| Rewards | daily, collection_claim, tower_claim |
| Appearance | cosmetic_equip, title_equip, clear title |
| Market | auction_list, auction_bid, auction_buy, auction_cancel, auction_claim |

`ui_coop_economy_menu.gd` retains the own revision/custody boundary and uses one separate `ui_coop_market_menu.gd` for live market sections. The exact actual durable receipt summary distinguishes paid unsuccessful upgrade from rank increase and shows only actual projected result amounts. No request ACK is a reward/asset receipt. Actual pending seller/bidder settlement events are shown only from the already-redacted confirmed event projection.

## Shared menu merge

`_economy_sections(status)` capability table adds inventory/shop/rewards/style/market only if at least one actual supported verb exists; one GuestEconomy mount for these sections. Existing Trade helper remains independent. Integrator must union this table with the current StageC/D dynamic guild/party tabs and privacy teardown, not replace the menu with this earlier parent. Keep one mount/refresh/clear path and bounded two tab rows (up to five per row). No change to generic Game/UI actor aliases or session/network authority. The latest actual combined beta.4 source still needs focused protected host/guest execution and native interaction proof before claiming full parity.

## Current integration successor

Integrated helper/catalog and all 20 real verbs with the StageC guild/party menu and unchanged Trade authority. Two bounded menu rows (up to five tabs each); exactly one economy/market helper mount. On every authenticated status signal all mounted economy/market/trade controls revoke stale rows/terms immediately, without sending duplicate RPCs. Existing actual durable pair receipts remain distinct from Scheduler reservations.

Guest `CoopSession.submit()` adds `_coop_quote` only on the wire, never to the existing Timed args. The host strips it before normal typed validation, verifies exact current own revision and, for market commands, combined market revision, and computes action-specific material terms from its current actor/market (no local Game mutation, fabricated price/rate, another actor's inventory or new random roll). Day changes invalidate only free pack/daily terms; ordinary elapsed-time counters do not enter the digest. A lot expiry/busy/price/credit/custody change fails closed. All command ACK retransmissions require an exact full wire digest. Bulk sale uses the explicit chosen item IDs and linear indexed verification. The UI shows actual next-draw rates with pity and distinguishes actual debit/escrow, seller commission, virtual rubles, gold/crystal purchase cost and canonical receipt amounts. No engine/test/build run: integration gates remain required.
