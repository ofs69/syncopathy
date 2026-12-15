"""Chromium playback regression test. Run from the repository root.

Requires FFmpeg, Python Playwright and its Chromium browser.
flutter build web --release --no-wasm-dry-run --no-web-resources-cdn --base-href /syncopathy-web/
python tool/web_playback_test.py
"""

import json
import subprocess
from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
from tempfile import TemporaryDirectory
from threading import Thread

from playwright.sync_api import expect, sync_playwright


class Preview(SimpleHTTPRequestHandler):
    def do_GET(self):
        prefix = "/syncopathy-web/"
        if not self.path.startswith(prefix):
            return self.send_error(404)
        self.path = "/" + self.path[len(prefix):]
        super().do_GET()

    def log_message(self, *args):
        pass


def fixture(directory, name, width, start):
    video = directory / f"{name}.webm"
    script = directory / f"{name}.funscript"
    subprocess.run([
        "ffmpeg", "-loglevel", "error", "-f", "lavfi", "-i",
        f"testsrc2=size={width}x240:rate=15:duration=12", "-c:v", "libvpx",
        "-deadline", "realtime", str(video),
    ], check=True)
    actions = [{"at": t, "pos": 20 if t % 1000 else 80}
               for t in range(start * 1000, 12000, 500)]
    script.write_text(json.dumps({"actions": actions}))
    return video, script


def exercise(page, url, directory):
    a, sa = fixture(directory, "A", 480, 2)
    b, sb = fixture(directory, "B space #", 320, 6)
    broken = directory / "broken.webm"
    broken.write_bytes(b"invalid video")
    errors = []
    page.on("pageerror", lambda error: errors.append(str(error)))
    page.route("**/*", lambda route: route.continue_()
               if route.request.url.startswith(url) else route.abort())
    page.add_init_script("""
      Object.defineProperty(window, 'localStorage', {
        get() { throw new DOMException('Storage blocked', 'SecurityError') }
      });
      Object.defineProperty(navigator, 'bluetooth', {value: undefined});
    """)
    page.goto(url)
    page.locator("canvas").first.wait_for(state="attached")
    # The welcome action has keyboard focus. Exercise it and the same
    # Open files shortcut a user can trigger without locating canvas buttons.
    page.wait_for_timeout(800)
    page.keyboard.press("Enter")
    page.wait_for_timeout(500)
    page.evaluate("""() => {
      const create = URL.createObjectURL, revoke = URL.revokeObjectURL;
      window.live = new Set();
      URL.createObjectURL = file => {
        const url = create.call(URL, file);
        live.add(url);
        return url;
      };
      URL.revokeObjectURL = url => { live.delete(url); revoke.call(URL, url) };
    }""")

    # Keep interception enabled between swaps. Toggling it for each
    # expect_file_chooser can race the next shortcut in Chromium.
    def check_chooser(chooser):
        assert chooser.is_multiple(), "Media and scripts must be selectable together"

    page.on("filechooser", check_chooser)

    def pick(*files):
        with page.expect_file_chooser(timeout=5000) as picker:
            page.keyboard.press("Control+o")
        picker.value.set_files(list(files))

    def check(width, start, playing):
        video = page.locator("video")
        expect(video).to_have_js_property("videoWidth", width)
        page.wait_for_function("""([v, width, start, playing]) =>
          v.isConnected && v.videoWidth === width && v.readyState >= 2 &&
          v.paused !== playing && v.currentTime >= start && live.size === 1
        """, arg=[video.element_handle(), width, start, playing], timeout=5000)
        before = video.evaluate("v => v.currentTime")
        page.wait_for_timeout(350)
        after = video.evaluate("v => v.currentTime")
        assert start <= before < start + 2, (width, before)
        assert after > before if playing else after == before, (before, after)

    pick(a, sa)
    check(480, 2, False)
    page.keyboard.press("Space")
    check(480, 2, True)
    for _ in range(3):
        pick(sb, b)
        check(320, 6, True)
        pick(a, sa)
        check(480, 2, True)
    pick(broken, sb)
    page.wait_for_function("live.size === 0", timeout=5000)
    pick(b, sb)
    check(320, 6, False)
    assert not errors, errors
    print("Passed storage denial, six live swaps, script seeks and decoder recovery.")


if __name__ == "__main__":
    def serve(*args):
        return Preview(*args, directory="build/web")

    with TemporaryDirectory() as temp, sync_playwright() as pw, ThreadingHTTPServer(
        ("127.0.0.1", 0), serve
    ) as server:
        Thread(target=server.serve_forever, daemon=True).start()
        browser = pw.chromium.launch()
        try:
            exercise(
                browser.new_page(viewport={"width": 1280, "height": 800}),
                f"http://127.0.0.1:{server.server_port}/syncopathy-web/",
                Path(temp),
            )
        finally:
            browser.close()
            server.shutdown()
