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

    def test_snippet_is_saved_edited_and_deleted(self):
        self.app.save_snippet({"type": "image", "path": str(self.source), "mime": "image/png", "name": "印", "folder": "仕事"})
        item = json.loads(self.app.SNIPPETS.read_text())[0]
        self.assertEqual(Path(item["path"]).read_bytes(), b"png")
        self.app.save_snippet({**item, "name": "角印"})
        self.assertEqual([i["name"] for i in json.loads(self.app.SNIPPETS.read_text())], ["角印"])
        self.app.delete_snippet(item)
        self.assertEqual(json.loads(self.app.SNIPPETS.read_text()), [])
        self.assertFalse(Path(item["path"]).exists())
        self.assertTrue(self.source.exists())

    def test_recent_files_are_newest_first_and_skip_hidden(self):
        folder = self.home / "dl"
        folder.mkdir()
        for age, name in enumerate(["new.txt", "old.txt", ".hidden", "x.part"]):
            (folder / name).write_text("x")
            os.utime(folder / name, (1000 - age, 1000 - age))
        self.app.save_settings({"folders": [str(folder), "/no/such"]})
        self.assertEqual([Path(p).name for p in self.app.recent_files()], ["new.txt", "old.txt"])

    def test_files_are_pasted_as_uris(self):
        out = self.app.groups([{"type": "file", "path": "/a b"}, {"type": "file", "path": "/c"}])
        self.assertEqual(out, [("text/uri-list", b"file:///a%20b\r\nfile:///c\r\n")])

    def test_url_info_is_off_by_default_and_refuses_private_hosts(self):
        with self.assertRaises(PermissionError):
            self.app.url_info({"url": "https://example.com"})
        for url in ("http://127.0.0.1/", "http://192.168.1.1/", "http://[::1]/", "file:///etc/passwd"):
            with self.assertRaises(ValueError):
                self.app.fetch(url, 10, 0)

    def test_convert_resizes_to_every_format(self):
        import subprocess
        self.app.WORK = self.home / "work"
        subprocess.run(["magick", "-size", "80x40", "xc:red", str(self.source)], check=True)
        for kind in self.app.FORMATS:
            made = self.app.convert({"path": str(self.source), "format": kind, "width": 40, "height": 20, "quality": 70})
            self.assertGreater(made["bytes"], 0)
            if kind != "avif":
                size = subprocess.run(["magick", "identify", "-format", "%m %wx%h", made["path"]], capture_output=True, text=True).stdout
                self.assertEqual(size, f"{kind.upper()} 40x20")

    def test_save_image_creates_missing_folder(self):
        folder = self.home / "Pictures"
        with mock.patch.object(self.app, "user_dir", return_value=str(folder)):
            saved = self.app.save_image({"path": str(self.source)})
        self.assertEqual(Path(saved["path"]).parent, folder)
        self.assertEqual(Path(saved["path"]).read_bytes(), self.source.read_bytes())


if __name__ == "__main__":
    unittest.main()
