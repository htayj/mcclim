(progn
  (setq *dialog-log* '())
  (setq *dialog-job*
        #'(lambda () (dialog-ask (clim:get-frame-pane *dialog-frame* 'canvas))))
  t)
