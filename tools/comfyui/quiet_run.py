"""Run a command without disturbing whoever is using this computer (Windows; elsewhere it just runs the command).

Usage: python tools/comfyui/quiet_run.py -- "<godot>" --path . res://tools/screenshot.tscn -- --out=...
gpu_lock.py runs everything through here, so commands that already go through the lock need no change.

- Windows open on a separate hidden desktop: nothing pops up, takes the focus or covers the screen. The picture is still rendered.
- The command and everything it starts stay below normal priority. Godot raises its own priority when it opens a window, so this
  is a limit on a job object, which it cannot undo.
- A Godot started directly gets the Dummy audio driver unless the command names one. Scripts that start Godot must pass it themselves.
Set NEST_EGG_FOREGROUND=1 to see the window (for example when someone wants to play). Self check: --self-test
"""
from __future__ import annotations

import os
import shutil
import subprocess
import sys
from pathlib import Path

DESKTOP = "NestEggQuiet"
BELOW_NORMAL = 0x4000


def quiet_arguments(argv: list[str]) -> list[str]:
    """Adds the silent audio driver to a Godot command that does not choose one."""
    engine_arguments = argv[1:argv.index("--")] if "--" in argv else argv[1:]
    if "godot" not in Path(argv[0]).name.lower() or "--headless" in engine_arguments or "--audio-driver" in engine_arguments:
        return argv
    return [argv[0], "--audio-driver", "Dummy", *argv[1:]]


def call(argv: list[str]) -> int:
    """Runs the command and returns its exit code."""
    if sys.platform != "win32" or os.environ.get("NEST_EGG_FOREGROUND") == "1":
        return subprocess.call(argv)
    return _call_on_hidden_desktop(quiet_arguments(argv))


def _call_on_hidden_desktop(argv: list[str]) -> int:
    import ctypes
    from ctypes import wintypes as w

    class StartupInfo(ctypes.Structure):
        _fields_ = [("cb", w.DWORD), ("reserved", w.LPWSTR), ("desktop", w.LPWSTR), ("title", w.LPWSTR),
                    ("x", w.DWORD), ("y", w.DWORD), ("width", w.DWORD), ("height", w.DWORD), ("columns", w.DWORD), ("rows", w.DWORD),
                    ("fill", w.DWORD), ("flags", w.DWORD), ("show", w.WORD), ("reserved_size", w.WORD), ("reserved_data", w.LPVOID),
                    ("stdin", w.HANDLE), ("stdout", w.HANDLE), ("stderr", w.HANDLE)]

    class ProcessInformation(ctypes.Structure):
        _fields_ = [("process", w.HANDLE), ("thread", w.HANDLE), ("pid", w.DWORD), ("tid", w.DWORD)]

    class JobLimits(ctypes.Structure):
        _fields_ = [("process_time", w.LARGE_INTEGER), ("job_time", w.LARGE_INTEGER), ("flags", w.DWORD),
                    ("min_working_set", ctypes.c_size_t), ("max_working_set", ctypes.c_size_t), ("active_processes", w.DWORD),
                    ("affinity", ctypes.c_size_t), ("priority_class", w.DWORD), ("scheduling_class", w.DWORD)]

    kernel, user = ctypes.WinDLL("kernel32", use_last_error=True), ctypes.WinDLL("user32", use_last_error=True)
    kernel.CreateJobObjectW.restype = kernel.GetCurrentProcess.restype = kernel.GetStdHandle.restype = w.HANDLE
    kernel.SetInformationJobObject.argtypes = [w.HANDLE, ctypes.c_int, w.LPVOID, w.DWORD]
    kernel.AssignProcessToJobObject.argtypes = [w.HANDLE, w.HANDLE]
    kernel.SetHandleInformation.argtypes = [w.HANDLE, w.DWORD, w.DWORD]
    kernel.WaitForSingleObject.argtypes = [w.HANDLE, w.DWORD]
    kernel.GetExitCodeProcess.argtypes = [w.HANDLE, ctypes.POINTER(w.DWORD)]
    kernel.TerminateProcess.argtypes = [w.HANDLE, w.UINT]
    kernel.CreateProcessW.argtypes = [w.LPCWSTR, w.LPWSTR, w.LPVOID, w.LPVOID, w.BOOL, w.DWORD, w.LPVOID, w.LPCWSTR, w.LPVOID, w.LPVOID]
    user.CreateDesktopW.argtypes = [w.LPCWSTR, w.LPCWSTR, w.LPVOID, w.DWORD, w.DWORD, w.LPVOID]
    user.CreateDesktopW.restype = w.HANDLE

    # This process joins the job, so everything it starts is in it too. Failing only means a normal priority: say so and go on.
    job = kernel.CreateJobObjectW(None, None)
    limits = JobLimits(flags=0x20, priority_class=BELOW_NORMAL)
    if not (kernel.SetInformationJobObject(job, 2, ctypes.byref(limits), ctypes.sizeof(limits))
            and kernel.AssignProcessToJobObject(job, kernel.GetCurrentProcess())):
        print(f"quiet_run: could not lower the priority: {ctypes.WinError(ctypes.get_last_error())}", file=sys.stderr)

    desktop = user.CreateDesktopW(DESKTOP, None, None, 0, 0x10000000, None)
    if not desktop:
        print(f"quiet_run: no hidden desktop, the window will be visible: {ctypes.WinError(ctypes.get_last_error())}", file=sys.stderr)
        return subprocess.call(argv)

    startup = StartupInfo(cb=ctypes.sizeof(StartupInfo), desktop=DESKTOP, flags=0x100)
    for name, number in (("stdin", -10), ("stdout", -11), ("stderr", -12)):
        handle = kernel.GetStdHandle(w.DWORD(number & 0xFFFFFFFF))
        if handle:
            kernel.SetHandleInformation(handle, 1, 1)
        setattr(startup, name, handle)
    sys.stdout.flush()
    sys.stderr.flush()
    process = ProcessInformation()
    line = ctypes.create_unicode_buffer(subprocess.list2cmdline([shutil.which(argv[0]) or argv[0], *argv[1:]]))
    if not kernel.CreateProcessW(None, line, None, None, True, 0, None, None, ctypes.byref(startup), ctypes.byref(process)):
        raise ctypes.WinError(ctypes.get_last_error())
    try:
        while kernel.WaitForSingleObject(process.process, 200) == 0x102:
            pass
    except KeyboardInterrupt:
        kernel.TerminateProcess(process.process, 130)
        raise
    code = w.DWORD()
    kernel.GetExitCodeProcess(process.process, ctypes.byref(code))
    return code.value


