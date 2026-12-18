local syn = require("jiejie.syntax")
if not syn.begin() then
  return
end

syn.match("jiejieAnnotateChangeId", "^[a-z0-9]\\+", {
  nextgroup = { "jiejieAnnotateAuthor", "jiejieAnnotateDate" },
  skipwhite = true,
})
syn.match("jiejieAnnotateAuthor", [[\%(\d\{4}-\d\{2}-\d\{2}\)\@![^ ]\+\ze]], {
  contained = true,
  nextgroup = "jiejieAnnotateDate",
  skipwhite = true,
})
syn.match("jiejieAnnotateDate", [[\d\{4}-\d\{2}-\d\{2} \d\{2}:\d\{2}]], {
  contained = true,
  nextgroup = "jiejieAnnotateLineNr",
  skipwhite = true,
})
syn.match("jiejieAnnotateLineNr", [[\d\+$]], { contained = true })

syn.links({
  jiejieAnnotateChangeId = "Identifier",
  jiejieAnnotateAuthor = "Type",
  jiejieAnnotateDate = "Comment",
  jiejieAnnotateLineNr = "LineNr",
})

syn.finish("jiejie_annotate")
