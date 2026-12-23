(defvar *typeout* (make-string-output-stream))

(defmacro with-quiet-streams (&body body)
  `(let* ((*standard-output* *typeout*)
          (*error-output* *typeout*)
          (*trace-output* *typeout*)
          (*query-io* (make-two-way-stream (make-string-input-stream "") *typeout*))
          (*debug-io* *query-io*)
          (*terminal-io* *query-io*))
     ,@body))

(progn
  (setq *error-output* *typeout*
        *trace-output* *typeout*
        *query-io* (make-two-way-stream (make-string-input-stream "") *typeout*)
        *debug-io* *query-io*
        *terminal-io* *query-io*)
  t)
