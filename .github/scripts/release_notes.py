#!/usr/bin/env python3
"""Build the changelog block of a release body.

The notes follow one fixed template so every build reads the same way: six
sections, always present, always in the same order, each with its emoji. A
commit lands in the section of its Conventional Commits type; a commit without
one lands in "Changements", which is the neutral bucket.

The previous build's notes are carried over under "Et dans le build précédent",
the way Mihon appends "And in v0.21.2", so a reader upgrading after a gap still
sees what they skipped.
"""

from __future__ import annotations

import argparse
import re
import subprocess
import sys
from dataclasses import dataclass, field

START = "<!-- changelog:start -->"
END = "<!-- changelog:end -->"

# (key, emoji heading) in display order. The first three are the ones readers
# look for; the rest fill in only when relevant, but the heading is always
# printed so the shape of a release never changes.
SECTIONS = [
    ("feat", "✨ Nouveautés"),
    ("change", "⚙️ Changements"),
    ("perf", "🚀 Améliorations"),
    ("fix", "🧩 Corrections"),
    ("remove", "🧹 Suppressions"),
    ("chore", "🔧 Sous le capot"),
]

TYPE_TO_SECTION = {
    "feat": "feat",
    "feature": "feat",
    "add": "feat",
    "fix": "fix",
    "bugfix": "fix",
    "hotfix": "fix",
    "perf": "perf",
    "performance": "perf",
    "opti": "perf",
    "remove": "remove",
    "removal": "remove",
    "drop": "remove",
    "delete": "remove",
    "deprecate": "remove",
    "ci": "chore",
    "build": "chore",
    "chore": "chore",
    "deps": "chore",
    "test": "chore",
    "tests": "chore",
    "docs": "chore",
    "style": "change",
    "refactor": "change",
    "revert": "change",
    "change": "change",
}

EMOJI_BY_SECTION = {key: heading.split(" ")[0] for key, heading in SECTIONS}

CONVENTIONAL = re.compile(
    r"^(?P<type>[a-zA-Z]+)(?:\((?P<scope>[^)]+)\))?(?P<breaking>!)?:\s*(?P<desc>.+)$"
)
MERGE = re.compile(r"^Merge (pull request|branch) ")


@dataclass
class Commit:
    subject: str
    section: str = "change"
    scope: str | None = None
    description: str = ""

    def line(self, with_emoji: bool = False) -> str:
        prefix = f"{EMOJI_BY_SECTION[self.section]} " if with_emoji else ""
        scope = f"**{self.scope}** · " if self.scope else ""
        return f"- {prefix}{scope}{self.description}"


@dataclass
class HistoryBuild:
    sha: str = ""
    date: str = ""
    commits: list[Commit] = field(default_factory=list)


BULLET = re.compile(r"^-\s*")
RENDERED_SCOPE = re.compile(r"^\*\*(?P<scope>[^*]+)\*\*\s*·\s*(?P<desc>.+)$")


def strip_rendered_markup(line: str) -> tuple[str, str | None]:
    """Turns a bullet from a previous body back into a subject and its section.

    Notes are re-read on every build (that is how the history carries over), so
    the parser must understand what this script itself printed: an optional
    leading bullet, an optional section emoji, and a bold scope.
    """
    text = BULLET.sub("", line.strip()).strip()
    section = None
    for key, heading in SECTIONS:
        emoji = heading.split(" ")[0]
        if text.startswith(emoji):
            section = key
            text = text[len(emoji) :].strip()
            break
    scope = None
    rendered = RENDERED_SCOPE.match(text)
    if rendered:
        scope = rendered.group("scope").strip()
        text = rendered.group("desc").strip()
    return text, section or scope and None


def parse_commit(subject: str, section: str | None = None) -> Commit | None:
    subject = subject.strip()
    if not subject or MERGE.search(subject):
        return None
    if section:
        # Already classified by the emoji of a previous body: keep it, the
        # subject has lost its Conventional Commits prefix by now.
        description = subject[0].upper() + subject[1:]
        return Commit(subject=subject, section=section, description=description)
    match = CONVENTIONAL.match(subject)
    if not match:
        return Commit(
            subject=subject,
            section="change",
            description=subject[0].upper() + subject[1:],
        )
    kind = match.group("type").lower()
    description = match.group("desc").strip()
    description = description[0].upper() + description[1:] if description else subject
    if match.group("breaking"):
        description = f"{description} (rupture)"
    return Commit(
        subject=subject,
        section=TYPE_TO_SECTION.get(kind, "change"),
        scope=match.group("scope"),
        description=description,
    )


