#!/usr/bin/env python3
"""Check the documentation coverage map against the packaged API manifest."""
from collections import Counter
from pathlib import Path
import sys

import yaml

manifest_path, document_path = map(Path, sys.argv[1:])
manifest = yaml.safe_load(manifest_path.read_text())
expected = {module['name'] for module in manifest['modules']}
rows = []
for line in document_path.read_text().splitlines():
    if not line.startswith('| `'):
        continue
    cells = [cell.strip() for cell in line.split('|')[1:-1]]
    if len(cells) != 4 or cells[1] not in {'Covered', 'Not covered'} or cells[2] not in {'Covered', 'Not covered'}:
        raise SystemExit(f'Invalid coverage row: {line}')
    rows.append(cells[0].strip('`'))
counts = Counter(rows)
if set(rows) != expected or any(count != 1 for count in counts.values()):
    raise SystemExit('Module coverage differs from the API manifest: '
                     f'missing={sorted(expected - set(rows))}, '
                     f'extra={sorted(set(rows) - expected)}, '
                     f'duplicates={sorted(name for name, count in counts.items() if count != 1)}')
print(f'Framework coverage map accounts for all {len(expected)} manifest modules.')
