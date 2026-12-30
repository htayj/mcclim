(cl:in-package #:clim-properties)

;;; Output records of a program, built on DISPLAYED-OUTPUT-RECORD and names of the specification
;;; alone. Whatever happens to such a record, it shows what our own rectangle shows.

(defclass own-record (displayed-output-record)
  ((x :initform 10) (y :initform 10)
   (parent :initform nil :accessor output-record-parent)))

(defmethod bounding-rectangle* ((record own-record))
  (with-slots (x y) record
    (values x y (+ x 20) (+ y 10))))

(defmethod replay-output-record ((record own-record) stream
                                 &optional region (x-offset 0) (y-offset 0))
  (declare (ignore region))
  (with-bounding-rectangle* (x1 y1 x2 y2) record
    (draw-rectangle* stream (+ x1 x-offset) (+ y1 y-offset) (+ x2 x-offset) (+ y2 y-offset)
                     :ink +red+)))

(defclass own-record-with-function (own-record) ())

(defmethod output-record-set-position ((record own-record-with-function) new-x new-y)
  (with-slots (x y) record
    (setf x new-x y new-y)))

(defclass own-record-with-setter (own-record) ())

(climi::defmethod* (setf output-record-position) (new-x new-y (record own-record-with-setter))
  (with-slots (x y) record
    (setf x new-x y new-y)
    (values x y)))

(defclass own-record-with-all (own-record-with-function) ())

(defmethod output-record-position ((record own-record-with-all))
  (with-slots (x y) record
    (values x y)))

(defmethod output-record-start-cursor-position ((record own-record-with-all))
  (values nil nil))

(defmethod output-record-end-cursor-position ((record own-record-with-all))
  (values nil nil))

(defmethod output-record-hit-detection-rectangle* ((record own-record-with-all))
  (bounding-rectangle* record))

(defmethod output-record-refined-position-test ((record own-record-with-all) x y)
  (declare (ignore x y))
  t)

(defun make-a-record (class stream)
  (if (eq class :ours)
      (let ((group (with-output-to-output-record (stream)
                     (draw-rectangle* stream 10 10 30 20 :ink +red+))))
        (let ((record (elt (output-record-children group) 0)))
          (delete-output-record record group)
          record))
      (make-instance class)))

(defun forget-the-place (record)
  "Leave RECORD without a place until it is moved, if it is one of the records above."
  (when (typep record 'own-record)
    (slot-makunbound record 'x)
    (slot-makunbound record 'y)))

(defun use-a-record (situation class stream)
  "Do with a record of CLASS on STREAM what SITUATION says."
  (let ((record (make-a-record class stream)) (runs 0))
    (flet ((put (&optional (stream stream))
             (stream-add-output-record stream record)
             (clim:replay record stream)))
      (ecase situation
        (:shown (put))
        (:placed-by-setter
         (forget-the-place record)
         (setf (output-record-position record) (values 50 40))
         (put))
        (:placed-by-function
         (forget-the-place record)
         (output-record-set-position record 50 40)
         (put))
        (:moved (put) (setf (output-record-position record) (values 50 40)))
        (:moved-by-function (put) (output-record-set-position record 50 40))
        (:in-a-group-that-moves
         (let ((group (with-new-output-record (stream) (put))))
           (setf (output-record-position group) (values 60 30))))
        (:in-a-table
         (formatting-table (stream)
           (dotimes (row 2)
             (formatting-row (stream)
               (formatting-cell (stream) (write-string "a cell" stream))
               (formatting-cell (stream)
                 (if (zerop row) (put) (write-string "b" stream)))))))
        (:in-a-border (surrounding-output-with-border (stream) (put)))
        (:in-a-graph
         (format-graph-from-roots '(1) (lambda (node stream)
                                         (if (= node 1) (put stream) (princ node stream)))
                                  (lambda (node) (when (= node 1) '(2 3)))
                                  :stream stream))
        (:highlighted (put) (highlight-output-record record stream :highlight))
        (:no-longer-highlighted
         (put)
         (highlight-output-record record stream :highlight)
         (highlight-output-record record stream :unhighlight))
        (:highlighted-and-moved
         (put)
         (highlight-output-record record stream :highlight)
         (setf (output-record-position record) (values 50 40)))
        (:presented
         (climi::highlight-output-record-tree
          (with-output-as-presentation (stream 1 'integer) (put)) stream :highlight))
        (:deleted (put) (delete-output-record record (output-record-parent record)))
        (:erased (put) (erase-output-record record stream))
        (:cleared (put) (window-clear stream))
        ((:kept :kept-and-moved)
         (redisplay (updating-output (stream)
                      (incf runs)
                      (when (eq situation :kept-and-moved)
                        (dotimes (index runs) (terpri stream)))
                      (updating-output (stream :unique-id 1 :cache-value 1) (put))
                      (format stream "run ~D" runs))
                    stream))
        (:made-again
         (redisplay (updating-output (stream)
                      (setf record (make-a-record class stream))
                      (when (plusp runs)
                        (output-record-set-position record 40 30))
                      (incf runs)
                      (put))
                    stream))))
    record))

(defun what-a-record-shows (situation class)
  "The picture after SITUATION, the extent of the output, and what is found where the record is."
  (climi::with-port (port :raster :width 1 :height 1)
    (let ((stream (make-redisplay-stream port '(200 120))))
      (unwind-protect
           (let* ((record (use-a-record situation class stream))
                  (history (stream-output-history stream))
                  (picture (redisplay-image stream))
                  (found 0))
             (dispatch-repaint stream +everywhere+)
             (unless (member situation '(:moved :moved-by-function :in-a-group-that-moves
                                         :deleted :highlighted-and-moved))
               (holds (images-equal picture (redisplay-image stream)) "a repaint shows another picture"))
             (with-bounding-rectangle* (x1 y1) record
               (labels ((look (parent)
                          (map-over-output-records-containing-position
                           (lambda (child) (incf found) (look child))
                           parent (+ x1 3) (+ y1 3))))
                 (look history))
               (list (redisplay-image stream)
                     (multiple-value-list (bounding-rectangle* history))
                     (multiple-value-list (output-record-position record))
                     found)))
        (destroy-redisplay-stream stream)))))

(defproperty redisplay.a-record-of-a-program-shows-what-ours-shows
    ((situation (gen-member :shown :placed-by-setter :placed-by-function :moved :moved-by-function :in-a-group-that-moves :in-a-table
                            :in-a-border :in-a-graph :highlighted :no-longer-highlighted
                            :highlighted-and-moved :presented :deleted :erased :cleared :kept
                            :kept-and-moved :made-again))
     (class (gen-member 'own-record-with-function 'own-record-with-setter 'own-record-with-all)))
    (:suite :mcclim.properties.redisplay)
  (classify situation)
  (destructuring-bind (picture extent position found) (what-a-record-shows situation class)
    (destructuring-bind (our-picture our-extent our-position our-found)
        (what-a-record-shows situation :ours)
      (holds (zerop (image-diff-count our-picture picture)))
      (holds (every #'= our-extent extent) "~S and not ~S" extent our-extent)
      (holds (every #'= our-position position) "~S and not ~S" position our-position)
      (holds (= our-found found) "~D records found and not ~D" found our-found))))

(macrolet ((pin-all (&rest situations)
             `(progn
                ,@(loop for situation in situations
                        append (loop for class in '(own-record-with-function
                                                    own-record-with-setter own-record-with-all)
                                     collect `(define-regression
                                                  ,(intern (format nil "~A.~A.~A" '#:redisplay.a-record-of-a-program-shows-what-ours-shows
                                                                   situation class))
                                                  redisplay.a-record-of-a-program-shows-what-ours-shows
                                                ,situation ,class))))))
  (pin-all :shown :placed-by-setter :placed-by-function :moved :moved-by-function :in-a-group-that-moves :in-a-table :in-a-border
           :in-a-graph :highlighted :no-longer-highlighted :highlighted-and-moved :presented
           :deleted :erased :cleared :kept :kept-and-moved :made-again))

;;; A record with children, made from OUTPUT-RECORD and the functions of the specification.

(defclass own-group (output-record)
  ((parent :initform nil :initarg :parent :accessor output-record-parent)
   (children :initform '() :accessor own-group-children)
   (edges :accessor own-group-edges)))

(defmethod initialize-instance :after ((group own-group) &key (x-position 0) (y-position 0))
  (setf (own-group-edges group) (list x-position y-position x-position y-position)))

(defmethod bounding-rectangle* ((group own-group))
  (values-list (own-group-edges group)))

(defmethod output-record-position ((group own-group))
  (values (first (own-group-edges group)) (second (own-group-edges group))))

(climi::defmethod* (setf output-record-position) (new-x new-y (group own-group))
  (destructuring-bind (x1 y1 x2 y2) (own-group-edges group)
    (let ((dx (- new-x x1)) (dy (- new-y y1)))
      (dolist (child (own-group-children group))
        (multiple-value-bind (x y) (output-record-position child)
          (setf (output-record-position child) (values (+ x dx) (+ y dy)))))
      (setf (own-group-edges group) (list new-x new-y (+ x2 dx) (+ y2 dy)))
      (values new-x new-y))))

(defmethod output-record-children ((group own-group))
  (reverse (own-group-children group)))

(defmethod output-record-count ((group own-group))
  (length (own-group-children group)))

(defun fit-own-group (group)
  (let ((old (own-group-edges group))
        (children (remove-if (lambda (child)
                               (with-bounding-rectangle* (x1 y1 x2 y2) child
                                 (and (= x1 x2) (= y1 y2))))
                             (own-group-children group))))
    (setf (own-group-edges group)
          (if children
              (list (reduce #'min children :key #'bounding-rectangle-min-x)
                    (reduce #'min children :key #'bounding-rectangle-min-y)
                    (reduce #'max children :key #'bounding-rectangle-max-x)
                    (reduce #'max children :key #'bounding-rectangle-max-y))
              (list 0 0 0 0)))
    (when (output-record-parent group)
      (apply #'recompute-extent-for-changed-child (output-record-parent group) group old))))

(defmethod recompute-extent-for-new-child ((group own-group) child)
  (declare (ignore child))
  (fit-own-group group))

(defmethod recompute-extent-for-changed-child ((group own-group) child x1 y1 x2 y2)
  (declare (ignore child x1 y1 x2 y2))
  (fit-own-group group))

(defmethod tree-recompute-extent ((group own-group))
  (fit-own-group group))

(defmethod add-output-record (child (group own-group))
  (push child (own-group-children group))
  (setf (output-record-parent child) group)
  (recompute-extent-for-new-child group child))

(defmethod delete-output-record (child (group own-group) &optional (errorp t))
  (declare (ignore errorp))
  (setf (own-group-children group) (remove child (own-group-children group))
        (output-record-parent child) nil)
  (fit-own-group group))

(defmethod clear-output-record ((group own-group))
  (dolist (child (own-group-children group))
    (setf (output-record-parent child) nil))
  (setf (own-group-children group) '())
  (fit-own-group group))

(defmethod map-over-output-records-containing-position
    (function (group own-group) x y &optional (x-offset 0) (y-offset 0) &rest arguments)
  (declare (ignore x-offset y-offset))
  (dolist (child (own-group-children group))
    (with-bounding-rectangle* (x1 y1 x2 y2) child
      (when (and (<= x1 x x2) (<= y1 y y2))
        (apply function child arguments)))))

(defmethod map-over-output-records-overlapping-region
    (function (group own-group) region &optional (x-offset 0) (y-offset 0) &rest arguments)
  (declare (ignore x-offset y-offset))
  (dolist (child (output-record-children group))
    (when (region-intersects-region-p region child)
      (apply function child arguments))))

(defmethod replay-output-record ((group own-group) stream
                                 &optional (region +everywhere+) (x-offset 0) (y-offset 0))
  (map-over-output-records-overlapping-region
   (lambda (child) (replay-output-record child stream region x-offset y-offset))
   group region))

(defun use-a-group (situation class stream)
  "Do with a group of CLASS on STREAM what SITUATION says."
  (let ((runs 0))
    (labels ((shape (stream)
               (draw-rectangle* stream 10 10 30 20 :ink +red+))
             (group (&optional (stream stream))
               (with-new-output-record (stream class) (shape stream)))
             (child (group)
               (elt (output-record-children group) 0))
             (table ()
               (formatting-table (stream)
                 (formatting-row (stream)
                   (formatting-cell (stream) (write-string "a" stream))
                   (formatting-cell (stream) (group)))))
             (keep (function &optional (lines (constantly 1)))
               (redisplay (updating-output (stream)
                            (incf runs)
                            (dotimes (index (funcall lines)) (terpri stream))
                            (funcall function))
                          stream))
             (inner (function)
               (updating-output (stream :unique-id 1 :cache-value 1) (funcall function stream))))
      (ecase situation
        (:shown (group))
        (:text (with-new-output-record (stream class) (format stream "some text~%more")))
        (:moved (setf (output-record-position (group)) (values 50 40)))
        (:moved-by-function (output-record-set-position (group) 50 40))
        (:child-moved (setf (output-record-position (child (group))) (values 70 60)))
        (:in-a-group-that-moves
         (setf (output-record-position (with-new-output-record (stream) (group) (shape stream)))
               (values 60 30)))
        (:in-its-kind-that-moves
         (setf (output-record-position (with-new-output-record (stream class) (group)))
               (values 60 30)))
        (:in-a-table (table))
        (:around-a-table (with-new-output-record (stream class) (table)))
        (:in-a-border (surrounding-output-with-border (stream) (group)))
        (:in-a-graph
         (format-graph-from-roots '(1) (lambda (node stream)
                                         (if (= node 1) (group stream) (princ node stream)))
                                  (lambda (node) (when (= node 1) '(2 3)))
                                  :stream stream))
        (:highlighted (highlight-output-record (group) stream :highlight))
        (:presented
         (climi::highlight-output-record-tree
          (with-output-as-presentation (stream 1 'integer) (group)) stream :highlight))
        (:around-a-presentation
         (with-new-output-record (stream class)
           (with-output-as-presentation (stream 1 'integer) (shape stream))))
        (:deleted (let ((group (group))) (delete-output-record group (output-record-parent group))))
        (:child-deleted (let ((group (group))) (delete-output-record (child group) group)))
        (:erased (erase-output-record (group) stream))
        (:cleared (group) (window-clear stream))
        (:emptied (clear-output-record (group)))
        (:kept (keep (lambda () (inner #'group) (princ runs stream))))
        (:kept-and-moved (keep (lambda () (inner #'group)) (lambda () runs)))
        (:around-a-kept-body
         (keep (lambda ()
                 (with-new-output-record (stream class) (inner #'shape) (princ runs stream)))
               (lambda () runs)))))))

(defun what-a-group-shows (situation class)
  "The picture after SITUATION, the extent of the output, and the drawings found at each point of
a grid."
  (climi::with-port (port :raster :width 1 :height 1)
    (let ((stream (make-redisplay-stream port '(200 120))))
      (unwind-protect
           (let ((found '()))
             (use-a-group situation class stream)
             (finish-output stream)
             (climi::stream-close-text-output-record stream)
             (dispatch-repaint stream +everywhere+)
             (loop for x from 5 below 200 by 10
                   do (loop for y from 5 below 120 by 5
                            do (let ((count 0))
                                 (labels ((look (parent)
                                            (map-over-output-records-containing-position
                                             (lambda (child)
                                               (if (typep child 'displayed-output-record)
                                                   (incf count)
                                                   (look child)))
                                             parent x y)))
                                   (look (stream-output-history stream)))
                                 (push count found))))
             (list (redisplay-image stream)
                   (multiple-value-list (bounding-rectangle* (stream-output-history stream)))
                   found))
        (destroy-redisplay-stream stream)))))

(defproperty redisplay.a-group-of-a-program-shows-what-ours-shows
    ((situation (gen-member :shown :text :moved :moved-by-function :child-moved
                            :in-a-group-that-moves :in-its-kind-that-moves :in-a-table
                            :around-a-table :in-a-border :in-a-graph :highlighted :presented
                            :around-a-presentation :deleted :child-deleted :erased :cleared
                            :emptied :kept :kept-and-moved :around-a-kept-body)))
    (:suite :mcclim.properties.redisplay)
  (classify situation)
  (destructuring-bind (picture extent found) (what-a-group-shows situation 'own-group)
    (destructuring-bind (our-picture our-extent our-found)
        (what-a-group-shows situation 'standard-sequence-output-record)
      (holds (every #'= our-extent extent) "~S and not ~S" extent our-extent)
      (holds (zerop (image-diff-count our-picture picture)))
      (holds (equal our-found found)))))

(macrolet ((pin-all (&rest situations)
             `(progn
                ,@(loop with law = 'redisplay.a-group-of-a-program-shows-what-ours-shows
                        for situation in situations
                        collect `(define-regression ,(intern (format nil "~A.~A" law situation))
                                     ,law ,situation)))))
  (pin-all :shown :text :moved :moved-by-function :child-moved :in-a-group-that-moves
           :in-its-kind-that-moves :in-a-table :around-a-table :in-a-border :in-a-graph
           :highlighted :presented :around-a-presentation :deleted :child-deleted :erased :cleared
           :emptied :kept :kept-and-moved :around-a-kept-body))
