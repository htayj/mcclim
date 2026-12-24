(in-package "CLIM-USER")

(defvar *log* *trace-output*)

(defun clim-demo.draw-text-test::com-%draw-to-stream (port dest args)
  (format *log* "~&DRAW ~S ~S ~S~%" port dest args)
  (finish-output *log*)
  (frame-exit *application-frame*))

(run-frame-top-level
 (make-application-frame 'clim-demo.draw-text-test:draw-text-test))
