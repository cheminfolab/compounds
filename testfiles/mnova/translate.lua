-- texlua translate.lua <file.json>: prints the analytics commands that the
-- analytics-json module makes from the file, one line per technique.
-- Used by test-mnova.js to compare the script's two outputs.
local dir = arg[0]:match("^(.*)/[^/]*$") or "."
package.path = dir .. "/../../src/?.lua;" .. package.path
local translate = require("compounds-analytics-json")._translate_string
local fh = assert(io.open(arg[1], "r"))
local content = fh:read("a")
fh:close()
local ok, compound, lines = pcall(translate, content)
if not ok then
  io.stderr:write("error at byte " .. tostring(compound.pos) .. ": " .. tostring(compound.msg) .. "\n")
  os.exit(1)
end
for _, l in ipairs(lines) do
  io.write(l.line, "\n")
end
