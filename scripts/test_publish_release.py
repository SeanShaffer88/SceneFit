"""Release discovery regression: drafts may be absent from tag-specific lookups."""
import json
import unittest
from unittest.mock import patch
import publish_release


class DraftDiscoveryTests(unittest.TestCase):
    def test_finds_draft_on_later_page(self):
        draft = {'tag_name': 'v0.1.1', 'draft': True, 'assets': []}
        with patch.object(publish_release, 'gh', return_value=json.dumps([
                [{'tag_name': 'v0.1.0', 'draft': True}], [draft]])) as command:
            self.assertEqual(publish_release.release_by_tag('repos/owner/repo', 'v0.1.1'), draft)
        command.assert_called_once_with('api', 'repos/owner/repo/releases?per_page=100', '--paginate', '--slurp')

    def test_missing_release(self):
        with patch.object(publish_release, 'gh', return_value='[[]]'):
            self.assertIsNone(publish_release.release_by_tag('repos/owner/repo', 'v0.1.1'))


if __name__ == '__main__':
    unittest.main()
