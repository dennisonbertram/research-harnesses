# Contract-Driven Regression Specs

## Thesis

As teams move from manual coding toward agent-assisted and agent-executed changes, test coverage alone is not enough. We need a second layer: explicit behavioral contracts for features and subsystems.

The core idea is simple:

- specs define what must remain true
- regression tests prove those behaviors still hold
- an audit layer checks that every important feature has both

This is not just a QA improvement. It is a scale feature for any agentic software system.

## The Problem

When a codebase evolves through many small automated edits, drift becomes the default failure mode.

The dangerous regressions are often not crashes or obvious red tests. They are subtler:

- copy changes that shift product semantics
- refactors that preserve implementation shape but alter user-facing behavior
- component edits that remove edge-case handling
- backend changes that preserve happy-path tests while weakening lifecycle guarantees
- UI rewrites that keep snapshots green while changing what the product means

Traditional regression suites catch some of this, but they are usually organized by file, layer, or implementation detail. They often do not answer the more important question:

"What are the behaviors this system is not allowed to mutate over time?"

That missing layer matters more as automation increases.

## The Pattern

A contract-driven regression system adds a durable behavioral layer on top of the normal test pyramid.

For each critical feature or subsystem, define:

1. A feature contract.
2. A list of invariants.
3. The mapped regression tests that enforce those invariants.
4. A machine-checkable registry that makes missing coverage obvious.

In practice, this usually means:

- a `docs/specs/` or `contracts/` folder
- one markdown spec per important feature
- a registry file that maps features to tests
- a CI or local audit command that validates the mapping

## Why This Matters For Agents

Agents are good at local optimization. They are much weaker at preserving unstated product intent across many edits.

If the intended behavior only exists in a human head, agents cannot reliably preserve it.

If the intended behavior exists only implicitly in code, agents will preserve it only accidentally.

If the intended behavior is written down as a contract and tied to executable checks, agents can work against it.

That changes the operating model from:

- "make the code pass"

to:

- "preserve the product contract while changing the implementation"

This is a much better shape for scaling automation.

## The Three Layers

### 1. Behavioral Specs

These are short docs that describe the purpose and invariants of a feature.

Good specs are not implementation walkthroughs. They should answer:

- What is this feature for?
- What must remain true even after refactors?
- What failures are unacceptable?
- What user or system guarantees does this feature provide?

A good feature contract is small, readable, and stable.

### 2. Regression Mapping

Each feature spec should map to concrete regression coverage.

That coverage may include:

- unit tests for local rules
- integration tests for subsystem contracts
- E2E tests for user-visible behavior
- manual checks for hard-to-automate behaviors

The important point is not that every feature gets every layer. The important point is that every critical feature has explicit traceability.

### 3. Auditability

The final step is mechanical verification.

A registry file should answer:

- which features are covered
- where their specs live
- which tests enforce them
- which areas are critical or high risk

An audit command should fail if:

- a spec is missing
- a mapped test file is missing
- a feature has no regression coverage
- the registry contains invalid structure

This makes coverage drift visible before product drift becomes institutionalized.

## What This Looks Like In A Repo

A minimal version can look like this:

```text
/docs/specs/
  INDEX.md
  auth-onboarding.md
  workflow-builder-core.md
  execution-engine.md
  feature-registry.json
/scripts/test/
  spec-audit.mjs
/test/
  ...existing test suites...
```

Example registry shape:

```json
{
  "version": 1,
  "features": [
    {
      "id": "workflow-builder-core",
      "title": "Workflow builder core interactions",
      "riskTier": "critical",
      "specFile": "docs/specs/workflow-builder-core.md",
      "invariants": [
        "Users can create, connect, edit, and run a workflow from the builder.",
        "Invalid graph states are blocked before execution."
      ],
      "coverage": [
        { "layer": "unit", "path": "test/unit/components/workflow-builder.spec.tsx" },
        { "layer": "e2e", "path": "test/e2e/ui-workflow-builder-core.spec.ts" }
      ]
    }
  ]
}
```

## Design Principles

### Prefer Behavior Over Implementation

Specs should describe externally meaningful guarantees, not transient code structure.

Bad:

- "Uses reducer X to update state"

Better:

- "Editing a connected node updates only the intended configuration and does not corrupt the graph"

### Keep Specs Short

A contract is not a full PRD. If it is too long, it will rot.

The best contracts are compact enough to be read before an edit and stable enough to survive many refactors.

### Tie Contract Changes To Code Changes

If a product decision intentionally changes behavior, the contract should change in the same commit as the code and the test updates.

That keeps intent, implementation, and verification aligned.

### Make Risk Explicit

Not every feature needs the same rigor.

Useful tiers:

- `critical`: business-critical or safety-critical behavior
- `high`: important user-facing behavior with known drift risk
- `normal`: standard features with straightforward impact

This lets teams phase in the system without boiling the ocean.

## Where This Fits In The Harness

Contract-driven regression belongs in the harness, not just in the test folder.

It is part of the environment that shapes agent behavior:

- docs make product intent legible
- tests provide executable truth
- registry metadata makes coverage machine-readable
- audit tooling turns omission into a visible failure

This is exactly the kind of scaffolding that lets agentic systems scale.

Without it, agents optimize for what is easy to see.
With it, agents can optimize while preserving what must not change.

## Operational Workflow

A healthy workflow looks like this:

1. Engineer or agent changes a feature.
2. The feature contract is read before editing.
3. Tests are updated or added using the contract as the source of truth.
4. The registry remains in sync.
5. Audit passes.
6. Regression suite runs.

That produces a much stronger development loop than "modify code and hope the old tests were enough."

## Adoption Path

Teams do not need to spec everything up front.

A practical rollout looks like:

1. Start with the 3-5 most fragile or business-critical features.
2. Write one contract per feature.
3. Map existing tests before adding new infrastructure-heavy coverage.
4. Add a lightweight audit script.
5. Make spec updates required for intentional behavior changes.
6. Expand coverage gradually as drift risks become visible.

This works especially well in mature codebases because it captures existing truth instead of demanding a greenfield rewrite.

## Failure Modes To Avoid

### Spec Theater

If contracts become vague aspirations with no linked tests, the system turns into documentation theater.

### Over-Specification

If every tiny UI detail becomes a contract invariant, teams will stop trusting the system.

### Detached Tests

If tests exist but are not mapped to a contract, there is no durable answer to what behavior they protect.

### Registry Rot

If the registry is not audited mechanically, it will drift and stop being useful.

## Why This Is A Scale Feature

At small scale, a senior engineer can keep the product contract in their head.

At larger scale, across many contributors and many automated edits, that stops working.

Contract-driven regression turns product intent into a repository artifact that can be:

- reviewed
- versioned
- audited
- consumed by humans
- consumed by agents
- enforced in CI

That is why this is a scale feature, not just a documentation preference.

It creates a shared behavioral memory for the codebase.

## Strong Claim

As agentic development matures, high-performing teams will likely converge on three parallel representations of truth:

- code for implementation truth
- tests for executable truth
- contracts for behavioral truth

The missing piece in many current systems is the third one.

Without behavioral truth, automation accelerates drift.
With behavioral truth, automation can scale while preserving intent.

## Bottom Line

If you want agents to make safe, repeated, high-leverage changes over time, you need more than a test suite.

You need a contract layer that says what the system is supposed to keep meaning.

That layer should be small, explicit, versioned, and tied directly to regression coverage.

In other words:

- write down the invariant
- map it to tests
- audit the mapping
- treat behavior drift as a first-class failure mode

That is contract-driven regression, and it is a foundational harness pattern for agentic software at scale.
