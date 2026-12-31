# Changelog

## [Latest] - Neovim 0.13-dev adoption

### Proofreading
- Automatically detect British English (`en_gb`) or French (`fr`) in prose buffers (`core/spell-lang-detect.lua`) from explicit YAML/Typst/LaTeX declarations or stopword, elision, and diacritic scoring, setting `spelllang` and `spellfile` buffer-locally. `<leader>Yse` and `<leader>Ysf` now apply sticky buffer-local overrides; `:SpellLangDetect` re-runs detection.
- Backfill deferred `FiletypeKeymaps` autocmds in `lua/keymaps-plugins.lua` for buffers already loaded at startup so opening `.typ` or `.tex` files directly from the command line binds `<localleader>t*` and `<localleader>l*` immediately, and clean up `typst compile` job stderr handling.
- Use `z=` for Harper corrections inside a grammar hint and native spelling suggestions elsewhere.
- Navigate spelling mistakes and Harper hints together with `]s` and `[s` in Typst, Markdown, plain text, TeX, Quarto, R Markdown and AsciiDoc.
- Run Tinymist lint checks on save and format on demand with `<Space>Lf`. Keep the active document in focus so semantic highlighting does not clear lint warnings.
- Support optional local British English grammar hints with `:MasonInstall harper-ls`. Neovim retains spelling and both personal dictionaries.

### Julia REPL
- `<C-i>` now sends the current line or the lines in the active Visual selection and advances the cursor. This replaces Visual `<C-s>`, which could send the previous selection. Normal `<C-s>` still saves and `<C-c>` still sends a code block.

### Hidden characters
- Show spaces (`·`), tabs (`→`), non-breaking spaces (`␣`) and line ends (`↵`) in faint colours blended from each colourscheme's text and background, so the marks follow light and dark themes. Dashboards, trees, terminals, help and floats stay clean. Toggle with `<leader>Yl`; `core/whitespace.lua` owns the characters and colours.

