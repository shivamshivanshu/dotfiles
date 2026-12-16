#!/usr/bin/env python3
"""Read-only tuicr session reports for agents: pending comments, and sessions git has left behind."""
from __future__ import annotations

import argparse
import json
import subprocess
import sys
from dataclasses import asdict, dataclass
from datetime import datetime, timezone
from enum import Enum
from pathlib import Path
from typing import Any

# Keys read from tuicr's internal session JSON; checked so a format change fails loudly.
REQUIRED_SESSION_KEYS = ("repo_path", "branch_name", "diff_source", "commit_range")
DIFF_SOURCES_WITH_COMMITS = ("commit_range", "working_tree_and_commits", "staged_unstaged_and_commits")


class StaleReason(str, Enum):
    REPO_GONE = "repo_gone"
    BRANCH_GONE = "branch_gone"
    SUPERSEDED = "superseded"


@dataclass(frozen=True)
class Session:
    slug: str
    kind: str
    path: str
    active: bool
    updated_at: datetime
    comment_count: int
    reviewed_count: int
    repo_path: str | None
    branch: str | None
    diff_source: str
    new_rev: str | None
    old_rev: str | None
    commits: tuple[str, ...]


def run_tuicr(*args: str) -> Any:
    result = subprocess.run(["tuicr", "review", *args], check=True, text=True, capture_output=True)
    return json.loads(result.stdout)


def run_git(repo: str, *args: str, check: bool = False) -> subprocess.CompletedProcess[str]:
    return subprocess.run(["git", "-C", repo, *args], check=check, text=True, capture_output=True)


def parse_utc(timestamp: str) -> datetime:
    # tuicr documents its timestamps as UTC; seconds suffice to order sessions.
    return datetime.fromisoformat(timestamp[:19]).replace(tzinfo=timezone.utc)


def load_session(row: dict) -> Session:
    detail = json.loads(Path(row["path"]).read_text())
    missing = [key for key in REQUIRED_SESSION_KEYS if key not in detail]
    if missing:
        raise ValueError(f"{row['path']}: session JSON lacks {missing}; tuicr's format changed")
    commits: tuple[str, ...] = tuple(detail["commit_range"] or [])
    has_commits = detail["diff_source"] in DIFF_SOURCES_WITH_COMMITS and bool(commits)
    return Session(
        slug=row["slug"],
        kind=row["kind"],
        path=row["path"],
        active=row["active"],
        updated_at=parse_utc(row["updated_at"]),
        comment_count=row["comment_count"],
        reviewed_count=row["reviewed_count"],
        repo_path=(detail["repo_path"] or "").rstrip("/") or None,
        branch=detail["branch_name"],
        diff_source=detail["diff_source"],
        # commit_range is stored newest-first; the new side of a *_and_commits scope is the working tree.
        new_rev=commits[0] if has_commits and detail["diff_source"] == "commit_range" else None,
        old_rev=f"{commits[-1]}~1" if has_commits else None,
        commits=commits,
    )


def list_rows(repo: str | None) -> list[dict]:
    rows = run_tuicr("list", "--all") if repo is None else run_tuicr("list", "--repo", repo)
    return [row for row in rows if Path(row["path"]).is_file()]


def checkout_reason(session: Session) -> StaleReason | None:
    if session.kind != "local" or session.repo_path is None:
        return None
    if not Path(session.repo_path).is_dir():
        return StaleReason.REPO_GONE
    if session.branch is None:
        return None
    branch_ref = f"refs/heads/{session.branch}"
    if run_git(session.repo_path, "rev-parse", "--verify", "--quiet", branch_ref).returncode != 0:
        return StaleReason.BRANCH_GONE
    if not session.commits:
        return None
    unreachable = run_git(session.repo_path, "rev-list", "-n1", *session.commits, f"^{branch_ref}")
    return StaleReason.SUPERSEDED if unreachable.returncode != 0 or unreachable.stdout.strip() else None


def with_comments(session: Session, **extra: object) -> dict:
    comments = run_tuicr("comments", "--session", session.path) if session.comment_count else []
    return {**asdict(session), **extra, "comments": comments}


def repo_root(path: str) -> str:
    return run_git(path, "rev-parse", "--show-toplevel", check=True).stdout.strip()


def cmd_pending(args: argparse.Namespace) -> list[dict]:
    root = repo_root(args.repo)
    branch = None if args.all_branches else (args.branch or run_git(root, "branch", "--show-current").stdout.strip())
    sessions = [
        s
        for s in map(load_session, (row for row in list_rows(root) if row["comment_count"] > 0))
        if branch is None or s.branch == branch
    ]
    return [with_comments(s) for s in sorted(sessions, key=lambda s: s.updated_at)]


def cmd_stale(args: argparse.Namespace) -> list[dict]:
    report = []
    for session in map(load_session, list_rows(None if args.all else repo_root(args.repo))):
        reason = checkout_reason(session)
        if reason is not None:
            report.append(with_comments(session, reason=reason))
    return report


def parse_args(argv: list[str]) -> argparse.Namespace:
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)

    pending = sub.add_parser("pending", help="sessions with comments on a branch, each with its comments")
    pending.add_argument("--repo", default=".", help="any path inside the checkout (default: cwd)")
    pending.add_argument("--branch", help="branch to match (default: the checkout's current branch)")
    pending.add_argument("--all-branches", action="store_true", help="every branch of the checkout")
    pending.set_defaults(handler=cmd_pending)

    stale = sub.add_parser("stale", help="sessions whose checkout, branch or commits are gone, with comments")
    stale.add_argument("--repo", default=".", help="any path inside the checkout (default: cwd)")
    stale.add_argument("--all", action="store_true", help="every checkout tuicr knows about")
    stale.set_defaults(handler=cmd_stale)

    return parser.parse_args(argv)


def main(argv: list[str]) -> int:
    args = parse_args(argv)
    try:
        report = args.handler(args)
    except subprocess.CalledProcessError as error:
        print(f"{' '.join(error.cmd)} failed ({error.returncode}): {error.stderr.strip()}", file=sys.stderr)
        return error.returncode
    except ValueError as error:
        print(error, file=sys.stderr)
        return 1
    print(json.dumps(report, indent=2, default=datetime.isoformat))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
