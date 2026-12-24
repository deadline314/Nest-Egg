"""Keep the local ComfyUI server alive while a batch generates: start it, notice a hang, restart it.

Used by comfy_api.run(); nothing here talks to the model. What counts as "stuck" (each is retried by restarting the server
and re-queueing the job, up to MAX_RETRIES times, then ComfyFailure is raised and the job is written to FAIL_LOG):

  - the server does not answer (crashed, or killed by an out-of-memory error)
  - no message at all from the server for STALL_S seconds while a job is queued (hung on the GPU; queue shows "running" forever)
    - COLD_STALL_S for the first job after a (re)start, because loading the models takes 3-4 minutes
  - the server log shows a fatal device out-of-memory error
  - the machine stays nearly out of RAM (under MIN_FREE_RAM_GB for LOW_RAM_S seconds in a row): restart before Windows swaps
    the whole desktop to death. Loading the 20 GB model briefly drops free RAM to ~0.1 GB, so a dip alone is not a hang

Before a server is started and before each job, generation waits while another program that keeps a model on the same graphics
card is running (llama-server.exe), so the two do not occupy the card at the same time. It looks every 30 s, holds no lock meanwhile, and
gives up with ComfyFailure after an hour.

Settings come from environment variables so a batch can be tuned without editing code:
  COMFY_MAX_RETRIES (3)  COMFY_STALL_S (300)  COMFY_COLD_STALL_S (900)  COMFY_MIN_FREE_RAM_GB (0.4)  COMFY_LOW_RAM_S (90)
  COMFY_WAIT_FOR_PROCESS (llama-server.exe; empty = never wait)
  COMFY_HOST (http://127.0.0.1:8188)  COMFY_LOG (server log path)  COMFY_FAIL_LOG (assets_src/work/comfy_failures.log)
"""
from __future__ import annotations

import contextlib
import ctypes
import json
import os
import re
import subprocess
import time
import urllib.request
import urllib.parse
from pathlib import Path

if os.name == "nt":
    import msvcrt
else:
    import fcntl

ROOT = Path(__file__).resolve().parents[2]
START_SCRIPT = Path(__file__).with_name("start_comfyui.ps1")
HOST = os.environ.get("COMFY_HOST", "http://127.0.0.1:8188")
FAIL_LOG = Path(os.environ.get("COMFY_FAIL_LOG", ROOT / "assets_src" / "work" / "comfy_failures.log"))

MAX_RETRIES = int(os.environ.get("COMFY_MAX_RETRIES", "3"))
STALL_S = float(os.environ.get("COMFY_STALL_S", "300"))
COLD_STALL_S = float(os.environ.get("COMFY_COLD_STALL_S", "900"))
MIN_FREE_RAM_GB = float(os.environ.get("COMFY_MIN_FREE_RAM_GB", "0.4"))
LOW_RAM_S = float(os.environ.get("COMFY_LOW_RAM_S", "90"))
WAIT_FOR_PROCESS = os.environ.get("COMFY_WAIT_FOR_PROCESS", "llama-server.exe")
NEIGHBOUR_POLL_S, NEIGHBOUR_LIMIT_S = 30.0, 3600.0
DEAD_POLLS = 3  # consecutive failed polls (about 2 s apart) before the server counts as down

# Fatal device errors only. ComfyUI also prints "Ran out of memory when regular VAE decoding, retrying with tiled VAE
# decoding" and recovers by itself, so plain "out of memory" is not enough.
_FATAL_LOG = re.compile(r"OutOfMemoryError|UR_RESULT_ERROR_OUT_OF_(?:DEVICE|HOST)_MEMORY|UR_RESULT_ERROR_DEVICE_LOST|"
                        r"(?:CUDA|HIP) error: out of memory|std::bad_alloc|DefaultCPUAllocator: can't allocate memory")
_RECOVERED = re.compile(r"retrying with tiled", re.I)
_OOM_TEXT = re.compile(r"out of memory|OutOfMemory|OUT_OF_DEVICE_MEMORY|OUT_OF_HOST_MEMORY|DEVICE_LOST", re.I)


def _lock_root() -> Path:
    # Linked worktrees must serialize with generation in the primary checkout.
    result = subprocess.run(["git", "rev-parse", "--path-format=absolute", "--git-common-dir"],
                            cwd=ROOT, capture_output=True, text=True)
    return Path(result.stdout.strip()).parent if result.returncode == 0 else ROOT


LOCK_PATH = _lock_root() / "assets_src" / "work" / "comfy.lock"
# Who holds the lock (diagnostics only: the OS lock itself is released when the holder dies or the machine reboots,
# so a dead holder never blocks anyone; a holder that is alive but hung shows up here).
OWNER_PATH = LOCK_PATH.with_suffix(".owner")


