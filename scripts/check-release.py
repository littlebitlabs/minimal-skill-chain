#!/usr/bin/env python3
"""The release check: every reference to this repository's version points at VERSION, and nothing generated
from it is stale. Read-only. Standard library only, plus git and bash, and PyYAML for the collections check
(export-collections.py needs it too).

    python3 scripts/check-release.py

Run it after the version bump and before tagging, and again before merging or syncing; scripts/sync-public.sh
runs it itself. It prints one `ok` or `FAIL` line per check, then `all checks passed` or `N check(s) failed`
(exit status 1).

  VERSION        one line, X.Y.Z, not older than the last release tag
  tags           the tag of VERSION, once made, is in HEAD's history and has the date of its CHANGELOG section
  CHANGELOG      [Unreleased] is empty, the top release is VERSION, versions and dates only go down, and a
                 released section is what it was at its tag (an entry that landed in an old section fails)
  agent-skills   scripts/render-agent-skills.sh gives the committed files again, byte for byte
  collections    export-collections.py gives each example's committed docs/collections again (its OpenAPI
                 info.version is VERSION)
  sweep          every X.Y.Z number in the tracked files, except the history logs and the recorded examples,
                 is VERSION or one of the known numbers below
"""
import datetime
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
SELF = pathlib.Path(__file__).resolve().relative_to(ROOT).as_posix()  # names old numbers in its own tables below
SEMVER = r"\d+\.\d+\.\d+"
DATE = r"\d{4}-\d{2}-\d{2}"

# Numbers that look like versions but are not this repository's. The sweep lets these through and fails on any
# other X.Y.Z outside the history logs and the recorded examples, so a stale reference to an old release, and
# every new number, gets looked at by a person. When the Minimal baseline moves: change BASELINE, then look at
# everything that still says the old number; a mention that stays on purpose moves to HISTORY.
BASELINE = {"0.69.2": "Minimal Core", "0.3.0": "minimal-setup", "0.2.4": "Relay"}
HISTORY = {"0.62.13": "Minimal Core before the baseline, named where the text says what changed since"}
FORMATS = {"2.1.0": "Postman collection schema", "3.0.3": "OpenAPI"}
LOGS = {"CHANGELOG.md", "PLAN.md", "MEMORY.md"}  # history: old versions are the point
RECORDS = "examples/"  # recorded runs pin Minimal's and third parties' versions; their collections are check 5
EDITED_AFTER_RELEASE = {"0.1.0"}  # CHANGELOG sections edited on purpose after their tag (the public scrub)

fails = 0


def report(good, ok_text, fail_text):
    global fails
    print(("  ok   " + ok_text) if good else ("  FAIL " + fail_text))
    fails += 0 if good else 1


def git(*args):
    r = subprocess.run(["git", *args], cwd=ROOT, capture_output=True, text=True)
    return r.returncode, r.stdout


def key(version):
    return tuple(int(n) for n in version.split("."))


def real_date(text):
    try:
        datetime.date.fromisoformat(text)
        return True
    except (TypeError, ValueError):
        return False


def sections(text):
    """The CHANGELOG as [{name, date, body}], in file order; name is Unreleased, X.Y.Z or an unknown heading."""
    out = []
    for line in text.splitlines():
        m = re.match(rf"## \[(Unreleased|{SEMVER})\](?: - ({DATE}))?\s*$", line)
        if m:
            out.append({"name": m.group(1), "date": m.group(2), "body": []})
        elif line.startswith("## "):
            out.append({"name": line, "date": None, "body": []})
        elif out:
            out[-1]["body"].append(line)
    return out


def body(section):
    return "\n".join(section["body"]).strip()


def entries(section):
    return [line for line in section["body"] if line.strip() and not line.startswith("### ")]


def tree(path):
    return {f.relative_to(path).as_posix(): f.read_bytes() for f in path.rglob("*") if f.is_file()}