def self_test() -> int:
    godot = "C:/Godot/Godot_v4_console.exe"
    assert quiet_arguments([godot, "--path", "."]) == [godot, "--audio-driver", "Dummy", "--path", "."]
    assert quiet_arguments([godot, "a.tscn", "--", "--headless"])[1] == "--audio-driver"
    for untouched in ([godot, "--headless"], [godot, "--audio-driver", "WASAPI"], ["bash", "run.sh"]):
        assert quiet_arguments(untouched) == untouched
    assert call([sys.executable, "-c", "import sys; sys.exit(7)"]) == 7
    if sys.platform == "win32":
        # The grandchild tries to raise itself the way Godot does, and must stay where it is.
        probe = ("import ctypes, sys; k = ctypes.windll.kernel32; k.GetCurrentProcess.restype = ctypes.c_void_p; me = ctypes.c_void_p(k.GetCurrentProcess());"
                 "k.SetPriorityClass(me, 0x8000); u = ctypes.windll.user32; u.GetThreadDesktop.restype = ctypes.c_void_p;"
                 "name = ctypes.create_unicode_buffer(64); u.GetUserObjectInformationW(ctypes.c_void_p(u.GetThreadDesktop(k.GetCurrentThreadId())), 2, name, 128, None);"
                 f"sys.exit(0 if k.GetPriorityClass(me) == {BELOW_NORMAL} and name.value == '{DESKTOP}' else 1)")
        nested = f"import subprocess, sys; sys.exit(subprocess.call([sys.executable, '-c', {probe!r}]))"
        assert call([sys.executable, "-c", nested]) == 0, "the command must run on the hidden desktop, below normal priority"
    print("quiet_run: ok")
    return 0


def main() -> int:
    argv = sys.argv[1:]
    if argv == ["--self-test"]:
        return self_test()
    if argv and argv[0] == "--":
        argv = argv[1:]
    if not argv:
        print(__doc__)
        return 2
    return call(argv)


if __name__ == "__main__":
    sys.exit(main())
