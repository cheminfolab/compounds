-- compounds-analytics-json.lua — JSON reader for the analytics-json module
-- Reads a JSON file of format version 1 (1D NMR), checks it and translates it
-- into one line of `analytics` commands per technique. Results go to TeX
-- through \compoundsAnalyticsJsonBegin, \compoundsAnalyticsJsonPut,
-- \compoundsAnalyticsJsonErr and \compoundsAnalyticsJsonFileErr.
-- Zero global writes; files are opened only through compounds-fileio.lua.

local open_checked = require("compounds-fileio").open_checked

local M = {}

local FORMAT_VERSION = 1

-- ---------------------------------------------------------------------------
-- Output to TeX (catcode table -2: characters as "other", spaces as spaces)
-- ---------------------------------------------------------------------------

local function emit(cs, ...)
  tex.sprint("\\" .. cs)
  for _, arg in ipairs({ ... }) do
    tex.sprint("{")
    tex.cprint(-2, tostring(arg))
    tex.sprint("}")
  end
end

-- ---------------------------------------------------------------------------
-- Decoder (RFC 8259). Every value records its byte position; numbers keep
-- their text. Errors are raised as tables { pos = <byte>, msg = <text> }.
-- ---------------------------------------------------------------------------

local function fail(pos, msg)
  error({ pos = pos, msg = msg }, 0)
end

local function skip_ws(s, i)
  local _, e = s:find("^[ \t\r\n]*", i)
  return e + 1
end

local function describe(s, i)
  if i > #s then
    return "end of file"
  end
  local c = s:sub(i, i)
  if c:match("[%w%p]") then
    return "'" .. c .. "'"
  end
  return string.format("character 0x%02X", c:byte())
end

local ESCAPES = { ['"'] = '"', ["\\"] = "\\", ["/"] = "/", b = "\b", f = "\f",
                  n = "\n", r = "\r", t = "\t" }

local decode_value

