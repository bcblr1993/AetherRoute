"""Check 8 h and 24 h from the same uninterrupted live UI probe run."""
import csv
import json
import math
import statistics
import sys
from pathlib import Path


def report(rows):
    last = None
    for elapsed, memory in rows:
        if not math.isfinite(elapsed) or not math.isfinite(memory) or memory <= 0:
            raise ValueError("Invalid footprint sample")
        if last is None:
            if not 0 <= elapsed < 5:
                raise ValueError("Missing initial sample")
        elif not 0 < elapsed - last <= 30:
            raise ValueError("Nonmonotonic time or missing samples")
        last = elapsed
    if last is None or last < 86400:
        raise ValueError("Need 24 continuous hours from a single process")
    result = []
    for hours in (8, 24):
        end = hours * 3600
        values = [v for t, v in rows if t <= end]
        if len(values) < end / 2 * 0.95:
            raise ValueError("Insufficient sampling coverage")
        early = [v for t, v in rows if end / 4 <= t < end / 2]
        late = [v for t, v in rows if end * .75 <= t <= end]
        growth = statistics.median(late) - statistics.median(early)
        result.append(dict(hours=hours, samples=len(values), medianMiB=statistics.median(values),
                           peakMiB=max(values), growthMiB=growth))
    return result


if __name__ == '__main__':
    folder = Path(sys.argv[1])
    with (folder / 'memory.csv').open() as file:
        results = report([(float(t), float(v)) for t, v in csv.reader(file)])
    text = json.dumps(results, indent=2)
    (folder / 'memory-checkpoints.json').write_text(text + '\n')
    print(text)
    if any(x['growthMiB'] > 8 or x['medianMiB'] > 98 or x['peakMiB'] > 117 for x in results):
        sys.exit("Long-run UI memory exceeds performance budgets")
