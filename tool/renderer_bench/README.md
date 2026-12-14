# Windows renderer comparison

This benchmark builds a small, hidden Flutter release player twice with the
same Dart code, engine and libmpv. Only the native video plugin DLL changes.
The baseline is the Windows renderer in the media-kit fork at `4e6e882c`.
The candidate uses the tracked C++ files on disk in the sibling
`../media-kit` checkout, including uncommitted changes. The scripts copy and
instrument the sources under `build/renderer-ab`. They never start Syncopathy.

## Run

Use Windows x64, Python 3.11+, Flutter Windows build tools, a populated pub
cache, and FFmpeg with ffprobe and HEVC NVENC for the synthetic fixtures.
The test assumes the player uses DXGI adapter 0 and that Windows exposes GPU
performance counters. Run from the Syncopathy root without Python's `-O` flag,
which would disable the validation assertions.

```powershell
python tool/renderer_bench/prepare.py
python tool/renderer_bench/run.py playback 6 4
python tool/renderer_bench/summarize.py playback 4
python tool/renderer_bench/run.py lifecycle stress 2
```

Choose new result folder names when repeating a test. Keep other system load
as consistent as possible and run the suites sequentially. The baseline and
candidate alternate order in successive pairs. The playback command above
takes about six minutes on a desktop with an RTX 4090.

## What the tests cover

- Playback uses generated 18-second 60 fps HEVC test patterns with silent
  audio. Each fresh process starts with a 1×1 texture, opens paused, resizes
  to the requested dimensions, then warms up for two seconds. The second
  argument to `run.py` selects 2–14 seconds of measurement or `stress`.
- GPU cases use `libmpv` with `auto-safe` decoding at full 1080p, 4K and 8K.
  A fourth case renders 8K into a 1080p texture. Software mode forces both
  decoding and rendering to software at 1080p. The Flutter window stays the
  same size for every texture.
- Each stress process seeks four times while paused, performs 20 paused
  and 20 playing resizes, switches between 1080p and 4K four times, then
  disposes the player. It checks positions, dimensions, texture callbacks,
  and native destruction. Texture IDs must stay stable except for the baseline
  software renderer, which re-registers on resize.
- The player disables mpv configuration and scripts. No connected hardware,
  user media, personal library or saved preferences are involved.

## Read the results

See `build/renderer-ab/playback/comparison.md`, `summary.csv` and `trials.csv`.
The raw JSONL files contain mpv snapshots, CPU time, memory samples, and
events as [kind, start ms, duration ms]. Kind 0 measures the render worker,
1 measures GPU acquisitions, and 2 measures software acquisitions. The
instrumentation adds the same small timing overhead to both DLLs.

Use DXGI local memory for VRAM comparisons. The raw Windows GPU counter
files also contain dedicated memory readings as a diagnostic. In testing,
that counter grew beyond card capacity while DXGI, Windows local usage,
and NVIDIA device memory stayed flat.

The harness measures callbacks and mpv drops. It cannot verify scanout,
display latency, pixel correctness, long-term memory behavior or device
loss. Treat utilization as sensitive to GPU clocks and other running work.