def _pid_alive(pid: int) -> bool:
    if os.name == "nt":
        handle = ctypes.windll.kernel32.OpenProcess(0x1000, False, pid)  # PROCESS_QUERY_LIMITED_INFORMATION
        if not handle:
            return False
        code = ctypes.c_ulong()
        ctypes.windll.kernel32.GetExitCodeProcess(handle, ctypes.byref(code))
        ctypes.windll.kernel32.CloseHandle(handle)
        return code.value == 259  # STILL_ACTIVE
    try:
        os.kill(pid, 0)
        return True
    except OSError:
        return False


def _owner() -> str:
    """誰拿著鎖、哪個命令、拿了多久。舊版的工作不寫這份紀錄，就顯示 holder unknown。"""
    try:
        info = json.loads(OWNER_PATH.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return "holder unknown"
    pid = int(info.get("pid", 0))
    held = time.time() - float(info.get("since", time.time()))
    if not _pid_alive(pid):
        return f"holder unknown (last recorded holder PID {pid} has exited; an older client holds it now)"
    return f"held by PID {pid} for {held / 60:.0f} min: {info.get('cmd', '')}"


_lock_held = False  # by this process: while it is true nothing may sit and wait for the neighbour


def _my_turn(ticket: Path) -> bool:
    """First come, first served, but pictures and everything else (screenshots, films) take turns: with sixteen films
    waiting a picture had one chance in twenty minutes. A ticket is a file named <time>-<pid>-<kind>."""
    waiting = []
    for other in ticket.parent.glob("*-*-*"):
        try:
            _, pid, kind = other.name.split("-")
            if _pid_alive(int(pid)):
                waiting.append((kind, other.name))
            else:
                other.unlink(missing_ok=True)
        except (OSError, ValueError):
            continue  # 剛好被它的主人刪掉，或不是排隊的檔案
    try:
        last = (ticket.parent / "last").read_text(encoding="utf-8")
    except OSError:
        last = ""
    return ticket.name == min(waiting, key=lambda w: (w[0] == last, w[1]), default=("", ticket.name))[1]


@contextlib.contextmanager
def server_lock(kind: str = "screen"):
    """One generation client at a time. Two clients on one server restart it under each other (seen in the first selftest)
    and double the memory pressure. The OS releases the lock when the process dies. kind: "picture" or "screen"."""
    global _lock_held
    queue = LOCK_PATH.with_name("comfy_queue")
    queue.mkdir(parents=True, exist_ok=True)
    ticket = queue / f"{time.time_ns():020d}-{os.getpid()}-{kind}"
    ticket.touch()
    try:
        f = _take_lock(ticket)
    finally:
        ticket.unlink(missing_ok=True)
    try:
        (queue / "last").write_text(kind, encoding="utf-8")
        OWNER_PATH.write_text(json.dumps({"pid": os.getpid(), "since": time.time(), "cmd": " ".join(os.sys.argv)[:300]}), encoding="utf-8")
    except OSError:
        pass
    _lock_held = True
    try:
        yield
    finally:
        _lock_held = False
        try:
            OWNER_PATH.unlink()  # 釋放時清掉，舊版的工作拿到鎖時才不會顯示上一個持有者
        except OSError:
            pass
        f.seek(0)
        if os.name == "nt":
            msvcrt.locking(f.fileno(), msvcrt.LK_UNLCK, 1)
        else:
            fcntl.flock(f.fileno(), fcntl.LOCK_UN)
        f.close()


def _take_lock(ticket: Path):
    """Waits for our turn and for the lock; returns the locked file."""
    f = open(LOCK_PATH, "a+b")
    announced = 0.0
    while True:
        try:
            if not _my_turn(ticket):
                raise BlockingIOError
            f.seek(0)
            if os.name == "nt":
                msvcrt.locking(f.fileno(), msvcrt.LK_NBLCK, 1)
            else:
                fcntl.flock(f.fileno(), fcntl.LOCK_EX | fcntl.LOCK_NB)
            return f
        except OSError:
            if time.time() - announced >= 300:  # 一開始說一次，之後每 5 分鐘再說一次誰拿著、拿了多久
                print(f"  [comfy] another GPU job is running ({_owner()}); waiting for it to finish", flush=True)
                announced = time.time()
            time.sleep(1)


class ComfyStalled(RuntimeError):
    """The server hung, died or ran out of memory; restarting it and re-queueing the job may help."""


class ComfyFailure(RuntimeError):
    """The job still failed after every retry. The message names the job and each attempt's reason."""


class GpuBusy(RuntimeError):
    """Another model started on the card while this process holds the lock: release the lock, wait, then come back."""


def neighbour_running() -> bool:
    if os.name != "nt" or not WAIT_FOR_PROCESS:
        return False
    r = subprocess.run(["tasklist", "/FI", f"IMAGENAME eq {WAIT_FOR_PROCESS}", "/FO", "CSV", "/NH"],
                       capture_output=True, text=True, errors="replace", creationflags=subprocess.CREATE_NO_WINDOW)
    return WAIT_FOR_PROCESS.lower() in r.stdout.lower()


def wait_for_neighbour() -> None:
    """Return once the other model is gone. Inside the lock it raises GpuBusy instead of waiting."""
    if not neighbour_running():
        return
    if _lock_held:
        raise GpuBusy(f"{WAIT_FOR_PROCESS} is using the graphics card")
    print(f"  [comfy] {WAIT_FOR_PROCESS} is using the graphics card; waiting up to {NEIGHBOUR_LIMIT_S / 60:.0f} min for it to end", flush=True)
    end = time.monotonic() + NEIGHBOUR_LIMIT_S
    while time.monotonic() < end:
        time.sleep(NEIGHBOUR_POLL_S)
        if not neighbour_running():
            return
    raise ComfyFailure(f"{WAIT_FOR_PROCESS} still uses the graphics card after {NEIGHBOUR_LIMIT_S / 60:.0f} min; "
                       "nothing was generated. Close it and run the same command again (finished pictures are kept)")


def is_oom_text(text: str) -> bool:
    return bool(_OOM_TEXT.search(text))


def server_up(timeout: float = 3.0) -> bool:
    try:
        return urllib.request.urlopen(HOST + "/system_stats", timeout=timeout).status == 200
    except OSError:
        return False


def server_warm() -> bool:
    """True when the server already ran a job (its model is loaded), so the next job starts fast."""
    try:
        return bool(json.load(urllib.request.urlopen(HOST + "/history?max_items=1", timeout=5)))
    except (OSError, ValueError):
        return False


def _start(*flags: str) -> None:
    endpoint = urllib.parse.urlsplit(HOST)
    if endpoint.hostname not in ("localhost", "127.0.0.1", "::1"):
        raise ComfyStalled(f"Cannot start a local ComfyUI for remote endpoint {HOST}; start that server on its host.")
    cmd = ["powershell", "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", str(START_SCRIPT),
           "-Port", str(endpoint.port or 8188), *flags]
    r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")  # PowerShell may print in the system code page
    out = (r.stdout + r.stderr).strip()
    if r.returncode != 0:
        raise ComfyStalled(f"start_comfyui.ps1 {' '.join(flags)} failed (exit {r.returncode}): {out[-600:]}")
    print(f"  [comfy] {out.splitlines()[-1] if out else 'started'}", flush=True)


def ensure_server() -> None:
    """Make sure a server answers; starts one when it is down."""
    wait_for_neighbour()
    if not server_up():
        _start()


_safe_mode = False  # set after an out-of-memory failure: every later restart in this process stays conservative


def restart_server(reason: str) -> None:
    """Kill and start ComfyUI. After a memory failure it comes back in -Safe mode (models unloaded after each job)."""
    global _safe_mode
    wait_for_neighbour()
    if is_oom_text(reason) or "RAM" in reason:
        _safe_mode = True
    print(f"  [comfy] restarting ComfyUI{' (safe mode)' if _safe_mode else ''}: {reason}", flush=True)
    _start("-Restart", *(["-Safe"] if _safe_mode else []))


def free_ram_gb() -> float:
    """Physical memory Windows can hand out right now (free + cache that can be dropped), in GB."""
    class Status(ctypes.Structure):
        _fields_ = [("length", ctypes.c_ulong), ("load", ctypes.c_ulong), ("total_phys", ctypes.c_ulonglong),
                    ("avail_phys", ctypes.c_ulonglong), ("total_page", ctypes.c_ulonglong), ("avail_page", ctypes.c_ulonglong),
                    ("total_virt", ctypes.c_ulonglong), ("avail_virt", ctypes.c_ulonglong), ("avail_ext", ctypes.c_ulonglong)]
    s = Status()
    s.length = ctypes.sizeof(s)
    if not ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(s)):
        return float("inf")  # cannot tell: do not restart over it
    return s.avail_phys / 2**30


