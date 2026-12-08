#!/usr/bin/env bash
# Run one model row and its checks.
#
#   OUT_DIR=<folder> GTAP_BENCHMARK=<OCGE v5.5 folder> <row settings> bash tools/run_row.sh <row_id>
#
# The row's settings come in the environment (reproduce/run.sh sets them from
# reproduce/runs.tsv). Run from the repository root. Writes to OUT_DIR:
#   <id>.log           the run log
#   *_runs.jls.gz      the solved states of the baseline and the scenario, every year
#   <id>_core.csv.gz   economy-wide results by region and year (scenario, baseline, gap)
#   <id>_chips.csv.gz  chip, mineral and trade results by region and year
#   <id>_check.csv     the residual check of every saved state
# Exits 0 only when the row solves to LAST_YEAR and every check passes.
set -uo pipefail
id="$1"; runs="${2:-central}"
: "${OUT_DIR:?set OUT_DIR to an output folder}"
: "${GTAP_BENCHMARK:?set GTAP_BENCHMARK to the folder holding the OCGE Data Base v5.5 HAR files (gsdfdat.har, gsdfset.har, gsdfpar.har)}"
mkdir -p "$OUT_DIR"; LOGF="$OUT_DIR/$id.log"
# defaults; the row's own settings, already in the environment, take precedence
export ZERO_HESS=1 TASKS="${TASKS:-1}" \
  ELY_SHARE="${ELY_SHARE:-0.07}" AK_GROWTH="${AK_GROWTH:-0}" SPEC="${SPEC:-rde}" ADOPTION="${ADOPTION:-cost}" \
  LAST_YEAR="${LAST_YEAR:-2040}" CI_REE="${CI_REE:-1}" CI_CHIPS="${CI_CHIPS:-1}" REE_START="${REE_START:-2025}" \
  REUSE_BASELINE=1 OUT_TAG="_$id" RUNS="$runs"
echo "run_row $id commit $(git rev-parse HEAD 2>/dev/null || echo unknown) $(date -u +%FT%TZ)" > "$LOGF"
julia --project=. scenarios/ai_ci_link/run_link.jl >> "$LOGF" 2>&1 < /dev/null; rc=$?
# the run's own file: its name holds _<id>_ just before the settings digest; a file of a run
# whose id ends in _<id> (efficiency_chips_50 for chips_50) is left out
f=$(ls -t "$OUT_DIR"/*_runs.jls 2>/dev/null | grep -E "_${id}_(cfg[0-9a-f]+_)?to[0-9]+_runs\.jls$" | while read -r p; do
  skip=0
  for o in $(cut -f1 reproduce/runs.tsv); do [[ "$o" != "$id" && "$o" == *"_$id" && "$p" == *"_${o}_"* ]] && skip=1; done
  [[ $skip -eq 0 ]] && echo "$p"
done | head -1)
[[ $rc -eq 0 ]] || { echo "run_row: run_link.jl exit $rc"; tail -40 "$LOGF"; exit 1; }
grep -Eq "stopped: period did not solve|stopped: .*keeping the path" "$LOGF" && { echo "run_row: stopped early"; tail -40 "$LOGF"; exit 2; }
[[ -n "$f" ]] && grep -q "^DONE" "$LOGF" || { echo "run_row: no runs file or no DONE line"; tail -40 "$LOGF"; exit 3; }
julia --project=. scenarios/ai_economy/report_runs.jl "$f" "$OUT_DIR/${id}_core.csv" >> "$LOGF" 2>&1 || exit 4
got=$(awk -F, 'NR > 1 && $2 ~ /^[0-9]+$/ && $2 + 0 > m {m = $2 + 0} END {print m + 0}' "$OUT_DIR/${id}_core.csv")
[[ "$got" == "$LAST_YEAR" ]] || { echo "run_row: results reach $got, the row asks for $LAST_YEAR" | tee -a "$LOGF"; exit 5; }
julia --project=. scenarios/ai_ci_link/extract_link.jl "$f" "$OUT_DIR/${id}_chips.csv" >> "$LOGF" 2>&1 || exit 6
julia --project=. tools/check_state.jl "$f" "$OUT_DIR/${id}_check.csv" >> "$LOGF" 2>&1 || { echo "run_row: residual check failed" | tee -a "$LOGF"; exit 7; }
gzip -f "$OUT_DIR/${id}_core.csv" "$OUT_DIR/${id}_chips.csv"
[[ "${KEEP_RUNS_PLAIN:-0}" == 1 ]] || gzip -f "$f"
echo "run_row $id DONE $(date -u +%FT%TZ)" | tee -a "$LOGF"
