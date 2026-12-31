# process-nvim

[Documentation](https://simonab.github.io/process-nvim/)

process-nvim is a Neovim configuration for research writing and scientific computing. It covers LaTeX (VimTeX, SyncTeX), Markdown and Obsidian (preview and media peeks), Quarto, Typst, Julia REPLs, Python and R, LSP via Mason, and terminal integration. The configuration is modular Lua and uses `vim.pack`. Neovim **0.13-dev (Homebrew HEAD)** is recommended; **0.12+** is the minimum.

## Features

### Document processing

- LaTeX: VimTeX, bidirectional SyncTeX (Skim). On macOS, inverse search raises Rex.
- Markdown: live preview, Obsidian, cursor peeks for images, PDFs, and web links; filename labels for empty image descriptions on save
- Quarto: code execution (R, Python, Julia)
- Typst: preview (typst-preview.nvim) and CLI compile/watch (`typst c` / `typst w`); LSP and preview use system `tinymist` (Homebrew / pacman), not Mason

### Scientific computing

- Julia: REPL integration, multi-threaded execution
- Python: LSP (pyright)
- R: code execution, project management

### Development environment

- LSP: 15+ languages (mostly Mason; Typst via system `tinymist`)
- Completion: blink.cmp (with blink.lib)
- Terminal: code-block detection
- Git: GitSigns, LazyGit
- Dashboard: recursive recent text files, background discovery and directory caching
- File search: newest-modified first with `<leader>f`, fuzzy matching as you type

## Requirements

### Essential

- **Package Manager**:
  - **macOS**: Homebrew ([install here](https://brew.sh/))
  - **Arch Linux**: pacman (built-in) and yay/paru for AUR packages
- Neovim 0.13-dev via Homebrew HEAD (recommended; 0.12+ minimum for vim.pack)
- Git
- Cargo (recommended: builds blink.cmp native fuzzy matcher from source)
- ripgrep, fd (for Telescope fuzzy finding)

### Document Processing

- **LaTeX**: 
  - **macOS**: MacTeX or BasicTeX, Skim PDF viewer
  - **Arch Linux**: texlive-most, Zathura PDF viewer
- **Typst**: 
  - **macOS**: `brew install typst`
  - **Arch Linux**: `yay -S typst` (AUR)
- **Markdown**: Node.js (for preview plugin)

### Language Support

- **Julia**: Julia 1.9+ with LanguageServer.jl
- **Python**: Python 3.8+ with pyright LSP
- **R**: R 4.0+ with languageserver package

See [Installation Guide](docs/INSTALLATION_GUIDE.md).

## Installation

```bash
# Clone configuration
git clone https://github.com/SimonAB/process-nvim.git ~/.config/nvim
cd ~/.config/nvim

# First launch (plugins auto-install)
nvim

# Verify installation
nvim
```

Plugins install automatically on first launch (vim.pack). Mason prompts for language server installation.

## Quick Reference

### Leader: `<Space>`


| Key                        | Action                 |
| -------------------------- | ---------------------- |
| `<leader>H`                | Home dashboard |
| `<leader>f`                | Find files (newest modified first) |
| `<leader>g`                | Live grep in project   |
| `<leader>R` / `<leader>Rf` | Find files (frecency)  |
| `<leader>e`                | Toggle file explorer   |
| `<leader>w`                | Save file              |


### Terminal Integration


| Key                | Action                                      |
| ------------------ | ------------------------------------------- |
| `<C-t>`            | Toggle terminal (ToggleTerm `open_mapping`) |
| `<leader>Tt`       | Terminal toggle (vertical, smart)           |
| `<leader>Th/Tv/Tf` | Horizontal/Vertical/Float terminal          |


### Document Workflows


| Key                                 | Action                                       |
| ----------------------------------- | -------------------------------------------- |
| `<localleader>lv`                   | LaTeX forward search (VimTeX)                |
| `<localleader>ll`                   | Compile LaTeX (VimTeX)                       |
| `<localleader>lb`                   | Compile (alias of `<localleader>ll`; latexmk runs biber when needed) |
| `<localleader>tp`–`<localleader>td` | Typst preview / sync / TOC & TODOs (`tt`) / `typst c` / `typst w` / DOCX |
| `<leader>Kp`                        | Markdown preview                             |
| `<leader>Ki` / `Kx` / `Ko`          | Media peek refresh / clear / open externally |
| `<leader>Qp`                        | Quarto preview                               |


### Julia Development


| Key               | Action                                 |
| ----------------- | -------------------------------------- |
| `<leader>Jrh/v/f` | Julia REPL (horizontal/vertical/float) |
| `<leader>Jp`      | Project status                         |
| `<leader>Ji`      | Instantiate project                    |
| `<C-i>`           | Send current or selected lines to REPL |
| `<C-c>`           | Send current code block to REPL        |
| `yic`             | Yank fenced or `# %%` code chunk       |


Julia REPLs launch with `--threads=auto` for parallel computing. `<C-c>` recognises Quarto `` ```{...} `` fences, `# %%` cells, and `##` sections.

### Theme Management


| Key           | Action                   |
| ------------- | ------------------------ |
| `<leader>Yc`  | Cycle themes             |
| `<leader>YTp` | Theme picker (Telescope) |
| `<leader>YTs` | Show current theme       |

This configuration uses Flexoki from the fork [`SimonAB/flexoki-neovim`](https://github.com/SimonAB/flexoki-neovim)
for transparent UI surfaces (`flexoki-dark` / `flexoki-light`).

The 41 built-in Rex themes are available as generated schemes (`rex-merino-dark`,
`rex-whitby-bay`, and so on). Inside a Rex pane, Neovim follows the pane's theme
automatically; set `vim.g.rex_follow = false` to disable this, and run `:RexFollow`
to inspect the match. See `docs/guide/shared-themes.md`.

### AI (CodeCompanion)

| Key | Action |
| --- | --- |
| `<leader>Ac` | Chat (default adapter) |
| `<leader>At` | Toggle chat |
| `<leader>Ad` | Chat debug |
| `<leader>Ao` | Chat (Ollama) |


See [Keymaps Reference](docs/reference/keymaps.md).

## Configuration Structure

```
~/.config/nvim/
├── init.lua                 # Entry point
├── lua/
│   ├── config.lua           # Editor settings
│   ├── keymaps.lua          # Loads keymaps-core + keymaps-plugins
│   ├── keymaps-core.lua     # Core keymaps (plugin-independent)
│   ├── keymaps-plugins.lua  # Plugin keymaps (deferred)
│   ├── plugins.lua          # vim.pack plugin list and hooks
│   ├── core/
│   │   ├── plugin-loader.lua
│   │   ├── plugin-manager.lua
│   │   ├── plugin-reload.lua
│   │   ├── rex-colorscheme.lua   # Rex palette → highlight groups
│   │   ├── rex-follow.lua        # Follow the Rex pane theme (OSC queries)
│   │   ├── rex-index.lua         # Generated: Rex theme colours for matching
│   │   ├── spell-lang-detect.lua # Auto-detect EN-GB / FR spell language
│   │   ├── theme-manager.lua
│   │   ├── theme-picker.lua
│   │   └── typst-project.lua
│   └── plugins/             # Per-plugin setup
├── colors/                  # Generated rex-*.lua colourschemes (palette only)
├── docs/                    # VitePress site
└── scripts/                 # SyncTeX, vault commit, config tests (see scripts/README.md)
```

## Customisation

### Adding Plugins

Edit `lua/plugins.lua`:

```lua
local plugins = {
	{ src = "https://github.com/user/plugin", name = "plugin" },
}
```

### Custom Keymaps

Add plugin-independent mappings to `lua/keymaps-core.lua`, and plugin-dependent mappings to
`lua/keymaps-plugins.lua`:

```lua
vim.keymap.set("n", "<leader>custom", ":CustomCommand<CR>", 
    { desc = "Custom command" })
```

### LSP Configuration

Install most language servers via Mason. For Typst, install system `tinymist` instead (`brew install tinymist` on macOS, `sudo pacman -S tinymist` on Arch/Omarchy).

```vim
:Mason                    " Open Mason interface
<leader>MA               " Install academic LSP servers
<leader>MR               " Install all recommended servers
```

## Documentation

- [Installation Guide](docs/INSTALLATION_GUIDE.md)
- [Quick Start](docs/quickstart.md)
- [Keymaps Reference](docs/reference/keymaps.md)
- [Troubleshooting](docs/TROUBLESHOOTING_GUIDE.md)

## Troubleshooting

### LSP Issues

```vim
:checkhealth          " Diagnose Neovim health
:Mason                " Check installed language servers
<leader>Ll            " List active LSP servers
<leader>Lr            " Restart LSP
```

### LaTeX SyncTeX

**macOS (Skim)**:

- Run `~/.config/nvim/scripts/configure-skim-synctex.sh` or set Skim → Sync → Custom with `nvim --headless -c "VimtexInverseSearch %line '%file'"`
- Inverse search: Cmd+Shift+click in Skim. Rex is raised on the session and pane that own Neovim.
- Forward search: `\lv` in a `.tex` buffer (Skim scrolls to the cursor; the terminal keeps focus)

**Arch Linux (Zathura)**:

- Install: `sudo pacman -S zathura zathura-pdf-mupdf`
- Run `~/.config/nvim/scripts/configure-zathura-synctex.sh` (writes `~/.config/zathura/zathurarc`)
- VimTeX uses `zathura_simple` on Linux (Wayland-safe; no xdotool)
- Forward search: `\lv`; inverse search: Ctrl+click in Zathura

## Recent Changes

- LaTeX: Skim inverse search on macOS raises Rex
- Terminal mappings: `<leader>T[1,2,3]` → `<leader>T[h,v,f]` (consistency with Julia REPL)
- Julia REPL: `--threads=auto` enabled
- File formatting: Two empty lines at end of file on save
- Statusline: no LSP; conditional macro, visual selection (with word count), search count, and spell flags
- LaTeX: `\hl{}` shown with soul-style yellow in the buffer
- Obsidian: `<leader>Op` pastes image, adds two newlines

See [CHANGELOG](docs/CHANGELOG.md) for complete version history.

## Design Principles

1. Discoverability: Which-key integration
2. Consistency: British spelling, logical keymap organisation
3. Research workflows: Academic document preparation, scientific computing
4. Maintainability: Modular architecture, documented code

## License

Provided as-is for educational and personal use.

**Note**: Requires Neovim 0.13-dev (Homebrew HEAD recommended; 0.12+ minimum for vim.pack). Upgrade older Neovim installations before using this configuration; `vim.pack` is the only supported plugin manager.

## Navigation and Markdown guides

- [Dashboard and file search](docs/guide/dashboard-and-files.md) — `a`–`e` for recent text files, `1`–`4` for projects, and width-aware labels.
- [Markdown save-time cleanup](docs/guide/markdown-editing.md) — fill empty image descriptions while preserving authored text and code.
