-- l3build configuration for the compounds package

module = "compounds"

sourcefiledir = "src"
docfiledir    = "docs/ctan"
testsuppdir   = "testfiles/support"

unpackfiles   = {}
sourcefiles   = {"*.sty", "*.def", "*.lua"}
installfiles  = {"*.sty", "*.def", "*.lua"}
typesetfiles  = {"compounds.tex"}
-- The MestReNova script ships next to the manual (docs/ctan).
docfiles      = {"compounds-mnova.qs"}
textfiles     = {"README.md"}
ctanreadme    = "README.md"

tdsroot       = "latex"
packtdszip    = true

auxfiles      = {"*.aux", "*.lof", "*.lot", "*.toc"}
checkengines  = {"pdftex", "xetex", "luatex"}
checkruns     = 3
forcecheckruns = true
checkconfigs  = {"build", "config-luatex", "config-xetex-luatex"}

-- `l3build tag X.Y.Z` (or vX.Y.Z) stamps the version and today's date into
-- every file below. Each file must match its pattern exactly once, so a
-- header that drifts out of shape fails the tag run instead of being skipped.
-- The release workflow (.github/workflows/ci.yml) checks the same patterns.
tagfiles      = {"*.sty", "*.def", "compounds.tex", "README.md"}

local semver_pattern = "^%d+%.%d+%.%d+[-+%w%.]*$"

function update_tag(file, content, tagname, tagdate)
  if not tagname then
    error("l3build tag needs a version, e.g. `l3build tag 0.3.0`")
  end
  local version = string.gsub(tagname, "^v", "")
  if not string.match(version, semver_pattern) then
    error("'" .. tagname .. "' is not a semantic version (X.Y.Z[-pre])")
  end
  local count
  if string.match(file, "%.sty$") then
    content, count = string.gsub(
      content,
      "(\\ProvidesExplPackage{compounds}){[^}]*}{[^}]*}",
      "%1{" .. tagdate .. "}{" .. version .. "}"
    )
  elseif string.match(file, "%.def$") then
    content, count = string.gsub(
      content,
      "(\\ProvidesExplFile{[^}]*}){[^}]*}{[^}]*}",
      "%1{" .. tagdate .. "}{" .. version .. "}"
    )
  elseif string.match(file, "%.tex$") then
    content, count = string.gsub(
      content,
      "(\\date{)[^}]*(})",
      "%1" .. tagdate .. " \\quad v" .. version .. "%2"
    )
  elseif string.match(file, "%.md$") then
    content, count = string.gsub(
      content,
      "(%*%*Version:%*%* `)[^`]*(` %(`)[^`]*(`%))",
      "%1" .. version .. "%2" .. tagdate .. "%3"
    )
  end
  if count ~= 1 then
    error("update_tag: expected one version stamp in " .. file
      .. ", found " .. tostring(count))
  end
  return content
end

function runtest_tasks(name, run)
  if run == checkruns then
    for _, suffix in ipairs({".compounds.json", ".compounds.bib", ".compounds-analytics.tex"}) do
      local target = name .. suffix
      if fileexists(testdir .. "/" .. target) then
        rmfile(testdir, target)
      end
    end
  end
  return ""
end

function normalize_log_hook(line)
  line = string.gsub(line, '"engine":%s*"[a-z]+"', '"engine": "<engine>"')
  return line
end
