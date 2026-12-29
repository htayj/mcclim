(cl:in-package #:clim-properties)

(define-regression formatting.border.underline-follows-the-baseline.pin-1
  formatting.border.underline-follows-the-baseline
  "a")

(define-regression formatting.cell.accepts-nil-minimum.pin-1
  formatting.cell.accepts-nil-minimum
  :min-width)

(define-regression formatting.cell.fits-its-output.pin-1
  formatting.cell.fits-its-output
  1 0 (:box 1 1))

(define-regression formatting.filling.default-width-is-80-characters.pin-1
  formatting.filling.default-width-is-80-characters
  27)

(define-regression formatting.filling.flushing-does-not-split-words.pin-1
  formatting.filling.flushing-does-not-split-words
  (:words "a" "aa" "aaaaa" "aaaa") 80)

(define-regression formatting.filling.keeps-long-words-whole.pin-1
  formatting.filling.keeps-long-words-whole
  17)

(define-regression formatting.filling.needs-no-flush.pin-1
  formatting.filling.needs-no-flush
  (:words "a" "aaaa" "aaaa" "aaa") 80)

(define-regression formatting.filling.obeys-break-characters.pin-1
  formatting.filling.obeys-break-characters
  (:words "aaaa" "aaaaa" "aaa") 80)

(define-regression formatting.filling.prefix-follows-newlines.pin-1
  formatting.filling.prefix-follows-newlines
  "a" "a")

(define-regression formatting.graph.cutoff-keeps-shallower-nodes.pin-1
  formatting.graph.cutoff-keeps-shallower-nodes
  (:graph (:node 1 1 0 1) (:node 1 1 0) (:node 1 1 0) (:node 1 1)) 3)

(define-regression formatting.graph.maximized-roots-may-be-inferiors.pin-1
  formatting.graph.maximized-roots-may-be-inferiors
  (:graph (:node 1 1 0) (:node 1 1)))

(define-regression formatting.indenting.indents-tables.pin-1
  formatting.indenting.indents-tables
  0 2 nil)

(define-regression formatting.indenting.keeps-line-heights.pin-1
  formatting.indenting.keeps-line-heights
  0 nil () ((:table 2)) ())

(define-regression formatting.indenting.keeps-line-heights.pin-2
  formatting.indenting.keeps-line-heights
  0 nil ((:table 2)) () ())

(define-regression formatting.indenting.keeps-line-heights.pin-3
  formatting.indenting.keeps-line-heights
  0 0 () ((:table 2)) ())

(define-regression formatting.indenting.keeps-line-heights.large-letters-before
  formatting.indenting.keeps-line-heights
  0 nil ((:large)) () ())

(define-regression formatting.indenting.keeps-line-heights.large-letters-inside
  formatting.indenting.keeps-line-heights
  0 0 () ((:large)) ())

(define-regression formatting.indenting.leaves-earlier-output-alone.pin-1
  formatting.indenting.leaves-earlier-output-alone
  2 "a")

(define-regression formatting.indenting.needs-no-final-newline.pin-1
  formatting.indenting.needs-no-final-newline
  2 (:words "a"))

(define-regression formatting.grid-keeps-its-place-when-a-cell-grows.rows
    formatting.grid-keeps-its-place-when-a-cell-grows :rows 28 21)
(define-regression formatting.grid-keeps-its-place-when-a-cell-grows.columns
    formatting.grid-keeps-its-place-when-a-cell-grows :columns 28 21)
(define-regression formatting.grid-keeps-its-place-when-a-cell-grows.gap
    formatting.grid-keeps-its-place-when-a-cell-grows :gap 28 21)
(define-regression formatting.grid-keeps-its-place-when-a-cell-grows.initial
    formatting.grid-keeps-its-place-when-a-cell-grows :initial 28 21)
(define-regression formatting.grid-keeps-its-place-when-a-cell-grows.automatic
    formatting.grid-keeps-its-place-when-a-cell-grows :automatic 28 21)
(define-regression formatting.grid-keeps-its-place-when-a-cell-grows.table
    formatting.grid-keeps-its-place-when-a-cell-grows :table 28 21)

(define-regression formatting.item-list.columns-align.pin-1
  formatting.item-list.columns-align
  (:boxes (:box 1 1) (:box 1 1) (:box 2 1) (:box 1 1)) 2)

(define-regression formatting.item-list.equalized-columns-are-as-wide-as-the-widest-cell.pin-1
  formatting.item-list.equalized-columns-are-as-wide-as-the-widest-cell
  (:boxes (:box 10 10) (:box 20 10) (:box 30 10)) nil :n-rows 2 6 4 :format-items)

(define-regression formatting.item-list.initial-spacing.pin-1
  formatting.item-list.initial-spacing
  (:boxes (:box 1 1)) 1 3 0)

(define-regression formatting.item-list.skips-intervening-records.pin-1
  formatting.item-list.skips-intervening-records
  (:boxes (:box 1 1) (:box 1 1)) 1)

(define-regression formatting.item-list.too-many-items-ignore-n-rows.pin-1
  formatting.item-list.too-many-items-ignore-n-rows
  (:boxes (:box 1 1) (:box 1 1)) 1 1 nil)

(define-regression formatting.line-breaks.no-margin-breaks-at-newlines.pin-1
  formatting.line-breaks.no-margin-breaks-at-newlines
  " a" t)

(define-regression formatting.table.keeps-the-page-width.bordered-rows
    formatting.table.keeps-the-page-width nil 175 nil)
(define-regression formatting.table.keeps-the-page-width.intervening-text
    formatting.table.keeps-the-page-width nil 135 t)
(define-regression formatting.table.keeps-the-page-width.nested
    formatting.table.keeps-the-page-width t 175 t)

(define-regression formatting.table.graphics-outside-the-rows.at-zero
    formatting.table.graphics-outside-the-rows nil 50 30)
(define-regression formatting.table.graphics-outside-the-rows.at-the-cursor
    formatting.table.graphics-outside-the-rows t 50 30)

(define-regression formatting.table.adjusting-again-keeps-the-cells-in-place.right
    formatting.table.adjusting-again-keeps-the-cells-in-place :right 21)
(define-regression formatting.table.adjusting-again-keeps-the-cells-in-place.center
    formatting.table.adjusting-again-keeps-the-cells-in-place :center 21)
(define-regression formatting.table.adjusting-again-keeps-the-cells-in-place.half-pixel
    formatting.table.adjusting-again-keeps-the-cells-in-place :center 24)
(define-regression formatting.table.adjusting-again-keeps-the-cells-in-place.narrower
    formatting.table.adjusting-again-keeps-the-cells-in-place :narrower 21)
(define-regression formatting.table.adjusting-again-keeps-the-cells-in-place.empty-column
    formatting.table.adjusting-again-keeps-the-cells-in-place :empty-column 21)
(define-regression formatting.table.adjusting-again-keeps-the-cells-in-place.empty-row
    formatting.table.adjusting-again-keeps-the-cells-in-place :empty-row 21)
(define-regression formatting.table.adjusting-again-keeps-the-cells-in-place.empty-cell
    formatting.table.adjusting-again-keeps-the-cells-in-place :empty-cell 21)
(define-regression formatting.table.adjusting-again-keeps-the-cells-in-place.minimum
    formatting.table.adjusting-again-keeps-the-cells-in-place :minimum 21)

(define-regression formatting.table.graphics-align-at-the-bottom.pin-1
  formatting.table.graphics-align-at-the-bottom
  ((:box 1 1) (:box 1 2)))

(define-regression formatting.table.graphics-start-at-the-cursor.pin-1
  formatting.table.graphics-start-at-the-cursor
  (:box 1 1) 0 0)

(define-regression formatting.table.multiple-columns-accept-uneven-columns.pin-1
  formatting.table.multiple-columns-accept-uneven-columns
  (:table (:options 0 0 nil) (:row (:cell "a" :left :baseline))
   (:row (:cell "a" :left :baseline) (:cell "a" :left :baseline)))
  1)

(define-regression formatting.table.starts-at-the-cursor-it-does-not-move.pin-1
  formatting.table.starts-at-the-cursor-it-does-not-move
  (:table (:options 0 0 nil) (:row (:cell "a" :left :baseline))) 0 1)

(define-regression formatting.text-size.cursor-advances-by-the-width.pin-1
  formatting.text-size.cursor-advances-by-the-width
  ".")

(define-regression formatting.text-size.cursor-advances-by-the-width.pin-2
  formatting.text-size.cursor-advances-by-the-width
  "T")

(define-regression formatting.line-breaks.always-ends.pin-1
  formatting.line-breaks.always-ends
  " a" 1 nil 0 :words nil)

(define-regression formatting.line-breaks.always-ends.pin-2
  formatting.line-breaks.always-ends
  "a" 0 -4 0 :words nil)

(define-regression formatting.line-breaks.always-ends.pin-3
  formatting.line-breaks.always-ends
  "aa" 1 -4 0 :words nil)

(define-regression formatting.table.cells-default-to-the-top.pin-1
    formatting.table.cells-default-to-the-top
  ((:cell (:box 1 1) :default) (:cell (:box 1 2) :default)))

(define-regression formatting.table.nested-tables-align.pin-1
  formatting.table.nested-tables-align
  (:table (:options 0 0 nil)
          (:row (:cell (:table (:options 0 0 nil)
                               (:row (:cell (:box 1 1) :left :baseline)))
                       :left :baseline))
          (:row (:cell (:box 1 1) :left :baseline))))

(define-regression formatting.table.nested-tables-align-on-their-text.pin-1
  formatting.table.nested-tables-align-on-their-text
  ((:box 1 1)) "a" nil 0)

(define-regression formatting.table.nested-tables-align-on-their-text.pin-2
  formatting.table.nested-tables-align-on-their-text
  ((:box 1 1)) "a" t 0)

(define-regression formatting.border.surrounds-the-padded-output.border-padding-dropped
    formatting.border.surrounds-the-padded-output
    "a" :rectangle 2 nil)

(define-regression formatting.textual-list.matches-the-specification.conjunction-dropped
    formatting.textual-list.matches-the-specification
    ("" "") nil nil "and")

(define-regression formatting.filling.breaks-between-words.fills-one-word-too-few
    formatting.filling.breaks-between-words
    (:words "a" "aaaaaa" "aaaaaa") 80)

(define-regression formatting.filling.breaks-between-words.fills-one-word-too-many
    formatting.filling.breaks-between-words
    (:words "aaaa" "aaa" "aaaaaa" "a") 80)

(define-regression formatting.table.multiple-columns-keep-rows.widths-from-the-first-row
    formatting.table.multiple-columns-keep-rows
    (:table (:options 0 0 t)
     (:row (:cell "a" :left :baseline) (:cell "aa" :left :baseline))) 1)

(define-regression formatting.table.multiple-columns-keep-rows.x-spacing-ignored
    formatting.table.multiple-columns-keep-rows
    (:table (:options 1 0 nil)
     (:row (:cell "a" :left :baseline) (:cell "a" :left :baseline))) 1)

(define-regression formatting.border.highlighting-keeps-the-bounds.pin-1
  formatting.border.highlighting-keeps-the-bounds
  "a" :rounded 0 43)

(define-regression formatting.page.text-starts-at-the-margins.lower-than-its-margins
    formatting.page.text-starts-at-the-margins 60 4 (5 5 5 5) :wrap "Text")

(define-regression formatting.page.text-starts-at-the-margins.narrower-than-its-margins
    formatting.page.text-starts-at-the-margins 4 60 (5 5 5 5) :wrap "Text")

(define-regression formatting.page.text-starts-at-the-margins.words-on-a-page-without-width
    formatting.page.text-starts-at-the-margins 4 60 (5 5 5 5) :wrap* "Two words")

(define-regression formatting.text-size.recording-changes-nothing.current-style
  formatting.text-size.recording-changes-nothing
  "Wj" (:text-style :fix :roman 8) (:text-style :serif :bold 20) nil)

(define-regression formatting.text-size.recording-changes-nothing.italic-in-bold
  formatting.text-size.recording-changes-nothing
  "" (:text-style :fix :roman 8) (:text-style :fix :bold 8) (:text-style :serif :italic 8))

(define-regression formatting.text-size.recording-changes-nothing.italic-in-bold-in-italic
  formatting.text-size.recording-changes-nothing
  "" (:text-style :fix :italic 8) (:text-style :fix :bold 8) (:text-style :serif :italic 8))

(define-regression formatting.character-width.is-the-advance.narrow
  formatting.character-width.is-the-advance
  #\j (:text-style :fix :roman 14) (:text-style :serif :italic 24) nil)

(define-regression formatting.character-width.is-the-advance.incomplete-style
  formatting.character-width.is-the-advance
  #\M (:text-style :fix :roman 30) (:text-style :serif :roman 10) t)

(define-regression formatting.character-width.is-the-advance.newline
  formatting.character-width.is-the-advance
  #\Newline (:text-style :fix :roman 14) (:text-style :fix :roman 14) nil)

(define-regression formatting.table.text-goes-on-at-the-last-line.two-rows
    formatting.table.text-goes-on-at-the-last-line
  (:table (:options 5 5 nil)
   (:row (:cell (:box 10 10) :left :top)) (:row (:cell (:box 20 30) :left :top)))
  1)

(define-regression formatting.indenting.keeps-line-heights.text-ends-at-the-margin
  formatting.indenting.keeps-line-heights
  2 16 ((:large) (:text "a")) nil ((:large)))

(define-regression formatting.indenting.keeps-line-heights.fresh-line-at-the-margin
  formatting.indenting.keeps-line-heights
  18 nil ((:large) (:text "a")) ((:large)) ())

(define-regression formatting.indenting.keeps-line-heights.fresh-line-in-two-indentations
  formatting.indenting.keeps-line-heights
  18 16 ((:large) (:text "a")) ((:large)) ((:large)))

(define-regression formatting.indenting.keeps-line-heights.fresh-line-after-a-table
  formatting.indenting.keeps-line-heights
  4 nil ((:table 1)) ((:large)) nil)

(define-regression formatting.indenting.keeps-line-heights.fresh-line-after-text-and-a-table
  formatting.indenting.keeps-line-heights
  11 16 ((:text "aaca")) ((:table 1) (:large)) nil)

(define-regression formatting.indenting.keeps-line-heights.fresh-line-after-text-and-four-rows
  formatting.indenting.keeps-line-heights
  11 16 ((:text "aaca")) ((:table 4) (:large)) nil)

(define-regression formatting.indenting.keeps-line-heights.small-letters-after-large-ones-inside
  formatting.indenting.keeps-line-heights
  0 nil nil ((:large)) ((:text "a")))

(define-regression formatting.indenting.keeps-line-heights.large-letters-after-small-ones
    formatting.indenting.keeps-line-heights
  0 nil ((:text "a")) ((:text "b") (:large)) ((:text "c")))

(define-regression formatting.graph.one-root-is-a-list-of-one.options-are-passed-on
    formatting.graph.one-root-is-a-list-of-one
  (:graph (:node 10 5) (:node 20 8 0) (:node 7 9 0)) :tree :vertical t 33 2 nil)

(define-regression formatting.graph.one-root-has-key-and-test.two-ways-to-a-node
    formatting.graph.one-root-has-key-and-test
  (:graph (:node 1 1 0 1) (:node 1 1 0) (:node 1 1)))

(define-regression formatting.graph.objects-need-not-be-stored.cycle
    formatting.graph.objects-need-not-be-stored
  (:graph (:node 10 5 1) (:node 20 8 0) (:node 7 9 0)) :cyclic :horizontal 4)

(define-regression formatting.graph.arc-drawer-gets-the-objects.two-ways-to-a-node
    formatting.graph.arc-drawer-gets-the-objects
  (:graph (:node 1 1 0 1) (:node 1 1 0) (:node 1 1)) :dag :horizontal 3 nil)

(define-regression formatting.graph.loops-join-a-node-with-itself.same-object-twice
    formatting.graph.loops-join-a-node-with-itself
  :horizontal 2)

(define-regression formatting.graph.objects-need-not-be-stored.own-child
    formatting.graph.objects-need-not-be-stored
  (:graph (:node 10 5 0 1) (:node 20 8 1)) :cyclic :vertical 3)

(define-regression formatting.text.takes-its-room-unrecorded.size-inside
    formatting.text.takes-its-room-unrecorded
  "ag" 40 :inside)

(define-regression formatting.text.takes-its-room-unrecorded.size-outside
    formatting.text.takes-its-room-unrecorded
  "ag" 40 :outside)

(define-regression formatting.extents-are-read-a-few-times-for-each-cell.rows
  formatting.extents-are-read-a-few-times-for-each-cell
  :rows)

(define-regression formatting.extents-are-read-a-few-times-for-each-cell.column
  formatting.extents-are-read-a-few-times-for-each-cell
  :column)

(define-regression formatting.extents-are-read-a-few-times-for-each-cell.multiple-columns
  formatting.extents-are-read-a-few-times-for-each-cell
  :multiple-columns)

(define-regression formatting.extents-are-read-a-few-times-for-each-cell.item-list
  formatting.extents-are-read-a-few-times-for-each-cell
  :item-list)

(define-regression formatting.table.extents-cover-the-cells.rows
  formatting.table.extents-cover-the-cells
  (:table (:options 5 5 nil)
          (:row (:cell "ab" :left :top) (:cell (:box 9 20) :right :center))
          (:row (:cell (:box 30 8) :left :bottom) (:cell "abc" :center :baseline)))
  nil 2 t)

(define-regression formatting.table.borders-surround-what-the-table-moved.row
  formatting.table.borders-surround-what-the-table-moved
  (:table (:options 5 5 nil)
          (:row (:cell "ab" :left :top) (:cell (:box 9 20) :right :center))
          (:row (:cell (:box 30 8) :left :bottom) (:cell "abc" :center :top)))
  :row nil)

(define-regression formatting.table.borders-surround-what-the-table-moved.cell
  formatting.table.borders-surround-what-the-table-moved
  (:table (:options 5 5 nil)
          (:row (:cell "ab" :left :top) (:cell (:box 9 20) :right :center))
          (:row (:cell (:box 30 8) :left :bottom) (:cell "abc" :center :top)))
  :cell nil)

(define-regression formatting.table.borders-surround-what-the-table-moved.content
  formatting.table.borders-surround-what-the-table-moved
  (:table (:options 5 5 nil)
          (:row (:cell "ab" :left :top) (:cell (:box 9 20) :right :center))
          (:row (:cell (:box 30 8) :left :bottom) (:cell "abc" :center :top)))
  :content nil)

(define-regression formatting.table.lines-follow-the-text-inside-a-row.underline
  formatting.table.lines-follow-the-text-inside-a-row
  :underline ("ab" "cde" "a") 10 nil)

(define-regression formatting.table.lines-follow-the-text-inside-a-row.crossout-beside-an-empty-cell
  formatting.table.lines-follow-the-text-inside-a-row
  :crossout ("ab" "cde" "a") 10 t)

(define-regression formatting.table.rows-of-an-own-class-are-laid-out.two-rows
  formatting.table.rows-of-an-own-class-are-laid-out
  (:table (:options 5 5 nil)
          (:row (:cell "ab" :left :top) (:cell (:box 9 20) :right :center))
          (:row (:cell (:box 30 8) :left :bottom) (:cell "abc" :center :top))))

(define-regression formatting.indenting.keeps-line-heights.table-in-two-indentations
    formatting.indenting.keeps-line-heights
  53 0 ((:text "aacaaa") (:table 1)) ((:table 1) (:table 1) (:text "a")) ((:fresh) (:large)))

(define-regression formatting.indenting.text-that-ends-at-the-margin-stays.table-in-two-indentations
    formatting.indenting.text-that-ends-at-the-margin-stays
  0 "a" ((:table 2)))

(define-regression formatting.indenting.text-that-ends-at-the-margin-stays.after-a-table
    formatting.indenting.text-that-ends-at-the-margin-stays
  nil "a" ((:table 2)))

(define-regression formatting.filling.indentation-moves-the-lines.fill-in-an-indentation
    formatting.filling.indentation-moves-the-lines
  1 154 t ((:large "ac a ") (:table 1) (:presented "aac aaa ") (:presented "aaaa aaa a ")))

(define-regression formatting.filling.indentation-moves-the-lines.indentation-in-a-fill
    formatting.filling.indentation-moves-the-lines
  24 130 nil ((:large "a aa aa ") (:text "aaa ")))

(define-regression formatting.filling.breaks-between-words-of-two-sizes.large-word-breaks-the-line
    formatting.filling.breaks-between-words-of-two-sizes
  130 ((:text "aaaaaa bbbbbb ") (:large "aa ") (:text "c ")))

(define-regression formatting.table.lines-follow-the-text-inside-a-table.table
  formatting.table.lines-follow-the-text-inside-a-table
  :underline :table ("ab" "cde") 10)

(define-regression formatting.table.lines-follow-the-text-inside-a-table.nested
  formatting.table.lines-follow-the-text-inside-a-table
  :crossout :nested ("ab" "cde") 10)

(define-regression formatting.table.lines-follow-the-text-inside-a-table.column
  formatting.table.lines-follow-the-text-inside-a-table
  :underline :column ("ab" "cde") 10)

(define-regression formatting.indenting.lines-have-the-height-of-their-text.large-letters-inside
    formatting.indenting.lines-have-the-height-of-their-text
  (:indented :presented) ((:text "a ")) ((:large "b ") (:newline)) ((:text "c ") (:newline)))

(define-regression formatting.text.a-piece-is-measured-twice.one-word
  formatting.text.a-piece-is-measured-twice
  ("abc"))

(define-regression formatting.text.a-piece-is-measured-twice.three-pieces
  formatting.text.a-piece-is-measured-twice
  ("abc" "de" "f"))

(define-regression formatting.table.several-stand-on-a-line.letters
  formatting.table.several-stand-on-a-line
  :rows :letters 3 nil)

(define-regression formatting.table.several-stand-on-a-line.large-letters
  formatting.table.several-stand-on-a-line
  :item-list :large 2 nil)

(define-regression formatting.table.several-stand-on-a-line.flat-boxes
  formatting.table.several-stand-on-a-line
  :columns :flat-box 3 nil)

(define-regression formatting.table.ends-above-the-largest-letters-of-the-line.large-beside-small
  formatting.table.ends-above-the-largest-letters-of-the-line
  ((((:large)) ((:small)))) nil nil)

(define-regression formatting.table.ends-above-the-largest-letters-of-the-line.large-above-boxes
  formatting.table.ends-above-the-largest-letters-of-the-line
  ((((:large)))) t nil)

(define-regression formatting.table.ends-above-the-largest-letters-of-the-line.large-above-small
  formatting.table.ends-above-the-largest-letters-of-the-line
  ((((:large))) (((:small)))) nil nil)

(define-regression formatting.table.ends-above-the-largest-letters-of-the-line.new-line-in-a-cell
  formatting.table.ends-above-the-largest-letters-of-the-line
  ((((:large) (:small)))) nil nil)

(define-regression formatting.table.ends-above-the-largest-letters-of-the-line.large-before-the-table
  formatting.table.ends-above-the-largest-letters-of-the-line
  ((((:small)))) nil :large)

(define-regression formatting.table.an-image-on-the-line-is-no-text.higher-than-the-table
  formatting.table.an-image-on-the-line-is-no-text
  100 "ab")

(define-regression formatting.text.a-line-ends-where-a-search-of-all-text-ends-it.words
  formatting.text.a-line-ends-where-a-search-of-all-text-ends-it
  ((:text "abc ab") (:text "c abc ") (:large "ab a") (:text "abcd a"))
  60 :left-to-right :wrap* 3)

(define-regression formatting.text.a-line-ends-where-a-search-of-all-text-ends-it.images
  formatting.text.a-line-ends-where-a-search-of-all-text-ends-it
  ((:image 30) (:text "abc") (:image 40) (:image 50) (:text "a b")) 60 :left-to-right :wrap 1)

(define-regression formatting.text.a-line-ends-where-a-search-of-all-text-ends-it.right-to-left
  formatting.text.a-line-ends-where-a-search-of-all-text-ends-it
  ((:text "abc ab") (:image 20) (:text "c abc ") (:large "ab a")) 60 :right-to-left :wrap* 2)

(define-regression formatting.text.a-line-ends-where-a-search-of-all-text-ends-it.no-room
  formatting.text.a-line-ends-where-a-search-of-all-text-ends-it
  ((:text "abc")) 5 :left-to-right :wrap 1)

(define-regression formatting.text.a-long-text-is-measured-in-proportion.pin
  formatting.text.a-long-text-is-measured-in-proportion
  200)

(define-regression formatting.text.the-search-for-a-line-end-is-a-bisection.uneven
  formatting.text.the-search-for-a-line-end-is-a-bisection
  (1 1 1 1 1 1 1 1 1 1 1 1 1 1 40 40 40 40) 90 16)

(define-regression formatting.text.the-search-for-a-line-end-is-a-bisection.nothing-moves
  formatting.text.the-search-for-a-line-end-is-a-bisection
  (0 0 0 0 50 0 0) 10 3)

(define-regression formatting.text.more-text-does-not-move-the-cursor-back.pictures
  formatting.text.more-text-does-not-move-the-cursor-back
  "a" -50 5 :fix :roman :normal)

(define-regression formatting.text.more-text-does-not-move-the-cursor-back.pairs
  formatting.text.more-text-does-not-move-the-cursor-back
  "AVAWA.T.,V.fjLT'\"" 0 10 :serif :italic 30)

(define-regression formatting.table.a-changed-cell-has-the-height-of-its-new-text.large-letters-added
  formatting.table.a-changed-cell-has-the-height-of-its-new-text
  ((((:large) (:small)))) nil t ((0 nil :large)))

(define-regression formatting.table.a-changed-cell-has-the-height-of-its-new-text.large-letters-deleted
  formatting.table.a-changed-cell-has-the-height-of-its-new-text
  ((((:large)))) nil t ((0 nil :delete)))

(define-regression formatting.table.a-changed-cell-has-the-height-of-its-new-text.a-presentation-cleared
  formatting.table.a-changed-cell-has-the-height-of-its-new-text
  ((((:large)))) nil t ((0 t :clear)))

(define-regression formatting.table.a-changed-cell-has-the-height-of-its-new-text.inside-a-nested-table
  formatting.table.a-changed-cell-has-the-height-of-its-new-text
  ((((:small)))) t t ((0 t :large)))

(define-regression formatting.table.a-gutter-is-a-transparent-rectangle.smallest
  formatting.table.a-gutter-is-a-transparent-rectangle
  nil (0 0) (0 0) nil 1 0)

(define-regression formatting.table.a-gutter-is-a-transparent-rectangle.larger-than-a-word
  formatting.table.a-gutter-is-a-transparent-rectangle
  (:word "ab") (5 -5) (60 40) :moved 3 0)

(define-regression formatting.table.a-gutter-is-a-transparent-rectangle.scaled
  formatting.table.a-gutter-is-a-transparent-rectangle
  nil (3 4) (10 20) :scaled 2 0)

(define-regression formatting.table.a-gutter-is-a-transparent-rectangle.slanted
  formatting.table.a-gutter-is-a-transparent-rectangle
  (:box 5 5) (0 0) (20 10) :slanted 1 0)

(define-regression formatting.table.a-changed-cell-has-the-height-of-its-new-text.two-changes-before-the-question
  formatting.table.a-changed-cell-has-the-height-of-its-new-text
  ((((:small) (:small)))) t nil ((0 t :small) (0 t :large)))

(define-regression formatting.table.a-changed-cell-has-the-height-of-its-new-text.letters-in-an-emptied-group
  formatting.table.a-changed-cell-has-the-height-of-its-new-text
  ((((:large)))) nil t ((0 t :clear) (0 t :large)))

(define-regression formatting.table.a-changed-cell-has-the-height-of-its-new-text.the-other-cell-of-a-nested-table
  formatting.table.a-changed-cell-has-the-height-of-its-new-text
  ((((:small)) ((:small)))) t t ((0 t :large) (0 t :clear) (1 t :large)))

(define-regression formatting.table.a-changed-cell-has-the-height-of-its-new-text.a-group-in-another-cell
  formatting.table.a-changed-cell-has-the-height-of-its-new-text
  ((((:large)) ((:small)))) nil nil ((0 nil :to-the-next) (0 t :clear) (0 t :large)))

(define-regression formatting.table.a-gutter-is-a-transparent-rectangle.in-an-encapsulating-stream
  formatting.table.a-gutter-is-a-transparent-rectangle
  (:word "ab") (0 0) (20 10) nil 1 1)

(define-regression formatting.table.a-gutter-is-a-transparent-rectangle.in-two-encapsulating-streams
  formatting.table.a-gutter-is-a-transparent-rectangle
  (:box 5 5) (3 4) (10 20) :scaled 2 2)

(define-regression formatting.text.tabs-lead-to-stops.one-line
  formatting.text.tabs-lead-to-stops ("a" "" "WWW" "") 700 :left-to-right :allow)

(define-regression formatting.text.tabs-lead-to-stops.broken
  formatting.text.tabs-lead-to-stops ("a" "abcdefgh" "WWW" "i i") 150 :left-to-right :wrap*)

(define-regression formatting.text.tabs-lead-to-stops.right-to-left
  formatting.text.tabs-lead-to-stops ("a" "abcd" "WWW" "i i") 150 :right-to-left :wrap)

(define-regression formatting.text.tabs-count-from-the-margin.pin
  formatting.text.tabs-count-from-the-margin ("a" "abcd") 24)

(define-regression formatting.text.tabs-count-from-the-cell.pin
  formatting.text.tabs-count-from-the-cell ("a" "abcd") "abcdefghijkl")

(define-regression formatting.text.a-tab-is-one-character.pin
  formatting.text.a-tab-is-one-character ("abcd" "" "WWW"))

(define-regression formatting.text.copied-text-keeps-its-tabs.pin
  formatting.text.copied-text-keeps-its-tabs ("abcd" "" "WWW"))

(define-regression formatting.text.a-line-may-end-after-a-tab.pin
  formatting.text.a-line-may-end-after-a-tab "abc" "abcdefgh")

(define-regression formatting.character-width.a-tab-is-a-column.pin
  formatting.character-width.a-tab-is-a-column :sans-serif :normal)

(define-regression formatting.table.parts-stay-in-order.rows
  formatting.table.parts-stay-in-order :rows (:nothing :border :nothing :outline :nothing) 1)

(define-regression formatting.table.parts-stay-in-order.columns
  formatting.table.parts-stay-in-order :columns (:nothing :border :nothing :outline :nothing) 1)

(define-regression formatting.table.parts-stay-in-order.cells
  formatting.table.parts-stay-in-order :cells (:nothing :border :nothing :outline :nothing) 1)

(define-regression formatting.table.parts-stay-in-order.column-cells
  formatting.table.parts-stay-in-order :column-cells (:nothing :border :nothing :outline :nothing) 1)

(define-regression formatting.table.parts-stay-in-order.items
  formatting.table.parts-stay-in-order :items (:nothing :border :nothing :outline :nothing) 1)

(define-regression formatting.table.parts-stay-in-order.rows-off-the-line
  formatting.table.parts-stay-in-order :rows (:border :border-off-the-line :presentation :border) 1)

(define-regression formatting.table.parts-stay-in-order.columns-off-the-line
  formatting.table.parts-stay-in-order :columns (:border :border-off-the-line :presentation :border) 1)

(define-regression formatting.table.parts-stay-in-order.cells-off-the-line
  formatting.table.parts-stay-in-order :cells (:border :border-off-the-line :presentation :border) 1)

(define-regression formatting.table.parts-stay-in-order.column-cells-off-the-line
  formatting.table.parts-stay-in-order :column-cells (:border :border-off-the-line :presentation :border) 1)

(define-regression formatting.table.parts-stay-in-order.items-off-the-line
  formatting.table.parts-stay-in-order :items (:border :border-off-the-line :presentation :border) 1)
