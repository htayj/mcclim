(defvar *parity-frame* nil)
(defvar *parity-process* nil)
(defvar *parity-condition* nil)
(defvar *parity-work* nil)
(defvar *parity-answer* nil)

(defun parity-top-level (frame)
  (enable-frame frame)
  (loop
    (loop (when *parity-work* (return)) (sleep 1/10))
    (let ((work *parity-work*))
      (setq *parity-work* nil)
      (catch 'parity-abort
        (setq *parity-answer*
              (handler-case (list (funcall work))
                (error (condition) (princ-to-string condition))))))))

(define-application-frame parity-frame () ()
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars nil))
  (:layouts (default canvas))
  (:top-level (parity-top-level)))

(defun child-offset (record)
  (output-record-position record))

(defun visible-record-p (record)
  (declare (ignore record))
  t)

(defun parity-window () (get-frame-pane *parity-frame* 'canvas))

(defun in-frame (function)
  (setq *parity-answer* nil *parity-work* function)
  (cond ((not (wait-until #'(lambda () *parity-answer*) 8))
         (setq *parity-work* nil)
         (process:process-interrupt *parity-process*
                                    #'(lambda () (throw 'parity-abort nil)))
         (error "No answer from the frame"))
        ((consp *parity-answer*) (first *parity-answer*))
        (t (error "~A" *parity-answer*))))

(defun call-with-parity-stream (function)
  (in-frame #'(lambda ()
                (window-clear (parity-window))
                (funcall function (parity-window)))))

(defun call-with-parity-window (function) (call-with-parity-stream function))
(defun call-with-drawing-stream (function) (call-with-parity-stream function))

(defun key-event (key)
  (make-instance 'key-press-event
                 :sheet (parity-window)
                 :key-name (first key)
                 :character nil
                 :modifier-state (apply #'make-modifier-state (rest key))))

(defun edited-text (text keys)
  (in-frame
   #'(lambda ()
       (let ((window (parity-window)))
         (window-clear window)
         (stream-clear-input window)
         (flet ((put (gesture)
                  (clim-utils::queue-put (stream-input-buffer window) gesture)))
           (map nil #'put text)
           (dolist (key keys) (put (key-event key)))
           (put #\|)
           (put #\Newline))
         (nth-value 0 (accept 'string :stream window :prompt nil))))))

(setq *parity-process*
      (process:process-run-function
       "Parity frame"
       #'(lambda ()
           (with-quiet-streams
             (handler-case
                 (progn
                   (setq *parity-frame*
                         (make-application-frame 'parity-frame
                                                 :left 100 :top 80 :width 600 :height 450))
                   (run-frame-top-level *parity-frame*))
               (error (c) (setq *parity-condition* (princ-to-string c))))))))

(setq *probe-runner* #'portable-answer)

(progn
  (wait-until #'(lambda ()
                  (or *parity-condition*
                      (and *parity-frame* (eq (frame-state *parity-frame*) :enabled))))
              15)
  (sleep 1)
  (list :condition *parity-condition*
        :state (and *parity-frame* (frame-state *parity-frame*))
        :drawing (handler-case (call-with-parity-stream
                                #'(lambda (stream) (draw-point* stream 5 5) t))
                   (error (c) (princ-to-string c)))
        :editor (handler-case (edited-text "abc" '())
                  (error (c) (princ-to-string c)))))

(defun operator-arguments (name)
  (values (scl:arglist (or (find-symbol name "CLIM")
                           (find-symbol name "CLIM-SILICA")
                           (find-symbol name "CLIM-INTERNALS")))))

(defun type-key (name)
  (clos:class-prototype (clim-internals::find-presentation-type-class name)))

(defun parity-application-frame () *parity-frame*)

(defun call-in-activity-process (function)
  (let* ((done nil)
         (failure nil)
         (process (process:process-run-function
                   "Probed activity"
                   #'(lambda ()
                       (with-quiet-streams
                         (handler-case (funcall function)
                           (error (condition) (setq failure (princ-to-string condition)))))
                       (setq done t)))))
    (unless (wait-until #'(lambda () done) 12)
      (process:kill process)
      (error "The activity did not end"))
    (when failure (error "~A" failure))))
