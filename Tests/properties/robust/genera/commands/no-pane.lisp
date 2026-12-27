(progn (setq *loop-no-error-pane* t *loop-log* '()) (loop-send '(com-loop-streams)) (sleep 2) (loop-send '(com-loop-streams)))
