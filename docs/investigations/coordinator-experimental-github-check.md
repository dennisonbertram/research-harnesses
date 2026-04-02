# Coordinator-Experimental GitHub Sync Check

**Date:** 2026-03-30

## Summary

The `coordinator-experimental` agent is **mostly pushed** to GitHub at `dennisonbertram/claude-coordinator`, but the local copy in `~/.claude/agents/` has **one unpushed change** compared to the repo version.

## Local File Locations

| Location | Path |
|----------|------|
| Active agent definitions | `/Users/dennisonbertram/.claude/agents/` (12 agent files) |
| Local git repo | `/Users/dennisonbertram/claude-coordinator/` |
| Coordinator settings | `/Users/dennisonbertram/.claude/coordinator-settings.json` (not in repo) |

## GitHub Repo Status

- **Repo:** https://github.com/dennisonbertram/claude-coordinator
- **Remote configured:** Yes (`origin` points to the correct GitHub URL)
- **Branch:** `main`, up to date with `origin/main`
- **Unpushed commits:** None
- **Working tree:** Clean

## File Comparison: `~/.claude/agents/` vs Repo `agents/`

| File | Status |
|------|--------|
| briefer.md | Identical |
| **coordinator-experimental.md** | **DIFFERS** |
| coordinator.md | Identical |
| intent-validator.md | Identical |
| planner.md | Identical |
| reviewer.md | Identical |
| scribe.md | Identical |
| system-tester.md | Identical |
| ui-tester.md | Identical |
| ux-tester.md | Identical |
| worker-experimental.md | Identical |
| worker.md | Identical |

## The Difference: `coordinator-experimental.md`

The local `~/.claude/agents/coordinator-experimental.md` has an **11-line addition** (lines 97-107) not present in the repo version. The added section is:

```markdown
### Fresh Session Setup

If the briefer reports this is a fresh session (`.coord/` does not exist), spawn a **scribe** to ensure `.coord/` is added to `.gitignore` before doing anything else. The scribe should:
1. Read `.gitignore` (if it exists)
2. If `.coord/` is not already listed, append `.coord/` to `.gitignore`
3. If `.gitignore` does not exist, create it with `.coord/` as the first entry

`.coord/` is ephemeral machine state and must never be committed to the repository.

### Session Resumption
```

This instructs the coordinator to auto-manage `.gitignore` for the `.coord/` directory on fresh sessions.

## Other Notes

- `coordinator-settings.json` exists at `~/.claude/coordinator-settings.json` but has no counterpart in the repo. This may be intentional (user-local config).
- The repo has 10 commits on `main`, latest being `9d3658a Merge experimental pure-delegation coordinator architecture`.

## Recommended Actions

1. **Copy the updated `coordinator-experimental.md` into the repo** and commit+push:
   ```bash
   cp ~/.claude/agents/coordinator-experimental.md ~/claude-coordinator/agents/coordinator-experimental.md
   cd ~/claude-coordinator
   git add agents/coordinator-experimental.md
   git commit -m "feat: add fresh session .gitignore setup for .coord/"
   git push origin main
   ```
2. Decide whether `coordinator-settings.json` should also be tracked in the repo (or added to a template).
