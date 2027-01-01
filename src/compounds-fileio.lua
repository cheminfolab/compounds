-- compounds-fileio.lua — Checked read-only file access for the Lua files of compounds
-- Every file that compounds reads from Lua is opened here, and only here.

local M = {}

-- Single checked read-only file opener enforcing kpse + openin_any + recorder
function M.open_checked(path)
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

return M
