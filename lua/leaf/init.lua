local M = {}

---@alias LeafDirection "right"|"left"|"above"|"below"|"top"|"bottom"
---@alias LeafLayout "tab"|"split"|LeafDirection

---@class LeafSplitConfig
---@field direction LeafDirection  side of the current window to open on
---@field size number               fraction of the current window (< 1) or columns/rows (>= 1)
---@field focus boolean             move the cursor into the preview

---@class LeafConfig
---@field renderer "buffer"|"terminal"  native Neovim buffer, or the interactive leaf TUI
---@field mode "tab"|"split"    default layout: a new tab, or a split in the current tab
---@field split LeafSplitConfig
---@field live boolean          buffer: re-render while typing (otherwise on :write)
---@field debounce_ms integer   buffer: delay before a live re-render
---@field colors boolean        buffer: use leaf's colors (false = attributes only, your colorscheme's colors)
---@field keys {close: string|false}  buffer-local keys in the preview
---@field cmd string            leaf executable
---@field theme string|nil      --theme <NAME>
---@field width integer|nil     maximum render width
---@field extra_args string[]   extra CLI args
---@field filetypes string[]    filetypes allowed to preview ({} = any)
---@field watch boolean         terminal: pass --watch so leaf reloads on save
---@field save_before boolean   terminal: write a modified buffer before opening
M.config = {
  renderer = "buffer",
  mode = "tab",
  split = {
    direction = "right",
    size = 0.5,
    focus = true,
  },
  live = true,
  debounce_ms = 150,
  colors = true,
  keys = { close = "q" },
  cmd = "leaf",
  theme = nil,
  width = nil,
  extra_args = {},
  filetypes = { "markdown", "markdown.mdx", "mdx" },
  watch = true,
  save_before = true,
}

--- Every value accepted as a layout (config `mode`, command argument, `opts.layout`).
M.layouts = { "tab", "split", "right", "left", "above", "below", "top", "bottom" }

local DIRECTION_ALIAS = { top = "above", bottom = "below" }
local DIRECTIONS = { right = true, left = true, above = true, below = true }

-- source file path -> { buf = integer }
local previews = {}

local function notify(msg, level)
  vim.notify("[leaf] " .. msg, level or vim.log.levels.INFO)
end

local function normalize_direction(d)
  d = DIRECTION_ALIAS[d] or d
  return DIRECTIONS[d] and d or nil
end

--- Turn a layout name into (mode, direction). Returns nil for unknown names.
---@param layout LeafLayout|nil  nil = use config
local function resolve_layout(layout)
  layout = layout or M.config.mode
  if layout == "tab" then return "tab" end
  if layout == "split" then return "split", normalize_direction(M.config.split.direction) end
  local d = normalize_direction(layout)
  if d then return "split", d end
  return nil
end

-- Strip editor chrome from the preview window. Runs before `filetype=leaf`
-- is set, so a `FileType leaf` autocmd can override any of these.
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

local function preview_win(p)
  if not (p and vim.api.nvim_buf_is_valid(p.buf)) then return nil end
  return vim.fn.win_findbuf(p.buf)[1]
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

-- Open a window showing `buf` for the given layout and make it current.
local function open_window(buf, mode, direction)
  if mode == "tab" then
    vim.cmd("tab sbuffer " .. buf)
    return vim.api.nvim_get_current_win()
  end
  local vertical = direction == "right" or direction == "left"
  local total = vertical and vim.api.nvim_win_get_width(0) or vim.api.nvim_win_get_height(0)
  local size = M.config.split.size
  local n = size < 1 and math.floor(total * size) or math.floor(size)
  n = math.max(1, math.min(n, total - 1))
  local cfg = { split = direction, win = 0 }
  cfg[vertical and "width" or "height"] = n
  return vim.api.nvim_open_win(buf, true, cfg)
end

