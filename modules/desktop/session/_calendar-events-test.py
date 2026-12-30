"""All-day events start at local midnight on both sides of a clock change.
Run by `nix flake check` (modules/checks.nix): <this file> <calendar-events.py>
"""

import os
import runpy
import sys
import time
from types import SimpleNamespace

os.environ["TZ"] = "Europe/Bucharest"
time.tzset()
to_local = runpy.run_path(sys.argv[1])["to_local"]

for month, offset in ((1, "+02:00"), (7, "+03:00")):
    day = SimpleNamespace(is_date=lambda: True, get_year=lambda: 2027, get_month=lambda: month, get_day=lambda: 10)
    start, all_day = to_local(day)
    assert all_day
    assert start.isoformat() == f"2027-{month:02}-10T00:00:00{offset}", start.isoformat()
