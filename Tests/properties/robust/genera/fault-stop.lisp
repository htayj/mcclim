(progn
  (process:process-kill *fault-process*)
  (unless (eq (clim:frame-state *fault-frame*) :disowned)
    (clim:destroy-frame *fault-frame*))
  t)
