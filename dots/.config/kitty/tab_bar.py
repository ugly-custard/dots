"""Centered capsule tab bar for kitty (`tab_bar_style custom`).

Each tab is a pill: `[number] [icon] [title]`, home/trash/ssh-aware. A
left-side cluster shows the active window's cwd (breadcrumb-compressed) and
git branch; a right-side cluster shows the session name, an ssh indicator
(`user@host`, username resolved from ssh_config when not typed explicitly),
and a clock. The whole bar re-centers and the cells drop detail — then drop
entirely, outermost first — as the terminal narrows.

Blends the styles of two kitty discussion #4447 configs: NotTete's
auto-rescaling central bar and MostFrabjous's icon-rewritten/status-cell
bar. Unlike those, each tab is drawn at its own real position (not
pre-rendered then blitted), so kitty's own click-extent tracking and mouse
tab-selection keep working.

Requires a Nerd Font (for the glyphs in ICONS/CAP_L/CAP_R/SEP) and a theme
that sets color3..color5 and selection_foreground meaningfully — this reads
live from kitty's resolved options, so any colorscheme applies automatically.

Install: drop this file at ~/.config/kitty/tab_bar.py and set
`tab_bar_style custom` in kitty.conf, then reload kitty.

Test: `PYTHONPATH=/usr/lib/kitty python3 test_tab_bar.py` (adjust the path
to kitty's own Python package root for your install).
"""

import os
import subprocess
import time
from datetime import datetime
from pathlib import Path

from kitty.boss import get_boss
from kitty.fast_data_types import Screen, add_timer, get_options, wcwidth
from kitty.tab_bar import DrawData, ExtraData, TabAccessor, TabBarData, as_rgb
from kitty.utils import color_as_int

opts = get_options()

# Theme-aware colors (opts picks up the quickshell-generated theme)
BG = as_rgb(color_as_int(opts.selection_foreground))   # capsule body
FG = as_rgb(color_as_int(opts.foreground))             # capsule text
C_INACTIVE = as_rgb(color_as_int(opts.color3))         # inactive accent
C_ACTIVE = as_rgb(color_as_int(opts.color5))           # active accent
C_EXTRA = as_rgb(color_as_int(opts.color4))            # cwd/clock/session/git


def _blend(fg: int, bg: int, t: float) -> int:
    """Blend two as_rgb-packed colors; t=0 -> fg, t=1 -> bg. A literal RGB mix,
    not a terminal SGR attribute: 'faint' text conflicts with 'bold' (some
    terminals render the combination as garbled/blurred glyphs — that's what
    happened trying to dim the tab number), so fade the color itself instead."""
    a, b = fg >> 8, bg >> 8
    out = 0
    for shift in (16, 8, 0):
        v1, v2 = (a >> shift) & 0xFF, (b >> shift) & 0xFF
        out |= int(v1 + (v2 - v1) * t) << shift
    return as_rgb(out)


C_INACTIVE_DIM = _blend(C_INACTIVE, BG, 0.55)  # unfocused tab accent, faded toward the capsule bg

CAP_L, CAP_R, SEP = '', '', ''
ICONS = {
    'folder': '󰉋', 'home': '󰋜', 'trash': '󰃢', 'ssh': '󰣀',
    'terminal': '', 'clock': '󰥔', 'git': '󰊢', 'window': '󰌢',
}

REFRESH = 15          # seconds between clock redraws
MAX_PATH_PARTS = 3
HOME = os.path.expanduser('~')


def _w(s: str) -> int:
    return sum(max(wcwidth(ord(c)), 1) for c in s)


class Cell:
    """Capsule: [left cap] [icon chip] [sep] [text] [right cap]. The icon chip
    is accent-colored with a BG-colored glyph; the body is BG with FG text.
    text_fn(max_size, tab) returns None to skip the cell, '' for a chip-only
    cell, or the text to draw."""

    def __init__(self, icon: str, text_fn, tab: TabBarData | None = None, color: int = C_INACTIVE,
                 bold: bool = False):
        self.icon = icon
        self.text_fn = text_fn
        self.tab = tab
        self.color = color
        self.bold = bold  # focused tab: bold the title text too, not just the number chip
        self.overhead = _w(CAP_L + CAP_R + SEP + icon) + 1  # +1 = space before text

    def text(self, max_size: int) -> str | None:
        return self.text_fn(max_size - self.overhead, self.tab)

    def width(self, max_size: int) -> int:
        t = self.text(max_size)
        if t is None:
            return 0
        return _w(CAP_L + CAP_R + self.icon) if t == '' else self.overhead + _w(t)

    def draw(self, screen: Screen, max_size: int) -> None:
        t = self.text(max_size)
        if t is None:
            return
        c = screen.cursor
        c.dim = c.bold = c.italic = False
        c.bg, c.fg = 0, self.color
        screen.draw(CAP_L)
        c.bg, c.fg = self.color, BG
        c.bold = True
        screen.draw(self.icon)
        c.bold = False
        if t == '':
            c.bg, c.fg = 0, self.color
            screen.draw(CAP_R)
        else:
            c.bg, c.fg = BG, self.color
            screen.draw(SEP)
            c.fg = FG
            c.bold = self.bold
            screen.draw(' ' + t)
            c.bold = False
            c.fg, c.bg = BG, 0
            screen.draw(CAP_R)


