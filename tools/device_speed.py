#!/usr/bin/env python3
"""Runs the shrunk (R8) APK on a connected device and measures it the way a user would meet it.

Usage: python3 tools/device_speed.py <apk> <out dir>

What it does, on a fresh install: first run, every main tab with a scroll, a song from the library,
cold starts, then the same screens rebuilt over and over with the memory read after a forced GC, and
a random-input soak. It writes report.md / report.json, screenshots and the logcat, and exits 1 when
the app crashed, froze (ANR) in anything but the emulator's software GPU, or kept activities alive after they were destroyed.

What the numbers mean: on an emulator the GPU is software, so whole-frame times say nothing about a
phone. "UI thread" is only the main thread's own share of a frame (input to sync), which is the
app's own work; compare it between builds, not with a phone. On a real phone every number counts.
Needs `adb root` (a google_apis emulator) for the forced GC; without it memory is reported unforced.
"""
import json
import math
import pathlib
import re
import statistics
import struct
import subprocess
import sys
import time
import wave

PKG = "com.beatrealms3d.app.debug"
ACTIVITY = f"{PKG}/dev.geode.ui.GeodeGameActivity"
TABS = ["Player", "Library", "Looks", "Studio"]
SCREENS = [*TABS, "Sound"]  # Sound is a page of the Player.
SONG = "DeviceSpeedSong"
COLD_STARTS = 7
REBUILDS = 60
MONKEY_EVENTS = 4000
FREEZE_MS = 4000  # Android calls 5 s without an answer a freeze; the touch can arrive after the frame began.
DUMP_LATE_MS = 1000  # How long after a frame's end a trace is still about that frame.


def adb(*args, timeout=60, binary=False):
    try:
        r = subprocess.run(["adb", *args], capture_output=True, timeout=timeout)
    except subprocess.TimeoutExpired:
        return b"" if binary else ""
    return r.stdout if binary else (r.stdout + r.stderr).decode("utf-8", "replace")


def sh(cmd, timeout=60):
    return adb("shell", cmd, timeout=timeout)


def pid():
    got = sh(f"pidof {PKG}").split()
    return got[0] if got and got[0].isdigit() else None


def nodes():
    """Every element on screen; the visuals never go idle, so it must not wait for idle."""
    try:
        r = subprocess.run(["android", "layout", "--flat", "--no-idle"], capture_output=True, timeout=60)
        out = r.stdout.decode("utf-8", "replace")
        data = json.loads(out[min(i for i in (out.find("["), out.find("{")) if i >= 0):])
    except (subprocess.TimeoutExpired, ValueError):
        return []
    found = []

    def walk(item):
        if isinstance(item, list):
            for child in item:
                walk(child)
        elif isinstance(item, dict):
            if "center" in item:
                found.append(item)
            for value in item.values():
                if isinstance(value, (list, dict)):
                    walk(value)

    walk(data)
    return found


def tap(label, tries=6):
    """Taps the lowest element named [label]: the tab bar is at the bottom, headings are above it."""
    for _ in range(tries):
        hits = []
        for n in nodes():
            if label in (n.get("text"), n.get("content-desc")) and not n.get("off-screen"):
                xy = [int(v) for v in re.findall(r"-?\d+", str(n["center"]))]
                if len(xy) == 2:
                    hits.append(xy)
        if hits:
            x, y = max(hits, key=lambda p: p[1])
            sh(f"input tap {x} {y}")
            return True
        time.sleep(2)
    return False


def clear_the_way():
    """Answers what a freeze leaves on screen: Android's own "Wait" question, and the app's report of it next start."""
    for label in ("Wait", "Dismiss"):
        tap(label, 1)


def open_tab(tab):
    """A tap can put the visual on the whole screen, which hides the tab bar: Back brings the bar back."""
    if tab == "Sound":
        return open_tab("Player") and tap(tab, 3)
    for _ in range(4):
        clear_the_way()
        if tap(tab, 2):
            return True
        sh("input keyevent BACK")
        time.sleep(4)
        if pid() is None or PKG not in sh("dumpsys activity activities | grep -m1 topResumedActivity"):
            sh(f"am start -W -n {ACTIVITY}", timeout=120)
            time.sleep(4)
    return False


