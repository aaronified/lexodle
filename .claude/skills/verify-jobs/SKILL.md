---
name: verify-jobs
description: Never trust a background watcher or promise to "check later". Use whenever a merge, release or CI wait is delegated to a background job, and at every report to the user while one is pending.
---

# Verify, never assume

Background jobs (`merge_when_green.sh`, `release_after2.sh`, any `nohup` loop) die when the container restarts. A promise that "a watcher will do it" is worth nothing until checked. The user has had to ask "released?" and "done?" because this was skipped.

## Why watchers fail

A `nohup` shell loop lives in the container. When the container restarts (it does, often, while the user is away) the loop is gone and nothing tells you. So a shell watcher is never the thing that finishes the work.

## What to use instead

- **Wait in the harness:** run the wait with Bash `run_in_background: true` (e.g. `gh run watch ID --exit-status`) and do the next step in the notification it triggers.
- **Always arm a timer too:** `send_later` (about 10 minutes) with the exact commands to run, naming the PR, branch, version and what to do on green, red or dirty. It is stored on the server and survives restarts. Re-arm it on every wake until the end state is confirmed; delete it when done.
- Shell scripts (`merge_when_green.sh`, `release_after2.sh`) are only a convenience on top of these, never the plan.

## At every reply while anything is pending (merge, CI, release)

Never answer from memory. Run these first, then report what they show:

```bash
pgrep -af "merge_when_green|release_after2"          # watchers alive?
gh api repos/aaronified/lexodle/pulls/N --jq '[.merged,.mergeable_state]|@tsv'
gh api repos/aaronified/lexodle/commits/BRANCH/check-runs --jq '.check_runs[]|[.name,.status,.conclusion]|@tsv'
gh api repos/aaronified/lexodle/releases/latest --jq .tag_name
```

- No live watcher, or the clock jumped (a restart) and the work is not done: do the step yourself now (green and unmerged: squash-merge; main green and release asked for: run `release.yml`), then restart a watcher for what is left.
- `mergeable_state` is `dirty`: merge main into the branch, resolve `CHANGELOG.md` (keep both sides), push, restart CI with `gh workflow run ci.yml --ref BRANCH` and `android.yml`.
- When a merge changes main, check the other open PRs for new conflicts.

## Reporting

State only what the checks showed, with the time of the check. Say "done" only when the end state is confirmed (PR merged, release tag exists). If a watcher died, say so and what was done about it.
