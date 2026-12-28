(defvar *s* nil)

(defmacro answer (name &body body)
  `(list ',name
         (handler-case (multiple-value-list (progn ,@body))
           (error (condition) (list :error (type-of condition))))))

(defun refusal (condition)
  "The reason of CONDITION as keywords, without the text of the message."
  (let ((text (substitute #\Space #\Newline (princ-to-string condition))))
    (labels ((after (mark start)
               (let ((place (search mark text :start2 start)))
                 (and place (+ place (length mark)))))
             (word (start)
               (let* ((end (position-if #'(lambda (c) (find c " >()")) text :start start))
                      (name (subseq text start end))
                      (colon (position #\: name :from-end t)))
                 (intern (string-upcase (if colon (subseq name (1+ colon)) name)) :keyword)))
             (classes (start)
               (let ((next (after "#<" start)))
                 (and next (cons (word next) (classes next))))))
      (let ((between (after "method defined between objects of type " 0))
            (applicable (after "No applicable method for " 0)))
        (cond (between
               (list :error :no-method (word (after "No " 0))
                     (word between) (word (after " and " between))))
              (applicable
               (list* :error :no-method (word applicable) (classes applicable)))
              ((search "rectilinear transformation" text) (list :error :not-rectilinear))
              ((eql 0 (search "The output record " text)) (list :error :not-in-record))
              ((search "not an ancestor of" text) (list :error :not-an-ancestor))
              (t (list :error (type-of condition))))))))

(defun edges (record)
  (multiple-value-list (clim:bounding-rectangle* record)))

(defun new-record (class &rest initargs)
  (apply #'make-instance class initargs))

(defun recorded (function)
  (clim:with-output-to-output-record (*s*)
    (funcall function)))

(defun leaf (x1 y1 x2 y2)
  (let* ((container (recorded #'(lambda () (clim:draw-rectangle* *s* x1 y1 x2 y2))))
         (child (elt (clim:output-record-children container) 0)))
    (clim:delete-output-record child container)
    child))

(defun visits (record region &rest offsets)
  (let ((count 0))
    (apply #'clim:map-over-output-records-overlapping-region
           #'(lambda (child) (declare (ignore child)) (incf count))
           record region offsets)
    count))

(defun visits-at (record x y &rest offsets)
  (let ((count 0))
    (apply #'clim:map-over-output-records-containing-position
           #'(lambda (child) (declare (ignore child)) (incf count))
           record x y offsets)
    count))

(defun with-leaf (class &rest rectangles)
  (let ((record (new-record class)))
    (dolist (rectangle rectangles record)
      (clim:add-output-record (apply #'leaf rectangle) record))))

(defun for-both (function)
  (mapcar #'(lambda (class)
              (handler-case (funcall function class)
                (error (condition) (refusal condition))))
          '(clim:standard-sequence-output-record clim:standard-tree-output-record)))

(defun leaves-below (record)
  "Class, extent and text of the displayed records below RECORD."
  (let ((leaves '()))
    (labels ((walk (record)
               (if (clim:displayed-output-record-p record)
                   (push (list (type-of record) (edges record)
                               (when (clim:text-displayed-output-record-p record)
                                 (clim:text-displayed-output-record-string record)))
                         leaves)
                   (clim:map-over-output-records #'walk record))))
      (walk record))
    (nreverse leaves)))

(setq *s* (clim:get-frame-pane *records-frame* 'canvas))

(list
 (answer region-query-with-offset
   (for-both #'(lambda (class)
                 (let ((record (with-leaf class '(0 0 10 10))))
                   (list (visits record (clim:make-rectangle* 100 0 110 10) 100 0)
                         (visits record (clim:make-rectangle* 0 0 10 10) 100 0)
                         (visits record (clim:make-rectangle* -100 0 -90 10) 100 0))))))
 (answer position-query-with-offset
   (for-both #'(lambda (class)
                 (let ((record (with-leaf class '(0 0 10 10))))
                   (list (visits-at record 105 5 100 0)
                         (visits-at record 5 5 100 0)
                         (visits-at record -95 5 100 0))))))
 (answer region-query-thin-child
   (for-both #'(lambda (class)
                 (let ((record (with-leaf class '(0 0 10 10) '(20 0 20 10) '(0 20 10 20))))
                   (list (visits record (clim:make-rectangle* 19 0 21 10))
                         (visits record (clim:make-rectangle* 0 19 10 21)))))))
 (answer clipped-inside
   (edges (recorded #'(lambda ()
                        (clim:draw-rectangle* *s* 0 0 100 100
                                              :clipping-region
                                              (clim:make-rectangle* 20 20 40 40))))))
 (answer clipped-outside-window
   (edges (recorded #'(lambda ()
                        (clim:draw-rectangle* *s* 5000 5000 5100 5100
                                              :clipping-region
                                              (clim:make-rectangle* 5020 5020 5040 5040))))))
 (answer line-caps
   (mapcar #'(lambda (cap)
               (list cap
                     (edges (recorded #'(lambda ()
                                          (clim:draw-line* *s* 100 100 130 130
                                                           :line-thickness 6
                                                           :line-cap-shape cap))))
                     (edges (recorded #'(lambda ()
                                          (clim:draw-line* *s* 100 100 140 100
                                                           :line-thickness 6
                                                           :line-cap-shape cap))))))
           '(:butt :square :round)))
 (answer unrecorded-text
   (let ((history (clim:stream-output-history *s*)))
     (clim:window-clear *s*)
     (clim:with-output-recording-options (*s* :record nil :draw t)
       (write-string "hidden" *s*)
       (clim:stream-close-text-output-record *s*))
     (list (clim:output-record-count history) (leaves-below history))))
 (answer recorded-text
   (let ((history (clim:stream-output-history *s*)))
     (clim:window-clear *s*)
     (write-string "seen" *s*)
     (clim:stream-close-text-output-record *s*)
     (list (clim:output-record-count history) (leaves-below history))))
 (answer recorded-then-unrecorded-text
   (let ((history (clim:stream-output-history *s*)))
     (clim:window-clear *s*)
     (write-string "seen" *s*)
     (clim:with-output-recording-options (*s* :record nil :draw t)
       (write-string "hidden" *s*))
     (write-string "again" *s*)
     (clim:stream-close-text-output-record *s*)
     (list (leaves-below history)
           (prog1 (multiple-value-list (clim:stream-cursor-position *s*))
             (clim:window-clear *s*)))))
 (answer delete-foreign
   (for-both #'(lambda (class)
                 (let ((record (with-leaf class '(0 0 10 10)))
                       (foreign (leaf 50 50 60 60)))
                   (clim:delete-output-record foreign record nil)
                   (edges record)))))
 (answer delete-foreign-from-empty
   (for-both #'(lambda (class)
                 (let ((record (new-record class)) (foreign (leaf 50 50 60 60)))
                   (clim:delete-output-record foreign record nil)
                   (edges record)))))
 (answer delete-foreign-with-errorp
   (for-both #'(lambda (class)
                 (let ((record (new-record class)) (foreign (leaf 50 50 60 60)))
                   (clim:delete-output-record foreign record t)
                   :no-error))))
 (answer clear-extent
   (for-both #'(lambda (class)
                 (let ((record (new-record class :x-position 7 :y-position 9)))
                   (list (edges record)
                         (progn (clim:add-output-record (leaf 50 50 60 60) record)
                                (edges record))
                         (progn (clim:clear-output-record record) (edges record)))))))
 (answer delete-last-extent
   (for-both #'(lambda (class)
                 (let ((record (new-record class :x-position 7 :y-position 9))
                       (child (leaf 50 50 60 60)))
                   (clim:add-output-record child record)
                   (clim:delete-output-record child record)
                   (edges record)))))
 (answer empty-child
   (for-both #'(lambda (class)
                 (let ((record (with-leaf class '(50 50 60 60)))
                       (empty (new-record class)))
                   (clim:add-output-record empty record)
                   (list (edges record)
                         (progn (clim:tree-recompute-extent record) (edges record)))))))
 (answer emptied-child
   (for-both #'(lambda (class)
                 (let ((record (with-leaf class '(50 50 60 60)))
                       (group (with-leaf class '(100 100 110 110))))
                   (clim:add-output-record group record)
                   (list (edges record)
                         (progn (clim:clear-output-record group) (edges record))
                         (progn (clim:tree-recompute-extent record) (edges record)))))))
 (answer add-child-with-parent
   (for-both #'(lambda (class)
                 (let ((child (leaf 0 0 10 10)))
                   (clim:add-output-record child (new-record class))
                   (clim:add-output-record child (new-record class))
                   :accepted)))))