def pick_saver():
    """Settings, Performance, Saver, as a user picks it: the mode the journeys use on an emulator too.

    Until it is picked the visual draws at full cost, which on a software GPU can freeze the app long enough for
    Android's "isn't responding" question to cover the page, so each go answers that first and carries on.
    """
    picked = False
    for _ in range(5):
        clear_the_way()
        if tap("Settings", 1) or (tap("More", 2) and tap("Settings", 3)):
            time.sleep(2)
        for _ in range(6):
            clear_the_way()
            if tap("Performance", 1):
                break
            swipe(0.76, 0.43, 400)
            time.sleep(1)
        time.sleep(2)
        clear_the_way()
        picked = tap("Saver", 3)
        if picked:
            break
    time.sleep(1)
    for _ in range(4):
        if any("Library" in (n.get("text"), n.get("content-desc")) for n in nodes()) and tap("Library", 1):
            break
        sh("input keyevent BACK")
        time.sleep(1.5)
    return picked


# The main thread asleep, waiting for its next message: whatever held it was over before Android took the stack.
IDLE = re.compile(r"nativePollOnce")

# The main thread handing a frame to Android's drawing thread and waiting for the GPU to take it.
GPU_WAIT = re.compile(r"HardwareRenderer\.n(?:SyncAndDrawFrame|Pause|SetStopped|SetSurface|Destroy)")


# Android's own code. After R8 the app's classes have other names, so the app is whatever is not on this list.
ANDROID = re.compile(r"at (?:android|com\.android|java|javax|jdk|libcore|dalvik|sun)\.")


def why(stack):
    """gpu, over, android (its own code only, such as a call into a busy system), or app."""
    text = "\n".join(stack)
    if GPU_WAIT.search(text):
        return "gpu"
    calls = [line for line in stack if line.startswith("at ")]
    # Opening a window always asks Android's window manager and waits for its answer.
    if any("android.view.IWindowSession$Stub$Proxy" in line for line in calls[:3]):
        return "android"
    if not calls or "libgeode.so" in text or not all(ANDROID.match(line) for line in calls):
        return "app"
    return "over" if IDLE.search(text) else "android"


def slow_draw_before(log, dumped_ms):
    """Whether a frame that took the GPU seconds ended just before the trace, taken at uptime [dumped_ms].

    Android takes the trace after the freeze is noticed. When the frame has ended by then, the main thread is at work
    on the touches that waited, and its stack says nothing of the freeze; the frame's own times do.
    """
    for line in log.splitlines():
        if "Davey!" not in line:
            continue
        t = {key: int(ns) / 1e6 for key, ns in re.findall(r"(\w+)=(\d+)", line)}
        if not {"IssueDrawCommandsStart", "SwapBuffers", "FrameCompleted"} <= t.keys():
            continue
        drew = t["SwapBuffers"] - t["IssueDrawCommandsStart"]
        if drew >= FREEZE_MS and 0 <= dumped_ms - t["FrameCompleted"] <= DUMP_LATE_MS:
            return True
    return False


def main_stacks(out):
    """The main thread's stack in every freeze trace Android wrote for the app, and what it was doing."""
    adb("pull", "/data/anr", str(out), timeout=120)
    log = (out / "logcat.txt").read_text("utf-8", "replace")
    stacks = []
    for path in sorted((out / "anr").glob("*")):
        for dump in re.split(r"(?m)^----- pid ", path.read_text("utf-8", "replace"))[1:]:
            if f"Cmd line: {PKG}" not in dump:
                continue
            main_thread = re.search(r'(?ms)^"main" .*?(?=^\s*$)', dump)
            stack = [line.strip() for line in main_thread.group(0).splitlines()] if main_thread else []
            reason = why(stack)
            at = re.search(r"dumping pid: \d+ at (\d+)", path.read_text("utf-8", "replace"))
            if reason == "app" and at and slow_draw_before(log, int(at.group(1))):
                reason = "gpu"
            stacks.append({"file": path.name, "why": reason, "main": stack[:60]})
    return stacks


