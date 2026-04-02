# Brian Scanlan — Claude Code at Scale (Twitter Thread, Mar 17 2026)

Source: [@brian_scanlan on X/Twitter](https://x.com/brian_scanlan), March 17, 2026

---

## Permissions Analyzer Hook

After 5 permission prompts in a session, a hook fires that suggests running a **permissions analyzer**:

1. Scans the last 14 days of session transcripts
2. Extracts every Bash command that was approved
3. Classifies them:
   - **GREEN**: `ls`, `grep`, test runners
   - **YELLOW**: `git`, `mkdir`
   - **RED**: `rm`, `sudo`, `curl`, etc.
4. Writes the safe (GREEN) ones directly to `settings.json`

> Evidence-based, not prescriptive. Also maintains good defaults.

---

## PostToolUse Hook — Tool Miss Detection

A PostToolUse hook watches for real-time tool failures:

- Detects **"command not found"** errors
- Detects **BSD/GNU incompatibilities** (e.g., `grep -P` failing on macOS)
- Fires **once per session**, suggests the fix
- Installs via Homebrew and **updates `CLAUDE.md`** so Claude knows the tool exists in future sessions

---

## Skills Built

### Video Transcript Skill
- Feed a Google Meet recording
- Output: markdown transcript with **inline screenshots** placed at moments where the speaker says "as you can see" or "look at this"

### QA Follow-Up Skill
- Takes QA session documents through a **7-stage pipeline**:
  1. Identify issues
  2. Investigate the codebase
  3. Filter for quality
  4. Create GitHub issues to track
- Result: far easier QA with structured issue tracking

### Claude4Data Platform
- 30+ analytics skills covering:
  - Snowflake queries
  - Gong call analysis
  - Finance metrics
  - Customer health reports
- Used by: sales reps, PMs, and data scientists
- Reportedly more sophisticated than peers at other tech companies

### Incident / Troubleshooting Skills
- Converging toward a **core skill with progressive disclosure** that figures out what to do for specific issues
- Goal: make **all runbooks Claude-followable** within 6 weeks
- Integrates: Snowflake logs, Honeycomb traces, Datadog infrastructure metrics

### Log Investigation Skill
- Well-tuned with excellent evals
- Precise at finding the right logs for incidents and general troubleshooting

### Local Dev Environment Skill
- Setup and troubleshooting
- Necessary as more non-engineers use developer environments

---

## Infrastructure & Operations

### Distribution
- Skills distributed to company Macs via **JAMF**
- Reports on skill creation and usage
- High-quality evals on the most-used skills, reviewed regularly

### CLAUDE.md Maintenance
- Weekly **GitHub Action** job that fact-checks and updates all `CLAUDE.md` files and referenced files
- Goal: continually learn and stay current

### Code Review Agents
- Agents with "manners" — only post **important feedback**, not noise

### LSP Servers
- LSP servers for all main runtimes
- Speeds up code search across the codebase

---

## Key Themes

1. **Hooks as automation triggers** — not just safety guards, but intelligence gathering (permissions) and environment repair (tool misses)
2. **Skills as institutional knowledge** — encode repeatable workflows (QA, transcripts, data queries) so any team member can run them
3. **Evidence-based configuration** — permissions derived from actual usage history, not prescriptive defaults
4. **CLAUDE.md as living documentation** — updated automatically by hooks and scheduled jobs, not just maintained by hand
5. **Platform mindset** — Claude Code treated as a developer platform: marketplace, distribution (JAMF), usage reporting, evals
6. **Progressive disclosure in skills** — complex troubleshooting converges into a single adaptive skill that figures out what's needed

---

## Related Context

Josh Devon (@joshdevonai) responded noting they open sourced an agent harness and policy engine for deterministic controls at the action-layer using policy-as-code in Claude Code and other coding agents.