### Quarto
- Enable Julia LSP inside ` ```{julia} ` chunks via otter.nvim: install the julia treesitter parser (required for injection), prefer a nearby `julia/Project.toml` for Quarto `--project=../julia` layouts, and cover the path with `scripts/test-quarto-julia-lsp.lua`.
- Add `<leader>Qk` to kill stale Quarto Julia notebook runners and `quarto preview` jobs (common cause of preview exit code 1), without touching interactive REPLs or other Julia sessions. Close the quarto-nvim preview buffer first, then retry `<leader>Qp`.

### Treesitter
- Migrate `nvim-treesitter` to the Neovim 0.12+ main API (`require("nvim-treesitter").install` / `setup`). The old `nvim-treesitter.configs` ensure_installed path was a no-op after the rewrite, so parsers such as `julia` were never installed and Quarto otter activation found no chunks. Textobject mappings from the old configs API are no longer registered here (use `nvim-treesitter-textobjects` if needed).

### Obsidian image paste
- Add two blank lines after `<leader>Op` only when the plugin inserts an image. Leave the buffer unchanged for empty clipboards or cancelled pastes, and show command errors instead of hiding them behind a fallback attempt.

### Typst / tinymist
- Use a single system `tinymist` for LSP, CLI, and typst-preview via `core.platform.tinymist()` (Homebrew absolute path on macOS, pacman/`exepath` on Linux; Mason paths rejected). Mason never installs or enables tinymist; typst-preview is pinned through `tinymist_for_preview()` so it cannot download a second copy.

### Shared themes (experimental)
- Read a shared light/dark theme selection for Neovim and refresh running instances. Coordinate with Ghostty and the current Rex pane through the parent dotfiles theme switcher; retain local defaults when no valid selection exists.

### Rex themes
- Generate 41 native colourschemes (`rex-<id>`) from Rex's built-in themes with `config/theme/rex-to-nvim.py`; the shared engine `core/rex-colorscheme.lua` maps each palette onto editor, syntax, Treesitter, diagnostic and diff groups, with comment contrast of at least about 3:1 on every theme.
- Follow the theme of the current Rex pane by querying the terminal's colours (OSC 4, 10 and 11) and matching them to a generated scheme. Active by default on macOS inside Rex (`REX_BLOCK` or `REX_SESSION`), and inert on Linux/Omarchy; disable with `vim.g.rex_follow = false`; `:RexFollow` reports the match.
- Label `rex-*` schemes as dark or light in the theme picker. Add `scripts/test-rex-themes.lua`.

### LaTeX
- Use `<localleader>lb` for a single latexmk build; retain `<localleader>ll` for continuous compilation.

### Julia documentation
- Route `K` through LSP hover before attachment as well, avoiding julia-vim’s shell lookup and its parse errors on keywords such as `using`.

### Julia LSP startup
- Train completion and signature-help handlers alongside hover, bake the local shim into new images without reapplying it at launch, and invalidate images when its source changes.
- Add a version-gated local responsiveness shim: queue diagnostics between files and bypass semantic analysis for `using`/`import` documentation. Keep diagnostic coverage and provide an opt-out while awaiting a future JETLS transition.
- Add a repeatable startup/hover benchmark and allow sysimage builds to consume a trace of actual LSP requests, covering compilation left over after package loading.
- Enable upstream symbol-cache downloads and optionally load a local LanguageServer sysimage, guarded by Julia-version, manifest and shim-hash checks (raw file SHA-256). Build or refresh with `:JuliaLspBuildSysimage`; `:JuliaLspUpdate` clears the in-session selection cache. See `scripts/README.md`.
- Keep all filetype icons monochrome until an attached LSP is initialised, then show their normal colour. Refresh on attachment and detachment; buffers without an active LSP stay monochrome.
- Start Julia LSP quietly so repeated filetype events cannot fill the dashboard with startup notices or trigger a “Press ENTER” prompt.
- Use Blink’s current capability API so Julia completion items can resolve documentation.

### LSP navigation
- Apply buffer-local `gd` (go to definition) whenever a language server attaches, including Tinymist for Typst and the R language server, as well as Julia and Lua.

### Documentation
- Add dashboard/file-search and Markdown editing guides to the website; update the README, quick start, keymaps, installation, performance and troubleshooting pages for the current behaviour.

### Obsidian vault sync (headless)
- `core.obsidian-vault-sync` runs `ob sync --continuous` while a vault listed by `ob sync-list-local` is open in Neovim and the Obsidian app is not running; stops on `:cd` away, buffer close, or quit. The platform Notebook fallback (e.g. Synology Drive) alone does not start sync. Commands `:ObsidianSyncStatus`, `:ObsidianSyncToggle`, and `:ObsidianSyncCleanup`; keymaps `<leader>Os` (status) and `<leader>OS` (persisted toggle). One-time `ob login` and `obsidian-headless-sync-setup`.

### Path repairs
- Prefer `~/Notebook` in Neovim, with `~/SynologyDrive/Databases/Notebook` as a fallback and the daily snapshot script default; retain environment overrides and legacy locations.
- Resolve Obsidian file and attachment pickers from the active client vault rather than the plugin defaults.
- Obsidian.nvim `templates` folder is set only when `Templates/` exists in the vault.
- Prefer `~/SynologyDrive/Software/Forge` for Forge navigation, retaining `FORGE_DIR` and the older location as fallbacks.

### Markdown
- Format Quarto tables through table-nvim’s `filetypes` list. The plugin no longer exports `utils.get_tbl_root`, which the `*.qmd` InsertLeave callback was calling.
- Fill empty inline image descriptions from filename stems on save, including Obsidian notes, R Markdown and Quarto. Preserve existing descriptions, destinations and titles; skip frontmatter, code and comments. Uses Neovim’s incremental Markdown parser without external scripts or model calls.

### File search
- `<leader>f` lists files newest-modified first with an empty query; typing uses the existing fuzzy ranking, and clearing the query restores modification order. Existing exclusions and preview settings are retained.

### Dashboard
- Omit viewed and generated files (PDF, HTML, images, office documents, archives, and similar) from the current-directory list and from recent files elsewhere. Extensionless names stay eligible.
- Discover recursive dashboard files in the background, with bounded asynchronous metadata checks and a ten-second directory cache. Keep previous results visible during refresh; saves and renames invalidate affected caches, and refreshed shortcuts follow the latest results.
- Add `<leader>H` (Space, then Shift+H) to open the Home dashboard with refreshed file entries.
- Shorten file labels and the working-directory path to fit approximately 70% of the window width, preserving filename endings and direct shortcuts; refresh on window resizing. Full paths remain attached to file actions.
- Add **Recently modified · cwd**: up to five visible text files throughout the working directory tree, newest modification first, including files never opened in Neovim. Ripgrep respects ignore rules and excludes hidden files; files with NUL bytes in their first 8 KiB are excluded. Relative paths distinguish nested files. Shown first under **Current directory**, with the working path above and direct `a`–`e` shortcuts. Follow with **Recent projects** (`1`–`4`), **Recent files elsewhere** (excluding the current directory tree), and **Actions** (Find, Grep, Forge and maintenance).

### Runtime
- **Homebrew HEAD**: Config targets Neovim **0.13.0-dev** (`brew install neovim --HEAD`). Minimum remains 0.12+ for `vim.pack`.
- **`'autoread'`**: Removed the 500 ms `:checktime` poll; rely on OS file watchers with a FocusGained safety net.
- **`dir.lua` hybrid**: `:edit` on a directory uses the built-in browser; nvim-tree stays the `<leader>e` sidebar (`hijack_directories = false`).
- **Editor opts**: `'scrolloffpad'`, `'switchbuf'`, explicit `'packlockfile'`.
- **Session**: `<leader>Cr` / `<leader>CR` for `:restart` / `:restart!`; `<leader>Cd` for `:detach!`.
- **Media peeks (`image.nvim`)**: Cursor peeks for Markdown/Obsidian `![]()` / `![[]]` embeds (Kitty graphics). PDFs are converted to cached PNG pages (fit-to-width) with `]`/`[` paging. `<leader>Ki` refreshes; `<leader>Kx` clears; `<leader>Ko` opens externally.
- **Website peeks**: On `http(s)` / bare `www` lines, show title and description. Prefer Open Graph images when present; otherwise use a Microlink landscape-mobile screenshot (`844×600`). Esc dismisses; Enter opens the browser. Embed lines use the media peek.
- **Telescope ui-select**: Builtin pickers (`z=`, `:browse oldfiles`, …) go through Telescope.
- **Treesitter**: Ensure `diff` parser; document core visual `]N` / `[N` sibling selection.
- **Yank**: `vim.hl.hl_op` replaces deprecated `vim.hl.on_yank`.
- **Plugin status**: Surfaces pending `rev → rev_to` updates from richer `vim.pack.get()`.
- **Statusline (lualine)**: Dropped LSP status. Conditional right-side indicators: macro recording (`REC @a`), visual selection size with units and word count (`3 lines - 42 words`), search match count (`2/17 matches`), and spell-language flags (🇬🇧 / 🇫🇷). Native `showmode`, `showcmd`, and `shortmess` `S` keep those counts in the bar rather than echoing below it.
- **File formatting**: `BufWritePre` now enforces two empty lines at EOF on save.
- **LaTeX lua-ul**: `\hl{}` uses a soul-style yellow background on the command and its argument (not Search/underline).
- **Skim inverse search**: On macOS, a SyncTeX jump from Skim raises Rex and shows the session and pane that own that Neovim. Forward search still leaves focus in the terminal.
- **Docs**: Installation, quick start, README, and the media-peek pages name Rex as the macOS terminal. Image peeks still depend on the Kitty graphics protocol.
- **Pack lock**: Refreshed revisions for blink.cmp, gitsigns, mason-lspconfig, mini.nvim, nvim-lspconfig, nvim-treesitter, telescope, and vimtex.

---

## [Previous] - Forge kanban workflow refresh

### Forge (keymaps, commands, dashboard)
- **Forge positioning**: Reframed Forge as a **kanban/projects** workflow (Finder tags) rather than a GTD task manager.
- **Keymaps** (`<leader>F*`):
  - `<leader>Fs` now shows **Forge status** (replaces the old “next actions” emphasis).
  - Added **project operations**: move current project to a column (`<leader>Fm`), add/remove tags (`<leader>Fa` / `<leader>Fr`).
  - Added **read-only views**: calendar (`<leader>Ft`), tags for current project (`<leader>Fp`).
  - Telescope helpers: find Forge files (`<leader>Ff`), grep Forge files (`<leader>Fg`).
- **Commands**: Added `:ForgeStatus` and kept `:ForgeNext` as a backwards-compatible alias; added project/tag commands (`:ForgeMove`, `:ForgeProjectTags`, `:ForgeProjectTagAdd`, `:ForgeProjectTagRemove`) and `:ForgeCalendar`.
- **Dashboard**: Updated the mini.nvim dashboard Forge shortcuts to match the new command set.

### Theme/UI
- **Progress / plugin-update popup**: `core.progress-popup` buffers are flagged so global opacity autocmds still apply the shared which-key float chrome (`winblend` 0, `winhl` parity). Previously the update window could look blended next to Mason or which-key because `WinEnter` reapplied editor transparency.
- **Cursor line highlight**: Disabled `cursorline` by default for a calmer editing surface.
- **nvim-tree transparency**: Forced `NvimTree*` background groups to use `bg=none`, and reapply on `ColorScheme` so the file explorer matches the rest of the transparent UI.
- **VimTeX TOC help keys**: Restyled single-letter hints (e.g. `L` in `vimtex#toc#open()`) to use muted red text on a transparent background, avoiding theme-provided background blocks.
- **Flexoki defaults**: Switched theme defaults to `flexoki-dark` / `flexoki-light`, and now rely on the forked [`SimonAB/flexoki-neovim`](https://github.com/SimonAB/flexoki-neovim) for built-in transparency options. The plugin `light_variant` is set to `light` so it matches the fork’s palette keys.
- **macOS system theme / auto-dark-mode**: `ThemeManager.detect_system_theme()` treats empty `defaults read` output as **light** (avoids sticking on dark after a dark→light switch). **auto-dark-mode.nvim** passes `appearance` into `ThemeManager.load_immediate()` so the colourscheme follows the plugin callback without racing `defaults read`.

### Obsidian (callouts)
- **Keymaps** (`<leader>O!*`): insert a callout below the current line (normal mode) or wrap the visual line range (same leader sequence). Types include note, abstract, info, todo, tip, success, question, warning, failure, danger, bug, example, and quote.
- **Command**: `:ObsidianCalloutWrap <type>` with an explicit range when needed.
- **which-key**: `<leader>O!` grouped as “Callout”.

### Pack lock
- **nvim-pack-lock.json**: Refreshed revisions for blink.cmp, blink.lib, codecompanion.nvim, gitsigns.nvim, mini.nvim, nvim-lspconfig, and nvim-tree.lua.

### Julia REPL (code blocks)
- **`<C-c>` / `yic`**: VS Code–style `# %%` cell markers (`# %%`, `#%%`, optional spaces/title) for send and yank; detection order is fenced Quarto chunks, then `# %%` cells (when any marker exists in the buffer), then `##` sections for send only.

### Plugin updates and cache hygiene
- **`core.plugin-reload`**: Clears `package.loaded` prefixes after vim.pack updates; advises restart for plugins that cannot hot-reload cleanly (e.g. gitsigns, blink.cmp).
- **gitsigns**: `reload_gitsigns_if_stale()` for in-session recovery; `PackChanged` hook clears caches when the pack changes.
- **`plugins.lua`**: Single `PackChanged` autocmd runs build hooks and module-cache hygiene together.
- **`:PluginPruneLegacy`**: Removes duplicate trees under `pack/plugins/start/` when the same plugin exists under `site/pack/core/opt/`.

### AI (CodeCompanion)
- **Keymaps** (`<leader>A*`): chat, toggle, debug, and Ollama adapter shortcuts; which-key group “AI”.

### Documentation
- **Forge / Obsidian / Julia / AI**: **docs/reference/keymaps.md**, **AGENTS.md**, **docs/quickstart.md**, **docs/index.md** aligned with current maps.
- **Typst / vault / plugins**: monorepo `--root` notes, **Troubleshooting** vault daily-commit script, **`:PluginPruneLegacy`** in keymaps reference; **scripts/README.md** indexes utility scripts; removed tracked `*.backup` artefact.

---

## [Previous] - Documentation aligned with keymaps

### Documentation
- **README**, **docs/reference/keymaps.md**, **docs/index.md**: Frecency under `<leader>R*`; Forge under `<leader>F*`; Typst `<localleader>t*` (preview, sync, `typst c`, `typst w`); removed references to unbound “send to terminal” keys.
- **AGENTS.md**: Keymap group table updated (Forge, Frecency, Typst).
- **Troubleshooting**: `<leader>Ys` described as spell toggle (not theme/auto-dark).
- **scripts/generate-docs.lua**: Leader group summary brought in line with current which-key groups.

### Configuration
- **toggleterm.nvim**: Set `open_mapping` to `<C-t>` so behaviour matches documented quick toggle.
- **Popup UI parity**: Made update/progress popups, Mason UI, and other floats (diagnostics/LSP previews, gitsigns preview, plugin status) match the which-key popup border/highlight style for a more consistent look.

---

## [Previous] - Markdown List Formatting Fix

### 🐛 Bug Fixes
- **Markdown List Formatting**: Fixed issue where empty lines were incorrectly inserted between math blocks (`$$...$$`) and list items
  - Enhanced list block detection to recognise math blocks as part of list item content
  - Added support for continuation lines (indented content within list items)
  - Improved handling of display math blocks (`$$`) within markdown lists
  - Formatter now correctly preserves math blocks without adding unwanted empty lines

### 📝 Technical Details
- Updated `BufWritePre` autocmd in `lua/config.lua` to track math block state
- Added `has_math_delimiters()` function to detect lines containing `$$`
- Added `update_math_block_state()` function to track math block boundaries
- Enhanced list continuation detection to handle indented content properly

---

## [Previous] - Table Operations and Documentation Updates

### 📊 Markdown Table Operations
- **Table-nvim Integration**: Added comprehensive table editing keymaps under `<leader>Kt`
  - `<leader>Ktf` - Format/realign table
  - `<leader>Ktn/Ktp` - Navigate table cells
  - `<leader>Kto/KtO` - Insert row below/above
  - `<leader>KtJ/KtK` - Move row down/up
  - `<leader>Kti/KtI` - Insert column right/left
  - `<leader>KtL/KtH` - Move column right/left
  - `<leader>Ktdc` - Delete column
  - `<leader>Ktt/KtT` - Insert table (with/without outline)
- **Filetype Support**: Works in markdown, quarto, pandoc, and text files
- **Quarto Support**: Extended table-nvim functionality to `.qmd` files
- **Which-Key Integration**: Table operations registered under `<leader>Kt` group

### 🧘 Zen Mode for Markdown
- **Distraction-Free Writing**: Added `folke/zen-mode.nvim` with sensible defaults
- **Automatic Activation**: Zen Mode opens by default for all markdown buffers (Obsidian notes, research notes, etc.)
- **Keybinding**: `<leader>Yz` toggles Zen Mode on and off (documented in Quickstart and Keymaps Reference)
- **Cursor Behaviour**: Fixed cursor placement when Zen Mode auto-opens so the cursor appears correctly in the Zen window

### 📚 Documentation Updates
- **Keymaps Reference**: Added comprehensive table operations section
- **Quickstart Guide**: Added table operation examples and Zen Mode toggle keymap
- **Note**: Table operations live under `<leader>Kt…`. Markdown preview is `<leader>Kp` (start), `<leader>Ks` (stop), `<leader>Kv` (toggle).

---

## [Previous] - Which-Key Convention Enforcement

### 🔧 Keymap Refactoring
- **Convention Enforcement**: Strict adherence to lowercase/uppercase leader key pattern
  - Lowercase keys (e.g., `<leader>f`, `<leader>g`) execute immediately without delay
  - Uppercase keys (e.g., `<leader>F`, `<leader>G`) show which-key menus with sub-commands
- **Eliminated Delays**: Removed which-key wait time for frequently used commands
  - `<leader>f` (find files) now executes immediately
  - `<leader>g` (grep in project) now executes immediately

### ⌨️ Keymap Reorganisation
- **Frecency Commands**: Moved from `<leader>f*` to `<leader>F*` group
  - `<leader>Ff` → Find files (frecency)
  - `<leader>Fr` → Refresh frecency database
  - `<leader>Fd` → Show database location
  - `<leader>Fb` → Rebuild database
- **Search Commands**: Moved grep location variants from `<leader>g*` to `<leader>S*`
  - `<leader>Sp` → Search in project
  - `<leader>Sw` → Search in working directory
  - `<leader>Sh` → Search in home directory
  - `<leader>Sc` → Search in config
  - `<leader>Sf` → Search in current file directory
- **Conflict Resolution**: Disabled OneDark's `<leader>ts` toggle (use `<leader>Yc` instead)

### 🧹 Configuration Cleanup
- **Which-Key Groups**: Removed incorrect group definitions for direct commands
- **Unused Groups**: Removed empty groups (`<leader>P`)
- **Documentation**: Added convention comments to which-key configuration

### 📚 Documentation Updates
- **Keymap Reference**: Updated `docs/reference/keymaps.md` with correct keybindings
- **Convention Clarity**: Documented the lowercase/uppercase convention

---

## [Previous] - Enhanced Theme Management System

### 🎨 New Features
- **Theme Picker**: Enhanced Telescope interface with nvim-tree style filtering
  - Visual theme categories (dark 🌙, light ☀️, special 🎨)
  - **Telescope Previewer**: Custom preview panel shows theme info and applies theme
  - **Nvim-tree Style Filtering**: Live filtering as you type with immediate updates
  - **Smart Input Modes**: Insert mode for filtering, normal mode for navigation
  - **Enhanced Navigation**: All Telescope navigation (j/k, arrows, gg/G) with preview
  - Quick apply without closing with `<C-y>`
  - Current theme indicator with ● symbol
  - **Responsive Preview**: Theme updates on all selection changes (search, navigation)
  - **Debounced Filtering**: Smooth 150ms debounced filter updates
  - **Clean Integration**: Follows Telescope's standard patterns and behavior
  - **Professional UX**: Consistent with other Telescope pickers

### 🔧 Enhanced Theme Management
- **Modular Architecture**: New `core/theme-picker.lua` module
- **Integration**: Seamless integration with existing theme manager
- **Performance**: Optimized theme loading and switching
- **Feedback**: Enhanced notifications and status updates
- **Robust Loading**: Handles Telescope loading issues gracefully
- **Fallback Support**: Works with vim.ui.select when Telescope unavailable

### ⌨️ New Keybindings
- **`<Space>YTp`**: Open theme picker (floating window)
- **`<Space>YTs`**: Show current theme
- **`<Space>Yc`**: Cycle through themes (enhanced with better fallback)

### 🏗️ Architecture Improvements
- **Theme Picker Module**: Dedicated theme selection system
- **Lazy Loading**: Efficient loading of theme picker functionality
- **Fallback Support**: Graceful degradation when components unavailable
- **Integration**: Clean integration with existing theme management

### 📚 Documentation Updates
- **Quickstart Guide**: Added theme management section
- **Keymap Documentation**: Updated with new theme commands
- **User Experience**: Clear instructions for theme picker usage

---

## [Previous] - Documentation Updates and Consistency Review

### Documentation Improvements
- **README.md**: Updated to reflect current keymap structure with uppercase group keys
- **Plugin Architecture**: Updated plugin list to include mini-nvim subdirectory structure
- **Keymap Documentation**: All key mappings now accurately reflect current configuration
- **British Spelling**: Verified and maintained throughout all documentation
- **Installation Guide**: Current and accurate installation instructions

### Configuration Review
- **Review Report**: Updated to reflect current state with uppercase group keys
- **Consistency Check**: All documentation now matches actual configuration
- **Plugin List**: Accurate representation of current plugin structure
- **Keymap Structure**: Documentation reflects professional uppercase group organisation

### Benefits
- **Accurate Documentation**: All guides now match the actual configuration
- **Professional Appearance**: Consistent uppercase group keys throughout
- **Easy Maintenance**: Clear documentation structure for future updates
- **User Experience**: Reliable installation and usage instructions

## [Previous] - Uppercase Group Key Standardisation

### Major Keymap Reorganisation
- **Uppercase Group Keys**: Standardised all which-key group prefixes to use **uppercase letters** for consistency and improved visual clarity
- **Enhanced Descriptions**: Updated all command descriptions to use proper capitalisation and clear, explicit language
- **Professional Appearance**: Which-key popups now display clean, consistent uppercase group keys that match their descriptive names

### Group Key Changes
- `<leader>B` → **Buffer** operations (was `<leader>b`)
- `<leader>C` → **Configuration** management (was `<leader>c`)
- `<leader>G` → **Git** operations (was `<leader>g`)
- `<leader>J` → **Julia** development (was `<leader>j`)
- `<leader>L` → **LSP** operations (was `<leader>l`)
- `<leader>O` → **Otter** multi-language support (was `<leader>o`)
- `<leader>P` → **Plugin** management (was `<leader>p`)
- `<leader>Q` → **Quarto** operations (already uppercase)
- `<leader>S` → **Search** operations (was `<leader>s`)
- `<leader>T` → **Terminal** operations (already uppercase)
- `<leader>W` → **Window** operations (was `<leader>w`)
- `<leader>X` → **Trouble** diagnostics (was `<leader>x`)
- `<leader>Y` → **Toggle** options (already uppercase)

### Individual Command Updates
**All individual commands updated to match their uppercase group keys:**
- Configuration: `<leader>Cs`, `<leader>Cd`, `<leader>Cg`
- Buffer management: `<leader>Bf`, `<leader>Bc`, `<leader>Bb`, `<leader>Bn`, `<leader>Bj`
- Search operations: `<leader>Sf`, `<leader>St`, `<leader>Sr`, `<leader>Sb`, etc.
- LSP operations: `<leader>Ll`, `<leader>Lr`, `<leader>Lf`, `<leader>LR`, `<leader>Ld`, etc.
- Git operations: `<leader>Gs`, `<leader>Gp`, `<leader>Gg`
- Julia operations: `<leader>Jp`, `<leader>Ji`, `<leader>Ju`, `<leader>Jt`, `<leader>Jd`
- Julia REPL: `<leader>Jrh`, `<leader>Jrv`, `<leader>Jrf`
- Trouble diagnostics: `<leader>Xw`, `<leader>Xd`, `<leader>Xl`, `<leader>Xq`, `<leader>Xx`
- Plugin management: `<leader>Pi`, `<leader>Pu`, `<leader>Pc`, `<leader>Ps`
- Otter operations: `<leader>Oa`, `<leader>Od`

### Preserved Individual Commands
- `<leader>q` - Close buffer (quick access)
- `<leader>e` - Toggle file explorer
- `<leader>f` - Find files
- `<leader>x` - Toggle checkbox (Obsidian)

### Benefits
- **Visual Consistency**: Group keys now match their descriptive names (e.g., `B` for "Buffer")
- **Professional Appearance**: Clean, consistent uppercase letters in which-key popups
- **Better Organisation**: Clear distinction between group prefixes and individual commands
- **Enhanced Workflow**: More intuitive key combinations that align with group names
- **Improved Discoverability**: Easier to remember and navigate keymap structure

## [Earlier] - Keymap Reorganisation

### Group Letter Remapping
- **Toggle Group**: Remapped from `<leader>T*` to `<leader>Y*` to resolve collision with Terminal group
  - `<leader>Yw` - Toggle line wrapping
  - `<leader>Yn` - Toggle line numbers
  - `<leader>Yc` - Cycle through colourschemes

### Addition of Split Group
- **New Split Group**: Added `<leader>|*` prefix for split window commands
  - `<leader>|v` - Split window vertically
  - `<leader>|h` - Split window horizontally

### Key Collision Resolution
- **Terminal Group**: Retained `<leader>T*` for all terminal-related functions
  - `<leader>Th` - Horizontal terminal
  - `<leader>Tv` - Vertical terminal
  - `<leader>Tf` - Float terminal
  - `<leader>Tt` - Toggle terminal (smart vertical default)
  - `<leader>Tk` - Clear terminal
  - `<leader>Td` - Delete terminal
- **Search Group**: Retained `<leader>S*` for search operations (managed by plugins)
- **Toggle Group**: Moved to `<leader>Y*` to avoid "T" collision
- **Split Group**: Uses `<leader>|*` to avoid "S" collision

### Rationale
These changes ensure logical grouping of related commands whilst preventing key conflicts:
- Terminal operations remain under the intuitive "T" prefix
- Toggle operations use "Y" (phonetically similar to "toggle")
- Split operations use "|" symbol (visually represents splitting)
- Search operations maintain "S" prefix for consistency with plugin conventions

All changes maintain backwards compatibility where possible whilst improving the logical organisation of keybindings.
