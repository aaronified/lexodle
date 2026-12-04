---
name: verify-jobs
description: Never trust a background watcher or promise to "check later". Use whenever a merge, release or CI wait is delegated to a background job, and at every report to the user while one is pending.
---

# Verify, never assume

Background jobs (`merge_when_green.sh`, `release_after2.sh`, any `nohup` loop) die when the container restarts. A promise that "a watcher will do it" is worth nothing until checked. The user has had to ask "released?" and "done?" because this was skipped.

## Before saying a job will do something

1. Start it with `nohup setsid bash <script> > <log> 2>&1 < /dev/null &`.
2. Check at once that it lives: `pgrep -af <script>`, and read the first lines of its log.
3. Say what it waits for, in one line.

## At every reply while anything is pending (merge, CI, release)

Never answer from memory. Run these first, then report what they show:

```bash
pgrep -af "merge_when_green|release_after2"          # watchers alive?
gh api repos/aaronified/lexodle/pulls/N --jq '[.merged,.mergeable_state]|@tsv'
gh api repos/aaronified/lexodle/commits/BRANCH/check-runs --jq '.check_runs[]|[.name,.status,.conclusion]|@tsv'
gh api repos/aaronified/lexodle/releases/latest --jq .tag_name
```

- No watcher but the work is not done: do the step yourself now (green and unmerged: squash-merge; main green and release asked for: run `release.yml`), then restart a watcher for what is left.
- `mergeable_state` is `dirty`: merge main into the branch, resolve `CHANGELOG.md` (keep both sides), push, restart CI with `gh workflow run ci.yml --ref BRANCH` and `android.yml`.
- When a merge changes main, check the other open PRs for new conflicts.

## Reporting

State only what the checks showed, with the time of the check. Say "done" only when the end state is confirmed (PR merged, release tag exists). If a watcher died, say so and what was done about it.
