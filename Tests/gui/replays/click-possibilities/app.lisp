(in-package "CLIM-USER")

(define-application-frame click-possibilities () ()
  (:pane :interactor)
  (:geometry :left 50 :top 40 :width 600 :height 400))

(define-presentation-type paint ())

(define-presentation-method presentation-typep (object (type paint))
  (member object '(:red :red-wine :blue)))

(define-presentation-method present (object (type paint) stream (view textual-view) &key)
  (write-string (ecase object (:red "red") (:red-wine "red wine") (:blue "blue")) stream))

(define-presentation-method accept ((type paint) stream (view textual-view) &key)
  (values (completing-from-suggestions (stream)
            (suggest "red" :red)
            (suggest "red wine" :red-wine)
            (suggest "blue" :blue))))

(defun note-possibilities (pane)
  "Log where the possibilities are on the screen."
  (labels ((visit (record)
             (when (and (presentationp record)
                        (eq 'climi::possibility (presentation-type-name
                                                 (presentation-type record))))
               (with-bounding-rectangle* (left top right bottom) record
                 (multiple-value-bind (x y)
                     (transform-position (sheet-delta-transformation pane (graft pane))
                                         (/ (+ left right) 2) (/ (+ top bottom) 2))
                   (gui-log:note "SHOWN ~A at ~S" (first (presentation-object record))
                                 (list (round x) (round y))))))
             (map-over-output-records #'visit record)))
    (visit (stream-output-history pane))))

(sb-int:encapsulate 'climi::invoke-with-input-editor-typeout 'click-possibilities
  (lambda (function stream &rest arguments)
    (multiple-value-prog1 (apply function stream arguments)
      (note-possibilities (climi::encapsulating-stream-stream stream)))))

(defun note-taken (&rest values)
  (gui-log:note "TAKEN~{ ~S~}" values))

(define-click-possibilities-command (com-mix :name t) ((paint 'paint) (parts 'integer))
  (note-taken paint parts))

(define-click-possibilities-command (com-pick :name t) ((paint 'paint))
  (note-taken paint))

(define-click-possibilities-command (com-row :name t) ((paints '(sequence paint)))
  (note-taken paints))

(define-click-possibilities-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'click-possibilities))
(gui-log:note "STOPPED")
