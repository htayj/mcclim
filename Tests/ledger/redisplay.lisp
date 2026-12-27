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
