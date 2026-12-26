(in-package "CLIM-INTERNALS")

(defvar *edited* 0)

(sb-int:encapsulate 'input-editing-rescan-loop 'two-prompts
  (lambda (function stream &rest arguments)
    (gui-log:note "EDITOR open")
    (unwind-protect (apply function stream arguments)
      (gui-log:note "EDITOR left with ~A"
                    (coerce (remove-if-not #'characterp (stream-input-buffer stream)) 'string))
      (incf *edited*))))

(defvar *menus* 0)

(defun note-entry (menu command)
  "Log where the entry of COMMAND is on the screen."
  (labels ((visit (record)
             (when (and (presentationp record)
                        (string= command
                                 (name (presentation-translator-menu-item-translator
                                        (menu-item-value (presentation-object record))))))
               (with-bounding-rectangle* (left top right bottom) record
                 (multiple-value-bind (x y)
                     (transform-position (sheet-delta-transformation menu (graft menu))
                                         (/ (+ left right) 2) (/ (+ top bottom) 2))
                   (gui-log:note "~A in menu ~D at ~S"
                                 command (incf *menus*) (list (round x) (round y))))))
             (map-over-output-records #'visit record)))
    (visit (stream-output-history menu))))

(sb-int:encapsulate 'enable-menu 'two-prompts
  (lambda (function menu)
    (multiple-value-prog1 (funcall function menu)
      (note-entry menu "ACT-NEW-PROMPT"))))

(load (merge-pathnames "Examples/two-prompts.lisp" fork-scripts:*root*))

(loop until (= *edited* 2) do (sleep 1/10))

(let ((frame (find-application-frame (find-symbol "TWO-PROMPTS" "CLIM-DEMO.TWO-PROMPTS")
                                     :create nil :activate nil)))
  (frame-exit frame)
  (loop while (frame-process frame) do (sleep 1/10)))
