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

(defun in-other-thread (function)
  (sb-thread:join-thread (sb-thread:make-thread function)))

(defun recorded-text-styles (stream)
  "The words in the history of STREAM and the size of the text style of each."
  (let ((words '()))
    (labels ((visit (record)
               (if (typep record 'text-displayed-output-record)
                   (loop for chunk across (climi::text-output-record-chunks record)
                         for style = (climi::graphics-state-text-style chunk)
                         do (push (list (slot-value chunk 'climi::string)
                                        (text-style-size style))
                                  words))
                   (map-over-output-records #'visit record))))
      (visit (stream-output-history stream)))
    (reverse words)))

(test ledger.set-stream-text-style
  "Later output of every thread has the new text style, unless the program chose another."
  (with-ledger-frame (frame 'output-history-frame)
    (let ((stream (find-pane-named frame 'output)))
      (flet ((set-size (size)
               (setf (pane-text-style stream) (make-text-style :fix :roman size)))
             (line (word)
               (write-line word stream)
               (finish-output stream)))
        (set-size 10)
        (line "ten")
        (in-other-thread (lambda () (set-size 20) (line "twenty")))
        (line "frame-twenty")
        (with-text-style (stream (make-text-style :fix :roman 7))
          (in-other-thread (lambda () (set-size 30)))
          (line "seven"))
        (line "thirty")
        (in-other-thread (lambda () (line "other-thirty")))
        (is (equal '(("ten" 10) ("twenty" 20) ("frame-twenty" 20) ("seven" 7)
                     ("thirty" 30) ("other-thirty" 30))
                   (recorded-text-styles stream)))))))

(test ledger.set-output-history.other-thread
  "Output of every thread goes to a history that another thread has set."
  (with-ledger-frame (frame 'output-history-frame)
    (let ((stream (find-pane-named frame 'output))
          (new (make-instance 'climi::standard-tree-output-history)))
      (write-string "old" stream)
      (finish-output stream)
      (in-other-thread (lambda () (setf (stream-output-history stream) new)))
      (write-string "new" stream)
      (finish-output stream)
      (in-other-thread (lambda () (write-string "other" stream) (finish-output stream)))
      (is (equal '("new" "other") (recorded-words new))))))

(test ledger.gadget-setters.arguments
  "A text style can be a list, as in code for other CLIMs."
  (let ((button (make-instance 'push-button :label "a")))
    (setf (pane-text-style button) '(:fix :roman 10))
    (is (eql 10 (text-style-size (pane-text-style button))))
    (signals error (setf (pane-text-style button) '(:fix)))
    (is (eql 10 (text-style-size (pane-text-style button)))))
  (is (silica:gadget-editable-p (make-instance 'text-field)))
  (is (not (silica:gadget-editable-p (make-instance 'text-field :editable-p nil)))))

(test ledger.focus-callbacks
  "The callbacks of a gadget hear of the focus, with the arguments of a list."
  (let* ((calls '())
         (note (lambda (gadget &rest arguments)
                 (push (list* (gadget-id gadget) arguments) calls)))
         (first (make-instance 'text-field :id 'first :focus-in-callback (list note :in)
                                           :focus-out-callback (list note :out)))
         (second (make-instance 'text-field :id 'second :focus-in-callback note))
         (silent (make-instance 'text-field :id 'silent)))
    (is (typep first 'silica:focus-gadget))
    (flet ((calls (gadget state)
             (setf calls '())
             (climi::note-input-focus-changed gadget state)
             calls))
      (is (equal '((first :in)) (calls first t)))
      (is (equal '((first :out)) (calls first nil)))
      (is (equal '((second)) (calls second t)))
      (is (equal '() (calls second nil)))
      (is (equal '() (calls silent t))))))

(test ledger.gadget-readers
  (is (eql 3 (silica:gadget-visible-items (make-instance 'list-pane :visible-items 3))))
  (is (null (silica:gadget-visible-items (make-instance 'list-pane))))
  (let ((editor (make-instance 'text-editor :ncolumns 30 :nlines 4)))
    (is (eql 30 (silica:gadget-columns editor)))
    (is (eql 4 (silica:gadget-lines editor))))
  (is (eq :left (silica:gadget-alignment (make-instance 'push-button :align-x :left))))
  (loop for (mode value . selected) in '((:one-of 2 nil t nil) (:exclusive 2 nil t nil)
                                         (:some-of (1 3) t nil t)
                                         (:nonexclusive (1 3) t nil t) (:some-of () nil nil nil))
        for pane = (make-instance 'list-pane :mode mode :value value
                                             :items '("a" "bb" "ccc") :value-key #'length)
        do (is (equal selected
                      (mapcar (lambda (item) (silica:list-pane-selected-item-p pane item))
                              (list-pane-items pane))))))
