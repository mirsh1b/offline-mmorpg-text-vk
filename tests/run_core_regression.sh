#!/usr/bin/env bash
# Legacy source-only compatibility: retain all original 24 functional core + 2 visual/gear assertions.
# Production canonical timing has separate mandatory actual Game/system tests.
# Usage: bash tests/run_core_regression.sh /absolute/path/to/new-dedicated-output-dir
set -u
project=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
output=${1:?Specify a new isolated output directory}
if [[ "$output" != /* || -e "$output" ]]; then echo "Output must be an unused absolute directory" >&2; exit 2; fi
mkdir -p "$output/logs" "$output/data" || exit 2
godot=${GODOT:-godot}
failed=0
for t in integration combat_checks combat_manual_team combat_endgame_progression combat_stat_stress economy_balance economy_adversarial economy_cosmetics economy_gear_score economy_rub_crystals economy_guild_integration manual_transaction guild_manual_transaction party_transaction party_game_transaction mass_war_transaction combat_stats_transaction auction_market auction_adversarial manual_journal endgame_integration async_save save_format world_social_test combat_gear_visuals art_gear_progression; do
  mkdir -p "$output/data/$t"
  timeout 300 env XDG_DATA_HOME="$output/data/$t" "$godot" --headless --path "$project" --script "tests/$t.gd" -- --legacy-immediate-qa > "$output/logs/$t.log" 2>&1
  code=$?
  # Some Godot assert/parse paths produce an engine zero; surface script errors too.
  if [[ "$code" == 0 ]] && grep -Eq 'SCRIPT ERROR:|FAIL |FAILURES=[1-9]|failures=[1-9]' "$output/logs/$t.log"; then code=1; fi
  printf '%s %d\n' "$t" "$code" | tee -a "$output/results.txt"
  if [[ "$code" != 0 ]]; then failed=1; fi
done
exit "$failed"
