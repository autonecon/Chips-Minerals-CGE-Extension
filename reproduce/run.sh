#!/usr/bin/env bash
# Run one scenario row from reproduce/runs.tsv.
#
#   GTAP_BENCHMARK=<OCGE v5.5 folder> OUT_DIR=<folder> bash reproduce/run.sh <id> [LAST_YEAR]
#
# <id> is the first column of runs.tsv (e.g. status_quo, chips_50). LAST_YEAR (optional)
# stops the run earlier than the default 2040, for a quick check. Run from the repository root.
set -euo pipefail
id="$1"; last="${2:-}"
line=$(awk -F'\t' -v id="$id" 'NR > 1 && $1 == id {print $4}' reproduce/runs.tsv)
[[ -n "$line" ]] || { echo "no row $id in reproduce/runs.tsv"; exit 1; }
if [[ -n "$last" ]]; then
  [[ "$last" =~ ^[0-9]{4}$ && "$last" -ge 2026 && "$last" -le 2040 ]] || { echo "LAST_YEAR must be a year from 2026 to 2040"; exit 1; }
  line=$(sed -E "s/(^| )LAST_YEAR=[0-9]+/\1LAST_YEAR=$last/" <<< "$line")
  # the per-year solver step counts stop at the new last year
  line=$(LAST="$last" python3 -c 'import os,re,sys
s=sys.stdin.read(); last=int(os.environ["LAST"])
def f(m): return "DYN_HARD_YEARS=" + ",".join(x for x in m.group(1).split(",") if int(x.split(":")[0]) <= last)
print(re.sub(r"DYN_HARD_YEARS=(\S+)", f, s), end="")' <<< "$line")
fi
eval "exec env $line bash tools/run_row.sh $id"
