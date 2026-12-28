(in-package #:clim-user)

(define-application-frame busy-window () ()
  (:menu-bar nil)
  (:panes (field :text-field))
  (:layouts (default field)))

(when (string= (uiop:getenv "GUI_BACKEND") "sdl2")
  (load (merge-pathnames "check-ports.lisp" *load-truename*)))

(defvar *typed* (sb-thread:make-semaphore))

(defmethod distribute-event :after ((port climi::basic-port) (event key-release-event))
  (when (eq (keyboard-event-key-name event) :return)
    (sb-thread:signal-semaphore *typed*)))

(defun queued-input (field)
  (with-output-to-string (stream)
    (loop for event = (event-read-no-hang field) while event
          for text = (typecase event
                       (climi::window-ime-commit-event (climi::ime-text event))
                       (key-press-event (if (eq :return (keyboard-event-key-name event))
                                            #\Return
                                            (keyboard-event-character event))))
          when text do (assert (eq field (event-sheet event)))
                       (princ text stream))))

(let* ((port (find-port))
       (manager (find-frame-manager :port port)))
  (flet ((open-field (name left)
           (let ((frame (make-application-frame 'busy-window :pretty-name name :left left :top 50
                                                :width 300 :height 100 :enable t
                                                :frame-manager manager)))
             (find-pane-named frame 'field))))
    (let ((first (open-field "First busy window" 50))
          (second (open-field "Second busy window" 500)))
      (setf (port-keyboard-input-focus port) second
            (port-keyboard-input-focus port) first)
      (climb:port-force-output port)
      (gui-log:note "READY")
      (assert (sb-thread:wait-on-semaphore *typed* :timeout 90))
      (let ((a (queued-input first)) (b (queued-input second)))
        (gui-log:note "QUEUED ~S ~S" a b)
        (assert (string= "" a))
        (assert (string= (format nil "ab~C" #\Return) b)))
      (when (fboundp 'check-ports)
        (check-ports first second))))
  (destroy-port port))
