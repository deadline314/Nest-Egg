"""Check OS lock exclusion and the common lock path used by linked worktrees."""
import subprocess
import sys
import unittest
import tempfile
import time
from pathlib import Path

HERE = Path(__file__).resolve().parent


class GpuLockTest(unittest.TestCase):
    def test_exclusion_and_release(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        lock_path = str(Path(temporary.name) / "comfy.lock")
        prefix = f"import sys; from pathlib import Path; sys.path.insert(0, {str(HERE)!r}); import comfy_guard; comfy_guard.LOCK_PATH=Path({lock_path!r}); "
        holder = subprocess.Popen([sys.executable, '-u', '-c', prefix +
            "\nwith comfy_guard.server_lock():\n print('locked', flush=True)\n input()"],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
        contender = None
        try:
            self.assertEqual(holder.stdout.readline().strip(), 'locked')
            contender = subprocess.Popen([sys.executable, '-u', '-c', prefix +
                "\nwith comfy_guard.server_lock():\n print('acquired', flush=True)"],
                stdout=subprocess.PIPE, text=True)
            with self.assertRaises(subprocess.TimeoutExpired):
                contender.communicate(timeout=0.3)
            holder.communicate('\n', timeout=5)
            output, _ = contender.communicate(timeout=6)
            self.assertIn('acquired', output)
            self.assertEqual(contender.returncode, 0)
        finally:
            for process in [holder, contender]:
                if process is not None and process.poll() is None:
                    process.kill()
                    process.wait()

    def test_dead_holder_releases(self):
        """A holder killed without cleanup (crash, reboot, task kill) must not block the next job."""
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        lock_path = str(Path(temporary.name) / "comfy.lock")
        prefix = f"import sys; from pathlib import Path; sys.path.insert(0, {str(HERE)!r}); import comfy_guard; comfy_guard.LOCK_PATH=Path({lock_path!r}); comfy_guard.OWNER_PATH=Path({lock_path!r} + '.owner'); "
        holder = subprocess.Popen([sys.executable, '-u', '-c', prefix +
            "\nwith comfy_guard.server_lock():\n print('locked', flush=True)\n input()"],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
        self.assertEqual(holder.stdout.readline().strip(), 'locked')
        holder.kill()
        holder.wait()
        contender = subprocess.run([sys.executable, '-u', '-c', prefix +
            "\nwith comfy_guard.server_lock():\n print('acquired', flush=True)"],
            capture_output=True, text=True, timeout=10)
        self.assertIn('acquired', contender.stdout)

    def test_turns(self):
        """First come, first served, with a picture between two screenshots; the ticket of a killed job is skipped."""
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        folder = Path(temporary.name)
        (folder / "comfy_queue").mkdir()
        (folder / "comfy_queue" / "00000000000000000001-999999-screen").touch()
        prefix = (f"import sys; from pathlib import Path; sys.path.insert(0, {str(HERE)!r}); import comfy_guard; "
                  f"comfy_guard.LOCK_PATH=Path({str(folder / 'comfy.lock')!r}); comfy_guard.OWNER_PATH=Path({str(folder / 'comfy.owner')!r}); ")
        holder = subprocess.Popen([sys.executable, '-u', '-c', prefix +
            "\nwith comfy_guard.server_lock():\n print('locked', flush=True)\n input()"],
            stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
        self.assertEqual(holder.stdout.readline().strip(), 'locked')
        order = folder / "order.txt"
        waiting = []
        for name, kind in [("s1", "screen"), ("s2", "screen"), ("p1", "picture")]:
            waiting.append(subprocess.Popen([sys.executable, '-c', prefix +
                f"\nwith comfy_guard.server_lock({kind!r}):\n open({str(order)!r}, 'a').write({name!r} + ' ')"]))
            deadline = time.time() + 10
            while len(list((folder / "comfy_queue").glob("*-*-*"))) < len(waiting) and time.time() < deadline:
                time.sleep(0.05)
        holder.communicate('\n', timeout=5)
        for process in waiting:
            self.assertEqual(process.wait(timeout=20), 0)
        self.assertEqual(order.read_text().split(), ["p1", "s1", "s2"])

    def test_common_checkout(self):
        import comfy_guard
        common = subprocess.check_output(['git', 'rev-parse', '--path-format=absolute',
                                          '--git-common-dir'], cwd=HERE, text=True).strip()
        self.assertEqual(comfy_guard.LOCK_PATH, Path(common).parent / 'assets_src/work/comfy.lock')


if __name__ == '__main__':
    unittest.main()