def log_path() -> Path | None:
    """The server log written by start_comfyui.ps1 (newest one when several installs exist)."""
    if os.environ.get("COMFY_LOG"):
        return Path(os.environ["COMFY_LOG"])
    port = urllib.parse.urlsplit(HOST).port or 8188
    log_name = "comfy.log" if port == 8188 else f"comfy-{port}.log"
    found = [p for p in (Path(d) / "nest_egg" / log_name for d in (os.environ.get("COMFYUI_DIR", ""), "C:/ComfyUI", "D:/ComfyUI"))
             if p.parent.parent.exists() and p.exists()]
    return max(found, key=lambda p: p.stat().st_mtime) if found else None


def server_pid() -> int | None:
    """Process that owns the server port (for tests that freeze or kill it)."""
    port = HOST.rsplit(":", 1)[-1]
    r = subprocess.run(["powershell", "-NoProfile", "-Command",
                        f"(Get-NetTCPConnection -LocalPort {port} -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1).OwningProcess"],
                       capture_output=True, text=True, encoding="utf-8", errors="replace")
    return int(r.stdout.strip()) if r.stdout.strip().isdigit() else None


class Watchdog:
    """Per-job observer. Call wait() between polls; it raises ComfyStalled when the job should be abandoned."""

    def __init__(self, client_id: str):
        self.start = self.last_activity = time.monotonic()
        self.stall_s = STALL_S if server_warm() else COLD_STALL_S
        self.dead = 0
        self.low_ram_since = None
        self.ws = None
        self.log = log_path()
        self.log_pos = self.log.stat().st_size if self.log and self.log.exists() else 0
        try:  # progress and status messages are the heartbeat; without the websocket only the log and RAM checks remain
            from websockets.sync.client import connect
            self.ws = connect(HOST.replace("http", "ws", 1) + f"/ws?clientId={client_id}", open_timeout=10, max_size=None, ping_interval=None)
        except Exception as ex:  # noqa: BLE001 - library missing or server just died; polling still works
            print(f"  [comfy] no websocket heartbeat ({type(ex).__name__}); relying on log and RAM checks", flush=True)

    def close(self) -> None:
        if self.ws is not None:
            try:
                self.ws.close()
            except Exception:  # noqa: BLE001
                pass

    def _drain(self, seconds: float) -> None:
        end = time.monotonic() + seconds
        while True:
            left = end - time.monotonic()
            if left <= 0:
                return
            if self.ws is None:
                time.sleep(left)
                return
            try:
                self.ws.recv(timeout=left)
                self.last_activity = time.monotonic()
            except TimeoutError:
                return
            except Exception:  # noqa: BLE001 - socket closed: the poll below decides whether the server is gone
                self.ws = None

    def _new_log_text(self) -> str:
        if self.log is None or not self.log.exists():
            return ""
        size = self.log.stat().st_size
        if size < self.log_pos:  # log was recreated by a restart
            self.log_pos = 0
        with open(self.log, "rb") as f:
            f.seek(self.log_pos)
            data = f.read()
        self.log_pos = size
        return data.decode("utf-8", errors="ignore")

    def wait(self, seconds: float, poll_ok: bool) -> None:
        """Sleep/drain for `seconds`, then run the checks. poll_ok says whether the last HTTP poll succeeded."""
        self._drain(seconds)
        self.dead = 0 if poll_ok else self.dead + 1
        if self.dead >= DEAD_POLLS:
            raise ComfyStalled("server not answering")
        idle = time.monotonic() - self.last_activity
        if idle > self.stall_s:
            raise ComfyStalled(f"no progress for {idle:.0f} s (limit {self.stall_s:.0f} s)")
        for line in self._new_log_text().splitlines():
            if _FATAL_LOG.search(line) and not _RECOVERED.search(line):
                raise ComfyStalled(f"server log: {line.strip()[:200]}")
        ram = free_ram_gb()
        if ram >= MIN_FREE_RAM_GB:
            self.low_ram_since = None
        elif self.low_ram_since is None:
            self.low_ram_since = time.monotonic()
        elif time.monotonic() - self.low_ram_since > LOW_RAM_S:
            raise ComfyStalled(f"system RAM exhausted for {LOW_RAM_S:.0f} s ({ram:.2f} GB free, limit {MIN_FREE_RAM_GB} GB)")


def record_failure(job: str, reasons: list[str], prompt: str = "") -> str:
    """Append the failed job to FAIL_LOG and return the one-line message for the exception."""
    msg = f"job '{job}' failed after {len(reasons)} attempt(s): " + " | ".join(f"#{i + 1} {r}" for i, r in enumerate(reasons))
    FAIL_LOG.parent.mkdir(parents=True, exist_ok=True)
    with open(FAIL_LOG, "a", encoding="utf-8") as f:
        f.write(json.dumps({"time": time.strftime("%Y-%m-%d %H:%M:%S"), "job": job, "reasons": reasons, "prompt": prompt[:300]},
                           ensure_ascii=False) + "\n")
    return msg
