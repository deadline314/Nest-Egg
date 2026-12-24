"""音訊建置增量快取的測試（NE-197）：合成的小檔，不依賴下載的素材。

用法：python tools/audio/test_build_incremental.py
"""
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

sys.path.insert(0, str(Path(__file__).resolve().parent))
import numpy as np  # noqa: E402

import build_audio as build  # noqa: E402


def make_job(source: Path, gain_db: float = 0.0) -> dict:
    spec = {"mode": "shot", "target_db": -16.0, "gain_db": gain_db, "quality": 4.0}
    return {"layers": [{"path": source, "spec": spec, "delay_ms": 0.0, "segment": None}], "spec": spec}


class BuildCacheTest(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        patcher = mock.patch.object(build, "ROOT", self.root)
        patcher.start()
        self.addCleanup(patcher.stop)
        self.addCleanup(self.tmp.cleanup)
        self.cache_path = self.root / "build_cache.json"
        self.source = self.root / "src.wav"
        self.source.write_bytes(b"source-one")
        self.out = self.root / "out.ogg"
        self.out.write_bytes(b"encoded-one")

    def cache(self, **kwargs) -> "build.BuildCache":
        return build.BuildCache(self.cache_path, **{"read": True, "write": True, **kwargs})

    def test_an_output_is_fresh_only_after_it_was_recorded(self):
        cache = self.cache()
        fp = cache.fingerprint(cache.job_payload(make_job(self.source)))
        self.assertFalse(cache.fresh(self.out, fp), "never built → must be built")
        cache.record(self.out, fp)
        self.assertTrue(cache.fresh(self.out, fp))

    def test_the_cache_survives_a_save_and_reload(self):
        cache = self.cache()
        fp = cache.fingerprint(cache.job_payload(make_job(self.source)))
        cache.record(self.out, fp)
        cache.save()
        reloaded = self.cache()
        self.assertTrue(reloaded.fresh(self.out, reloaded.fingerprint(reloaded.job_payload(make_job(self.source)))))

    def test_a_changed_source_or_parameter_changes_the_fingerprint(self):
        cache = self.cache()
        base = cache.fingerprint(cache.job_payload(make_job(self.source)))
        self.assertNotEqual(base, cache.fingerprint(cache.job_payload(make_job(self.source, gain_db=2.0))), "parameter changed")
        self.assertNotEqual(base, cache.fingerprint(cache.job_payload(make_job(self.source), speed=1.5)), "speed variant is its own output")
        other = self.root / "other.wav"
        other.write_bytes(b"source-two")
        self.assertNotEqual(base, cache.fingerprint(cache.job_payload(make_job(other))), "different source content")
        fresh_cache = self.cache()
        self.assertEqual(base, fresh_cache.fingerprint(fresh_cache.job_payload(make_job(self.source))), "same inputs → same fingerprint in a new process")

    def test_an_edited_source_file_in_place_is_noticed(self):
        cache = self.cache()
        fp = cache.fingerprint(cache.job_payload(make_job(self.source)))
        self.source.write_bytes(b"source-changed")
        again = self.cache()
        self.assertNotEqual(fp, again.fingerprint(again.job_payload(make_job(self.source))))

    def test_an_output_touched_by_hand_is_rebuilt_unless_adopted(self):
        cache = self.cache()
        fp = cache.fingerprint(cache.job_payload(make_job(self.source)))
        cache.record(self.out, fp)
        cache.save()
        self.out.write_bytes(b"encoded-by-another-machine")
        self.assertFalse(self.cache().fresh(self.out, fp), "bytes differ from what was recorded → rebuild")
        adopting = self.cache(adopt=True)
        self.assertTrue(adopting.fresh(self.out, fp), "--adopt trusts a matching fingerprint")
        adopting.save()
        self.assertTrue(self.cache().fresh(self.out, fp), "after adopting, the next normal run skips it")

    def test_a_missing_output_is_always_rebuilt(self):
        cache = self.cache()
        fp = cache.fingerprint(cache.job_payload(make_job(self.source)))
        cache.record(self.out, fp)
        self.out.unlink()
        self.assertFalse(cache.fresh(self.out, fp))
        self.assertFalse(self.cache(adopt=True).fresh(self.out, fp))

    def test_force_and_scratch_modes_never_skip(self):
        cache = self.cache()
        fp = cache.fingerprint(cache.job_payload(make_job(self.source)))
        cache.record(self.out, fp)
        cache.save()
        self.assertFalse(self.cache(read=False).fresh(self.out, fp))

    def test_a_broken_cache_file_means_rebuild_everything_without_crashing(self):
        self.cache_path.write_text("{ not json", encoding="utf-8")
        cache = self.cache()
        fp = cache.fingerprint(cache.job_payload(make_job(self.source)))
        self.assertFalse(cache.fresh(self.out, fp))

    def test_read_only_modes_do_not_write_the_cache(self):
        cache = self.cache(read=False, write=False)
        cache.record(self.out, "x")
        cache.save()
        self.assertFalse(self.cache_path.exists())

    def test_prune_drops_outputs_that_are_no_longer_wanted(self):
        cache = self.cache()
        cache.record(self.out, "x")
        cache.prune(set())
        self.assertEqual(cache.outputs, {})


class OnlyFlagTest(unittest.TestCase):
    def test_only_without_ids_is_an_error_instead_of_rebuilding_everything(self):
        with mock.patch.object(sys, "argv", ["build_audio.py", "--only"]), self.assertRaises(SystemExit) as raised:
            build.main()
        self.assertNotEqual(raised.exception.code, 0)

    def test_the_license_registry_can_be_worked_out_without_the_raw_files(self):
        pipeline = {"sfx": {"gun": {"variants": [{"pack": "a", "file": "1.wav"}]},
                            "hit": {"variants": [{"layers": [{"pack": "a", "file": "2.wav"}, {"pack": "b", "file": "3.wav"}]}]},
                            "burst": {"variants": [{"pack": "b", "file": "4.wav", "split": 3}]}},
                    "music": {"theme": {"pack": "c", "file": "t.ogg"}}}
        bank = {"sounds": {"gun": {"files": ["gun_01", "gun_02"]}, "hit": {"files": ["hit_01"]}, "burst": {"files": ["burst_01", "burst_02"]}}}
        used = build.all_uses(pipeline, bank)
        self.assertEqual(set(used["a"]["outputs"]), {"gun_01", "gun_02", "hit_01"}, "a padded variant comes from the first one")
        self.assertEqual(set(used["b"]["files"]), {"3.wav", "4.wav"})
        self.assertEqual(set(used["b"]["outputs"]), {"hit_01", "burst_01", "burst_02"})
        self.assertEqual(used["c"]["outputs"], [build.MUSIC_RES + "theme.ogg"])

    def test_only_removes_leftovers_of_the_named_sounds(self):
        with tempfile.TemporaryDirectory() as folder:
            for name in ("shot_01.ogg", "shot_02.ogg", "shot_02_x125.ogg", "shot_big_01.ogg", "step_01.ogg"):
                (Path(folder) / name).touch()
            stale = build.stale_outputs(Path(folder), ["shot"], {"shot_01.ogg"})
        self.assertEqual([p.name for p in stale], ["shot_02.ogg", "shot_02_x125.ogg"])


class SoftenPeaksTest(unittest.TestCase):
    def test_a_spike_is_flattened_without_changing_the_order_or_the_ceiling(self):
        x = np.array([0.0, 0.1, 0.2, 1.0, -0.2, -0.1], dtype=np.float32)
        y = build.soften_peaks(x, 8.0)
        self.assertAlmostEqual(float(np.abs(y).max()), 1.0, places=5)
        self.assertGreater(float(y[2]), 0.4, "the body comes up against the spike")
        self.assertTrue(np.all(np.diff(y[:4]) > 0) and y[4] == -y[2], "monotonic and symmetric")

    def test_silence_stays_silence(self):
        self.assertFalse(build.soften_peaks(np.zeros(8, dtype=np.float32), 8.0).any())


class FlattenTipsTest(unittest.TestCase):
    def test_only_the_tips_change(self):
        x = np.array([0.0, 0.3, -0.4, 0.95, -1.0], dtype=np.float32)
        y = build.flatten_tips(x, -4.5)
        np.testing.assert_array_equal(y[:3], x[:3])
        self.assertLessEqual(float(np.abs(y).max()), build.lib.from_db(-4.5) + 1e-6)
        self.assertLess(y[4], y[2])
        self.assertIs(build.flatten_tips(x, None), x)


class WrapTest(unittest.TestCase):
    def test_a_layered_mix_is_wrapped_into_a_loop_after_mixing(self):
        sr = build.lib.SR
        mix = np.linspace(-0.5, 0.5, sr, dtype=np.float32)  # 頭尾差很多：不收尾就會有喀聲
        spec = {"wrap_ms": 200.0, "target_db": -20.0, "gain_db": 0.0}
        original, build.mix_layers = build.mix_layers, lambda job: mix
        try:
            out = build.render_job({"layers": [{}, {}], "spec": spec})
        finally:
            build.mix_layers = original
        self.assertEqual(len(out), sr - int(sr * 0.2))
        self.assertLess(abs(float(out[0] - out[-1])), 0.01)


if __name__ == "__main__":
    unittest.main()
