local syn = require("jiejie.syntax")
if not syn.begin() then
  return
end

syn.include_diff()
syn.define_header_section("[^ ]\\+")

syn.match("jiejieElided", [[^\~  .*$]])

syn.region("jiejieChangeSection", {
  start = [[^[ ╭╮├┤╰─╯│┬┴┼~]*[@×◆○][ ╭╮├┤╰─╯│┬┴┼~]*  \+]],
  ["end"] = [[^\%([ ╭╮├┤╰─╯│┬┴┼~]*[@×◆○][ ╭╮├┤╰─╯│┬┴┼~]*  \+\)\@=]],
  fold = true,
})
syn.match("jiejieChangeGraph", "[ ╭╮├┤╰─╯│┬┴┼~]*  \\+", {
  contained = true,
  nextgroup = { "jiejieChangeIdShort", "jiejieChangeIdShortDivergent" },
  skipwhite = true,
})
syn.match("jiejieChangeGraphHead", "^[ ╭╮├┤╰─╯│┬┴┼~]*", {
  contained = true,
  containedin = "jiejieChangeSection",
  nextgroup = {
    "jiejieChangeStatusMutable",
    "jiejieChangeStatusCurrent",
    "jiejieChangeStatusConflict",
    "jiejieChangeStatusImmutable",
  },
})
syn.match("jiejieChangeStatusMutable", "○", { contained = true, nextgroup = "jiejieChangeGraph" })
syn.match("jiejieChangeStatusCurrent", "@", { contained = true, nextgroup = "jiejieChangeGraph" })
syn.match("jiejieChangeStatusConflict", "×", { contained = true, nextgroup = "jiejieChangeGraph" })
syn.match("jiejieChangeStatusImmutable", "◆", { contained = true, nextgroup = "jiejieChangeGraph" })

syn.region("jiejieFileSection", {
  start = [[^\%([ ╭╮├┤╰─╯│┬┴┼~]*[╭╮├┤╰─╯│┬┴┼~][ ╭╮├┤╰─╯│┬┴┼~]*  \+\|   \+\)[MADRC] ]],
  ["end"] = [[^\%([╭╮├┤╰─╯│┬┴┼~@×◆○][^@]\|   \+[MADRC] \)\@=]],
  containedin = "jiejieChangeSection",
  contained = true,
})
syn.match(
  "jiejieFileGraph",
  [[^\%([ ╭╮├┤╰─╯│┬┴┼~]*[╭╮├┤╰─╯│┬┴┼~][ ╭╮├┤╰─╯│┬┴┼~]*  \+\|   \+\)]],
  {
    contained = true,
    containedin = "jiejieFileSection",
    nextgroup = { "jiejieFileModified", "jiejieFileDeleted", "jiejieFileAdded", "jiejieFileRenamed", "jiejieFileCopied" },
  }
)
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
  start = [[^\%(@@\+ -\|Binary files \)\@=]],
  ["end"] = [[^\%([╭╮├┤╰─╯│┬┴┼~@×◆○][^@]\|   \+[MADRC] \)\@=]],
  contains = { "diffLine", "diffRemoved", "diffAdded", "diffNoEOL", "diffBDiffer" },
  contained = true,
  fold = true,
})

syn.match("jiejieEmptyChangeSeparator", "†", { contained = true, conceal = true, nextgroup = "jiejieChangeEmpty", skipwhite = true })
syn.match("jiejieMessageSeparator", "‡", {
  contained = true,
  conceal = true,
  nextgroup = { "jiejieChangeMessageEmpty", "jiejieConventionalType", "jiejieChangeMessage" },
  skipwhite = true,
})
syn.match("jiejieBookmarkSeparator", "⌠", { contained = true, conceal = true, nextgroup = "jiejieBookmark" })
syn.match("jiejieTagSeparator", "⌡", { contained = true, conceal = true, nextgroup = "jiejieTag" })
syn.match("jiejieGitHeadSeparator", "∫", { contained = true, conceal = true, nextgroup = "jiejieGitHead" })
syn.match("jiejieConflictSeparator", "∬", { contained = true, conceal = true, nextgroup = "jiejieConflict" })
syn.match("jiejieWorkspacesSeparator", "∭", { contained = true, conceal = true, nextgroup = "jiejieWorkspaces" })
syn.match("jiejieImmutableSeparator", "∮", { contained = true, conceal = true, nextgroup = "jiejieImmutable" })
syn.match("jiejieChangeIdSeparator", "∴", { contained = true, conceal = true, nextgroup = "jiejieChangeId" })
syn.match("jiejieAuthorEmailSeparator", "∵", { contained = true, conceal = true, nextgroup = "jiejieAuthorEmail" })
syn.match("jiejieAuthorRealEmailSeparator", "≁", { contained = true, conceal = true, nextgroup = "jiejieAuthorRealEmail" })
syn.match("jiejieDivergentSeparator", "∶", { contained = true, conceal = true, nextgroup = "jiejieDivergent" })
syn.match("jiejieCommitIdSeparator", "∷", { contained = true, conceal = true, nextgroup = "jiejieCommitId" })
syn.match("jiejieWorkingCopySeparator", "∼", { contained = true, conceal = true, nextgroup = "jiejieWorkingCopy" })
syn.match("jiejieParentsSeparator", "∾", { contained = true, conceal = true, nextgroup = "jiejieParents" })
syn.match("jiejieSignatureSeparator", "∿", {
  contained = true,
  conceal = true,
  nextgroup = { "jiejieSignatureGood", "jiejieSignatureUnknown", "jiejieSignatureInvalid" },
})

