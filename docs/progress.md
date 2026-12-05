# Progress log

## M0 — project setup (done)
- Godot 4.7.2 stable installed; Forward+ verified rendering headless (Xvfb + Mesa llvmpipe Vulkan).
- Project skeleton, folder structure, `CLAUDE.md`, `docs/design.md`.
- Autoloads: `Settings` (config, input map, remapping backend), `Game` (state, flags, inventory, save, tool-mode dispatch).
- `tools/smoke.sh` loads every scene under the real renderer and fails on any error/warning line. `tools/import.sh` imports assets.
- Verified: smoke test passes (and fails when an error is injected).
