(progn (setf (clim:command-enabled 'com-loop-note *loop-frame*) t) (setq *loop-log* '()) (loop-send (list 'com-loop-note clim:*unsupplied-argument-marker*)))
