(defun loop-send (command)
  (let ((function (find-symbol "EXECUTE-COMMAND-IN-FRAME" "CLIM")))
    (handler-case
        (if (and function (fboundp function))
            (list :execute-command-in-frame (type-of (funcall function *loop-frame* command)))
            (list :execute-frame-command
                  (type-of (clim:execute-frame-command *loop-frame* command))))
      (error (condition) (list :failed (type-of condition) (princ-to-string condition))))))

(loop-send '(com-loop-streams))
