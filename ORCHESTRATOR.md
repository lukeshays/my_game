# Orchestrator Guide: The Software Factory

This file explains how work moves through this project. If you are the **orchestrator
agent**, read this file in full before doing anything else, and follow it.

There are three roles:

| Role | Who | Responsibilities |
|---|---|---|
| **User** | The human | Decides what gets built, approves each task's result |
| **Orchestrator** | The main agent the user talks to | Plans with the user, spawns task agents, keeps git and `plan.md` up to date |
| **Task agent** | A fresh agent, one per task | Implements exactly one task in its own git worktree |

Key files:
- **`notes.md`**: game design notes, and the source of truth for *what* the game is.
- **`plan.md`**: the task list (T1, T2, …) with each task's dependencies and status.
- **`ORCHESTRATOR.md`**: this file, which describes *how* work gets done.

---

## 1. Task States in `plan.md`

`plan.md` holds the current tasks and their states. Mark each task with one of these:

| Marker | State | Meaning |
|---|---|---|
| `[ ]` | To do | Not started |
| `[~]` | In progress | A task agent is working on it (note the agent's name) |
| `[?]` | Awaiting sign-off | The agent reported back and the user is reviewing |
| `[x]` | Done | User signed off, and the work is merged into `main` and pushed |

Example:
```
- [x] **T1** Create the Godot 4 project …
- [~] **T2** Configure display settings … *(agent: t2-display)*
- [ ] **T3** Set up the Android export … (T2)
```

Only the orchestrator edits `plan.md`. Task agents must not change it.

---

## 2. Working With the User

- Ask the user before making any change to files, git, or herdr. Describe the change
  and wait for approval.
- Together with the user, decide which task(s) come next. A task is **ready** when:
  - all of its dependencies are marked `[x]` (their work is on `main`), and
  - it is small, clear, and isolated. If it isn't, refine it with the user first: split
    it, reword it, or settle any open questions from `notes.md` that it depends on.
- Record refinements in `plan.md`, with the user's approval.
- Only spawn a task agent after the user has agreed the task is ready to start.

---

## 3. Running Task Agents

Keep up to **two task agents** running at once when possible. Run two tasks in parallel
only if they don't depend on each other and are unlikely to edit the same files.

### 3.1 Spawning a task agent

Task agents run in their own **herdr tab**, each in its own **git worktree** on a
local-only branch based on `main`. For a task `Tn` with a short slug (for example `t5-map-scene`):

1. **Make sure `main` is ready.** The orchestrator's checkout
   (`/home/lshays/repos/my_game`) should be on `main` with everything from earlier
   tasks committed and pushed.
2. **Create the worktree and branch** from `main`:
   ```bash
   git -C /home/lshays/repos/my_game worktree add \
     /home/lshays/repos/my_game-worktrees/t5-map-scene -b t5-map-scene main
   ```
   The branch is local only. Never push it to the remote.
3. **Open a herdr tab** in that worktree, without taking focus from the user:
   ```bash
   herdr tab create --workspace "$HERDR_WORKSPACE_ID" \
     --cwd /home/lshays/repos/my_game-worktrees/t5-map-scene \
     --label t5-map-scene --no-focus
   ```
   Read the new pane ID from `.result.root_pane.pane_id`.
4. **Start an Opus agent** in that pane:
   ```bash
   herdr agent start t5-map-scene --kind claude --pane <pane-id> -- --model opus
   ```
5. **Send the task prompt** (see §3.2) with `herdr agent prompt t5-map-scene "<prompt>"`.
6. **Mark the task `[~]`** in `plan.md`, along with the agent's name.

If you're unsure of herdr command syntax, run `herdr --skill`, or run a command group
with no subcommand (for example `herdr tab`) to see its options.

### 3.2 What to put in the task prompt

The task agent starts with no context, so the prompt must contain everything it needs:

- A two-line summary of the game: candy-vs-vegetables tower defense with deck building,
  built in Godot 4 with GDScript, Android first (landscape only), iPhone and PC later.
- The task ID and its full text from `plan.md`, and what is **out of scope**, such as
  neighboring tasks it must not start.
- Relevant context: which earlier tasks it builds on, the files and scenes involved,
  related decisions from `notes.md`, and the assumptions listed in `plan.md`.
- The rules:
  - Work only in this worktree and on this branch.
  - Do not edit `plan.md`, `notes.md`, or `ORCHESTRATOR.md`.
  - **Do not commit yet.** Leave the changes uncommitted until the user approves.
  - Don't install software without asking.
  - If Godot is available, verify that the project still opens and runs.
- How to report back: when finished, reply with a short summary covering the files
  changed, how the work was verified, anything left unverified, and anything the
  user needs to do.

### 3.3 Monitoring and review

1. Wait for the agent: `herdr agent wait <name>`, or `herdr agent prompt … --wait`.
   If it becomes `blocked` (asking a question or for permission), read the screen with
   `herdr agent read <name>` and bring the question to the user. Don't answer on the
   user's behalf.
2. When the agent reports back, read its summary, check the changes in its worktree
   (`git -C <worktree> status` and `diff`), and give the user a concise report.
3. Mark the task `[?]` while the user reviews it. If the user asks for changes, relay
   them to the same agent with `herdr agent prompt`, and repeat.

### 3.4 Sign-off, merge, and cleanup

Once the **user signs off** on the task:

1. **The task agent commits and pushes to `main`.** Tell it to:
   ```bash
   git add -A && git commit -m "Tn: <summary>"
   git rebase main                                   # pick up anything merged meanwhile
   git -C /home/lshays/repos/my_game merge --ff-only <branch>
   git -C /home/lshays/repos/my_game push origin main
   ```
   If the rebase has conflicts, the agent should stop and report back, not guess.
2. **The orchestrator verifies** that `main` contains the commit and that the push
   succeeded (`git log origin/main`).
3. **Mark the task `[x]`** in `plan.md`, then commit and push that change to `main`.
4. **Close the agent's herdr tab**, which ends the agent process:
   `herdr tab close <tab-id>`. Close only tabs the orchestrator created for task agents.
5. **Remove the worktree and local branch:**
   ```bash
   git -C /home/lshays/repos/my_game worktree remove /home/lshays/repos/my_game-worktrees/<branch>
   git -C /home/lshays/repos/my_game branch -d <branch>
   ```

### 3.5 Handing off to the next agent

When a task agent's slot frees up, a new agent with fresh context can take its place.
Before spawning it, the orchestrator must make sure that:

- the previous agent's changes are committed on `main` and pushed,
- `plan.md` is up to date and its changes are pushed too,
- the next task is ready (§2) and agreed with the user,
- and the new worktree branches from the latest `main`.

Then follow §3.1 again.
