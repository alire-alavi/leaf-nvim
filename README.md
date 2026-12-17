# nvim-leaf

Preview markdown in Neovim with the `leaf` terminal markdown viewer, in a clean,
distraction-free window (no line numbers, sign/fold columns, cursorline, etc.), either in
a new tab or in a split beside your file.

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

See `:help leaf` for full docs.

## Tests

End-to-end test against the real `leaf` binary:

```sh
nvim --headless --clean -u NONE --cmd "set rtp^=." -l tests/e2e.lua
```

## Commands

| Command                        | Action                                                     |
| ------------------------------ | ---------------------------------------------------------- |
| `:LeafPreview [layout] [file]` | Open a preview (or jump to the existing one for the file)  |
| `:LeafToggle [layout] [file]`  | Open, or close it if it's already open / you're in it      |
| `:LeafClose [file]`            | Close the preview                                          |

## Layouts

| Layout                 | Opens the preview                                   |
| ---------------------- | --------------------------------------------------- |
| `tab`                  | in a new tab (default)                              |
| `split`                | beside the current window, on `split.direction`     |
| `right` / `left`       | in a vertical split on that side                    |
| `above` (`top`)        | in a horizontal split above                         |
| `below` (`bottom`)     | in a horizontal split below                         |

Set the default with `mode` (`"tab"` or `"split"`) and `split.direction`, or pick one
per call: `:LeafPreview left`, `:LeafToggle tab notes.md`. Layout names tab-complete.

No global keys are mapped by default. Use the `<Plug>` mappings
`<Plug>(leaf-preview)`, `<Plug>(leaf-toggle)`, `<Plug>(leaf-close)` and the
fixed-layout `<Plug>(leaf-preview-{tab,right,left,above,below})`, e.g.
`vim.keymap.set("n", "<leader>mp", "<Plug>(leaf-toggle)")`.
Run `:checkhealth leaf` to verify your setup.

Inside the preview, `q` (leaf) or `<C-q>` closes it. When `watch = true`, the
preview refreshes every time you `:w` the source file.

## Options (defaults)

```lua
require("leaf").setup({
  mode = "tab",          -- "tab" (new tab) | "split" (same tab)
  split = {
    direction = "right", -- "right" | "left" | "above"/"top" | "below"/"bottom"
    size = 0.5,          -- < 1: fraction of the current window; >= 1: columns/rows
    focus = true,        -- move the cursor into the preview
  },
  cmd = "leaf",          -- executable
  watch = true,          -- leaf --watch: live reload on save
  theme = nil,           -- leaf --theme <NAME>
  width = nil,           -- leaf --width <N>
  extra_args = {},       -- extra CLI args
  filetypes = { "markdown", "markdown.mdx", "mdx" }, -- {} = allow any buffer
  save_before = true,    -- :write a modified buffer before previewing
})
```
