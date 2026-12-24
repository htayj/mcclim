(progn
  (setq *dialog-log* '())
  (setq *dialog-job*
        #'(lambda () (dialog-unfilled (clim:get-frame-pane *dialog-frame* 'canvas))))
  t)
