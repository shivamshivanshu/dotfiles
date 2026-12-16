---
name: tuicr
description: 'Use when the user says they left reviews or comments in tuicr, asks to address, mark done or clean up tuicr comments, or asks to tidy old tuicr review sessions. Exact commands to pick up comments for the current branch, mark them done after asking, and clear stale sessions. Keywords: tuicr, review comments, address review, mark done, stale sessions, housekeeping.'
---

# tuicr — pick up, mark done, housekeeping

`H` below stands for `python3 ~/.agents/skills/tuicr/scripts/tuicr_review.py` (write it out; it is not an alias): read-only, prints JSON, any path inside the checkout works. Every write is a `tuicr review` command, run only after the user confirms.

## Facts (tuicr 0.31, measured)
- Store: `$XDG_DATA_HOME/tuicr/reviews/` (default `~/.local/share/tuicr/reviews/`; macOS `~/Library/Application Support/tuicr/reviews/`). No config key; only `XDG_DATA_HOME` moves it.
- One session per reviewed scope (commit range, worktree, staged…), so a branch reviewed commit by commit has several; an amend or rebase moves the branch off a session's commits.
- Comments have no resolved state: done means deleted. tuicr deletes a session left with no comments and no review marks, unless a running TUI has it open (`active: true`).
- Pass `--session <path>` (the absolute JSON path from `H`), never a slug: it needs no `--repo` and cannot hit the wrong checkout.
- Remove a session with `tuicr review rm`, never a plain `rm` of its file: that leaves a dangling `index.json` row.
- `tuicr review delete` takes the full comment UUID, not a prefix.

## 1. Pick up comments ("I left reviews in tuicr")
```bash
H pending                                  # sessions on the current branch with comments, oldest first
H pending --branch <name>                  # another branch of this checkout
H pending --all-branches                   # every branch of this checkout
H pending --repo <path>                    # another checkout or worktree
```
`[]` means nothing on this branch: try `--all-branches`, then ask which checkout.
- Line numbers refer to the reviewed code, not `HEAD`: read `side: new` lines with `git show <new_rev>:<path>` and `side: old` lines with `git show <old_rev>:<path>`. A null rev means the working tree at review time. Find the same code in `HEAD` by its text before editing.
- A comment whose `author` is an agent name is an earlier agent reply, not a task.
- By `comment_type`: `issue` — fix first; `nit` — fix, or say why not; `question` — answer it in your report, and change code only if the answer exposes a problem; `none` — read the text to decide.
- Fix, then commit per the repo's workflow (amend or fixup per the git skill). Keep a map: comment id → the change (commit SHA plus one line) or the answer.
- Do not add review comments of your own unless asked.

## 2. Mark done and clean up — always ask first
Once the fixes are verified, show one table and ask (Harness mechanics: ask the user):

| # | id | location | change |
|---|----|----------|--------|
| 1 | `641d5ddf` | `src/a.cpp:95` | `a1b2c3d` compare via the helper |

"Mark done in tuicr (deletes them)? all / numbers / none". Then, per session:
```bash
tuicr review clear --session <path>                           # every comment of the session confirmed: drops comments and marks, deletes the session
tuicr review delete --session <path> --comment-id <full id>   # only some confirmed: once per confirmed id
```
Verify with `H pending`. A session the TUI has open (`active: true`) survives `clear`: ask the user to quit tuicr (`:q`), then rerun `clear` if it is still listed.

Only when the user wants to read replies in tuicr before you delete anything, reply on the comment's line:
```bash
tuicr review add --session <path> --target-file <file> --line <n> --side new --username "<agent name>" "Done in <sha>: <one line>"
```

## 3. Housekeeping — stale comments and old sessions
tuicr prunes empty and old sessions itself; `H stale` adds what needs git: sessions whose checkout, branch or reviewed commits are gone. Preview everything first:
```bash
tuicr review prune --empty --all --dry-run            # no comments, no review marks
tuicr review prune --older-than 30d --all --dry-run   # not updated for 30 days (12h, 6weeks… also work)
H stale --all                                         # reason: repo_gone | branch_gone | superseded (a reviewed commit left the branch); carries comments
```
Drop `--all` for this checkout only. Show one table (slug, `comment_count`, reason, `updated_at`), list any comments a candidate still holds (they may be unaddressed; for a `prune --older-than` candidate run `tuicr review comments --session <path>`), and ask which to remove. Then:
```bash
tuicr review prune --empty --all                      # user took a whole preview: rerun that prune without --dry-run
tuicr review rm --session <path>                      # otherwise once per chosen session; refuses an active one
```
`prune` skips active sessions and also drops index rows whose file is gone. Finish by rerunning the previews and reporting what is left.
