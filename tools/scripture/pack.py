"""Writes one full-Bible pack per language (gzip JSON), its notice, and the
manifest (batch p8a).

    python3 tools/scripture/pack.py            # writes website/scripture/

Pack format (schema 1): {"schema", "language", "name", "source": [...],
"books": {OSIS id: [chapter, ...]}} where a chapter is a list of verse
strings indexed by verse number minus one. An empty string is a verse number
the translation does not have (for example Matthew 17:21 in the Berean
Standard Bible); an empty chapter list is a whole chapter missing from the
source (Hindi, 1 Kings 18), and "missing" lists those chapters.

Output is byte-for-byte reproducible: sorted keys, fixed gzip mtime.
"""
import gzip
import json
import os
import sys

import common
import curate
from common import BOOKS

SITE_DIR = os.path.join(common.ROOT, 'website', 'scripture')
NOTICES_SRC = os.path.join(common.ROOT, 'app', 'assets', 'notices')
PACK_SCHEMA = 1
PACK_VERSION = 1


COMMON_NOTE = (
    'About this pack: extracted by script from the file named above, with only these changes: '
    'non-breaking spaces become spaces, runs of whitespace collapse to one space, and footnotes, '
    'section headings and (Japanese) furigana are not included. Verse numbering is the source\'s own.'
)
PACK_NOTES = {
    'hi': 'Changes to this text (CC BY-SA 4.0 requires saying so): footnote anchors (#) were removed from verse text. '
          'The source file has no text for 1 Kings 18, so that chapter is shown as unavailable. '
          'This pack is distributed under CC BY-SA 4.0.',
    'fr': 'Doubled apostrophes would be reduced to one; the pinned file contains none.',
}


def notice_text(language):
    with open(os.path.join(NOTICES_SRC, 'scripture-%s.txt' % language), encoding='utf-8') as f:
        text = f.read().rstrip('\n')
    extra = [COMMON_NOTE] + ([PACK_NOTES[language]] if language in PACK_NOTES else [])
    return text + '\n\n' + '\n'.join(extra) + '\n'


def build_pack(language, chapters_by_book, sources):
    books = {}
    missing = []
    for osis, _name, _usfx in BOOKS:
        chapters = chapters_by_book[osis]
        top = max(chapters)
        rows = []
        for c in range(1, top + 1):
            verses = chapters.get(c)
            if not verses:
                rows.append([])
                missing.append('%s.%d' % (osis, c))
                continue
            rows.append([verses.get(v, '') for v in range(1, max(verses) + 1)])
        books[osis] = rows
    return {
        'schema': PACK_SCHEMA,
        'language': language,
        'name': ' + '.join(s['name'] for s in sources if s['language'] == language),
        'source': [s['name'] for s in sources if s['language'] == language],
        'missing': missing,
        'books': books,
    }


def encode(pack):
    return json.dumps(pack, ensure_ascii=False, separators=(',', ':'), sort_keys=True).encode('utf-8')


def write_gzip(path, data):
    with gzip.GzipFile(path, 'wb', compresslevel=9, mtime=0) as f:
        f.write(data)


def main():
    out_dir = sys.argv[1] if len(sys.argv) > 1 else SITE_DIR
    notices_out = os.path.join(out_dir, 'notices')
    os.makedirs(notices_out, exist_ok=True)
    sources = common.load_sources()
    parsed = curate.parse_all(common.cache_path)
    manifest = {'schema': PACK_SCHEMA, 'version': PACK_VERSION, 'packs': []}
    for lang in curate.LANGUAGE_ORDER:
        pack = build_pack(lang, parsed[lang], sources)
        path = os.path.join(out_dir, lang + '.json.gz')
        write_gzip(path, encode(pack))
        notice = 'notices/%s.txt' % lang
        with open(os.path.join(out_dir, notice), 'w', encoding='utf-8', newline='\n') as f:
            f.write(notice_text(lang))
        manifest['packs'].append({
            'language': lang,
            'name': pack['name'],
            'file': lang + '.json.gz',
            'bytes': os.path.getsize(path),
            'sha256': common.sha256_file(path),
            'notice': notice,
            'verses': sum(1 for b in pack['books'].values() for c in b for t in c if t),
            'missing': pack['missing'],
        })
    with open(os.path.join(out_dir, 'manifest.json'), 'w', encoding='utf-8') as f:
        json.dump(manifest, f, ensure_ascii=False, indent=1, sort_keys=True)
        f.write('\n')
    print('Wrote %d packs to %s (%d bytes in total).' % (
        len(manifest['packs']), out_dir, sum(p['bytes'] for p in manifest['packs'])))


if __name__ == '__main__':
    main()
