"""Run isolated player processes and collect per-process Windows counters."""

import ctypes as c
import argparse
import json
import shutil
import subprocess as sp
import time
from statistics import mean

from prepare import ROOT

pdh = c.WinDLL("pdh")
DOUBLE = 0x200
MORE = 0x800007D2


class Item(c.Structure):
    _fields_ = [("name", c.c_wchar_p), ("status", c.c_uint32), ("value", c.c_double)]


def check(status):
    if status:
        raise OSError(hex(status & 0xFFFFFFFF))


class Counters:
    def __init__(self):
        self.query = c.c_void_p()
        check(pdh.PdhOpenQueryW(None, 0, c.byref(self.query)))
        self.handles = []
        for path in [
            r"\GPU Engine(*)\Utilization Percentage",
            r"\GPU Process Memory(*)\Dedicated Usage",
            r"\GPU Process Memory(*)\Local Usage",
        ]:
            handle = c.c_void_p()
            check(pdh.PdhAddEnglishCounterW(self.query, path, 0, c.byref(handle)))
            self.handles.append(handle)

    def sample(self, pid):
        check(pdh.PdhCollectQueryData(self.query))
        row = {}
        for handle in self.handles:
            size, count = c.c_uint32(), c.c_uint32()
            args = [handle, DOUBLE, c.byref(size), c.byref(count)]
            status = pdh.PdhGetFormattedCounterArrayW(*args, None)
            if status & 0xFFFFFFFF != MORE:
                check(status)
            buf = c.create_string_buffer(size.value)
            check(pdh.PdhGetFormattedCounterArrayW(*args, buf))
            items = c.cast(buf, c.POINTER(Item))
            for i in range(count.value):
                item = items[i]
                if not item.name.startswith(f"pid_{pid}_") or item.status > 1:
                    continue
                if handle != self.handles[0]:
                    key = "dedicated" if handle == self.handles[1] else "local"
                    row[key] = row.get(key, 0) + item.value / 1048576
                else:
                    engine = item.name.split("_engtype_")[-1]
                    row[engine] = row.get(engine, 0) + item.value
        return row


def trial(out, tag, variant, source, width, mode, duration, counters):
    name = f"{tag}-{source}-{width}-{mode}-{variant}"
    report = out / (name + ".jsonl")
    root = ROOT / variant

    def clip(w):
        return ROOT / f"clips/{w}.mp4"

    args = [
        root / "renderer_ab.exe",
        report,
        clip(source),
        str(width),
        mode,
        str(duration),
        clip(3840),
        clip(1920),
        variant,
    ]
    samples = []
    with (out / (name + ".log")).open("wb") as log:
        proc = sp.Popen(
            args, cwd=root, stdout=log, stderr=sp.STDOUT, creationflags=sp.CREATE_NO_WINDOW
        )
        try:
            started = time.monotonic()
            while proc.poll() is None:
                if time.monotonic() - started > 65:
                    raise TimeoutError(name)
                if report.exists() and report.stat().st_size:
                    lines = report.read_text().splitlines()
                    if len(lines) > 1:
                        break
                    if lines and "begin" in lines[0]:
                        if samples:
                            samples.append(counters.sample(proc.pid))
                        else:
                            check(pdh.PdhCollectQueryData(counters.query))
                            samples.append({})
                time.sleep(0.45 if samples else 0.05)
            proc.wait(timeout=10)
        finally:
            if proc.poll() is None:
                proc.kill()
                proc.wait()
    gpu = samples[1:]  # First counter interval includes startup.
    (out / (name + ".gpu.json")).write_text(json.dumps(gpu, indent=2))
    if proc.returncode:
        raise RuntimeError(f"{name} failed ({proc.returncode}), see {report}")
    data = [json.loads(line) for line in report.read_text().splitlines()]
    first, last, disposed = data
    assert (
        disposed == "disposed"
        and "VideoOutput::~VideoOutput" in report.with_suffix(".log").read_text()
    )
    assert first["texture"] == [width, width * 9 // 16]
    assert int(first["begin"]["width"]) == source
    events = last["events"]
    reads = [e for e in events if e[0] == (1 if mode == "gpu" else 2)]
    assert len(reads) > 10, "no texture acquisitions"
    if duration == "stress":
        assert int(last["end"]["width"]) == 1920
        assert float(last["end"]["time-pos"]) > 0
        assert max(b[1] - a[1] for a, b in zip(reads, reads[1:])) < 2000, "texture stalled"
        if variant == "current":
            assert report.with_suffix(".log").read_text().count("VideoOutput.Resize") >= 42
    assert gpu and all("local" in row and "3D" in row for row in gpu), gpu
    memory = [s[0] for s in last["memory"]]
    assert min(memory) > 0
    print(
        name,
        first["begin"]["hwdec-current"],
        "reads",
        len(reads),
        "DXGI",
        round(memory[0]),
        round(memory[-1]),
        "3D",
        round(mean(s["3D"] for s in gpu), 1),
        flush=True,
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", help="New results folder under build/renderer-ab")
    parser.add_argument("duration", help="Measured seconds per process (2-14) or stress")
    parser.add_argument("pairs", type=int)
    parser.add_argument("--check", action="store_true", help="Only run the 4K GPU case")
    args = parser.parse_args()
    out = (ROOT / args.folder).resolve()
    if out.parent != ROOT or args.pairs < 1:
        parser.error("Use a new folder name and at least one pair")
    if args.duration != "stress" and args.duration not in {str(n) for n in range(2, 15)}:
        parser.error("Use stress or 2-14 seconds to avoid crossing the end of the clip")
    out.mkdir()
    for filename in ["clips.json", "sources.json"]:
        shutil.copyfile(ROOT / filename, out / filename)
    counters = Counters()
    cases = [
        (1920, 1920, "gpu"),
        (3840, 3840, "gpu"),
        (7680, 1920, "gpu"),
        (7680, 7680, "gpu"),
        (1920, 1920, "sw"),
    ]
    if args.duration == "stress":
        cases = [(1920, 1920, "gpu"), (1920, 1920, "sw")]
    if args.check:
        cases = [(3840, 3840, "gpu")]
    for r in range(args.pairs):
        for i, case in enumerate(cases):
            variants = ["original", "current"]
            if (r + i) % 2:
                variants.reverse()
            for variant in variants:
                trial(out, r, variant, *case, args.duration, counters)
    check(pdh.PdhCloseQuery(counters.query))


if __name__ == "__main__":
    main()
