-- Terminal renderer: runs the interactive leaf TUI in a terminal buffer.
local M = {}

local function build_cmd(file, cfg)
  local cmd = { cfg.cmd }
  if cfg.watch then table.insert(cmd, "--watch") end
  if cfg.theme then vim.list_extend(cmd, { "--theme", cfg.theme }) end
  if cfg.width then vim.list_extend(cmd, { "--width", tostring(cfg.width) }) end
  vim.list_extend(cmd, cfg.extra_args)
  table.insert(cmd, file)
  return cmd
end

--- Start leaf in `buf`, which must be the current buffer and unmodified.
--- The buffer is wiped when leaf exits.
---@return boolean ok
function M.start(file, buf, cfg)
  local opts = {
    cwd = vim.fn.fnamemodify(file, ":h"),
    on_exit = function()
      vim.schedule(function()
        if vim.api.nvim_buf_is_valid(buf) then
          -- Wiping the buffer closes its window (and its tab, in tab mode).
          pcall(vim.api.nvim_buf_delete, buf, { force = true })
        end
      end)
    end,
  }
  local job
  if vim.fn.has("nvim-0.11") == 1 then
    opts.term = true
    job = vim.fn.jobstart(build_cmd(file, cfg), opts)
  else
    job = vim.fn.termopen(build_cmd(file, cfg), opts)
  end
  return job > 0
end

return M
