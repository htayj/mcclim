(progn
  (process:process-interrupt *probe-process*
                             #'(lambda () (clim:frame-exit *probe-frame*)))
  (process:process-wait-with-timeout
   "Probe frame exit" 600
   #'(lambda () (not (eq (clim:frame-state *probe-frame*) :enabled))))
  (clim:frame-state *probe-frame*))
