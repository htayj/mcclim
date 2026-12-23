(progn
  (process:process-interrupt *render-process*
                             #'(lambda () (clim:frame-exit *render-frame*)))
  (process:process-wait-with-timeout
   "Render probe frame exit" 600
   #'(lambda () (not (eq (clim:frame-state *render-frame*) :enabled))))
  (clim:frame-state *render-frame*))
