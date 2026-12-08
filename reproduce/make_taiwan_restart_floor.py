#!/usr/bin/env python3
"""Restart floor for the central Taiwan case (two-year outage).

The outage is run in two passes:
  1. taiwan_outage_pass1: half of Taiwan's chip capacity is out in 2027 and 2028, solved to 2028.
  2. taiwan_outage: the same run to 2040, with a floor on Taiwan's chip output from 2029 so that plants restart.

The 2029 floor for each chip good g is (1 + g_rate) x (best output in 2027-28 + 0.5 x output in 2026),
with g_rate the growth ceiling of the good (advanced logic 0.14, mature logic 0.07, memory 0.14): plants come
back at their best outage-year output plus half of what was lost, grown at the ceiling. China's floor rows
(its projected capacity path) are copied unchanged.

    python3 reproduce/make_taiwan_restart_floor.py <OUT_DIR>/taiwan_outage_pass1_chips.csv.gz \
        inputs/scenarios/references/china_buildout/pacefloor.csv OUT.csv

The runs read inputs/scenarios/references/taiwan_outage/pacefloor_taiwan_restart.csv. This script gives the
same Taiwan rows exactly; two of China's rows differ from it in the last digit (rounding in that file).
"""
import csv, gzip, sys

RATE = {"ica": 0.14, "icl": 0.07, "icm": 0.14}
SHARE = 0.5

chips, china_floor, out = sys.argv[1:4]
qo = {}
with gzip.open(chips, "rt") as f:
    for r in csv.DictReader(f):
        if r["region"] == "twn" and r["measure"].startswith("qo_"):
            qo[(r["measure"][3:], int(r["year"]))] = float(r["value"])   # last row wins
rows = list(csv.DictReader(open(china_floor)))
assert all(r["region"] == "chn" for r in rows), "the China floor file should hold China's rows only"
for g, rate in RATE.items():
    level = (1 + rate) * (max(qo[(g, 2027)], qo[(g, 2028)]) + SHARE * qo[(g, 2026)])
    rows.append({"year": "2029", "good": g, "region": "twn", "level": repr(level)})
with open(out, "w", newline="") as f:
    w = csv.DictWriter(f, ["year", "good", "region", "level"], lineterminator="\n")
    w.writeheader(); w.writerows(rows)
