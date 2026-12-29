(cl:in-package #:clim-properties)

(define-regression records.graphics-leaves-stay-childless.pin-1
    records.graphics-leaves-stay-childless 3 5)

(define-regression records.rebuilding-preserves-clips.pin-1
    records.rebuilding-preserves-clips :rectangle 1 2)

(define-regression records.clear-forgets-updating-children.pin-1
    records.clear-forgets-updating-children 4)

(define-regression records.character-output-obeys-recording.pin-1
    records.character-output-obeys-recording "Ab" #\X)

(define-regression records.page-corners-and-baseline.pin-1
    records.page-corners-and-baseline nil t t 24 15)

(define-regression records.wrapped-replay-is-drawing-the-design.pin-1
    records.wrapped-replay-is-drawing-the-design 5 6 3 4)

(define-regression records.pixmap-copy-bypasses-history.pin-1
    records.pixmap-copy-bypasses-history 4 8)

(define-regression records.add-rejects-distant-ancestor.pin-1
    records.add-rejects-distant-ancestor
  ((:add-compound 0 :sequence) (:add-compound 1 :sequence)) 0)

(define-regression records.clear-resets-extent-to-origin.pin-1
    records.clear-resets-extent-to-origin
  0 0 :sequence ((:rect 0 0 1 1) (:rect 0 1 1 1)) t)

(define-regression records.extent-ignores-empty-children.pin-1
    records.extent-ignores-empty-children
  ((:add 0 0 -2 0 1) (:add-compound 0 :sequence) (:clear 1)))

(define-regression records.extent-ignores-empty-children.pin-2
    records.extent-ignores-empty-children
  ((:add 0 0 0 1 1) (:add-compound 0 :sequence) (:move 2 0 2)))

(define-regression records.recompute-ignores-empty-children.pin-1
    records.recompute-ignores-empty-children
  ((:add 0 0 1 0 1) (:add-compound 0 :sequence)))

(define-regression records.region-query-agrees-on-thin-children.pin-1
    records.region-query-agrees-on-thin-children
  (:rect 0 0 1 0) (:rect 0 0 1 1))

(define-regression records.sequence-delete-ignores-foreign-child.pin-1
    records.sequence-delete-ignores-foreign-child
  nil (:rect 0 0 1 1) t)

(define-regression records.tree-delete-ignores-foreign-child.pin-1
    records.tree-delete-ignores-foreign-child
  nil (:rect 0 0 1 1) nil)

(define-regression records.tree-region-query-with-offset.pin-1
    records.tree-region-query-with-offset
  ((:add 0 0 0 1 1)) ((:rect 0 0 1 1)) -2 0)

(define-regression records.recording-stream-draws.pin-1
    records.recording-stream-draws
  (:scene ((:draw-rectangle (:rect 0 0 1 1) nil (:rgb 0 0 0)
                            (:line-style 1 :butt :miter nil)))
          nil nil))

(define-regression records.text-replay-equals-drawing.pin-1
    records.text-replay-equals-drawing
  "!")

(define-regression records.disabled-recording-keeps-text-out.pin-1
    records.disabled-recording-keeps-text-out
  ("a"))

(define-regression records.square-cap-stays-in-bounds.pin-1
    records.square-cap-stays-in-bounds
  (:line 10 10 30 30) 6)

(define-regression records.clipped-output-keeps-bounds.pin-1
    records.clipped-output-keeps-bounds
  (:rect 0 0 65 1) (:rect 15 0 50 1))

(define-regression records.arc-stays-in-bounds.pin-1
    records.arc-stays-in-bounds
  (:ellipse 0 0 1 0 2 2 2.617993877991494d0 5.759586531581287d0) t)

(define-regression records.replay-restores-cleared-canvas.pin-1
    records.replay-restores-cleared-canvas
  (:scene ((:draw-rectangle (:rect 0 0 1 1) nil (:rgb 0 0 0) (:line-style 1 :butt :miter nil))
           (:draw-ellipse (:ellipse 0 0 1 0 0 1 0.0d0 0.1308996938995747d0) nil (:rgb 0 0 0)
                          (:line-style 3 :square :miter nil)))
          (:tr 0 -1 -1 0 32 32) nil))

(define-regression records.replay-restores-cleared-canvas.pin-2
    records.replay-restores-cleared-canvas
  (:scene ((:draw-polygon (:polygon (0 0) (8 0) (0 8)) nil (:rgb 0 0 0)
                          (:line-style 1 :butt :miter nil))
           (:draw-ellipse (:ellipse 0 0 2 0 0 1 0.0d0 0.39269908169872414d0) nil (:rgb 0 0 0)
                          (:line-style 4 :butt :miter nil)))
          (:tr 0 -1 -1 0 32 32) nil))

(define-regression records.replay-restores-cleared-canvas.pin-3
    records.replay-restores-cleared-canvas
  (:scene ((:draw-line (:line 0 0 0 0) (:rgb 0 0 0) (:line-style 1 :butt :miter nil))
           (:draw-ellipse (:ellipse 0 0 1 0 0 3 0.2617993877991494d0 2.748893571891069d0) nil
                          (:rgb 0 0 0) (:line-style 1 :butt :miter 0)))
          (:tr 0 -1 -1 0 32 32) (:rectangle-set (:rect 0 0 32 32))))

(define-regression records.replay-restores-cleared-canvas.pin-4
    records.replay-restores-cleared-canvas
  (:scene ((:draw-line (:line 0 0 0 0) (:rgb 0 0 0) (:line-style 1 :butt :miter nil))
           (:draw-line (:line 1 41 0 40) (:rgb 0 0 0) (:line-style 5 :square :miter nil)))
          (:tr 1 0 0 1 32 27) nil))

(define-regression records.replay-equals-drawing.pin-1
    records.replay-equals-drawing
  (:scene ((:draw-ellipse (:ellipse 0 0 1 0 0 3 0.6544984694978735d0 1.308996938995747d0) nil
                          (:rgb 0 0 0) (:line-style 2 :butt :miter 0)))
          (:tr 0 1 1 0 32 32) nil))

(define-regression records.replay-restores-cleared-canvas.pin-5
    records.replay-restores-cleared-canvas
  (:scene ((:draw-line (:line 0 0 0 0) (:rgb 0 0 0) (:line-style 1 :butt :miter nil))
           (:draw-ellipse (:ellipse 0 0 3 0 0 2 0.1308996938995747d0 0.6544984694978735d0) nil
                          (:rgb 0 0 0) (:line-style 2 :butt :miter nil)))
          (:tr 0 1 1 0 32 32) nil))

(define-regression records.outline-stays-in-bounds.pin-1
    records.outline-stays-in-bounds
  :lines (0 0 1 1 0 0 0 0) 2 :square :miter nil)

(define-regression records.outline-stays-in-bounds.pin-2
    records.outline-stays-in-bounds
  :open (-1 10 25 18 0 0 0 0) 3 :round :bevel t)

(define-regression records.outline-stays-in-bounds.pin-3
    records.outline-stays-in-bounds
  :open (51 30 8 -1 4 0 5 0) 3 :round :bevel t)

(define-regression records.transformed-arc-stays-in-bounds.pin-1
    records.transformed-arc-stays-in-bounds
  (:ellipse 13 0 1 0 3 8 0.7853981633974483d0 5.105088062083413d0) nil 2 1)

(define-regression records.transformed-arc-stays-in-bounds.pin-2
    records.transformed-arc-stays-in-bounds
  (:ellipse 0 0 2 0 0 1 0.1308996938995747d0 0.2617993877991494d0) nil 1 1/2)

(define-regression records.switched-recording-keeps-its-text.pin-1
    records.switched-recording-keeps-its-text
  ((:text nil "a") (:text nil "a")))

(define-regression records.clear-resets-extent-to-origin.pin-2
    records.clear-resets-extent-to-origin
  7 9 :tree ((:rect 50 50 10 10)) nil)

(define-regression records.clear-resets-extent-to-origin.pin-3
    records.clear-resets-extent-to-origin
  7 9 :sequence ((:rect 50 50 10 10)) t)

(define-regression records.transformed-arc-stays-in-bounds.pin-3
    records.transformed-arc-stays-in-bounds
  (:ellipse 6 29 11 0 -6 16 nil nil) nil 1 1/2)

(define-regression records.offset-replay-is-complete.pin-1
    records.offset-replay-is-complete
  :table ((:draw-rectangle (:rect 2 2 1 1) t (:rgb 0 0 0) (:line-style 1 :butt :miter nil)))
  0 2)

(define-regression records.output-to-record-leaves-stream-alone.diverted-output-moves-cursor
    records.output-to-record-leaves-stream-alone
    (:scene ((:draw-text "" 0 0 (:rgb 0 0 0) (:text-style :fix :roman 8))) nil
     (:rect 0 0 1 1)) "" "" (:rgb 0 0 0) (:text-style :fix :roman 8) 0)

(define-regression records.diverted-output-leaves-every-place-of-the-cursor.visibility
    records.diverted-output-leaves-every-place-of-the-cursor
  () ((:visibility 2)) nil)

(define-regression records.diverted-output-leaves-every-place-of-the-cursor.thrown
    records.diverted-output-leaves-every-place-of-the-cursor
  ((:position 3) (:line-size 5)) ((:margins 4) (:position 1) (:offset 2) (:extent 2)) t)

(define-regression records.a-saved-cursor-is-read-once.position
    records.a-saved-cursor-is-read-once
  ((:position 3)))

(define-regression records.margins-set-the-page-of-the-moment.characters
    records.margins-set-the-page-of-the-moment
  ((:margins ((:left :absolute (1 :character)))) (:size 20) (:again)))

(define-regression records.margins-set-the-page-of-the-moment.everywhere
    records.margins-set-the-page-of-the-moment
  ((:region :everywhere) (:margins ()) (:size 20) (:again)))

(define-regression records.margins-set-the-page-of-the-moment.other-region
    records.margins-set-the-page-of-the-moment
  ((:margins ((:right :relative 3))) (:region 25) (:again)))

(define-regression records.erase-checks-membership.erase-keeps-record
    records.erase-checks-membership
    nil (:draw-rectangle (:rect 2 2 1 1) t (:rgb 0 0 0) (:line-style 1 :butt :miter nil)))

(define-regression records.extent-contains-children.move-leaves-children
    records.extent-contains-children
    ((:add 0 0 0 0 1) (:move 2 1 0) (:move 1 0 0)))

(define-regression records.position-query-matches-brute-force.sequence-position-query-strict
    records.position-query-matches-brute-force
    ((:add 0 0 0 0 0)) ((0 0 0 0)))

(define-regression records.output-to-record-leaves-stream-alone.text-record-drops-last-character
    records.output-to-record-leaves-stream-alone
    (:scene ((:draw-text "" 0 0 (:rgb 0 0 0) (:text-style :fix :roman 8))) nil
     (:rect 0 0 1 1)) "" "a" (:rgb 0 0 0) (:text-style :fix :roman 8) 0)

(define-regression records.structure-matches-model.tree-delete-keeps-count
    records.structure-matches-model
    ((:add 0 0 0 0 0) (:delete 0)))

(define-regression records.union.is-one-record.pin-1
  records.union.is-one-record
  ((:polygon (4 4) (30 4) (30 30) (4 30)) (:rect 20 20 20 20)) 1/2 5 -3)

(define-regression records.extent-ignores-empty-children.emptied-child-on-the-edge-is-ignored
    records.extent-ignores-empty-children
  ((:add-compound 0 :tree) (:add 1 0 0 2 2) (:add 0 5 5 2 2) (:clear 1)))

(define-regression records.extent-is-union-of-children.deleted-child-on-the-edge-is-ignored
    records.extent-is-union-of-children
  ((:add 0 0 0 2 2) (:add 0 5 5 2 2) (:delete 0)))

(define-regression records.extent-ignores-empty-children.tree-extent-counts-empty-records
    records.extent-ignores-empty-children
  ((:add 0 -9 -9 0 0) (:add 0 0 0 2 2) (:add 0 5 5 2 2) (:delete 1)))

(define-regression records.recompute-tells-the-tree.recompute-keeps-old-entries
    records.recompute-tells-the-tree
  ((:add-group 0 :sequence 0 0 1 1) (:add-group 0 :sequence 0 0 1 1)
   (:add-group 1 :sequence 1 0 1 1) (:add-group 0 :sequence 0 0 1 1)
   (:add-group 25 :sequence 0 0 1 1) (:add-group 5 :sequence 0 0 1 1))
  -1 0 (30 11))

(define-regression records.moved-record-takes-its-ink-along.pattern
  records.moved-record-takes-its-ink-along
  :tile 0 0 2 1 nil)

(define-regression records.clipped-children-count-as-clipped.entries-count-instead-of-records
    records.clipped-children-count-as-clipped
  ((0 0 2 2 3) (10 0 2 2 0)) (1))

(define-regression records.every-way-tells-the-parent.tree-forgets-a-changed-child
    records.every-way-tells-the-parent
  ((:rectangle 0 0 2 2) (:move 0 5 5)))

(define-regression records.every-way-tells-the-parent.gadget-grows
    records.every-way-tells-the-parent
  ((:gadget 2 2) (:gadget 2 2) (:size-gadget 0 12 12) (:size-gadget 1 12 12)))

(define-regression records.scrolling-brings-the-gadget-to-its-record.offscreen-button
    records.scrolling-brings-the-gadget-to-its-record 274 174)

(define-regression records.every-way-tells-the-parent.gadget-after-graphs
    records.every-way-tells-the-parent
  ((:gadget 1 1) (:graph 1 1) (:gadget 1 1) (:redisplay 1 1) (:gadget 1 1)
   (:add-string 0) (:graph 1 1) (:delete 7) (:gadget 1 1) (:move 37 0 -1)))

(define-regression records.every-way-tells-the-parent.gadget-follows-its-record
    records.every-way-tells-the-parent
  ((:gadget 1 1) (:move 0 0 -1)))

(define-regression records.large-tree-extent.moved-tree-keeps-its-nodes
    records.large-tree-extent
  ((0 0 2 2 12 5)) ((:move 0 100 0)) (0 0 0))

(define-regression records.changes-inside-a-record-stay-inside.nested
    records.changes-inside-a-record-stay-inside
  ((:red 3 20 10) (:blue 5 12 30)))
