# leaf-nvim

Preview markdown in Neovim, rendered by the `leaf` markdown engine.

By default the preview is a **native Neovim buffer**: leaf renders the markdown,
and the result (colors included) is shown in a normal read-only buffer. All your
Neovim keymaps, motions, search, yank, visual mode, `scrolloff`, etc. work in it.
It updates live as you type (no save needed) and re-wraps when the window is resized.

It opens in a clean window (no line numbers, sign/fold columns, cursorline, …),
either in a new tab or in a split beside your file.

Requires Neovim ≥ 0.10 and `leaf` on `$PATH`.

## Install

lazy.nvim:

```lua
{
  "alire-alavi/leaf-nvim",
  ft = { "markdown" },
  cmd = { "LeafPreview", "LeafToggle", "LeafClose" },
  opts = {}, -- calls require("leaf").setup(opts)
  keys = { { "<leader>mp", "<cmd>LeafToggle<cr>", desc = "Leaf preview" } },
}
```

Local development: replace the repo string with `dir = "~/projects/nvim-leaf"`.

See `:help leaf` for full docs, and run `:checkhealth leaf` to verify your setup.

## Commands

| Command                        | Action                                                    |
| ------------------------------ | --------------------------------------------------------- |
| `:LeafPreview [layout] [file]` | Open a preview (or jump to the existing one for the file) |
| `:LeafToggle [layout] [file]`  | Open, or close it if it's already open / you're in it     |
| `:LeafClose [file]`            | Close the preview                                         |

`q` in the preview closes it (configurable with `keys.close`).

## Renderers

| `renderer`           | What you get                                                                           |
| -------------------- | -------------------------------------------------------------------------------------- |
| `"buffer"` (default) | leaf renders, Neovim displays: a normal buffer with your keymaps, live updates as you type |
| `"terminal"`         | the interactive leaf TUI in a terminal buffer (leaf's own keys, TOC, search; reloads on save) |

## Layouts

| Layout             | Opens the preview                               |
| ------------------ | ----------------------------------------------- |
| `tab`              | in a new tab (default)                          |
| `split`            | beside the current window, on `split.direction` |
| `right` / `left`   | in a vertical split on that side                |
| `above` (`top`)    | in a horizontal split above                     |
| `below` (`bottom`) | in a horizontal split below                     |

Set the default with `mode` (`"tab"` or `"split"`) and `split.direction`, or pick one
per call: `:LeafPreview left`, `:LeafToggle tab notes.md`. Layout names tab-complete.

## Mappings

No global keys are mapped by default. Use the `<Plug>` mappings
`<Plug>(leaf-preview)`, `<Plug>(leaf-toggle)`, `<Plug>(leaf-close)` and the
fixed-layout `<Plug>(leaf-preview-{tab,right,left,above,below})`, e.g.
`vim.keymap.set("n", "<leader>mp", "<Plug>(leaf-toggle)")`.

## Options (defaults)

```lua
require("leaf").setup({
  renderer = "buffer",   -- "buffer" (native Neovim buffer) | "terminal" (leaf TUI)
  mode = "tab",          -- "tab" (new tab) | "split" (same tab)
  split = {
    direction = "right", -- "right" | "left" | "above"/"top" | "below"/"bottom"
    size = 0.5,          -- < 1: fraction of the current window; >= 1: columns/rows
    focus = true,        -- move the cursor into the preview
  },
  live = true,           -- buffer: re-render while typing (false = only on :w)
  debounce_ms = 150,     -- buffer: delay before a live re-render
  colors = true,         -- buffer: leaf's colors; false = bold/italic/etc. only, your colorscheme's colors
  keys = { close = "q" },-- keys in the preview buffer; close = false maps nothing
  cmd = "leaf",          -- executable
  theme = nil,           -- leaf --theme <NAME>
  width = nil,           -- maximum render width
  extra_args = {},       -- extra CLI args
  filetypes = { "markdown", "markdown.mdx", "mdx" }, -- {} = allow any buffer
  watch = true,          -- terminal: leaf --watch, reload on save
  save_before = true,    -- terminal: :write a modified buffer before previewing
})
```

The preview buffer has `filetype=leaf`, so you can adjust it with an autocmd, e.g.
turn the cursorline back on:

```lua
vim.api.nvim_create_autocmd("FileType", {
  pattern = "leaf",
  callback = function() vim.wo.cursorline = true end,
})
```

## Tests

```sh
# ANSI → highlight conversion
nvim --headless --clean -u NONE --cmd "set rtp^=." -l tests/ansi.lua
# end-to-end against the real leaf binary
nvim --headless --clean -u NONE --cmd "set rtp^=." -l tests/e2e.lua
```