def _fixed(text: str):
    return lambda max_size, tab: text


def _get_wd(max_size: int, tab: TabBarData) -> str | None:
    try:
        wd = Path(TabAccessor(tab.tab_id).active_wd)
    except Exception:
        return None
    home = Path(HOME)
    try:
        rel = wd.relative_to(home)
        wd = Path('~') if rel == Path('.') else Path('~') / rel
    except ValueError:
        pass
    parts = list(wd.parts)
    compressed = False
    if len(parts) > MAX_PATH_PARTS:
        compressed = True
        parts = [parts[0], '..'] + parts[-MAX_PATH_PARTS:]
    cut = 1 + compressed
    while cut < len(parts):
        candidate = '/'.join(parts[:1 + compressed] + parts[cut:])
        if len(candidate) <= max_size:
            return candidate
        cut += 1
    return parts[-1] if len(parts[-1]) <= max_size else None


def _get_tab(max_size: int, tab: TabBarData) -> str:
    if max_size < 0:
        return ''  # chip-only measurement (width(0)) — skip the live lookups
    title = tab.title[1:] if tab.title.startswith('#') else tab.title
    # key the icon off the tab's actual cwd — shell titles are the cwd, so a
    # title-string check would match '~' for every tab under $HOME
    try:
        wd = TabAccessor(tab.tab_id).active_wd or ''
    except Exception:
        wd = ''
    if wd == HOME:
        text = ICONS['home']
    elif wd.startswith('/tmp'):
        text = ICONS['trash']
    elif title.startswith('ssh') or '@' in title:
        rest = title[4:].strip() if title.startswith('ssh') else title
        host = rest.split('@')[-1].split(':')[0].strip()
        text = f"{ICONS['ssh']} {host}" if host else ICONS['ssh']
    else:
        text = title
    if tab.num_window_groups > 1:
        text += f" {ICONS['window']}{tab.num_window_groups}"
    return text if _w(text) <= max_size else ''


def _get_time(max_size: int, tab: TabBarData | None) -> str | None:
    return datetime.now().strftime('%H:%M') if max_size >= 5 else None


_ssh_user_cache: dict[str, str] = {}


def _resolve_user(target: str) -> str:
    """The username ssh would actually use for `target` (an alias or literal
    host) — resolved from local ssh_config only (`ssh -G`, same class of
    local-only lookup _git_branch already does for git), never the network
    or the remote machine. Falls back to $USER just like ssh itself when
    there's no Host block, which is still the true answer, not a guess.
    Cached per target: ssh_config doesn't change mid-session; reload kitty
    after editing it."""
    if target not in _ssh_user_cache:
        user = ''
        try:
            r = subprocess.run(['ssh', '-G', target], capture_output=True, text=True, timeout=0.3)
            for line in r.stdout.splitlines():
                if line.startswith('user '):
                    user = line.split(' ', 1)[1].strip()
                    break
        except Exception:
            pass
        _ssh_user_cache[target] = user
    return _ssh_user_cache[target]


def _connect_target(args: tuple[str, ...]) -> str:
    """The exact host/alias the user passed to ssh, from argv — NEVER the
    tab title. The title is the remote's own self-reported hostname, which
    routinely differs from the ssh_config alias used to reach it (an EC2 box
    titles itself 'ip-10-0-1-5', never the 'myaws' Host block that names it),
    so looking up ssh_config User by title would match nothing and silently
    fall back to $USER. Reuses kitty's own ssh argv parser."""
    if not args:
        return ''
    try:
        from kittens.ssh.utils import get_connection_data
        data = get_connection_data(list(args))
    except Exception:
        return ''
    return data.hostname.rpartition('@')[2] if data else ''


