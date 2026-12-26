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

("Genera takes the column widths of a column-wise item list from the wrong items, so that items can overlap"
 "items-full.column-wise")

("Genera takes every column of an item list with :max-width to be as wide as the widest item, the fork uses the real widths and can fit more columns"
 "items-full.max-width")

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

("Genera keeps the space that it prints after a separator, so it cannot read its own text for subsets and strings"
 "round-trip.subset"
 "accept.subset-spaces"
 "accept-position.subset-spaces"
 "accept-type.subset-spaces"
 "round-trip.enumerated")

("Presentation type predicates"
 "subtype.(or integer string).integer"
 "subtype.(sequence integer).sequence")

("Genera signals an error for the name of a command table, against the specification"
 "command.present.base"
 "command.present.show"
 "command.present.copy"
 "command.present.unnamed"
 "command.present.unknown")

("Genera takes a minus sign typed first for the first digit, so that minus and two make minus eight"
 "editor.numeric-backward")

("Genera stops inside a vector and at a parenthesis in a string going forward, though not going backward"
 "editor.forward-sexp-vector"
 "editor.forward-sexp-parenthesis-in-string")

("Genera swaps the last separator character with the separators before it, or splits an expression, when it transposes things that are not exactly one character apart"
 "editor.transpose-sexps-adjacent"
 "editor.transpose-sexps-two-spaces"
 "editor.transpose-words-comma")

("Genera changes no word when the count is too large for Meta-U, though Meta-C changes those there are, and Meta-C ignores the sign"
 "editor.upcase-word-count-too-large"
 "editor.capitalize-word-minus")

("Genera enters a character typed after a count below one at the end instead of at the cursor"
 "editor.numeric-typed-minus")

("A single deletion joins the kill before it, a count selects a kill to yank, and words end at punctuation in Genera"
 "editor.delete-after-kill"
 "editor.yank-count"
 "editor.forward-word-punctuation")

("An unbound control key ends the input in Genera and is ignored in the fork"
 "editor.control-meta-d"
 "editor.control-parenthesis")

("Genera does not return from an ambiguous choice"
 "accept.member-ambiguous")

("Genera signals an array error when it copies the text of an empty history"
 "copy-text.empty")

("Genera drops the half unit from the center of a rectangle with integer edges"
 "geometry.center.odd")

("MAKE-RECTANGLE* returns a standard bounding rectangle in the fork, which can be moved"
 "geometry.set-position.rectangle")

("Genera moves the record with its starting cursor position, against the specification"
 "record.set-start-cursor-position")

("Fonts are scaled to any size in the fork"
 "text.style-mapping-exists-p.size")

("The medium of a stream that records output only records in the fork, so that no text can be drawn on it"
 "draw.medium-string")

("Genera places the bounding rectangle of the record of a pixmap at the origin instead of where the pixmap is drawn"
 "shape.pixmap")

("The bounding rectangle of a Bezier curve holds its control points in Genera and only the curve in the fork"
 "shape.bezier.filled"
 "shape.bezier.moved")

("A toggle button without an indicator type is a check box in the fork and a radio button on Genera"
 "name.gadget-indicator-type.default")

("The fork accepts a completion with an option pane and a bounded real with a slider in a gadget dialog"
 "name.decode-indirect-view.choices")

("Genera checks only the parameters of an integer type in PRESENTATION-TYPEP-METHOD, the fork the object too"
 "name.presentation-typep-method")

("Genera keeps the first items of a list pane as objects of its own, the fork as they were given"
 "name.set-gadget-items")

("ACTIVITY-QUIT on Genera stops one frame and runs the next, the fork stops all frames and ends the activity"
 "activity.quit")

("Palettes on Genera have no method for changing their colors, so that WITH-DELAYED-RECOLORING always signals an error"
 "palette.delayed-recoloring")

("The fork signals an error for a layered color outside its set, Genera returns one that cannot be drawn with"
 "palette.layered-color.outside")
