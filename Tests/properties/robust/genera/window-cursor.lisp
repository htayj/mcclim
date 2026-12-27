(defun window-cursor (&rest options)
  (handler-case
      (let ((stream (apply #'clim:open-window-stream
                           :left 100 :top 80 :width 300 :height 200 options)))
        (flet ((look ()
                 (let ((cursor (clim:stream-text-cursor stream)))
                   (if cursor
                       (list :visibility (clim:cursor-visibility cursor)
                             :active (clim:cursor-active cursor)
                             :state (clim:cursor-state cursor)
                             :focus (clim:cursor-focus cursor))
                       :no-cursor))))
          (unwind-protect
               (let ((unexposed (look)))
                 (setf (clim:window-visibility stream) t)
                 (sleep 1)
                 (list :opened unexposed :exposed (look)
                       :reading (progn (clim:read-gesture :stream stream :timeout 1) (look))))
            (close stream))))
    (error (condition) (list :failed (type-of condition) (princ-to-string condition)))))

(list (list :default (window-cursor))
      (list :off (window-cursor :initial-cursor-visibility :off))
      (list :on (window-cursor :initial-cursor-visibility :on))
      (list :nil (window-cursor :initial-cursor-visibility nil)))
