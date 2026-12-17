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
  for _, t in ipairs(vim.api.nvim_list_tabpages()) do
    for _, w in ipairs(vim.api.nvim_tabpage_list_wins(t)) do
      if is_preview(vim.api.nvim_win_get_buf(w)) then return w end
    end
  end
end
local function text(buf) return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n") end
local function wait_text(buf, pat)
  return vim.wait(3000, function()
    return vim.api.nvim_buf_is_valid(buf) and text(buf):find(pat) ~= nil
  end, 10)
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
vim.fn.writefile({
  "# Hello", "", "Some **bold** text.", "",
  "```lua", "local x = 1", "```", "",
  "line a", "", "line b", "", "line c", "", "line d",
}, md)
vim.cmd("edit " .. md)
vim.bo.filetype = "markdown"
local src = vim.api.nvim_get_current_win()
local srcbuf = vim.api.nvim_get_current_buf()

-- ── buffer renderer (default): a native Neovim buffer ─────────────────
vim.cmd("LeafPreview")
local buf = vim.api.nvim_get_current_buf()
check("buffer: opens in a new tab", tabs() == 2)
check("buffer: leaf rendered the markdown", wait_text(buf, "Hello"))
check("buffer: is a normal (nofile) buffer, not a terminal", vim.bo[buf].buftype == "nofile")
check("buffer: read-only", vim.bo[buf].modifiable == false)
check("buffer: filetype is leaf", vim.bo[buf].filetype == "leaf")
check("buffer: window is clean", not vim.wo.number and vim.wo.signcolumn == "no")
check("buffer: no escape codes left", not text(buf):find("\27", 1, true))
check("buffer: markup rendered (no ** left)", not text(buf):find("**", 1, true) and text(buf):find("bold"))

local marks = vim.api.nvim_buf_get_extmarks(buf, require("leaf.buffer").ns, 0, -1, { details = true })
local bold_hl = false
for _, m in ipairs(marks) do
  local line = vim.api.nvim_buf_get_lines(buf, m[2], m[2] + 1, false)[1]
  if line:sub(m[3] + 1, m[4].end_col) == "bold" then
    bold_hl = vim.api.nvim_get_hl(0, { name = m[4].hl_group }).bold == true
  end
end
check("buffer: leaf's colors/styles applied as highlights", #marks > 0 and bold_hl)

-- Neovim's own keys work in the preview.
vim.cmd("normal! gg")
vim.fn.search("line c")
check("buffer: / search and motions work", vim.api.nvim_get_current_line():find("line c") ~= nil)
local cursor = vim.api.nvim_win_get_cursor(0)

-- Live: unsaved edits in the source show up, scroll position is kept.
vim.api.nvim_buf_set_lines(srcbuf, 2, 3, false, { "Some **LIVE** edit." })
vim.api.nvim_exec_autocmds("TextChanged", { buffer = srcbuf })
check("buffer: unsaved edit re-renders live", wait_text(buf, "LIVE"))
check("buffer: cursor position kept across re-render", vim.deep_equal(vim.api.nvim_win_get_cursor(0), cursor))
check("buffer: source not saved by the preview", vim.bo[srcbuf].modified)

-- Re-render on resize. leaf caps its own content width, so check that the
-- code block's box shrinks to fit a narrower window. Headless Neovim has no
-- screen and never emits WinResized, so fire it like a real UI would.
local function box_width()
  for _, l in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
    if l:find("┌") then return vim.fn.strdisplaywidth(l) end
  end
end
reset({ mode = "split" })
vim.api.nvim_set_current_win(src)
vim.cmd("LeafPreview")
buf = vim.api.nvim_get_current_buf()
wait_text(buf, "LIVE")
local pw = preview_win()
local w1 = box_width() or 0
local narrow = math.max(20, math.min(w1, vim.api.nvim_win_get_width(pw)) - 10)
vim.api.nvim_win_set_width(pw, narrow)
vim.api.nvim_exec_autocmds("WinResized", {})
check("buffer: re-renders to the new width on resize",
  vim.wait(2000, function() return (box_width() or 0) <= narrow end, 10) and w1 > narrow)

vim.api.nvim_feedkeys("q", "xt", false)
check("buffer: q closes the preview", vim.wait(1000, function() return wins() == 1 end))

reset({ colors = false })
vim.cmd("LeafPreview")
buf = vim.api.nvim_get_current_buf()
wait_text(buf, "Hello")
marks = vim.api.nvim_buf_get_extmarks(buf, require("leaf.buffer").ns, 0, -1, { details = true })
local any_fg = false
for _, m in ipairs(marks) do
  if vim.api.nvim_get_hl(0, { name = m[4].hl_group }).fg then any_fg = true end
end
check("buffer: colors=false keeps only attributes", #marks > 0 and not any_fg)

reset({ keys = { close = false } })
vim.cmd("LeafPreview")
check("buffer: keys.close=false maps nothing", vim.fn.maparg("q", "n") == "")

-- ── terminal renderer: the interactive leaf TUI ───────────────────────
vim.api.nvim_buf_call(srcbuf, function() vim.cmd("silent write") end)
reset({ renderer = "terminal" })
vim.api.nvim_set_current_win(src)
vim.cmd("LeafPreview")
buf = vim.api.nvim_get_current_buf()
check("terminal: preview is a terminal", vim.bo[buf].buftype == "terminal")
check("terminal: leaf rendered the markdown", wait_text(buf, "Hello"))
vim.wait(300)
vim.api.nvim_chan_send(vim.bo.channel, "q")
check("terminal: pressing q in leaf closes the tab", vim.wait(2000, function() return tabs() == 1 end))

-- ── layouts ───────────────────────────────────────────────────────────
reset()
vim.cmd("LeafPreview")
buf = vim.api.nvim_get_current_buf()
vim.cmd("tabprevious | LeafPreview")
check("tab: re-open reuses the preview", tabs() == 2 and vim.api.nvim_get_current_buf() == buf)
vim.cmd("LeafToggle")
check("tab: toggle closes the preview", vim.wait(1000, function() return tabs() == 1 end))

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
  check("split " .. d .. ": same tab, placed " .. d,
    tabs() == 1 and wins() == 2 and w and expect[d](pos(w), pos(src)))
  check("split " .. d .. ": preview focused", w and vim.api.nvim_get_current_win() == w)
end

reset({ mode = "split", split = { direction = "right", size = 0.3 } })
vim.api.nvim_set_current_win(src)
local total = vim.api.nvim_win_get_width(src)
vim.cmd("LeafPreview")
check("split: size 0.3 -> ~30% width",
  math.abs(vim.api.nvim_win_get_width(preview_win()) - math.floor(total * 0.3)) <= 1)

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

reset()
vim.api.nvim_set_current_win(src)
vim.cmd("LeafPreview left")
check(":LeafPreview left overrides tab mode",
  tabs() == 1 and preview_win() and expect.left(pos(preview_win()), pos(src)))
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
check("unknown layout is reported, nothing opened",
  #msgs == 1 and msgs[1]:find("unknown layout") and tabs() == 1 and wins() == 1)

vim.fn.delete(dir, "rf")
io.stdout:write(failures == 0 and "\nALL PASSED\n" or ("\n" .. failures .. " FAILED\n"))
os.exit(failures == 0 and 0 or 1)