def _ssh_target(title: str, args: tuple[str, ...] = ()) -> str:
    """Display target of the ssh tab: `user@host`, always — the host from
    the tab title (the remote shell reports `host: pwd` or `user@host: pwd`),
    the username from the ssh argv the user typed (`ssh user@host` / `ssh -l
    user host`) when present, else resolved from local ssh_config."""
    head = ''
    if title:
        if ':' in title:
            head = title.split(':', 1)[0].strip()
        elif title.startswith('ssh'):
            # pre-connect: the tab title IS the raw command line typed
            # ('ssh [-flags] target') — target is the last non-flag word.
            # Only reachable for bare `ssh`: the gate below requires
            # exe == 'ssh', so a kitten pre-connect title never gets here.
            words = [w for w in title.split() if not w.startswith('-')]
            head = words[-1] if words and words[-1] != 'ssh' else ''
    if not head:
        return ''
    if '@' in head:
        user, _, host = head.partition('@')
        return f'{user.strip()}@{host.strip()}' if host.strip() else ''
    user = ''
    for i, a in enumerate(args):
        if a == '-l' and i + 1 < len(args):
            user = args[i + 1]
        elif not a.startswith('-') and '@' in a:
            user = a.split('@')[0]
    if not user:
        target = _connect_target(args)
        if target:
            user = _resolve_user(target)
    return f'{user}@{head}' if user else head


def _is_ssh_cmdline(q: list[str]) -> bool:
    """True for the real `ssh` client process. The ssh kitten (`kitten
    ssh`/`kitty +kitten ssh`) always spawns this as a child within ~50ms of
    connecting (measured live) — not worth mirroring kitty's own kitten-argv
    shapes for a sub-frame startup window the tab bar will never render."""
    return bool(q) and os.path.basename(q[0]).lower() == 'ssh'


def _ssh_args(tab_id: int) -> tuple[str, ...]:
    """argv of the foreground ssh process (bare ssh or ssh kitten), from the
    same foreground_processes list kitty scans in child_is_remote. Empty when
    the target came from an ssh config alias and no username is recoverable.

    The ssh kitten's real child is `ssh -o ControlPath=... -- host exec sh -c
    <bootstrap script>` — truncate at `--` like kitty's own handle_remote_file
    (window.py) does, or the trailing remote-command/script text (which may
    contain a stray '@') gets misread as a username."""
    try:
        tab = get_boss().tab_for_id(tab_id)
        if tab is None:
            return ()
        w = tab.active_window
        if w is None:
            return ()
        match = ()
        for p in w.child.foreground_processes:
            q = list(p['cmdline'] or ())
            if _is_ssh_cmdline(q):
                if '--' in q:
                    q = q[: q.index('--') + 2]
                match = tuple(q)  # deepest matching child wins, like kitty
        return match
    except Exception:
        return ()


def _get_session(max_size: int, tab: TabBarData) -> str | None:
    name = tab.session_name
    if not name:
        return None
    if _w(name) <= max_size:
        return name
    return name[:max_size] if max_size >= 1 else None


_git_cache: dict[str, tuple[float, str]] = {}  # wd -> (checked_at, branch)
_GIT_TTL = 2.0  # seconds


def _git_branch(wd: str) -> str:
    """kitty redraws the tab bar on terminal activity, not on a fixed clock —
    a busy terminal means frequent redraws *and* more contention for the
    `git` subprocess to get scheduled, so a tight per-call timeout flickers
    the pill blank right when there's the most going on. TTL-cache per cwd so
    a busy redraw doesn't even re-spawn git, and fall back to the last known
    branch on a timeout/failure instead of blanking — the branch rarely
    changes within the TTL anyway."""
    if not wd:
        return ''
    now = time.monotonic()
    cached = _git_cache.get(wd)
    if cached and now - cached[0] < _GIT_TTL:
        return cached[1]
    try:
        r = subprocess.run(['git', '-C', wd, 'rev-parse', '--abbrev-ref', 'HEAD'],
                           capture_output=True, text=True, timeout=0.3)
        branch = r.stdout.strip() if r.returncode == 0 else ''
        _git_cache[wd] = (now, branch)
        return branch
    except Exception:
        return cached[1] if cached else ''


_state = {
    'n': 0, 'active': 0, 'tabs': [], 'widths': [], 'max_sizes': [], 'positions': [],
    'left': [], 'right': [], 'right_x': 0, 'cells': [],
}
_timer_id = None


def _redraw(*_):
    # refresh every OS window's bar (not just the focused one), so the clock
    # keeps ticking on inactive windows in a multi-window kitty session
    for tm in get_boss().all_tab_managers:
        tm.mark_tab_bar_dirty()


