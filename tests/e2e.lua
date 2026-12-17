-- End-to-end test: drives the real leaf CLI inside headless Neovim.
-- Run from the repo root:
--   nvim --headless --clean -u NONE --cmd "set rtp^=." -l tests/e2e.lua
vim.cmd("runtime plugin/leaf.lua")
vim.o.columns, vim.o.lines = 120, 40
local leaf = require("leaf")
local defaults = vim.deepcopy(leaf.config)

local failures = 0
local function check(name, ok)
  io.stdout:write((ok and "ok   " or "FAIL ") .. name .. "\n")
  if not ok then failures = failures + 1 end
end
local function tabs() return #vim.api.nvim_list_tabpages() end
local function wins() return #vim.api.nvim_tabpage_list_wins(0) end
local function is_preview(buf) return vim.api.nvim_buf_get_name(buf):match("^leaf://") ~= nil end
local function preview_win()
  for _, w in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if is_preview(vim.api.nvim_win_get_buf(w)) then return w end
  end
end
local function rendered(buf)
  return vim.wait(3000, function()
    return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n"):find("Hello") ~= nil
  end)
end
local function reset(cfg)
  vim.cmd("silent! LeafClose")
  vim.wait(1000, function() return tabs() == 1 and wins() == 1 end)
  leaf.config = vim.deepcopy(defaults)
  if cfg then leaf.setup(cfg) end
end

local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
local md = dir .. "/test.md"
vim.fn.writefile({ "# Hello", "", "Some **bold** text." }, md)
vim.cmd("edit " .. md)
vim.bo.filetype = "markdown"
local src = vim.api.nvim_get_current_win()

-- ── tab mode (default) ────────────────────────────────────────────────
vim.cmd("LeafPreview")
local buf = vim.api.nvim_get_current_buf()
check("tab: opens a new tab", tabs() == 2)
check("tab: preview is a terminal", vim.bo[buf].buftype == "terminal")
check("tab: window is clean", not vim.wo.number and vim.wo.signcolumn == "no")
check("tab: leaf rendered the markdown", rendered(buf))
vim.cmd("tabprevious | LeafPreview")
check("tab: re-open reuses the preview", tabs() == 2 and vim.api.nvim_get_current_buf() == buf)
vim.cmd("LeafToggle")
check("tab: toggle closes the preview", vim.wait(1000, function() return tabs() == 1 end))
vim.cmd("LeafPreview")
vim.wait(800)
vim.api.nvim_chan_send(vim.bo.channel, "q")
check("tab: pressing q in leaf closes the tab", vim.wait(2000, function() return tabs() == 1 end))

-- ── split mode, each direction ────────────────────────────────────────
local function pos(w) return vim.fn.win_screenpos(w) end -- { row, col }
local expect = {
  right = function(p, s) return p[2] > s[2] and p[1] == s[1] end,
  left = function(p, s) return p[2] < s[2] and p[1] == s[1] end,
  above = function(p, s) return p[1] < s[1] and p[2] == s[2] end,
  below = function(p, s) return p[1] > s[1] and p[2] == s[2] end,
}
for _, d in ipairs({ "right", "left", "above", "below" }) do
  reset({ mode = "split", split = { direction = d } })
  vim.api.nvim_set_current_win(src)
  vim.cmd("LeafPreview")
  local w = preview_win()
  check("split " .. d .. ": same tab, two windows", tabs() == 1 and wins() == 2 and w ~= nil)
  check("split " .. d .. ": placed " .. d, w and expect[d](pos(w), pos(src)))
  check("split " .. d .. ": preview focused", w and vim.api.nvim_get_current_win() == w)
end
check("split below: leaf rendered", rendered(vim.api.nvim_win_get_buf(preview_win())))

reset({ mode = "split", split = { direction = "right", size = 0.3 } })
vim.api.nvim_set_current_win(src)
local total = vim.api.nvim_win_get_width(src)
vim.cmd("LeafPreview")
check("split: size 0.3 -> ~30% width", math.abs(vim.api.nvim_win_get_width(preview_win()) - math.floor(total * 0.3)) <= 1)
vim.cmd("LeafToggle")
check("split: toggle from preview closes it, source stays", vim.wait(1000, function() return wins() == 1 end)
  and vim.api.nvim_win_is_valid(src))

reset({ mode = "split", split = { focus = false } })
vim.api.nvim_set_current_win(src)
vim.cmd("LeafPreview")
check("split: focus=false keeps cursor in source", vim.api.nvim_get_current_win() == src and wins() == 2)
vim.cmd("LeafToggle")
check("split: toggle from source closes it", vim.wait(1000, function() return wins() == 1 end))

reset({ mode = "split", split = { direction = "top" } })
vim.api.nvim_set_current_win(src)
vim.cmd("LeafPreview")
check("split: 'top' alias opens above", preview_win() and expect.above(pos(preview_win()), pos(src)))

-- ── per-command layout overrides config ───────────────────────────────
reset() -- default mode = tab
vim.api.nvim_set_current_win(src)
vim.cmd("LeafPreview left")
check(":LeafPreview left overrides tab mode", tabs() == 1 and preview_win() and expect.left(pos(preview_win()), pos(src)))
reset({ mode = "split" })
vim.api.nvim_set_current_win(src)
vim.cmd("LeafToggle tab " .. vim.fn.fnameescape(md))
check(":LeafToggle tab <file> overrides split mode", tabs() == 2)

reset()
local msgs = {}
local orig = vim.notify
vim.notify = function(m) table.insert(msgs, m) end
leaf.open(nil, { layout = "diagonal" })
vim.notify = orig
check("unknown layout is reported, nothing opened", #msgs == 1 and msgs[1]:find("unknown layout") and tabs() == 1 and wins() == 1)

vim.fn.delete(dir, "rf")
io.stdout:write(failures == 0 and "\nALL PASSED\n" or ("\n" .. failures .. " FAILED\n"))
os.exit(failures == 0 and 0 or 1)
