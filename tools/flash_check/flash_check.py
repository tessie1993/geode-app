#!/usr/bin/env python3
"""Looks for strong flashing (photosensitivity) in finished pictures, with EA IRIS.

  python3 tools/flash_check/flash_check.py recording.mp4 other.webm
  python3 tools/flash_check/flash_check.py --styles plasma,kifs      renders a clip of each first (glslcheck --clips)
  python3 tools/flash_check/flash_check.py --self-test               made-up clips with known answers

Prints pass, warning or fail per video with the times of what was found, and writes the same to report.txt in --out
beside each video's IRIS files. Exit code: 0 no fail, 1 a video failed (or the self-test did), 2 a video could not be
checked or the tool broke. IRIS certifies nothing, and a pass is no promise that a video is safe: README.md says what it
misses.
"""
import argparse
import csv
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import traceback
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent.parent
CACHE = Path(os.environ.get("FLASH_CHECK_CACHE")
             or Path(os.environ.get("XDG_CACHE_HOME") or Path.home() / ".cache") / "geode-flash-check").resolve()

VERDICTS = {"Pass": "PASS", "PassWithWarning": "WARNING", "Fail": "FAIL"}
# IRIS's per-frame flash results: 1 a warning, 2 too long at 2 to 3 flashes a second, 3 more than 3 flashes a second.
FLASH_LEVELS = {3: "FAIL, more than 3 in a second", 2: "FAIL, 2 to 3 a second for too long",
                1: "warning, 2 to 3 in a second"}
# Found stretches closer than this are one stretch in the report.
JOIN_SECONDS = 0.5

NOTE = """A flash time is when the second before it held too many flashes, so the flashing starts up to a second earlier.
IRIS certifies nothing. A pass does not mean a video is safe for people with photosensitive epilepsy."""


class CheckError(Exception):
    """The video could not be checked, which is not a verdict."""


def run(command, **kwargs):
    return subprocess.run([str(c) for c in command], check=True, **kwargs)


def build_iris():
    out = run(["bash", HERE / "build_iris.sh"], stdout=subprocess.PIPE, text=True).stdout
    return Path(out.strip()).resolve()


def probe(video):
    command = ["ffprobe", "-v", "error", "-select_streams", "v:0", "-count_packets", "-show_entries",
               "stream=nb_read_packets,avg_frame_rate,r_frame_rate", "-of", "json", video]
    try:
        streams = json.loads(run(command, stdout=subprocess.PIPE, text=True).stdout).get("streams", [])
    except subprocess.CalledProcessError as e:
        raise CheckError("ffprobe cannot read it") from e

    def rate(text):
        over, _, under = text.partition("/")
        return float(over) / float(under) if float(under or 1) else 0.0

    if not streams or not int(streams[0].get("nb_read_packets", 0)):
        raise CheckError("it has no video frames")
    s = streams[0]
    return int(s["nb_read_packets"]), rate(s["avg_frame_rate"]), rate(s["r_frame_rate"])


