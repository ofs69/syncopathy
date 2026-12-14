"""Check matched runs, export each trial and aggregate the per-run measurements."""

import csv
import json
import math
import sys
from collections import defaultdict
from statistics import mean, median
from prepare import ROOT


def percentile(values, p):
    return sorted(values)[math.ceil(len(values) * p / 100) - 1]


def trial(path):
    rep, source, width, mode, variant = path.stem.split("-")
    first, last, disposed = [json.loads(line) for line in path.read_text().splitlines()]
    assert (
        disposed == "disposed"
        and "VideoOutput::~VideoOutput" in path.with_suffix(".log").read_text()
    )
    start, end = first["begin"], last["end"]
    seconds = last["elapsed"] / 1000
    advance = float(end["time-pos"]) - float(start["time-pos"])
    assert abs(advance - seconds) < 0.1, (path, advance, seconds)
    for snap in [start, end]:
        assert snap["current-vo"] == "libmpv" and float(snap["container-fps"]) == 60
        assert int(snap["width"]) == int(source)
        assert snap["hwdec-current"] == start["hwdec-current"]
    gpu = json.loads(path.with_suffix(".gpu.json").read_text())
    assert len(gpu) >= seconds, (path, "incomplete GPU data")
    render = [d for kind, t, d in last["events"] if kind == 0]
    reads = [(t, d) for kind, t, d in last["events"] if kind == (1 if mode == "gpu" else 2)]
    gaps = [b[0] - a[0] for a, b in zip(reads, reads[1:])]
    vram = [row[0] for row in last["memory"]]
    return dict(
        case=f"{int(source) * 9 // 16}p_to_{int(width) * 9 // 16}p_{mode}",
        variant=variant,
        repeat=rep,
        decoder=start["hwdec-current"],
        seconds=seconds,
        advance=advance,
        startup_drops=int(start["frame-drop-count"]),
        startup_decoder_drops=int(start["decoder-frame-drop-count"]),
        drops=int(end["frame-drop-count"]) - int(start["frame-drop-count"]),
        decoder_drops=int(end["decoder-frame-drop-count"]) - int(start["decoder-frame-drop-count"]),
        worker_hz=len(render) / seconds,
        reads_hz=len(reads) / seconds,
        cpu_ms_s=last["cpu"] / seconds,
        gpu_3d_pct=mean(row["3D"] for row in gpu),
        decode_pct=mean(row.get("VideoDecode", 0) for row in gpu),
        vram_mib=median(vram),
        vram_span_mib=max(vram) - min(vram),
        private_mib=median(row[1] for row in last["memory"]),
        render_p50_ms=median(render),
        render_p95_ms=percentile(render, 95),
        render_p99_ms=percentile(render, 99),
        worker_over_budget=sum(d > 1000 / 60 for d in render),
        callback_p95_us=1000 * percentile([d for t, d in reads], 95),
        gap_p95_ms=percentile(gaps, 95),
        max_gap_ms=max(gaps),
        gaps_over_33ms=sum(gap > 1000 / 30 for gap in gaps),
    )


def write(path, rows):
    with path.open("w", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=rows[0].keys())
        writer.writeheader()
        for row in rows:
            writer.writerow({k: round(v, 4) if isinstance(v, float) else v for k, v in row.items()})


