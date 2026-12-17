if vim.g.loaded_leaf then return end
vim.g.loaded_leaf = true

local function cmd(name, fn, desc)
  vim.api.nvim_create_user_command(name, function(o) require("leaf")[fn](o.args) end,
    { nargs = "?", complete = "file", desc = desc })
end

cmd("LeafPreview", "open", "Preview markdown with leaf in a clean tab")
cmd("LeafClose", "close", "Close the leaf preview tab")
cmd("LeafToggle", "toggle", "Toggle the leaf preview tab")

-- <Plug> mappings so users can bind their own keys without calling setup().
vim.keymap.set("n", "<Plug>(leaf-preview)", function() require("leaf").open() end,
  { desc = "Leaf: preview markdown" })
vim.keymap.set("n", "<Plug>(leaf-toggle)", function() require("leaf").toggle() end,
  { desc = "Leaf: toggle preview" })
vim.keymap.set("n", "<Plug>(leaf-close)", function() require("leaf").close() end,
  { desc = "Leaf: close preview" })
