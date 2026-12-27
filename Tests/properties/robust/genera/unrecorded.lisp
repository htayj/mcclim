;;; What a display function draws without recording: whether the next redisplay of an
;;; incremental pane, and of a pane that is cleared, still shows it.

(defvar *unrecorded-frame* nil)
(defvar *unrecorded-process* nil)
(defvar *unrecorded-condition* nil)
(defvar *unrecorded-job* nil)
(defvar *unrecorded-answer* nil)
(defvar *unrecorded-draw-p* nil)

(defun unrecorded-display (frame stream)
  (declare (ignore frame))
  (clim:updating-output (stream :unique-id 1 :cache-value 1)
    (clim:draw-rectangle* stream 10 10 40 40))
  (when *unrecorded-draw-p*
    (clim:with-output-recording-options (stream :record nil :draw t)
      (clim:draw-rectangle* stream 60 60 100 100))))

(defun unrecorded-top-level (frame)
  (clim:enable-frame frame)
  (loop
    (sleep 1/4)
    (let ((job *unrecorded-job*))
      (when job
        (setq *unrecorded-job* nil)
        (handler-case (setq *unrecorded-answer* (list (funcall job)))
          (error (c) (setq *unrecorded-answer* (list :error (princ-to-string c)))))))))

(clim:define-application-frame unrecorded-probe () ()
  (:menu-bar nil)
  (:panes (incremental :application :scroll-bars nil :display-time nil
                                    :incremental-redisplay t
                                    :display-function 'unrecorded-display)
          (cleared :application :scroll-bars nil :display-time nil
                                :display-function 'unrecorded-display))
  (:top-level (unrecorded-top-level))
  (:layouts (default (clim:horizontally () incremental cleared))))

(defun unrecorded-ink (stream)
  (force-output stream)
  (let ((window (clim:sheet-mirror stream)))
    (flet ((shown (x y)
             (if (eql (scl:send window :point 140 140) (scl:send window :point x y))
                 :blank
                 :ink)))
      (list :recorded (shown 25 25) :unrecorded (shown 80 80)))))

(defun unrecorded-steps (name)
  (let ((stream (clim:get-frame-pane *unrecorded-frame* name)))
    (flet ((show (draw-p &rest options)
             (setq *unrecorded-draw-p* draw-p)
             (apply #'clim:redisplay-frame-pane *unrecorded-frame* stream options)
             (unrecorded-ink stream)))
      (list name
            :drawn (show t)
            :redisplayed (show nil)
            :forced (show nil :force-p t)))))

(defun unrecorded-ask (function)
  (setq *unrecorded-answer* nil *unrecorded-job* function)
  (dotimes (i 100 :no-answer)
    (when *unrecorded-answer* (return *unrecorded-answer*))
    (sleep 1/10)))

(progn
  (setq *unrecorded-process*
        (process:process-run-function
         "Unrecorded probe frame"
         #'(lambda ()
             (handler-case
                 (progn
                   (setq *unrecorded-frame*
                         (clim:make-application-frame 'unrecorded-probe
                                                      :left 100 :top 80 :width 500 :height 300))
                   (clim:run-frame-top-level *unrecorded-frame*))
               (error (c) (setq *unrecorded-condition* (princ-to-string c)))))))
  (dotimes (i 200)
    (when (or *unrecorded-condition*
              (and *unrecorded-frame*
                   (eq (clim:frame-state *unrecorded-frame*) :enabled)))
      (return))
    (sleep 1/10))
  (sleep 1)
  (prog1 (list *unrecorded-condition*
               (unrecorded-ask #'(lambda () (unrecorded-steps 'incremental)))
               (unrecorded-ask #'(lambda () (unrecorded-steps 'cleared))))
    (process:process-kill *unrecorded-process*)
    (clim:destroy-frame *unrecorded-frame*)))