def shot(out, name):
    (out / f"{name}.png").write_bytes(adb("exec-out", "screencap", "-p", binary=True))


def swipe(start, end, ms=250):
    """Up or down the middle of the screen, between two shares of its height."""
    w, h = map(int, re.findall(r"(\d+)x(\d+)", sh("wm size"))[-1])
    sh(f"input swipe {w // 2} {int(h * start)} {w // 2} {int(h * end)} {ms}")


def quarter_screen():
    """Half the pixels each way at half the density: the same screens and layout, a quarter of the drawing."""
    w, h = map(int, re.findall(r"(\d+)x(\d+)", sh("wm size"))[-1])
    dpi = int(re.findall(r"(\d+)", sh("wm density"))[-1])
    sh(f"wm size {w // 2}x{h // 2}")
    sh(f"wm density {dpi // 2}")


def percentile(values, p):
    values = sorted(values)
    return values[min(len(values) - 1, math.ceil(p / 100 * len(values)) - 1)] if values else None


def frames():
    """Main-thread milliseconds of each recent frame, and the whole-frame janky share."""
    text = sh(f"dumpsys gfxinfo {PKG} framestats")
    ui, head = [], None
    for line in text.splitlines():
        cells = line.strip().rstrip(",").split(",")
        if "HandleInputStart" in cells and "SyncQueued" in cells:
            head = cells
        elif head and len(cells) == len(head) and cells[0].isdigit():
            row = dict(zip(head, map(int, cells)))
            if row["Flags"] == 0 and row["SyncQueued"] > row["HandleInputStart"] > 0:
                ui.append((row["SyncQueued"] - row["HandleInputStart"]) / 1e6)
    total = re.search(r"Total frames rendered: (\d+)", text)
    janky = re.search(r"Janky frames: \d+ \(([\d.]+)%\)", text)
    return {
        "frames": int(total.group(1)) if total else 0,
        "wholeFrameJankyPct": float(janky.group(1)) if janky else None,
        "sampled": len(ui),
        "uiP50": percentile(ui, 50),
        "uiP90": percentile(ui, 90),
        "uiP99": percentile(ui, 99),
        "uiOver8ms": sum(v > 8.3 for v in ui),
    }


def memory(rooted):
    p = pid()
    if p and rooted:
        for _ in range(3):
            sh(f"kill -10 {p}")  # SIGUSR1: ART runs a full GC
            time.sleep(1.5)
    text = sh(f"dumpsys meminfo {PKG}", timeout=90)

    def num(pattern):
        m = re.search(pattern, text)
        return int(m.group(1)) if m else None

    threads = sh(f"ls /proc/{p}/task | wc -l").strip() if p else ""
    fds = sh(f"ls /proc/{p}/fd | wc -l").strip() if p and rooted else ""
    return {
        "pssKb": num(r"TOTAL PSS:\s+(\d+)"),
        "javaKb": num(r"Java Heap:\s+(\d+)"),
        "nativeKb": num(r"Native Heap:\s+(\d+)"),
        # What native code holds now (dumpsys: PSS, two private, swap, RSS, heap size, then this); "nativeKb" also
        # counts freed memory the allocator keeps.
        "nativeAllocKb": num(r"Native Heap(?:\s+\d+){6}\s+(\d+)"),
        "graphicsKb": num(r"Graphics:\s+(\d+)"),
        "activities": num(r"Activities:\s+(\d+)"),
        "viewRoots": num(r"ViewRootImpl:\s+(\d+)"),
        "views": num(r"\bViews:\s+(\d+)"),
        "threads": int(threads) if threads.isdigit() else None,
        "fds": int(fds) if fds.isdigit() else None,
    }


