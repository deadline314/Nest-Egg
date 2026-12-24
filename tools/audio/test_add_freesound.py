"""add_freesound.py 指定編號時的檢查：只收 CC0、只收指定的那一個。不連網。用法：python tools/audio/test_add_freesound.py"""
import unittest

import add_freesound as fs

PLAYER = '<div class="bw-player" data-sound-id="%s" data-mp3="https://cdn.freesound.org/previews/1/%s_9-lq.mp3" data-title="Hit &amp; run" data-duration="1.5" data-num-downloads="7">'
CC0 = '<a href="http://creativecommons.org/publicdomain/zero/1.0/">'
BY = '<a href="https://creativecommons.org/licenses/by/4.0/">'


class SoundFromPageTest(unittest.TestCase):
    def test_reads_the_named_sound(self):
        page = CC0 + PLAYER % ("22", "22") + PLAYER % ("11", "11") + '<a href="/people/some%20one/sounds/11/">'
        sound = fs.sound_from_page("11", page)
        self.assertEqual((sound["id"], sound["user"], sound["title"]), ("11", "some one", "Hit & run"))
        self.assertTrue(sound["mp3"].endswith("11_9-hq.mp3"))

    def test_refuses_other_licenses(self):
        for page in (BY, "", CC0 + BY):
            with self.assertRaises(SystemExit):
                fs.sound_from_page("11", page + PLAYER % ("11", "11"))

    def test_refuses_a_page_without_the_sound(self):
        with self.assertRaises(SystemExit):
            fs.sound_from_page("11", CC0 + PLAYER % ("22", "22"))


if __name__ == "__main__":
    unittest.main()