def _finalize(screen: Screen) -> None:
    """Measure everything and fix the layout once the last tab is seen."""
    st = _state
    C = screen.columns
    n = st['n']
    active = st['active']
    active_tab = st['tabs'][active]

    # active-window context: cwd + git branch at the left, session/ssh/clock right
    try:
        ta = TabAccessor(active_tab.tab_id)
        wd, exe = ta.active_wd, ta.active_exe
    except Exception:
        wd, exe = '', ''
    branch = _git_branch(wd)
    specs = []
    if active_tab.session_name:
        specs.append((ICONS['terminal'], active_tab.session_name))
    ssh_args = _ssh_args(active_tab.tab_id)
    if exe == 'ssh' or ssh_args:
        target = _ssh_target(active_tab.title, ssh_args)
        if target:
            specs.append((ICONS['ssh'], target))
    specs.append((ICONS['clock'], datetime.now().strftime('%H:%M')))
    right = []
    for icon, text in specs:
        cell = Cell(icon, _fixed(text), color=C_EXTRA)
        right.append((cell, cell.width(C)))
    R = sum(w for _, w in right) + max(0, len(right) - 1)
    while len(right) > 1 and 2 * R >= C:
        right.pop(0)  # drop session first, then the ssh target, keep clock
        R = sum(w for _, w in right) + max(0, len(right) - 1)
    if right and 2 * R >= C:
        right = []
        R = 0

    # tab widths under each rescaling strategy (NotTete's ladder)
    cells = [Cell(str(k + 1), _get_tab, t, C_ACTIVE if t.is_active else C_INACTIVE_DIM,
                   bold=t.is_active)
             for k, t in enumerate(st['tabs'])]
    chip_w = [c.width(0) for c in cells]
    full_w = [c.width(C) for c in cells]
    usable = C - 2 * R
    if sum(full_w) + n - 1 <= usable:
        widths, max_sizes = full_w, [C] * n
    elif sum(chip_w) + n - 1 - chip_w[active] + full_w[active] <= usable:
        widths, max_sizes = chip_w[:], [0] * n
        widths[active], max_sizes[active] = full_w[active], C
    elif sum(chip_w) + n - 1 <= usable:
        widths, max_sizes = chip_w, [0] * n
    else:
        widths, max_sizes = [0] * n, [0] * n
        max_sizes[active] = min(C, usable)
        widths[active] = cells[active].width(max_sizes[active])
    visible = [i for i, w in enumerate(widths) if w]
    T = sum(widths) + max(0, len(visible) - 1)
    center_start = max(R, R + (usable - T) // 2)
    positions = []
    x = center_start
    for w in widths:
        positions.append(x)
        if w:
            x += w + 1
    st.update(widths=widths, max_sizes=max_sizes, positions=positions,
              right=right, right_x=C - R, cells=cells)
    # left cluster: cwd cell, then the git branch when it fits next to it
    left = []
    if wd:
        cwd = Cell(ICONS['folder'], _get_wd, active_tab, color=C_EXTRA)
        cwd_max = center_start - 1
        if branch:
            git = Cell(ICONS['git'], _fixed(branch), active_tab, color=C_EXTRA)
            git_w = git.width(C)
            if git_w + 2 < center_start:
                left.append((cwd, center_start - 2 - git_w))
                left.append((git, C))
            else:
                left.append((cwd, center_start - 1))  # branch too wide, cwd only
        else:
            left.append((cwd, center_start - 1))
    elif branch:
        git = Cell(ICONS['git'], _fixed(branch), active_tab, color=C_EXTRA)
        if git.width(C) < center_start:
            left.append((git, C))
    st['left'] = left


def draw_tab(draw_data: DrawData, screen: Screen, tab: TabBarData, before: int,
             max_title_length: int, index: int, is_last: bool, extra_data: ExtraData) -> int:
    global _timer_id
    if _timer_id is None:
        _timer_id = add_timer(_redraw, REFRESH, True)

    st = _state
    i = index - 1

    if extra_data.for_layout:
        if i == 0:
            st.update(n=0, active=0, tabs=[], widths=[], max_sizes=[], positions=[],
                      left=[], right=[], right_x=0, cells=[])
        st['tabs'].append(tab)
        st['n'] = i + 1
        if tab.is_active:
            st['active'] = i
        if is_last:
            _finalize(screen)
        return 0

    # real pass: draw each tab at its precomputed position so kitty records
    # correct extents and click-to-select keeps working
    x = st['positions'][i] if i < len(st['positions']) else screen.cursor.x
    if i == 0 and st['left']:
        screen.cursor.x = 0
        for j, (cell, mx) in enumerate(st['left']):
            if j:
                screen.draw(' ')
            cell.draw(screen, mx)
    screen.cursor.x = x
    if i < len(st['cells']) and st['widths'][i]:
        st['cells'][i].draw(screen, st['max_sizes'][i])
        screen.draw(' ')  # separator gap, belongs to this tab's extent
    end = screen.cursor.x
    if is_last and st['right']:
        # draw the right cluster and return its end, otherwise kitty's
        # erase_in_line(0) after the last tab wipes everything right of us
        screen.cursor.x = st['right_x']
        for j, (cell, w) in enumerate(st['right']):
            if j:
                screen.draw(' ')
            cell.draw(screen, w)
        end = screen.cursor.x
    return end