# Samples every native allocation of the app, about one in 64 KB, and keeps what is still held and who asked for it.
# The emulator's own graphics driver keeps a 4.5 MB buffer for each thread that ever used the GPU, so native memory climbs
# in steps of that size as more worker threads decode a style's picture, and levels off. A phone's driver has no such
# buffer; a leak of the app's would show here under libgeode.so or its own Java frames.
HEAP_PROFILE = f"""
buffers {{ size_kb: 65536 }}
data_sources {{ config {{ name: "android.heapprofd" heapprofd_config {{
  sampling_interval_bytes: 65536 process_cmdline: "{PKG}" shmem_size_bytes: 8388608 block_client: true
}} }} }}
"""
HEAP_TRACE = "/data/misc/perfetto-traces/native-heap.pftrace"


def start_heap_profile():
    """Android's own native heap profiler, as a process id. Only an emulator's rooted Android profiles a release app."""
    got = subprocess.run(
        ["adb", "shell", f"perfetto --txt -c - -o {HEAP_TRACE} --background"],
        input=HEAP_PROFILE, capture_output=True, text=True, timeout=60,
    )
    ids = re.findall(r"(?m)^(\d+)\s*$", got.stdout)
    return ids[-1] if ids else None


def stop_heap_profile(profiler, out):
    sh(f"kill -TERM {profiler}")
    for _ in range(30):
        time.sleep(2)
        if not sh(f"ls -d /proc/{profiler} 2>/dev/null").strip():
            break
    adb("pull", HEAP_TRACE, str(out / "native-heap.pftrace"), timeout=120)


def footprint():
    """Anonymous RSS plus swap in MB, and bitmap MB: what Play's memory limits count (Android vitals)."""
    p = pid()
    status = sh(f"cat /proc/{p}/status") if p else ""
    kb = sum(int(v) for v in re.findall(r"(?:RssAnon|VmSwap):\s+(\d+)", status))
    info = sh(f"dumpsys meminfo {PKG}", timeout=90)
    bitmaps = re.search(r"Bitmap[^\n]*?\s(\d+)\s+(\d+)", info)
    return {"anonPlusSwapMb": round(kb / 1024, 1), "bitmapLine": bitmaps.group(0).strip() if bitmaps else None}


def write_song(path):
    """Forty seconds of kick, bass and chords, so the visuals have something to answer."""
    rate = 22050
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(rate)
        data = bytearray()
        for i in range(rate * 40):
            t = i / rate
            beat = t % 0.5
            kick = math.sin(2 * math.pi * (50 + 90 * math.exp(-beat * 30)) * beat) * math.exp(-beat * 9)
            chord = sum(math.sin(2 * math.pi * f * t) for f in (220, 277.2, 329.6)) / 3
            data += struct.pack("<h", int(32767 * max(-1, min(1, 0.6 * kick + 0.25 * chord))))
        w.writeframes(bytes(data))


