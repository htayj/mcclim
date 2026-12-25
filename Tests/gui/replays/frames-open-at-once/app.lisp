(in-package "CLIM-USER")

(defvar *log* (sb-sys:make-fd-stream 1 :output t :buffering :full))
(defvar *failures* 0)

(defun note (control &rest arguments)
  (format *log* "~?~%" control arguments)
  (finish-output *log*))

(define-application-frame host () ()
  (:menu-bar t)
  (:pane :application)
  (:geometry :left 0 :top 0 :width 200 :height 100))

(define-host-command (com-leave :menu "Leave") ()
  (frame-exit *application-frame*))

(define-application-frame guest () ()
  (:menu-bar nil)
  (:pane :application)
  (:geometry :left 300 :top 0 :width 200 :height 100))

(defun make-icon ()
  (make-instance 'climi::image-pattern
                 :array (make-array '(16 16) :element-type '(unsigned-byte 32)
                                             :initial-element #xff336699)))

(defun open-and-close (manager icon gate)
  (loop until (car gate) do (sb-thread:thread-yield))
  (handler-case
      (progn (destroy-frame (make-application-frame 'guest :frame-manager manager
                                                           :icon icon :enable t))
             nil)
    (error (condition) (princ-to-string condition))))

(defun open-at-once (manager count)
  (let* ((icon (make-icon))
         (gate (list nil))
         (threads (loop repeat count
                        collect (sb-thread:make-thread #'open-and-close
                                                       :arguments (list manager icon gate)))))
    (setf (car gate) t)
    (dolist (thread threads)
      (let ((failure (sb-thread:join-thread thread)))
        (when failure
          (incf *failures*)
          (note "FAILED ~A" failure))))))

(define-host-command (com-open :menu "Open") ()
  (let ((manager (frame-manager *application-frame*)))
    (sb-thread:make-thread
     (lambda ()
       (loop repeat 20 do (open-at-once manager 4))
       (note "ROUNDS DONE")))))

(run-frame-top-level (make-application-frame 'host))
(note "HOST ENDED")

(sb-ext:exit :code (if (zerop *failures*) 0 1) :abort t)
