#!/usr/bin/env bash
# Suite headless Battle Legends (issue #7, M0).
# Lance chaque tools/test_*.gd avec --fixed-fps 60 (exécution déterministe, décision D6),
# continue après un échec et affiche un récapitulatif PASS/FAIL avec les durées.
# Bloquant : code de sortie != 0 si une suite échoue, expire, ne publie pas
# « tests: PASS » ou affiche une erreur Godot.
# Variables : GODOT_BIN (défaut : godot), TEST_TIMEOUT (défaut : 60s par suite).
set -uo pipefail

godot_bin=${GODOT_BIN:-godot}
test_timeout=${TEST_TIMEOUT:-60s}
error_pattern='SCRIPT ERROR|Parse Error|Failed to load script|ERROR:'

shopt -s nullglob
test_scripts=(tools/test_*.gd)
if [ ${#test_scripts[@]} -eq 0 ]; then
  echo "Aucune suite tools/test_*.gd trouvée (lancer depuis la racine du projet)." >&2
  exit 2
fi

log_dir=$(mktemp -d)
trap 'rm -rf "$log_dir"' EXIT

now_ms() { date +%s%3N; }

summary=()
failed=0
suite_start=$(now_ms)
for test_script in "${test_scripts[@]}"; do
  echo "=== Running $test_script"
  test_log="$log_dir/$(basename "$test_script").log"
  start=$(now_ms)
  timeout "$test_timeout" "$godot_bin" --headless --fixed-fps 60 --path . --script "$test_script" 2>&1 | tee "$test_log"
  code=${PIPESTATUS[0]}
  elapsed=$(( $(now_ms) - start ))
  reason=""
  if [ "$code" -eq 124 ]; then
    reason="timeout ($test_timeout)"
  elif grep -qE "$error_pattern" "$test_log"; then
    reason="erreur Godot : $(grep -m1 -E "$error_pattern" "$test_log" | cut -c1-120)"
  elif ! grep -qF 'tests: PASS' "$test_log"; then
    reason="pas de ligne « tests: PASS » (code $code)"
  elif [ "$code" -ne 0 ]; then
    reason="code de sortie $code"
  fi
  duration=$(printf '%d.%03ds' $((elapsed / 1000)) $((elapsed % 1000)))
  if [ -n "$reason" ]; then
    failed=$((failed + 1))
    summary+=("FAIL  $test_script  $duration  — $reason")
  else
    summary+=("PASS  $test_script  $duration")
  fi
done
total=$(( $(now_ms) - suite_start ))

echo
echo "===== Récapitulatif ====="
printf '%s\n' "${summary[@]}"
printf 'Total : %d suites, %d PASS, %d FAIL, durée %d.%03ds\n' \
  "${#test_scripts[@]}" $(( ${#test_scripts[@]} - failed )) "$failed" $((total / 1000)) $((total % 1000))
if [ "$failed" -ne 0 ]; then
  echo "ÉCHEC de la suite headless." >&2
  exit 1
fi
echo "Suite headless : PASS"