def main():
    apk, out = sys.argv[1], pathlib.Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    report, notes = {}, []
    rooted = "cannot run as root" not in adb("root")
    adb("wait-for-device", timeout=60)
    time.sleep(3)
    report["device"] = {k: sh(f"getprop {k}").strip() for k in ("ro.product.model", "ro.build.version.sdk", "ro.product.cpu.abi")}

    # The emulator draws on the processor: at full size one frame of a visual took 2 to 5 seconds and the run spent its
    # time frozen instead of testing the app.
    emulator = "sdk" in report["device"]["ro.product.model"]
    if emulator:
        quarter_screen()

    log = open(out / "logcat.txt", "wb")
    adb("logcat", "-G", "16M")
    logcat = subprocess.Popen(["adb", "logcat", "-b", "main,system,crash,events", "-v", "threadtime"], stdout=log)

    adb("uninstall", PKG)
    installed = adb("install", "-g", apk, timeout=300)
    if "Success" not in installed:
        print(installed)
        return 1
    write_song(out / "song.wav")
    adb("push", str(out / "song.wav"), f"/sdcard/Music/{SONG}.wav")
    (out / "song.wav").unlink()
    sh("content call --uri content://media --method scan_volume --arg external_primary")

    # First run, as a new user meets it.
    first = sh(f"am start -W -n {ACTIVITY}", timeout=120)
    report["firstStartMs"] = next((int(v) for v in re.findall(r"TotalTime: (\d+)", first)), None)
    time.sleep(6)
    shot(out, "01-first-run")
    if not tap("I understand", 10):
        notes.append("first run: no 'I understand' button found")
    time.sleep(3)
    if not tap("Skip tour", 5):
        notes.append("first run: no 'Skip tour' button found")
    time.sleep(2)
    tap("OK", 2)
    time.sleep(2)

    if not pick_saver():
        notes.append("could not pick Saver in Settings, Performance")
    shot(out, "02-saver")

    # The four tabs and Sound, each scrolled, then again while a song plays.
    def walk(stage):
        for tab in SCREENS:
            if not open_tab(tab):
                notes.append(f"{stage}: tab {tab} not found")
                continue
            time.sleep(3)
            sh(f"dumpsys gfxinfo {PKG} reset")
            for _ in range(3):
                swipe(0.7, 0.33)
                swipe(0.33, 0.7)
            time.sleep(1)
            report.setdefault("screens", {})[f"{stage}/{tab}"] = frames()
            shot(out, f"{stage}-{tab.lower()}")

    walk("quiet")
    open_tab("Library")
    time.sleep(2)
    played = tap(SONG)
    time.sleep(4)
    session = sh("dumpsys media_session")
    report["songPlays"] = bool(played and re.search(r"state=(PLAYING|3)\b|state=PlaybackState \{state=(PLAYING\()?3", session))
    if not played:
        notes.append("the test song did not show in Library")
    walk("playing")
    p = pid()
    if p:
        report["threadsWhilePlaying"] = sh(f"top -H -b -d 5 -n 2 -p {p} -o TID,%CPU,NAME", timeout=60).splitlines()[-25:]

    # Play's limits differ by state: on screen, playing behind another app, and paused behind it.
    # Play is the media key, so this holds whatever screen the walk ended on.
    report["footprint"] = {"onScreen": footprint()}
    sh("input keyevent HOME")
    time.sleep(10)
    report["footprint"]["playingInBackground"] = footprint()
    sh("input keyevent MEDIA_PAUSE")
    time.sleep(20)
    report["footprint"]["pausedInBackground"] = footprint()

    # A headset's play key with the app gone: nothing can play during a call, nor once the saved song is
    # deleted, and Android kills an app that then never brings its player to the foreground.
    def play_key_with_app_gone(name):
        sh(f"kill -9 {pid()}" if rooted else f"am kill {PKG}")
        time.sleep(2)
        gone = pid() is None
        sh("input keyevent MEDIA_PLAY")
        time.sleep(3)
        came = pid() is not None
        time.sleep(15)
        report.setdefault("playKey", {})[name] = {"appWasGone": gone, "appCameBack": came, "aliveAfter": pid() is not None}

    adb("emu", "gsm", "call", "5551234")
    time.sleep(4)
    sh("input keyevent CALL")
    time.sleep(3)
    play_key_with_app_gone("duringACall")
    adb("emu", "gsm", "cancel", "5551234")
    time.sleep(3)
    sh(f"rm /sdcard/Music/{SONG}.wav")
    play_key_with_app_gone("songDeleted")

    # Cold starts: the process is gone each time.
    starts = []
    sh(f"cmd package compile -m speed-profile -f {PKG}", timeout=180)
    for _ in range(COLD_STARTS):
        sh(f"am force-stop {PKG}")
        time.sleep(3)
        got = re.findall(r"TotalTime: (\d+)", sh(f"am start -W -n {ACTIVITY}", timeout=120))
        starts += [int(v) for v in got]
        time.sleep(4)
    report["coldStartMs"] = {"all": starts, "median": statistics.median(starts) if starts else None}

    # Rebuild the activity again and again: with this on, Home destroys it and coming back makes a new one.
    sh("settings put global always_finish_activities 1")
    memories, profiler = [], None
    for i in range(REBUILDS + 1):
        if i % 12 == 0:
            memories.append({"rebuilds": i, **memory(rooted)})
        if i == 0 and rooted:
            profiler = start_heap_profile()
            if not profiler:
                notes.append("the native heap profiler did not start")
        sh("input keyevent HOME")
        time.sleep(1.5)
        sh(f"am start -W -n {ACTIVITY}", timeout=60)
        time.sleep(2)
        open_tab(SCREENS[i % len(SCREENS)])
    sh("settings put global always_finish_activities 0")
    report["memory"] = memories
    if profiler:
        stop_heap_profile(profiler, out)

    # Turning the phone keeps one activity; the surfaces are remade.
    sh("settings put system accelerometer_rotation 0")
    before = memory(rooted)
    for i in range(12):
        sh(f"settings put system user_rotation {(i + 1) % 2}")
        time.sleep(1.5)
    report["rotation"] = {"before": before, "after": memory(rooted)}
    shot(out, "after-rotations")

    # Without --ignore-crashes a crash in any app ends it, Google's launcher included. The app's own are in the log.
    monkey = sh(
        f"monkey -p {PKG} -s 42 --pct-syskeys 0 --pct-anyevent 0 --throttle 60 --ignore-timeouts --ignore-crashes --kill-process-after-error -v {MONKEY_EVENTS}",
        timeout=1200,
    )
    (out / "monkey.txt").write_text(monkey)
    done = re.search(r"Events injected: (\d+)", monkey)
    report["monkeyEvents"] = int(done.group(1)) if done else 0
    shot(out, "after-monkey")
    sh("input keyevent HOME")
    time.sleep(3)
    logcat.terminate()
    log.close()

    text = (out / "logcat.txt").read_text("utf-8", "replace").splitlines()

    def lines(pattern):
        return [line for line in text if re.search(pattern, line)]

    report["anrStacks"] = main_stacks(out)
    crash = lines(rf"AndroidRuntime: Process: {re.escape(PKG)}|am_crash.*{re.escape(PKG)}|>>> {re.escape(PKG)} <<<|Fatal signal .*app\.debug\)")
    anr = lines(rf"ANR in {re.escape(PKG)}|am_anr.*{re.escape(PKG)}")
    report["crashes"], report["anrs"] = crash[:20], anr[:20]
    others = {line.split("Process: ")[1] for line in lines("AndroidRuntime: Process: ") if PKG not in line}
    if others:
        notes.append(f"other apps crashed: {'; '.join(sorted(others))}")
    report["skippedFrames"] = [line.split("Skipped ")[1] for line in lines(r"Choreographer: Skipped ")][:40]
    report["unclosed"] = lines(r"never released|A resource failed to call")[:20]
    report["jankTally"] = [line.split("GeodeJank")[1] for line in lines("GeodeJank")][-12:]
    report["slowLocks"] = lines(r"Long monitor contention")[:20]
    report["notes"] = notes

    last = memories[-1] if memories else {}
    problems = []
    if crash:
        problems.append(f"{len(crash)} crash lines")
    # On an emulator the GPU is software and one frame can take seconds, so a main thread that only waits for it is
    # the emulator. On a phone it is a fault like any other, and so is any other freeze, or one with no stack to show why.
    kinds = [s["why"] for s in report["anrStacks"]]
    seen = f"{kinds.count('gpu')} waiting for the GPU, {kinds.count('over')} over before Android looked, "
    seen += f"{kinds.count('android')} in Android's own code, {kinds.count('app')} in the app"
    if anr and not (emulator and "gpu" in kinds and "app" not in kinds):
        problems.append(f"{len(anr)} ANR lines; stacks: {seen}")
    elif anr:
        notes.append(f"freezes on the emulator's software GPU: {seen}")
    if (last.get("activities") or 0) > 2:
        problems.append(f"{last['activities']} activities alive after {REBUILDS} rebuilds")
    if report["monkeyEvents"] < MONKEY_EVENTS:
        problems.append(f"random input stopped at {report['monkeyEvents']} of {MONKEY_EVENTS}")
    if not report["songPlays"]:
        problems.append("the test song did not play")
    report["problems"] = problems
    (out / "report.json").write_text(json.dumps(report, indent=2))
    print(json.dumps(report, indent=2))
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
