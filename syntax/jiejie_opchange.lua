local syn = require("jiejie.syntax")
if not syn.begin() then
  return
end

syn.include_diff()

syn.region("jiejieLineOne", { start = [[^\%(\%1l\)\@=]], ["end"] = [[\%(\%1l\)$]], keepend = true })
syn.match("jiejieOperationId", "[a-z0-9]\\+", {
  contained = true,
  containedin = "jiejieLineOne",
  nextgroup = "jiejieAuthorEmail",
  skipwhite = true,
})
syn.match("jiejieAuthorEmail", "[^ ]\\+", { contained = true, nextgroup = "jiejieDuration", skipwhite = true })
syn.match("jiejieDuration", ".\\+$", { contained = true })
syn.links({ jiejieLineOne = "Identifier" })

syn.match("jiejieElided", [[^\~  .*$]])

syn.region("jiejieChangeSection", {
  start = [[^[ ╭╮├┤╰─╯│┬┴┼~]*[@×◆○][ ╭╮├┤╰─╯│┬┴┼~]*  \+]],
  ["end"] = [[^\%([ ╭╮├┤╰─╯│┬┴┼~]*[@×◆○][ ╭╮├┤╰─╯│┬┴┼~]*  \+\)\@=]],
  fold = true,
})

syn.match("jiejieArgs", "^args: ", { nextgroup = "jiejieArgument" })
syn.match("jiejieArgument", ".\\+$", { contained = true })

syn.match("jiejieChange", [[^\%([ ╭╮├┤╰─╯│┬┴┼~]*\|[@×◆○] \+\)\%([-+] \)\@=]], {
  nextgroup = { "jiejieChangeDelete", "jiejieChangeAdd" },
  containedin = "jiejieChangeSection",
})
syn.match("jiejieChangeDelete", "-", { contained = true, nextgroup = "jiejieChangeIdShort", skipwhite = true })
syn.match("jiejieChangeAdd", "+", { contained = true, nextgroup = "jiejieChangeIdShort", skipwhite = true })
syn.match("jiejieChangeIdShort", [=[[a-z0-9]\+\(\/[0-9]\+\)\?]=], {
  contained = true,
  nextgroup = "jiejieCommitId",
  skipwhite = true,
})
syn.match("jiejieCommitId", "[a-z0-9]\\+", {
  contained = true,
  nextgroup = {
    "jiejieChangeHidden",
    "jiejieChangeEmpty",
    "jiejieChangeStatusConflict",
    "jiejieChangeMessageEmpty",
    "jiejieConventionalType",
    "jiejieChangeMessage",
  },
  skipwhite = true,
})
syn.match("jiejieChangeHidden", "hidden", {
  contained = true,
  nextgroup = {
    "jiejieChangeEmpty",
    "jiejieChangeStatusConflict",
    "jiejieChangeMessageEmpty",
    "jiejieConventionalType",
    "jiejieChangeMessage",
  },
  skipwhite = true,
})
syn.match("jiejieChangeEmpty", "(empty)", {
  contained = true,
  nextgroup = { "jiejieChangeStatusConflict", "jiejieChangeMessageEmpty", "jiejieConventionalType", "jiejieChangeMessage" },
  skipwhite = true,
})
syn.match("jiejieChangeStatusConflict", "(conflict)", {
  contained = true,
  nextgroup = { "jiejieChangeMessageEmpty", "jiejieConventionalType", "jiejieChangeMessage" },
  skipwhite = true,
})
syn.match("jiejieChangeMessageEmpty", "(no description set)", { contained = true })
syn.match("jiejieChangeMessage", ".\\+", { contained = true, contains = { "jiejieIssueRef" } })
syn.define_conventional_commit("jiejieChangeMessage")

syn.region("jiejieFileSection", {
  start = "^[ ╭╮├┤╰─╯│┬┴┼~]*  \\+[MADRC] ",
  ["end"] = [[^\%(^[^ ]\)\@=]],
  containedin = "jiejieChangeSection",
  fold = true,
})
syn.match("jiejieFileGraph", [[^[ ╭╮├┤╰─╯│┬┴┼~]*  \+\%([MADRC] \)\@=]], {
  contained = true,
  containedin = "jiejieFileSection",
  nextgroup = { "jiejieFileModified", "jiejieFileDeleted", "jiejieFileAdded", "jiejieFileRenamed", "jiejieFileCopied" },
})
for group, pat in pairs({
  jiejieFileModified = "M",
  jiejieFileDeleted = "D",
  jiejieFileAdded = "A",
  jiejieFileRenamed = "R",
  jiejieFileCopied = "C",
}) do
  syn.match(group, pat, { contained = true, nextgroup = "jiejieFilename", skipwhite = true })
