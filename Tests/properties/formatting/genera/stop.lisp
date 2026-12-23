(progn
  (process:process-interrupt *fmt-process* #'(lambda () (clim:frame-exit *fmt-frame*)))
  (process:process-wait-with-timeout
   "Probe frame exit" 600
   #'(lambda () (not (eq (clim:frame-state *fmt-frame*) :enabled))))
  (clim:frame-state *fmt-frame*))
