(take-results)

(defun signals-p (function)
  (handler-case (progn (funcall function) nil)
    (error () t)))

(defmacro in-window ((window) &body body)
  `(call-with-parity-window #'(lambda (,window) ,@body)))

(defun top-of (window) (frame-top-level-sheet (pane-frame window)))

(probe "sheet.child"
  (in-window (window)
    (list (sheet-child window)
          (truth (eq (sheet-child (sheet-parent window)) window)))))
(probe "sheet.native-region"
  (in-window (window)
    (let ((edges (multiple-value-list (sheet-native-region* (top-of window)))))
      (list (length edges) (truth (every #'realp edges))
            (signals-p #'(lambda () (sheet-native-region* window)))))))
(probe "sheet.standard-graft"
  (in-window (window)
    (truth (typep (graft window) 'standard-graft))))
(probe "event.pointer-click-hold"
  (list (truth (subtypep 'pointer-click-hold-event 'pointer-click-event))
        (event-type (make-instance 'pointer-click-hold-event :sheet nil :x 1 :y 2))))
(probe "pointer.set-cursor"
  (in-window (window)
    (let* ((port (port window)) (pointer (port-pointer port)) (before (pointer-cursor pointer)))
      (prog1 (list (port-set-pointer-cursor port pointer :busy)
                   (truth (eq before (pointer-cursor pointer))))
        (port-set-pointer-cursor port pointer :default)))))
(take-results)
