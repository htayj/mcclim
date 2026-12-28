(in-package "CLIM-USER")

(defclass thing () ())
(define-presentation-type thing ())
(define-presentation-method presentation-typep (object (type thing))
  (typep object 'thing))
(define-presentation-method present (object (type thing) stream view &key acceptably)
  (declare (ignore object view))
  (when acceptably
    (error "A thing has no text that can be read."))
  (write-string "a thing" stream))

(defvar *thing* (make-instance 'thing))
(defvar *failures* 0)

(define-application-frame plain-input () ()
  (:menu-bar nil)
  (:panes (interactor :interactor))
  (:layouts (default interactor))
  (:geometry :width 700 :height 400))

(defun filled-rectangles (record)
  (let ((count 0))
    (labels ((visit (record)
               (when (typep record 'climi::draw-rectangle-output-record)
                 (incf count))
               (map-over-output-records #'visit record)))
      (visit record))
    count))

(defun note-place (what object stream)
  (labels ((visit (record)
             (when (and (presentationp record) (eql object (presentation-object record)))
               (with-bounding-rectangle* (left top right bottom) record
                 (multiple-value-bind (x y)
                     (transform-position
                      (climi::sheet-delta-transformation
                       stream (frame-top-level-sheet *application-frame*))
                      (/ (+ left right) 2) (/ (+ top bottom) 2))
                   (gui-log:note "~A AT ~S" what (list (round x) (round y)))
                   (return-from note-place))))
             (map-over-output-records #'visit record)))
    (visit (stream-output-history stream))))

(define-plain-input-command (com-show :name t) ()
  (present 17 'integer)
  (terpri)
  (present *thing* 'thing)
  (terpri)
  (finish-output)
  (note-place "NUMBER" 17 *standard-output*)
  (note-place "THING" *thing* *standard-output*))

(define-plain-input-command (com-number :name t) ((number 'integer))
  (gui-log:note "NUMBER IS ~S" number))

(define-plain-input-command (com-thing :name t) ((thing 'thing))
  (gui-log:note "THE THING ~A" (eq thing *thing*)))

(define-plain-input-command (com-check :name t) ((expected 'integer))
  (let ((count (filled-rectangles (stream-output-history *standard-output*))))
    (gui-log:note "CHECKED ~D MARKS" count)
    (unless (= count expected)
      (incf *failures*)
      (gui-log:note "EXPECTED ~D" expected))))

(define-plain-input-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'plain-input))
(gui-log:leave :code (if (zerop *failures*) 0 1))