def compare(out, rows, groups, n):
    cases = sorted({row["case"] for row in rows})
    index = {(r["case"], r["variant"]): r for r in rows}
    lines = [
        "# Windows playback benchmark",
        "",
        f"Each cell compares original → current across {n} paired runs. "
        "Each process warms up for 2 seconds. Texture size is independent of the hidden Flutter window.",
        "",
        "## Throughput and resource usage",
        "",
        "| Source → texture | Reads/s | CPU ms/s | GPU 3D % | GPU decode % | Local MiB | Extra MiB |",
        "|---|---:|---:|---:|---:|---:|---:|",
    ]

    def label(case):
        return case.replace("_to_", " → ").replace("_gpu", " GPU").replace("_sw", " software")

    def cell(case, key, digits=1):
        return " → ".join(f"{index[case, v][key]:.{digits}f}" for v in ["original", "current"])

    for case in cases:
        delta = index[case, "current"]["vram_mib"] - index[case, "original"]["vram_mib"]
        lines.append(
            f"| {label(case)} | {cell(case, 'reads_hz', 2)} | {cell(case, 'cpu_ms_s', 0)} | "
            f"{cell(case, 'gpu_3d_pct')} | {cell(case, 'decode_pct')} | {cell(case, 'vram_mib', 0)} | {delta:+.1f} |"
        )
    lines += [
        "",
        "## Frame timing",
        "",
        "| Source → texture | Worker p95 ms | Callback p95 µs | Longest gap ms | Gaps >33⅓ ms | Startup drops | Steady drops | Decoder drops during measurement |",
        "|---|---:|---:|---:|---:|---:|---:|---:|",
    ]
    for case in cases:
        lines.append(
            f"| {label(case)} | {cell(case, 'render_p95_ms', 2)} | {cell(case, 'callback_p95_us')} | "
            f"{cell(case, 'max_gap_ms')} | {cell(case, 'gaps_over_33ms', 0)} | "
            f"{cell(case, 'startup_drops', 0)} | {cell(case, 'drops', 0)} | {cell(case, 'decoder_drops', 0)} |"
        )
    lines += [
        "",
        "## Variation across runs",
        "",
        "| Source → texture | CPU ms/s range | 3D % range | Worker p95 ms range | Callback p95 µs range |",
        "|---|---:|---:|---:|---:|",
    ]
    for case in cases:
        cells = [label(case)]
        for key in ["cpu_ms_s", "gpu_3d_pct", "render_p95_ms", "callback_p95_us"]:
            ranges = []
            for v in ["original", "current"]:
                values = [r[key] for r in groups[case, v]]
                ranges.append(f"{min(values):.1f}–{max(values):.1f}")
            cells.append(" → ".join(ranges))
        lines.append("| " + " | ".join(cells) + " |")
    lines += [
        "",
        "Counts are totals, longest gaps are maxima, and other headline values are medians of per-run statistics. "
        "CPU measures process time, with 1,000 ms/s equivalent to one logical CPU. "
        "GPU engine usage comes from per-process Windows counters. Local memory uses DXGI on adapter 0.",
        "",
        "Reads count Flutter texture callbacks. Repeated reads can sample the same frame. "
        "These timings exclude scanout and the rest of Flutter’s frame pipeline. "
        "The worker timer includes waiting for the GPU. The callback timer ends on returning the texture descriptor.",
        "",
        "[Trial measurements](trials.csv) · [Aggregates](summary.csv) · [Source hashes](sources.json) · [Clip hashes](clips.json)",
    ]
    (out / "comparison.md").write_text("\n".join(lines) + "\n", encoding="utf-8")


def summarize(out, n):
    runs = [trial(p) for p in sorted(out.glob("*.jsonl"))]
    groups = defaultdict(list)
    for run in runs:
        groups[run["case"], run["variant"]].append(run)
    totals = {
        "drops",
        "decoder_drops",
        "startup_drops",
        "startup_decoder_drops",
        "worker_over_budget",
        "gaps_over_33ms",
    }
    rows = []
    assert len(groups) == 10 and len(runs) == 10 * n
    for (case, variant), group in sorted(groups.items()):
        assert {int(r["repeat"]) for r in group} == set(range(n))
        assert len({r["decoder"] for r in runs if r["case"] == case}) == 1
        row = dict(case=case, variant=variant, decoder=group[0]["decoder"])
        for key in group[0]:
            if key in row or key == "repeat":
                continue
            aggregate = (
                sum if key in totals else max if key in ("max_gap_ms", "vram_span_mib") else median
            )
            row[key] = aggregate(r[key] for r in group)
        rows.append(row)
    write(out / "trials.csv", runs)
    write(out / "summary.csv", rows)
    compare(out, rows, groups, n)
    print((out / "summary.csv").read_text())


if __name__ == "__main__":
    summarize(ROOT / sys.argv[1], int(sys.argv[2]))
