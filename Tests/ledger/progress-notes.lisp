(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.progress-notes
  :in :mcclim.ledger)

(define-application-frame progress-frame ()
  ()
  (:panes (canvas :application :scroll-bars nil :width 300 :height 100))
  (:layouts (default canvas)))

(define-application-frame documented-progress-frame ()
  ()
  (:pointer-documentation t)
  (:panes (canvas :application :scroll-bars nil :width 300 :height 100))
  (:layouts (default canvas)))

(defmacro with-progress-pane ((pane) &body body)
  (alexandria:with-gensyms (frame)
    `(with-ledger-frame (,frame 'progress-frame)
       (let ((,pane (find-pane-named ,frame 'canvas)))
         ,@body))))

(defun progress-of (&optional (note *current-progress-note*))
  (list (climi::progress-note-numerator note) (climi::progress-note-denominator note)))

(defun pane-text-and-bar (pane)
  "Returns the text of PANE and the width of the rectangle in it."
  (let ((text '())
        (bar 0))
    (labels ((walk (record)
               (typecase record
                 (climi::draw-text-output-record nil)
                 (text-displayed-output-record
                  (push (text-displayed-output-record-string record) text))
                 (climi::draw-rectangle-output-record
                  (setf bar (bounding-rectangle-width record)))
                 (t (map-over-output-records #'walk record)))))
      (finish-output pane)
      (walk (stream-output-history pane)))
    (list (apply #'concatenate 'string (reverse text)) bar)))

(test ledger.progress-notes.numbers
  "A ratio of 1 is taken apart, other numbers are kept, and phases divide the whole."
  (with-progress-pane (pane)
    (noting-progress (pane "Count" note)
      (is (equal '(0 1) (progress-of note)))
      (loop for (arguments expected) in '(((1 2) (1 2)) ((1/4) (1 4)) ((0.5) (0.5 1))
                                          ((3) (3 1)))
            do (is (null (note-progress (first arguments) (or (second arguments) 1) note)))
               (is (equal expected (progress-of note))))
      (loop for (arguments expected) in '(((1 4 2 3) (5 12)) ((1/2 1 2 3) (3/2 3))
                                          ((1 4 1 1) (1 4)))
            do (apply #'note-progress-in-phases (append arguments (list note)))
               (is (equal expected (progress-of note)))))
    (noting-progress (pane "Count")
      (loop for (arguments expected) in '(((3) (3 1)) ((1/4) (1 4)) ((1 4) (1 4)) ((1 4 2) (5 4)))
            do (apply #'note-progress-in-phases arguments)
               (is (equal expected (progress-of *current-progress-note*)))))))

(test ledger.progress-notes.values-and-nesting
  (with-progress-pane (pane)
    (is (not (boundp '*current-progress-note*)))
    (is (equal '(1 2) (multiple-value-list (noting-progress (pane "Count") (values 1 2)))))
    (noting-progress (pane "Outer")
      (noting-progress (pane "Inner")
        (is (string= "Inner" (progress-note-name *current-progress-note*))))
      (is (string= "Outer" (progress-note-name *current-progress-note*))))
    (noting-progress (pane "Other" note)
      (is (string= "Other" (progress-note-name note)))
      (is (not (boundp '*current-progress-note*))))
    (signals error (note-progress 1 2))))

(test ledger.progress-notes.loops
  "Progress is noted after each time round the loop."
  (with-progress-pane (pane)
    (let ((seen '()))
      (is (null (dolist-noting-progress (item '(a b c) "Items" pane)
                  (push (cons item (progress-of)) seen))))
      (is (equal '((a 0 1) (b 1 3) (c 2 3)) (reverse seen))))
    (let ((seen '()))
      (is (null (dotimes-noting-progress (index 3 "Items" pane)
                  (push (cons index (progress-of)) seen))))
      (is (equal '((0 0 1) (1 1 3) (2 2 3)) (reverse seen))))
    (is (null (dolist-noting-progress (item '() "Items" pane) item)))
    (is (eql 7 (dolist-noting-progress (item '(1 2) "Items" pane) (return 7))))))

(test ledger.progress-notes.display
  "The name and a bar take the place of what the stream showed, until the end."
  (with-progress-pane (pane)
    (write-string "before" pane)
    (noting-progress (pane "Count" note)
      (is (equal '("Count" 0) (pane-text-and-bar pane)))
      (note-progress 1 2 note)
      (is (equal (list "Count" (floor (bounding-rectangle-width pane) 2))
                 (pane-text-and-bar pane)))
      (setf (progress-note-name note) "Sum")
      (is (string= "Sum" (first (pane-text-and-bar pane))))
      (note-progress 5 2 note)
      (is (= (bounding-rectangle-width pane) (second (pane-text-and-bar pane)))))
    (is (equal '("" 0) (pane-text-and-bar pane)))))

(test ledger.progress-notes.without-stream
  "Without a stream the note is shown where pointer documentation is, if anywhere."
  (with-ledger-frame (frame 'documented-progress-frame)
    (let ((pane (frame-pointer-documentation-output frame)))
      (noting-progress (nil "Count")
        (is (string= "Count" (first (pane-text-and-bar pane)))))
      (is (string= "" (first (pane-text-and-bar pane))))))
  (with-ledger-frame (frame 'progress-frame)
    (declare (ignore frame))
    (is (eql 3 (noting-progress (nil "Count") (note-progress 1 2) 3)))))