end
syn.match("jiejieFilename", ".\\+$", { contained = true, nextgroup = "jiejieHunkSection", skipnl = true })
syn.region("jiejieHunkSection", {
  start = [[^ *\%(@@\+ -\|Binary files \|+++ \|--- \|diff \)\@=]],
  ["end"] = [[^\%(^[^ ]\)\@=]],
  contained = true,
})
syn.match("jiejieDiff", "^   ", {
  contained = true,
  containedin = "jiejieHunkSection",
  nextgroup = {
    "jiejieDiffAdded",
    "jiejieDiffChanged",
    "jiejieDiffFile",
    "jiejieDiffIndexLine",
    "jiejieDiffLine",
    "jiejieDiffNewFile",
    "jiejieDiffOldFile",
    "jiejieDiffRemoved",
  },
})

-- INFO: due to all diff syntax matches starting with `^`, they had to be forced to make them work here
syn.match("jiejieDiffIndexLine", [[index \x\x\x\x.*]], { contained = true })
vim.cmd([[syntax match jiejieDiffSubname "@@..*"ms=s+3 contained]])
syn.match("jiejieDiffLine", "@.*", { contained = true })
syn.match("jiejieDiffLine", [[\<\d\+\>.*]], { contained = true })
syn.match("jiejieDiffLine", [[\*\*\*\*.*]], { contained = true })
syn.match("jiejieDiffLine", "---$", { contained = true })
syn.match("jiejieDiffLine", [[\d\+\(,\d\+\)\=[cda]\d\+\>.*]], { contained = true })
syn.match("jiejieDiffFile", [[diff\>.*]], { contained = true })
syn.match("jiejieDiffFile", "Index: .*", { contained = true })
syn.match("jiejieDiffFile", "==== .*", { contained = true })
syn.match("jiejieDiffRemoved", "-.*", { contained = true })
syn.match("jiejieDiffRemoved", "<.*", { contained = true })
syn.match("jiejieDiffAdded", "+.*", { contained = true })
syn.match("jiejieDiffAdded", ">.*", { contained = true })
syn.match("jiejieDiffChanged", "! .*", { contained = true })
syn.match("jiejieDiffOldFile", "--- .*", { contained = true })
syn.match("jiejieDiffNewFile", "+++ .*", { contained = true })

syn.links(syn.HEADER_LINKS)
syn.links(syn.FILE_LINKS)
syn.links(syn.CONVENTIONAL_LINKS)
syn.links({
  jiejieDiffOldFile = "diffOldFile",
  jiejieDiffNewFile = "diffNewFile",
  jiejieDiffIndexLine = "diffIndexLine",
  jiejieDiffFile = "diffFile",
  jiejieDiffOnly = "diffOnly",
  jiejieDiffIdentical = "diffIdentical",
  jiejieDiffDiffer = "diffDiffer",
  jiejieDiffBDiffer = "diffBDiffer",
  jiejieDiffIsA = "diffIsA",
  jiejieDiffNoEOL = "diffNoEOL",
  jiejieDiffCommon = "diffCommon",
  jiejieDiffRemoved = "diffRemoved",
  jiejieDiffChanged = "diffChanged",
  jiejieDiffAdded = "diffAdded",
  jiejieDiffLine = "diffLine",
  jiejieDiffSubname = "diffSubname",
  jiejieDiffComment = "diffComment",
  jiejieChangeStatusConflict = "Error",
  jiejieChangeStatusCurrent = "Todo",
  jiejieChangeStatusMutable = "Normal",
  jiejieChangeAdd = "Added",
  jiejieChangeDelete = "Removed",
  jiejieChangeId = "Identifier",
  jiejieCommitId = "Keyword",
  jiejieOperationId = "Macro",
  jiejieAuthorEmail = "Special",
  jiejieDuration = "NonText",
  jiejieArgument = "TypeDef",
  jiejieArgs = "NonText",
  jiejieChangeHidden = "NonText",
  jiejieElided = "NonText",
})

syn.finish("jiejie_opchange")
