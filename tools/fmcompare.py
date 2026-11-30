"""Compare two fmsound runs (work/scripts/fmsound.lua) request by request.

    python tools/fmcompare.py A.log B.log [--fm]

Each run logs, per sound request, the PSG's register states frame by frame as runs (their
count and a hash: what is heard) and the PSG and FM write counts and the FM writes' hash. By
default the PSG states are compared: the fm_sound build run with --no-fm against a build with
the US driver must match on every request. --fm compares the FM writes too. Exits 1 on any
difference, and on a request missing from either log.
"""
import re
import sys

LINE = re.compile(r'request ([0-9A-F]{2}): psg (\d+) ([0-9A-F]{8}) w (\d+) (\d+) fm ([0-9A-F]{8})')


def read(path):
    out = {}
    for line in open(path, encoding='utf-8'):
        m = LINE.search(line)
        if m:
            out[m.group(1)] = (int(m.group(2)), m.group(3), int(m.group(4)), int(m.group(5)), m.group(6))
    return out


def main(argv):
    args = [a for a in argv if not a.startswith('--')]
    if len(args) != 2:
        raise SystemExit(__doc__)
    a, b = read(args[0]), read(args[1])
    fm = '--fm' in argv
    bad = 0
    for rid in sorted(set(a) | set(b)):
        if rid not in a or rid not in b:
            print('%s: only in %s' % (rid, args[0] if rid in a else args[1]))
            bad += 1
            continue
        x, y = a[rid], b[rid]
        if x[:2] != y[:2] or (fm and x[3:] != y[3:]):
            print('%s: psg runs %d %s / %d %s   writes psg %d / %d, fm %d / %d'
                  % (rid, x[0], x[1], y[0], y[1], x[2], y[2], x[3], y[3]))
            bad += 1
    print('%d requests, %d differ' % (len(set(a) | set(b)), bad))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
