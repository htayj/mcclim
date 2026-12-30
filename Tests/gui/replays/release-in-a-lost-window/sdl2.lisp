(in-package "MCCLIM-SDL2")

(sb-int:encapsulate
 'note-x11-hiding-event 'destroy-first
 (lambda (function x11-event)
   (let* ((sheet (climi::frame-top-level-sheet clim-user::*hidden*))
          (mirror (and sheet (climi::sheet-direct-mirror sheet))))
     (when (and (= +x11-unmap-notify+ (cffi:mem-ref x11-event :int))
                mirror
                (not (sdl2-resource-deallocated-p mirror))
                (= (cffi:mem-ref x11-event :unsigned-long 40)
                   (cffi:pointer-address
                    (nth-value 1 (find-x11-window (sdl2-mirror-window mirror))))))
       (sdl2:push-user-event :clim-destroy-window (list mirror))))
   (funcall function x11-event)))

(defmethod handle-sdl2-event :before ((key (eql :clim-destroy-window)) event)
  (gui-log:note "DESTROY"))

(defmethod handle-sdl2-event :before ((key (eql :clim-release-buttons-in)) event)
  (gui-log:note "RELEASE"))
