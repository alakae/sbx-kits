# base-rules

A mixin kit that installs base behavioral rules into any Claude Code workspace.

The rules are delivered at sandbox creation via the `agent-context@2`
capability with `delivery: inline` and inline `content:`, which writes the body
directly into `~/.claude/CLAUDE.md` (`sbx` >= 0.55.0). The rules are in the
model's prompt, nothing lands in the workspace, and there's no `.gitignore` or
startup-race to think about.

The rule text itself talks to Claude Code specifically (it references the
`AskUserQuestion` tool by name), so it's written for Claude Code even though
v3 would deliver the same content to any other agent this mixin is composed
onto.

Composition note: `agent-context@1` and `@2` cannot be composed, so every kit
in this repo is on @2 and they all stack.

## Rules included

- **interaction** — Clarifying questions threshold (ask when confidence < 98%), no-emoji policy for generated content, and prohibition on pre-approving tools in config files.
- **network-policy** — On a blocked network request, show the `--sandbox`-scoped allow command and ask the user to approve or deny; stop the task on denial instead of working around it.
- **stuck-escalation** — When stuck after genuine investigation, compose a structured deep-research prompt for the human rather than retrying blindly.
- **dependency-constraints** — Python dependency constraints get a plain lower bound only (no upper bounds, caret, tilde or `~=`); exclude specific broken versions with `!=`.

## Usage

```bash
sbx run docker.io/sbx/claude:2.1.335 --kit "git+https://github.com/alakae/sbx-kits.git#dir=base-rules" ~/project
```

Stack with other kits:

```bash
sbx run docker.io/sbx/claude:2.1.335 \
    --kit "git+https://github.com/alakae/sbx-kits.git#dir=base-rules" \
    --kit "git+https://github.com/alakae/sbx-kits.git#dir=base-skills" \
    ~/project
```
