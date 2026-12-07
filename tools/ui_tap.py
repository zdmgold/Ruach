"""Taps the centre of the on-screen element whose text or description is a word
(else contains it), from a `uiautomator dump` file (used by the three_d workflow's
reader walk-through). `--list` prints every labelled element instead."""
import re
import subprocess
import sys
import xml.etree.ElementTree as ET


def nodes(path):
    for n in ET.parse(path).getroot().iter('node'):
        label = n.get('text') or n.get('content-desc') or ''
        m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', n.get('bounds') or '')
        if label and m:
            x1, y1, x2, y2 = map(int, m.groups())
            yield label, (x1 + x2) // 2, (y1 + y2) // 2


def main():
    path, word = sys.argv[1], sys.argv[2]
    if '--list' in sys.argv:
        for label, x, y in nodes(path):
            print('%4d,%4d  %s' % (x, y, label.replace('\n', ' ')[:70]))
        return 0
    found = list(nodes(path))
    # An exact label wins over a longer label that merely contains the word.
    for match in (lambda l: l.lower() == word.lower(), lambda l: word.lower() in l.lower()):
        for label, x, y in found:
            if match(label):
                print('tap %s at %d,%d' % (label[:40], x, y))
                subprocess.run(['adb', 'shell', 'input', 'tap', str(x), str(y)], check=True)
                return 0
    print('no element with %r' % word)
    return 1


sys.exit(main())