def analyse(iris, video, out):
    """Runs IRIS on one video. Its CSV and JSON land in `out`; the verdict and the frame rows come back."""
    if not video.is_file():
        raise CheckError("no such file")
    frames, average, nominal = probe(video)
    with tempfile.TemporaryDirectory(prefix="flash-check-") as work:
        work = Path(work)
        # A plain name: OpenCV reads a % in a path as a numbered picture series.
        source = work / f"video{video.suffix}"
        source.symlink_to(video.resolve())
        if average <= 0 or abs(average - nominal) > 0.01 * average:
            # IRIS counts frames, not time. A phone's recording has uneven frames, so give it even ones.
            source = work / "even.mp4"
            run(["ffmpeg", "-v", "error", "-i", video.resolve(), "-map", "0:v:0", "-vf", "fps=60", "-c:v", "libx264",
                 "-threads", "2", "-preset", "veryfast", "-crf", "8", "-pix_fmt", "yuv420p", source])
            frames, average, nominal = probe(source)
        shutil.copy(iris.parent / "appsettings.json", work)
        try:
            log = subprocess.run([str(iris), "-j", "1", "-v", source.name], cwd=work, stdout=subprocess.PIPE,
                                 stderr=subprocess.STDOUT, text=True, errors="replace", timeout=3600)
        except subprocess.TimeoutExpired as e:
            raise CheckError("IRIS did not finish within an hour") from e
        found = work / "Results" / source.name
        if log.returncode or not (found / "result.json").is_file():
            raise CheckError(f"IRIS ended with {log.returncode}: {log.stdout[-600:].strip()}")
        out.mkdir(parents=True, exist_ok=True)
        for name in ("result.json", "framedata.csv"):
            shutil.copy(found / name, out / name)
    # IRIS ends each CSV line with a NUL.
    rows = list(csv.DictReader((out / "framedata.csv").read_text().replace("\0", "").splitlines()))
    # It drops the last frame. Many more missing means it stopped early, and a pass would be of half a video.
    if len(rows) < frames * 0.95 - 2:
        raise CheckError(f"IRIS measured only {len(rows)} of {frames} frames")
    verdict = json.loads((out / "result.json").read_text())["OverallResult"]
    return VERDICTS[verdict], rows, round(average)


def stretches(rows, fps, wanted):
    """The [from, to] seconds of the frames `wanted` picks, near ones joined."""
    out = []
    for row in rows:
        if not wanted(row):
            continue
        t = (int(row["Frame"]) - 1) / fps
        if out and t - out[-1][1] <= JOIN_SECONDS:
            out[-1][1] = t
        else:
            out.append([t, t])
    return out


def times(spans):
    return ", ".join(f"{a:.1f}-{b:.1f} s" if b - a >= 0.1 else f"{a:.1f} s" for a, b in spans)


def describe(name, verdict, rows, fps):
    lines = [f"{verdict:8} {name}   {len(rows) / fps:.1f} s at {fps} fps"]
    for label, key in (("luminance flashes", "Luminance"), ("red flashes", "Red")):
        found = []
        for level, words in FLASH_LEVELS.items():
            spans = stretches(rows, fps, lambda r, level=level: int(r[f"{key}FrameResult"]) == level)
            if spans:
                found.append(f"{words}: {times(spans)}")
        # A flash is two transitions, there and back.
        most = max(int(r[f"{key}Transitions"]) for r in rows) / 2
        lines.append(f"         {label:18} {'; '.join(found) or 'ok'} (most in one second: {most:g})")
    spans = stretches(rows, fps, lambda r: int(r["PatternFrameResult"]) == 1)
    lines.append(f"         {'patterns':18} {'FAIL: ' + times(spans) if spans else 'none found'}")
    return "\n".join(lines)


def check(iris, videos, out):
    """Checks each video; returns the report's text and the verdict (or ERROR) of each."""
    report, verdicts = [], []
    for i, video in enumerate(videos):
        # Numbered: two videos from different folders may share a name.
        try:
            verdict, rows, fps = analyse(iris, video, out / f"{i + 1:02}_{video.stem}")
            report.append(describe(video.name, verdict, rows, fps))
        except (CheckError, subprocess.CalledProcessError) as e:
            verdict = "ERROR"
            report.append(f"{verdict:8} {video.name}   not checked: {e}")
        verdicts.append(verdict)
        print(report[-1], flush=True)
    return "\n".join(report), verdicts


