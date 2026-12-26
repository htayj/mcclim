(defvar *dc-calls* nil)
(defvar *dc-frame* nil)

(defmacro dc-try (form)
  `(handler-case ,form
     (error (condition) (list :error (princ-to-string condition)))))

(defun dc-note (what frame stream)
  (push (list what
              :state (dc-try (frame-state frame))
              :window (dc-try (multiple-value-list
                               (bounding-rectangle-size (frame-top-level-sheet frame))))
              :pane (dc-try (multiple-value-list (bounding-rectangle-size stream)))
              :drawing (dc-try (stream-drawing-p stream))
              :recording (dc-try (stream-recording-p stream))
              :viewable (dc-try (window-visibility stream))
              :into (dc-try (class-name (class-of (stream-current-output-record stream)))))
        *dc-calls*))

(defun dc-lines (frame stream &rest options)
  (declare (ignore options))
  (dc-note :lines frame stream)
  (dotimes (i 9) (format stream "Line ~D~%" i)))

(defun dc-dialog (frame stream &rest options)
  (declare (ignore options))
  (dc-note :dialog frame stream)
  (accept 'integer :stream stream :prompt "Number" :default 1)
  (terpri stream))

(define-application-frame dc-computed () ()
  (:panes (text :application :scroll-bars nil :width :compute :height :compute
                :display-function 'dc-lines))
  (:menu-bar nil)
  (:layouts (only text)))

(define-application-frame dc-fixed () ()
  (:panes (text :application :scroll-bars nil :width 300 :height 200 :display-function 'dc-lines))
  (:menu-bar nil)
  (:layouts (only text)))

(define-application-frame dc-values () ()
  (:command-table (dc-values :inherit-from (accept-values-pane)))
  (:panes (dialog :accept-values :scroll-bars nil
                  :display-function '(accept-values-pane-displayer :displayer dc-dialog)))
  (:menu-bar nil)
  (:layouts (only dialog)))

(defun dc-run (name &rest size)
  (setq *dc-calls* nil)
  (let ((frame (apply #'make-application-frame name size)) (steps nil))
    (flet ((step-done (what)
             (push (list what
                         :window (dc-try (multiple-value-list
                                          (bounding-rectangle-size (frame-top-level-sheet frame))))
                         :calls (reverse *dc-calls*))
                   steps)
             (setq *dc-calls* nil)))
      (unwind-protect
           (progn
             (step-done :made)
             (dc-try (enable-frame frame))
             (step-done :enabled)
             (dc-try (redisplay-frame-panes frame))
             (step-done :displayed)
             (dc-try (redisplay-frame-panes frame :force-p t))
             (step-done :displayed-again)
             (cons name (reverse steps)))
        (dc-try (disable-frame frame))))))

(list (dc-try (dc-run 'dc-computed))
      (dc-try (dc-run 'dc-computed :width 500 :height 400))
      (dc-try (dc-run 'dc-fixed))
      (dc-try (dc-run 'dc-values)))
