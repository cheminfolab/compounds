-- compounds-toml.lua — Read-only pure-Lua TOML subset parser for compounds
-- Zero global writes; all file opens route through one checked kpse helper.

local M = {}

local function emit_error(filepath, lineno, entry_key, field_name, detail)
  tex.sprint("\\compoundsTomlErr{")
  tex.cprint(-2, tostring(filepath or ""))
  tex.sprint("}{")
  tex.cprint(-2, tostring(lineno or 0))
  tex.sprint("}{")
  tex.cprint(-2, tostring(entry_key or ""))
  tex.sprint("}{")
  tex.cprint(-2, tostring(field_name or ""))
  tex.sprint("}{")
  tex.cprint(-2, tostring(detail or "parse error"))
  tex.sprint("}")
end

local function emit_file_error(filepath, detail)
  tex.sprint("\\compoundsTomlFileErr{")
  tex.cprint(-2, tostring(filepath or ""))
  tex.sprint("}{")
  tex.cprint(-2, tostring(detail or "file not found"))
  tex.sprint("}")
end

local function emit_begin_entry(entry_key, filepath, lineno)
  tex.sprint("\\compoundsTomlBegin{")
  tex.cprint(-2, entry_key)
  tex.sprint("}{")
  tex.cprint(-2, filepath)
  tex.sprint("}{")
  tex.cprint(-2, tostring(lineno))
  tex.sprint("}")
end

local function emit_put_field(field_name, value)
  tex.sprint("\\compoundsTomlPut{")
  tex.cprint(-2, field_name)
  tex.sprint("}{")
  tex.cprint(-2, value)
  tex.sprint("}")
end

-- Single checked read-only file opener enforcing kpse + openin_any + recorder
local function open_checked_toml(path)
  local resolved = kpse.find_file(path, "other text files", true)
  if not resolved then
    resolved = kpse.find_file(path, "tex", true)
  end
  if not resolved then
    return nil, nil, "file not found via kpse"
  end

  local ok_check = kpse.in_name_ok_silent_extended or kpse.in_name_ok
  if ok_check and not ok_check(resolved) then
    return nil, resolved, "file read denied by openin_any policy"
  end

  if kpse.record_input_file then
    kpse.record_input_file(resolved)
  end

  local fh, err = io.open(resolved, "r")
  if not fh then
    return nil, resolved, err or "unable to open file"
  end
  return fh, resolved, nil
end

local function skip_ws(s, i)
  local n = #s
  while i <= n do
    local b = s:byte(i)
    if b == 32 or b == 9 then
      i = i + 1
    else
      break
    end
  end
  return i
end