--- Open (or jump to) a leaf preview for `arg` or the current buffer.
---@param arg string|nil           file path; nil/"" = current buffer
---@param opts {layout: LeafLayout}|nil
function M.open(arg, opts)
  opts = opts or {}
  local cfg = M.config
  local terminal = cfg.renderer == "terminal"
  if vim.fn.executable(cfg.cmd) == 0 then
    return notify("'" .. cfg.cmd .. "' not found in $PATH", vim.log.levels.ERROR)
  end
  local mode, direction = resolve_layout(opts.layout)
  if not mode or (mode == "split" and not direction) then
    return notify("unknown layout '" .. tostring(opts.layout or cfg.mode) .. "' (expected one of: "
      .. table.concat(M.layouts, ", ") .. ")", vim.log.levels.ERROR)
  end
  if not filetype_ok(arg) then
    return notify("not a markdown buffer (filetype=" .. vim.bo.filetype .. ")", vim.log.levels.WARN)
  end

  -- The terminal renderer reads the file from disk; the buffer renderer
  -- renders unsaved edits directly.
  if terminal and (not arg or arg == "") and cfg.save_before and vim.bo.modified then
    vim.cmd("silent write")
  end

  local file, err = resolve_file(arg)
  if not file then return notify(err, vim.log.levels.ERROR) end

  local existing = preview_win(previews[file])
  if existing then
    vim.api.nvim_set_current_win(existing)
    if vim.bo[previews[file].buf].buftype == "terminal" then vim.cmd("startinsert") end
    return
  end

  local source_win = vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  local win = open_window(buf, mode, direction)
  make_clean(win)
  pcall(vim.api.nvim_buf_set_name, buf, "leaf://" .. file)

  if terminal then
    if not require("leaf.terminal").start(file, buf, cfg) then
      pcall(vim.api.nvim_buf_delete, buf, { force = true })
      return notify("failed to start leaf", vim.log.levels.ERROR)
    end
  else
    require("leaf.buffer").attach(file, buf, cfg)
  end

  previews[file] = { buf = buf }
  vim.api.nvim_create_autocmd("BufWipeout", {
    buffer = buf,
    once = true,
    callback = function()
      if previews[file] and previews[file].buf == buf then previews[file] = nil end
    end,
  })

  local function close() M.close(file) end
  if cfg.keys.close then
    vim.keymap.set("n", cfg.keys.close, close, { buffer = buf, nowait = true, desc = "Close leaf preview" })
  end
  if terminal then
    vim.keymap.set("t", "<C-q>", close, { buffer = buf, desc = "Close leaf preview" })
  end

  vim.bo[buf].filetype = "leaf"

  if mode == "split" and not cfg.split.focus then
    vim.api.nvim_set_current_win(source_win)
  elseif terminal then
    vim.cmd("startinsert")
  end
end

--- Close the preview for `arg`, the current buffer's file, or the current preview.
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
  if not (p and vim.api.nvim_buf_is_valid(p.buf)) then
    return notify("no preview open", vim.log.levels.WARN)
  end
  previews[file] = nil
  vim.api.nvim_buf_delete(p.buf, { force = true })
end

---@param arg string|nil
---@param opts {layout: LeafLayout}|nil
function M.toggle(arg, opts)
  local cur = vim.api.nvim_get_current_buf()
  for _, p in pairs(previews) do
    if p.buf == cur then return M.close() end
  end
  local file = resolve_file(arg)
  local p = file and previews[file]
  if p and vim.api.nvim_buf_is_valid(p.buf) then return M.close(file) end
  M.open(arg, opts)
end

---@param opts LeafConfig|nil
function M.setup(opts)
  M.config = vim.tbl_deep_extend("force", M.config, opts or {})
  local c = M.config
  if c.renderer ~= "buffer" and c.renderer ~= "terminal" then
    notify("invalid renderer '" .. tostring(c.renderer) .. "' (expected 'buffer' or 'terminal')", vim.log.levels.ERROR)
  end
  if c.mode ~= "tab" and c.mode ~= "split" then
    notify("invalid mode '" .. tostring(c.mode) .. "' (expected 'tab' or 'split')", vim.log.levels.ERROR)
  end
  if not normalize_direction(c.split.direction) then
    notify("invalid split.direction '" .. tostring(c.split.direction)
      .. "' (expected right, left, above/top or below/bottom)", vim.log.levels.ERROR)
  end
end

return M
