"""pytest JUnit XML -> TAP case lines for the evidence kit ("ok N - file::Class::test", "not ok", "# SKIP").

Every <testcase> is a case. Errors in collection or fixtures are failing cases too (pytest writes them as
<error>). A missing or empty XML (pytest crashed before writing it) is one failing case.
ponytail: own converter per project; kit issue falkloewert/glass-factory#24 tracks a shared one.
"""

import sys
import xml.etree.ElementTree as ET

n = 0


def case(ok, name, skip=False):
    global n
    n += 1
    name = name.replace("#", "\\#")
    print(f"{'ok' if ok else 'not ok'} {n} - {name}{' # SKIP' if skip else ''}")


try:
    root = ET.parse(sys.argv[1]).getroot()
    cases = list(root.iter("testcase"))
except (OSError, ET.ParseError, IndexError) as e:
    cases = []
    case(False, f"pytest wrote no JUnit XML ({e})")

for tc in cases:
    name = f"{tc.get('classname', '')}::{tc.get('name', '')}"
    if tc.find("failure") is not None or tc.find("error") is not None:
        case(False, name)
    elif tc.find("skipped") is not None:
        case(True, name, skip=True)
    else:
        case(True, name)

if not cases and n == 0:
    case(False, "pytest collected no tests")
print(f"1..{n}")
