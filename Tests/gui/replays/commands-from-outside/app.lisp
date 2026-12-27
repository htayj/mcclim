(in-package "CLIM-USER")

(defun note (control &rest arguments)
  (gui-log:note "~?" control arguments))

(define-application-frame outside-commands () ()
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars nil :display-time nil)
          (talk :interactor :scroll-bars nil))
  (:layouts (default (vertically () (1/3 canvas) (+fill+ talk)))
            (wide (vertically () (1/4 canvas) (+fill+ talk))))
  (:geometry :left 0 :top 0 :width 600 :height 500))

(defvar *other*)

(sb-int:encapsulate 'climi::accept-partial-command-1 'note
  (lambda (function &rest arguments)
    (note "DIALOG OPEN")
    (apply function arguments)))

(define-outside-commands-command (com-number :name t) ((number 'integer))
  (note "NUMBER ~D" number)
  (warn "Warned about ~D" number))

(defun send (command)
  (execute-command-in-frame *application-frame* command))

(define-outside-commands-command (com-later :name t) ()
  "The commands arrive while the frame waits for one."
  (let ((frame *application-frame*))
    (clim-sys:make-process
     (lambda ()
       (clim-sys:process-wait "reading" (lambda () (climi::frame-reading-command-p frame)))
       (execute-command-in-frame frame `(com-number ,*unsupplied-argument-marker*))))))

(define-outside-commands-command (com-during :name t) ()
  "The commands arrive while this one asks for a string."
  (send `(com-number ,*unsupplied-argument-marker*))
  (send '(com-number 8))
  (note "ASKING")
  (note "NAME ~A" (accept 'string :stream (find-pane-named *application-frame* 'talk)
                                  :prompt "Name")))

(define-outside-commands-command (com-disabled :name t) ()
  (setf (command-enabled 'com-number *application-frame*) nil)
  (send '(com-number 9)))

(define-outside-commands-command (com-other :name t) ()
  (setf (frame-current-layout *other*) 'wide)
  (note "OTHER ~A" (frame-current-layout *other*)))

(defun pane-says-p (text)
  (let ((found nil))
    (labels ((visit (record)
               (if (typep record 'text-displayed-output-record)
                   (when (search text (text-displayed-output-record-string record))
                     (setf found t))
                   (map-over-output-records #'visit record))))
      (visit (stream-output-history (find-pane-named *application-frame* 'canvas))))
    found))

(define-outside-commands-command (com-leave :name t) ()
  (loop for number in '(5 6 8 9)
        do (note "WINDOW HAS ~D ~A" number (pane-says-p (format nil "Warned about ~D" number))))
  (frame-exit *application-frame*))

(setf *other* (make-application-frame 'outside-commands :pretty-name "Other"
                                                        :frame-manager (find-frame-manager)
                                                        :left 620 :width 300 :height 300))
(enable-frame *other*)

(run-frame-top-level (make-application-frame 'outside-commands :pretty-name "Commands"))
(destroy-frame *other*)
(destroy-frame *other*)
(note "DESTROYED")
