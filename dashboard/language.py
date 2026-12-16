"""Language-world progress (language_progress.json) for the parent dashboard.

Mirrors scripts/language/progress/store.gd. Read-only: no game file is
opened or written here; uploads are validated and kept in memory only.
"""

import json
import re

from .server import InvalidProgress, MAX_UPLOAD, _unique_object

PROFILES = ('p1', 'p2', 'p3')
MODES = ('explore', 'point', 'find', 'give', 'story')
COUNTERS = ('seen', 'independent', 'assisted', 'demonstrated', 'explored', 'misses')
RECOGNITION_CONTEXTS = 2
MAX_LOG = 300
MAX_RECENT = 6
MAX_WORDS = 2000
MAX_ROUNDS = 5000
MAX_COUNT = 10 ** 15
ID_RE = re.compile(r'[a-z0-9_]{1,64}')
CORE_WORDS = (
    'hond', 'kat', 'vogel', 'konijn', 'bal', 'beer', 'auto', 'pop', 'appel', 'banaan',
    'brood', 'water', 'deur', 'raam', 'tafel', 'stoel', 'boom', 'bloem', 'gras', 'plas',
    'neus', 'oor', 'oog', 'poot', 'lopen', 'springen', 'eten', 'drinken', 'slapen', 'zitten',
    'zoeken', 'spelen', 'groot', 'klein', 'nat', 'droog', 'in', 'op', 'onder', 'naast',
)
STATUS_TEXT = {
    'recognized': 'Herkent zelf', 'supported': 'Oefent nog',
    'explored': 'Verkend', 'new': 'Nog niet gezien',
}
STATUS_ORDER = {'supported': 0, 'explored': 1, 'new': 2, 'recognized': 3}
STATUS_TIP = {
    'supported': 'Gebruik "{w}" vandaag in een andere situatie dan in het spel, en wijs samen aan.',
    'explored': 'Benoem "{w}" als je het samen ziet. Vraag daarna: "Waar is het?" en wacht even.',
    'new': 'Laat "{w}" terloops vallen tijdens spelen, eten of in bad.',
}
# Same IDs and titles as scripts/language/progress/home_tips.gd (tested).
ACTIVITIES = (
    {'id': 'bal_kwijt', 'title': 'Waar is de bal?',
     'words': ['bal', 'onder', 'op', 'naast', 'in', 'zoeken'],
     'text': 'Leg een bal onder een stoel of naast de tafel. Vraag: "Waar is de bal?" '
             'Zoek samen en zeg wat je ziet: "Daar! Onder de stoel."'},
    {'id': 'honger', 'title': 'Samen eten',
     'words': ['appel', 'banaan', 'brood', 'water', 'eten', 'drinken'],
     'text': 'Benoem tijdens het eten wat er op tafel staat. Laat je kind kiezen: '
             '"Wil je de appel of de banaan?" Een keuze aanwijzen is al genoeg.'},
    {'id': 'dieren_verstopt', 'title': 'Knuffels verstoppen',
     'words': ['hond', 'kat', 'vogel', 'konijn', 'beer', 'pop'],
     'text': 'Verstop een knuffel half achter een kussen. Vraag: "Waar is de beer?" '
             'Juich als hij gevonden is en zeg het woord nog eens.'},
    {'id': 'regen', 'title': 'Nat en droog',
     'words': ['nat', 'droog', 'plas', 'raam', 'springen', 'poot'],
     'text': 'Kijk samen naar buiten of naar een washandje. Voel: "Nat!" Droog het af: '
             '"Droog!" Buiten mag je kind in een plas springen.'},
    {'id': 'opruimen', 'title': 'Opruimliedje',
     'words': ['auto', 'pop', 'bal', 'in', 'op', 'groot', 'klein'],
     'text': 'Ruim samen speelgoed op en benoem elk ding: "De auto gaat in de bak." '
             'Vergelijk: "Een grote bal, een kleine bal."'},
    {'id': 'slapen', 'title': 'Slaaptijd',
     'words': ['slapen', 'zitten', 'deur', 'neus', 'oor', 'oog'],
     'text': 'Wijs voor het slapen samen lichaamsdelen aan: "Waar is je neus?" '
             'Zeg welterusten tegen de knuffels: "Beer gaat slapen."'},
)


def empty_language():
    return {'version': 1, 'active': 'p1',
            'profiles': {p: {'seq': 0, 'words': {}, 'rounds': {}, 'recent': [], 'log': []}
                         for p in PROFILES}}


def _fail(message):
    raise InvalidProgress(message)


def _id(value, allow_empty=False):
    if not isinstance(value, str) or not (
            (allow_empty and value == '') or ID_RE.fullmatch(value)):
        _fail('Ongeldige woord-, ronde- of situatiecode.')
    return value


def _count(value):
    if type(value) is float and value.is_integer():
        value = int(value)
    if type(value) is not int or not 0 <= value < MAX_COUNT:
        _fail('Tellers moeten gehele getallen vanaf 0 zijn.')
    return value


def _keys(obj, required, what):
    if not isinstance(obj, dict) or set(obj) != set(required):
        _fail(f'{what} heeft ongeldige velden.')


def _ids(values, limit):
    if not isinstance(values, list) or len(values) > limit:
        _fail('Ongeldige lijst met codes.')
    for value in values:
        _id(value)
    if len(set(values)) != len(values):
        _fail('Dubbele situaties zijn niet toegestaan.')


