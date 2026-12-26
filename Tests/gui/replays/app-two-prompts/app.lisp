(in-package "CLIM-INTERNALS")

(defvar *edited* 0)

(sb-int:encapsulate 'input-editing-rescan-loop 'two-prompts
  (lambda (function stream &rest arguments)
    (gui-log:note "EDITOR open")
    (unwind-protect (apply function stream arguments)
      (gui-log:note "EDITOR left with ~A"
                    (coerce (remove-if-not #'characterp (stream-input-buffer stream)) 'string))
      (incf *edited*))))

(load (merge-pathnames "Examples/two-prompts.lisp" fork-scripts:*root*))

(loop until (= *edited* 2) do (sleep 1/10))

(let ((frame (find-application-frame (find-symbol "TWO-PROMPTS" "CLIM-DEMO.TWO-PROMPTS")
                                     :create nil :activate nil)))
  (frame-exit frame)
  (loop while (frame-process frame) do (sleep 1/10)))
