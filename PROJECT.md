# PROJECT.md | royaume-game

Medieval town management simulation game (codename: royaume). This repo holds the Godot 4 game only. Design docs, research, backlog and session state live in `royaume-hub`: https://github.com/JoaquinLuisGuevarra96/royaume-hub

Process rules (`AGENTS.md`, `roles/`, `scripts/`) are authoritative only in `royaume-hub`; in this repo use `../royaume-hub/roles/` and `../royaume-hub/scripts/`. Task tracker: file tickets in `royaume-hub` only (no GitHub Issues).

## Commands
Set `GODOT` to your Godot 4.8 console binary (for example `export GODOT="C:/Program Files/Godot/Godot_v4.8-stable_win64_console.exe"`), or set it to `godot` if that is on PATH. Then run:
- Open project: open `game/project.godot` in the Godot 4 editor.
- Run scene (headless): `"$GODOT" --headless --path game res://scenes/main.tscn`
- Import project (headless): `"$GODOT" --headless --path game --import`
- Smoke test: `"$GODOT" --headless --path game --script res://tests/smoke.gd`
- Performance benchmark: `"$GODOT" --headless --path game --script res://tests/perf.gd`
- Version check: `"$GODOT" --version`

## Versioning
- This project follows Semantic Versioning (https://semver.org/): MAJOR.MINOR.PATCH.
- Version is stored in the VERSION file at the repository root.
- Releases and changelog are managed by release-please (release-please-config.json + .release-please-manifest.json).
- Commit messages use Conventional Commits (feat, fix, chore, docs, ...); the commit type drives the semver bump:
  - feat  -> MINOR bump
  - fix   -> PATCH bump
  - feat! / BREAKING CHANGE -> MAJOR bump
- Branch names follow <type>/<theme-slug> (for example feat/town-economy), matching the dominant commit type.
- Tagging and deploying are not authorized by a session plan; they happen through the release-please release PR.

## Version File
- VERSION (repository root). Managed by release-please (release-type: simple).

## ID Formats
- Tasks: T-### (monotonic, never reused; the task board is file tickets in royaume-hub)
- Decisions: D-###
- Acceptance criteria: AC-# (scoped to its contract)
- Findings: F-###

## Domain Invariants
- Setting: generic medieval Europe, High Middle Ages (about 1000 to 1300), optional post-Black Death late-game.
- Systems must match or try to match real medieval data (see royaume-hub `docs/REQUIREMENTS.md` §3, `research/historical.md`).
- Engine: Godot 4, GDScript for v1.

## Authorized Files
- Game: game/**
- Project files: README.md, PROJECT.md, AGENTS.md, .github/