-- Parse basic string "..." starting at opening '"' (index i)
local function parse_basic_string(s, i)
  if s:sub(i, i + 2) == '"""' then
    return nil, i, "multi-line basic strings are not supported"
  end
  local n = #s
  local out = {}
  local j = i + 1
  while j <= n do
    local c = s:sub(j, j)
    if c == '"' then
      return table.concat(out), j + 1, nil
    elseif c == "\\" then
      j = j + 1
      if j > n then
        return nil, j, "unterminated escape sequence in basic string"
      end
      local esc = s:sub(j, j)
      if esc == '"' then
        out[#out + 1] = '"'
      elseif esc == "\\" then
        out[#out + 1] = "\\"
      elseif esc == "n" then
        out[#out + 1] = " "
      elseif esc == "t" then
        out[#out + 1] = "\t"
      elseif esc == "r" then
        out[#out + 1] = " "
      else
        return nil, j, "unsupported escape sequence '\\" .. esc .. "'"
      end
      j = j + 1
    else
      out[#out + 1] = c
      j = j + 1
    end
  end
  return nil, j, "unterminated basic string"
end

-- Parse literal string '...' starting at opening "'" (index i)
local function parse_literal_string(s, i)
  if s:sub(i, i + 2) == "'''" then
    return nil, i, "multi-line literal strings are not supported"
  end
  local close_pos = s:find("'", i + 1, true)
  if not close_pos then
    return nil, #s + 1, "unterminated literal string"
  end
  return s:sub(i + 1, close_pos - 1), close_pos + 1, nil
end

-- Parse a TOML key (bare, basic string, or literal string)
local function parse_key(s, i)
  i = skip_ws(s, i)
  if i > #s then
    return nil, i, "expected key"
  end
  local c = s:sub(i, i)
  if c == '"' then
    return parse_basic_string(s, i)
  elseif c == "'" then
    return parse_literal_string(s, i)
  else
    local start_i = i
    while i <= #s do
      local ch = s:sub(i, i)
      if ch:match("^[A-Za-z0-9_%-]$") then
        i = i + 1
      else
        break
      end
    end
    if i == start_i then
      return nil, i, "invalid bare key character '" .. c .. "'"
    end
    return s:sub(start_i, i - 1), i, nil
  end
end

-- Check remainder of line contains only whitespace and optional # comment
local function check_eol(s, i)
  i = skip_ws(s, i)
  if i > #s then
    return true
  end
  if s:sub(i, i) == "#" then
    return true
  end
  return false
end

-- Parse [compounds.<id>] table header starting at '['
local function parse_table_header(s)
  if s:sub(1, 2) == "[[" then
    return nil, "array-of-tables headers '[[...]]' are not supported"
  end
  local seg1, pos, err = parse_key(s, 2)
  if not seg1 then
    return nil, err
  end
  if seg1 ~= "compounds" then
    return nil, "only [compounds.<id>] table headers are supported (found '" .. seg1 .. "')"
  end
  pos = skip_ws(s, pos)
  if s:sub(pos, pos) ~= "." then
    return nil, "expected '.' after 'compounds' in table header"
  end
  local id_key, pos2, err2 = parse_key(s, pos + 1)
  if not id_key then
    return nil, err2
  end
  pos2 = skip_ws(s, pos2)
  if s:sub(pos2, pos2) == "." then
    return nil, "dotted sub-table headers under [compounds.<id>] are not supported"
  end
  if s:sub(pos2, pos2) ~= "]" then
    return nil, "expected ']' closing table header"
  end
  if not check_eol(s, pos2 + 1) then
    return nil, "unexpected trailing tokens after table header"
  end
  return id_key, nil
end

-- Parse a scalar value (string, numeric or boolean); returns (val_str, next_pos, err)
local function parse_scalar(s, i)
  i = skip_ws(s, i)
  if i > #s then
    return nil, i, "missing field value"
  end
  local c = s:sub(i, i)
  if c == '"' then
    return parse_basic_string(s, i)
  elseif c == "'" then
    return parse_literal_string(s, i)
  elseif c == "[" then
    return nil, i, "array values are not supported"
  elseif c:match("^[%+%-0-9]$") then
    local start_i = i
    while i <= #s do
      local ch = s:sub(i, i)
      if ch:match("^[%+%-0-9%.eE_]$") then
        i = i + 1
      else
        break
      end
    end
    local raw = s:sub(start_i, i - 1)
    local cleaned = raw:gsub("_", "")
    if not tonumber(cleaned) then
      return nil, i, "invalid numeric scalar '" .. raw .. "'"
    end
    return cleaned, i, nil
  elseif c:match("^%a$") then
    -- TOML booleans are strictly lowercase and end at whitespace, '#' or EOL
    local word = s:match("^[^%s#]+", i)
    if word == "true" or word == "false" then
      return word, i + #word, nil
    end
    return nil, i, "invalid bare value '" .. word .. "' (expected true, false, a number or a quoted string)"
  else
    return nil, i, "unsupported value starting with '" .. c .. "'"
  end
end

-- Parse 1-level inline localized table { default = "...", de = "..." }
local function parse_inline_table(s, i)
  local entries = {}
  local pos = skip_ws(s, i + 1)
  if s:sub(pos, pos) == "}" then
    return entries, pos + 1, nil
  end
  while true do
    local k, pos1, err1 = parse_key(s, pos)
    if not k then
      return nil, pos1, err1
    end
    pos1 = skip_ws(s, pos1)
    if s:sub(pos1, pos1) ~= "=" then
      return nil, pos1, "expected '=' in inline table"
    end
    local val_pos = skip_ws(s, pos1 + 1)
    local vc = s:sub(val_pos, val_pos)
    if vc == "{" then
      return nil, val_pos, "nested inline tables are not supported"
    end
    if vc ~= '"' and vc ~= "'" then
      return nil, val_pos, "inline localized table values must be strings"
    end
    local v, pos2, err2 = parse_scalar(s, val_pos)
    if not v then
      return nil, pos2, err2
    end
    entries[#entries + 1] = { key = k:lower(), val = v }
    pos2 = skip_ws(s, pos2)
    local sep = s:sub(pos2, pos2)
    if sep == "," then
      pos = skip_ws(s, pos2 + 1)
      if s:sub(pos, pos) == "}" then
        return entries, pos + 1, nil
      end
    elseif sep == "}" then
      return entries, pos2 + 1, nil
    else
      return nil, pos2, "expected ',' or '}' in inline table"
    end
  end
end

function M.load_file(path)
  local fh, resolved, open_err = open_checked_toml(path)
  if not fh then
    emit_file_error(path, open_err)
    return false
  end

  local lineno = 0
  local current_entry = nil
  local had_error = false

  for raw_line in fh:lines() do
    lineno = lineno + 1
    local line = raw_line:gsub("\r$", "")
    local i = skip_ws(line, 1)
    if i <= #line and line:sub(i, i) ~= "#" then
      local trimmed = line:sub(i)
      if trimmed:sub(1, 1) == "[" then
        local id_key, hdr_err = parse_table_header(trimmed)
        if not id_key then
          emit_error(path, lineno, current_entry or "", "", hdr_err)
          current_entry = nil
          had_error = true
        else
          current_entry = id_key
          emit_begin_entry(current_entry, path, lineno)
        end
      else
        if not current_entry then
          emit_error(path, lineno, "", "", "field assignment outside [compounds.<id>] table")
          had_error = true
        else
          local field_key, pos1, err1 = parse_key(trimmed, 1)
          if not field_key then
            emit_error(path, lineno, current_entry, "", err1)
            had_error = true
          else
            local field_lc = field_key:lower()
            pos1 = skip_ws(trimmed, pos1)
            if trimmed:sub(pos1, pos1) ~= "=" then
              emit_error(path, lineno, current_entry, field_lc, "expected '=' after field name")
              had_error = true
            else
              local val_pos = skip_ws(trimmed, pos1 + 1)
              if trimmed:sub(val_pos, val_pos) == "{" then
                local items, pos2, err2 = parse_inline_table(trimmed, val_pos)
                if not items then
                  emit_error(path, lineno, current_entry, field_lc, err2)
                  had_error = true
                elseif not check_eol(trimmed, pos2) then
                  emit_error(path, lineno, current_entry, field_lc, "unexpected trailing tokens after inline table")
                  had_error = true
                else
                  for idx = 1, #items do
                    local subk = items[idx].key
                    local target_field = (subk == "default") and field_lc or (field_lc .. "-" .. subk)
                    emit_put_field(target_field, items[idx].val)
                  end
                end
              else
                local val, pos2, err2 = parse_scalar(trimmed, val_pos)
                if not val then
                  emit_error(path, lineno, current_entry, field_lc, err2)
                  had_error = true
                elseif not check_eol(trimmed, pos2) then
                  emit_error(path, lineno, current_entry, field_lc, "unexpected trailing tokens after value")
                  had_error = true
                else
                  emit_put_field(field_lc, val)
                end
              end
            end
          end
        end
      end
    end
  end

  fh:close()
  return not had_error
end

return M
