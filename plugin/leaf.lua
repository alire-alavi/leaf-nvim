if vim.g.loaded_leaf then return end
vim.g.loaded_leaf = true

local function cmd(name, fn, desc)
  vim.api.nvim_create_user_command(name, function(o) require("leaf")[fn](o.args) end,
    { nargs = "?", complete = "file", desc = desc })
end

cmd("LeafPreview", "open", "Preview markdown with leaf in a clean tab")
cmd("LeafClose", "close", "Close the leaf preview tab")
cmd("LeafToggle", "toggle", "Toggle the leaf preview tab")
