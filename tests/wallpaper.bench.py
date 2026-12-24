#!/usr/bin/env python3
"""Tests and measures the live wallpaper against the real shell.

    tests/wallpaper.bench.py              behaviour checks, then the comparison
    tests/wallpaper.bench.py check        behaviour checks only
    tests/wallpaper.bench.py perf         comparison only
    tests/wallpaper.bench.py perf -n 5 --mode 3840x2160@60 --video my.mp4

Compares the working tree (`native`, video drawn by the shell) with the last
commit that used mpvpaper (`before`). Each runs alone, in a nested Hyprland
with its own $HOME, /tmp, D-Bus and process tree, on the real GPU; the running
session and its files are never touched. Leave the desktop idle meanwhile: on
NVIDIA the GPU figures cover the whole card.

Needs: bwrap hyprland kwin (kwin_wayland, for its virtual display) grim ffmpeg
jq kitty; for the comparison also mpvpaper socat.
"""
import argparse, collections, glob, json, os, re, shutil, statistics, subprocess, sys, tempfile, time
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
BASE = "df5e83b"  # The last commit whose live wallpaper is mpvpaper
SHELL = "quickshell/custard"
RUN = f"/run/user/{os.getuid()}"
HOME = Path.home()

# --- Instrumentation, added to the sandboxed copies only ---

SHELL_PROBE = """
    Timer {
        id: benchGap
        property double last: 0
        property double worst: 0
        interval: 2; repeat: true; running: true
        onTriggered: { const now = Date.now(); if (last > 0) worst = Math.max(worst, now - last); last = now; }
    }
    IpcHandler {
        target: "bench"
        function gap(): string { const worst = benchGap.worst; benchGap.worst = 0; return "" + worst; }
        function preview(path: string): void { Wallpapers.startPreview(path); }
        function endPreview(): void { Wallpapers.stopPreview(); }
        function state(): string {
            return JSON.stringify({ preview: Wallpapers.previewPath, confirmed: Wallpapers.confirmedPath,
                saved: Config.options.background.wallpaperPath, still: Config.options.background.thumbnailPath,
                accent: "" + Appearance.m3colors.m3primary });
        }
    }
}
"""
STACK_PROBE = """
    onAnimatingChanged: if (animating) console.log("BENCH reveal", root.front.path, root.back.path)
    onFrontChanged: console.log("BENCH shown", root.front.path)
"""
VIDEO_PROBE = """
    property int benchFrames: 0
    Connections { target: output.videoSink; function onVideoFrameChanged() { root.benchFrames++ } }
    Timer {
        interval: 1000; repeat: true; running: true
        onTriggered: { console.log("BENCH frames", root.benchFrames); root.benchFrames = 0; }
    }
}
"""


def append_to_root(path, code):
    text = path.read_text().rstrip()
    assert text.endswith("}")
    path.write_text(text[:-1] + code)


# --- Outside the sandbox ---

def make_media(directory, video):
    def ffmpeg(*args):
        subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", *args], check=True)

    def clip(name, size, rate, seconds, bitrate):
        ffmpeg("-f", "lavfi", "-i", f"testsrc2=s={size}:r={rate}:d={seconds}", "-c:v", "libx264",
               "-preset", "veryfast", "-b:v", bitrate, "-pix_fmt", "yuv420p", directory / name)

    clip("1440p30.mp4", "2560x1440", 30, 10, "12M")
    clip("2160p60.mp4", "3840x2160", 60, 8, "25M")
    # The first two frames, so also the still, are blue; only playback is green.
    ffmpeg("-f", "lavfi", "-i", "color=blue:s=2560x1440:r=30:d=0.066", "-f", "lavfi", "-i",
           "color=lime:s=2560x1440:r=30:d=20", "-filter_complex", "[0][1]concat", "-c:v", "libx264",
           "-preset", "veryfast", "-pix_fmt", "yuv420p", directory / "start.mp4")
    for name in ("red", "yellow", "gray", "pair-dark", "pair-light"):
        color = {"pair-dark": "purple", "pair-light": "pink"}.get(name, name)
        ffmpeg("-f", "lavfi", "-i", f"color={color}:s=2560x1440", "-frames:v", "1", directory / f"{name}.png")
    if video:
        shutil.copy(video, directory / f"yours{Path(video).suffix}")