def differences(new, have):
    a, b = tree(new), tree(have)
    return sorted(k for k in a.keys() | b.keys() if a.get(k) != b.get(k))


def release_tags():
    tags = {}
    for tag in git("tag", "-l", "v*")[1].split():
        m = re.fullmatch(rf"v({SEMVER})-({DATE})", tag)
        if m:
            tags[m.group(1)] = (tag, m.group(2))
    return tags


def check_version_and_tags(version, tags, log):
    latest = max(tags, key=key) if tags else None
    if latest and key(version) < key(latest):
        report(False, "", f"VERSION {version} is older than the last release {latest}")
    elif latest == version:
        report(True, f"VERSION {version} is the last release (nothing newer is claimed)", "")
    else:
        report(True, f"VERSION {version} is newer than the last release ({latest})", "")
    if version in tags:
        tag, date = tags[version]
        report(git("merge-base", "--is-ancestor", tag, "HEAD")[0] == 0, f"{tag} is in HEAD's history",
               f"{tag} is not in HEAD's history: this is not the commit that was released")
        section = next((s for s in log if s["name"] == version), None)
        report(section is not None and section["date"] == date, f"{tag} carries its CHANGELOG date",
               f"{tag} says {date}, the CHANGELOG section says {section and section['date']}")
    return latest


def check_changelog(version, latest, tags, log):
    names = [s["name"] for s in log]
    report(names[:1] == ["Unreleased"], "CHANGELOG starts with [Unreleased]", "CHANGELOG must start with ## [Unreleased]")
    waiting = entries(log[0]) if names[:1] == ["Unreleased"] else []
    hint = "bump VERSION, then promote them" if latest == version else f"promote them into [{version}]"
    report(not waiting, "nothing is left under [Unreleased]", f"[Unreleased] still has {len(waiting)} line(s): {hint}")
    top = names[1] if len(names) > 1 else None
    report(top == version, f"the top release in the CHANGELOG is [{version}]",
           f"the top release in the CHANGELOG is [{top}], VERSION is {version}")
    released = [s for s in log[1:] if re.fullmatch(SEMVER, s["name"])]
    versions = [s["name"] for s in released]
    report(versions == sorted(set(versions), key=key, reverse=True), "release sections only go down, none twice",
           "release sections are out of order or repeated")
    dates = [s["date"] for s in released]
    report(all(real_date(d) for d in dates) and all(a >= b for a, b in zip(dates, dates[1:])),
           "release dates are real and only go down", "a release date is missing, not a real date, or newer than the release above it")
    section = next((s for s in released if s["name"] == version), None)
    report(section is not None and any(line.lstrip().startswith("- ") for line in section["body"]),
           f"[{version}] lists its changes", f"[{version}] has no entries")
    edited = []
    for ver, (tag, _) in sorted(tags.items(), key=lambda kv: key(kv[0])):
        if ver in EDITED_AFTER_RELEASE:
            continue
        now = next((s for s in log if s["name"] == ver), None)
        rc, old = git("show", f"{tag}:CHANGELOG.md")
        then = next((s for s in sections(old) if s["name"] == ver), None) if rc == 0 else None
        if now is None or then is None or body(now) != body(then):
            edited.append(ver)
    report(not edited, "released CHANGELOG sections are unchanged since their tags",
           f"CHANGELOG sections changed since their tag: {', '.join(edited)} - did an entry land in an old section?")


