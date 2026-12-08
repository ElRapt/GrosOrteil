import json
import os
from pathlib import Path
import tempfile
import unittest
import zipfile
from unittest.mock import patch

from scripts import publish_curseforge as publish


class ReleasePublishingTest(unittest.TestCase):
    def test_metadata_uses_tag_and_retail_toc(self):
        version, metadata = publish.build_metadata("v2.7.1", "## Interface: 120107\r\n## Version: 2.7.1\r\n", "Notes\n")
        self.assertEqual(version, "12.1.7")
        self.assertNotIn("gameVersionNames", metadata)
        self.assertNotIn("relations", metadata)
        self.assertEqual(metadata["changelog"], "Notes")
        self.assertEqual(metadata["releaseType"], "release")

    def test_bad_release_metadata_fails_before_upload(self):
        for tag, toc in [
            ("v2.7.1", "## Interface: 120107\n## Version: 2.7.0"),
            ("v2.7.1-rc.1", "## Interface: 120107\n## Version: 2.7.1"),
            ("v2.7.1", "## Interface: 120107, 120100\n## Version: 2.7.1"),
        ]:
            with self.subTest(tag=tag, toc=toc), self.assertRaises(ValueError):
                publish.build_metadata(tag, toc)

    def test_no_upload_without_secret_on_rerun_or_branch(self):
        env = dict(GITHUB_EVENT_NAME="push", GITHUB_REF_TYPE="tag", GITHUB_REF_NAME="v2.7.1",
                   GITHUB_RUN_ATTEMPT="1")
        with patch.object(publish, "upload") as upload, patch.object(publish, "retail_version_id") as lookup:
            with patch.dict(os.environ, env, clear=True):
                publish.main()
            with patch.dict(os.environ, {**env, "CURSEFORGE_API_TOKEN": "dummy",
                                         "GITHUB_RUN_ATTEMPT": "2"}, clear=True):
                publish.main()
            with patch.dict(os.environ, {**env, "CURSEFORGE_API_TOKEN": "bad\ntoken"}, clear=True):
                with self.assertRaisesRegex(SystemExit, "one printable ASCII token"):
                    publish.main()
            with patch.dict(os.environ, {**env, "CURSEFORGE_API_TOKEN": "dummy",
                                         "GITHUB_REF_TYPE": "branch"}, clear=True):
                with self.assertRaises(SystemExit):
                    publish.main()
            upload.assert_not_called()
            lookup.assert_not_called()

    def test_single_submission_to_the_verified_project(self):
        with patch.object(publish.http.client, "HTTPSConnection") as https, \
                patch.object(Path, "read_bytes", return_value=b"ZIP"):
            connection = https.return_value
            response = connection.getresponse.return_value
            response.status = 201
            response.read.return_value = b'{"id":42}'
            self.assertEqual(publish.upload(Path("GrosOrteil-v2.7.1.zip"), {"releaseType": "release"}, "dummy"), 42)
            https.assert_called_once_with("wow.curseforge.com", timeout=60)
            connection.request.assert_called_once()
            args, kwargs = connection.request.call_args
            self.assertEqual(args, ("POST", "/api/projects/1491792/upload-file"))
            self.assertEqual(kwargs["headers"]["X-Api-Token"], "dummy")
            self.assertIn(b'name="metadata"\r\n\r\n', kwargs["body"])
            self.assertIn(json.dumps({"releaseType": "release"}).encode(), kwargs["body"])
            self.assertIn(b'name="file"; filename="GrosOrteil-v2.7.1.zip"', kwargs["body"])

    def test_no_redirect_or_retry(self):
        with patch.object(publish.http.client, "HTTPSConnection") as https, \
                patch.object(Path, "read_bytes", return_value=b"ZIP"):
            connection = https.return_value
            connection.getresponse.return_value.status = 307
            connection.getresponse.return_value.read.return_value = b"<html>redirect</html>"
            with self.assertRaisesRegex(ValueError, "HTTP 307"):
                publish.upload(Path("GrosOrteil-v2.7.1.zip"), {}, "dummy")
            connection.request.assert_called_once()

    def test_exact_retail_id_not_classic_or_other_patch(self):
        rows = [
            {"name": "12.1.7", "gameVersionTypeID": 517, "id": 123},
            {"name": "12.1.7", "gameVersionTypeID": 67408, "id": 900},
            {"name": "12.1.5", "gameVersionTypeID": 517, "id": 122},
        ]
        with patch.object(publish.http.client, "HTTPSConnection") as https:
            connection = https.return_value
            response = connection.getresponse.return_value
            response.status = 200
            response.read.return_value = json.dumps(rows).encode()
            self.assertEqual(publish.retail_version_id("12.1.7", "dummy"), 123)
            connection.request.assert_called_once_with(
                "GET", "/api/game/wow/versions", headers={"X-Api-Token": "dummy"},
            )
            connection.close.assert_called_once()

    def test_catalog_missing_ambiguous_malformed_or_unauthorized(self):
        for status, rows, error in [
            (200, [], "No unique"),
            (200, [{"name": "12.1.7", "gameVersionTypeID": 517, "id": j} for j in (1, 2)], "No unique"),
            (200, {"error": "secret echoed"}, "Invalid"),
            (401, {"error": "secret echoed"}, "HTTP 401"),
        ]:
            with self.subTest(status=status, rows=rows), patch.object(publish.http.client, "HTTPSConnection") as https:
                response = https.return_value.getresponse.return_value
                response.status = status
                response.read.return_value = json.dumps(rows).encode()
                with self.assertRaisesRegex(ValueError, error) as caught:
                    publish.retail_version_id("12.1.7", "dummy")
                self.assertNotIn("secret echoed", str(caught.exception))

    def test_rejection_hint_never_discloses_server_body(self):
        with patch.object(publish.http.client, "HTTPSConnection") as https, \
                patch.object(Path, "read_bytes", return_value=b"ZIP"):
            connection = https.return_value
            response = connection.getresponse.return_value
            response.status = 400
            response.read.return_value = b'{"errorMessage":"invalid game versions: private-token-data"}'
            with self.assertRaisesRegex(ValueError, "Check the selected game version") as caught:
                publish.upload(Path("GrosOrteil-v2.7.1.zip"), {}, "dummy")
            self.assertNotIn("private-token-data", str(caught.exception))
            connection.request.assert_called_once()

    def test_tag_entry_point_sends_numeric_id_and_original_zip(self):
        env = dict(GITHUB_EVENT_NAME="push", GITHUB_REF_TYPE="tag", GITHUB_REF_NAME="v2.7.1",
                   GITHUB_RUN_ATTEMPT="1", CURSEFORGE_API_TOKEN="dummy")
        with tempfile.TemporaryDirectory() as directory:
            home = Path(directory)
            (home / "releases").mkdir()
            zip_path = home / "releases/GrosOrteil-v2.7.1.zip"
            with zipfile.ZipFile(zip_path, "w") as archive:
                archive.writestr("GrosOrteil/GrosOrteil.toc", "## Interface: 120107\n## Version: 2.7.1\n")
            previous = Path.cwd()
            try:
                os.chdir(home)
                with patch.dict(os.environ, {**env, "GITHUB_STEP_SUMMARY": str(home / "summary")}, clear=True), \
                        patch.object(publish.subprocess, "check_output", side_effect=["tag\n", "Tag notes\n"]), \
                        patch.object(publish, "retail_version_id", return_value=123) as lookup, \
                        patch.object(publish, "upload", return_value=42) as upload:
                    publish.main()
                    lookup.assert_called_once_with("12.1.7", "dummy")
                    upload.assert_called_once_with(Path("releases/GrosOrteil-v2.7.1.zip"), {
                        "displayName": "GrosOrteil v2.7.1", "releaseType": "release",
                        "changelogType": "markdown", "changelog": "Tag notes", "gameVersions": [123],
                    }, "dummy")
                    self.assertIn("accepted file 42", (home / "summary").read_text())
                with patch.dict(os.environ, env, clear=True), \
                        patch.object(publish.subprocess, "check_output", return_value="commit\n"), \
                        patch.object(publish, "retail_version_id", side_effect=ValueError("No unique version")), \
                        patch.object(publish, "upload") as upload:
                    with self.assertRaisesRegex(SystemExit, "No unique version"):
                        publish.main()
                    upload.assert_not_called()
            finally:
                os.chdir(previous)
