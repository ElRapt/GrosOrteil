import json
import os
from pathlib import Path
import unittest
from unittest.mock import patch

from scripts import publish_curseforge as publish


class ReleasePublishingTest(unittest.TestCase):
    def test_metadata_uses_tag_and_retail_toc(self):
        metadata = publish.build_metadata("v2.7.1", "## Interface: 120107\r\n## Version: 2.7.1\r\n", "Notes\n")
        self.assertEqual(metadata["gameVersionNames"], ["12.1.7"])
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
        with patch.object(publish, "upload") as upload:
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
            self.assertIn(b'name="metadata"', kwargs["body"])
            self.assertIn(json.dumps({"releaseType": "release"}).encode(), kwargs["body"])
            self.assertIn(b'name="file"; filename="GrosOrteil-v2.7.1.zip"', kwargs["body"])

    def test_no_redirect_or_retry(self):
        with patch.object(publish.http.client, "HTTPSConnection") as https, \
                patch.object(Path, "read_bytes", return_value=b"ZIP"):
            connection = https.return_value
            connection.getresponse.return_value.status = 307
            with self.assertRaisesRegex(ValueError, "HTTP 307"):
                publish.upload(Path("GrosOrteil-v2.7.1.zip"), {}, "dummy")
            connection.request.assert_called_once()
