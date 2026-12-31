# Scripts

Utility scripts for this Neovim configuration. Paths are relative to the repo root (`~/.config/nvim` when installed).

| Script | Purpose |
|--------|---------|
| `configure-skim-synctex.sh` | Write Skim inverse-search preferences for VimTeX (`VimtexInverseSearch`) — macOS |
| `configure-zathura-synctex.sh` | Write Zathura `synctex-editor-command` for VimTeX (`VimtexInverseSearch`) — Linux |
| `daily-vault-commit.sh` | Commit (and optionally push) the Obsidian vault on a schedule; `install` / `uninstall` for macOS launchd |

Dotfiles `bin/obsidian-headless-sync` (continuous `ob sync`) and `obsidian-headless-sync-setup` are wired from Neovim via `lua/core/obsidian-vault-sync.lua`; vault path logic is shared in `bin/obsidian-vault-path.sh`.
| `test-shared-theme.lua` | Check shared theme selection, explicit appearance, live refresh and safe fallback |
| `test-rex-themes.lua` | Check generated Rex colourschemes, OSC reply parsing, theme matching and Rex following |
| `test-dashboard-recursive.lua` | Check nested text-file discovery, ignore rules, editable-type filtering and file opening |
| `test-dashboard-cache.lua` | Check asynchronous discovery, cache reuse, expiry and invalidation |
| `test-dashboard-async-ui.lua` | Check dashboard refresh, directory isolation and shortcut rebinding |
| `test-telescope-modified.lua` | Check modification-date sorting and fuzzy-search delegation |
| `test-markdown-image-alt.lua` | Check filename-derived image labels, code exclusions and save-time insertion |
| `test-obsidian-paste.lua` | Check empty clipboard, command errors and successful image-paste spacing |
| `test-julia-send.lua` | Check Julia line, selection and chunk mappings, pasted text and cursor movement |
| `test-typst-writing.lua` | Check Tinymist lint on save, Typstyle, Harper and native spelling |
| `julia-lsp-responsive.jl` | Version-gated local shim for queued per-file diagnostics and keyword hover |
| `test-julia-lsp-responsive.lua` | Check keyword hover, unopened-file diagnostics and clearing after edits |
| `benchmark-julia-lsp.lua` | Measure readiness and first documentation response, optionally recording compilation |
| `build-julia-lsp-sysimage.jl` | Build a local LanguageServer sysimage using an isolated PackageCompiler environment |
| `test-julia-lsp-sysimage.lua` | Check sysimage selection and safe fallback after Julia/package updates |
| `test-julia-lsp.lua` | Check Julia LSP initialisation, literal project paths and hover |
| `test-quarto-julia-lsp.lua` | Check otter + julials on Quarto `{julia}` chunks (root + hover) |
| `test-config.sh` | Headless checks (e.g. CodeCompanion commands after plugin load) |
| `test-markdown-preview.lua` | Markdown preview plugin smoke test |
| `performance_test.lua` | Startup / load timing helper |
| `generate-docs.lua` | Generate plugin and keymap reference snippets (`:luafile` from Neovim) |

Do not commit `*.backup` copies of scripts; they are ignored via `.gitignore`.

Run the file-search, dashboard, image-label and Julia send checks above from the repository root with `nvim --headless -u NONE -i NONE -l scripts/<test>.lua`. The dashboard UI check uses the installed mini.nvim plugin.

## Typst writing

With system Tinymist and Mason's `harper-ls` installed, run the following from the repository root.
The check uses temporary Typst documents and the normal Neovim configuration.

```sh
nvim --headless -n -i NONE -c 'luafile scripts/test-typst-writing.lua'
```

## Julia language server

After updating Julia, LanguageServer.jl or Neovim, run this integration check from
this repository root with the normal configuration loaded:

```sh
nvim --headless -n -i NONE -c 'luafile scripts/test-julia-lsp.lua'
nvim --headless -u NONE -i NONE -l scripts/test-julia-lsp-sysimage.lua
nvim --headless -n -i NONE -c 'luafile scripts/test-julia-lsp-responsive.lua'
nvim --headless -n -i NONE -c 'luafile scripts/test-quarto-julia-lsp.lua'
```

