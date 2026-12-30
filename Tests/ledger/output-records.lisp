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

(defun call-with-nested-records (continuation)
  (with-ledger-frame (frame 'stream-options-frame)
    (let ((stream (find-pane-named frame 'plain)) inner leaf)
      (let ((outer (with-new-output-record (stream)
                     (draw-point* stream 20 30)
                     (setf inner (with-new-output-record (stream)
                                   (setf leaf (with-new-output-record (stream)
                                                (draw-rectangle* stream 100 120 150 170))))))))
        (funcall continuation stream outer inner leaf)))))

(defun edges (region)
  (multiple-value-list (bounding-rectangle* region)))

(test ledger.output-record-setters
  "The setter functions move a record with its children and store the cursor."
  (call-with-nested-records
   (lambda (stream outer inner leaf)
     (declare (ignore stream outer))
     (clim:output-record-set-position inner 7 9)
     (is (equalp '(7 9 57 59) (edges leaf)))
     (is (eq inner (clim:bounding-rectangle-set-position inner 5 6)))
     (is (equalp '(5 6 55 56) (edges leaf)))
     (clim:output-record-set-start-cursor-position leaf 1 2)
     (clim:output-record-set-end-cursor-position leaf 3 4)
     (is (equalp '(5 6 55 56) (edges leaf)))))
  (with-ledger-frame (frame 'stream-options-frame)
    (let* ((stream (find-pane-named frame 'plain))
           (record (with-new-output-record (stream 'standard-updating-output-record)
                     (write-string "hello" stream))))
      (clim:output-record-set-start-cursor-position record 1 2)
      (clim:output-record-set-end-cursor-position record 3 4)
      (is (equalp '(1 2 3 4)
                  (append (multiple-value-list (output-record-start-cursor-position record))
                          (multiple-value-list (output-record-end-cursor-position record))))))))

(test ledger.output-record-coordinates
  "The offset of a record takes its coordinates to those of the stream and back."
  (call-with-nested-records
   (lambda (stream outer inner leaf)
     (dolist (record (list nil outer inner leaf))
       (is (equalp '(0 0) (multiple-value-list
                           (clim:convert-from-relative-to-absolute-coordinates stream record))))
       (is (equalp '(0 0) (multiple-value-list
                           (clim:convert-from-absolute-to-relative-coordinates stream record)))))
     (dolist (pair (list (list outer leaf) (list outer outer) (list inner leaf)))
       (destructuring-bind (ancestor descendant) pair
         (is (equalp '(0 0) (multiple-value-list
                             (clim:convert-from-ancestor-to-descendant-coordinates
                              ancestor descendant))))
         (is (equalp '(0 0) (multiple-value-list
                             (clim:convert-from-descendant-to-ancestor-coordinates
                              descendant ancestor))))))
     (signals error (clim:convert-from-ancestor-to-descendant-coordinates leaf outer))
     (signals error (clim:convert-from-descendant-to-ancestor-coordinates outer leaf)))))

(defclass ledger-r-tree-record (clim:r-tree-output-record) ())
(defgeneric r-tree-name (record)
  (:method (record) nil)
  (:method ((record clim:r-tree-output-record)) :record)
  (:method ((record clim:r-tree-output-history)) :history))

(test ledger.r-tree-output-record
  "The names of the r-tree classes make, name, specialize and extend tree records."
  (with-ledger-frame (frame 'stream-options-frame)
    (let* ((stream (find-pane-named frame 'plain))
           (record (with-new-output-record (stream 'clim:r-tree-output-record)
                     (dotimes (i 12) (draw-point* stream (* 10 i) 5))))
           (found 0))
      (map-over-output-records-overlapping-region
       (lambda (child) (declare (ignore child)) (incf found))
       record (make-bounding-rectangle 0 0 35 10))
      (is (= 12 (output-record-count record)))
      (is (= 4 found))
      (is (typep record 'clim:r-tree-output-record))
      (is (eq :record (r-tree-name record)))
      (is (eq :record (r-tree-name (make-instance 'ledger-r-tree-record))))
      (is (typep (stream-output-history stream) 'clim:r-tree-output-history))
      (is (eq :history (r-tree-name (stream-output-history stream))))
      (is (eq 'standard-tree-output-record
              (class-name (find-class 'clim:r-tree-output-record)))))))

(test ledger.encapsulated-page
  "Margins, the page and the line break function belong to the underlying stream."
  (with-measured-stream (pane)
    (let* ((stream (make-instance 'standard-encapsulating-stream :stream pane))
           (margins (climi::stream-text-margins pane))
           (page (climi::stream-page-region pane))
           (other (make-bounding-rectangle 7 9 80 90))
           (hook (lambda (s soft) (declare (ignore soft)) (write-char #\> s))))
      (is (eq margins (climi::stream-text-margins stream)))
      (is (eq page (climi::stream-page-region stream)))
      (setf (climi::stream-page-region stream) other)
      (is (eq other (climi::stream-page-region pane)))
      (setf (climi::stream-page-region pane) page)
      (climi::with-temporary-margins (stream :left '(:absolute 17))
        (is (equal '(:absolute 17) (getf (climi::stream-text-margins pane) :left)))
        (is (= 17 (bounding-rectangle-min-x (climi::stream-page-region stream)))))
      (is (equal margins (climi::stream-text-margins pane)))
      (setf (climi::after-line-break stream) hook)
      (is (eq hook (climi::after-line-break pane)))
      (is (eq hook (climi::after-line-break stream)))
      (setf (climi::after-line-break stream) nil))))

(test ledger.encapsulated-table
  "A table with text after a line break makes the same records through either stream."
  (with-measured-stream (pane)
    (labels ((places (record)
               (let ((children nil))
                 (map-over-output-records (lambda (child) (push (places child) children)) record)
                 (list (class-name (class-of record)) (multiple-value-list (bounding-rectangle* record))
                       (nreverse children))))
             (show (stream)
               (let ((record (with-output-to-output-record (pane)
                               (setf (stream-cursor-position stream) (values 28 19))
                               (formatting-table (stream)
                                 (formatting-row (stream)
                                   (formatting-cell (stream) (format stream "one~%two")))))))
                 (is (plusp (output-record-count record)))
                 (places record))))
      (is (equalp (show pane) (show (make-instance 'standard-encapsulating-stream :stream pane)))))))

(test ledger.cursor-after-lines
  "The cursor after a table, an item list and lines in a border, also on a stream that encapsulates
another one, as the input editor does."
  (with-measured-stream (stream)
    (let ((height (bounding-rectangle-height (with-output-to-output-record (stream)
                                               (write-string "cell" stream)))))
      (flet ((lines (stream)
               (format stream "one~%two~%three"))
             (cells (stream)
               (dotimes (i 3)
                 (formatting-cell (stream) (format stream "cell ~D" i)))))
        (dolist (stream (list stream (make-instance 'standard-encapsulating-stream :stream stream)))
          (dolist (record (list (lambda ()
                                  (formatting-table (stream)
                                    (dotimes (i 3)
                                      (formatting-row (stream) (cells stream)))))
                                (lambda ()
                                  (formatting-item-list (stream :n-columns 1) (cells stream)))
                                (lambda ()
                                  (surrounding-output-with-border (stream) (lines stream)))))
            (fresh-line stream)
            (let ((record (funcall record)))
              (multiple-value-bind (x y) (stream-cursor-position stream)
                (is (= x (bounding-rectangle-max-x record)))
                (is (= (bounding-rectangle-max-y record) (+ y height))))
              (climi::stream-close-text-output-record stream)
              (terpri stream)
              (is (<= (bounding-rectangle-max-y record)
                      (nth-value 1 (stream-cursor-position stream)))))))))))

(test ledger.line-after-large-output
  "A line break with a smaller text style, in a text record of its own, passes all of the line."
  (flet ((node (stream)
           (write-string "node" stream)))
    (dolist (draw (list (lambda (stream)
                          (formatting-table (stream)
                            (dotimes (i 2)
                              (formatting-row (stream) (formatting-cell (stream) (node stream))))))
                        (lambda (stream)
                          (format-graph-from-roots
                           '(1) (lambda (node stream) (declare (ignore node)) (node stream))
                           (constantly '()) :stream stream))
                        (lambda (stream)
                          (surrounding-output-with-border (stream :padding 9) (node stream)))
                        (lambda (stream)
                          (with-new-output-record (stream) (node stream)))))
      (with-measured-stream (stream)
        (let ((record (with-new-output-record (stream)
                        (with-text-size (stream 40) (funcall draw stream)))))
          (with-new-output-record (stream) (terpri stream))
          (is (<= (bounding-rectangle-max-y record)
                  (nth-value 1 (stream-cursor-position stream)))))
        (flet ((empty-line ()
                 (let ((y (nth-value 1 (stream-cursor-position stream))))
                   (terpri stream)
                   (- (nth-value 1 (stream-cursor-position stream)) y))))
          (is (= (empty-line) (empty-line))))))))

(define-application-frame beeping-frame () ()
  (:menu-bar nil)
  (:panes (main :application :scroll-bars nil :display-function nil))
  (:layouts (default main)))

(defvar *port-beeps* 0)

(defmethod medium-beep :before ((medium clim-null::null-medium))
  (incf *port-beeps*))

(test ledger.beep-of-a-pane-reaches-the-port
  "A stream pane records with a medium of its own, which belongs to no backend."
  (with-ledger-frame (frame 'beeping-frame)
    (let ((*port-beeps* 0)
          (pane (find-pane-named frame 'main)))
      (beep pane)
      (is (= 1 *port-beeps*))
      (let ((*standard-output* pane))
        (beep))
      (is (= 2 *port-beeps*)))))

(test ledger.finished-image-still-answers
  "The stream of an image that is finished has no port, but its records are still there."
  (let ((stream nil))
    (with-output-to-drawing-stream (image :raster :pattern :width 100 :height 100)
      (setf stream image)
      (draw-point* image 10 10))
    (finishes (beep stream))
    (is (< (clime:medium-miter-limit stream) 1/1000))))

(test ledger.sharp-corner-has-no-long-record
  "The raster port cuts a corner of 3 degrees, so the record ends near the corner too."
  (with-output-to-drawing-stream (stream :raster :pattern :width 400 :height 100)
    (let ((record (with-output-to-output-record (stream)
                    (draw-polygon* stream '(20 30 150 34 20 38)
                                   :closed nil :filled nil :line-thickness 10
                                   :line-joint-shape :miter))))
      (is (<= 150 (bounding-rectangle-max-x record) 160)))))
