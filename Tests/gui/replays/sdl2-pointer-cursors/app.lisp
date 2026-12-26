(in-package "CLIM-USER")

(defun cursor-count (port)
  "The number of cursors that an SDL2 port keeps."
  (if (find-package "MCCLIM-SDL2")
      (loop for resource being each hash-value
              of (slot-value port (find-symbol "CLIM->RESOURCE" "MCCLIM-SDL2"))
            count (typep resource (find-symbol "SDL2-CURSOR" "MCCLIM-SDL2")))
      0))

(define-application-frame pointer-cursors () ()
  (:menu-bar nil)
  (:pane :application :scroll-bars nil)
  (:geometry :width 200 :height 100)
  (:top-level (change-cursors)))

(defun change-cursors (frame)
  (let ((pointer (port-pointer (port frame)))
        (stream (frame-standard-output frame)))
    (loop repeat 50
          do (setf (pointer-cursor pointer) :busy
                   (pointer-cursor pointer) :button))
    (gui-log:note "SDL2 KEEPS ~D" (cursor-count (port frame)))
    (loop until (eql (read-gesture :stream stream) #\q))))

(run-frame-top-level (make-application-frame 'pointer-cursors))
(gui-log:note "STOPPED")
