(cl:in-package #:clim-properties)

(define-regression redisplay.fixed.cursor-after-fixed-rows.pin-1
    redisplay.fixed.cursor-after-fixed-rows
  (:document (:row 0 :rectangle 0) (:row 1 :fixed 0))
  (:script ((:insert 0 (:row 0 :fixed 0)) (:swap 0 2))))

(define-regression redisplay.fixed.cursor-after-fixed-rows.pin-2
    redisplay.fixed.cursor-after-fixed-rows
  (:document (:row 0 :rectangle 0) (:row 1 :fixed 0))
  (:script ((:set 0 1) (:set 1 2))))

(define-regression redisplay.fixed.cursor-after-fixed-rows.pin-3
    redisplay.fixed.cursor-after-fixed-rows
  (:document (:row 0 :fixed 1))
  (:script ()))

(define-regression redisplay.text.replaced-text-is-erased.pin-1
    redisplay.text.replaced-text-is-erased
  "W")

(define-regression redisplay.text.unchanged-text-looks-the-same.pin-1
    redisplay.text.unchanged-text-looks-the-same
  "W")

(define-regression redisplay.unnamed-bodies-are-cached.pin-1
    redisplay.unnamed-bodies-are-cached
  (0))

(define-regression redisplay.clip.paints-the-pixels-inside.pin-1
    redisplay.clip.paints-the-pixels-inside
  :rectangle 8 8 8 8 1 nil)

(define-regression redisplay.clip.paints-the-pixels-inside.pin-2
    redisplay.clip.paints-the-pixels-inside
  :rectangle 9 9 8 8 1/2 t)

(define-regression redisplay.text.ink-stays-in-its-record.pin-1
    redisplay.text.ink-stays-in-its-record
  "W" :fix :roman 8)

(define-regression redisplay.text.ink-stays-in-its-record.pin-2
    redisplay.text.ink-stays-in-its-record
  "J" :sans-serif :italic 14)

(define-regression redisplay.text.ink-stays-in-its-record.pin-3
    redisplay.text.ink-stays-in-its-record
  "́a" :sans-serif :roman 12)

(define-regression redisplay.unnamed-bodies-are-numbered.pin-1
    redisplay.unnamed-bodies-are-numbered
  (0 1 2) (0 3 2))

(define-regression redisplay.cursor-matches-full-display.cached-record-not-moved
    redisplay.cursor-matches-full-display
    (:document (:row 0 :text 0) (:row 1 :text 0)) (:script ((:delete 2))))

(define-regression redisplay.interrupted-redisplay-is-completed.pin-1
    redisplay.interrupted-redisplay-is-completed
  (0 0) (1 1) (1 1) 1 :text)

(define-regression redisplay.interrupted-redisplay-is-completed.pin-2
    redisplay.interrupted-redisplay-is-completed
  (0 0) (1 1) (1 1) 0 :end)

(define-regression redisplay.text.transformation-does-not-move-stream-text.pin-1
    redisplay.text.transformation-does-not-move-stream-text
  "aW" 7 5 1 0)

(define-regression redisplay.extents-are-read-a-few-times-for-each-row.first
    redisplay.extents-are-read-a-few-times-for-each-row
  :first :one-new)

(define-regression redisplay.extents-are-read-a-few-times-for-each-row.last
    redisplay.extents-are-read-a-few-times-for-each-row
  :last :one-new)

(define-regression redisplay.extents-are-read-a-few-times-for-each-row.all-changed
    redisplay.extents-are-read-a-few-times-for-each-row
  :first :all-smaller)

(define-regression redisplay.kept-body-in-a-changed-row-keeps-its-record.smaller-and-empty
    redisplay.kept-body-in-a-changed-row-keeps-its-record
  (4 2 3) (1 0 3))

(define-regression redisplay.extents-cover-the-children.kept-moved-changed-removed
    redisplay.extents-cover-the-children
  (:document (:row 0 :text 0) (:row 1 :text 1) (:row 2 :rectangle 3) (:row 3 :nested 1))
  (:script ((:set 0 3) (:delete 1) (:insert 1 (:row 4 :rectangle 2))) ((:delete 3) (:swap 0 1))))

(define-regression redisplay.many-redisplays-equal-a-new-display.rows-that-do-not-change
    redisplay.many-redisplays-equal-a-new-display
  :rows-cached ((:long-row 1 1) (:long-row 2 1) (:long-row 3 1)) () 30)

(define-regression redisplay.many-redisplays-equal-a-new-display.cached-table-that-moves
    redisplay.many-redisplays-equal-a-new-display
  :table-cached ((:long-row 1 1) (:long-row 2 3)) ((:long-edit :head 0 1)) 30)

(define-regression redisplay.many-redisplays-equal-a-new-display.row-that-changes-its-height
    redisplay.many-redisplays-equal-a-new-display
  :both-cached ((:long-row 1 1) (:long-row 2 0) (:long-row 3 2)) ((:long-edit :set 1 1)) 30)

(define-regression redisplay.paints-its-region-once.one-block-changes
    redisplay.paints-its-region-once
  (1 2 3) (1 3 3) t)

(define-regression redisplay.a-direct-call-paints-at-once.one-block
    redisplay.a-direct-call-paints-at-once
  1 :draws)

(define-regression redisplay.shows-what-a-repaint-shows.record-that-moves
    redisplay.shows-what-a-repaint-shows
  ((:piece 1 :translucent 1 5 5) (:piece 2 :translucent 2 10 8))
  ((:piece-edit :place 0 20 20) (:piece-edit :place 0 5 5)) 5 t)

(define-regression redisplay.shows-what-a-repaint-shows.order-that-changes
    redisplay.shows-what-a-repaint-shows
  ((:piece 1 :solid 1 5 5) (:piece 2 :solid 2 10 8)) ((:piece-edit :swap 0 1 0)) 5 t)

(define-regression redisplay.shows-what-a-repaint-shows.record-that-draws-its-mark
    redisplay.shows-what-a-repaint-shows
  ((:piece 1 :marked 1 5 5) (:piece 2 :solid 2 30 30)) ((:piece-edit :mark 0 1 0)
                                                       (:piece-edit :mark 0 2 0)) 5 t)

(define-regression redisplay.shows-what-a-repaint-shows.highlighted-group-that-goes
    redisplay.shows-what-a-repaint-shows
  ((:piece 1 :solid 1 5 5) (:piece 2 :solid 2 30 30)) ((:piece-edit :highlight-group 0 0 0)) 5 t)

(define-regression redisplay.shows-what-a-repaint-shows.other-record-erased-meanwhile
    redisplay.shows-what-a-repaint-shows
  ((:piece 1 :solid 1 5 5)) ((:piece-edit :stray 0 0 0)) 5 t)

(define-regression redisplay.shows-what-a-repaint-shows.glyphs-that-overhang
    redisplay.shows-what-a-repaint-shows
  ((:piece 1 :written 0 15 10)) ((:piece-edit :value 0 1 0)) 5 t)

(define-regression redisplay.paints-near-the-change.cached-cells
    redisplay.paints-near-the-change
  (1 1 1 1 1) 2 :cells)

(define-regression redisplay.reported-change-is-shown.record-that-moves
    redisplay.reported-change-is-shown
  :move 2 30 30)

(define-regression redisplay.shows-what-a-repaint-shows.outline-of-a-larger-record
    redisplay.shows-what-a-repaint-shows
  ((:piece 0 :solid 0 0 0))
  ((:piece-edit :highlight 0 0 0) (:piece-edit :value 0 19 0) (:piece-edit :hide 0 0 0)) 9 t)

(define-regression redisplay.shows-what-a-repaint-shows.outline-of-another-place
    redisplay.shows-what-a-repaint-shows
  ((:piece 1 :solid 0 0 0) (:piece 2 :translucent 0 0 0) (:piece 0 :written 0 0 0))
  ((:piece-edit :hide 2 0 0) (:piece-edit :highlight 4 0 0) (:piece-edit :place 1 0 6)) 5 t)

(define-regression redisplay.groups.show-what-a-repaint-shows.record-moved-by-hand
    redisplay.groups.show-what-a-repaint-shows
  ((:piece 0 :solid 1 5 5) (:piece 1 :solid 2 30 30)) ((:piece-edit :nothing 0 0 0)) :move nil 5)

(define-regression redisplay.groups.show-what-a-repaint-shows.record-added-by-hand
    redisplay.groups.show-what-a-repaint-shows
  ((:piece 0 :solid 1 5 5) (:piece 1 :solid 2 30 30)) ((:piece-edit :nothing 0 0 0)) :add t 5)

(define-regression redisplay.groups.show-what-a-repaint-shows.record-deleted-by-hand
    redisplay.groups.show-what-a-repaint-shows
  ((:piece 0 :solid 1 5 5) (:piece 1 :solid 2 30 30)) ((:piece-edit :nothing 0 0 0)) :delete t 5)

(define-regression redisplay.groups.show-what-a-repaint-shows.own-class-in-a-kept-group
    redisplay.groups.show-what-a-repaint-shows
  ((:piece 0 :marked 1 5 5) (:piece 1 :solid 2 30 30))
  ((:piece-edit :mark 0 2 0) (:piece-edit :mark 0 3 0)) nil t 5)

(define-regression redisplay.groups.show-what-a-repaint-shows.highlight-in-a-group-that-moves
    redisplay.groups.show-what-a-repaint-shows
  ((:piece 0 :solid 1 5 5) (:piece 1 :solid 2 30 30))
  ((:piece-edit :highlight 0 0 0) (:piece-edit :hide 0 1 0) (:piece-edit :hide 0 0 0)) nil t 6)

(define-regression redisplay.groups.show-what-a-repaint-shows.groups-change-places
    redisplay.groups.show-what-a-repaint-shows
  ((:piece 0 :solid 3 5 5) (:piece 1 :solid 2 8 8))
  ((:piece-edit :swap 0 1 0)) nil nil 5)

(define-regression redisplay.kept-bodies-are-not-looked-at.pin-1
    redisplay.kept-bodies-are-not-looked-at
  t 6)

(define-regression redisplay.pieces-of-a-repaint-stay-apart.pin-1
    redisplay.pieces-of-a-repaint-stay-apart
  (0 0) 1/2)

(define-regression redisplay.shows-what-a-repaint-shows.second-highlight-after-a-move
  redisplay.shows-what-a-repaint-shows
  ((:piece 0 :translucent 0 6 3) (:piece 1 :border 0 0 0))
  ((:piece-edit :highlight 2 0 0) (:piece-edit :swap 2 1 0)) 5 t)

(define-regression redisplay.shows-what-a-repaint-shows.change-where-an-outline-was
  redisplay.shows-what-a-repaint-shows
  ((:piece 0 :solid 0 0 0) (:piece 1 :solid 1 4 4))
  ((:piece-edit :highlight 0 0 0) (:piece-edit :place 0 40 40) (:piece-edit :value 1 1 0)) 5 t)

(define-regression redisplay.body-without-a-cache-value-runs.pin-1
    redisplay.body-without-a-cache-value-runs
  (5 12) :eql)

(define-regression redisplay.body-without-a-cache-value-runs.pin-2
    redisplay.body-without-a-cache-value-runs
  (5 12) :always)

(define-regression redisplay.all-new-runs-its-own-body-only.same-value-inside
    redisplay.all-new-runs-its-own-body-only
  ((t nil)) 2)

(define-regression redisplay.all-new-runs-its-own-body-only.new-value-inside
    redisplay.all-new-runs-its-own-body-only
  ((t t) (nil t) (t nil)) 2)

(define-regression redisplay.ordinary-record-is-replayed.leaf
    redisplay.ordinary-record-is-replayed
  :leaf 0 5 5)

(define-regression redisplay.ordinary-record-is-replayed.group-with-a-cache
    redisplay.ordinary-record-is-replayed
  :cached 0 5 5)

(define-regression redisplay.decached-record-is-not-found.two-tests
    redisplay.decached-record-is-not-found
  eq eql 1)

(define-regression redisplay.output-after-a-clear-is-new.history
    redisplay.output-after-a-clear-is-new
  :history 1 2 1)

(define-regression redisplay.output-after-a-clear-is-new.same-value-after-a-group
    redisplay.output-after-a-clear-is-new
  :group-in-group 1 1 2)

(define-regression redisplay.table-with-no-rows-at-first.after-text
    redisplay.table-with-no-rows-at-first 28 19)

(define-regression redisplay.table-lays-out-rows-in-place.plain
    redisplay.table-lays-out-rows-in-place :plain 28 19)
(define-regression redisplay.table-lays-out-rows-in-place.keep-the-cursor
    redisplay.table-lays-out-rows-in-place :stay 28 19)
(define-regression redisplay.table-lays-out-rows-in-place.after-text
    redisplay.table-lays-out-rows-in-place :line 28 19)
(define-regression redisplay.table-lays-out-rows-in-place.indented
    redisplay.table-lays-out-rows-in-place :indent 28 19)
(define-regression redisplay.table-lays-out-rows-in-place.multiple-columns
    redisplay.table-lays-out-rows-in-place :columns 28 19)
(define-regression redisplay.table-lays-out-rows-in-place.baseline
    redisplay.table-lays-out-rows-in-place :baseline 28 19)
(define-regression redisplay.table-lays-out-rows-in-place.offset-box
    redisplay.table-lays-out-rows-in-place :offset 28 19)
(define-regression redisplay.table-lays-out-rows-in-place.item-list
    redisplay.table-lays-out-rows-in-place :items 28 19)
(define-regression redisplay.table-lays-out-rows-in-place.border
    redisplay.table-lays-out-rows-in-place :border 28 19)
(define-regression redisplay.table-lays-out-rows-in-place.graph
    redisplay.table-lays-out-rows-in-place :graph 28 19)
(define-regression redisplay.table-lays-out-rows-in-place.table-in-a-cell
    redisplay.table-lays-out-rows-in-place :nested 28 19)
(define-regression redisplay.table-lays-out-rows-in-place.kept-row-with-a-line-break
    redisplay.table-lays-out-rows-in-place :kept-row 28 19)
(define-regression redisplay.table-lays-out-rows-in-place.kept-cell-with-a-line-break
    redisplay.table-lays-out-rows-in-place :kept-cell 28 19)
(define-regression redisplay.table-lays-out-rows-in-place.slanted-sheet
    redisplay.table-lays-out-rows-in-place :slanted 28 19)

(define-regression redisplay.after-table.equals-plain-output.line-in-a-body-of-its-own
    redisplay.after-table.equals-plain-output
  :rows :cached-line (:document (:row 0 :text 0) (:row 1 :text 1) (:row 2 :text 2))
  (:script ((:set 1 3)) ((:insert 1 (:row 5 :text 0))) ((:delete 0))))

(define-regression redisplay.after-table.equals-plain-output.item-list
    redisplay.after-table.equals-plain-output
  :item-list :cached-line (:document (:row 0 :text 0) (:row 1 :text 1) (:row 2 :text 2))
  (:script ((:set 1 3)) ((:insert 1 (:row 5 :text 0))) ((:delete 0))))

(define-regression redisplay.after-table.equals-plain-output.table-in-table
    redisplay.after-table.equals-plain-output
  :table-in-table :cached-line (:document (:row 0 :text 0) (:row 1 :text 1))
  (:script ((:set 1 3)) ((:delete 0))))

(define-regression redisplay.after-table.equals-plain-output.border
    redisplay.after-table.equals-plain-output
  :border :cached-line (:document (:row 0 :text 0)) (:script ((:insert 1 (:row 5 :text 2)))))

(define-regression redisplay.after-table.equals-plain-output.lines-that-grow-at-the-top
    redisplay.after-table.equals-plain-output
  :lines :cached-line (:document (:row 0 :text 0) (:row 1 :text 1))
  (:script ((:insert 0 (:row 5 :text 3)))))

(define-regression redisplay.after-high-line.equals-plain-output.word-in-a-border
    redisplay.after-high-line.equals-plain-output
  :words (:document (:row 0 :text 0)) (:script ((:set 0 2)) ((:set 0 1)) ((:set 0 0))))

(define-regression redisplay.after-high-line.equals-plain-output.graphics
    redisplay.after-high-line.equals-plain-output
  :graphics (:document (:row 0 :text 2)) (:script ((:set 0 1)) ((:set 0 3))))

(define-regression redisplay.idempotent.last-digits redisplay.idempotent
  (:document (:row 10 :rectangle 3) (:row 4 :text 3) (:row 5 :nested 0) (:row 1
    :nested 2) (:row 6 :table 0) (:row 0 :nested 2) (:row 7 :nested 0) (:row 8 :text
    3) (:row 2 :nested 3) (:row 3 :text 0) (:row 9 :text 3) (:row 11 :text 0) (:row 12
    :rectangle 0))
  (:script ((:insert 0 (:row 0 :table 0)) (:set 3 2)) ((:insert 0 (:row 0 :rectangle
    0)) (:insert 0 (:row 0 :rectangle 3)) (:set 7 3)) ((:insert 0 (:row 0 :text 0))
    (:insert 0 (:row 0 :rectangle 0)))))

(define-regression redisplay.many-redisplays-without-a-change-move-nothing.kept-rows
    redisplay.many-redisplays-without-a-change-move-nothing
  (:document (:row 0 :rectangle 0) (:row 1 :text 1) (:row 2 :table 2))
  (:script ((:set 1 3)) ((:insert 0 (:row 5 :text 3)))))

(define-regression redisplay.line.parts-stand-on-its-baseline.behind-a-box
    redisplay.line.parts-stand-on-its-baseline
  ((:box 40 nil)) ((:text 10 :presentation) (:text 10 :updating) (:border 10 :both)))

(define-regression redisplay.line.kept-body-moves-with-its-baseline.as-on-genera
    redisplay.line.kept-body-moves-with-its-baseline
  10 40 2 10)

(define-regression redisplay.line.parts-stand-on-its-baseline.behind-a-border
    redisplay.line.parts-stand-on-its-baseline
  ((:border 34 nil)) ((:box 8 nil) (:text 13 :presentation)))

(define-regression redisplay.line.parts-stand-on-its-baseline.before-a-higher-border
    redisplay.line.parts-stand-on-its-baseline
  ((:border 34 nil)) ((:text 8 nil) (:border 8 :presentation)))

(define-regression redisplay.line.parts-stand-on-its-baseline.before-larger-letters
    redisplay.line.parts-stand-on-its-baseline
  ((:text 34 :presentation)) ((:text 8 :presentation) (:text 10 :updating)))

(define-regression redisplay.line.kept-text-moves-for-a-part-after-it.grows-and-shrinks
    redisplay.line.kept-text-moves-for-a-part-after-it
  (4 30 10) :box ("ag" :presentation) "ag" t)

(define-regression redisplay.line.kept-text-moves-for-a-part-after-it.last-line
    redisplay.line.kept-text-moves-for-a-part-after-it
  (4 30 10) :text ("ag" :presentation) nil nil)

(define-regression redisplay.line.kept-layout-keeps-its-place.two-low-boxes
    redisplay.line.kept-layout-keeps-its-place
  :records nil (5 4))

(define-regression redisplay.line.kept-layout-keeps-its-place.table
    redisplay.line.kept-layout-keeps-its-place
  :table nil (30 40 34))

(define-regression redisplay.line.kept-layout-keeps-its-place.item-list
    redisplay.line.kept-layout-keeps-its-place
  :item-list nil (30 40 34))

(define-regression redisplay.line.kept-layout-keeps-its-place.border
    redisplay.line.kept-layout-keeps-its-place
  :border nil (30 40 34))

(define-regression redisplay.line.kept-layout-keeps-its-place.graph
    redisplay.line.kept-layout-keeps-its-place
  :graph nil (30 40 34))

(define-regression redisplay.line.kept-text-has-the-height-of-its-own-style.small-in-large
    redisplay.line.kept-text-has-the-height-of-its-own-style
  (16 28 20) 48 8)

(define-regression redisplay.line.kept-text-has-the-height-of-its-own-style.empty-body
    redisplay.line.kept-text-has-the-height-of-its-own-style
  (16 28 20) 48 nil)

(define-regression redisplay.line.kept-layout-keeps-its-place.records
    redisplay.line.kept-layout-keeps-its-place
  :records nil (20 30 24))

(define-regression redisplay.line.kept-layout-keeps-its-place.presented
    redisplay.line.kept-layout-keeps-its-place
  :presented nil (20 30 24))

(define-regression redisplay.line.kept-layout-keeps-its-place.placed
    redisplay.line.kept-layout-keeps-its-place
  :placed nil (20 30 24))

(define-regression redisplay.line.kept-body-moves-with-its-baseline.lower-than-the-line
    redisplay.line.kept-body-moves-with-its-baseline
  40 30 1 8)

(define-regression redisplay.line.kept-body-moves-with-its-baseline.two-lines-lower
    redisplay.line.kept-body-moves-with-its-baseline
  40 30 2 8)

(define-regression redisplay.line.kept-layout-keeps-its-place.drawing-below
    redisplay.line.kept-layout-keeps-its-place
  :drawing-below nil (10 40 25 40))

(define-regression redisplay.line.kept-layout-keeps-its-place.drawing-from-start
    redisplay.line.kept-layout-keeps-its-place
  :drawing-from-start nil (10 40 25 40))

(define-regression redisplay.line.kept-layout-keeps-its-place.column
    redisplay.line.kept-layout-keeps-its-place
  :column nil (10 40 25 40))

(define-regression redisplay.line.kept-layout-keeps-its-place.first-line-again
    redisplay.line.kept-layout-keeps-its-place
  :first-line-again nil (10 40 25 40))

(define-regression redisplay.line.kept-layout-keeps-its-place.baseline
    redisplay.line.kept-layout-keeps-its-place
  :baseline nil (10 40 25 40))

(define-regression redisplay.line.kept-layout-keeps-its-place.baseline-of-the-cursor
    redisplay.line.kept-layout-keeps-its-place
  :baseline-of-the-cursor nil (10 40 25 40))

(define-regression redisplay.line.kept-layout-keeps-its-place.unrecorded-after
    redisplay.line.kept-layout-keeps-its-place
  :unrecorded-after nil (10 40 25 40))

(define-regression redisplay.line.kept-layout-keeps-its-place.unrecorded-before
    redisplay.line.kept-layout-keeps-its-place
  :unrecorded-before nil (4 10 6 12))

(define-regression redisplay.line.kept-layout-keeps-its-place.far-below
    redisplay.line.kept-layout-keeps-its-place
  :far-below nil (10 40 25 40))

(define-regression redisplay.unrecorded-output.has-the-options-around-it.ink
    redisplay.unrecorded-output.has-the-options-around-it
  (:ink))

(define-regression redisplay.unrecorded-output.has-the-options-around-it.line-style
    redisplay.unrecorded-output.has-the-options-around-it
  (:line-style))

(define-regression redisplay.unrecorded-output.has-the-options-around-it.text-style
    redisplay.unrecorded-output.has-the-options-around-it
  (:text-style))

(define-regression redisplay.unrecorded-output.has-the-options-around-it.transformation
    redisplay.unrecorded-output.has-the-options-around-it
  (:transformation))

(define-regression redisplay.unrecorded-output.has-the-options-around-it.clipping-region
    redisplay.unrecorded-output.has-the-options-around-it
  (:clipping-region))

(define-regression redisplay.unrecorded-output.has-the-options-around-it.text-in-a-clip
    redisplay.unrecorded-output.has-the-options-around-it
  (:clipping-region :text-style))

(define-regression redisplay.unrecorded-output.allocates-little-without-options.2000-bodies
    redisplay.unrecorded-output.allocates-little-without-options
  2000)

(define-regression redisplay.unrecorded-output.leaves-the-options-as-they-were.ink
    redisplay.unrecorded-output.leaves-the-options-as-they-were
  (:ink))

(define-regression redisplay.unrecorded-output.leaves-the-options-as-they-were.place
    redisplay.unrecorded-output.leaves-the-options-as-they-were
  (:transformation :clipping-region))

(define-regression redisplay.repaint.ignores-the-options-around-it.finish-output.recording
    redisplay.repaint.ignores-the-options-around-it
  (:transformation :clipping-region :ink) t :outside :finish-output)

(define-regression redisplay.repaint.ignores-the-options-around-it.finish-output.unrecorded
    redisplay.repaint.ignores-the-options-around-it
  (:transformation :clipping-region :ink) nil :outside :finish-output)

(define-regression redisplay.repaint.ignores-the-options-around-it.finish-output.unrecorded-inside
    redisplay.repaint.ignores-the-options-around-it
  (:transformation :clipping-region :ink) nil :inside :finish-output)

(define-regression redisplay.repaint.ignores-the-options-around-it.handle-repaint.recording
    redisplay.repaint.ignores-the-options-around-it
  (:transformation :clipping-region :ink) t :outside :handle-repaint)

(define-regression redisplay.repaint.ignores-the-options-around-it.handle-repaint.unrecorded
    redisplay.repaint.ignores-the-options-around-it
  (:transformation :clipping-region :ink) nil :outside :handle-repaint)

(define-regression redisplay.repaint.ignores-the-options-around-it.handle-repaint.unrecorded-inside
    redisplay.repaint.ignores-the-options-around-it
  (:transformation :clipping-region :ink) nil :inside :handle-repaint)

(define-regression redisplay.repaint.ignores-the-options-around-it.dispatch-repaint.recording
    redisplay.repaint.ignores-the-options-around-it
  (:transformation :clipping-region :ink) t :outside :dispatch-repaint)

(define-regression redisplay.repaint.ignores-the-options-around-it.dispatch-repaint.unrecorded
    redisplay.repaint.ignores-the-options-around-it
  (:transformation :clipping-region :ink) nil :outside :dispatch-repaint)

(define-regression redisplay.repaint.ignores-the-options-around-it.dispatch-repaint.unrecorded-inside
    redisplay.repaint.ignores-the-options-around-it
  (:transformation :clipping-region :ink) nil :inside :dispatch-repaint)

(define-regression redisplay.line.kept-text-moves-for-a-part-after-it.body-left-by-a-throw
    redisplay.line.kept-text-moves-for-a-part-after-it
  (10 40) :text ("ag" :left) nil nil)

(define-regression redisplay.line.kept-layout-keeps-its-place.left-far-below
    redisplay.line.kept-layout-keeps-its-place
  :left-far-below nil (10 40 25 40))

(define-regression redisplay.line.looks-at-every-text-equally-often.written
    redisplay.line.looks-at-every-text-equally-often
  :written 5)

(define-regression redisplay.line.looks-at-every-text-equally-often.redisplayed
    redisplay.line.looks-at-every-text-equally-often
  :redisplayed 5)

(define-regression redisplay.shows-what-a-repaint-shows.other-record-erased-with-a-change
    redisplay.shows-what-a-repaint-shows
  ((:piece 1 :solid 1 5 5)) ((:piece-edit :stray-and-value 0 1 0)) 5 t)

(define-regression redisplay.highlight.is-where-the-presentation-is.redisplay
    redisplay.highlight.is-where-the-presentation-is
  t integer ((:lines 2)))

(define-regression redisplay.highlight.is-where-the-presentation-is.redisplay.own-drawing
    redisplay.highlight.is-where-the-presentation-is
  t marked-integer ((:lines 2)))

(define-regression redisplay.highlight.is-where-the-presentation-is.redisplay-back
    redisplay.highlight.is-where-the-presentation-is
  t integer ((:lines 2) (:unhighlight) (:highlight) (:lines 0)))

(define-regression redisplay.highlight.is-where-the-presentation-is.redisplay-back.own-drawing
    redisplay.highlight.is-where-the-presentation-is
  t marked-integer ((:lines 2) (:unhighlight) (:highlight) (:lines 0)))

(define-regression redisplay.highlight.is-where-the-presentation-is.by-hand
    redisplay.highlight.is-where-the-presentation-is
  t integer ((:move 20 15)))

(define-regression redisplay.highlight.is-where-the-presentation-is.by-hand.own-drawing
    redisplay.highlight.is-where-the-presentation-is
  t marked-integer ((:move 20 15)))

(define-regression redisplay.highlight.is-where-the-presentation-is.group-by-hand
    redisplay.highlight.is-where-the-presentation-is
  t integer ((:move-group 20 15)))

(define-regression redisplay.highlight.is-where-the-presentation-is.group-by-hand.own-drawing
    redisplay.highlight.is-where-the-presentation-is
  t marked-integer ((:move-group 20 15)))

(define-regression redisplay.highlight.is-where-the-presentation-is.outline-by-hand
    redisplay.highlight.is-where-the-presentation-is
  nil integer ((:move 20 15)))

(define-regression redisplay.highlight.is-where-the-presentation-is.outline-group-by-hand
    redisplay.highlight.is-where-the-presentation-is
  nil integer ((:move-group 20 15)))

(define-regression redisplay.highlight.is-where-the-presentation-is.outline-redisplay
    redisplay.highlight.is-where-the-presentation-is
  nil integer ((:lines 2)))

(define-regression redisplay.highlight.goes-with-the-presentation.delete
    redisplay.highlight.goes-with-the-presentation
  t integer () :delete)

(define-regression redisplay.highlight.goes-with-the-presentation.delete.own-drawing
    redisplay.highlight.goes-with-the-presentation
  t marked-integer () :delete)

(define-regression redisplay.highlight.goes-with-the-presentation.delete-group
    redisplay.highlight.goes-with-the-presentation
  t integer () :delete-group)

(define-regression redisplay.highlight.goes-with-the-presentation.delete-group.own-drawing
    redisplay.highlight.goes-with-the-presentation
  t marked-integer () :delete-group)

(define-regression redisplay.highlight.goes-with-the-presentation.clear
    redisplay.highlight.goes-with-the-presentation
  t integer () :clear)

(define-regression redisplay.highlight.goes-with-the-presentation.clear.own-drawing
    redisplay.highlight.goes-with-the-presentation
  t marked-integer () :clear)

(define-regression redisplay.highlight.goes-with-the-presentation.delete.outline
    redisplay.highlight.goes-with-the-presentation
  nil integer () :delete)

(define-regression redisplay.highlight.goes-with-the-presentation.delete-group.outline
    redisplay.highlight.goes-with-the-presentation
  nil integer () :delete-group)

(define-regression redisplay.highlight.goes-with-the-presentation.clear.outline
    redisplay.highlight.goes-with-the-presentation
  nil integer () :clear)

(define-regression redisplay.highlight.is-where-the-presentation-is.all-by-hand
    redisplay.highlight.is-where-the-presentation-is
  t integer ((:move-all 20 15)))

(define-regression redisplay.highlight.goes-with-the-presentation.rewrite
    redisplay.highlight.goes-with-the-presentation
  t integer () :rewrite)

(define-regression redisplay.highlight.is-where-the-presentation-is.all-by-hand.own-drawing
    redisplay.highlight.is-where-the-presentation-is
  t marked-integer ((:move-all 20 15)))

(define-regression redisplay.highlight.goes-with-the-presentation.rewrite.own-drawing
    redisplay.highlight.goes-with-the-presentation
  t marked-integer () :rewrite)

(define-regression redisplay.highlight.is-where-the-presentation-is.all-by-hand.outline
    redisplay.highlight.is-where-the-presentation-is
  nil integer ((:move-all 20 15)))

(define-regression redisplay.highlight.goes-with-the-presentation.rewrite.outline
    redisplay.highlight.goes-with-the-presentation
  nil integer () :rewrite)

(define-regression redisplay.highlight.goes-with-the-presentation.leave-out
    redisplay.highlight.goes-with-the-presentation
  t integer () :leave-out)

(define-regression redisplay.highlight.goes-with-the-presentation.leave-out.own-drawing
    redisplay.highlight.goes-with-the-presentation
  t marked-integer () :leave-out)

(define-regression redisplay.highlight.goes-with-the-presentation.leave-out.outline
    redisplay.highlight.goes-with-the-presentation
  nil integer () :leave-out)

(define-regression redisplay.highlight.leaves-no-outline-in-empty-space.moved
    redisplay.highlight.leaves-no-outline-in-empty-space
  20 2 t)

(define-regression redisplay.highlight.leaves-no-outline-in-empty-space.gone
    redisplay.highlight.leaves-no-outline-in-empty-space
  20 0 nil)

(define-regression redisplay.layout.leaves-every-extent-right.cells-with-records-of-their-own
    redisplay.layout.leaves-every-extent-right
  ((:clipped :bordered) (:table :items) (:shade :word))
  ((:set 2 1 :long) (:nothing)) :rows :border :rows (:center :center))

(define-regression redisplay.layout.leaves-every-extent-right.one-cell-of-the-same-size
    redisplay.layout.leaves-every-extent-right
  ((:word :box) (:word :table) (:word :bordered))
  ((:set 1 0 :other-word)) :rows :plain :rows (:left :top))

(define-regression redisplay.layout.leaves-every-extent-right.halves-of-a-pixel
    redisplay.layout.leaves-every-extent-right
  ((:shade) (:long) (:shade)) ((:set 1 0 :word) (:style)) :rows :scaled :cells (:center :center))

(define-regression redisplay.layout.leaves-every-extent-right.item-list
    redisplay.layout.leaves-every-extent-right
  ((:word :clipped :shade) (:bordered :table)) ((:set 0 0 :long) (:drop-row 0))
  :items :presentation :cells (:right :bottom))

(define-regression redisplay.layout.leaves-every-extent-right.emptied-row
    redisplay.layout.leaves-every-extent-right
  ((:word)) ((:drop-cell 0) (:move-cell 0 0 0)) :rows :border :rows (:left :top))

(define-regression redisplay.layout.equals-a-plain-layout.cells-with-records-of-their-own
    redisplay.layout.equals-a-plain-layout
  ((:clipped :bordered) (:table :items) (:shade :word))
  ((:set 2 1 :long) (:nothing)) :rows :border :rows (:center :center))

(define-regression redisplay.layout.equals-a-plain-layout.one-cell-of-the-same-size
    redisplay.layout.equals-a-plain-layout
  ((:word :box) (:word :table) (:word :bordered))
  ((:set 1 0 :other-word)) :rows :plain :rows (:left :top))

(define-regression redisplay.layout.equals-a-plain-layout.halves-of-a-pixel
    redisplay.layout.equals-a-plain-layout
  ((:shade) (:long) (:shade)) ((:set 1 0 :word) (:style)) :rows :scaled :cells (:center :center))

(define-regression redisplay.layout.equals-a-plain-layout.item-list
    redisplay.layout.equals-a-plain-layout
  ((:word :clipped :shade) (:bordered :table)) ((:set 0 0 :long) (:drop-row 0))
  :items :presentation :cells (:right :bottom))

(define-regression redisplay.layout.equals-a-plain-layout.emptied-row
    redisplay.layout.equals-a-plain-layout
  ((:word)) ((:drop-cell 0) (:move-cell 0 0 0)) :rows :border :rows (:left :top))

(define-regression redisplay.layout.equals-a-plain-layout.painted-in-other-pieces
    redisplay.layout.equals-a-plain-layout
  ((:word :shade)) ((:drop-cell 0)) :rows :slanted :cells (:right :top))

(define-regression redisplay.only-what-draws-is-painted.group.written
    redisplay.only-what-draws-is-painted
  :group nil)

(define-regression redisplay.only-what-draws-is-painted.group.erased
    redisplay.only-what-draws-is-painted
  :group t)

(define-regression redisplay.only-what-draws-is-painted.nested.written
    redisplay.only-what-draws-is-painted
  :nested nil)

(define-regression redisplay.only-what-draws-is-painted.nested.erased
    redisplay.only-what-draws-is-painted
  :nested t)

(define-regression redisplay.only-what-draws-is-painted.clipping.written
    redisplay.only-what-draws-is-painted
  :clipping nil)

(define-regression redisplay.only-what-draws-is-painted.clipping.erased
    redisplay.only-what-draws-is-painted
  :clipping t)

(define-regression redisplay.only-what-draws-is-painted.kept.written
    redisplay.only-what-draws-is-painted
  :kept nil)

(define-regression redisplay.only-what-draws-is-painted.kept.erased
    redisplay.only-what-draws-is-painted
  :kept t)

(define-regression redisplay.only-what-draws-is-painted.invisible-inside.written
    redisplay.only-what-draws-is-painted
  :invisible-inside nil)

(define-regression redisplay.only-what-draws-is-painted.invisible-inside.erased
    redisplay.only-what-draws-is-painted
  :invisible-inside t)

(define-regression redisplay.only-what-draws-is-painted.point.written
    redisplay.only-what-draws-is-painted
  :point nil)

(define-regression redisplay.only-what-draws-is-painted.point.erased
    redisplay.only-what-draws-is-painted
  :point t)

(define-regression redisplay.only-what-draws-is-painted.point-inside.written
    redisplay.only-what-draws-is-painted
  :point-inside nil)

(define-regression redisplay.only-what-draws-is-painted.point-inside.erased
    redisplay.only-what-draws-is-painted
  :point-inside t)

(define-regression redisplay.text.a-tab-follows-the-text-before-it.text
  redisplay.text.a-tab-follows-the-text-before-it ("a" "abcd" "abcd" "a") :text)

(define-regression redisplay.text.a-tab-follows-the-text-before-it.nested
  redisplay.text.a-tab-follows-the-text-before-it ("a" "abcd" "abcd" "a") :nested)

(define-regression redisplay.text.a-tab-follows-the-text-before-it.presentation
  redisplay.text.a-tab-follows-the-text-before-it ("a" "abcd" "abcd" "a") :presentation)

(define-regression redisplay.text.a-tab-follows-the-text-before-it.table
  redisplay.text.a-tab-follows-the-text-before-it ("a" "abcd" "abcd" "a") :table)

(define-regression redisplay.layout.hears-of-a-body-redisplayed-by-itself.border
    redisplay.layout.hears-of-a-body-redisplayed-by-itself
  :border (1 9 9 2))

(define-regression redisplay.layout.hears-of-a-body-redisplayed-by-itself.cell
    redisplay.layout.hears-of-a-body-redisplayed-by-itself
  :cell (1 9 9 2))

(define-regression redisplay.layout.hears-of-a-body-redisplayed-by-itself.cell-in-border
    redisplay.layout.hears-of-a-body-redisplayed-by-itself
  :cell-in-border (1 9 9 2))

(define-regression redisplay.layout.hears-of-a-body-redisplayed-by-itself.border-in-cell
    redisplay.layout.hears-of-a-body-redisplayed-by-itself
  :border-in-cell (1 9 9 2))

(define-regression redisplay.layout.hears-of-a-body-redisplayed-by-itself.items-in-cell
    redisplay.layout.hears-of-a-body-redisplayed-by-itself
  :items-in-cell (1 9 9 2))

(define-regression redisplay.layout.hears-of-a-body-redisplayed-by-itself.items-in-border-in-cell
    redisplay.layout.hears-of-a-body-redisplayed-by-itself
  :items-in-border-in-cell (1 9 9 2))

(define-regression redisplay.layout.hears-of-a-body-redisplayed-by-itself.table-in-cell
    redisplay.layout.hears-of-a-body-redisplayed-by-itself
  :table-in-cell (1 9 9 2))

(define-regression redisplay.layout.hears-of-a-body-redisplayed-by-itself.row
    redisplay.layout.hears-of-a-body-redisplayed-by-itself
  :row (1 9 9 2))

(define-regression redisplay.layout.hears-of-a-body-redisplayed-by-itself.cells
    redisplay.layout.hears-of-a-body-redisplayed-by-itself
  :cells (1 9 9 2))

(define-regression redisplay.layout.hears-of-a-body-redisplayed-by-itself.all-cells
    redisplay.layout.hears-of-a-body-redisplayed-by-itself
  :all-cells (1 9 9 2))

(define-regression redisplay.layout.hears-of-a-body-redisplayed-by-itself.cells-in-border
    redisplay.layout.hears-of-a-body-redisplayed-by-itself
  :cells-in-border (1 9 9 2))

(define-regression redisplay.layout.hears-of-a-body-redisplayed-by-itself.cells-of-items
    redisplay.layout.hears-of-a-body-redisplayed-by-itself
  :cells-of-items (1 9 9 2))

(define-regression redisplay.layout.hears-of-a-body-redisplayed-by-itself.underlined-cell
    redisplay.layout.hears-of-a-body-redisplayed-by-itself
  :underlined-cell (1 9 9 2))

(define-regression redisplay.layout.hears-of-a-body-redisplayed-by-itself.right
    redisplay.layout.hears-of-a-body-redisplayed-by-itself
  :right (1 9 9 2))

(define-regression redisplay.layout.hears-of-a-body-redisplayed-by-itself.columns
    redisplay.layout.hears-of-a-body-redisplayed-by-itself
  :columns (1 9 9 2))

(define-regression redisplay.layout.hears-of-a-body-redisplayed-by-itself.boxes-in-border
    redisplay.layout.hears-of-a-body-redisplayed-by-itself
  :boxes-in-border (1 9 9 2))

(define-regression redisplay.layout.hears-of-a-body-redisplayed-by-itself.right-below
    redisplay.layout.hears-of-a-body-redisplayed-by-itself
  :right-below (1 9 9 2))

(define-regression redisplay.layout.hears-of-a-body-redisplayed-by-itself.centered
    redisplay.layout.hears-of-a-body-redisplayed-by-itself
  :centered (1 9 9 2))

(define-regression redisplay.layout.few-rectangles-cover-what-moved.column
    redisplay.layout.few-rectangles-cover-what-moved
  ((90 0 50 13) (90 15 20 13) (90 30 50 13) (90 280 50 13)))

(define-regression redisplay.layout.few-rectangles-cover-what-moved.scattered
    redisplay.layout.few-rectangles-cover-what-moved
  ((0 0 1 1) (300 0 1 1) (0 300 1 1) (300 300 1 1) (150 0 1 1) (0 150 1 1) (150 150 1 1)
   (300 150 1 1) (150 300 1 1) (75 75 1 1)))

(define-regression redisplay.layout.an-empty-border-keeps-its-place.new-display
    redisplay.layout.an-empty-border-keeps-its-place
  :rectangle 0 nil (""))

(define-regression redisplay.layout.an-empty-border-keeps-its-place.behind-text
    redisplay.layout.an-empty-border-keeps-its-place
  :rectangle 3 nil ("x" "" "xwww" ""))

(define-regression redisplay.layout.an-empty-border-keeps-its-place.in-a-cell
    redisplay.layout.an-empty-border-keeps-its-place
  :drop-shadow 0 t ("" "x" ""))

(define-regression redisplay.layout.an-empty-border-keeps-its-place.rounded
    redisplay.layout.an-empty-border-keeps-its-place
  :rounded 2 nil ("" "x" ""))

(define-regression redisplay.gadget-in-a-kept-body.border-on-an-empty-line
    redisplay.gadget-in-a-kept-body
  :border t ((-1 10) (-1 10)))

(define-regression redisplay.gadget-in-a-kept-body.high-border-behind-a-larger-text
    redisplay.gadget-in-a-kept-body
  :border t ((0 24) (1 24)))

(define-regression redisplay.gadget-in-a-kept-body.gadget-behind-a-larger-text
    redisplay.gadget-in-a-kept-body
  :gadget t ((0 10) (1 24)))

(define-regression redisplay.gadget-in-a-kept-body.border-lower-than-the-text
    redisplay.gadget-in-a-kept-body
  :border t ((1 60) (2 60) (2 10)))

(define-regression redisplay.gadget-in-a-kept-body.gadget-lower-than-the-text
    redisplay.gadget-in-a-kept-body
  :gadget t ((1 60) (2 60) (2 10)))

(define-regression redisplay.gadget-in-a-kept-body.cursor-set-before
    redisplay.gadget-in-a-kept-body
  :margin-before t ((1 10) (3 10)))

(define-regression redisplay.gadget-in-a-kept-body.cursor-set-behind
    redisplay.gadget-in-a-kept-body
  :margin-behind t ((1 10) (3 10)))

(define-regression redisplay.a-gadget-is-no-line-break.small-break-before
    redisplay.a-gadget-is-no-line-break
  nil 0 40 (2 40) :before 4)

(define-regression redisplay.a-gadget-is-no-line-break.border-on-an-empty-line
    redisplay.a-gadget-is-no-line-break
  :rounded 3 20 (-1 10) nil 10)

(define-regression redisplay.layout.a-break-in-a-cell-counts-from-the-cell.eight-to-nine
    redisplay.layout.a-break-in-a-cell-counts-from-the-cell
  (8 9) 60 :break)

(define-regression redisplay.layout.a-break-in-a-cell-counts-from-the-cell.three-to-four
    redisplay.layout.a-break-in-a-cell-counts-from-the-cell
  (3 4) 60 :break)

(define-regression redisplay.layout.a-break-in-a-cell-counts-from-the-cell.tab
    redisplay.layout.a-break-in-a-cell-counts-from-the-cell
  (2 5) 10 :tab)

(define-regression redisplay.highlight.moves-inside-a-record-of-the-program.pin
    redisplay.highlight.moves-inside-a-record-of-the-program
  7 11)

(define-regression redisplay.line.text-follows-a-border-that-grows.all-runs
    redisplay.line.text-follows-a-border-that-grows
  ("x" "xwwwwwwww" "x") nil nil)

(define-regression redisplay.line.text-follows-a-border-that-grows.body-kept
    redisplay.line.text-follows-a-border-that-grows
  ("x" "xwwwwwwww" "x") t nil)

(define-regression redisplay.line.text-follows-a-border-that-grows.after-kept
    redisplay.line.text-follows-a-border-that-grows
  ("x" "xwwwwwwww" "x") nil t)

(define-regression redisplay.line.text-follows-a-border-that-grows.both-kept
    redisplay.line.text-follows-a-border-that-grows
  ("x" "xwwwwwwww" "x") t t)

(define-regression redisplay.layout.an-inner-body-ends-elsewhere-by-itself.tab
    redisplay.layout.an-inner-body-ends-elsewhere-by-itself
  (1 2 4) #.(format nil "a~Cb" #\tab) nil nil)

(define-regression redisplay.layout.an-inner-body-ends-elsewhere-by-itself.break
    redisplay.layout.an-inner-body-ends-elsewhere-by-itself
  (1 2 4) #.(format nil "a~%b") nil nil)

(define-regression redisplay.layout.an-inner-body-ends-elsewhere-by-itself.break-in-a-cell
    redisplay.layout.an-inner-body-ends-elsewhere-by-itself
  (1 2 4) #.(format nil "a~%b") t nil)

(define-regression redisplay.layout.an-inner-body-ends-elsewhere-by-itself.text-behind-a-break
    redisplay.layout.an-inner-body-ends-elsewhere-by-itself
  (1 1 1) #.(format nil "a~%b") nil t)

(define-regression redisplay.layout.an-inner-body-ends-elsewhere-by-itself.text-behind-another-width
    redisplay.layout.an-inner-body-ends-elsewhere-by-itself
  (1 1 1) "ab" nil t)

(define-regression redisplay.layout.an-inner-body-ends-elsewhere-by-itself.text-behind-in-a-cell
    redisplay.layout.an-inner-body-ends-elsewhere-by-itself
  (1 1 1) "ab" t t)
