(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.redisplay
  :in :mcclim.ledger)

(defvar *incremental-redisplay* nil
  "The arguments of the last call to INCREMENTAL-REDISPLAY, when bound to a list.")

(defmethod incremental-redisplay :before
    ((stream clim-stream-pane) position erases moves draws erase-overlapping
     move-overlapping)
  (declare (ignore position))
  (when (consp *incremental-redisplay*)
    (setf (cdr *incremental-redisplay*)
          (list erases moves draws erase-overlapping move-overlapping))))

(defmacro with-updating-box ((pane record size) &body body)
  `(with-ledger-frame (frame 'stream-options-frame)
     (let* ((,pane (find-pane-named frame 'plain))
            (,size 20)
            (,record (updating-output (,pane :unique-id 'box)
                       (draw-rectangle* ,pane 0 0 ,size ,size))))
       ,@body)))

(test ledger.difference-set
  "The difference set is five values, passed on to INCREMENTAL-REDISPLAY in order."
  (with-updating-box (pane record size)
    (dolist (check-overlapping '(t nil))
      (let ((*incremental-redisplay* (list nil)))
        (incf size 10)
        (redisplay record pane :check-overlapping check-overlapping)
        (destructuring-bind (erases moves draws erase-overlapping move-overlapping)
            (rest *incremental-redisplay*)
          (is (null moves))
          (is (null move-overlapping))
          (is (= 1 (length draws)))
          (is (null (if check-overlapping erases erase-overlapping)))
          (destructuring-bind ((erased old-box))
              (if check-overlapping erase-overlapping erases)
            (is (output-record-p erased))
            (is (= (- size 10) (bounding-rectangle-width old-box)))))))
    (is (= 5 (length (multiple-value-list
                      (compute-difference-set record t 0 0 0 0)))))))

(test ledger.propagate-output-record-changes
  "The first value is the mode for the parent; the difference set follows it."
  (let ((parent (make-instance 'standard-sequence-output-record))
        (child (make-instance 'standard-sequence-output-record)))
    (add-output-record child parent)
    (is (equal '(:change (1) (2) (3) (4) (5))
               (multiple-value-list
                (propagate-output-record-changes parent child :none nil nil
                                                 '(1) '(2) '(3) '(4) '(5)))))))

(defun record-extent (record)
  (multiple-value-list (bounding-rectangle* record)))

(test ledger.propagate-output-record-changes.extent
  "The extent of a parent that was not told follows a child that is new, moved, changed or gone."
  (with-ledger-frame (frame 'ledger-command-frame)
    (let* ((pane (frame-standard-output frame))
           (parent (with-new-output-record (pane)
                     (draw-rectangle* pane 10 10 20 20)))
           (child (with-output-to-output-record (pane)
                    (draw-rectangle* pane 40 40 60 50))))
      (flet ((check (mode expected change)
               (let ((old (climi::copy-bounding-rectangle child))
                     (extent (record-extent parent)))
                 (funcall change)
                 (setf (climi::rectangle-edges* parent) (values-list extent))
                 (is (equal extent (record-extent parent)))
                 (is (eq :change (propagate-output-record-changes parent child mode nil old)))
                 (is (equalp expected (record-extent parent))
                     "~S: ~S" mode (record-extent parent)))))
        (check :add '(10 10 60 50) (lambda () (add-output-record child parent)))
        (check :move '(5 10 25 30)
               (lambda () (setf (output-record-position child) (values 5 20))))
        (check :change '(5 10 90 90)
               (lambda ()
                 (add-output-record (with-output-to-output-record (pane)
                                      (draw-rectangle* pane 80 80 90 90))
                                    child)))
        (check :delete '(10 10 20 20) (lambda () (delete-output-record child parent)))))))

(test ledger.extent-of-bevel-joints
  "The extent of an outline with cut off corners reaches just to its corners."
  (with-ledger-frame (frame 'ledger-command-frame)
    (let ((pane (frame-standard-output frame))
          (off (/ 5 (sqrt 2))))
      (flet ((check (expected points closed)
               (dolist (joint '(:bevel :none))
                 (let ((extent (record-extent
                                (with-output-to-output-record (pane)
                                  (draw-polygon* pane points
                                                 :closed closed :filled nil :line-thickness 10
                                                 :line-joint-shape joint
                                                 :line-cap-shape :butt)))))
                   (is (every (lambda (a b) (< (abs (- a b)) 1/100)) expected extent)
                       "~S ~S: ~S, not ~S" joint points extent expected)))))
        (check '(45 45 105 85) '(50 50 100 50 100 80 50 80) t)
        (check (list (- 50 off) (- 50 off) (+ 150 off) (+ 150 off))
               '(100 50 150 100 100 150 50 100) t)
        (check (list 45 45 (+ 100 (sqrt 5)) 105) '(50 50 100 75 50 100) nil)))))

(test ledger.part-of-a-pixmap
  "A part that is recorded fills in the rest of the pixmap, and must lie in it."
  (with-ledger-frame (frame 'ledger-command-frame)
    (let* ((pane (frame-standard-output frame))
           (pixmap (allocate-pixmap pane 40 30)))
      (flet ((extent (&rest part)
               (record-extent (with-output-to-output-record (pane)
                                (apply #'climi::draw-pixmap* pane pixmap 100 200 part)))))
        (is (equalp '(100 200 140 230) (extent)))
        (is (equalp '(100 200 115 230) (extent :from-x 25)))
        (is (equalp '(100 200 140 220) (extent :from-y 10)))
        (is (equalp '(100 200 110 205) (extent :from-x 30 :from-y 25 :copy-ws 10 :copy-hs 5)))
        (signals error (extent :from-x 31 :copy-ws 10))
        (signals error (extent :from-y 26 :copy-hs 5))
        (signals error (extent :from-x 40)))
      (deallocate-pixmap pixmap))))

(test ledger.note-output-record-child-changed
  "The sets are positional, and reach INCREMENTAL-REDISPLAY unchanged."
  (with-updating-box (pane record size)
    (let ((*incremental-redisplay* (list nil))
          (draws (list (list record (bounding-rectangle record)))))
      (note-output-record-child-changed nil record :change nil nil pane
                                        nil nil draws nil nil)
      (is (equal (list nil nil draws nil nil) (rest *incremental-redisplay*))))))

(test ledger.augment-draw-set
  "Displayed records under an erased area are added to the draws, once."
  (with-ledger-frame (frame 'stream-options-frame)
    (let* ((pane (find-pane-named frame 'plain))
           (record (with-new-output-record (pane)
                     (draw-rectangle* pane 0 0 10 10)
                     (draw-rectangle* pane 100 100 110 110)))
           (erases (list (list pane (make-rectangle* 5 5 20 20)))))
      (multiple-value-bind (new-erases moves draws erase-overlapping move-overlapping)
          (augment-draw-set record erases '(m) '() '(e) '(o))
        (is (equal (list erases '(m) '(e) '(o))
                   (list new-erases moves erase-overlapping move-overlapping)))
        (is (= 1 (length draws)))
        (is (= 10 (bounding-rectangle-max-x (first (first draws)))))
        (is (equal draws
                   (nth-value 2 (augment-draw-set record erases '() draws '() '()
                                                  0 0 0 0))))))))

(test ledger.redisplay-output-record.position
  "X and Y say where the output starts, relative to the parent record."
  (with-ledger-frame (frame 'stream-options-frame)
    (let* ((pane (find-pane-named frame 'plain))
           (word "one")
           (record (updating-output (pane :unique-id 'word)
                     (write-string word pane))))
      (flet ((start ()
               (multiple-value-list (output-record-start-cursor-position record)))
             (parent ()
               (multiple-value-list
                (output-record-position (output-record-parent record)))))
        (let ((before (start)))
          (redisplay-output-record record pane)
          (is (equal before (start))))
        (let ((parent (parent)))
          (redisplay-output-record record pane t 30 40)
          (is (equal (mapcar #'+ parent '(30 40)) (start))))
        (redisplay-output-record record pane t 1 2 50 60)
        (is (equal '(51 62) (start)))))))

(test ledger.redisplay-moved-drawings
  "Moving a group marks its cached row without saving a rectangle for every leaf."
  (with-ledger-frame (frame 'stream-options-frame)
    (let* ((pane (find-pane-named frame 'plain))
           (climi::*current-updating-output* (make-instance 'standard-updating-output-record))
           (row (make-instance 'standard-updating-output-record
                               :parent-updating-output climi::*current-updating-output*))
           (group (with-output-to-output-record (pane)
                    (dotimes (x 20) (draw-rectangle* pane x 0 (1+ x) 10))))
           (boxes 0))
      (add-output-record group row)
      (is (eq :select (climi::output-record-dirty row)))
      (sb-int:encapsulate 'make-bounding-rectangle 'move
        (lambda (function x1 y1 x2 y2)
          (incf boxes)
          (funcall function x1 y1 x2 y2)))
      (unwind-protect
           (climi::with-stream-redisplaying (pane)
             (climi::move-output-record group 3 4))
        (sb-int:unencapsulate 'make-bounding-rectangle 'move))
      (is (eq :modify (climi::output-record-dirty row)))
      (is (zerop boxes) "Made ~D rectangles moving 20 drawings" boxes))))

(test ledger.decache-child-output-record
  "The child leaves the cache only when the old elements are asked for."
  (with-updating-box (pane record size)
    (flet ((find-box ()
             (find-child-output-record pane nil 'updating-output-record
                                       :unique-id 'box :unique-id-test #'eql)))
      (is (eq record (find-box)))
      (is (null (decache-child-output-record pane record nil)))
      (is (eq record (find-box)))
      (is (null (decache-child-output-record pane record t)))
      (is (null (find-box))))))

(defvar *before-gadget* nil "What is on the line before the gadget: a text and a text style.")
(defvar *gadget-runs* 0)

(defun write-gadget-body (stream content)
  "Show a gadget in a body that is kept, as CONTENT says."
  (destructuring-bind (text text-style) *before-gadget*
    (with-text-style (stream text-style)
      (write-string text stream)))
  (updating-output (stream :unique-id :gadget :cache-value content)
    (incf *gadget-runs*)
    (when (eq content :break-before)
      (terpri stream))
    (flet ((show ()
             (with-output-as-gadget (stream)
               (make-pane 'push-button :label "Gadget"))))
      (if (eq content :border)
          (surrounding-output-with-border (stream) (show))
          (show)))
    (case content
      (:break-behind (terpri stream))
      (:text-behind (write-string "behind" stream))))
  (write-string "end" stream))

(defun gadget-body-places (record)
  "The places of the gadgets and texts below RECORD."
  (let ((places '()))
    (labels ((visit (record)
               (typecase record
                 ((or climi::gadget-output-record climi::draw-text-output-record)
                  (with-bounding-rectangle* (left top nil nil) record
                    (push (list (type-of record) (round left) (round top)) places)))
                 (t (map-over-output-records #'visit record)))))
      (visit record))
    (sort places #'string< :key #'prin1-to-string)))

(defun gadget-sheet-places (pane)
  (loop for gadget in (sheet-children pane)
        collect (mapcar #'round
                        (multiple-value-list
                         (transform-position (sheet-transformation gadget) 0 0)))))

(defun gadget-body-shown (content before after table-p)
  "The places after a redisplay from BEFORE to AFTER, those of a new display, and how often the
body ran in the redisplay."
  (flet ((show (stream)
           (if table-p
               (formatting-table (stream)
                 (formatting-row (stream)
                   (formatting-cell (stream) (write-string "Beside" stream))
                   (formatting-cell (stream) (write-gadget-body stream content))))
               (write-gadget-body stream content))))
    (with-ledger-frame (frame 'stream-options-frame)
      (let* ((pane (find-pane-named frame 'plain))
             (*before-gadget* before)
             (record (updating-output (pane :unique-id 'all) (show pane)))
             (*before-gadget* after)
             (*gadget-runs* 0))
        (redisplay record pane)
        (finish-output pane)
        (handle-queued-events pane)
        (let ((places (list* (gadget-sheet-places pane) (gadget-body-places record)))
              (runs *gadget-runs*))
          (window-clear pane)
          (let ((new (gadget-body-places (updating-output (pane :unique-id 'new) (show pane)))))
            (finish-output pane)
            (list places (list* (gadget-sheet-places pane) new) runs)))))))

(test ledger.redisplay.kept-gadget
  "A gadget in a body that is kept is not made again when the text before it changes, in a table and
outside. What is shown is always that of a new display."
  (let* ((plain (make-text-style :sans-serif :roman 12))
         (large (make-text-style :sans-serif :roman 24))
         (one (list "a" plain)))
    (loop for (what after) in `((:nothing ,one) (:column ("a longer text" ,plain))
                                (:line ("a" ,large)))
          do (dolist (table-p '(nil t))
               (dolist (content '(:gadget :border :break-before :break-behind :text-behind))
                 (destructuring-bind (places new-places runs)
                     (gadget-body-shown content one after table-p)
                   (is (equal new-places places) "~S ~S ~:[~;in a table~]: ~S is not ~S"
                       what content table-p places new-places)
                   (when (eq content :gadget)
                     (is (= 0 runs) "~S ~S ~:[~;in a table~]" what content table-p))
                   (when (and (eq content :border) (not (eq what :line)))
                     (is (= 0 runs) "~S ~S ~:[~;in a table~]" what content table-p))))))))