syn.match("jiejieChangeIdShort", [=[[a-z]\+\%(\/[0-9]\+\)\?\t]=], {
  contained = true,
  nextgroup = "jiejieEmptyChangeSeparator",
})
syn.match("jiejieChangeIdShortDivergent", [=[[a-z]\+\%(\/[0-9]\+\)\???\t]=], {
  contained = true,
  nextgroup = "jiejieEmptyChangeSeparator",
})
syn.match("jiejieChangeEmpty", [[\((empty) \)\?]], { contained = true, nextgroup = "jiejieMessageSeparator" })
syn.match("jiejieChangeMessage", "[^⌠]*", {
  contained = true,
  contains = { "jiejieIssueRef" },
  nextgroup = "jiejieBookmarkSeparator",
})
syn.define_conventional_commit("jiejieChangeMessage", "⌠")
syn.match("jiejieChangeMessageEmpty", "(no description set)", { contained = true, nextgroup = "jiejieBookmarkSeparator" })
syn.match("jiejieBookmark", "[^⌡]*", { contained = true, nextgroup = "jiejieTagSeparator" })
syn.match("jiejieTag", "[^∫]*", { contained = true, nextgroup = "jiejieGitHeadSeparator" })
syn.match("jiejieGitHead", [[\( git_head()\)\?]], { contained = true, nextgroup = "jiejieConflictSeparator" })
syn.match("jiejieConflict", [[\( conflict\)\?]], {
  contained = true,
  nextgroup = { "jiejieWorkspacesSeparator", "jiejieImmutableSeparator" },
})
syn.match("jiejieWorkspaces", "[^∮]*", { contained = true, nextgroup = "jiejieImmutableSeparator" })
syn.match("jiejieImmutable", [[\( immutable\)\?]], { contained = true, conceal = true, nextgroup = "jiejieChangeIdSeparator" })
syn.match("jiejieChangeId", "[^∵]\\+", { contained = true, conceal = true, nextgroup = "jiejieAuthorEmailSeparator" })
syn.match("jiejieAuthorEmail", "[^≁∶]\\+", {
  contained = true,
  nextgroup = { "jiejieAuthorRealEmailSeparator", "jiejieDivergentSeparator" },
})
syn.match("jiejieAuthorRealEmail", "[^∶]*", { contained = true, conceal = true, nextgroup = "jiejieDivergentSeparator" })
syn.match("jiejieDivergent", [[\( divergent\)\?]], { contained = true, conceal = true, nextgroup = "jiejieCommitIdSeparator" })
syn.match("jiejieCommitId", "[a-z0-9]\\+", { contained = true, conceal = true, nextgroup = "jiejieWorkingCopySeparator" })
syn.match("jiejieWorkingCopy", [[\( current working copy\)\?]], {
  contained = true,
  conceal = true,
  nextgroup = "jiejieParentsSeparator",
})
syn.match("jiejieParents", "[0-9]\\+", { contained = true, conceal = true, nextgroup = "jiejieSignatureSeparator" })
syn.match("jiejieSignatureGood", " 🔒", { contained = true })
syn.match("jiejieSignatureUnknown", " ⚠", { contained = true })
syn.match("jiejieSignatureUnknown", " ⚠️", { contained = true })
syn.match("jiejieSignatureInvalid", " 🚫", { contained = true })

syn.links(syn.HEADER_LINKS)
syn.links(syn.FILE_LINKS)
syn.links(syn.CONVENTIONAL_LINKS)
syn.links({
  jiejieChangeEmpty = "String",
  jiejieChangeMessage = "Normal",
  jiejieChangeMessageEmpty = "String",
  jiejieChangeStatusConflict = "Error",
  jiejieChangeStatusCurrent = "Todo",
  jiejieChangeStatusMutable = "Normal",
  jiejieChangeStatusImmutable = "Constant",
  jiejieElided = "NonText",
  jiejieGitHead = "Include",
  jiejieChangeIdShort = "Identifier",
  jiejieChangeIdShortDivergent = "Error",
  jiejieBookmark = "Constant",
  jiejieTag = "Tag",
  jiejieConflict = "Error",
  jiejieWorkspaces = "Directory",
  jiejieAuthorEmail = "Special",
  jiejieSignatureGood = "Added",
  jiejieSignatureUnknown = "WarningMsg",
  jiejieSignatureInvalid = "Error",
})

syn.finish("jiejie")
