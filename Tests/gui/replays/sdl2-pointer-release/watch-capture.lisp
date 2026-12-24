(in-package "MCCLIM-SDL2")

(define-sdl2-request captured-window-p ()
  (let ((captured nil))
    (map-sdl2-resources
     (lambda (id resource)
       (declare (ignore id))
       (when (and (typep resource 'sdl2-mirror)
                  (not (sdl2-resource-deallocated-p resource)))
         (alx:when-let ((window (sdl2-mirror-window resource)))
           (when (logtest (autowrap:enum-value 'sdl2-ffi:sdl-window-flags :mouse-capture)
                          (sdl2-ffi.functions:sdl-get-window-flags window))
             (setf captured t)))))
     *sdl2-port*)
    captured))

(defun watch-capture ()
  (loop with last = nil
        for captured = (and *initialized-p* (captured-window-p :synchronize t))
        do (unless (eq captured last)
             (format *trace-output* "~&MOUSE ~:[free~;captured~]~%" captured)
             (finish-output *trace-output*)
             (setf last captured))
           (sleep .02)))

(clim-sys:make-process #'watch-capture :name "Watch the capture of the mouse")
