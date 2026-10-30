#!/usr/bin/env python3
"""
Builds the built-in exercises' pictures for the public catalogue bucket.

    git clone https://github.com/yuhonas/free-exercise-db <clone>
    git -C <clone> checkout f00c92c7dcf1216a928a52c3706c7ce8e2f71ed5
    python3 tool/build_catalogue_images.py <clone>/exercises <out>

Run from the fittnes_tracker/ directory. Needs Pillow. For every exercise in
exercises/exercises.csv it writes <out>/<id>/0.jpg and <out>/<id>/1.jpg
(start and end position), 600 px wide, metadata stripped, which is what an
exercise's key `catalogue/<id>` points at. Upload <out> as the bucket's
`catalogue/` folder; docs/built-in-exercise-images.md §6 has the command.
"""
import csv, os, sys
from PIL import Image

WIDTH = 600  # a half-width card on a 3x phone, with room to spare
FRAMES = ('0.jpg', '1.jpg')


def main(source: str, out: str) -> None:
    here = os.path.dirname(os.path.abspath(__file__))
    with open(os.path.join(here, '..', 'exercises', 'exercises.csv'), encoding='utf-8') as f:
        rows = list(csv.DictReader(f.read().lstrip('\n').splitlines()))

    total = 0
    for row in rows:
        ex_id = row['id'].strip()
        os.makedirs(os.path.join(out, ex_id), exist_ok=True)
        for frame in FRAMES:
            with Image.open(os.path.join(source, ex_id, frame)) as img:
                img = img.convert('RGB')
                height = round(img.height * WIDTH / img.width)
                target = os.path.join(out, ex_id, frame)
                img.resize((WIDTH, height), Image.LANCZOS).save(target, 'JPEG', quality=80, optimize=True)
            with open(target, 'rb') as f:
                data = f.read()
            # The app treats a file without the JPEG end marker as cut short.
            assert data[-2:] == b'\xff\xd9', target
            total += len(data)

    print(f'{len(rows)} exercises, {len(rows) * len(FRAMES)} pictures, {total / 1e6:.1f} MB in {out}')


if __name__ == '__main__':
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
