local M = {}

---@class LeafConfig
---@field cmd string            leaf executable
---@field watch boolean         pass --watch so the preview reloads on save
---@field theme string|nil      --theme <NAME>
---@field width integer|nil     --width <N>
---@field extra_args string[]   any additional CLI args
---@field filetypes string[]    filetypes allowed to preview ({} = any)
---@field save_before boolean   write a modified buffer before opening the preview
M.config = {
  cmd = "leaf",
  watch = true,
  theme = nil,
  width = nil,
  extra_args = {},
  filetypes = { "markdown", "markdown.mdx", "mdx" },
  save_before = true,
}

-- source file path -> { buf = integer, tab = integer }
local previews = {}

local function notify(msg, level)
  vim.notify("[leaf] " .. msg, level or vim.log.levels.INFO)
end

local function build_cmd(file)
  local c = M.config
  local cmd = { c.cmd }
  if c.watch then table.insert(cmd, "--watch") end
  if c.theme then vim.list_extend(cmd, { "--theme", c.theme }) end
  if c.width then vim.list_extend(cmd, { "--width", tostring(c.width) }) end
  vim.list_extend(cmd, c.extra_args)
  table.insert(cmd, file)
  return cmd
end

-- Strip all editor chrome from the preview window.
local function make_clean(win)
  local wo = vim.wo[win]
  wo.number = false
  wo.relativenumber = false
  wo.signcolumn = "no"
  wo.foldcolumn = "0"
  wo.statuscolumn = ""
  wo.cursorline = false
  wo.cursorcolumn = false
  wo.colorcolumn = ""
  wo.spell = false
  wo.list = false
  wo.wrap = false
  wo.winbar = ""
end

local function is_open(p)
  return p and vim.api.nvim_tabpage_is_valid(p.tab) and vim.api.nvim_buf_is_valid(p.buf)
end

local function resolve_file(arg)
  local file = (arg and arg ~= "") and arg or vim.api.nvim_buf_get_name(0)
  if file == "" then return nil, "current buffer has no file" end
  file = vim.fn.fnamemodify(vim.fn.expand(file), ":p")
  if vim.fn.filereadable(file) == 0 then return nil, "file not readable: " .. file end
  return file
end

local function filetype_ok(arg)
  if arg and arg ~= "" then return true end -- explicit path: trust the user
  local fts = M.config.filetypes
  if #fts == 0 then return true end
  return vim.tbl_contains(fts, vim.bo.filetype)
end

--- Open (or jump to) a leaf preview tab for `arg` or the current buffer.
function M.open(arg)
  if vim.fn.executable(M.config.cmd) == 0 then
    return notify("'" .. M.config.cmd .. "' not found in $PATH", vim.log.levels.ERROR)
  end
  if not filetype_ok(arg) then
    return notify("not a markdown buffer (filetype=" .. vim.bo.filetype .. ")", vim.log.levels.WARN)
  end

  if (not arg or arg == "") and M.config.save_before and vim.bo.modified then
    vim.cmd("silent write")
  end

  local file, err = resolve_file(arg)
  if not file then return notify(err, vim.log.levels.ERROR) end

  local existing = previews[file]
  if is_open(existing) then
    vim.api.nvim_set_current_tabpage(existing.tab)
    vim.cmd("startinsert")
    return
  end

  vim.cmd("tabnew")
  local tab = vim.api.nvim_get_current_tabpage()
  local win = vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_get_current_buf()
  vim.bo[buf].bufhidden = "wipe"
  make_clean(win)

  local opts = {
    cwd = vim.fn.fnamemodify(file, ":h"),
    on_exit = function()
      vim.schedule(function()
        previews[file] = nil
        if vim.api.nvim_buf_is_valid(buf) then
          -- Closing the only window of the tab closes the tab too.
          pcall(vim.api.nvim_buf_delete, buf, { force = true })
        end
      end)
    end,
  }
  local job
  if vim.fn.has("nvim-0.11") == 1 then
    opts.term = true
    job = vim.fn.jobstart(build_cmd(file), opts)
  else
    job = vim.fn.termopen(build_cmd(file), opts)
  end
  if job <= 0 then
    vim.cmd("tabclose")
    return notify("failed to start leaf", vim.log.levels.ERROR)
  end

  pcall(vim.api.nvim_buf_set_name, buf, "leaf://" .. file)
  vim.bo[buf].filetype = "leaf"
  previews[file] = { buf = buf, tab = tab }

  -- <C-q> in the preview closes it; leaf's own `q` also works.
  vim.keymap.set({ "t", "n" }, "<C-q>", function() M.close(file) end,
    { buffer = buf, desc = "Close leaf preview" })

  vim.cmd("startinsert")
end

--- Close the preview for `arg`, the current buffer's file, or the current preview tab.
function M.close(arg)
  local file
  if arg and arg ~= "" then
    file = vim.fn.fnamemodify(vim.fn.expand(arg), ":p")
  else
    local cur = vim.api.nvim_get_current_buf()
    for f, p in pairs(previews) do
      if p.buf == cur then file = f break end
    end
    file = file or resolve_file(nil)
  end
  local p = file and previews[file]
  if not is_open(p) then return notify("no preview open", vim.log.levels.WARN) end
  previews[file] = nil
  vim.api.nvim_buf_delete(p.buf, { force = true })
end

function M.toggle(arg)
  local cur = vim.api.nvim_get_current_buf()
  for _, p in pairs(previews) do
    if p.buf == cur then return M.close() end
  end
  local file = resolve_file(arg)
  if file and is_open(previews[file]) then return M.close(file) end
  M.open(arg)
end

---@param opts LeafConfig|nil
function M.setup(opts)
  M.config = vim.tbl_deep_extend("force", M.config, opts or {})
end

return M
