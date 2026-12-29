(in-package "CLIM-USER")

(define-application-frame small () ()
  (:pane :interactor) (:geometry :left 300 :top 250 :width 400 :height 200))

(defun follow-orders (frame)
  (loop for number from 1
        for file = (merge-pathnames (format nil "order-~D.txt" number)
                                    (uiop:ensure-directory-pathname (uiop:getenv "GUI_OUTPUT")))
        do (loop until (probe-file file) do (sleep .02))
           (sleep .05)
           (let ((order (string-trim '(#\Newline #\Space) (uiop:read-file-string file))))
             (cond ((string= order "shrink") (shrink-frame frame))
                   ((string= order "enable") (enable-frame frame))
                   ((string= order "disable") (disable-frame frame))
                   ((string= order "set " :end1 (min 4 (length order)))
                    (setf (frame-state frame) (intern (string-upcase (subseq order 4)) "KEYWORD")))
                   ((string= order "exit") (frame-exit frame) (return)))
             (gui-log:note "ORDER ~D STATE ~A ~:[HIDDEN~;SHOWN~]" number (frame-state frame)
                           (sheet-enabled-p (frame-top-level-sheet frame))))))

(let ((frame (make-application-frame 'small)))
  (clim-sys:make-process (lambda () (follow-orders frame)))
  (run-frame-top-level frame))
