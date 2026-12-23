"""Generation waits for another model on the card without holding the lock, and gives up with a clear message."""
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import comfy_api
import comfy_guard


class GpuNeighbourTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.held_while_waiting = []
        for name, value in (("LOCK_PATH", Path(folder.name) / "comfy.lock"), ("OWNER_PATH", Path(folder.name) / "comfy.owner"),
                            ("FAIL_LOG", Path(folder.name) / "failures.log"), ("NEIGHBOUR_LIMIT_S", 1.0)):
            patcher = patch.object(comfy_guard, name, value)
            patcher.start()
            self.addCleanup(patcher.stop)
        patcher = patch.object(comfy_guard.time, "sleep", lambda _s: self.held_while_waiting.append(comfy_guard._lock_held))
        patcher.start()
        self.addCleanup(patcher.stop)

    def _neighbour(self, *answers):
        patcher = patch.object(comfy_guard, "neighbour_running", side_effect=[*answers, *[False] * 20])
        patcher.start()
        self.addCleanup(patcher.stop)

    def test_waits_before_the_job(self):
        self._neighbour(True, True, False)
        with patch.object(comfy_api, "_run_once", return_value=["done"]):
            self.assertEqual(comfy_api.run({}, "job"), ["done"])
        self.assertEqual(self.held_while_waiting, [False, False])

    def test_lock_is_released_when_it_starts_after_the_lock_was_taken(self):
        self._neighbour(False, True, True, False)   # free, then busy inside the lock, then waiting outside it

        def job(_graph, _name):
            comfy_guard.ensure_server()
            return ["done"]

        with patch.object(comfy_api, "_run_once", side_effect=job), patch.object(comfy_guard, "server_up", return_value=True):
            self.assertEqual(comfy_api.run({}, "job"), ["done"])
        self.assertEqual(self.held_while_waiting, [False])

    def test_restart_after_a_stall_also_waits_outside_the_lock(self):
        self._neighbour(False, True, True, False)
        with patch.object(comfy_api, "_run_once", side_effect=[comfy_guard.ComfyStalled("device lost"), ["done"]]), \
                patch.object(comfy_guard, "_start") as start:
            self.assertEqual(comfy_api.run({}, "job"), ["done"])
        self.assertEqual(self.held_while_waiting, [False])
        self.assertEqual(start.call_count, 1)

    def test_retries_still_end(self):
        self._neighbour()
        with patch.object(comfy_api, "_run_once", side_effect=comfy_guard.ComfyStalled("hung")) as job, patch.object(comfy_guard, "_start") as start:
            with self.assertRaisesRegex(comfy_guard.ComfyFailure, "3 attempt"):
                comfy_api.run({}, "job", retries=2)
        self.assertEqual((job.call_count, start.call_count), (3, 2))

    def test_gives_up_with_the_name_of_the_program(self):
        with patch.object(comfy_guard, "neighbour_running", return_value=True), patch.object(comfy_guard, "NEIGHBOUR_LIMIT_S", 0.05), \
                self.assertRaisesRegex(comfy_guard.ComfyFailure, comfy_guard.WAIT_FOR_PROCESS):
            comfy_api.run({}, "job")
        self.assertFalse(comfy_guard._lock_held)

    def test_no_program_named_means_no_wait(self):
        with patch.object(comfy_guard, "WAIT_FOR_PROCESS", ""):
            self.assertFalse(comfy_guard.neighbour_running())


if __name__ == "__main__":
    unittest.main()
