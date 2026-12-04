if exists("b:current_syntax")
  finish
endif
scriptencoding utf-8

syn sync fromstart
syn spell notoplevel

syn match jiejieAnnotateChangeId /^[a-z0-9]\+/ nextgroup=jiejieAnnotateAuthor,jiejieAnnotateDate skipwhite
syn match jiejieAnnotateAuthor /\%(\d\{4}-\d\{2}-\d\{2}\)\@![^ ]\+/ contained nextgroup=jiejieAnnotateDate skipwhite
syn match jiejieAnnotateDate /\d\{4}-\d\{2}-\d\{2} \d\{2}:\d\{2}/ contained nextgroup=jiejieAnnotateLineNr skipwhite
syn match jiejieAnnotateLineNr /\d\+$/ contained

hi def link jiejieAnnotateChangeId Identifier
hi def link jiejieAnnotateAuthor Type
hi def link jiejieAnnotateDate Comment
hi def link jiejieAnnotateLineNr LineNr

let b:current_syntax = "jiejie_annotate"
