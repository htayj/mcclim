(progn
  (process:process-interrupt *rd-process* #'(lambda () (clim:frame-exit *rd-frame*)))
  (process:process-wait-with-timeout
   "Probe frame exit" 600
   #'(lambda () (not (eq (clim:frame-state *rd-frame*) :enabled))))
  (clim:frame-state *rd-frame*))