local function decode_string(s, i)
  -- s:sub(i, i) == '"'
  local start = i
  local parts = {}
  i = i + 1
  while true do
    local j = s:find('["\\%c]', i)
    if not j then
      fail(start, "unterminated string")
    end
    parts[#parts + 1] = s:sub(i, j - 1)
    local c = s:sub(j, j)
    if c == '"' then
      return { t = "string", v = table.concat(parts), pos = start }, j + 1
    elseif c == "\\" then
      local e = s:sub(j + 1, j + 1)
      if ESCAPES[e] then
        parts[#parts + 1] = ESCAPES[e]
        i = j + 2
      elseif e == "u" then
        local hex = s:match("^%x%x%x%x", j + 2)
        if not hex then
          fail(j, "invalid \\u escape")
        end
        local cp = tonumber(hex, 16)
        i = j + 6
        if cp >= 0xD800 and cp <= 0xDBFF then
          local low = s:match("^\\u(%x%x%x%x)", i)
          local lcp = low and tonumber(low, 16)
          if not lcp or lcp < 0xDC00 or lcp > 0xDFFF then
            fail(j, "unpaired surrogate in \\u escape")
          end
          cp = 0x10000 + (cp - 0xD800) * 0x400 + (lcp - 0xDC00)
          i = i + 6
        elseif cp >= 0xDC00 and cp <= 0xDFFF then
          fail(j, "unpaired surrogate in \\u escape")
        end
        parts[#parts + 1] = utf8.char(cp)
      else
        fail(j, "invalid escape in string")
      end
    else
      if c == "\127" then
        parts[#parts + 1] = c
        i = j + 1
      else
        fail(j, "control character in string")
      end
    end
  end
end

-- number = [ "-" ] ( "0" / digit1-9 *digit ) [ "." 1*digit ] [ ("e"/"E") [ "-"/"+" ] 1*digit ]
local function decode_number(s, i)
  local j = i
  if s:sub(j, j) == "-" then
    j = j + 1
  end
  if s:sub(j, j) == "0" then
    j = j + 1
  elseif s:find("^[1-9]", j) then
    local _, e = s:find("^%d+", j)
    j = e + 1
  else
    fail(i, "invalid number")
  end
  if s:sub(j, j) == "." then
    local _, e = s:find("^%d+", j + 1)
    if not e then
      fail(i, "invalid number")
    end
    j = e + 1
  end
  if s:find("^[eE]", j) then
    local _, e = s:find("^[-+]?%d+", j + 1)
    if not e then
      fail(i, "invalid number")
    end
    j = e + 1
  end
  return { t = "number", v = s:sub(i, j - 1), pos = i }, j
end

local function decode_object(s, i)
  local start = i
  local members, seen = {}, {}
  i = skip_ws(s, i + 1)
  if s:sub(i, i) == "}" then
    return { t = "object", members = members, pos = start }, i + 1
  end
  while true do
    if s:sub(i, i) ~= '"' then
      fail(i, "expected a name in double quotes, found " .. describe(s, i))
    end
    local key
    key, i = decode_string(s, i)
    if seen[key.v] then
      fail(key.pos, "duplicate name '" .. key.v .. "'")
    end
    seen[key.v] = true
    i = skip_ws(s, i)
    if s:sub(i, i) ~= ":" then
      fail(i, "expected ':', found " .. describe(s, i))
    end
    local value
    value, i = decode_value(s, skip_ws(s, i + 1))
    members[#members + 1] = { key = key.v, kpos = key.pos, value = value }
    i = skip_ws(s, i)
    local c = s:sub(i, i)
    if c == "}" then
      return { t = "object", members = members, pos = start }, i + 1
    elseif c ~= "," then
      fail(i, "expected ',' or '}', found " .. describe(s, i))
    end
    i = skip_ws(s, i + 1)
  end
end

local function decode_array(s, i)
  local start = i
  local items = {}
  i = skip_ws(s, i + 1)
  if s:sub(i, i) == "]" then
    return { t = "array", items = items, pos = start }, i + 1
  end
  while true do
    local value
    value, i = decode_value(s, i)
    items[#items + 1] = value
    i = skip_ws(s, i)
    local c = s:sub(i, i)
    if c == "]" then
      return { t = "array", items = items, pos = start }, i + 1
    elseif c ~= "," then
      fail(i, "expected ',' or ']', found " .. describe(s, i))
    end
    i = skip_ws(s, i + 1)
  end
end

decode_value = function(s, i)
  local c = s:sub(i, i)
  if c == "{" then
    return decode_object(s, i)
  elseif c == "[" then
    return decode_array(s, i)
  elseif c == '"' then
    return decode_string(s, i)
  elseif c == "-" or c:match("%d") then
    return decode_number(s, i)
  elseif s:sub(i, i + 3) == "true" then
    return { t = "boolean", v = true, pos = i }, i + 4
  elseif s:sub(i, i + 4) == "false" then
    return { t = "boolean", v = false, pos = i }, i + 5
  elseif s:sub(i, i + 3) == "null" then
    return { t = "null", pos = i }, i + 4
  end
  fail(i, "expected a value, found " .. describe(s, i))
end

local function decode(s)
  local i = 1
  if s:sub(1, 3) == "\239\187\191" then -- UTF-8 byte order mark
    i = 4
  end
  local value
  value, i = decode_value(s, skip_ws(s, i))
  i = skip_ws(s, i)
  if i <= #s then
    fail(i, "text after the end of the JSON value")
  end
  return value
end

-- Line and column (in characters) of byte position pos
local function line_col(s, pos)
  local line, line_start = 1, 1
  for nl in s:sub(1, pos - 1):gmatch("()\n") do
    line = line + 1
    line_start = nl + 1
  end
  local before = s:sub(line_start, pos - 1)
  local _, cont = before:gsub("[\128-\191]", "")
  return line, #before - cont + 1
end

-- ---------------------------------------------------------------------------
-- Checks and translation
-- ---------------------------------------------------------------------------

local TYPE_NAMES = { object = "an object", array = "a list", string = "a string",
                     number = "a number", boolean = "true or false", null = "null" }

-- A number is a JSON string that holds a decimal number
local function is_number_text(v)
  return v:match("^[-+]?%d+$") or v:match("^[-+]?%d+%.%d+$") or v:match("^[-+]?%.%d+$")
end

-- Text must have balanced braces and no unescaped %; line breaks become spaces
local function check_text(node, name)
  local v = node.v:gsub("\r\n", " "):gsub("[\r\n]", " ")
  local depth, i = 0, 1
  while i <= #v do
    local c = v:sub(i, i)
    if c == "\\" then
      if i == #v then
        fail(node.pos, "field '" .. name .. "' ends with a backslash")
      end
      i = i + 1
    elseif c == "{" then
      depth = depth + 1
    elseif c == "}" then
      depth = depth - 1
      if depth < 0 then
        fail(node.pos, "field '" .. name .. "' has unbalanced braces")
      end
    elseif c == "%" then
      fail(node.pos, "field '" .. name .. "' contains an unescaped '%'; write '\\%'")
    end
    i = i + 1
  end
  if depth ~= 0 then
    fail(node.pos, "field '" .. name .. "' has unbalanced braces")
  end
  return v
end

local function expect(node, t, name, what)
  if node.t ~= t then
    fail(node.pos, "field '" .. name .. "' must be " .. (what or TYPE_NAMES[t])
      .. ", not " .. TYPE_NAMES[node.t])
  end
end

local function number_of(node, name)
  if node.t ~= "string" or not is_number_text(node.v) then
    local found = node.t == "string" and ("'" .. node.v .. "'") or TYPE_NAMES[node.t]
    fail(node.pos, "field '" .. name .. "' must be a number in a string, such as \"8.20\", not "
      .. found)
  end
  return node.v
end

local function text_of(node, name)
  expect(node, "string", name, "text in a string")
  return check_text(node, name)
end

local function range_of(node, name)
  if node.t == "array" then
    if #node.items ~= 2 then
      fail(node.pos, "field '" .. name .. "' must be a number or a list of two numbers")
    end
    return number_of(node.items[1], name) .. "--" .. number_of(node.items[2], name)
  end
  return number_of(node, name)
end

-- Walk the members of an object: spec maps each allowed name to a handler;
-- null counts as absent; required names must be present
local function members_of(node, where, spec, required)
  if node.t ~= "object" then
    fail(node.pos, where .. " must be an object, not " .. TYPE_NAMES[node.t])
  end
  local present = {}
  local out = {}
  for _, m in ipairs(node.members) do
    local handler = spec[m.key]
    if not handler then
      fail(m.kpos, "unknown field '" .. m.key .. "' in " .. where)
    end
    if m.value.t ~= "null" then
      present[m.key] = true
      out[#out + 1] = { key = m.key, text = handler(m.value, m.key) }
    end
  end
  for _, name in ipairs(required or {}) do
    if not present[name] then
      fail(node.pos, "missing field '" .. name .. "' in " .. where)
    end
  end
  return out
end

local function braced(f)
  return function(node, name)
    return "{" .. f(node, name) .. "}"
  end
end

local function coupling_of(node)
  local fields = members_of(node, "a coupling", {
    value = number_of,
    bonds = number_of,
    nuclei = function(n, name)
      if n.t ~= "array" or #n.items ~= 2 then
        fail(n.pos, "field '" .. name .. "' must be a list of two texts")
      end
      return text_of(n.items[1], name) .. "," .. text_of(n.items[2], name)
    end,
  }, { "value" })
  local f = {}
  for _, x in ipairs(fields) do
    f[x.key] = x.text
  end
  if not f.bonds and not f.nuclei then
    return f.value
  end
  return "\\J[" .. (f.bonds or "") .. ";" .. (f.nuclei or "") .. "]{" .. f.value .. "}"
end

local function couplings_of(node, name)
  expect(node, "array", name, "a list of numbers or couplings")
  local items = {}
  for _, item in ipairs(node.items) do
    if item.t == "object" then
      items[#items + 1] = coupling_of(item)
    else
      items[#items + 1] = number_of(item, name)
    end
  end
  return "{" .. table.concat(items, ", ") .. "}"
end

local PEAK_SPEC = {
  shift = range_of,
  m = braced(text_of),
  assign = braced(text_of),
  note = braced(text_of),
  int = number_of,
  J = couplings_of,
}

local function peak_of(node)
  local fields = members_of(node, "a signal", PEAK_SPEC, { "shift" })
  local opts, shift = {}, nil
  for _, x in ipairs(fields) do
    if x.key == "shift" then
      shift = x.text
    else
      opts[#opts + 1] = x.key .. "=" .. x.text
    end
  end
  if #opts == 0 then
    return "\\peak{" .. shift .. "}"
  end
  return "\\peak[" .. table.concat(opts, ", ") .. "]{" .. shift .. "}"
end

local NMR_SPEC = {
  technique = function() return nil end,
  nucleus = braced(text_of),
  solvent = braced(text_of),
  freq = number_of,
  temperature = number_of,
  reference = braced(text_of),
  decoupled = function(node, name)
    expect(node, "boolean", name)
    return node.v and "true" or "false"
  end,
  peaks = function(node, name)
    expect(node, "array", name)
    local peaks = {}
    for _, p in ipairs(node.items) do
      peaks[#peaks + 1] = peak_of(p)
    end
    return table.concat(peaks)
  end,
}

local function technique_of(node)
  if node.t ~= "object" then
    fail(node.pos, "a technique must be an object, not " .. TYPE_NAMES[node.t])
  end
  local tech
  for _, m in ipairs(node.members) do
    if m.key == "technique" then
      tech = m.value
    end
  end
  if not tech then
    fail(node.pos, "missing field 'technique'")
  end
  local name = text_of(tech, "technique")
  if name ~= "nmr" then
    fail(tech.pos, "technique '" .. name .. "' is not supported in format version 1; "
      .. "only 'nmr' is")
  end
  local fields = members_of(node, "an nmr technique", NMR_SPEC, { "nucleus", "peaks" })
  local opts, peaks = {}, ""
  for _, x in ipairs(fields) do
    if x.key == "peaks" then
      peaks = x.text
    elseif x.key ~= "technique" then
      opts[#opts + 1] = x.key .. "=" .. x.text
    end
  end
  return name, "\\technique[" .. table.concat(opts, ", ") .. "]{" .. name .. "}{"
    .. peaks .. "}"
end

local function translate(root)
  local version, compound, techniques
  members_of(root, "the file", {
    ["compounds-analytics"] = function(node)
      if node.t ~= "number" or not node.v:match("^%d+$") then
        fail(node.pos, "field 'compounds-analytics' must be the format version, such as 1")
      end
      version = node
    end,
    compound = function(node, name)
      compound = text_of(node, name)
    end,
    techniques = function(node, name)
      expect(node, "array", name)
      techniques = node
    end,
  }, { "compounds-analytics", "techniques" })
  if tonumber(version.v) ~= FORMAT_VERSION then
    fail(version.pos, "format version " .. version.v .. " is not supported; this version of "
      .. "compounds reads version " .. FORMAT_VERSION)
  end
  local lines = {}
  for _, t in ipairs(techniques.items) do
    local name, line = technique_of(t)
    lines[#lines + 1] = { name = name, line = line }
  end
  return compound or "", lines
end

-- ---------------------------------------------------------------------------
-- Entry point
-- ---------------------------------------------------------------------------

function M.load_file(path)
  local fh, resolved, open_err = open_checked(path)
  if not fh then
    emit("compoundsAnalyticsJsonFileErr", path, resolved and open_err or "file not found")
    return false
  end
  local content = fh:read("a")
  fh:close()

  local ok, compound, lines = pcall(function()
    return translate(decode(content))
  end)
  if not ok then
    local err = compound
    if type(err) ~= "table" then
      error(err, 0)
    end
    local line, col = line_col(content, err.pos)
    emit("compoundsAnalyticsJsonErr", path, line, col, err.msg)
    return false
  end

  emit("compoundsAnalyticsJsonBegin", path, compound)
  for _, l in ipairs(lines) do
    emit("compoundsAnalyticsJsonPut", l.name, l.line)
  end
  return true
end

-- For tests and the benchmark: translate a string without TeX output
M._translate_string = function(content)
  return translate(decode(content))
end

return M
