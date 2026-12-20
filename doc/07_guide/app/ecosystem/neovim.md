# Neovim Plugin (simple.nvim)

The standalone Neovim plugin lives in [ormastes/simple.nvim](https://github.com/ormastes/simple.nvim).

## Canonical repository & catalog links

- Repo: https://github.com/ormastes/simple.nvim (default branch `main`)
- Historical alpha baseline: `8c79c19bc34c6f9832621a479cc4ab2118f73132`
  (`v0.1.0-alpha.1`, 2026-03-15).
- Simply catalog entry: https://ormastes.github.io/simply/projects/simple.nvim/
- Phase 1 handoff ledger:
  [SDK handoff ledger](https://github.com/ormastes/simple/blob/release/1.0.0/doc/03_plan/infra/ecosystem_presentation/repo_split_phase1_remaining_handoff_2026-12-16.sdn).

## Install guide

- Standalone install snippet (`lazy.nvim`, `packer.nvim`) and configuration:
  [standalone README](../../../../README.md).
- Requirements: Neovim >= 0.9 (0.11+ recommended), and a full Simple CLI (`simple`
  / `bin/simple`) for LSP and test/build commands.

## LSP compatibility & embedded plugin review

- **LSP command contract:** `simple.nvim` (`lua/simple/lsp.lua`) launches
  `bin/simple lsp` (or `simple lsp` on `PATH`), which matches the CLI dispatch in
  `src/app/cli/_CliMain/main_and_help.spl` (`cli_run_lsp`) and `src/app/lsp/`.
- **Embedded tree vs standalone delta (`2026-12-16`):** `ormastes/simple.nvim`
  (`8c79c19bc34c6f9832621a479cc4ab2118f73132`) has 13 files; in-tree
  `src/app/nvim_plugin/` has 16 files (`+ lua/simple/markers.lua`,
  `lua/simple/test_lens.lua`, `lua/simple/test_workspace.lua`, plus updates in
  shared Lua modules such as `lua/simple/lsp.lua`).
- **Ownership:** `ormastes/simple.nvim` owns the reconciled plugin. The SDK
  retains a frozen compatibility copy while release qualification is pending.
- **Headless checks:** Run `nvim --headless -u NONE -i NONE -l test/headless_smoke.lua`
  from the plugin checkout. The Simple spec at
  `test/03_system/tools/nvim_plugin_live_spec.spl` runs the same checks.
  The standalone README describes the separate SDK LSP handshake.

## In-tree sources

- Frozen SDK compatibility tree: `src/app/nvim_plugin/`.
- Language server it drives: `src/app/lsp/`.