Quarto Julia chunks need the `julia` treesitter parser (installed by
`lua/plugins/nvim-treesitter.lua` via the new `nvim-treesitter` API). Without it,
otter cannot see ` ```{julia} ` injections and LanguageServer never attaches.

This requires `julia` on `PATH` and LanguageServer.jl in `@nvim-lspconfig`
(`:JuliaLspInstall` installs it). The check allows 60 seconds for initialisation
and 30 seconds for hover, and returns a non-zero exit status on failure. It uses
a temporary project path containing spaces, an apostrophe and `$` to catch
accidental interpolation. It is intended for Linux and macOS.

The launcher follows LanguageServer.jl's documented
[`runserver()` entry point](https://github.com/julia-vscode/LanguageServer.jl/blob/main/src/runserver.jl),
with the project path passed through `ARGS`, rather than constructing a server
with version-dependent positional arguments. Updates remain explicit through
`:JuliaLspUpdate`; `:JuliaLspUpdateDev` deliberately selects unreleased code.

### Faster Julia startup

The launcher enables upstream symbol-cache downloads. An optional local sysimage
reduces server loading costs; project indexing still takes time. Build it with
`:JuliaLspBuildSysimage` (uses any existing `precompile-trace.jl` beside the image)
or from the shell:

```sh
julia --startup-file=no scripts/build-julia-lsp-sysimage.jl "/path/from/nvim-stdpath-cache/julia-lsp/LanguageServer.so"
```

Find the cache directory with `:lua print(vim.fn.stdpath("cache"))`. The builder
uses the existing `@nvim-lspconfig` manifest and installs PackageCompiler only in
a temporary environment. Reopen Julia files after building (or restart Neovim).
The launcher checks the Julia version, server manifest and responsiveness-shim
hash before using the image; after any of those change, it falls back to the
normal launcher until you rebuild. `:JuliaLspUpdate` clears the in-session cache
and reminds you to rebuild. Remove the image and its `.meta` sidecar to disable
it. Build images separately on each machine.

See [PackageCompiler sysimages](https://julialang.github.io/PackageCompiler.jl/stable/sysimages.html)
and [JuliaWorkspaces caches](https://www.julia-vscode.org/JuliaWorkspaces.jl/stable/types/).

### Training the image on real LSP requests

Precompiling package loading alone leaves JSON-RPC startup and request handling
work to the first session. Capture those paths using the isolated benchmark:

```sh
JULIA_LSP_IMAGE="/path/to/LanguageServer.so" \
JULIA_LSP_TRACE="/path/to/precompile-trace.jl" \
nvim --headless -u NONE -i NONE -l scripts/benchmark-julia-lsp.lua
```

Then pass the trace as the builder's third argument:

```sh
julia --startup-file=no scripts/build-julia-lsp-sysimage.jl \
  "/path/to/LanguageServer.so" \
  "$HOME/.julia/environments/nvim-lspconfig" \
  "/path/to/precompile-trace.jl"
```

Capture a fresh trace after updating Julia or LanguageServer: traced signatures
are specific to those versions. Keep traces and images in the local cache,
outside Git. The benchmark asserts that `sin` documentation is returned and
reports time from process launch to LSP initialisation and to the first response.
Compare alternating runs of the original and trained images, excluding their
first loads; filesystem caching makes first-load timings unsuitable for that
comparison. These measurements cover a small standalone script, not a large
research project's full indexing.

In three alternating warm-cache runs on this Mac (Julia 1.13.4, LanguageServer
6.0.1), median readiness fell from 2.833 s to 0.302 s and first documentation
from 5.550 s to 0.329 s. The trained image was 573 MiB, versus 558 MiB untrained.
The installed trace is `precompile-trace.jl` beside the cached image.

Related approaches: [JETLS startup precompilation](https://aviatesk.github.io/JETLS.jl/release/CHANGELOG/#2026-10-14),
[clangd's persistent background index](https://clangd.llvm.org/design/indexing.html),
and [rust-analyzer's lazy incremental analysis](https://rust-analyzer.github.io/book/contributing/architecture.html).

### Local responsiveness shim

The launcher loads `scripts/julia-lsp-responsive.jl` for LanguageServer 6.0.1 and
JuliaWorkspaces 13.5.0 only. It schedules workspace diagnostics one file at a
time through the existing dispatch queue, including after opening/editing files.
Timers enqueue continuations; they never evaluate semantic queries concurrently.
Edits and indexing changes invalidate older passes using the server's existing
generation counter. Diagnostics still cover all text files, including unopened
files, and removed diagnostic reports are cleared when the pass completes.

`using` and `import` keyword documentation bypasses project/environment analysis.
Other symbols retain normal semantic hover. A single expensive file query can
still block the dispatch task; this shim does not interrupt individual queries.
Set `vim.g.julia_lsp_responsive = false` before plugin setup to disable it.
Package versions outside the tested pair use the unmodified server behaviour.

Validate using `nvim --headless -n -i NONE -c 'luafile scripts/test-julia-lsp-responsive.lua'`.
The test checks that an unopened file receives syntax diagnostics and that they
clear after an edit, as well as checking keyword hover.

This is a local bridge, with no upstream PR planned. Retire the shim and this
server-specific sysimage workflow when JETLS is sufficiently stable for the
user's projects; changing servers remains a separate, explicit decision.

### Completion and signature-help training

The local sysimage also trains the completion and signature-help request paths.
The responsiveness shim is baked into newly built images, and its runtime loader
skips reapplying it when already present, preserving compiled request handlers.
The image sidecar additionally records the shim's SHA-256; changing it selects the
normal launcher until rebuilding. Disabling the shim also rejects images that
contain it. Older images without a baked shim still use the runtime loader.

The integration check exercises `prin` completion and `println(` signature help
as well as hover. In the Apodemus script, checks with the interactive image found
signature responses of 0.01–0.10 seconds for `println`, `sin`, `sum`, `length` and
`CSV.read`. This is shared handler compilation, not function-specific hardcoding.
The first semantic completion still spends roughly ten seconds constructing that
project's environment; subsequent completions were about 0.19 seconds. Keyword
hover does not need this environment, which explains its much earlier readiness.
