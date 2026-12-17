local M = {}

function M.check()
  local h = vim.health
  h.start("leaf-nvim")

  if vim.fn.has("nvim-0.10") == 1 then
    h.ok("Neovim " .. tostring(vim.version()))
  else
    h.error("Neovim >= 0.10 is required")
  end

  local cfg = require("leaf").config
  local cmd = cfg.cmd
  if vim.fn.executable(cmd) == 1 then
    local out = vim.fn.system({ cmd, "--version" })
    h.ok(("'%s' found: %s"):format(cmd, vim.trim(out)))
    h.info("renderer: " .. cfg.renderer .. ", mode: " .. cfg.mode)
    if cfg.renderer == "buffer" then
      local args = { cmd, "--inline", "ansi:40" }
      if cfg.theme then vim.list_extend(args, { "--theme", cfg.theme }) end
      local res = vim.system(args, { stdin = "# ok\n", text = true }):wait(3000)
      if res.code == 0 and res.stdout:find("ok") then
        h.ok("`leaf --inline` renders (buffer renderer works)")
      else
        h.error("`leaf --inline` failed: " .. vim.trim((res.stderr or "") .. (res.stdout or "")), {
          "Update leaf (`leaf --update`), check `theme`, or use renderer = 'terminal'",
        })
      end
    end
  else
    h.error(("'%s' not found in $PATH"):format(cmd), {
      "Install leaf, or set `cmd` in require('leaf').setup({ cmd = '/path/to/leaf' })",
    })
  end
end

return M
