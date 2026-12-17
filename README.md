# nvim-leaf

Preview markdown in Neovim with the `leaf` terminal markdown viewer,
in a clean, distraction-free tab (no line numbers, sign/fold columns, cursorline, etc.).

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

| Command               | Action                                                        |
| --------------------- | ------------------------------------------------------------- |
| `:LeafPreview [file]` | Open a preview tab (or jump to the existing one for the file) |
| `:LeafToggle [file]`  | Open, or close it if it's already open / you're in it         |
| `:LeafClose [file]`   | Close the preview                                             |

No global keys are mapped by default. Use the `<Plug>` mappings
`<Plug>(leaf-preview)`, `<Plug>(leaf-toggle)` and `<Plug>(leaf-close)`, e.g.
`vim.keymap.set("n", "<leader>mp", "<Plug>(leaf-toggle)")`.
Run `:checkhealth leaf` to verify your setup.

Inside the preview, `q` (leaf) or `<C-q>` closes the tab. When `watch = true`, the
preview refreshes every time you `:w` the source file.

## Options (defaults)

```lua
require("leaf").setup({
  cmd = "leaf",          -- executable
  watch = true,          -- leaf --watch: live reload on save
  theme = nil,           -- leaf --theme <NAME>
  width = nil,           -- leaf --width <N>
  extra_args = {},       -- extra CLI args
  filetypes = { "markdown", "markdown.mdx", "mdx" }, -- {} = allow any buffer
  save_before = true,    -- :write a modified buffer before previewing
})
```
