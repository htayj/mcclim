(progn
  (process:process-kill *robust-process*)
  (clim:destroy-frame *robust-frame*)
  t)
