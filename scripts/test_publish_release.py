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
        command.assert_called_once_with('api', 'repos/owner/repo/releases?per_page=100', '--paginate', '--slurp', '--header', 'Cache-Control: no-cache')

    def test_missing_release(self):
        with patch.object(publish_release, 'gh', return_value='[[]]'):
            self.assertIsNone(publish_release.release_by_tag('repos/owner/repo', 'v0.1.1'))

    def test_waits_for_draft_visibility_without_creating_another(self):
        draft = {'tag_name': 'v0.1.1', 'draft': True}
        with patch.object(publish_release, 'release_by_tag', side_effect=[None, None, draft]) as lookup:
            with patch.object(publish_release.time, 'sleep') as sleep:
                self.assertEqual(publish_release.wait_for_created_draft('repos/owner/repo', 'v0.1.1'), draft)
        self.assertEqual(lookup.call_count, 3)
        self.assertEqual([call.args[0] for call in sleep.call_args_list], [1, 2])


if __name__ == '__main__':
    unittest.main()