# Not called "mpvpaper": that commit's switchwall.sh kills every process with
# that word on its command line, which would include this script.
def make_config(work, variant):
    """The variant's ~/.config: its own dots, and the user's settings where they have any."""
    config = work / variant
    config.mkdir()
    if variant == "native":
        source = REPO / "dots/.config"
        for name in ("quickshell", "matugen"):
            shutil.copytree(source / name, config / name, ignore=shutil.ignore_patterns("__pycache__"))
        read = lambda path: (source / path).read_text()
    else:
        tar = subprocess.run(["git", "-C", REPO, "archive", f"{BASE}:dots/.config", "quickshell", "matugen"],
                             check=True, capture_output=True).stdout
        subprocess.run(["tar", "-x", "-C", config], input=tar, check=True)
        read = lambda path: subprocess.run(["git", "-C", REPO, "show", f"{BASE}:dots/.config/{path}"],
                                           check=True, capture_output=True, text=True).stdout
    (config / "hypr/custom/scripts").mkdir(parents=True)

    shell = config / SHELL
    append_to_root(shell / "shell.qml", SHELL_PROBE)
    if variant == "native":
        append_to_root(shell / "modules/ii/background/WallpaperStack.qml", STACK_PROBE + "}\n")
        append_to_root(shell / "modules/ii/background/WallpaperVideo.qml", VIDEO_PROBE)

    # Start it as the session does: same environment, same command line
    launch = re.search(r'hl\.exec_cmd\("([^"]*qs -c \$qsConfig)"\)', read("hypr/hyprland/execs.lua"))[1]
    malloc = re.search(r'hl\.env\("(MALLOC_CONF)", "([^"]*)"\)', read("hypr/hyprland/env.lua"))
    (config / "launch").write_text((f"export {malloc[1]}='{malloc[2]}'\n" if malloc else "")
                                   + f"exec env {launch.replace('$qsConfig', 'custard')}\n")

    settings = HOME / ".config/custard/config.json"
    settings = json.loads(settings.read_text()) if settings.exists() else {}
    background = settings.setdefault("background", {})
    background.update(wallpaperPath="/tmp/bench/media/red.png", thumbnailPath="", lockWall="", showBlur=False,
                      enableWallpaperPreview=True, wallpaperAnimation="magic")
    background.setdefault("collage", {})["enable"] = False
    background.setdefault("liveWallpaper", {})["pauseOnBattery"] = False
    settings.setdefault("wallpaperSelector", {})["changeInterval"] = 0
    settings.setdefault("appearance", {}).setdefault("wallpaperTheming", {})["enableQtApps"] = False
    (config / "custard").mkdir(exist_ok=True)
    (config / "custard/config.json").write_text(json.dumps(settings))


