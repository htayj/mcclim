(defvar *rd-frame* nil)
(defvar *rd-process* nil)

(clim:define-application-frame redisplay-probe () ()
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars nil))
  (:layouts (default canvas)))

(progn
  (setq *rd-frame* nil)
  (setq *rd-process*
        (process:process-run-function
         "Redisplay probe frame"
         #'(lambda ()
             (setq *rd-frame*
                   (clim:make-application-frame 'redisplay-probe
                                                :left 60 :top 60 :width 600 :height 400))
             (clim:run-frame-top-level *rd-frame*))))
  (process:process-wait-with-timeout
   "Probe frame" 600
   #'(lambda () (and *rd-frame* (eq (clim:frame-state *rd-frame*) :enabled)))))

(defun canvas () (clim:get-frame-pane *rd-frame* 'canvas))

(defun cursor (stream)
  (multiple-value-list (clim:stream-cursor-position stream)))

(defvar *rows* '())
(defvar *trace* '())

(defun show-row (stream row)
  "ROW is (kind id value). Record the cursor before and after it."
  (destructuring-bind (kind id value) row
    (let ((before (cursor stream)) (ran nil))
      (ecase kind
        (:flow
         (clim:updating-output (stream :unique-id id :cache-value value)
           (setq ran t)
           (multiple-value-bind (x y) (clim:stream-cursor-position stream)
             (clim:draw-rectangle* stream x y (+ x 10) (+ y value))
             (clim:stream-set-cursor-position stream x (+ y value)))))
        (:still
         (clim:updating-output (stream :unique-id id :cache-value value :fixed-position t)
           (setq ran t)
           (clim:draw-rectangle* stream 200 (* 40 id) 210 (+ (* 40 id) value))))
        (:mover
         (clim:updating-output (stream :unique-id id :cache-value value :fixed-position t)
           (setq ran t)
           (clim:draw-rectangle* stream 200 (* 40 id) 210 (+ (* 40 id) value))
           (multiple-value-bind (x y) (clim:stream-cursor-position stream)
             (clim:stream-set-cursor-position stream (+ x 3) (+ y value))))))
      (push (list kind id (if ran :ran :cached) before (cursor stream)) *trace*))))

(defun run-rows (first-rows &rest later)
  "The trace of the first display and of one redisplay for each of LATER."
  (let ((stream (canvas)) (result '()))
    (clim:window-clear stream)
    (clim:stream-set-cursor-position stream 20 30)
    (setq *rows* first-rows *trace* '())
    (let ((record (clim:updating-output (stream)
                    (dolist (row *rows*) (show-row stream row)))))
      (push (reverse *trace*) result)
      (dolist (rows later)
        (setq *rows* rows *trace* '())
        (clim:redisplay record stream)
        (push (reverse *trace*) result)))
    (reverse result)))

(defmacro guarded (&body body)
  `(handler-case (progn ,@body)
     (error (condition)
       (list :error (type-of condition)
             (handler-case (princ-to-string condition) (error () nil))))))

(list :ready (clim:frame-state *rd-frame*))
