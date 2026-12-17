-- Minimal ANSI SGR parser: turns leaf's `--inline ansi` output into plain
-- lines plus highlight spans that Neovim can apply with extmarks.
local M = {}

local BASE16 = {
  "#000000", "#cd0000", "#00cd00", "#cdcd00", "#0000ee", "#cd00cd", "#00cdcd", "#e5e5e5",
  "#7f7f7f", "#ff0000", "#00ff00", "#ffff00", "#5c5cff", "#ff00ff", "#00ffff", "#ffffff",
}

local function hex(r, g, b)
  return string.format("#%02x%02x%02x", r or 0, g or 0, b or 0)
end

-- Colors 0-15 follow the user's terminal palette when Neovim exposes one.
local function basic(n)
  return vim.g["terminal_color_" .. n] or BASE16[n + 1]
end

local function xterm256(n)
  if not n then return nil end
  if n < 16 then return basic(n) end
  if n < 232 then
    local steps = { 0, 95, 135, 175, 215, 255 }
    n = n - 16
    return hex(steps[math.floor(n / 36) + 1], steps[math.floor(n / 6) % 6 + 1], steps[n % 6 + 1])
  end
  local v = 8 + (n - 232) * 10
  return hex(v, v, v)
end

-- Read an extended color (`38;5;n` or `38;2;r;g;b`) starting at params[i].
-- Returns the color and the index of the last parameter consumed.
local function extended(params, i)
  if params[i + 1] == 5 then return xterm256(params[i + 2]), i + 2 end
  if params[i + 1] == 2 then return hex(params[i + 2], params[i + 3], params[i + 4]), i + 4 end
  return nil, i
end

local function apply_sgr(st, params)
  if #params == 0 then params = { 0 } end
  local i = 1
  while i <= #params do
    local p = params[i]
    if p == 0 then
      for k in pairs(st) do st[k] = nil end
    elseif p == 1 then st.bold = true
    elseif p == 3 then st.italic = true
    elseif p == 4 then st.underline = true
    elseif p == 7 then st.reverse = true
    elseif p == 9 then st.strikethrough = true
    elseif p == 21 or p == 22 then st.bold = nil
    elseif p == 23 then st.italic = nil
    elseif p == 24 then st.underline = nil
    elseif p == 27 then st.reverse = nil
    elseif p == 29 then st.strikethrough = nil
    elseif p >= 30 and p <= 37 then st.fg = basic(p - 30)
    elseif p >= 90 and p <= 97 then st.fg = basic(p - 90 + 8)
    elseif p == 39 then st.fg = nil
    elseif p >= 40 and p <= 47 then st.bg = basic(p - 40)
    elseif p >= 100 and p <= 107 then st.bg = basic(p - 100 + 8)
    elseif p == 49 then st.bg = nil
    elseif p == 38 then st.fg, i = extended(params, i)
    elseif p == 48 then st.bg, i = extended(params, i)
    end
    i = i + 1
  end
end

local function parse_params(s)
  if s == "" then return {} end
  local out = {}
  for part in (s:gsub(":", ";") .. ";"):gmatch("([^;]*);") do
    out[#out + 1] = tonumber(part) or 0
  end
  return out
end

---@class LeafSpan
---@field [1] integer  0-based line
---@field [2] integer  0-based start byte
---@field [3] integer  end byte (exclusive)
---@field [4] table    style: fg, bg, bold, italic, underline, strikethrough, reverse

--- Strip ANSI escapes from `raw_lines`.
---@param raw_lines string[]
---@return string[] lines, LeafSpan[] spans
function M.parse(raw_lines)
  local lines, spans = {}, {}
  local st = {}
  for lnum, raw in ipairs(raw_lines) do
    local out, pos, col = {}, 1, 0
    local function emit(text)
      if text == "" then return end
      if next(st) ~= nil then
        local last = spans[#spans]
        -- Merge with the previous span when the style is unchanged.
        if last and last[1] == lnum - 1 and last[3] == col and vim.deep_equal(last[4], st) then
          last[3] = col + #text
        else
          spans[#spans + 1] = { lnum - 1, col, col + #text, vim.deepcopy(st) }
        end
      end
      out[#out + 1] = text
      col = col + #text
    end
    while true do
      local s = raw:find("\27", pos, true)
      if not s then
        emit(raw:sub(pos))
        break
      end
      emit(raw:sub(pos, s - 1))
      local params, after = raw:match("^%[([%d;:]*)m()", s + 1)
      if params then
        apply_sgr(st, parse_params(params))
        pos = after
      else
        -- Any other CSI sequence, or an OSC (e.g. hyperlinks): drop it.
        pos = raw:match("^%[[%d;:?]*[%a@`~]()", s + 1)
          or raw:match("^%].-\27\\()", s + 1)
          or raw:match("^%].-\7()", s + 1)
          or s + 1
      end
    end
    lines[lnum] = table.concat(out)
  end
  return lines, spans
end

-- name -> nvim_set_hl spec, so groups can be restored after :colorscheme
local defined = {}

--- Highlight group for a span style. `colors = false` keeps only text
--- attributes so the user's colorscheme decides the colors.
---@return string|nil
function M.group(style, colors)
  local spec = {
    bold = style.bold, italic = style.italic, underline = style.underline,
    strikethrough = style.strikethrough, reverse = style.reverse,
  }
  if colors then
    spec.fg, spec.bg = style.fg, style.bg
  end
  if next(spec) == nil then return nil end
  local name = ("LeafAnsi_%s_%s_%s%s%s%s%s"):format(
    spec.fg and spec.fg:sub(2) or "x", spec.bg and spec.bg:sub(2) or "x",
    spec.bold and "b" or "", spec.italic and "i" or "", spec.underline and "u" or "",
    spec.strikethrough and "s" or "", spec.reverse and "r" or "")
  if not defined[name] then
    defined[name] = spec
    vim.api.nvim_set_hl(0, name, spec)
  end
  return name
end

vim.api.nvim_create_autocmd("ColorScheme", {
  group = vim.api.nvim_create_augroup("leaf_ansi", { clear = true }),
  callback = function()
    for name, spec in pairs(defined) do vim.api.nvim_set_hl(0, name, spec) end
  end,
})

return M
