import importlib.util
import json
import os
import tempfile
import unittest
from pathlib import Path
from unittest import mock

ROOT = Path(__file__).resolve().parent.parent


class OmapetaTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.home = Path(tmp.name)
        env = mock.patch.dict(os.environ, {"HOME": tmp.name, "XDG_STATE_HOME": ""})
        env.start()
        self.addCleanup(env.stop)
        spec = importlib.util.spec_from_file_location("omapeta", ROOT / "omapeta.py")
        self.app = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(self.app)
        self.app.OWN.mkdir(parents=True)
        self.source = self.home / "abc.png"
        self.source.write_bytes(b"png")
        self.image = {"type": "image", "path": str(self.source), "mime": "image/png"}

    def test_pinned_image_survives_history_and_unpin_removes_copy(self):
        self.app.toggle_pin(self.image)
        self.source.unlink()
        pin = json.loads(self.app.PINS.read_text())[0]
        self.assertEqual(Path(pin["path"]).read_bytes(), b"png")
        self.app.toggle_pin(pin)
        self.assertEqual(json.loads(self.app.PINS.read_text()), [])
        self.assertFalse(Path(pin["path"]).exists())

    def test_saved_files_are_private(self):
        self.app.toggle_pin(self.image)
        self.assertEqual(self.app.PINS.stat().st_mode & 0o077, 0)
        self.assertEqual((self.app.IMAGES / "abc.png").stat().st_mode & 0o077, 0)

    def test_texts_join_and_images_stay_apart(self):
        text = lambda value: {"type": "text", "text": value}
        self.assertEqual(
            self.app.groups([text("a"), text("b"), self.image, text("c")]),
            [(None, b"a\nb"), ("image/png", b"png"), (None, b"c")],
        )

    def test_ocr_forgets_images_that_left_the_history(self):
        self.app.HISTORY.parent.mkdir(parents=True)
        self.app.HISTORY.write_text(json.dumps([self.image]))
        with mock.patch.object(self.app, "ocr_languages", return_value="eng"), \
             mock.patch.object(self.app.shutil, "which", return_value="x"), \
             mock.patch.object(self.app, "read_image", return_value="hello") as read:
            self.app.index_images()
            self.app.index_images()
            self.assertEqual(read.call_count, 1)
            self.assertEqual(json.loads(self.app.OCR.read_text())["texts"], {"abc.png": "hello"})
            self.app.HISTORY.write_text("[]")
            self.app.index_images()
            self.assertEqual(json.loads(self.app.OCR.read_text())["texts"], {})


if __name__ == "__main__":
    unittest.main()
