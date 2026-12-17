-- Tests for the ANSI → (lines, spans) conversion.
-- Run from the repo root:
--   nvim --headless --clean -u NONE --cmd "set rtp^=." -l tests/ansi.lua
local ansi = require("leaf.ansi")

local failures = 0
local function check(name, ok)
  io.stdout:write((ok and "ok   " or "FAIL ") .. name .. "\n")
  if not ok then failures = failures + 1 end
end
local E = "\27["

local lines, spans = ansi.parse({ "plain text" })
check("plain text passes through without spans", lines[1] == "plain text" and #spans == 0)

lines, spans = ansi.parse({ E .. "38;2;140;190;255;1mTitle" .. E .. "0m" .. E .. "0m" })
check("truecolor + bold: text stripped", lines[1] == "Title")
check("truecolor + bold: one span over the text", #spans == 1 and spans[1][2] == 0 and spans[1][3] == 5)
check("truecolor + bold: style", spans[1][4].fg == "#8cbeff" and spans[1][4].bold == true)

lines, spans = ansi.parse({ "a " .. E .. "1mb" .. E .. "22m c" })
check("bold turned off by 22", lines[1] == "a b c" and #spans == 1 and spans[1][2] == 2 and spans[1][3] == 3)

lines, spans = ansi.parse({ E .. "38;5;196mred" .. E .. "39m " .. E .. "31mx" .. E .. "m" })
check("256-color index 196", spans[1][4].fg == "#ff0000")
check("basic color 31 and bare reset", #spans == 2 and spans[2][4].fg ~= nil and lines[1] == "red x")

lines, spans = ansi.parse({ E .. "3mit" .. E .. "4mal" .. E .. "0m" })
check("styles accumulate", #spans == 2 and spans[2][4].italic and spans[2][4].underline)

lines, spans = ansi.parse({ E .. "1mab" .. E .. "1mcd" .. E .. "0m" })
check("adjacent identical spans merge", #spans == 1 and spans[1][3] == 4)

lines, spans = ansi.parse({ "\27]8;;https://example.com\27\\link\27]8;;\27\\ " .. E .. "2Kok" })
check("OSC hyperlinks and other CSI are stripped", lines[1] == "link ok")

lines, spans = ansi.parse({ E .. "1m══" .. E .. "0m!" })
check("columns are byte offsets (multibyte)", lines[1] == "══!" and spans[1][3] == #"══")

lines, spans = ansi.parse({ E .. "1mstart", "continues" .. E .. "0m" })
check("style carries across lines", #spans == 2 and spans[2][1] == 1 and spans[2][4].bold)

local g1 = ansi.group({ fg = "#112233", bold = true }, true)
local g2 = ansi.group({ fg = "#112233", bold = true }, false)
local hl1 = vim.api.nvim_get_hl(0, { name = g1 })
local hl2 = vim.api.nvim_get_hl(0, { name = g2 })
check("group with colors sets fg", hl1.fg == 0x112233 and hl1.bold)
check("group without colors keeps only attributes", hl2.fg == nil and hl2.bold)
check("unstyled span gets no group", ansi.group({ fg = "#112233" }, false) == nil)

io.stdout:write(failures == 0 and "\nALL PASSED\n" or ("\n" .. failures .. " FAILED\n"))
os.exit(failures == 0 and 0 or 1)
