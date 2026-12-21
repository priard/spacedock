"""Offline checks for the GitHub release cover generator."""
import json
from pathlib import Path
import unittest
from unittest.mock import patch

from tools.presentation import release_cover as cover


TAG = "v1.2.0"
HEADER = "## [1.2.0] - 2026-12-01\n"
ASSET = f"spacedock-{TAG}-123456abcdef.png"
URL = f"https://github.com/priard/spacedock/releases/download/{TAG}/{ASSET}"
LEGACY = f"https://raw.githubusercontent.com/priard/spacedock/{TAG}/docs/screenshots/spacedock.png"


class ReleaseCoverTest(unittest.TestCase):
    def test_only_major_and_minor_versions_get_covers(self):
        for tag in ("v0.15.0", "v1.0.0", "v2.10.0"):
            self.assertTrue(cover.needs_cover(tag))
        for tag in ("v0.15", "v1.2.3-rc.1", "invalid.0"):
            with self.assertRaises(ValueError):
                cover.needs_cover(tag)

    @patch.object(cover, "publish")
    @patch.object(cover, "render")
    @patch.object(Path, "read_text")
    def test_patch_releases_skip_changelog_render_and_publish(self, read, render, publish):
        cover.main(["v0.13.1"])
        cover.main(["v1.2.10", "--publish"])
        read.assert_not_called()
        render.assert_not_called()
        publish.assert_not_called()

    def test_only_uses_the_requested_changelog_section(self):
        older = "## [1.1.0] - 2026-11-30\n<!-- cover: Older -->"
        with self.assertRaises(ValueError):
            cover.highlights(HEADER + older, TAG)
        self.assertEqual(cover.highlights(HEADER + "<!-- cover: One | Two -->\n" + older, TAG),
                         ["One", "Two"])

    def test_invalid_or_overlong_highlights_are_rejected(self):
        for line in ["", "One | ", "One | Two | Three | Four", "X" * 29]:
            with self.subTest(line=line), self.assertRaises(ValueError):
                cover.highlights(HEADER + f"<!-- cover: {line} -->", TAG)
        with self.assertRaisesRegex(ValueError, "Shorten"):
            cover.render(TAG, ["W" * 28])

    def test_replaces_only_the_leading_cover_and_keeps_line_endings(self):
        notes = "\r\n\r\nThanks to @contributor!\r\n\r\n![Example](example.png)\r\n"
        body = cover.with_cover(f"![Spacedock]({LEGACY})" + notes, TAG, ["Fix [tabs]"], URL)
        self.assertEqual(body, rf"![Spacedock {TAG} · Fix \[tabs\]]({URL})" + notes)
        self.assertEqual(cover.with_cover(body, TAG, ["Fix [tabs]"], URL), body)
        updated = URL.replace("123456abcdef", "098765abcdef")
        self.assertEqual(cover.with_cover(body, TAG, ["New"], updated),
                         f"![Spacedock {TAG} · New]({updated})" + notes)

    def test_unrelated_leading_images_are_preserved(self):
        notes = "![Demo](demo.gif)\n\nDetails"
        self.assertEqual(cover.with_cover(notes, TAG, ["New"], URL),
                         f"![Spacedock {TAG} · New]({URL})\n\n{notes}")

    @patch.object(cover.sp, "run")
    @patch.object(cover.sp, "check_output")
    def test_publish_refreshes_notes_after_upload_and_skips_identical_retries(self, read, write):
        release = dict(id=1, html_url="https://github.com/priard/spacedock/releases/tag/" + TAG,
                       body="Old", assets=[])
        uploaded = dict(release, body="Edited", assets=[dict(name=ASSET, browser_download_url=URL)])
        expected = cover.with_cover("Edited", TAG, ["New"], URL)
        read.side_effect = [json.dumps(r) for r in (release, uploaded, dict(uploaded, body=expected))]
        cover.publish(TAG, ["New"], Path(ASSET))
        self.assertEqual(write.call_args_list[0].args[0], ["gh", "release", "upload", TAG, Path(ASSET)])
        self.assertEqual(json.loads(write.call_args_list[1].kwargs["input"]), {"body": expected})
        write.reset_mock()
        cover.publish(TAG, ["New"], Path(ASSET))
        write.assert_not_called()
