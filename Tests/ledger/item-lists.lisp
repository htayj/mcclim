(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.item-lists
  :in :mcclim.ledger)

(defun item-list-columns (pane &rest args)
  "The number of columns that six cells of 50 by 10 are laid out in."
  (let ((positions '()))
    (map-over-output-records
     (lambda (cell)
       (pushnew (bounding-rectangle-min-x cell) positions))
     (apply #'climi::invoke-formatting-item-list pane
            (lambda (pane)
              (dotimes (i 6)
                (formatting-cell (pane)
                  (draw-rectangle* pane 0 0 50 10))))
            :x-spacing 0 :y-spacing 0 args))
    (length positions)))

(test ledger.item-list-stream-size
  "The size given for the stream stands in for the size of the stream."
  (with-ledger-frame (frame 'stream-options-frame :width 600 :height 500)
    (let ((pane (find-pane-named frame 'plain)))
      (is (= 6 (item-list-columns pane)))
      (is (= 2 (item-list-columns pane :stream-width 120)))
      (is (= 3 (item-list-columns pane :stream-width 120 :max-width 170)))
      (is (= 1 (item-list-columns pane :row-wise nil)))
      (is (= 2 (item-list-columns pane :row-wise nil :stream-height 35)))
      (is (= 3 (item-list-columns pane :row-wise nil :stream-height 35 :max-height 25)))
      (finishes (formatting-item-list (pane :stream-width 100 :stream-height 100)
                  (formatting-cell (pane) (draw-rectangle* pane 0 0 5 5)))))))
