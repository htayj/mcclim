(in-package "GUI-DRIVER")

(defun exercise ()
  (settle)
  (enter "Describe")
  (enter "Read")
  (wait-for-log "NUMBER = 12")
  (let* ((lines (uiop:split-string (app-log) :separator '(#\Newline)))
         (missing (remove-if (lambda (line) (find line lines :test #'string=))
                             '("GRAPH = \"a graph\""
                               "ANNOTATION = \"an annotation\""
                               "TITLE = \"a string or None\""
                               "WINDOW = \"a window\""
                               "INVISIBLE = \"an invisible object\""
                               "EMPTY-TITLE = NIL"
                               "NO-TITLE = NIL"
                               "LONG-TITLE = \"Speed of light\""
                               "EMPTY-NUMBER = :PARSE-ERROR"))))
    (when missing
      (error "The log lacks~{~%  ~A~}" missing)))
  (enter "Leave"))
