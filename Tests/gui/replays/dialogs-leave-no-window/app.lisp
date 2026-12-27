(in-package #:clim-user)

(define-application-frame asking ()
  ()
  (:menu-bar nil)
  (:panes (out :application :scroll-bars nil :width 400 :height 300))
  (:layouts (default out)))

(defvar *end* nil "What to do in the next dialog that opens.")

(defun later (frame function)
  (let ((sheet (frame-top-level-sheet frame)))
    (queue-event sheet (make-instance 'climi::lambda-event :sheet sheet :thunk function))))

(defmethod note-frame-enabled :after (manager (frame climi::standard-application-frame))
  (declare (ignore manager))
  (let ((end (shiftf *end* nil)))
    (when end
      (later frame (lambda () (funcall end frame))))))

(defun leave (dialog)
  (if (typep dialog 'climi::accept-values)
      (climi::av-macro-submit)
      (frame-exit dialog)))

(defun cancel (dialog)
  (if (typep dialog 'climi::accept-values)
      (climi::av-macro-cancel)
      (frame-exit dialog)))

(defun ask (kind frame)
  (let ((manager (frame-manager frame)) (out (find-pane-named frame 'out)))
    (ecase kind
      (:notify (notify-user frame "message"))
      (:file (frame-manager-select-file manager :frame frame :default #p"a.text"))
      (:window (accepting-values (out :own-window t)
                 (accept 'integer :stream out :default 1)))
      (:window-of-manager (accepting-values (out :own-window t :frame-manager manager)
                            (accept 'integer :stream out :default 1))))))

(defun check-kind (kind end frame)
  (let* ((graft (graft (frame-top-level-sheet frame)))
         (windows (length (sheet-children graft))))
    (dotimes (index 3)
      (setf *end* end)
      (restart-case (ask kind frame)
        (abort ())))
    (let ((frames (length (frame-manager-frames (frame-manager frame))))
          (more (- (length (sheet-children graft)) windows)))
      (gui-log:note "~:[WRONG~;RIGHT~] ~A ~A: ~D frame~:P, ~D window~:P more"
                    (and (= frames 1) (zerop more)) kind end frames more))))

(define-asking-command com-ask-all ()
  (let ((frame *application-frame*))
    (loop repeat 3000
          until (probe-file (concatenate 'string (uiop:getenv "GUI_OUTPUT") "/seen.txt"))
          do (sleep 1/100))
    (dolist (kind '(:notify :file :window :window-of-manager))
      (dolist (end '(leave cancel))
        (check-kind kind end frame)))
    (gui-log:note "DONE")
    (frame-exit frame)))

(let ((frame (make-application-frame 'asking)))
  (setf *end* (lambda (frame) (execute-frame-command frame '(com-ask-all))))
  (run-frame-top-level frame))
