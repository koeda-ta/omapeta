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
        self.assertEqual((self.app.OWN / "images" / "abc.png").stat().st_mode & 0o077, 0)

    def test_localsend_splits_text_from_files(self):
        link = {"type": "text", "text": self.source.as_uri() + "\r\n"}
        entries = [{"type": "text", "text": "a"}, self.image, link, {"type": "text", "text": "b"}]
        self.assertEqual(self.app.localsend.split(entries), ("a\nb", [str(self.source)] * 2))

    def test_localsend_searches_only_private_neighbours(self):
        address = lambda name, ip, prefix: {"ifname": name, "addr_info": [{"family": "inet", "local": ip, "prefixlen": prefix}]}
        hosts = self.app.localsend.networks([
            address("wlan0", "192.168.1.5", 16), address("docker0", "172.17.0.1", 16), address("eth0", "8.8.8.8", 24)])
        self.assertEqual(len(hosts), 253)
        self.assertTrue(all(host.startswith("192.168.1.") for host in hosts))
        self.assertNotIn("192.168.1.5", hosts)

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

    def test_ocr_reads_again_when_the_method_changes(self):
        self.app.HISTORY.parent.mkdir(parents=True)
        self.app.HISTORY.write_text(json.dumps([self.image]))
        self.app.OCR.parent.mkdir(parents=True, exist_ok=True)
        self.app.OCR.write_text(json.dumps({"languages": "eng", "texts": {"abc.png": "old"}}))
        with mock.patch.object(self.app, "ocr_languages", return_value="eng"), \
             mock.patch.object(self.app.shutil, "which", return_value="x"), \
             mock.patch.object(self.app, "read_image", return_value="new"):
            self.app.index_images()
        self.assertEqual(json.loads(self.app.OCR.read_text())["texts"], {"abc.png": "new"})

    def test_image_is_read_both_ways(self):
        with mock.patch.object(self.app, "enlarged", return_value=b"big"), \
             mock.patch.object(self.app, "run_tesseract", side_effect=["a", "b"]):
            self.assertEqual(self.app.read_image("x.png", "eng"), "a\nb")
        with mock.patch.object(self.app, "enlarged", return_value=b""), \
             mock.patch.object(self.app, "run_tesseract", return_value="b") as run:
            self.assertEqual(self.app.read_image("x.png", "eng"), "b")
            self.assertEqual(run.call_count, 1)

    def test_missing_japanese_data_is_reported_unless_languages_were_chosen(self):
        with mock.patch.dict(self.app.os.environ):
            self.app.os.environ.pop("OMARCHY_OCR_LANGS", None)
            self.assertFalse(self.app.reads_japanese("eng"))
            self.assertTrue(self.app.reads_japanese("jpn+eng"))
            self.app.os.environ["OMARCHY_OCR_LANGS"] = "eng"
            self.assertTrue(self.app.reads_japanese("eng"))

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

    def secure_setup(self):
        self.app.WORK = self.home / "work"
        self.app.VIEW = self.app.WORK / "view"
        self.app.TEMPORARY = self.app.WORK / "temporary.json"
        self.app.WORK.mkdir()
        self.app.STANDARD_IMAGES.mkdir(parents=True)
        shot = self.app.STANDARD_IMAGES / "shot.png"
        shot.write_bytes(b"secret-image")
        self.app.HISTORY.write_text(json.dumps([
            {"type": "text", "text": "secret-text"},
            {"type": "image", "path": str(shot), "mime": "image/png", "capturedAt": "x"}]))
        self.app.toggle_pin({"type": "image", "path": str(shot), "mime": "image/png"})
        self.app.save_snippet({"type": "text", "text": "secret-snippet", "name": "n"})
        self.ring = {}
        vault = self.app.vault
        vault._key = None
        def ensure():
            vault._key = self.ring.setdefault("key", os.urandom(32))
        for name, fake in (("ensure_key", ensure), ("find_key", lambda: self.ring.get("key")),
                           ("forget_key", self.ring.clear)):
            patch = mock.patch.object(vault, name, fake)
            patch.start()
            self.addCleanup(patch.stop)
        patch = mock.patch.object(self.app, "switch_standard")
        self.switch = patch.start()
        self.addCleanup(patch.stop)
        return shot

    def plain_on_disk(self):
        """メモリ上の写しを除き、平文が残っているファイル。"""
        return [path.name for path in self.home.rglob("*") if path.is_file()
                and self.app.WORK not in path.parents and b"secret-" in path.read_bytes()]

    def test_recording_encrypts_everything_and_can_go_back(self):
        shot = self.secure_setup()
        self.app.start_recording(None)
        self.assertEqual(self.plain_on_disk(), [])
        self.assertFalse(shot.exists())
        data = self.app.load()
        self.assertEqual(data["history"][0], {"type": "text", "text": "secret-text"})
        # 再起動で写しが消えても、暗号化した側から戻る。
        self.app.shutil.rmtree(self.app.VIEW)
        data = self.app.load()
        for entry in (data["history"][1], data["pins"][0]):
            self.assertEqual(Path(entry["path"]).read_bytes(), b"secret-image")
        self.assertEqual(self.app.key(data["history"][1]), self.app.key(data["pins"][0]))
        self.app.stop_recording(None)
        self.assertEqual([call.args[0] for call in self.switch.call_args_list], [False, False, True])
        back = json.loads(self.app.HISTORY.read_text())
        self.assertEqual(back[0]["text"], "secret-text")
        self.assertEqual(Path(back[1]["path"]).read_bytes(), b"secret-image")
        self.assertEqual(json.loads(self.app.SNIPPETS.read_text())[0]["text"], "secret-snippet")
        self.assertEqual(Path(json.loads(self.app.PINS.read_text())[0]["path"]).read_bytes(), b"secret-image")
        self.assertEqual(list(self.app.OWN.rglob("*.enc")), [])

    def test_failed_switch_keeps_the_original_history(self):
        shot = self.secure_setup()
        with mock.patch.object(self.app, "move_own", side_effect=OSError):
            with self.assertRaises(OSError):
                self.app.start_recording(None)
        self.assertEqual(self.switch.call_args.args, (True,))
        self.assertTrue(shot.exists())
        self.assertIn("secret-text", self.app.HISTORY.read_text())
        self.assertFalse(self.app.secure())

    def test_failed_return_keeps_recording_encrypted(self):
        self.secure_setup()
        self.app.start_recording(None)
        def refuse(on):
            if on:
                raise OSError
        self.switch.side_effect = refuse
        with self.assertRaises(OSError):
            self.app.stop_recording(None)
        self.assertTrue(self.app.secure())
        self.assertEqual(self.app.load()["history"][0]["text"], "secret-text")
        self.assertEqual(self.app.load()["pins"][0]["type"], "image")
        self.assertNotIn("secret", self.app.HISTORY.read_text())
        self.assertNotIn(b"secret", self.app.SNIPPETS.read_bytes())

    def test_missing_key_never_overwrites_history(self):
        self.secure_setup()
        self.app.start_recording(None)
        before = self.app.RECORDS.read_bytes()
        self.app.vault._key = None
        self.ring.clear()
        for call in (self.app.load, lambda: self.app.remember([(None, b"new")])):
            with self.assertRaises(self.app.vault.Locked):
                call()
        self.assertEqual(self.app.RECORDS.read_bytes(), before)

    def test_temporary_history_hides_the_rest_and_leaves_nothing(self):
        self.secure_setup()
        self.app.start_recording(None)
        self.app.set_temporary(True)
        self.app.remember([(None, b"secret-now")])
        self.app.remember([("image/png", b"secret-pic")])
        data = self.app.load()
        self.assertEqual([entry["type"] for entry in data["history"]], ["image", "text"])
        self.assertEqual(data["pins"], [])
        self.assertEqual(self.plain_on_disk(), [])
        self.app.set_temporary(False)
        self.assertNotIn("secret-now", json.dumps(self.app.load()))
        self.assertFalse((self.app.VIEW / "temporary").exists())

    def test_forget_removes_one_or_all_but_keeps_pins(self):
        self.secure_setup()
        self.app.start_recording(None)
        self.app.remember([(None, b"a"), (None, b"b"), (None, b"a")])
        self.assertEqual([entry.get("text") for entry in self.app.load()["history"][:2]], ["a", "b"])
        self.app.forget({"type": "text", "text": "a"})
        self.assertEqual(self.app.load()["history"][0]["text"], "b")
        self.app.forget(None)
        self.assertEqual(self.app.load()["history"], [])
        self.assertEqual(list((self.app.OWN / "history-images").glob("*")), [])
        self.assertEqual(Path(self.app.load()["pins"][0]["path"]).read_bytes(), b"secret-image")

    def test_settings_cannot_switch_recording_by_themselves(self):
        self.app.save_settings({"record": True, "excluded": ["Foo ", ""]})
        self.assertFalse(self.app.settings()["record"])
        self.assertEqual(self.app.settings()["excluded"], ["foo"])

    def test_focus_remembers_app_that_just_hid(self):
        focus = self.app.recorder.Focus.__new__(self.app.recorder.Focus)
        focus.lock, focus.live = self.app.recorder.threading.Lock(), True
        focus.seen = [(10, "editor"), (20, "keepass"), (21, "browser")]
        self.assertEqual(focus.since(20.5), {"keepass", "browser"})
        self.assertEqual(focus.since(22), {"browser"})

    def test_save_image_creates_missing_folder(self):
        folder = self.home / "Pictures"
        with mock.patch.object(self.app, "user_dir", return_value=str(folder)):
            saved = self.app.save_image({"path": str(self.source)})
        self.assertEqual(Path(saved["path"]).parent, folder)
        self.assertEqual(Path(saved["path"]).read_bytes(), self.source.read_bytes())


if __name__ == "__main__":
    unittest.main()
