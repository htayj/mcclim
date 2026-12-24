(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.output-records
  :in :mcclim.ledger)

(test ledger.output-record-size
  "Every output record class takes :SIZE, and a small size is no limit."
  (dolist (class '(standard-sequence-output-record standard-tree-output-record))
    (dolist (size '(0 1 100))
      (let ((record (make-instance class :size size)))
        (is (= 0 (output-record-count record)))
        (dotimes (i 20)
          (add-output-record (make-instance 'standard-sequence-output-record
                                            :x-position i :y-position i)
                             record))
        (is (= 20 (output-record-count record)))))))

(test ledger.graph-hash-table
  "The nodes of a graph that merges duplicates are found in its :HASH-TABLE."
  (with-ledger-frame (frame 'stream-options-frame)
    (let ((pane (find-pane-named frame 'plain))
          (table (make-hash-table :test #'equal)))
      (setf (gethash "stale" table) t)
      (flet ((format-graph (&rest args)
               (apply #'format-graph-from-roots (list "a" (copy-seq "a") "b")
                      #'princ (constantly '()) :stream pane args)))
        (let ((graph (format-graph :merge-duplicates t :duplicate-test #'equal
                                   :hash-table table)))
          (is (= 2 (hash-table-count table)))
          (is (member (gethash "a" table) (graph-root-nodes graph)))
          (is (member (gethash "b" table) (graph-root-nodes graph))))
        (is (= 2 (length (remove-duplicates
                          (graph-root-nodes
                           (format-graph :merge-duplicates t :duplicate-test #'equal))))))
        (is (= 3 (length (remove-duplicates
                          (graph-root-nodes (format-graph :merge-duplicates nil))))))))))

(defun copied-output (pane &optional region record)
  (with-output-to-string (stream)
    (copy-textual-output-history pane stream region record)))

(defmacro with-measured-stream ((stream) &body body)
  "STREAM records output and has the metrics of a real font."
  `(with-output-to-drawing-stream (,stream :svg nil :width 600 :height 500)
     ,@body))

(test ledger.copy-textual-output-history
  "Text is copied from top to bottom, with its blank lines and columns, as on Genera."
  (with-measured-stream (stream)
    (is (equal "" (copied-output stream)))
    (format stream "alpha~%beta~%~%  gamma")
    (draw-text* stream "drawn" 100 100)
    (is (equal (format nil "alpha~%beta~%~%  gamma") (copied-output stream)))
    (is (equal "alpha" (copied-output stream (make-rectangle* 0 0 50 8))))
    (is (equal "" (copied-output stream (make-rectangle* 300 300 310 310))))))

(test ledger.copy-textual-output-history.order
  "The order is that of the places on the screen, not that of the output."
  (with-measured-stream (stream)
    (let ((line (stream-line-height stream))
          (column (stream-character-width stream #\Space)))
      (flet ((write-at (string column-count line-count)
               (setf (stream-cursor-position stream)
                     (values (* column-count column) (* line-count line)))
               (write-string string stream)))
        (write-at "low" 0 2)
        (write-at "right" (+ 3 (/ (stream-string-width stream "left") column)) 0)
        (write-at "left" 0 0))
      (is (equal (format nil "left   right~%~%low") (copied-output stream)))
      (let ((record (with-new-output-record (stream)
                      (write-string "inner" stream))))
        (is (equal "inner" (string-left-trim " " (copied-output stream nil record))))))))