def git(*args: str) -> str:
    result = subprocess.run(
        ["git", *args], capture_output=True, text=True, check=True
    )
    return result.stdout


def commits_between(repo: str, start: str | None, end: str) -> list[Commit]:
    if start:
        try:
            git("-C", repo, "cat-file", "-e", f"{start}^{{commit}}")
            raw = git("-C", repo, "log", "--no-merges", "--pretty=%s", f"{start}..{end}")
        except subprocess.CalledProcessError:
            raw = git("-C", repo, "log", "--no-merges", "--pretty=%s", "-12", end)
    else:
        raw = git("-C", repo, "log", "--no-merges", "--pretty=%s", "-12", end)
    commits = [parse_commit(line) for line in raw.splitlines()]
    return [c for c in commits if c is not None]


def split_previous_body(body: str) -> tuple[list[Commit], list[HistoryBuild]]:
    """Reads the previous release body back into its own commits + history."""
    if not body:
        return [], []
    marked = re.search(re.escape(START) + r"(.*?)" + re.escape(END), body, re.S)
    source = marked.group(1) if marked else body

    own: list[Commit] = []
    history: list[HistoryBuild] = []
    current: HistoryBuild | None = None
    for line in source.splitlines():
        stripped = line.strip()
        if stripped.startswith("### 📦"):
            title = stripped[len("### 📦") :]
            sha_match = re.search(r"—\s*([0-9a-f]{7,40})", title)
            date_match = re.search(r"·\s*(.+)$", title)
            current = HistoryBuild(
                sha=sha_match.group(1) if sha_match else "",
                date=date_match.group(1).strip() if date_match else "",
            )
            history.append(current)
            continue
        if not stripped.startswith("- "):
            continue
        subject, section = strip_rendered_markup(stripped)
        commit = parse_commit(subject, section)
        if commit is None:
            continue
        if current is None:
            own.append(commit)
        else:
            current.commits.append(commit)
    return own, history


def render(
    own: list[Commit], history: list[HistoryBuild], max_history: int = 3
) -> str:
    lines: list[str] = []
    by_section: dict[str, list[Commit]] = {}
    for commit in own:
        by_section.setdefault(commit.section, []).append(commit)

    # A commit read back from the previous body must not be printed twice when
    # it is also part of the new range.
    seen = {commit.subject for commit in own}
    if not own:
        lines.append(
            "- Recompilation à l'identique : aucun changement de code depuis "
            "le build précédent."
        )
        lines.append("")

    for key, heading in SECTIONS:
        entries = by_section.get(key, [])
        lines.append(f"### {heading}")
        if entries:
            lines.extend(commit.line() for commit in entries)
        else:
            lines.append("—")
        lines.append("")

    for build in history[:max_history]:
        build.commits = [c for c in build.commits if c.subject not in seen]
        seen.update(c.subject for c in build.commits)
        if not build.commits:
            continue
        label = " · ".join(part for part in (build.sha[:7], build.date) if part)
        lines.append(
            "### 📦 Et dans le build précédent"
            + (f" — {label}" if label else "")
        )
        lines.extend(commit.line(with_emoji=True) for commit in build.commits)
        lines.append("")

    return "\n".join(lines).strip()


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repo", default=".")
    parser.add_argument("--from", dest="start", default=None, help="previous build SHA")
    parser.add_argument("--to", dest="end", default="HEAD")
    parser.add_argument(
        "--previous-body",
        dest="previous_body",
        default=None,
        help="file holding the body of the release being replaced",
    )
    parser.add_argument("--history", type=int, default=3)
    args = parser.parse_args()

    previous = ""
    if args.previous_body:
        try:
            with open(args.previous_body, encoding="utf-8") as handle:
                previous = handle.read()
        except OSError:
            previous = ""

    previous_own, previous_history = split_previous_body(previous)
    previous_sha = ""
    previous_date = ""
    for line in previous.splitlines():
        if line.startswith("SHA:"):
            previous_sha = line.split(":", 1)[1].strip()
            break
    heading = re.search(r"^##\s.*?—\s*(.+)$", previous, re.M)
    if heading:
        previous_date = heading.group(1).strip()

    own = commits_between(args.repo, args.start, args.end)
    history: list[HistoryBuild] = []
    if previous_own:
        history.append(
            HistoryBuild(sha=previous_sha, date=previous_date, commits=previous_own)
        )
    history.extend(previous_history)

    print(START)
    print(
        render(
            own,
            history,
            max_history=max(1, args.history),
        )
    )
    print(END)
    return 0


if __name__ == "__main__":
    sys.exit(main())
