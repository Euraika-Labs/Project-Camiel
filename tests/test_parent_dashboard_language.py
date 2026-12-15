"""Language-world progress in the parent dashboard (synthetic data only)."""
import copy
import http.client
import json
from pathlib import Path
import re
import threading
import unittest

from dashboard.language import (ACTIVITIES, CORE_WORDS, InvalidProgress, empty_language,
                                parse_language, status_of, summarize_language)
from dashboard.server import DashboardServer

ROOT = Path(__file__).resolve().parents[1]


def word(seen=1, independent=0, assisted=0, demonstrated=0, explored=0, misses=0,
         contexts=('ctx_a',), independent_contexts=(), last=1760000000, last_seq=1):
    return {'seen': seen, 'independent': independent, 'assisted': assisted,
            'demonstrated': demonstrated, 'explored': explored, 'misses': misses,
            'contexts': list(contexts), 'independent_contexts': list(independent_contexts),
            'last': last, 'last_seq': last_seq}


def event(word_id='hond', correct=True, help_level=0, profile='p1'):
    return {'word': word_id, 'mode': 'find', 'context': 'ctx_a', 'round_id': 'r_hond',
            'selected': 'hond', 'correct': correct, 'help': help_level, 'demonstrated': False,
            't': 1760000000, 'profile': profile}


def sample():
    data = empty_language()
    data['active'] = 'p2'
    p1 = data['profiles']['p1']
    p1['seq'] = 7
    p1['words'] = {
        'hond': word(4, 2, 0, 0, 1, 0, ('ctx_a', 'ctx_b'), ('ctx_a', 'ctx_b'), last_seq=4),
        'kat': word(2, 0, 1, 0, 0, 1, last_seq=6),
        'bal': word(1, explored=1, last_seq=7),
    }
    p1['rounds'] = {'r_hond': 4, 'r_kat': 6}
    p1['recent'] = ['r_hond', 'r_kat']
    p1['log'] = [event(), event('kat', False, 1)]
    return data


def multipart(raw):
    return (b'--camiel-test\r\nContent-Disposition: form-data; name="file"; '
            b'filename="language_progress.json"\r\nContent-Type: application/json\r\n\r\n'
            + raw + b'\r\n--camiel-test--\r\n')


class LanguageParsingTests(unittest.TestCase):
    def test_status_rule_needs_two_independent_contexts(self):
        self.assertEqual(status_of({}), 'new')
        self.assertEqual(status_of(word(explored=1)), 'explored')
        self.assertEqual(status_of(word(independent=1, independent_contexts=('ctx_a',))), 'supported')
        self.assertEqual(status_of(word(demonstrated=3)), 'supported')
        self.assertEqual(status_of(word(independent=2, independent_contexts=('a', 'b'))), 'recognized')

    def test_summary_separates_profiles_and_counts_core_words(self):
        data = parse_language(json.dumps(sample()).encode())
        summary = summarize_language(data)
        self.assertEqual(summary['active'], 'p2')
        p1 = summary['profiles']['p1']
        self.assertEqual(p1['counts'], {'recognized': 1, 'supported': 1, 'explored': 1, 'new': 37})
        self.assertEqual(p1['total_words'], 40)
        self.assertEqual(p1['words']['kat']['assisted'], 1)
        self.assertEqual([t['word'] for t in p1['tips']], ['kat', 'bal', 'appel'])
        self.assertNotIn('hond', [t['word'] for t in p1['tips']])
        p2 = summary['profiles']['p2']
        self.assertEqual(p2['words'], {})
        self.assertEqual(p2['counts']['new'], 40)
        self.assertIsNone(p2['last'])

    def test_godot_float_numbers_are_accepted(self):
        raw = json.dumps(sample()).replace('"seq": 7', '"seq": 7.0').encode()
        self.assertEqual(parse_language(raw)['profiles']['p1']['seq'], 7)

    def test_invalid_files_are_rejected(self):
        bad = [b'', b'{', b'null', b'[]', b'\xff', b'{"version":1,"version":1}',
               json.dumps({'version': 2, 'active': 'p1', 'profiles': {}}).encode()]
        for mutate in [
            lambda d: d.update(version=True),
            lambda d: d.update(active='kind'),
            lambda d: d['profiles'].pop('p3'),
            lambda d: d['profiles'].update(p4=copy.deepcopy(d['profiles']['p1'])),
            lambda d: d['profiles']['p1']['words'].update({'../x': word()}),
            lambda d: d['profiles']['p1']['words']['kat'].update(seen=-1),
            lambda d: d['profiles']['p1']['words']['kat'].update(seen=1.5),
            lambda d: d['profiles']['p1']['words']['kat'].update(naam='Emma'),
            lambda d: d['profiles']['p1']['words']['kat'].update(contexts=['a', 'a']),
            lambda d: d['profiles']['p1']['log'].append(event(help_level=4)),
            lambda d: d['profiles']['p1']['log'].append({**event(), 'mode': 'spreken'}),
            lambda d: d['profiles']['p1']['log'].append({**event(), 'profile': 'p9'}),
            lambda d: d['profiles']['p1'].update(recent=['r'] * 7),
        ]:
            data = sample()
            mutate(data)
            bad.append(json.dumps(data).encode())
        for raw in bad:
            with self.subTest(raw=raw[:80]):
                with self.assertRaises(InvalidProgress):
                    parse_language(raw)

    def test_activities_match_game_home_tips(self):
        source = (ROOT / 'scripts/language/progress/home_tips.gd').read_text(encoding='utf-8')
        game = re.findall(r'"id": "([a-z_]+)", "title": "([^"]+)"', source)
        self.assertEqual(game, [(a['id'], a['title']) for a in ACTIVITIES])
        self.assertEqual([a['id'] for a in ACTIVITIES],
                         ['bal_kwijt', 'honger', 'dieren_verstopt', 'regen', 'opruimen', 'slapen'])
        for activity in ACTIVITIES:
            self.assertTrue(set(activity['words']) <= set(CORE_WORDS), activity['id'])
        self.assertEqual(len(set(CORE_WORDS)), 40)

    def test_store_and_dashboard_share_schema_constants(self):
        store = (ROOT / 'scripts/language/progress/store.gd').read_text(encoding='utf-8')
        self.assertIn('const RECOGNITION_CONTEXTS := 2', store)
        self.assertIn('const DEFAULT_PATH := "user://language_progress.json"', store)
        self.assertIn('const WEB_KEY := "camiel.language.v1"', store)
        self.assertIn('const MAX_LOG := 300', store)
        self.assertIn('const MAX_RECENT := 6', store)
        self.assertNotIn('progress.json"', store.replace('language_progress.json"', ''))


class LanguageHttpTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.server = DashboardServer(0)
        cls.thread = threading.Thread(target=cls.server.serve_forever, daemon=True)
        cls.thread.start()

    @classmethod
    def tearDownClass(cls):
        cls.server.shutdown()
        cls.server.server_close()
        cls.thread.join()

    def setUp(self):
        self.server.language = empty_language()
        self.server.progress = {'version': 1, 'entries': []}

    def request(self, method, path, body=None, headers=None):
        connection = http.client.HTTPConnection('127.0.0.1', self.server.server_port, timeout=3)
        try:
            connection.request(method, path, body=body, headers=headers or {})
            response = connection.getresponse()
            return response.status, dict(response.getheaders()), response.read()
        finally:
            connection.close()

    def upload(self, raw):
        return self.request('POST', '/api/language/import', multipart(raw),
                            {'Content-Type': 'multipart/form-data; boundary=camiel-test'})

    def test_import_summary_and_invalid_keeps_snapshot(self):
        status, _, raw = self.request('GET', '/api/language')
        self.assertEqual(status, 200)
        self.assertEqual(json.loads(raw)['profiles']['p1']['counts']['new'], 40)
        status, _, raw = self.upload(json.dumps(sample()).encode())
        self.assertEqual(status, 200)
        good = json.loads(self.request('GET', '/api/language')[2])
        self.assertEqual(good, json.loads(raw))
        self.assertEqual(good['profiles']['p1']['counts']['recognized'], 1)
        self.assertEqual(self.upload(b'{"version":1}')[0], 400)
        self.assertEqual(json.loads(self.request('GET', '/api/language')[2]), good)

    def test_language_import_never_touches_lesson_snapshot(self):
        lessons = {'version': 1, 'entries': [{'lesson_id': 'lesson_1', 'stars': 3,
                   'time_seconds': 2.0, 'completed_at': '2026-06-05T14:32:00'}]}
        self.server.progress = lessons
        self.assertEqual(self.upload(json.dumps(sample()).encode())[0], 200)
        self.assertEqual(json.loads(self.request('GET', '/api/progress')[2]), lessons)
        # A lesson file is not a language file and the other way around.
        self.assertEqual(self.upload(json.dumps(lessons).encode())[0], 400)
        status = self.request('POST', '/api/progress/import', multipart(json.dumps(sample()).encode()),
                              {'Content-Type': 'multipart/form-data; boundary=camiel-test'})[0]
        self.assertEqual(status, 400)

    def test_cross_origin_rejected_and_assets_local(self):
        self.assertEqual(self.request('GET', '/api/language', headers={'Origin': 'https://evil.example'})[0], 403)
        for path in ['/language.js', '/']:
            status, headers, raw = self.request('GET', path)
            self.assertEqual(status, 200)
            self.assertNotIn(b'https://', raw)
            self.assertNotIn(b'http://', raw)
        self.assertIn(b'language-upload', self.request('GET', '/')[2])
        self.assertIn(b'/language.js', self.request('GET', '/')[2])


if __name__ == '__main__':
    unittest.main()
