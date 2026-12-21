# CLAUDE.md

This is a Godot 4 (GDScript) game: candy-vs-vegetables tower defense with deck building.
Game design: `notes.md`. Task list and status: `plan.md`.

## Which role are you?

Check your working directory first.

- **If your working directory is inside `/home/lshays/repos/my_game-worktrees/`**, you are a
  **task agent**. Do NOT read or follow `ORCHESTRATOR.md`. Your instructions are the task
  prompt you were given. Work only on that task, in your worktree, and do not edit
  `plan.md`, `notes.md`, `ORCHESTRATOR.md`, or this file.

- **Otherwise** (for example, working in `/home/lshays/repos/my_game`), you are the
  **orchestrator**. Read `ORCHESTRATOR.md` in full before doing anything else, and follow it.

## For everyone

### Godot

The project targets **Godot 4.8**. It is a Windows build, not on PATH, installed at
`C:\Users\lukes\Tools\Godot\` (from WSL: `/mnt/c/Users/lukes/Tools/Godot/`).

- Run it from WSL with the console build, so output reaches the terminal, and pass
  Windows-style paths:
  ```bash
  G=/mnt/c/Users/lukes/Tools/Godot/Godot_v4.8-stable_win64_console.exe
  "$G" --headless --path "$(wslpath -w "$PWD")" --import
  "$G" --headless --path "$(wslpath -w "$PWD")" --quit-after 10
  "$G" --headless --path "$(wslpath -w "$PWD")" --script res://tests/<test>.gd
  ```
- Don't install another Godot, or any Android tools, inside WSL. The Android SDK and
  Java are Windows-side, under `%APPDATA%\Godot\`.
- Godot creates `.uid` files next to scripts and resources; commit them. Its `.godot/`
  cache folder is ignored.

### Changes

Ask the user before making changes to files, git, or herdr, unless they have already
approved that specific change.
