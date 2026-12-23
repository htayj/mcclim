(progn
  (process:process-interrupt *records-process*
                             #'(lambda () (clim:frame-exit *records-frame*)))
  (process:process-wait-with-timeout
   "Records probe frame exit" 600
   #'(lambda () (not (eq (clim:frame-state *records-frame*) :enabled))))
  (clim:frame-state *records-frame*))
