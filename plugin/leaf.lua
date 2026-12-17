if vim.g.loaded_leaf then return end
vim.g.loaded_leaf = true

local LAYOUTS = { "tab", "split", "right", "left", "above", "below", "top", "bottom" }

-- ":LeafPreview [layout] [file]" -> file, layout
local function parse(args)
  local first, rest = args:match("^(%S+)%s*(.*)$")
  if first and vim.tbl_contains(LAYOUTS, first) then return rest, first end
  return args, nil
end

local function complete(lead, line)
  local before = line:sub(1, #line - #lead)
  local word_count = #vim.split(vim.trim(before), "%s+")
  local items = {}
  if word_count == 1 then -- only the command name so far: layouts are allowed
    items = vim.tbl_filter(function(l) return vim.startswith(l, lead) end, LAYOUTS)
  end
  return vim.list_extend(items, vim.fn.getcompletion(lead, "file"))
end

local function cmd(name, fn, desc, with_layout)
  vim.api.nvim_create_user_command(name, function(o)
    if with_layout then
      local file, layout = parse(o.args)
      require("leaf")[fn](file, { layout = layout })
    else
      require("leaf")[fn](o.args)
    end
  end, { nargs = "*", complete = with_layout and complete or "file", desc = desc })
end

cmd("LeafPreview", "open", "Preview markdown with leaf", true)
cmd("LeafToggle", "toggle", "Toggle the leaf preview", true)
cmd("LeafClose", "close", "Close the leaf preview", false)

-- <Plug> mappings so users can bind their own keys without calling setup().
local function plug(name, fn, layout, desc)
  vim.keymap.set("n", "<Plug>(" .. name .. ")", function()
    require("leaf")[fn](nil, { layout = layout })
  end, { desc = desc })
end

plug("leaf-preview", "open", nil, "Leaf: preview markdown")
plug("leaf-toggle", "toggle", nil, "Leaf: toggle preview")
plug("leaf-close", "close", nil, "Leaf: close preview")
for _, l in ipairs({ "tab", "right", "left", "above", "below" }) do
  plug("leaf-preview-" .. l, "open", l, "Leaf: preview (" .. l .. ")")
end