def _event(event):
    _keys(event, ('word', 'mode', 'context', 'round_id', 'selected', 'correct',
                  'help', 'demonstrated', 't', 'profile'), 'Een gebeurtenis')
    _id(event['word'])
    if event['mode'] not in MODES:
        _fail('Onbekende spelvorm.')
    for key in ('context', 'round_id', 'selected'):
        _id(event[key], allow_empty=True)
    if type(event['correct']) is not bool or type(event['demonstrated']) is not bool:
        _fail('correct en demonstrated moeten waar of onwaar zijn.')
    if _count(event['help']) > 3:
        _fail('Hulpniveau loopt van 0 tot 3.')
    _count(event['t'])
    if event['profile'] not in PROFILES:
        _fail('Onbekend profiel.')


def parse_language(raw):
    """Validate the version 1 schema written by store.gd."""
    if len(raw) > MAX_UPLOAD:
        _fail('Bestand is te groot (maximaal 2 MiB).')
    try:
        data = json.loads(raw.decode('utf-8'), object_pairs_hook=_unique_object,
                          parse_constant=lambda name: _fail('Ongeldig getal.'))
    except (UnicodeDecodeError, json.JSONDecodeError, RecursionError) as exc:
        raise InvalidProgress('Dit is geen geldig taalvoortgangsbestand.') from exc
    _keys(data, ('version', 'active', 'profiles'), 'Het bestand')
    if type(data['version']) is not int or data['version'] != 1:
        _fail('Alleen versie 1 van de taalvoortgang wordt ondersteund.')
    if data['active'] not in PROFILES:
        _fail('Onbekend actief profiel.')
    profiles = data['profiles']
    if not isinstance(profiles, dict) or set(profiles) != set(PROFILES):
        _fail('Het bestand moet precies de profielen p1, p2 en p3 bevatten.')
    for profile in profiles.values():
        _keys(profile, ('seq', 'words', 'rounds', 'recent', 'log'), 'Een profiel')
        profile['seq'] = _count(profile['seq'])
        words = profile['words']
        if not isinstance(words, dict) or len(words) > MAX_WORDS:
            _fail('Ongeldige woordenlijst.')
        for word, stats in words.items():
            _id(word)
            _keys(stats, COUNTERS + ('contexts', 'independent_contexts', 'last', 'last_seq'),
                  'Een woord')
            for key in COUNTERS + ('last', 'last_seq'):
                stats[key] = _count(stats[key])
            _ids(stats['contexts'], 500)
            _ids(stats['independent_contexts'], 500)
        rounds = profile['rounds']
        if not isinstance(rounds, dict) or len(rounds) > MAX_ROUNDS:
            _fail('Ongeldige rondelijst.')
        for round_id, seq in rounds.items():
            _id(round_id)
            rounds[round_id] = _count(seq)
        if not isinstance(profile['recent'], list) or len(profile['recent']) > MAX_RECENT:
            _fail('Ongeldige lijst recente rondes.')
        for round_id in profile['recent']:
            _id(round_id)
        if not isinstance(profile['log'], list) or len(profile['log']) > MAX_LOG:
            _fail('Ongeldige geschiedenis.')
        for event in profile['log']:
            _event(event)
    return data


def status_of(stats):
    """Same rule as store.gd: recognition needs independent success in two contexts."""
    if stats.get('seen', 0) <= 0:
        return 'new'
    if len(stats.get('independent_contexts', [])) >= RECOGNITION_CONTEXTS:
        return 'recognized'
    graded = sum(stats.get(k, 0) for k in ('independent', 'assisted', 'demonstrated', 'misses'))
    return 'supported' if graded else 'explored'


def _best_activity(statuses):
    def score(activity):
        return sum(2 if statuses.get(w, 'new') == 'supported'
                   else 0 if statuses.get(w, 'new') == 'recognized' else 1
                   for w in activity['words'])
    best = ACTIVITIES[0]
    for activity in ACTIVITIES[1:]:
        if score(activity) > score(best):
            best = activity
    return best


def summarize_language(data):
    profiles = {}
    for profile_id in PROFILES:
        profile = data['profiles'][profile_id]
        words = {}
        for word, stats in sorted(profile['words'].items()):
            words[word] = {
                'seen': stats['seen'], 'independent': stats['independent'],
                'assisted': stats['assisted'] + stats['demonstrated'],
                'explored': stats['explored'], 'misses': stats['misses'],
                'contexts': len(stats['contexts']),
                'independent_contexts': len(stats['independent_contexts']),
                'status': status_of(stats), 'status_text': STATUS_TEXT[status_of(stats)],
                'last': stats['last'],
            }
        statuses = {w: s['status'] for w, s in words.items()}
        all_words = sorted(set(CORE_WORDS) | set(words))
        counts = {s: 0 for s in ('recognized', 'supported', 'explored', 'new')}
        for word in all_words:
            counts[statuses.get(word, 'new')] += 1
        candidates = sorted(
            (w for w in all_words if statuses.get(w, 'new') != 'recognized'),
            key=lambda w: (STATUS_ORDER[statuses.get(w, 'new')],
                           -words.get(w, {}).get('last', 0), w))
        tips = [{'word': w, 'status': statuses.get(w, 'new'),
                 'tip': STATUS_TIP[statuses.get(w, 'new')].format(w=w)} for w in candidates[:3]]
        last = max((s['last'] for s in words.values()), default=0)
        profiles[profile_id] = {
            'interactions': profile['seq'], 'counts': counts, 'total_words': len(all_words),
            'words': words, 'tips': tips, 'activity': _best_activity(statuses),
            'last': last or None,
        }
    return {'active': data['active'], 'profiles': profiles}
