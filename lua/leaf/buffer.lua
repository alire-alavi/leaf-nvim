-- Native renderer: leaf renders (`--inline ansi:<width>`), Neovim displays the
-- result in a normal read-only buffer, so every Neovim key and option applies.
local ansi = require("leaf.ansi")

local M = {}
M.ns = vim.api.nvim_create_namespace("leaf")

local function norm(path)
  return vim.fn.fnamemodify(path, ":p")
end

-- Loaded buffer editing `file`, if any.
local function source_buf(file)
  for _, b in ipairs(vim.api.nvim_list_bufs()) do
    local name = vim.api.nvim_buf_get_name(b)
    if vim.api.nvim_buf_is_loaded(b) and name ~= "" and norm(name) == file then
      return b
    end
  end
end

local function set_content(buf, lines, spans, colors)
  -- Keep the scroll/cursor position of every window showing the preview.
  local views = {}
  for _, w in ipairs(vim.fn.win_findbuf(buf)) do
    views[w] = vim.api.nvim_win_call(w, vim.fn.winsaveview)
  end
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.bo[buf].modified = false
  vim.api.nvim_buf_clear_namespace(buf, M.ns, 0, -1)
  for _, s in ipairs(spans) do
    local group = ansi.group(s[4], colors)
    if group then
      pcall(vim.api.nvim_buf_set_extmark, buf, M.ns, s[1], s[2], { end_col = s[3], hl_group = group })
    end
  end
  for w, view in pairs(views) do
    if vim.api.nvim_win_is_valid(w) then
      vim.api.nvim_win_call(w, function() vim.fn.winrestview(view) end)
    end
  end
end

--- Render `file` into the preview buffer `buf` and keep it up to date.
---@param file string   absolute path of the markdown file
---@param buf integer   preview buffer
---@param cfg LeafConfig
---@return fun() render  re-render now
function M.attach(file, buf, cfg)
  vim.bo[buf].modifiable = false
  vim.bo[buf].swapfile = false

  local generation = 0
  local last_error
  local timer = assert(vim.uv.new_timer())
  local group = vim.api.nvim_create_augroup("leaf_preview_" .. buf, { clear = true })

  local function width()
    local w = vim.fn.win_findbuf(buf)[1]
    if not w then return nil end
    local n = vim.api.nvim_win_get_width(w)
    if cfg.width then n = math.min(n, cfg.width) end
    return math.max(20, n)
  end

  local function render()
    local w = width()
    if not w or not vim.api.nvim_buf_is_valid(buf) then return end
    generation = generation + 1
    local mine = generation

    -- Render the live buffer when the file is open, so unsaved edits show.
    local input
    local src = source_buf(file)
    if src then
      input = table.concat(vim.api.nvim_buf_get_lines(src, 0, -1, false), "\n") .. "\n"
    elseif vim.fn.filereadable(file) == 1 then
      input = table.concat(vim.fn.readfile(file), "\n") .. "\n"
    else
      input = ""
    end
    if not input:find("%S") then
      return set_content(buf, {}, {}, cfg.colors)
    end

    local cmd = { cfg.cmd, "--inline", "ansi:" .. w }
    if cfg.theme then vim.list_extend(cmd, { "--theme", cfg.theme }) end
    vim.list_extend(cmd, cfg.extra_args)

    vim.system(cmd, { stdin = input, cwd = vim.fn.fnamemodify(file, ":h"), text = true }, function(res)
      vim.schedule(function()
        -- Drop stale results: a newer render was started meanwhile.
        if mine ~= generation or not vim.api.nvim_buf_is_valid(buf) then return end
        if res.code ~= 0 then
          local msg = vim.trim(res.stderr ~= "" and res.stderr or res.stdout)
          if msg ~= last_error then
            last_error = msg
            vim.notify("[leaf] render failed: " .. msg, vim.log.levels.ERROR)
          end
          return
        end
        last_error = nil
        local raw = vim.split(res.stdout, "\n", { plain = true })
        if raw[#raw] == "" then raw[#raw] = nil end
        local lines, spans = ansi.parse(raw)
        set_content(buf, lines, spans, cfg.colors)
      end)
    end)
  end

  local function schedule(delay)
    timer:stop()
    timer:start(delay, 0, vim.schedule_wrap(render))
  end

  local function is_source(b)
    local name = vim.api.nvim_buf_get_name(b)
    return name ~= "" and norm(name) == file
  end

  vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI", "BufWritePost", "FileChangedShellPost" }, {
    group = group,
    callback = function(args)
      if not is_source(args.buf) then return end
      if args.event == "BufWritePost" or args.event == "FileChangedShellPost" then
        schedule(0)
      elseif cfg.live then
        schedule(cfg.debounce_ms)
      end
    end,
  })

  -- leaf wraps to a fixed width, so re-render when the preview's width changes.
  local last_width
  local function on_resize()
    local w = width()
    if w and w ~= last_width then
      last_width = w
      schedule(30)
    end
  end
  vim.api.nvim_create_autocmd({ "WinResized", "VimResized" }, { group = group, callback = on_resize })
  vim.api.nvim_create_autocmd("BufWinEnter", { group = group, buffer = buf, callback = on_resize })

  vim.api.nvim_create_autocmd("BufWipeout", {
    group = group,
    buffer = buf,
    once = true,
    callback = function()
      timer:stop()
      if not timer:is_closing() then timer:close() end
      pcall(vim.api.nvim_del_augroup_by_id, group)
    end,
  })

  last_width = width()
  render()
  return render
end

return M