def render_styles(ids, args, out):
    """A clip of each style driven by the sound engine's own reading of its 20 s test song."""
    song = CACHE / "song"
    song.mkdir(parents=True, exist_ok=True)
    writer, frames = song / "sound_rate_test", song / "sound_frames.tsv"
    run(["g++", "-std=c++20", "-O1", "-Icore", "core/tests/sound_rate_test.cpp",
         *sorted((ROOT / "core" / "sound").glob("*.cpp")), "core/output/FrameClock.cpp", "-o", writer], cwd=ROOT)
    run([writer, "--write", frames], stdout=subprocess.DEVNULL)
    clips = [out / "clips" / f"{style}.mp4" for style in ids]
    # An earlier run's clip must not stand in for one that does not draw now.
    for clip in clips:
        clip.unlink(missing_ok=True)
    command = ["node", ROOT / "tools" / "glslcheck" / "check.mjs", "--clips", out / "clips", "--size", args.size,
               "--height", args.height, "--fps", args.fps, "--from", args.start, "--seconds", args.seconds]
    for style in ids:
        command += ["--shader", style]
    # A style that did not draw has no clip, and check() reports that file as missing.
    subprocess.run([str(c) for c in command], env={**os.environ, "GEODE_SOUND_FRAMES": str(frames)}, check=False)
    return clips


# Made-up clips: name, brightness formula per channel (ffmpeg geq; N the frame at 30 fps), verdict, what must be found.
def white(formula):
    return (formula, formula, formula)


SELF_TEST = [
    ("steady_grey", white("96"), "PASS", []),
    ("slow_1_hz", white("255*lt(mod(N,30),15)"), "PASS", []),
    ("black_white_10_hz", white("255*lt(mod(N,3),2)"), "FAIL", ["LuminanceFlashFailure"]),
    ("red_10_hz", ("255*lt(mod(N,3),2)", "0", "0"), "FAIL", ["RedFlashFailure"]),
    ("still_stripes", white("255*lt(mod(Y*10/H,1),0.5)"), "FAIL", ["PatternFailure"]),
]


def self_test(iris, out):
    ok = True
    out.mkdir(parents=True, exist_ok=True)
    for name, (r, g, b), want, reasons in SELF_TEST:
        video = out / f"{name}.mp4"
        run(["ffmpeg", "-v", "error", "-y", "-f", "lavfi", "-i",
             f"color=black:s=270x480:r=30:d=5,format=rgb24,geq=r='{r}':g='{g}':b='{b}'",
             "-c:v", "libx264", "-threads", "2", "-crf", "8", "-pix_fmt", "yuv420p", video])
        _, (verdict,) = check(iris, [video], out / name)
        found = [] if verdict == "ERROR" else json.loads(
            next((out / name).glob("*/result.json")).read_text())["Results"]
        if verdict != want or not set(reasons) <= set(found):
            ok = False
            print(f"SELF-TEST FAILED: {name}: want {want} {reasons}, got {verdict} {found}")
    print("self-test passed" if ok else "self-test failed")
    return ok


def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("videos", nargs="*", type=Path)
    p.add_argument("--styles", default="", help="style ids to render and check, by comma or space (check.mjs --list)")
    p.add_argument("--self-test", action="store_true")
    p.add_argument("--out", type=Path, default=HERE / "out")
    p.add_argument("--size", type=int, default=270, help="a style clip's width")
    p.add_argument("--height", type=int, default=480)
    p.add_argument("--fps", type=int, default=30, help="60, or a whole division of it")
    p.add_argument("--from", type=float, default=9.5, dest="start", help="seconds into the test song")
    p.add_argument("--seconds", type=float, default=7)
    args = p.parse_args()
    styles = args.styles.replace(",", " ").split()
    if not (args.videos or styles or args.self_test):
        p.error("nothing to check: name a video, --styles or --self-test")
    for style in styles:
        if not re.fullmatch(r"[a-z0-9_]+", style):
            p.error(f"'{style}' is not a style id (node tools/glslcheck/check.mjs --list)")
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    iris = build_iris()
    if args.self_test and not self_test(iris, out / "self-test"):
        return 1
    videos = list(args.videos)
    if styles:
        videos += render_styles(styles, args, out)
    if not videos:
        return 0
    report, verdicts = check(iris, videos, out)
    print(f"\n{NOTE}")
    (out / "report.txt").write_text(f"{report}\n\n{NOTE}\n")
    return 2 if "ERROR" in verdicts else 1 if "FAIL" in verdicts else 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except Exception:
        # Python's own exit code for this is 1, which here means a video failed.
        traceback.print_exc()
        sys.exit(2)
