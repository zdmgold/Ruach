"""The data gate. Re-reads the pinned source files and checks:

1. every source file matches its recorded SHA-256;
2. each language has 66 books and no empty verse, and counts are in a sane range;
3. every bundled curated verse equals the source text byte for byte;
4. the bundles hold exactly the references in curated.json, with the right
   moment counts (blueprint section 5).

    python3 tools/scripture/fetch.py && python3 tools/scripture/verify.py
"""
import gzip
import json
import os
import sys

import common
import curate
import pack
import parse

EXPECTED_MOMENTS = {
    'upgrade': 6, 'track-intro': 16, 'welcome-back': 20, 'milestone': 30,
    'win': 40, 'podium': 40, 'encouragement': 60, 'daily': 120,
}


def verify_packs(parsed, sources):
    """The full-Bible packs (p8a): manifest hashes match, every verse equals
    its source, and a rebuild is byte-identical."""
    problems = []
    manifest_path = os.path.join(pack.SITE_DIR, 'manifest.json')
    if not os.path.exists(manifest_path):
        return ['missing ' + manifest_path]
    with open(manifest_path, encoding='utf-8') as f:
        manifest = json.load(f)
    entries = {e['language']: e for e in manifest['packs']}
    if sorted(entries) != sorted(curate.LANGUAGE_ORDER):
        problems.append('manifest languages differ from the 11 expected')
    for lang in curate.LANGUAGE_ORDER:
        entry = entries.get(lang)
        if entry is None:
            continue
        path = os.path.join(pack.SITE_DIR, entry['file'])
        if common.sha256_file(path) != entry['sha256'] or os.path.getsize(path) != entry['bytes']:
            problems.append('%s: pack does not match its manifest entry' % lang)
        if not os.path.exists(os.path.join(pack.SITE_DIR, entry['notice'])):
            problems.append('%s: pack notice missing' % lang)
        with gzip.open(path, 'rb') as f:
            data = f.read()
        expected = pack.encode(pack.build_pack(lang, parsed[lang], sources))
        if data != expected:
            problems.append('%s: pack differs from a fresh build of its source' % lang)
        loaded = json.loads(data.decode('utf-8'))
        if len(loaded['books']) != 66:
            problems.append('%s: pack has %d books' % (lang, len(loaded['books'])))
        for osis, chapters in loaded['books'].items():
            for c, verses in enumerate(chapters, start=1):
                for v, text in enumerate(verses, start=1):
                    if text != parsed[lang].get(osis, {}).get(c, {}).get(v, ''):
                        problems.append('%s %s.%d.%d differs from its source' % (lang, osis, c, v))
    return problems


def main():
    problems = []
    sources = common.load_sources()
    for source in sources:
        path = common.cache_path(source)
        if not os.path.exists(path):
            problems.append('missing source file ' + source['file'])
        elif common.sha256_file(path) != source.get('sha256'):
            problems.append('checksum differs for ' + source['file'])
    if problems:
        print('\n'.join(problems))
        sys.exit(1)

    parsed = curate.parse_all(common.cache_path)
    for lang, books in parsed.items():
        if len(books) != 66:
            problems.append('%s: %d books, expected 66' % (lang, len(books)))
        total = parse.verse_count(books)
        if not 30500 <= total <= 31500:
            problems.append('%s: %d verses is outside the expected range' % (lang, total))

    with open(common.CURATED_JSON, encoding='utf-8') as f:
        curated = json.load(f)
    for moment, count in EXPECTED_MOMENTS.items():
        if len(curated.get(moment, [])) != count:
            problems.append('curated %s has %d, expected %d' % (moment, len(curated.get(moment, [])), count))
    refs = {r for refs in curated.values() for r in refs}

    for lang in curate.LANGUAGE_ORDER:
        path = os.path.join(common.VERSES_DIR, lang + '.json.gz')
        if not os.path.exists(path):
            problems.append('missing bundle ' + path)
            continue
        with gzip.open(path, 'rb') as f:
            bundle = json.loads(f.read().decode('utf-8'))
        if {v['ref'] for v in bundle['verses']} != refs:
            problems.append('%s: bundle references differ from curated.json' % lang)
        for verse in bundle['verses']:
            book, chapter, number = verse['ref'].split('.')
            source_text = parsed[lang].get(book, {}).get(int(chapter), {}).get(int(number))
            if source_text != verse['text']:
                problems.append('%s %s differs from its source' % (lang, verse['ref']))
            if not verse['text'].strip():
                problems.append('%s %s is empty' % (lang, verse['ref']))

    problems.extend(verify_packs(parsed, sources))

    if problems:
        print('\n'.join(problems[:50]))
        sys.exit(1)
    print('Scripture data verified: %d languages, %d curated verses each.' % (len(parsed), len(refs)))


if __name__ == '__main__':
    main()
