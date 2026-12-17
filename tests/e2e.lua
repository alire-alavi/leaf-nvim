-- End-to-end test: drives the real leaf CLI inside headless Neovim.
-- Run from the repo root:
--   nvim --headless --clean -u NONE --cmd "set rtp^=." -l tests/e2e.lua
vim.cmd("runtime plugin/leaf.lua")
vim.o.columns, vim.o.lines = 80, 24

local failures = 0
local function check(name, ok)
  io.stdout:write((ok and "ok   " or "FAIL ") .. name .. "\n")
  if not ok then failures = failures + 1 end
end
local function tabs() return #vim.api.nvim_list_tabpages() end

local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
local md = dir .. "/test.md"
vim.fn.writefile({ "# Hello", "", "Some **bold** text." }, md)
vim.cmd("edit " .. md)
vim.bo.filetype = "markdown"

vim.cmd("LeafPreview")
local buf = vim.api.nvim_get_current_buf()
local rendered = vim.wait(3000, function()
  return table.concat(vim.api.nvim_buf_get_lines(buf, 0, -1, false), "\n"):find("Hello") ~= nil
end)
check("opens a new tab", tabs() == 2)
check("preview is a terminal", vim.bo[buf].buftype == "terminal")
check("window is clean", not vim.wo.number and vim.wo.signcolumn == "no")
check("leaf rendered the markdown", rendered)

vim.cmd("tabprevious | LeafPreview")
check("re-open reuses the tab", tabs() == 2 and vim.api.nvim_get_current_buf() == buf)

vim.cmd("LeafToggle")
check("toggle closes the preview", vim.wait(1000, function() return tabs() == 1 end))

vim.cmd("LeafPreview")
vim.wait(800)
vim.api.nvim_chan_send(vim.bo.channel, "q")
check("pressing q in leaf closes the tab", vim.wait(2000, function() return tabs() == 1 end))

vim.fn.delete(dir, "rf")
os.exit(failures == 0 and 0 or 1)
