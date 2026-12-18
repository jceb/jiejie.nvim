local syn = require("jiejie.syntax")
if not syn.begin() then
  return
end

syn.include_diff()

syn.region("jiejieHeadSection", { start = "^[A-Za-z ]\\+:", ["end"] = "^$", fold = true })
syn.match("jiejieHeader", "^[A-Za-z ]\\+:", {
  contained = true,
  containedin = "jiejieHeadSection",
  nextgroup = "jiejieHeaderValue",
  skipwhite = true,
})
syn.match("jiejieHeaderValue", ".\\+", { contained = true })

syn.region("jiejieFileSection", { start = [[^\zs[MADRC] ]], ["end"] = [[^\%(diff \)\@=]] })
for group, pat in pairs({
  jiejieFileModified = "^M",
  jiejieFileDeleted = "^D",
  jiejieFileAdded = "^A",
  jiejieFileRenamed = "^R",
  jiejieFileCopied = "^C",
}) do
  syn.match(group, pat, {
    contained = true,
    containedin = "jiejieFileSection",
    nextgroup = "jiejieFilename",
    skipwhite = true,
  })
end
syn.match("jiejieFilename", ".\\+$", { contained = true })

syn.region("jiejieHunkSection", {
  start = [[^\%(diff \)\@=]],
  ["end"] = "^$",
  contains = { "diffLine", "diffRemoved", "diffAdded", "diffNoEOL", "diffFile", "diffIndexLine" },
  fold = true,
})

syn.links(syn.HEADER_LINKS)
syn.links(syn.FILE_LINKS)

syn.finish("jiejie_change")