def check_agent_skills(version):
    with tempfile.TemporaryDirectory() as tmp:
        t = pathlib.Path(tmp)
        (t / "scripts").mkdir()
        (t / "agent-skills").mkdir()
        shutil.copy(ROOT / "VERSION", t)
        shutil.copy(ROOT / "scripts" / "render-agent-skills.sh", t / "scripts")
        shutil.copy(ROOT / "agent-skills" / "minimal-chain-SKILL.md", t / "agent-skills")
        r = subprocess.run(["bash", str(t / "scripts" / "render-agent-skills.sh")], capture_output=True, text=True)
        if r.returncode:
            return report(False, "", "scripts/render-agent-skills.sh failed: " + r.stderr.strip()[-200:])
        stale = [p.name for p in sorted((t / "agent-skills").iterdir())
                 if p.name != "minimal-chain-SKILL.md" and (ROOT / "agent-skills" / p.name).read_bytes() != p.read_bytes()]
        report(not stale, f"agent-skills/ is what the renderer gives at {version}, SHA256SUMS included",
               f"agent-skills/ is stale ({', '.join(stale[:4])}{' ...' if len(stale) > 4 else ''}): run scripts/render-agent-skills.sh")


def check_collections(version):
    generator = ROOT / ".claude" / "skills" / "shared" / "export-collections.py"
    for have in sorted((ROOT / "examples").glob("*/docs/collections")):
        run = have.parent.parent
        rel = run.relative_to(ROOT).as_posix()
        with tempfile.TemporaryDirectory() as tmp:
            t = pathlib.Path(tmp)
            dst = t / "examples" / run.name
            dst.mkdir(parents=True)
            shutil.copy(ROOT / "VERSION", t)  # the generator reads ../../VERSION from the run folder
            shutil.copy(run / "backend-plan.yaml", dst)
            if (run / "definitions").is_dir():
                shutil.copytree(run / "definitions", dst / "definitions")
            r = subprocess.run([sys.executable, str(generator), str(dst)], capture_output=True, text=True)
            if r.returncode:
                report(False, "", f"{rel}: export-collections.py failed (is PyYAML installed?): {r.stderr.strip()[-160:]}")
                continue
            stale = differences(dst / "docs" / "collections", have)
            report(not stale, f"{rel}/docs/collections is what the generator gives at {version}",
                   f"{rel}/docs/collections is stale ({', '.join(stale[:3])}): "
                   f"run python3 .claude/skills/shared/export-collections.py {rel}")


def check_sweep(version):
    known = {version, *BASELINE, *HISTORY, *FORMATS}
    found = []
    for name in filter(None, git("ls-files", "-z")[1].split("\0")):
        if name in LOGS or name == SELF or name.startswith(RECORDS):
            continue
        try:
            text = (ROOT / name).read_text(encoding="utf-8")
        except (UnicodeDecodeError, OSError):
            continue
        for n, line in enumerate(text.splitlines(), 1):
            for m in re.finditer(rf"(?<![\w.])v?({SEMVER})(?!\w|\.\d)", line):
                if m.group(1) not in known:
                    found.append(f"{name}:{n}: {m.group(0)}")
    report(not found, f"no version number outside the logs and examples is stale or unknown (known: {version} and {len(known) - 1} baseline/format numbers)",
           f"{len(found)} version number(s) that are neither {version} nor a known baseline/format number - update them, or "
           "if one belongs there, add it to BASELINE/HISTORY/FORMATS in this script:\n         " + "\n         ".join(found[:12])
           + ("\n         ..." if len(found) > 12 else ""))


def main():
    raw = (ROOT / "VERSION").read_text()
    version = raw.strip()
    if not re.fullmatch(SEMVER, version) or raw.count("\n") > 1:
        report(False, "", f"VERSION must be one line, X.Y.Z; it holds {raw!r}")
        print("1 check(s) failed")
        return 1
    tags = release_tags()
    log = sections((ROOT / "CHANGELOG.md").read_text())
    print("== VERSION, tags, CHANGELOG ==")
    latest = check_version_and_tags(version, tags, log)
    check_changelog(version, latest, tags, log)
    print("== generated from VERSION ==")
    check_agent_skills(version)
    check_collections(version)
    print("== every other number ==")
    check_sweep(version)
    print("all checks passed" if not fails else f"{fails} check(s) failed")
    return 1 if fails else 0


if __name__ == "__main__":
    sys.exit(main())