def sandbox(work, variant, action, options, **kwargs):
    (work / "dbus.conf").write_text(f"<busconfig><type>session</type><listen>unix:dir={RUN}</listen>"
        '<policy context="default"><allow send_destination="*" eavesdrop="true"/><allow eavesdrop="true"/>'
        '<allow own="*"/></policy></busconfig>')
    command = ["bwrap", "--ro-bind", "/", "/", "--dev", "/dev", "--proc", "/proc", "--unshare-pid", "--unshare-net",
               "--die-with-parent", "--tmpfs", "/tmp", "--tmpfs", "/home", "--dir", str(HOME), "--tmpfs", "/run",
               "--dir", RUN, "--chmod", "0700", RUN, "--bind", str(work), "/tmp/bench",
               "--bind", str(work / variant), str(HOME / ".config"), "--ro-bind", __file__, "/tmp/bench/tmp/bench.py"]
    for device in ["/dev/dri", *glob.glob("/dev/nvidia*")]:
        command += ["--dev-bind", device, device]
    if os.path.isdir("/run/opengl-driver"):
        command += ["--ro-bind", "/run/opengl-driver", "/run/opengl-driver"]
    for path in (".local/state/custard/.venv", ".local/share/uv", ".local/share/fonts"):
        if (HOME / path).exists():
            command += ["--ro-bind", str(HOME / path), str(HOME / path)]
    path = os.environ["PATH"].split(":")
    for directory in path:  # Tools that live in /home or /tmp are hidden otherwise
        if directory.startswith(("/home", "/tmp")) and os.path.isdir(directory):
            command += ["--ro-bind", directory, directory]
    for name in ("WAYLAND_DISPLAY", "DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE", "DBUS_SESSION_BUS_ADDRESS", "MALLOC_CONF",
                 "QSG_RENDER_LOOP", "QT_FFMPEG_DECODING_HW_DEVICE_TYPES", "QT_FFMPEG_ENCODING_HW_DEVICE_TYPES"):
        command += ["--unsetenv", name]
    for item in options.env:
        command += ["--setenv", *item.split("=", 1)]
    command += ["--setenv", "XDG_RUNTIME_DIR", RUN, "--setenv", "HOME", str(HOME),
                "--setenv", "CUSTARD_VENV", str(HOME / ".local/state/custard/.venv"),
                "dbus-run-session", "--config-file=/tmp/bench/dbus.conf", "--", sys.executable, "/tmp/bench/tmp/bench.py",
                "--inside", variant, action, "--mode", options.mode]
    with open(work / f"{variant}-{action}.err", "w") as log:
        return subprocess.run(command, stderr=log, stdin=subprocess.DEVNULL, text=True, **kwargs)


# --- Inside the sandbox ---

