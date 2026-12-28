"""Offline unit tests. Test bytes are synthetic PE/PCK fixtures, never publishable game artifacts."""
from __future__ import annotations

import base64
import copy
import hashlib
import io
import os
from pathlib import Path
import struct
import tempfile
import unittest
from unittest.mock import patch

import release_tool as rel
import prepare_release as prep

CHANGES = [{"title": "QA fixture", "body": "Technical validation fixture, not a game release.", "date": "2026-12-26"}]
GAME_BETA = {"game": "0.2.0-beta.1", "launcher": "1.0.0-beta.1"}
SHA = "a" * 40


def fixture(path: Path, value: int = 1) -> None:
    # Construct just enough PE/PCK structure for validator boundary tests.
    head = bytearray(256)
    head[:2] = b"MZ"
    struct.pack_into("<I", head, 0x3C, 64)
    head[64:68] = b"PE\0\0"
    struct.pack_into("<H", head, 68, 0x8664)
    struct.pack_into("<H", head, 88, 0x20B)
    pack = bytearray([value] * 96)
    pack[:4] = b"GDPC"
    path.write_bytes(head + pack + struct.pack("<Q4s", len(pack), b"GDPC"))


class ReleaseTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        self.files = self.root / "build"
        self.files.mkdir()
        fixture(self.files / rel.FILES["game"], 11)
        fixture(self.files / rel.FILES["launcher"], 22)
        self.manifest = rel.build_manifest("beta", GAME_BETA, CHANGES, self.files)

    def tearDown(self):
        self.temp.cleanup()

    def test_exact_schema_versioned_paths_checksum(self):
        self.assertEqual(rel.validate_manifest(self.manifest, "beta"), self.manifest)
        self.assertEqual(set(self.manifest), {"schema", "game", "launcher", "changelog"})
        tag = "beta-v0.2.0-beta.1-launcher-v1.0.0-beta.1"
        for kind, name in rel.FILES.items():
            entry = self.manifest[kind]
            self.assertEqual(entry["url"], rel.versioned_url(tag, name))
            self.assertEqual(entry["sha256"], rel.sha256_file(self.files / name))
            self.assertEqual(entry["size_bytes"], (self.files / name).stat().st_size)
            rel.verify_spec(self.files / name, entry)

    def test_game_only_update_then_launcher_only(self):
        versions = {"game": "0.2.0-beta.2", "launcher": "1.0.0-beta.1"}
        fixture(self.files / rel.FILES["game"], 33)
        latest = rel.build_manifest("beta", versions, CHANGES, self.files, self.manifest)
        self.assertEqual(latest["launcher"], self.manifest["launcher"])
        self.assertNotEqual(latest["game"]["sha256"], self.manifest["game"]["sha256"])
        self.assertEqual(rel.changed_components(versions, "beta", self.manifest), {"game"})
        fixture(self.files / rel.FILES["launcher"], 44)
        next_versions = {"game": "0.2.0-beta.2", "launcher": "1.0.0-beta.2"}
        later = rel.build_manifest("beta", next_versions, CHANGES, self.files, latest)
        self.assertEqual(later["game"], latest["game"])
        self.assertNotEqual(later["launcher"]["url"], latest["launcher"]["url"])
        self.assertEqual(rel.changed_components(next_versions, "beta", latest), {"launcher"})

    def test_beta8_changes_both_artifacts(self):
        previous_versions = {"game": "0.2.0-beta.7", "launcher": "1.0.0-beta.1"}
        previous = rel.build_manifest("beta", previous_versions, CHANGES, self.files)
        next_versions = {"game": "0.2.0-beta.8", "launcher": "1.0.0-beta.2"}
        fixture(self.files / rel.FILES["game"], 81)
        fixture(self.files / rel.FILES["launcher"], 82)
        self.assertEqual(rel.changed_components(next_versions, "beta", previous), {"game", "launcher"})
        latest = rel.build_manifest("beta", next_versions, CHANGES, self.files, previous)
        expected_tag = "beta-v0.2.0-beta.8-launcher-v1.0.0-beta.2"
        for kind, name in rel.FILES.items():
            self.assertEqual(latest[kind]["url"], rel.versioned_url(expected_tag, name))
            self.assertNotEqual(latest[kind]["sha256"], previous[kind]["sha256"])
            rel.verify_spec(self.files / name, latest[kind])

    def test_no_same_version_or_downgrade(self):
        with self.assertRaises(rel.ReleaseError):
            rel.changed_components(GAME_BETA, "beta", self.manifest)
        with self.assertRaises(rel.ReleaseError):
            rel.changed_components({"game": "0.1.0-beta.1", "launcher": "1.0.0-beta.2"}, "beta", self.manifest)

    def test_unchanged_binary_cannot_silently_change(self):
        fixture(self.files / rel.FILES["launcher"], 55)
        with self.assertRaises(rel.ReleaseError):
            rel.build_manifest("beta", {"game": "0.2.0-beta.2", "launcher": "1.0.0-beta.1"},
                               CHANGES, self.files, self.manifest)

    def test_numeric_version_order_and_channel_separation(self):
        self.assertLess(rel.version_key("1.0.0-beta.9"), rel.version_key("1.0.0-beta.10"))
        self.assertLess(rel.version_key("1.0.0-beta.10"), rel.version_key("1.0.0"))
        for bad in ["../1.0.0", "01.0.0", "1.0", "1.0.0-beta.0", "1.0.0-beta.01", "1.0.0+build", "1.0.0;cmd"]:
            with self.subTest(bad=bad), self.assertRaises(rel.ReleaseError):
                rel.version_key(bad)
        with self.assertRaises(rel.ReleaseError):
            rel.validate_manifest(self.manifest, "stable")
        with self.assertRaises(rel.ReleaseError):
            rel.tag_for("stable", GAME_BETA)
        stable = rel.build_manifest("stable", {"game": "0.2.0", "launcher": "1.0.0"}, CHANGES, self.files)
        self.assertIn("/release-v0.2.0-launcher-v1.0.0/", stable["game"]["url"])

    def test_bad_manifest_data(self):
        for key, bad in [
            ("size_bytes", 0), ("size_bytes", True), ("size_bytes", 200.5), ("size_bytes", rel.MAX_ASSET + 1),
            ("sha256", "0" * 63), ("sha256", "Z" * 64), ("version", "0.2.0-beta.2"),
            ("url", "http://github.com/mirsh1b/offline-mmorpg-text-vk/releases/download/x/Rubezh.exe"),
            ("url", "https://evil.example/Rubezh.exe"),
            ("url", "https://github.com/mirsh1b/offline-mmorpg-text-vk/releases/latest/download/Rubezh.exe"),
            ("url", self.manifest["game"]["url"] + "?download=1"),
            ("url", self.manifest["game"]["url"].replace("Rubezh.exe", "Rubezh.zip")),
            ("url", self.manifest["game"]["url"].replace("Rubezh.exe", "RubezhLauncher.exe")),
            ("url", self.manifest["game"]["url"].replace("beta-v", "release-v")),
        ]:
            with self.subTest(key=key, bad=bad):
                candidate = copy.deepcopy(self.manifest)
                candidate["game"][key] = bad
                with self.assertRaises(rel.ReleaseError):
                    rel.validate_manifest(candidate, "beta")
        for bad in [b'{"schema":1,"schema":1}', b'{"num":NaN}', b"[]", b"\xff"]:
            with self.subTest(raw=bad), self.assertRaises(rel.ReleaseError):
                rel.strict_json(bad)
        candidate = copy.deepcopy(self.manifest)
        candidate["schema"] = True
        with self.assertRaises(rel.ReleaseError):
            rel.validate_manifest(candidate, "beta")

    def test_malformed_binary_rejected(self):
        path = self.files / rel.FILES["game"]
        for bad in [b"PK\x03\x04" + bytes(200), b"MZ" + bytes(200)]:
            path.write_bytes(bad)
            with self.assertRaises(rel.ReleaseError):
                rel.verify_exe(path)
        fixture(path)
        raw = bytearray(path.read_bytes())
        raw[-4:] = b"bad!"
        path.write_bytes(raw)
        with self.assertRaises(rel.ReleaseError):
            rel.verify_exe(path)
        fixture(path)
        raw = bytearray(path.read_bytes())
        raw[68:70] = bytes.fromhex("4c01") # x86, not x64
        path.write_bytes(raw)
        with self.assertRaises(rel.ReleaseError):
            rel.verify_exe(path)

    def test_redirect_policy(self):
        url = self.manifest["game"]["url"]
        self.assertTrue(rel._safe_download_url(url, url))
        self.assertTrue(rel._safe_download_url("https://release-assets.githubusercontent.com/github-production-release-asset-2e65be/1511839586/abcd-1234?sig=example", url))
        for bad in ["https://evil.example/file.exe", "https://github.com@evil.example/Rubezh.exe",
                    "https://github.com:443/" + rel.REPO + "/releases/latest/download/Rubezh.exe",
                    self.manifest["launcher"]["url"], "https://release-assets.githubusercontent.com/wrong/path?x=1"]:
            with self.subTest(bad=bad):
                self.assertFalse(rel._safe_download_url(bad, url))
        self.assertFalse(rel._safe_download_url(url, rel.BETA_MANIFEST))

    def test_exact_reviewed_ref_trigger(self):
        branch = f"release-request/beta-{SHA}"
        payload = self.root / "create-event.json"
        payload.write_bytes(rel.json_bytes({"ref_type":"branch","ref":branch,"repository":{"full_name":rel.REPO}}))
        env = {"GITHUB_ACTIONS": "true", "GITHUB_REPOSITORY": rel.REPO, "GITHUB_SHA": SHA,
               "GITHUB_EVENT_PATH": str(payload), "REVIEWED_SHA": SHA, "GITHUB_EVENT_NAME": "create", "GITHUB_REF": f"refs/heads/{branch}"}
        main = {"object": {"type": "commit", "sha": SHA}}
        with patch.dict(os.environ, env, clear=True), patch.object(rel, "api", return_value=main):
            rel.reviewed_ref("beta", SHA, None)
            payload.write_bytes(rel.json_bytes({"ref_type":"tag","ref":branch,"repository":{"full_name":rel.REPO}}))
            with self.assertRaises(rel.ReleaseError):
                rel.reviewed_ref("beta", SHA, None)
            payload.write_bytes(rel.json_bytes({"ref_type":"branch","ref":branch,"repository":{"full_name":rel.REPO}}))
            with self.assertRaises(rel.ReleaseError):
                rel.reviewed_ref("stable", SHA, None)
            os.environ["GITHUB_EVENT_NAME"] = "push"
            with self.assertRaises(rel.ReleaseError):
                rel.reviewed_ref("beta", SHA, None)
            os.environ["GITHUB_EVENT_NAME"] = "create"
            os.environ["GITHUB_REF"] = "refs/heads/main"
            with self.assertRaises(rel.ReleaseError):
                rel.reviewed_ref("beta", SHA, None)
            os.environ["GITHUB_EVENT_NAME"] = "workflow_dispatch"
            rel.reviewed_ref("stable", SHA, None)
        with patch.dict(os.environ, env, clear=True), patch.object(rel, "api", return_value={"object":{"type":"commit","sha":"b"*40}}):
            with self.assertRaises(rel.ReleaseError):
                rel.reviewed_ref("beta", SHA, None)

    def test_bundle_revalidation_previous_state_and_tamper(self):
        (self.root / "release").mkdir()
        (self.root / "release" / "channels.json").write_bytes(rel.json_bytes({
            "stable":{"enabled":False,"game":"0.1.0","launcher":"1.0.0","changelog":[]},
            "beta":{"enabled":True,**GAME_BETA,"changelog":CHANGES}}))
        state = rel.ChannelState(None,None)
        rel.write_bundle(self.root,"beta",self.files,SHA,state)
        rel.verify_bundle(self.root,"beta",self.files,SHA,state)
        with self.assertRaises(rel.ReleaseError):
            rel.verify_bundle(self.root,"beta",self.files,SHA,rel.ChannelState(None,"f"*64))
        fixture(self.files / rel.FILES["game"], 99)
        with self.assertRaises(rel.ReleaseError):
            rel.verify_bundle(self.root,"beta",self.files,SHA,state)
        with self.assertRaises(rel.ReleaseError):
            rel.read_config(self.root,"stable")

    def test_publish_beta_pointer_last_and_failed_download_blocks(self):
        (self.root / "release").mkdir()
        (self.root / "release" / "channels.json").write_bytes(rel.json_bytes({
            "stable":{"enabled":False,"game":"0.1.0","launcher":"1.0.0","changelog":[]},
            "beta":{"enabled":True,**GAME_BETA,"changelog":CHANGES}}))
        state = rel.ChannelState(None,None)
        rel.write_bundle(self.root,"beta",self.files,SHA,state)
        events = []
        raw = (self.files / "update.json").read_bytes()
        def mock_api(path, **kwargs):
            if path.startswith("/releases/tags/"):
                tag = rel.tag_for("beta", GAME_BETA)
                return self._public_release_row(tag)
            if path.startswith("/git/ref/tags/"):
                return None if kwargs.get("missing_ok") else {"object":{"type":"commit","sha":SHA}}
            self.fail(f"unexpected API path {path}")
        def gh(*args):
            events.append(args[:2])
            self.assertIn("--latest=false", args)
            self.assertTrue(any(x.startswith("--prerelease") for x in args))
        def remote(*args):
            events.append(("remote-assets",))
        def download(spec, kind, channel, dest, **kwargs):
            events.append(("download",kind))
            self.assertEqual(channel,"beta")
        def pointer(*args):
            events.append(("pointer",))
        env = {"GH_TOKEN":"unit-test-no-real-token","WINDOWS_REVIEWED":"true","PUBLISH_REQUESTED":"true"}
        with patch.dict(os.environ,env,clear=True), patch.object(rel,"reviewed_ref"), \
                patch.object(rel,"channel_state",return_value=state), patch.object(rel,"api",side_effect=mock_api), \
                patch.object(rel,"find_release",return_value=None), patch.object(rel,"run_gh",side_effect=gh), \
                patch.object(rel,"remote_assets",side_effect=remote), patch.object(rel,"public_bytes",return_value=raw), \
                patch.object(rel,"download_asset",side_effect=download), patch.object(rel,"write_beta_pointer",side_effect=pointer), \
                patch.object(rel,"verify_public_pointer") as verify:
            with patch("builtins.print"):  # Simulated network; never print a live release claim.
                rel.publish(self.root,"beta",self.files,SHA,self.root/"public-probe")
            self.assertEqual(events,[("release","create"),("remote-assets",),("release","edit"),
                                     ("download","game"),("download","launcher"),("pointer",)])
            verify.assert_called_once_with(rel.BETA_MANIFEST,raw)
        events.clear()
        with patch.dict(os.environ,env,clear=True), patch.object(rel,"reviewed_ref"), \
                patch.object(rel,"channel_state",return_value=state), patch.object(rel,"api",side_effect=mock_api), \
                patch.object(rel,"find_release",return_value=None), patch.object(rel,"run_gh",side_effect=gh), \
                patch.object(rel,"remote_assets",side_effect=remote), patch.object(rel,"public_bytes",return_value=raw), \
                patch.object(rel,"download_asset",side_effect=rel.ReleaseError("SHA mismatch")), \
                patch.object(rel,"write_beta_pointer") as pointer_call, patch.object(rel,"verify_public_pointer") as verify:
            with self.assertRaises(rel.ReleaseError):
                rel.publish(self.root,"beta",self.files,SHA,self.root/"failed-probe")
            pointer_call.assert_not_called()
            verify.assert_not_called()

    def _public_release_row(self, tag):
        return {"tag_name": tag, "draft": False, "prerelease": True,
                "assets": [{"name": name, "state": "uploaded", "size": (self.files / name).stat().st_size,
                            "digest": "sha256:" + rel.sha256_file(self.files / name)}
                           for name in (*rel.FILES.values(), "update.json")]}

    def test_resume_exact_public_beta_rechecks_full_bytes_without_writes_to_release(self):
        (self.root / "release").mkdir()
        versions={"game":"0.2.0-beta.2","launcher":"1.0.0-beta.1"}
        (self.root / "release" / "channels.json").write_bytes(rel.json_bytes({
            "stable":{"enabled":False,"game":"0.1.0","launcher":"1.0.0","changelog":[]},
            "beta":{"enabled":True,**versions,"changelog":CHANGES}}))
        old_raw=rel.json_bytes(self.manifest)
        old = rel.ChannelState(self.manifest,hashlib.sha256(old_raw).hexdigest(),"3"*40,"4"*40)
        fixture(self.files / rel.FILES["game"],33)
        rel.write_bundle(self.root,"beta",self.files,SHA,old)
        raw = (self.files / "update.json").read_bytes()
        new = rel.ChannelState(rel.strict_json(raw), hashlib.sha256(raw).hexdigest(), "c"*40, "d"*40)
        tag = rel.tag_for("beta", versions)
        metadata = self._public_release_row(tag)
        events = []
        env = {"GH_TOKEN":"unit-test-no-real-token","WINDOWS_REVIEWED":"true","PUBLISH_REQUESTED":"true"}
        def mock_api(path, **kwargs):
            self.assertEqual(kwargs.get("token"),env["GH_TOKEN"])
            self.assertEqual(kwargs.get("method","GET"),"GET")
            if path == f"/git/ref/tags/{tag}":
                return {"object":{"type":"commit","sha":SHA}}
            if path == f"/releases/tags/{tag}":
                return metadata
            if path == f"/contents/update.json?ref={old.branch_head}":
                return {"type":"file","encoding":"base64","content":base64.b64encode(old_raw).decode(),"sha":old.file_sha}
            self.fail(f"unexpected API path {path}")
        def response(url):
            events.append(url)
            name = url.rsplit("/", 1)[-1]
            data = (self.files / name).read_bytes()
            r = io.BytesIO(data)
            r.headers = {"Content-Length":str(len(data))}
            return r
        for label,current in [("old",old),("already-exact",new)]:
            events.clear()
            with patch.dict(os.environ,env,clear=True), patch.object(rel,"reviewed_ref"), \
                    patch.object(rel,"channel_state",return_value=current), patch.object(rel,"api",side_effect=mock_api), \
                    patch.object(rel,"find_release",return_value=metadata), patch.object(rel,"run_gh") as gh, \
                    patch.object(rel,"public_response",side_effect=response), patch.object(rel,"write_beta_pointer") as pointer, \
                    patch("builtins.print"):
                probe = self.root / ("resume-" + label)
                rel.publish(self.root,"beta",self.files,SHA,probe)
                self.assertEqual((probe / "Rubezh.exe").read_bytes(),(self.files / "Rubezh.exe").read_bytes())
                self.assertEqual((probe / "RubezhLauncher.exe").read_bytes(),(self.files / "RubezhLauncher.exe").read_bytes())
                gh.assert_not_called()
                if label == "old":
                    pointer.assert_called_once_with(raw,old,SHA,env["GH_TOKEN"])
                else:
                    pointer.assert_not_called()
                self.assertEqual(events,[rel.versioned_url(tag,"update.json"),rel.versioned_url(tag,"Rubezh.exe"),
                                          rel.versioned_url(tag,"RubezhLauncher.exe"),rel.BETA_MANIFEST])
        # Exact previous state alone is insufficient if an uploaded digest,
        # tag or draft is wrong. Nothing, even a draft, may be edited.
        for bad in [dict(metadata,draft=True),dict(metadata,assets=[dict(metadata["assets"][0],digest="sha256:"+"0"*64),*metadata["assets"][1:]])]:
            original=metadata;metadata=bad
            with patch.dict(os.environ,env,clear=True), patch.object(rel,"reviewed_ref"), \
                    patch.object(rel,"channel_state",return_value=old), patch.object(rel,"api",side_effect=mock_api), \
                    patch.object(rel,"find_release",return_value=bad), patch.object(rel,"run_gh") as gh, \
                    patch.object(rel,"public_response") as response_call, patch.object(rel,"write_beta_pointer") as pointer:
                with self.assertRaises(rel.ReleaseError):
                    rel.publish(self.root,"beta",self.files,SHA,self.root/"blocked-resume")
                gh.assert_not_called();pointer.assert_not_called();response_call.assert_not_called()
            metadata=original

    def test_pointer_nonforce_exact_parent_and_concurrent_guard(self):
        raw=rel.json_bytes(self.manifest)
        previous=rel.ChannelState(self.manifest,"e"*64,"a"*40,"b"*40)
        final=rel.ChannelState(self.manifest,hashlib.sha256(raw).hexdigest(),"d"*40,"f"*40)
        events=[]
        def mock_api(path, **kw):
            events.append((path,kw.get("method","GET"),kw.get("data")))
            if path==f"/git/commits/{previous.branch_head}":return {"tree":{"sha":"c"*40}}
            if path=="/git/trees":return {"sha":"2"*40}
            if path=="/git/commits":return {"sha":final.branch_head}
            if path==f"/git/refs/heads/{rel.BETA_BRANCH}":return {"object":{"sha":final.branch_head}}
            self.fail(path)
        with patch.object(rel,"channel_state",side_effect=[previous,previous,final]), patch.object(rel,"api",side_effect=mock_api):
            rel.write_beta_pointer(raw,previous,SHA,"unit-token")
        self.assertEqual(events[-1],(f"/git/refs/heads/{rel.BETA_BRANCH}","PATCH",{"sha":final.branch_head,"force":False}))
        self.assertEqual(events[2][2]["parents"],[previous.branch_head])
        self.assertEqual(events[1][2]["tree"],[{"path":"update.json","mode":"100644","type":"blob","content":raw.decode()}])
        events.clear()
        with patch.object(rel,"channel_state",side_effect=[previous,final]), patch.object(rel,"api",side_effect=mock_api):
            with self.assertRaises(rel.ReleaseError):rel.write_beta_pointer(raw,previous,SHA,"unit-token")
        self.assertFalse(any(method=="PATCH" for _,method,_ in events))

    def test_preflight_separate_channel_presets_and_versions(self):
        project = self.root / "project"
        project.mkdir()
        (project / "project.godot").write_text('config_version=5\n\n[application]\nconfig/version="0.1.0"\nconfig/version.rubezh_qa="0.2.0-beta.1"\n\n[display]\n',encoding="utf-8")
        (project / "export_presets.cfg").write_text('''[preset.0]
name="Windows Desktop"
platform="Windows Desktop"
custom_features=""
[preset.0.options]
binary_format/architecture="x86_64"
binary_format/embed_pck=true
custom_template/release=""
[preset.1]
name="Windows Visual QA"
platform="Windows Desktop"
custom_features="rubezh_qa"
[preset.1.options]
binary_format/architecture="x86_64"
binary_format/embed_pck=true
custom_template/release=""
''',encoding="utf-8")
        self.assertEqual(prep.preflight_project(project,"game","beta","0.2.0-beta.1"),"Windows Visual QA")
        self.assertEqual(prep.preflight_project(project,"game","stable","0.1.0"),"Windows Desktop")
        with self.assertRaises(rel.ReleaseError):
            prep.preflight_project(project,"game","beta","0.2.0-beta.2")
        with self.assertRaises(rel.ReleaseError):
            prep.strict_art(project)
        content=(project/"export_presets.cfg").read_text()
        (project/"export_presets.cfg").write_text(content.replace('custom_features=""','custom_features="rubezh_qa"'))
        with self.assertRaises(rel.ReleaseError):
            prep.preflight_project(project,"game","stable","0.1.0")


if __name__ == "__main__":
    unittest.main()
