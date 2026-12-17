local M = {}

function M.check()
  local h = vim.health
  h.start("leaf-nvim")

  if vim.fn.has("nvim-0.10") == 1 then
    h.ok("Neovim " .. tostring(vim.version()))
  else
    h.error("Neovim >= 0.10 is required")
  end

  local cmd = require("leaf").config.cmd
  if vim.fn.executable(cmd) == 1 then
    local out = vim.fn.system({ cmd, "--version" })
    h.ok(("'%s' found: %s"):format(cmd, vim.trim(out)))
  else
    h.error(("'%s' not found in $PATH"):format(cmd), {
      "Install leaf, or set `cmd` in require('leaf').setup({ cmd = '/path/to/leaf' })",
    })
  end
end

return M
