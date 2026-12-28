(in-package "CLIM-USER")

(define-application-frame limited () ()
  (:menu-bar nil)
  (:panes (narrow :application :scroll-bars nil :display-function nil
                  :width 400 :min-width 300 :max-width 500
                  :height 200 :min-height 150 :max-height 300)
          (wide :application :scroll-bars nil :display-function nil
                :width 700 :min-width 600 :max-width 800
                :height 120 :min-height 100 :max-height 140))
  (:layouts (narrow narrow) (wide wide)))

(defun top-level-size (frame)
  (with-bounding-rectangle* (:width width :height height) (frame-top-level-sheet frame)
    (list (round width) (round height))))

(defmethod allocate-space :after ((top climi::top-level-sheet-pane) width height)
  (gui-log:note "LAYOUT ~D ~D" (round width) (round height)))

(defun follow-orders (frame)
  (loop for number from 1
        for file = (merge-pathnames (format nil "order-~D.txt" number)
                                    (uiop:ensure-directory-pathname (uiop:getenv "GUI_OUTPUT")))
        do (loop until (probe-file file) do (sleep .02))
           (sleep .05)
           (let ((order (string-trim '(#\Newline #\Space) (uiop:read-file-string file))))
             (cond ((string= order "wide") (setf (frame-current-layout frame) 'wide))
                   ((string= order "fit") (layout-frame frame))
                   ((string= order "narrow and fit")
                    (setf (climi::frame-resize-frame frame) t
                          (frame-current-layout frame) 'narrow))
                   ((string= order "exit") (frame-exit frame) (return)))
             (gui-log:note "ORDER ~D SIZE ~{~D ~D~}" number (top-level-size frame)))))

(let ((frame (make-application-frame 'limited)))
  (clim-sys:make-process (lambda () (follow-orders frame)))
  (run-frame-top-level frame))
