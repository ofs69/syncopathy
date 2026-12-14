"""Build both renderer variants into the same isolated Windows Flutter host."""

from pathlib import Path
import hashlib
import argparse
import json
import re
import shutil
import subprocess as sp

HERE = Path(__file__).resolve().parent
REPO = HERE.parents[1]
FORK = REPO.parent / "media-kit"
ROOT = REPO / "build/renderer-ab"
HOST = ROOT / "host"
BASE = "4e6e882cc0743dc4d557dc4baadfe619ee503d48"


def fixtures():
    clips = ROOT / "clips"
    clips.mkdir(parents=True, exist_ok=True)
    digests = {}
    for w in [1920, 3840, 7680]:
        h = w * 9 // 16
        path = clips / f"{w}.mp4"
        if not path.exists():
            sp.run(
                [
                    "ffmpeg",
                    "-hide_banner",
                    "-loglevel",
                    "error",
                    "-nostdin",
                    "-f",
                    "lavfi",
                    "-i",
                    f"testsrc2=size={w}x{h}:rate=60",
                    "-f",
                    "lavfi",
                    "-i",
                    "anullsrc=r=48000:cl=stereo",
                    "-t",
                    "18",
                    "-c:v",
                    "hevc_nvenc",
                    "-preset",
                    "p3",
                    "-tune",
                    "hq",
                    "-rc",
                    "constqp",
                    "-qp",
                    "25",
                    "-g",
                    "60",
                    "-pix_fmt",
                    "yuv420p",
                    "-c:a",
                    "aac",
                    "-movflags",
                    "+faststart",
                    "-n",
                    path,
                ],
                check=True,
            )
        metadata = json.loads(
            sp.check_output(
                [
                    "ffprobe",
                    "-v",
                    "error",
                    "-select_streams",
                    "v:0",
                    "-show_entries",
                    "stream=codec_name,width,height,avg_frame_rate,nb_frames",
                    "-of",
                    "json",
                    path,
                ]
            )
        )
        assert metadata["streams"] == [
            dict(codec_name="hevc", width=w, height=h, avg_frame_rate="60/1", nb_frames="1080")
        ], metadata
        with path.open("rb") as f:
            digests[path.name] = hashlib.file_digest(f, "sha256").hexdigest()
    (ROOT / "clips.json").write_text(json.dumps(digests, indent=2))


def build():
    ROOT.mkdir(parents=True, exist_ok=True)
    flutter = shutil.which("flutter")
    if not HOST.exists():
        sp.run(
            [
                flutter,
                "create",
                "--no-pub",
                "--platforms=windows",
                "--project-name",
                "renderer_ab",
                HOST,
            ],
            check=True,
        )
    assert "name: renderer_ab" in (HOST / "pubspec.yaml").read_text()
    packages = [
        "media_kit",
        "media_kit_video",
        "libs/universal/media_kit_libs_video",
        "libs/windows/media_kit_libs_windows_video",
        "libs/linux/media_kit_libs_linux",
        "libs/android/media_kit_libs_android_video",
        "libs/ios/media_kit_libs_ios_video",
        "libs/macos/media_kit_libs_macos_video",
    ]
    overrides = "dependency_overrides:\n" + "".join(
        f"  {Path(pkg).name}:\n    path: {(FORK / pkg).as_posix()}\n" for pkg in packages
    )
    (HOST / "pubspec.yaml").write_text(
        """name: renderer_ab
publish_to: none
environment:
  sdk: ^3.8.1
dependencies:
  flutter:
    sdk: flutter
  media_kit: any
  media_kit_video: any
  media_kit_libs_video: any
"""
        + overrides
    )
    sp.run([flutter, "pub", "get", "--offline"], cwd=HOST, check=True)
    shutil.copyfile(HERE / "player.dart.in", HOST / "lib/main.dart")
    runner = HOST / "windows/runner/flutter_window.cpp"
    runner.write_text(runner.read_text().replace("this->Show();", "// Offscreen benchmark."))
    assets = HOST / "build/windows/x64"
    assets.mkdir(parents=True, exist_ok=True)
    for archive in (REPO / "build/windows/x64").glob("*.7z"):
        if (archive.name == "ANGLE.7z" or archive.name.startswith("mpv-dev-")) and not (
            assets / archive.name
        ).exists():
            shutil.copyfile(archive, assets / archive.name)

    def git(*args):
        return sp.check_output(["git", "-C", FORK, *args])

    folder = "media_kit_video/windows"
    manifest = {"base": BASE, "working_head": git("rev-parse", "HEAD").decode().strip()}
    for variant in ["original", "current"]:
        dest = HOST / "windows" / variant
        manifest[variant] = {}
        for path in git("ls-files", folder).decode().splitlines():
            if not path.endswith((".cc", ".h")):
                continue
            data = (
                git("show", f"{BASE}:{path}")
                if variant == "original"
                else (FORK / path).read_bytes()
            )
            f = dest / Path(path).relative_to(folder)
            f.parent.mkdir(exist_ok=True, parents=True)
            data = data.replace(b"\r\n", b"\n")
            manifest[variant][path] = hashlib.sha256(data).hexdigest()
            f.write_bytes(data)
        shutil.copyfile(HERE / "timing.h", dest / "timing.h")
        src = dest / "video_output.cc"
        code = src.read_text().replace(
            '#include "video_output.h"', '#include "video_output.h"\n#include "timing.h"'
        )
        code = code.replace(
            "void VideoOutput::Render() {", "void VideoOutput::Render() {\n  probe::Timer timer{0};"
        )
        for index, name in enumerate(["GpuSurfaceTexture", "PixelBufferTexture"], 1):
            code, count = re.subn(
                r"(flutter::" + name + r"\([^{]+\{)", rf"\1 probe::Timer timer{{{index}}};", code
            )
            assert count == 1
        assert code.count("probe::Timer") == 3
        src.write_text(code)
    (ROOT / "sources.json").write_text(json.dumps(manifest, indent=2))
    cmake = HOST / "windows/CMakeLists.txt"
    setup = cmake.read_text().split("# Benchmark targets")[0]
    cmake.write_text(
        setup
        + """
# Benchmark targets
get_target_property(files media_kit_video_plugin SOURCES)
foreach(variant original current)
  set(src "")
  foreach(file IN LISTS files)
    if(file MATCHES "[.]cc$")
      get_filename_component(name "${file}" NAME)
      list(APPEND src "${CMAKE_CURRENT_SOURCE_DIR}/${variant}/${name}")
    endif()
  endforeach()
  if(variant STREQUAL "current")
    set_property(TARGET media_kit_video_plugin PROPERTY SOURCES "${src}")
  else()
    add_library(original SHARED ${src})
    foreach(prop INCLUDE_DIRECTORIES COMPILE_DEFINITIONS COMPILE_OPTIONS LINK_LIBRARIES COMPILE_FEATURES)
      get_target_property(value media_kit_video_plugin ${prop})
      set_property(TARGET original PROPERTY ${prop} "${value}")
    endforeach()
    add_dependencies(${BINARY_NAME} original)
  endif()
endforeach()
"""
    )
    sp.run([flutter, "build", "windows", "--release", "--no-pub"], cwd=HOST, check=True)
    for variant in ["original", "current"]:
        dst = ROOT / variant
        shutil.copytree(assets / "runner/Release", dst, dirs_exist_ok=True)
        if variant == "original":
            shutil.copyfile(assets / "Release/original.dll", dst / "media_kit_video_plugin.dll")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--fixtures-only", action="store_true")
    args = parser.parse_args()
    fixtures()
    if not args.fixtures_only:
        build()
