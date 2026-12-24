(interact-start-job
 '(let ((canvas (interact-pane 'canvas)))
   (clim:window-clear canvas)
   (clim:stream-set-cursor-position canvas 0 0)
   (clim:present 5 'interact-thing :stream canvas)
   (force-output canvas)
   (clim:accept 'interact-thing :stream (interact-pane 'interactor))))
