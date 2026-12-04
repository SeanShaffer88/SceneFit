import importlib.util
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))
import scenefit as sf


class ShortlistTests(unittest.TestCase):
    def setUp(self):
        (ROOT/'verification').mkdir(exist_ok=True)
        self.temp = tempfile.TemporaryDirectory(dir=ROOT/'verification', prefix='core-')
        self.path = Path(self.temp.name)/'shortlist.json'
        self.data = {'schema_version': 1, 'items': [{'asset': {'id':'one','path':'one.glb','name':'one','pack':'fixture'}, 'note':'first'}]}
        self.patch = patch.object(sf, 'SHORTLIST', self.path)
        self.patch.start()

    def tearDown(self):
        self.patch.stop()
        self.temp.cleanup()

    def test_backup_keeps_previous_bytes(self):
        sf.save_shortlist(self.data)
        original = self.path.read_bytes()
        self.data['items'][0]['note'] = 'second'
        sf.save_shortlist(self.data)
        self.assertEqual(self.path.with_suffix('.json.bak').read_bytes(), original)

    def test_malformed_file_and_backup_are_not_overwritten(self):
        for text in ('{broken', '[]', '{"schema_version":true,"items":[]}', '{"schema_version":1,"items":[{}]}'):
            with self.subTest(text=text):
                self.path.write_text(text)
                self.path.with_suffix('.json.bak').write_bytes(b'last valid backup')
                with self.assertRaises(ValueError): sf.save_shortlist(self.data)
                self.assertEqual(self.path.read_text(), text)
                self.assertEqual(self.path.with_suffix('.json.bak').read_bytes(), b'last valid backup')

    def test_cli_bad_data_returns_json_error_and_preserves_bytes(self):
        self.path.write_bytes(b'{bad')
        run = subprocess.run([sys.executable,str(ROOT/'scenefit.py'),'shortlist','add',str(ROOT/'fixtures/unit-cube.glb')],
            env={**os.environ,'SCENEFIT_DATA_DIR':self.temp.name},capture_output=True,text=True)
        self.assertEqual(run.returncode,1)
        self.assertFalse(json.loads(run.stdout)['ok'])
        self.assertEqual(self.path.read_bytes(),b'{bad')

    def test_fresh_catalog_and_local_fixture(self):
        with patch.object(sf,'CATALOG',Path(self.temp.name)/'catalog.json'), patch.object(sf,'DEFAULT_CATALOG',Path(self.temp.name)/'no-library'):
            self.assertTrue(sf.resolve_asset(str(ROOT/'fixtures/unit-cube.glb'))['path'].endswith('.glb'))
            self.assertEqual(sf.catalog()['assets'],[])

    def test_same_catalog_id_from_two_libraries_is_not_a_duplicate(self):
        import copy
        other = copy.deepcopy(self.data['items'][0])
        other['asset']['path'] = 'another-library/one.glb'
        self.data['items'].append(other)
        sf.save_shortlist(self.data)
        self.assertEqual(len(sf.read_shortlist()['items']),2)

    def test_distinct_unicode_paths_do_not_collapse(self):
        self.assertNotEqual(sf.shortlist_key({'path':'\u00df.glb'}),sf.shortlist_key({'path':'ss.glb'}))


if __name__ == '__main__': unittest.main()
