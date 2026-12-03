#!/usr/bin/env python3
"""Compare two golden-label fixtures and write a Markdown table of the rows that moved.

Used by .github/workflows/reseed-golden-labels.yml to build the pull request body.

    golden-labels-diff.py OLD.xml NEW.xml BODY.md

BODY.md gets the pull request body. One line of counts goes to stdout, for
example `changed=3 unchanged=96 added=0 removed=0 rejected=0`. `rejected` is
always 0 here: a row the seed guards reject stops the run before this script.
"""

import sys
import xml.etree.ElementTree as ET

TEI = "{http://www.tei-c.org/ns/1.0}"


def load(path):
    """Map (kind, id) to label, keeping fixture order."""
    rows = {}
    for item in ET.parse(path).getroot().iter(TEI + "item"):
        rows[(item.get("kind"), item.get("corresp"))] = " ".join("".join(item.itertext()).split())
    return rows


def cell(text):
    return text.replace("|", "\\|") if text else "(none)"


def main(old_path, new_path, body_path):
    old, new = load(old_path), load(new_path)
    changed = [(key, old[key], new[key]) for key in new if key in old and old[key] != new[key]]
    added = [(key, None, new[key]) for key in new if key not in old]
    removed = [(key, old[key], None) for key in old if key not in new]
    unchanged = sum(1 for key in new if key in old and old[key] == new[key])

    lines = [
        "Automated re-seed of `test/xqs/catalog-golden-labels.xml` from the eXist image built from this branch.",
        "",
        "| Changed | Unchanged | Added | Removed | Rejected by seed guards |",
        "| ---: | ---: | ---: | ---: | ---: |",
        f"| {len(changed)} | {unchanged} | {len(added)} | {len(removed)} | 0 |",
        "",
        "## Rows that moved",
        "",
        "Check each **new** label against the record itself. Do not merge a row that looks wrong.",
        "",
        "| id | old | new |",
        "| --- | --- | --- |",
    ]
    for (kind, ident), before, after in changed + added + removed:
        lines.append(f"| `{ident}` ({kind}) | {cell(before) if before is not None else '(row added)'} "
                     f"| {cell(after) if after is not None else '(row removed)'} |")
    if not (changed or added or removed):
        lines.append("| (no label moved) | | |")
    lines += [
        "",
        "Guide: `docs/GOLDEN-LABELS.md`. Merge this, then bring the red pull request up to date (Update branch).",
        "",
    ]
    with open(body_path, "w", encoding="utf-8") as out:
        out.write("\n".join(lines))
    print(f"changed={len(changed)} unchanged={unchanged} added={len(added)} removed={len(removed)} rejected=0")


if __name__ == "__main__":
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    main(*sys.argv[1:])
