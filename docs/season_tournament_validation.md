# Future season tournament validation (isolated branch)

Base: recovered beta.2 `2818d86f30c80dff24ff360db5aeb5658d89504f`.

This branch is for review, not a released build. The tournament adapter runs only on the newer canonical activity scheduler; existing combat, rewards, gear and raid IDs are retained. The tournament's 30-day calendar starts after the previously persisted seven-day epoch ends, if migrating that exact old calendar.

## Mechanics
- Registration closes at day 7. The actual eligible registered guilds seed a single-elimination bracket of up to 32 seats, using the largest complete power-of-two field (excess registrations do not acquire a false victory).
- Fixtures are open in separate three-day attendance windows beginning season days 8, 12, 16, 20 and 24. A match with insufficient consented, online, eligible actors expires without a winner.
- Each roster is validated independently (5 or 30 exact actual persistent actors) before reserving normal Guild combat. No automatic fillers, simulated placeholders, or additional tournament reward multiplier.
- A tournament win is from the actual original canonical Combat output (or no advancing winner for forfeits), held with the immutable scheduler receipt, start context and digests. Normal Guild payouts occur once; the bracket awards nothing extra. Old cycles are retained with their own epoch rather than backfilled.
- Game exposes `tournament_register`, `tournament_rsvp`, `tournament_view` for later UI review. Player participation is explicit; it is never automatically accepted by NPC code.

## Verified: genuine 5x5 tournament
Exact tested head: `1d3a0fc0786de3e728d38d8127232d9c10acd30d`.
Godot 4.8 stable; four headless check-only scripts returned 0 before the fixture-cap correction. Then a synthetic fresh 1000-NPC test world was used with one worker and isolated profile.
Command: `godot --headless --path <isolated-checkout> --script tests/season_tournament_qa.gd`.
Actual final process output: `SEASON TOURNAMENT QA checks=44 failures=0`, exit 0.
The intentionally unwritable save path emitted the expected warning and the test verified exact rollback of actor/guild/queue/bracket state. Actual game-mode combat, exact 5x5 receipt, pending/reloaded state, altered canonical result refusal, reloaded completed bracket, same boundary no duplicate, 30-day equipment/career preservation, and void final without a champion all passed.
This initial run did not cover 30x30 or an actual old seven-day save.
