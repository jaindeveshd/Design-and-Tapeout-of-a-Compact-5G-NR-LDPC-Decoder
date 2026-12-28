#!/usr/bin/env python3
"""RTL regression: 123 decoder cases with the V17 reference checks enabled.

  run_regression.py build
  run_regression.py run [--shard I/N] [--jobs J] [--match TEXT]

Needs Verilator 5. Independent shards can run at the same time.
Results go to sim/build/results/<case>.log and a summary line per shard.
"""
import argparse, csv, re, subprocess, sys, time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

SIM = Path(__file__).resolve().parent
ROOT = SIM.parent
BUILD = SIM / "build"
EXE = BUILD / "regression" / "rtl_regression"
EDGES = {1: 316, 2: 197}          # base-graph entries
FETCHED = {1: 274, 2: 159}        # entries whose shift is fetched from memory


def build():
    BUILD.mkdir(exist_ok=True)
    src = [SIM / "tb/tb_v16_unmodified.sv", SIM / "tb/pad_passthrough.v"]
    src += sorted((ROOT / "rtl").glob("*.v")) + sorted((SIM / "reference_models").glob("*.v"))
    cmd = ["verilator", "--binary", "--timing", "-O3", "-CFLAGS", "-O1", "--x-initial", "unique",
           "--x-assign", "unique", "-Wno-fatal", "-Wno-lint", "-Wno-style", "--top-module",
           "tb_v16_sweep", "-Mdir", str(EXE.parent), "-o", EXE.name, "-j", "2"]
    log = BUILD / "regression_build.log"
    with log.open("w") as f:
        rc = subprocess.call(cmd + [str(s) for s in src], stdout=f, stderr=subprocess.STDOUT)
    print("build", "OK" if rc == 0 else f"FAILED, see {log}")
    return rc


def number(text, label):
    m = re.search(re.escape(label) + r"\s*(\d+)", text)
    return int(m[1]) if m else None


def run_case(c):
    bg, zc, n, it = (int(c[k]) for k in ("bg", "zc", "length", "iterations"))
    base = SIM / "vectors/regression" / c["case"]
    p = subprocess.run([str(EXE), "+verilator+rand+reset+2", f"+verilator+seed+{1 + len(c['case'])}",
                        f"+CASE={base}", f"+BG={bg}", f"+ZC={zc}", f"+LIMIT={c['limit']}",
                        f"+SUCCESS={c['success']}", f"+ITER={it}", f"+N={n}",
                        f"+COEFF={SIM / 'vectors/coefficients.hex'}"], capture_output=True, text=True)
    t = p.stdout + p.stderr
    (BUILD / "results" / (c["case"] + ".log")).write_text(t)
    e = EDGES[bg] * zc
    checks = {
        "exit": p.returncode == 0,
        "finished": f"PASS: END-TO-END BG={bg} ZC={zc}" in t,
        "memory": "PASS: V16 EXTERNAL MEMORY TRANSACTIONS" in t,
        "bits": number(t, "Output errors:") == 0 and number(t, "Output bits checked:") == n,
        "iterations": number(t, "Iteration count:") == it,
        "transactions": number(t, "Memory transactions:") == 2 * n + e * (1 + 7 * it),
        "coefficients": number(t, "E55 COEFFICIENT BYTE READS:") == 6 * FETCHED[bg] * zc * it,
        "reference": number(t, "metadata=") == 4 * e * it and number(t, "writes=") == e * it,
    }
    return c["case"], [k for k, v in checks.items() if not v]


def main():
    a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    a.add_argument("action", choices=("build", "run"))
    a.add_argument("--shard", default="1/1")
    a.add_argument("--jobs", type=int, default=1)
    a.add_argument("--match", default="")
    o = a.parse_args()
    if o.action == "build":
        return build()
    (BUILD / "results").mkdir(parents=True, exist_ok=True)
    i, n = map(int, o.shard.split("/"))
    if not 1 <= i <= n:
        a.error("shard must be I/N with 1 <= I <= N")
    cases = [c for c in csv.DictReader((SIM / "vectors/regression_cases.csv").open()) if o.match in c["case"]]
    # largest first, then dealt out, so shards take similar time
    cases.sort(key=lambda c: -EDGES[int(c["bg"])] * int(c["zc"]) * int(c["iterations"]))
    cases = cases[i - 1::n]
    t0 = time.time()
    with ThreadPoolExecutor(o.jobs) as x:
        res = list(x.map(run_case, cases))
    bad = [r for r in res if r[1]]
    for name, why in bad:
        print("FAIL", name, ",".join(why))
    print(f"shard {o.shard}: ran {len(res)}, passed {len(res) - len(bad)}, failed {len(bad)}, {time.time() - t0:.0f}s")
    return 1 if bad or not res else 0


sys.exit(main())
