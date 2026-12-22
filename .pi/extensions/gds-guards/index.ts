// GDStudio guards for the pi harness, ported from the kit's Claude Code hook
// dispatcher (<workspace>/repos/gdstudio/.claude/hooks/). The kit's rules are
// unchanged (kit docs/studio/hooks.md#what-it-refuses); only the mechanism
// differs: pi's tool_call event instead of Claude Code's PreToolUse hooks.
//
// Ported guards:
//   - comments: nothing posted as a comment or review under the maintainer's account
//   - commits:  no commits or pushes on the default branch, no force-push, no git stash
//   - tools:    Godot and Blender only through the kit's pinned tools (gds tool path / gds godot / gds quiet)
//   - disk:     no new subagent launches under the disk guard's hard limit (10 GB free)
//
// Deliberately NOT ported (see docs/studio/pi-integration.md): shell-segment
// tracking across cd chains, secret printing, lesson-file checks, worktree
// sweeps, hold mechanics. Those remain enforced by the kit's own checks and CI.

import { execSync } from "node:child_process";
import type { ExtensionAPI } from "@earendil-works/pi-coding-agent";
import { isToolCallEventType } from "@earendil-works/pi-coding-agent";

const NO_COMMENTS =
  "Nothing is posted as a comment or review under the maintainer's GitHub account (the maintainer's decision of " +
  "2026-10-12, kit docs/studio/hooks.md#comments). Run the command without the text and put the text in your " +
  "scratch folder and your report, for the maintainer to post; a capture goes on a pull request or a new issue " +
  "with --attach.";

const PINNED =
  "Run Godot and Blender through the kit's pinned tools only (kit AGENTS.md): `gds tool path godot|blender`, " +
  "`gds godot -- ...` or `gds quiet -- ...`. A Steam or system copy is never used by the tooling.";

const HARD_LIMIT_GB = 10;
let diskCheckedAt = 0;
let diskFreeGb = Number.POSITIVE_INFINITY;

function freeGb(): number {
  const now = Date.now();
  if (now - diskCheckedAt > 60_000) {
    try {
      const out = execSync(
        'powershell -NoProfile -Command "[math]::Round((Get-PSDrive C).Free / 1GB)"',
        { timeout: 15_000, encoding: "utf8" },
      );
      diskFreeGb = Number(out.trim());
    } catch {
      return Number.POSITIVE_INFINITY; // cannot check: allow
    }
    diskCheckedAt = now;
  }
  return diskFreeGb;
}

function currentBranch(cwd: string): string | null {
  try {
    return execSync("git rev-parse --abbrev-ref HEAD", {
      cwd,
      timeout: 10_000,
      encoding: "utf8",
      stdio: ["ignore", "pipe", "ignore"],
    }).trim();
  } catch {
    return null;
  }
}

// crude shell splitting: enough for the guards below, which only look at one
// program per command and its flags
function segments(command: string): string[] {
  return command
    .split(/&&|\|\||;|\n/)
    .map((s) => s.trim())
    .filter(Boolean);
}

function gitWords(segment: string): string[] | null {
  const m = segment.match(/(?:^|\s)git\s+(.*)$/);
  if (!m) return null;
  // the program after optional `git -C <path>` / flags up to the subcommand
  return ["git", ...m[1].split(/\s+/)];
}

function subcommand(words: string[]): string | null {
  for (const w of words.slice(1)) {
    if (w.startsWith("-")) {
      if (w === "-C") return null; // handled below only for branch checks
      continue;
    }
    return w;
  }
  return null;
}

function hasForce(words: string[]): boolean {
  return words.some((w) => w === "-f" || w === "--force" || w === "--force-with-lease");
}

export default function (pi: ExtensionAPI) {
  pi.on("tool_call", async (event) => {
    if (!isToolCallEventType("bash", event)) {
      // disk guard for new agent launches
      if (event.toolName === "subagent") {
        const free = freeGb();
        if (free < HARD_LIMIT_GB) {
          return {
            block: true,
            reason:
              `Disk hard limit: C: has ${free.toFixed(1)} GB free (limit ${HARD_LIMIT_GB} GB). ` +
              "No new task agent or worktree starts until space is back (kit docs/studio/workspace.md#disk).",
          };
        }
      }
      return;
    }

    const command: string = event.input.command ?? "";
    const cwd: string = event.input.cwd ?? process.cwd();

    for (const seg of segments(command)) {
      // --- comments guard ---
      if (/(?:^|\s)gh\s/.test(seg)) {
        if (/\bgh\s+(issue|pr|discussion)\s+comment\b|\bgh\s+pr\s+review\b/.test(seg)) {
          return { block: true, reason: NO_COMMENTS };
        }
        if (/\bgh\s/.test(seg) && /--comment\b|\B-c\s/.test(seg) && /\b(gh)\s+(issue|pr|release)\b/.test(seg)) {
          return { block: true, reason: NO_COMMENTS };
        }
        if (
          /\bgh\s+api\b/.test(seg) &&
          /\b(addComment|addDiscussionComment|addPullRequestReview\w*|dismissPullRequestReview|submitPullRequestReview|updateDiscussionComment|updateIssueComment|updatePullRequestReview\w*)\b/.test(
            seg,
          )
        ) {
          return { block: true, reason: NO_COMMENTS };
        }
      }

      const words = gitWords(seg);
      if (!words) continue;
      const cmd = subcommand(words);

      // --- stash guard (kit settings deny list) ---
      if (cmd === "stash") {
        return { block: true, reason: "`git stash` is denied on GDStudio repositories (kit .claude/settings.json)." };
      }

      // --- commits and pushes guard ---
      if (cmd === "push" && hasForce(words)) {
        return { block: true, reason: "Never force-push (kit AGENTS.md): after a conflict, merge origin/main and push a normal commit." };
      }
      if (cmd === "commit" || cmd === "push") {
        // find the target folder: git -C <path> if present
        let target = cwd;
        const cIdx = words.indexOf("-C");
        if (cIdx !== -1 && words[cIdx + 1]) target = words[cIdx + 1];
        const branch = currentBranch(target);
        if (branch === "main" || branch === "master") {
          return {
            block: true,
            reason:
              `git ${cmd} on the default branch (${branch}) is refused: work happens on branches, one pull request ` +
              "per change (kit AGENTS.md). Use `gds issue start` for a worktree, or check out your branch.",
          };
        }
      }

      // --- pinned tools guard ---
      if (/\bblender(-\d[\d.]*)?(-windows-x64)?[\\/]blender\.exe\b|\bGodot_v[\d.]+[^\s"']*\.exe\b|steam games[\\/][^\s"']*blender/i.test(seg)) {
        if (!/\bgds\s+(tool|godot|quiet|workspace|issue|new|capture|template|check)\b/.test(seg)) {
          return { block: true, reason: PINNED };
        }
      }
    }
  });
}
