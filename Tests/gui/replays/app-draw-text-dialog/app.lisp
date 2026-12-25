(in-package "CLIM-USER")

(defun clim-demo.draw-text-test::com-%draw-to-stream (port dest args)
  (gui-log:note "DRAW ~S ~S ~S" port dest args)
  (frame-exit *application-frame*))

(run-frame-top-level
 (make-application-frame 'clim-demo.draw-text-test:draw-text-test))
