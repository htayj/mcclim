(cl:in-package #:clim-properties)

(define-regression records.add-rejects-distant-ancestor.pin-1
    records.add-rejects-distant-ancestor
  ((:add-compound 0 :sequence) (:add-compound 1 :sequence)) 0)

(define-regression records.clear-restores-initial-extent.pin-1
    records.clear-restores-initial-extent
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
