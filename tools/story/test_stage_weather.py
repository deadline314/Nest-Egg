"""CPU regression: generated weather layers must match stage intent and committed JSON."""

from __future__ import annotations

import json
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import build_ch1_story as story
import ch1_runtime_backend


ROOT = Path(__file__).resolve().parents[2]
FORMAL_STAGE_DIR = ROOT / "data" / "cutscene" / "stages"
INDOOR_STAGES = {
    "ch1_revival_room",
    "ch1_revival_lounge",
}
OUTDOOR_RAIN_STAGES = {"ch1_rooftop", "ch1_dawn_noodle_stall"}


WEATHER_STAGES = OUTDOOR_RAIN_STAGES | {
    "rainy_harbor", "ch2_phone_booth", "ch2_market_pass", "ch2_rooftop_tea", "ch2_rooftop_watcher",
    "ch2_medic_transport",  # 只下在打開的鐵門外與通風窗外
    "ch2_collection_desk",  # BG-115：市場白天的雨，收帳桌擺在街上
    "ch2_rent_window",  # BG-115：雨只下在窗口後面的街上
    "ch2_rooftop_tea_morning",  # BG-118：S03 早上的天台，同一把傘下
    "ch4_rail_handoff",  # ST-70：工作廊天窗下的雨，只落在欄杆那一段
    "ch4_bedside_tap",  # ST-70：雨只在病房的雨窗裡
    "ch5_booth_call",  # ST-71：第二章同一條電話亭巷的雨
    "ch5_flood_street",  # ST-83：洪水那一夜的港區街道，整段露天
    "ch6_b10_booth",  # ST-72：廣播站外的電話亭，露天
    "ch6_plaza_speaker",  # ST-72：港區廣場夜裡的雨，整片露天
    "ch6_plaza_board",  # ST-92：同一個廣場的大螢幕前面，整片露天
}


def rain_layers(stage: dict) -> list[dict]:
    return [layer for layer in stage["layers"] if layer.get("kind") == "rain"]


class StageWeatherRegression(unittest.TestCase):
    def test_all_rain_stages_have_authored_outdoor_support(self) -> None:
        rainy = set()
        for path in FORMAL_STAGE_DIR.glob("*.json"):
            stage = json.loads(path.read_text(encoding="utf-8"))
            if rain_layers(stage):
                rainy.add(path.stem)
        self.assertEqual(rainy, WEATHER_STAGES)
        shaft = json.loads((FORMAL_STAGE_DIR / "shaft_descent.json").read_text(encoding="utf-8"))
        self.assertEqual(shaft["camera"], {"pos": [320, -80], "zoom": 1.0})
        self.assertTrue(any(layer.get("kind") == "sprite" for layer in shaft["layers"]))

    def test_chapter_story_output_remains_unchanged(self) -> None:
        with tempfile.TemporaryDirectory(prefix="ne-stage-story-") as temp_dir:
            generated_path = Path(temp_dir) / "ch1_kasa.json"
            with patch.object(ch1_runtime_backend, "OUT", generated_path), patch.object(story, "STAGE_DIR", temp_dir):
                self.assertEqual(ch1_runtime_backend.main(), 0)
            generated = json.loads(generated_path.read_text(encoding="utf-8"))
        formal = json.loads((ROOT / "data" / "story" / "ch1_kasa.json").read_text(encoding="utf-8"))
        self.assertEqual(generated, formal)

    def test_generator_outputs_match_formal_chapter_one_stages(self) -> None:
        self.assertEqual(set(story.STAGES), INDOOR_STAGES | OUTDOOR_RAIN_STAGES)
        with tempfile.TemporaryDirectory(prefix="ne-stage-weather-") as temp_dir:
            original_stage_dir = story.STAGE_DIR
            story.STAGE_DIR = temp_dir
            try:
                for stage_id, (scene, top, bottom, rain, glow, extra) in story.STAGES.items():
                    with self.subTest(stage=stage_id):
                        story.write_stage(stage_id, scene, top, bottom, rain, glow, extra)
                        generated = json.loads(
                            (Path(temp_dir) / f"{stage_id}.json").read_text(encoding="utf-8")
                        )
                        formal = json.loads(
                            (FORMAL_STAGE_DIR / f"{stage_id}.json").read_text(encoding="utf-8")
                        )
                        self.assertEqual(generated, formal)
                        if stage_id in INDOOR_STAGES:
                            self.assertEqual(rain_layers(generated), [])
                        else:
                            self.assertEqual(len(rain_layers(generated)), 1)
            finally:
                story.STAGE_DIR = original_stage_dir


if __name__ == "__main__":
    unittest.main(verbosity=2)
