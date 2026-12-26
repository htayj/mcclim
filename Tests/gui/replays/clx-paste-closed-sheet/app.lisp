(in-package "CLIM-INTERNALS")

(defvar *errors* '())
(defvar *interruptions* '())

(defun clx-symbol (name)
  (find-symbol name "CLIM-CLX"))

(defclass probe-window (sheet-mute-repainting-mixin standard-sheet-input-mixin
                        sheet-mute-output-mixin sheet-translation-mixin
                        sheet-parent-mixin sheet-multiple-child-mixin
                        unmanaged-sheet-mixin top-level-sheet-mixin mirrored-sheet-mixin
                        basic-sheet)
  ())

(defclass probe-pane (sheet-mute-repainting-mixin standard-sheet-input-mixin
                      sheet-mute-output-mixin sheet-translation-mixin
                      sheet-parent-mixin sheet-leaf-mixin basic-sheet)
  ())

(define-application-frame clx-paste-closed-sheet () ()
  (:menu-bar nil)
  (:pane :application)
  (:geometry :left 0 :top 0 :width 300 :height 200))

(defun make-probe (graft)
  (let ((window (make-instance 'probe-window :region (make-rectangle* 0 0 50 50)))
        (pane (make-instance 'probe-pane :region (make-rectangle* 0 0 20 20))))
    (sheet-adopt-child window pane)
    (sheet-adopt-child graft window)
    (values window pane)))

(defun remove-sheet (sheet)
  (sheet-disown-child (sheet-parent sheet) sheet))

(defun interrupt (name)
  (when-let ((entry (assoc name *interruptions* :test #'equal)))
    (setf *interruptions* (remove entry *interruptions*))
    (funcall (cdr entry))))

(defun watch-port ()
  (sb-int:encapsulate 'process-next-event 'closed-sheet
    (lambda (function &rest arguments)
      (handler-case (apply function arguments)
        (error (condition) (push condition *errors*) t))))
  (dolist (name '("PROCESS-SELECTION-REQUEST" "PROCESS-SELECTION-NOTIFY"))
    (let ((name name))
      (sb-int:encapsulate (clx-symbol name) 'closed-sheet
        (lambda (function &rest arguments)
          (interrupt name)
          (apply function arguments)))))
  (sb-int:encapsulate (clx-symbol "FIND-OUTSTANDING-REQUEST") 'closed-sheet
    (lambda (function &rest arguments)
      (prog1 (apply function arguments)
        (interrupt "FOUND"))))
  (sb-int:encapsulate 'port-internalize-selection 'closed-sheet
    (lambda (function &rest arguments)
      (interrupt "INTERNALIZE")
      (apply function arguments))))

(defun wait-until (function)
  (loop repeat 300 until (funcall function) do (sleep 1/100)
        finally (return (funcall function))))

(defun report (name &rest actions)
  (sleep 1/10)
  (wait-until (lambda ()
                (loop for action in actions always (eq (selection-state action) :terminated))))
  (sleep 1/10)
  (gui-log:note "PASTE ~A: ~D errors, ~(~{~A~^ ~}~), ~A" name (length *errors*)
                (mapcar #'selection-state actions)
                (let ((event (selection-event (first actions))))
                  (if (typep event 'selection-paste-event)
                      (selection-event-value event)
                      (type-of event))))
  (dolist (condition *errors*)
    (gui-log:note "~A" (substitute #\Space #\Newline (princ-to-string condition))))
  (setf *errors* '() *interruptions* '()))

(defmacro calling (&body body)
  `(handler-case (progn ,@body)
     (error (condition) (push condition *errors*))))

(defun check-pastes (graft)
  (watch-port)
  (let ((port (port graft)))
    (publish-selection (nth-value 1 (make-probe graft)) :primary "text" 'string)
    (flet ((paste (name interruption victim &optional (after #'identity))
             (multiple-value-bind (window pane) (make-probe graft)
               (let ((request (make-selection-request pane '(string)))
                     (sheet (ecase victim (:window window) (:pane pane) ((nil) nil))))
                 (when interruption
                   (push (cons interruption (lambda () (remove-sheet sheet)))
                         *interruptions*))
                 (calling
                   (port-request-selection port :primary request)
                   (when (and sheet (not interruption))
                     (remove-sheet sheet))
                   (funcall after request))
                 (report name request)))))
      (paste "undisturbed" nil nil)
      (paste "pane removed before the answer" "PROCESS-SELECTION-REQUEST" :pane)
      (paste "pane removed at the answer" "PROCESS-SELECTION-NOTIFY" :pane)
      (paste "pane removed while converting" "INTERNALIZE" :pane)
      (paste "window closed at the answer" "PROCESS-SELECTION-NOTIFY" :window)
      (paste "window closed after the request is found" "FOUND" :window)
      (paste "window closed while converting" "INTERNALIZE" :window)
      (paste "pane removed, then cancelled" nil :pane
             (lambda (request) (port-cancel-selection-request port :primary request)))
      (paste "window closed, then cancelled" nil :window
             (lambda (request) (port-cancel-selection-request port :primary request)))
      (paste "undisturbed again" nil nil))
    (dolist (victim '(:pane :window))
      (multiple-value-bind (window pane) (make-probe graft)
        (let ((publish (publish-selection pane :primary "other" 'string)))
          (calling
            (remove-sheet (if (eq victim :pane) pane window))
            (port-release-selection port :primary publish))
          (report (format nil "~(~A~) gone, then released" victim) publish))))))

(sb-thread:make-thread
 (lambda () (run-frame-top-level (make-application-frame 'clx-paste-closed-sheet))))
(sleep 1)
(let ((graft (find-graft)))
  (when (and (find-package "CLIM-CLX")
             (typep (port graft) (clx-symbol "CLX-BASIC-PORT")))
    (gui-log:note "PASTE start")
    (check-pastes graft)))
(gui-log:note "PASTE done")
(sleep 1/2)
(sb-ext:exit :code 0 :abort t)
