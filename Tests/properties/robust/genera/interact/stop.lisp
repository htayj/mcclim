(progn
  (process:process-kill *interact-process*)
  (clim:destroy-frame *interact-frame*)
  t)
