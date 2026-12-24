(in-package "CLIM-USER")

(defvar *log* *trace-output*)

(define-application-frame scigraph-types () ()
  (:panes (interactor :interactor))
  (:layouts (default interactor))
  (:geometry :width 500 :height 300))

(defun note-result (name result)
  (format *log* "~&~A = ~S~%" name result)
  (finish-output *log*))

(define-scigraph-types-command (com-describe :name t) ()
  (loop for (name . type) in '(("GRAPH" . graph::graph)
                               ("ANNOTATION" . graph::annotation)
                               ("TITLE" . graph::string-or-none)
                               ("WINDOW" . dwim::sheet)
                               ("INVISIBLE" . dwim::invisible-object))
        do (note-result name (with-output-to-string (stream)
                               (describe-presentation-type type stream 1)))))

(define-scigraph-types-command (com-read :name t) ()
  (flet ((read-type (name string type)
           (note-result name (handler-case (accept-from-string type string)
                               (parse-error () :parse-error)
                               (error () :error)))))
    (read-type "EMPTY-TITLE" "" 'graph::string-or-none)
    (read-type "NO-TITLE" "None" 'graph::string-or-none)
    (read-type "LONG-TITLE" "Speed of light" 'graph::string-or-none)
    (read-type "EMPTY-NUMBER" "" 'graph::number-or-none)
    (read-type "NUMBER" "12" 'graph::number-or-none)))

(define-scigraph-types-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'scigraph-types))
