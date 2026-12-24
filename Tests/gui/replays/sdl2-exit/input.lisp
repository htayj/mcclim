(in-package "GUI-DRIVER")

;;; The application never becomes idle after the first command, so this does
;;; not use ENTER, which waits for that.
(defun type-command (name)
  (run-xdotool (list "type" "--delay" "14" name))
  (run-xdotool '("key" "Return")))

(defun exercise ()
  (type-command "Query")
  (wait-for-log "SDL2-EXIT querying")
  (type-command "Quit")
  (wait-for-log "SDL2-EXIT stopped"))