class Session:
    def __init__(self, variant, mode, outputs=1):
        self.variant = variant
        os.environ.update(QT_QPA_PLATFORM="wayland")
        log = lambda name: open(f"/tmp/bench/{variant}-{name}.log", "w")
        subprocess.Popen(["kwin_wayland", "--virtual", "--width", "1280", "--height", "720", "--socket", "outer",
                          "--no-lockscreen", "--no-global-shortcuts"], stdout=log("kwin"), stderr=subprocess.STDOUT)
        self.until(lambda: os.path.exists(f"{RUN}/outer"), "kwin_wayland did not start")
        lines = ["hl.config({ misc = { disable_hyprland_logo = true, disable_splash_rendering = true },"
                 " animations = { enabled = false } })", 'hl.monitor({ output = "", mode = "preferred", position = "0x0", scale = 1 })']
        width = int(mode.split("x")[0])
        for i in range(outputs):
            lines.append(f'hl.monitor({{ output = "HEADLESS-{i + 2}", mode = "{mode}", position = "{i * width}x0", scale = 1 }})')
        Path("/tmp/bench/hypr.lua").write_text("\n".join(lines))
        self.hyprland = subprocess.Popen(["Hyprland", "-c", "/tmp/bench/hypr.lua"], stdout=log("hyprland"),
                                         stderr=subprocess.STDOUT, env={**os.environ, "WAYLAND_DISPLAY": "outer"})
        sockets = lambda: [p for p in glob.glob(f"{RUN}/wayland-*") if not p.endswith(".lock")]
        self.until(lambda: sockets() and glob.glob(f"{RUN}/hypr/*/.socket.sock"), "Hyprland did not start")
        os.environ.update(WAYLAND_DISPLAY=os.path.basename(sockets()[0]),
                          HYPRLAND_INSTANCE_SIGNATURE=os.listdir(f"{RUN}/hypr")[0])
        time.sleep(1)
        for i in range(outputs):
            self.run("hyprctl", "output", "create", "headless", f"HEADLESS-{i + 2}")
        self.run("hyprctl", "eval", 'hl.monitor({ output = "WAYLAND-1", disabled = true })')
        for path in (".local/state/quickshell/user", "Pictures/Wallpapers"):
            (HOME / path).mkdir(parents=True, exist_ok=True)
        (HOME / ".local/state/quickshell/user/first_run.txt").touch()  # No welcome window
        self.log = Path(f"/tmp/bench/{variant}-shell.log")
        self.shell = subprocess.Popen(["bash", str(HOME / ".config/launch")], stdout=open(self.log, "w"), stderr=subprocess.STDOUT)
        self.until(lambda: self.ipc("bench", "gap").isdigit(), "the shell did not start", 30)
        time.sleep(8)

    @staticmethod
    def run(*command):
        return subprocess.run(command, capture_output=True, text=True).stdout.strip()

    def until(self, done, failure, seconds=15):
        end = time.time() + seconds
        while time.time() < end:
            if done(): return
            time.sleep(0.05)
        sys.exit(f"{failure}; see the logs")

    def ipc(self, *args): return self.run("qs", "-c", "custard", "ipc", "call", "--", *args)
    def state(self): return json.loads(self.ipc("bench", "state"))
    def apply(self, name): self.ipc("wallpapers", "apply", f"/tmp/bench/media/{name}")
    def dispatch(self, call): self.run("hyprctl", "dispatch", call)
    def maximize(self): self.dispatch('hl.dsp.window.fullscreen({mode="maximized"})')
    def workspace(self, n): self.dispatch(f"hl.dsp.focus({{workspace={n}}})")

    def window(self):
        subprocess.Popen(["kitty", "--config", "NONE", "sleep", "999"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        self.until(lambda: json.loads(self.run("hyprctl", "clients", "-j")), "kitty did not open")
        time.sleep(1)

    def pixel(self):
        """A point left of the centre, clear of the bar and the desktop widgets."""
        data = subprocess.run(["grim", "-g", "300,900 1x1", "-t", "ppm", "-"], capture_output=True).stdout
        return tuple(data[-3:])

    def events(self, kind, since=0):
        return re.findall(rf"BENCH {kind} ?(.*)", self.log.read_text(errors="replace")[since:])

    def mark(self): return len(self.log.read_text(errors="replace"))

    def playing(self, wait=2.5):
        """How many outputs decoded frames in the last full second."""
        mark = self.mark()
        time.sleep(wait)
        return self.events("frames", mark)


class Meter:
    """CPU, memory and, where the driver reports it per process, GPU use of the wallpaper's processes."""

    def __init__(self, session):
        self.pids = {"shell": [session.shell.pid], "compositor": [session.hyprland.pid],
                     "mpvpaper": [int(pid) for pid in session.run("pgrep", "-x", "mpvpaper").split()]}

    @staticmethod
    def sample(pid):
        fields = Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()
        out = collections.Counter(cpu=(int(fields[11]) + int(fields[12])) / os.sysconf("SC_CLK_TCK"))
        seen = set()
        for path in glob.glob(f"/proc/{pid}/fdinfo/*"):
            try: text = Path(path).read_text()
            except OSError: continue
            client = re.search(r"drm-client-id:\s*(\d+)", text)
            if not client or client[1] in seen: continue
            seen.add(client[1])
            for engine, ns in re.findall(r"drm-engine-([\w-]+):\s*(\d+) ns", text):
                out["dec" if engine in ("dec", "video", "vcn", "jpeg") else "gfx" if engine in ("gfx", "render") else "other"] += int(ns) / 1e9
            for kib in re.findall(r"drm-(?:memory|resident)-(?:vram|gtt)\d*:\s*(\d+) KiB", text): out["vram"] += int(kib) / 1024
        return out

    @staticmethod
    def pss(pid):
        return int(re.search(r"^Pss:\s*(\d+)", Path(f"/proc/{pid}/smaps_rollup").read_text(), re.M)[1]) / 1024

    def memory(self):
        return {name: sum(map(self.pss, pids)) for name, pids in self.pids.items() if name != "compositor"}

    def measure(self, seconds=8):
        card = subprocess.Popen(["nvidia-smi", "dmon", "-s", "pumt", "-c", str(seconds)], stdout=subprocess.PIPE,
                                stderr=subprocess.DEVNULL, text=True) if shutil.which("nvidia-smi") else None
        pids = [pid for group in self.pids.values() for pid in group]
        before, start = {pid: self.sample(pid) for pid in pids}, time.time()
        clocks = []
        while time.time() - start < seconds:
            clocks += [int(Path(p).read_text()) / 1e6 for p in glob.glob("/sys/class/drm/card*/device/hwmon/hwmon*/freq1_input")]
            time.sleep(0.5)
        elapsed = time.time() - start
        after = {pid: self.sample(pid) for pid in pids}
        total = lambda key: sum(after[pid][key] - before[pid][key] for pid in pids) / elapsed * 100
        out = {"CPU %": total("cpu"), "memory MB": sum(self.memory().values())}
        if sum(after[pid]["gfx"] for pid in pids):
            out |= {"GPU %": total("gfx"), "decode %": total("dec"), "video memory MB": sum(after[pid]["vram"] for pid in pids)}
        if clocks: out["GPU MHz"] = statistics.mean(clocks)
        if card: out |= parse_dmon(card.communicate()[0])
        return out


def parse_dmon(text):
    """Averages `nvidia-smi dmon` columns; which ones there are depends on the driver version."""
    names = {"pwr": "card W", "sm": "card GPU %", "dec": "card decode %", "fb": "card memory MB",
             "rxpci": "PCIe to card MB/s", "txpci": "PCIe from card MB/s"}
    header, rows = None, []
    for line in text.splitlines():
        if line.startswith("#"): header = header or line.lstrip("# ").split()
        elif header: rows.append(dict(zip(header, line.split())))
    if not rows: return {}
    rows = [row for row in rows if row[header[0]] == rows[0][header[0]]]
    out = {}
    for column, name in names.items():
        values = [float(row[column]) for row in rows if re.fullmatch(r"[\d.]+", row.get(column, ""))]
        if values: out[name] = statistics.mean(values)
    return out


def perf(variant, mode):
    """One round, in its own session: the first video of a shell costs more than the next."""
    results = {}
    def record(case, values):
        for key, value in values.items(): results.setdefault(case, {}).setdefault(key, []).append(value)

    session = Session(variant, mode)
    memory = lambda: sum(Meter(session).memory().values())
    green = lambda color: color[1] > 200 and color[0] < 60 and color[2] < 60
    session.apply("yellow.png"); time.sleep(20)  # Long enough for freed memory to be returned
    record("memory", {"before any video, MB": memory()})
    for turn in range(5):
        for name in ("start.mp4", "gray.png", "yellow.png"):
            session.ipc("bench", "gap"); start = time.time()
            session.apply(name)
            if name == "start.mp4":
                while not green(session.pixel()) and time.time() - start < 10: pass
                record("start", {f"{'later' if turn else 'first'} video plays after, ms": (time.time() - start) * 1000})
            kind = "picture" if name != "start.mp4" else "later video" if turn else "first video"
            time.sleep(max(0, 0.8 - (time.time() - start)))  # The animation runs from about 0.1 to 1 s
            during = int(session.ipc("bench", "gap"))
            time.sleep(max(0, 4 - (time.time() - start)))
            record("start", {f"longest freeze while animating, {kind}, ms": during,
                             f"longest freeze as it ends, {kind}, ms": int(session.ipc("bench", "gap"))})
    time.sleep(20)
    record("memory", {"back on a picture after 5 videos, MB": memory()})

    record("picture", Meter(session).measure())
    for video in ("1440p30.mp4", "2160p60.mp4", *(p.name for p in Path("/tmp/bench/media").glob("yours.*"))):
        session.apply(video); time.sleep(6)
        record(video, Meter(session).measure())
    session.ipc("lock", "activate"); time.sleep(3)
    record("locked, with a video", Meter(session).measure())
    print(json.dumps(results))


def check(variant, mode):
    failures = []
    def expect(name, good, detail=""):
        print(f"{'ok  ' if good else 'FAIL'} {name}{'' if good else f': {detail}'}", flush=True)
        if not good: failures.append(name)

    m = lambda name: f"/tmp/bench/media/{name}"
    session = Session(variant, mode, outputs=2)
    outputs = 2

    def act(*steps, settle=4):
        """Runs steps and returns the reveals and final path each output showed."""
        mark = session.mark()
        for step in steps:
            step() if callable(step) else time.sleep(step)
        time.sleep(settle)
        return len(session.events("reveal", mark)) / outputs, session.events("shown", mark)[-outputs:]

    preview = lambda name: lambda: session.ipc("bench", "preview", m(name))
    apply = lambda name: lambda: session.apply(name)

    count, shown = act(preview("yellow.png"), 2, apply("yellow.png"))
    state = session.state()
    expect("preview then apply animates once", count == 1 and shown == [m("yellow.png")] * 2, (count, shown))
    expect("applying saves the wallpaper and ends the preview",
           state["saved"] == m("yellow.png") and not state["preview"] and not state["confirmed"], state)
    generated = lambda: json.loads((HOME / ".local/state/quickshell/user/generated/colors.json").read_text())["primary"].lower()
    accents = [state["accent"]]
    expect("the shell takes the wallpaper's colours", accents[0] == generated(), (accents[0], generated()))
    count, shown = act(preview("red.png"), 2, lambda: session.ipc("bench", "endPreview"))
    expect("cancelling a preview animates there and back", count == 2 and shown == [m("yellow.png")] * 2, (count, shown))
    count, shown = act(preview("red.png"), 0.3, apply("gray.png"))
    expect("applying another one mid-preview ends on it", count <= 2 and shown == [m("gray.png")] * 2, (count, shown))
    names = ["red.png", "yellow.png", "1440p30.mp4", "red.png", "yellow.png"]
    count, shown = act(*[step for name in names for step in (apply(name), 0.1)], settle=8)
    state = session.state()
    expect("rapid picks end on the last one", count <= 4 and shown == [m("yellow.png")] * 2
           and state["saved"] == m("yellow.png") and not state["confirmed"], (count, shown, state))
    script = HOME / ".config" / SHELL / "scripts/colors/switchwall.sh"
    count, shown = act(lambda: session.run(str(script), "--mode", "dark", "--image", m("red.png")))
    expect("a wallpaper set by the script shows", count == 1 and shown == [m("red.png")] * 2, (count, shown))
    accents.append(session.state()["accent"])
    expect("and changes them with it", accents[1] == generated() and accents[0] != accents[1], (accents, generated()))
    count, shown = act(apply("pair-light.png"))
    expect("a light/dark pair animates once, to the right one", count == 1 and len(set(shown)) == 1
           and shown[0] == session.state()["saved"], (count, shown))
    count, shown = act(apply("missing.png"))
    expect("a missing file changes nothing", count == 0 and not shown, (count, shown))

    count, shown = act(apply("1440p30.mp4"), settle=5)
    state = session.state()
    expect("a video shows and has a still", count == 1 and shown == [m("1440p30.mp4")] * 2
           and Path(state["still"]).is_file(), (count, shown, state))
    moving = lambda: [int(n) > 20 for n in session.playing(3)]
    frames = moving()
    expect("a video plays on both outputs", len(frames) >= 4 and all(frames), frames)
    session.window(); session.maximize(); time.sleep(1.5)
    frames = moving()
    expect("a maximized window pauses its own output only", 0.3 < sum(frames) / max(1, len(frames)) < 0.7, frames)
    session.workspace(7); time.sleep(1.5)
    frames = moving()
    expect("leaving it for an empty workspace resumes", frames and all(frames), frames)
    session.ipc("lock", "activate"); time.sleep(2)
    frames = moving()
    expect("the lock screen pauses it", frames and not any(frames), frames)

    errors = [line for line in session.log.read_text(errors="replace").splitlines()
              if re.search(r"(TypeError|ReferenceError|Binding loop).*", line) and re.search("allpaper|Background.qml", line)]
    expect("no QML errors from the wallpaper", not errors, errors[:3])
    sys.exit(1 if failures else 0)


# --- Report ---

def report(data):
    variants = list(data)
    print(f"\n{'':52}" + "".join(f"{'mpvpaper' if v == 'before' else v:>22}" for v in variants))
    for case in data[variants[0]]:
        print(case)
        keys = list(dict.fromkeys(key for variant in variants for key in data[variant][case]))
        for key in keys:
            cells = []
            for variant in variants:
                values = data[variant][case].get(key)
                spread = f" ({min(values):.0f}-{max(values):.0f})" if values and len(values) > 1 else ""
                cells.append(f"{statistics.median(values):.1f}{spread}" if values else "-")
            print(f"    {key:48}" + "".join(f"{cell:>22}" for cell in cells))
    print("\nMedian (lowest-highest). CPU is % of one core, with the compositor. Memory is without it.")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("action", nargs="?", choices=["all", "check", "perf"], default="all")
    parser.add_argument("-n", "--repeat", type=int, default=3, help="rounds of the comparison (default 3)")
    parser.add_argument("--mode", default="2560x1440@144", help="output mode (default %(default)s)")
    parser.add_argument("--video", help="also measure this video")
    parser.add_argument("--only", choices=["native", "before"], help="measure just one of the two")
    parser.add_argument("--env", action="append", default=[], metavar="NAME=VALUE", help="set in the sandbox")
    parser.add_argument("--keep", action="store_true", help="keep the logs")
    parser.add_argument("--inside", help=argparse.SUPPRESS)
    options = parser.parse_args()
    if options.inside:
        return {"check": check, "perf": perf}[options.action](options.inside, options.mode)

    needed = ["bwrap", "Hyprland", "kwin_wayland", "qs", "grim", "ffmpeg", "jq", "kitty", "dbus-run-session"]
    variants = [options.only] if options.only else ["before", "native"]
    if options.action != "check" and "before" in variants: needed += ["mpvpaper", "socat"]
    missing = [tool for tool in needed if not shutil.which(tool)]
    if missing: sys.exit(f"Missing: {' '.join(missing)}")

    work = Path(tempfile.mkdtemp(prefix="wallpaper-bench-"))
    failed = False
    try:
        (work / "media").mkdir()
        make_media(work / "media", options.video)
        def session(variant, action, **kwargs):
            shutil.rmtree(work / variant, ignore_errors=True)
            make_config(work, variant)
            return sandbox(work, variant, action, options, **kwargs)

        if options.action != "perf": failed = session("native", "check").returncode != 0
        if options.action != "check":
            print(f"Measuring, about {options.repeat * len(variants) * 3} min", flush=True)
            data = {variant: {} for variant in variants}
            for _ in range(options.repeat):  # Alternating, so both see the same drift
                for variant in variants:
                    done = session(variant, "perf", stdout=subprocess.PIPE)
                    if done.returncode: failed = True; sys.exit(f"{variant} failed")
                    for case, values in json.loads(done.stdout).items():
                        for key, samples in values.items():
                            data[variant].setdefault(case, {}).setdefault(key, []).extend(samples)
            report(data)
    finally:
        if failed or options.keep: print(f"Logs: {work}")
        else: shutil.rmtree(work)
    sys.exit(failed)


if __name__ == "__main__":
    main()
