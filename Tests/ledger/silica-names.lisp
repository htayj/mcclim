(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.silica-names
  :in :mcclim.ledger)

(test ledger.silica-package
  "A name that another package exports is the same symbol, and no name is without a meaning."
  (is (eq (find-package "CLIM-SILICA") (find-package "SILICA")))
  (do-external-symbols (symbol "SILICA")
    (is (or (fboundp symbol) (boundp symbol) (find-class symbol nil))
        "~S means nothing" symbol)
    (dolist (package '("CLIM" "CLIM-SYS" "CLIM-EXTENSIONS" "CLIM-BACKEND"))
      (multiple-value-bind (other status) (find-symbol (symbol-name symbol) package)
        (is (or (not (eq status :external)) (eq symbol other))
            "~S is another symbol than ~S" symbol other)))))

(defvar *painted-texts* nil)

(defmethod medium-draw-text* :before
    ((medium clim-null:null-medium) string x y start end align-x align-y
     toward-x toward-y transform-glyphs)
  (declare (ignore x y align-x align-y toward-x toward-y transform-glyphs))
  (when *painted-texts*
    (push (subseq (string string) start end) (rest *painted-texts*))))

(define-application-frame output-history-frame ()
  ()
  (:menu-bar nil)
  (:panes (output :application :width :compute :height :compute :scroll-bars nil))
  (:layouts (default (vertically () output))))

(defun recorded-words (record)
  (let ((words '()))
    (labels ((visit (record)
               (if (typep record 'text-displayed-output-record)
                   (push (text-displayed-output-record-string record) words)
                   (map-over-output-records #'visit record))))
      (visit record))
    (reverse words)))

(test ledger.set-output-history
  "Output goes to the new history, and the old one keeps what it has."
  (with-ledger-frame (frame 'output-history-frame)
    (let* ((stream (find-pane-named frame 'output))
           (old (stream-output-history stream))
           (new (make-instance 'climi::standard-tree-output-history)))
      (write-string "old" stream)
      (is (eq new (setf (stream-output-history stream) new)))
      (is (eq new (stream-output-history stream)))
      (is (eq new (stream-current-output-record stream)))
      (is (eq stream (climi::output-history-stream new)))
      (write-string "new" stream)
      (finish-output stream)
      (is (equal '("old") (recorded-words old)))
      (is (equal '("new") (recorded-words new)))
      (let ((encapsulating (make-instance 'standard-encapsulating-stream :stream stream)))
        (setf (stream-output-history encapsulating) old)
        (is (eq old (stream-output-history stream))))
      (is (equal '("old") (recorded-words (stream-output-history stream))))
      (signals type-error
        (setf (stream-output-history stream)
              (make-instance 'standard-sequence-output-record))))))

(test ledger.set-output-history.painted
  "The pane is painted when it gets another history, and not when it gets the same."
  (with-ledger-frame (frame 'output-history-frame)
    (let* ((stream (find-pane-named frame 'output))
           (old (stream-output-history stream))
           (new (make-instance 'climi::standard-tree-output-history)))
      (write-string "old" stream)
      (setf (stream-output-history stream) new)
      (flet ((texts (history)
               (let ((*painted-texts* (list :painted)))
                 (setf (stream-output-history stream) history)
                 (reverse (rest *painted-texts*)))))
        (is (equal '() (texts new)))
        (is (equal '("old") (remove-duplicates (texts old) :test #'equal)))
        (is (equal '() (texts old)))))))

(test ledger.gadget-setters.arguments
  "A text style can be a list, as in code for other CLIMs."
  (let ((button (make-instance 'push-button :label "a")))
    (setf (pane-text-style button) '(:fix :roman 10))
    (is (eql 10 (text-style-size (pane-text-style button))))
    (signals error (setf (pane-text-style button) '(:fix)))
    (is (eql 10 (text-style-size (pane-text-style button)))))
  (is (silica:gadget-editable-p (make-instance 'text-field)))
  (is (not (silica:gadget-editable-p (make-instance 'text-field :editable-p nil)))))
