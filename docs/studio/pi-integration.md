# Running GDStudio on the pi harness

The kit's studio integrations (agent roster, hook guards, MCP servers, the disk status-line mod) were built for the
kit's origin harness. This game is driven by the [pi](https://pi.dev) harness, so this repository carries
pi-compatible equivalents under `.pi/`. Every origin-harness file (`.claude/`, `.agents/`) is left untouched, so the
kit's own workflow keeps working on either harness.

## The mapping

| Origin-harness integration | Where it lives | Pi counterpart |
| --- | --- | --- |
| `.claude/agents/*.md` (roster) | kit `gds sync` | `.pi/agents/*.md`, discovered by pi-subagents at project scope |
| `.claude/hooks/` + dispatcher guards | kit `.claude/hooks/guards/` | `.pi/extensions/gds-guards/index.ts`, on pi's `tool_call` event |
| `SubagentStart`/`SubagentStop` hooks | kit dispatcher | pi-subagents lifecycle (async runs, missions, receipts) |
| MCP servers (`claude mcp add`) | kit `[mcp]` in `tools.toml` | `~/.pi/agent/mcp.json` (user level) |
| `gdstudio-disk` status-line mod | kit `mods/` | the guard extension's disk check; no status line |
| Tether mod (agents pane) | `Ryubara/tether` | pi-subagents inspector and mission views |

## The roster

`.pi/agents/` holds pi-format ports of the five roster agents: `godot-engineer`, `blender-artist`,
`backend-engineer`, `level-designer` and `reviewer`. Each port keeps the kit's rules verbatim (issue flow, worktrees,
proof, learning, pull request rules) and changes only the harness mechanics:

- frontmatter is pi-subagents format (`thinking` instead of `model`/`effort`; agents inherit the parent's model);
- The origin harness's tools become pi tools: `WebSearch`/`WebFetch` are the Exa and DuckDuckGo MCP tools, file tools are
  `read`, `grep`, `find`, `ls`;
- hook-enforcement wording names the pi guard extension;
- a port note at the top of each page names its kit source.

When the kit changes a roster page, the port is refreshed from it the same way (the body is the kit's text; only the
frontmatter and the harness sentences differ).

## The guards

`.pi/extensions/gds-guards/` ports the critical guards from the kit's origin-harness dispatcher to pi's `tool_call`
event, refusing with the kit's own reasons:

- **comments** — nothing posted as a comment or review under the maintainer's account (`gh issue comment`,
  `gh pr comment`, `gh pr review`, comment-carrying `gh api` mutations);
- **commits** — no `git commit` or `git push` while the target folder is on `main`/`master`, no force-push, no
  `git stash`;
- **pinned tools** — Godot and Blender binaries run only through the kit (`gds tool path`, `gds godot`, `gds quiet`);
  a Steam or system copy is refused;
- **disk** — no new subagent launch under the hard limit (10 GB free on the workspace drive), the same rule the kit's
  guard applies to agents and worktrees.

Deliberately not ported, because the kit's own checks and CI enforce them or the mechanics have no pi equivalent yet:
shell-segment tracking across `cd` chains, secret printing, lesson-file shape checks, worktree sweeps (run
`gds worktree sweep` by hand or from the kit's own hooks), and the hold workflow. The guards are best-effort by
design: they read one program per command line, so a determined workaround is possible; the kit's rules stay the
authority, and CI checks the results.

## MCP servers

The kit registers the Godot and Blender MCP servers per checkout for its origin harness. On pi they live in the user-level
`~/.pi/agent/mcp.json`:

- `godot` — `uvx godot-editor-mcp==2026.10.20.1` (the version pinned in the kit's `tools.toml`);
- `blender` — `uv run --directory <workspace>/tools/blender-mcp-server-1.0.3 blender-mcp`, talking to the pinned
  Blender's installed MCP add-on.

The Godot editor and the pinned Blender must be open with their add-ons for the live-editor servers to connect;
headless scripts (`gds godot`, `gds tool path blender -b -P script.py`) need neither.

## What stays the same

Everything that is not harness mechanics: the workspace layout, pinned tools and `gds` commands, the issue-driven
flow (`gds issue start`, one issue one branch one worktree one pull request), the commit and pull request
conventions, the proof rules (captures the agent looks at itself), the learning loop, and the maintainer decisions.
