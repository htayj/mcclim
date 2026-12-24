(progn
  (process:process-kill *dialog-process*)
  (clim:destroy-frame *dialog-frame*)
  t)
