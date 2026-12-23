("Genera answers from the members of a lazy region set, so the intersection and difference of areas contain points outside them"
 "region.difference.a.a"
 "region.intersection.a.b"
 "region.difference.a.b"
 "region.difference.a.far"
 "region.intersection.a.inner"
 "region.difference.a.inner"
 "region.intersection.inner.a"
 "region.difference.inner.a"
 "region.intersection.a.edge"
 "region.difference.a.edge")

("Genera signals an error for containment tests on an ellipse"
 "region.contains.triangle.circle"
 "region.intersects.triangle.circle"
 "region.circle.contains-corner")

("Genera does not decompose a region set into bands"
 "region.set.normalize.x"
 "region.set.normalize.y")

("A point is one unit wide in Genera and a zero-size rectangle stays an area"
 "region.bounds.point"
 "region.rectangle.degenerate")

("Rotations and reflections are rigid, and reflections scale evenly, only in the fork"
 "transformation.predicates.quarter"
 "transformation.predicates.reflect")

("Genera signals an error for an item list whose last row or column is not full"
 "items.three-columns"
 "items.two-rows"
 "items.column-wise"
 "items.max-width"
 "items.no-initial-spacing")

("Item list columns have equal widths in Genera and their own widths in the fork"
 "items-full.three-columns"
 "items-full.two-rows"
 "items-full.column-wise"
 "items-full.max-width"
 "items-full.no-initial-spacing")

("Genera separates the subtrees of a graph by one more within-generation separation"
 "graph.nodes.tree"
 "graph.nodes.vertical"
 "graph.nodes.centered")

("Output record bounds of drawing functions differ by half-unit rounding or shape"
 "bounds.point"
 "bounds.line"
 "bounds.thick-line"
 "bounds.rectangle-outline"
 "bounds.polygon-outline"
 "bounds.polyline"
 "bounds.circle"
 "bounds.circle-outline"
 "bounds.ellipse"
 "bounds.ellipse-tilted"
 "bounds.arc"
 "bounds.oval"
 "bounds.arrow"
 "bounds.points"
 "bounds.lines")

("Printed form of keywords, subsets, sequences and enumerated sequences"
 "present.keyword"
 "present-acceptably.keyword"
 "present.subset"
 "present-acceptably.subset"
 "present.sequence"
 "present-acceptably.sequence"
 "present.sequence-semicolon"
 "present-acceptably.sequence-semicolon"
 "present.enumerated"
 "present-acceptably.enumerated")

("Round trips of characters, subsets and enumerated sequences"
 "round-trip.character"
 "round-trip.subset"
 "round-trip.enumerated")

("Presentation type predicates"
 "subtype.(or integer string).integer"
 "subtype.(sequence integer).sequence")

("Presentation type of an object"
 "type-of.keyword"
 "type-of.null"
 "type-of.list")

("Type descriptions omit ranges, bases and elements, print numerals, or signal an error for abbreviations"
 "describe-plural.integer"
 "describe.range"
 "describe-plural.range"
 "describe.from"
 "describe-plural.from"
 "describe.up-to"
 "describe-plural.up-to"
 "describe.hex"
 "describe-plural.hex"
 "describe-plural.string"
 "describe-plural.boolean"
 "describe.member"
 "describe-plural.member"
 "describe.sequence"
 "describe-plural.sequence"
 "describe.or"
 "describe-plural.or"
 "describe.subset"
 "describe-plural.subset"
 "describe.null-or"
 "describe-plural.null-or"
 "describe-plural.described"
 "describe-plural.user")

("Genera requires a command table object and signals an error for its name"
 "command.present.base"
 "command.present.show"
 "command.present.copy"
 "command.present.unnamed"
 "command.present.unknown")

("Command names are found without regard to case only in Genera"
 "command.find.lower")

("Commands and command names cannot be accepted from a string in the fork"
 "command.parse.plain"
 "command.parse.lower"
 "command.parse.abbreviated"
 "command.parse.inherited"
 "command.parse.two"
 "command.parse.quoted"
 "command.parse.member"
 "command.parse.keyword"
 "command.parse.missing"
 "command.parse.wrong-type"
 "command.parse.unknown"
 "command-name.accept.exact"
 "command-name.accept.prefix"
 "command-name.accept.unknown")

("Unparsed commands have a trailing space or lower-case keyword names in the fork"
 "command.unparse.colour"
 "command.unparse-acceptably.colour"
 "command.unparse.keyword"
 "command.unparse-acceptably.keyword"
 "command.unparse.base"
 "command.unparse-acceptably.base"
 "command.unparse.partial"
 "command.unparse-acceptably.partial")

("S-expression commands and parenthesis insertion are missing from the input editor"
 "editor.forward-sexp"
 "editor.backward-sexp"
 "editor.delete-sexp"
 "editor.rubout-sexp"
 "editor.make-parentheses"
 "editor.transpose-sexps")

("Word case commands are missing from the input editor"
 "editor.upcase-word"
 "editor.downcase-word"
 "editor.capitalize-word")

("Input editor transposition of words, yank-next and scrolling behave differently"
 "editor.transpose-words"
 "editor.yank-next"
 "editor.scroll-forward")

("Digits and minus with Control are not numeric arguments in the fork"
 "editor.numeric-forward"
 "editor.numeric-delete"
 "editor.numeric-backward")

("An unbound control key ends the input in Genera and is ignored in the fork"
 "editor.control-meta-d"
 "editor.control-parenthesis")

("The end position returned by accept-from-string counts the terminator in the fork"
 "accept-position.integer"
 "accept-position.integer-spaces"
 "accept-position.integer-trailing"
 "accept-position.integer-plus"
 "accept-position.integer-in-range"
 "accept-position.integer-hex"
 "accept-position.float"
 "accept-position.float-integer"
 "accept-position.ratio"
 "accept-position.number-exponent"
 "accept-position.string-spaces"
 "accept-position.string-comma"
 "accept-position.string-exact"
 "accept-position.keyword"
 "accept-position.keyword-colon"
 "accept-position.symbol"
 "accept-position.symbol-qualified"
 "accept-position.boolean-yes"
 "accept-position.boolean-lower"
 "accept-position.boolean-prefix"
 "accept-position.member-exact"
 "accept-position.member-lower"
 "accept-position.member-prefix"
 "accept-position.alist"
 "accept-position.subset"
 "accept-position.sequence"
 "accept-position.sequence-spaces"
 "accept-position.enumerated"
 "accept-position.or-first"
 "accept-position.or-second"
 "accept-position.and"
 "accept-position.null-or-none"
 "accept-position.null-or-value"
 "accept-position.token"
 "accept-position.type-or-string"
 "accept-position.expression"
 "accept-position.form"
 "accept-position.character")

("Accepted values differ or accepting signals a parse error"
 "accept.float-integer"
 "accept-type.float-integer"
 "accept.keyword"
 "accept-type.keyword"
 "accept-type.and"
 "accept-type.null-or-none"
 "accept.character"
 "accept-type.character"
 "accept.default.empty"
 "accept.bounds"
 "accept.member-ambiguous")
