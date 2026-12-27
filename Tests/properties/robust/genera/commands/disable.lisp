(progn (setf (clim:command-enabled 'com-loop-note *loop-frame*) nil)
       (setq *loop-log* '())
       (clim:command-enabled 'com-loop-note *loop-frame*))
