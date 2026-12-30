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
