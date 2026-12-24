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
