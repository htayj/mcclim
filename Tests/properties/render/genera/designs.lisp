(defvar *s* nil)
(setq *s* (clim:get-frame-pane *render-frame* 'canvas))

(defun edges (record) (multiple-value-list (clim:bounding-rectangle* record)))

(defmacro drawn (&body body)
  `(edges (clim:with-output-to-output-record (*s*) ,@body)))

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

(defmacro try (name form)
  `(list ,name (handler-case ,form (error (c) (refusal c)))))

(defvar *record* nil)
(setq *record* (clim:with-output-to-output-record (*s*)
                 (clim:draw-rectangle* *s* 10 20 40 30)
                 (clim:draw-line* *s* 5 25 50 60)))
(defvar *move* (clim:make-translation-transformation 100 0))
(defvar *double* (clim:make-scaling-transformation 2 2))
(defvar *pattern* (clim:make-pattern (make-array '(10 10) :initial-element 0) (list clim:+red+)))

(list
 (try :record (edges *record*))
 (try :type (type-of (clim:make-design-from-output-record *record*)))
 (try :design (drawn (clim:draw-design *s* (clim:make-design-from-output-record *record*))))
 (try :design-moved-by-option
      (drawn (clim:draw-design *s* (clim:make-design-from-output-record *record*)
                               :transformation *move*)))
 (try :design-transformed
      (drawn (clim:draw-design *s* (clim:transform-region
                                    *move* (clim:make-design-from-output-record *record*)))))
 (try :design-doubled
      (drawn (clim:draw-design *s* (clim:transform-region
                                    *double* (clim:make-design-from-output-record *record*)))))
 (try :pattern (drawn (clim:draw-design *s* *pattern*)))
 (try :pattern-doubled-then-moved
      (drawn (clim:draw-design *s* (clim:transform-region *double* *pattern*)
                               :transformation *move*)))
 (try :pattern-moved-then-doubled
      (drawn (clim:draw-design *s* (clim:transform-region *move* *pattern*)
                               :transformation *double*)))
 (try :arc (drawn (clim:draw-design *s* (clim:make-elliptical-arc* 50 50 20 0 0 10))))
 (try :polyline (drawn (clim:draw-design *s* (clim:make-polyline* '(5 5 20 8 30 40)))))
 (try :over (drawn (clim:draw-design *s* (clim:compose-over
                                          (clim:compose-in clim:+red+ (clim:make-rectangle* 5 5 15 15))
                                          (clim:compose-in clim:+blue+ (clim:make-rectangle* 10 10 30 40)))))))
