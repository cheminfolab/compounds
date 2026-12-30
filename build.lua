-- l3build configuration for the compounds package

module = "compounds"

sourcefiledir = "src"
docfiledir    = "docs/ctan"
testsuppdir   = "testfiles/support"

unpackfiles   = {}
sourcefiles   = {"*.sty", "*.def", "*.lua"}
installfiles  = {"*.sty", "*.def", "*.lua"}
typesetfiles  = {"compounds.tex"}
textfiles     = {"README.md"}
ctanreadme    = "README.md"

tdsroot       = "latex"
packtdszip    = true

auxfiles      = {"*.aux", "*.lof", "*.lot", "*.toc"}
checkengines  = {"pdftex", "xetex", "luatex"}
checkruns     = 3
forcecheckruns = true
checkconfigs  = {"build", "config-luatex", "config-xetex-luatex"}

tagfiles      = {"compounds.sty", "compounds.tex", "README.md"}

function update_tag(file, content, tagname, tagdate)
  local version = string.gsub(tagname, "^v", "")
  if string.match(file, "%.sty$") then
    content = string.gsub(
      content,
      "(\\ProvidesExplPackage%s*{compounds}%s*){[^}]*}{[^}]*}",
      "%1{" .. tagdate .. "}{" .. version .. "}"
    )
  elseif string.match(file, "%.tex$") then
    content = string.gsub(
      content,
      "(\\date{)[^}]*(})",
      "%1" .. tagdate .. " (v" .. version .. ")%2"
    )
  end
  return content
end

function runtest_tasks(name, run)
  if run == checkruns then
    for _, suffix in ipairs({".compounds.json", ".compounds.bib"}) do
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
