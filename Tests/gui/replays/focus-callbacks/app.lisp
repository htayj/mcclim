;;; Two windows with text fields that log their focus callbacks.

(in-package "CLIM-USER")

(defvar *armed* nil)

(defun note-focus (gadget state)
  (let ((frame (pane-frame gadget)))
    (gui-log:note "FOCUS ~(~A ~A~) ~:[other-process~;own-process~] ~:[gone~;shown~] ~(~A~)"
                  (gadget-id gadget) state
                  (eq (clim-sys:current-process) (frame-own-process frame))
                  (sheet-grafted-p gadget) (frame-state frame)))
  (when (and *armed* (eq state :out))
    (setf *armed* nil)
    (error "injected")))

(defun return-to-command-level (condition hook)
  (declare (ignore hook))
  (gui-log:note "DEBUGGER ~A" condition)
  (let ((restart (find-if (lambda (restart)
                            (search "command level" (princ-to-string restart)))
                          (compute-restarts condition))))
    (if restart
        (invoke-restart restart)
        (sb-ext:exit :code 1 :abort t))))

(setf sb-ext:*invoke-debugger-hook* 'return-to-command-level)

(defclass process-frame ()
  ((process :accessor frame-own-process)))

(defmethod run-frame-top-level :before ((frame process-frame) &key)
  (setf (frame-own-process frame) (clim-sys:current-process))
  (enable-frame frame)
  (map-over-sheets
   (lambda (sheet)
     (when (typep sheet '(or text-field push-button))
       (multiple-value-call #'gui-log:note "PLACE ~(~A~) ~D ~D" (gadget-id sheet)
         (multiple-value-bind (x y)
             (transform-position (sheet-native-transformation sheet)
                                 (/ (bounding-rectangle-width sheet) 2)
                                 (/ (bounding-rectangle-height sheet) 2))
           (values (round x) (round y))))))
   (frame-top-level-sheet frame)))

(defun leave (gadget)
  (frame-exit (pane-frame gadget)))

(defmacro field (id &rest options)
  `(make-pane 'text-field :id ,id :focus-in-callback '(note-focus :in)
                          :focus-out-callback '(note-focus :out) ,@options))

(define-application-frame other (process-frame standard-application-frame)
  ()
  (:menu-bar nil)
  (:panes (field (field :field))
          (close push-button :id :close :label "Close" :activate-callback 'leave))
  (:layouts (default (vertically () field close)))
  (:geometry :left 700 :top 0 :width 300 :height 150))

(define-application-frame fields (process-frame standard-application-frame)
  ()
  (:menu-bar nil)
  (:panes (one (field :one))
          (two (field :two))
          (editor (make-pane 'text-editor :id :editor :nlines 4
                                          :focus-in-callback '(note-focus :in)
                                          :focus-out-callback '(note-focus :out)))
          (menu push-button :id :menu :label "Menu" :activate-callback 'open-menu)
          (set push-button :id :set :label "Set" :activate-callback 'set-elsewhere)
          (arm push-button :id :arm :label "Arm" :activate-callback 'arm)
          (tell push-button :id :tell :label "Tell" :activate-callback 'tell)
          (quit push-button :id :quit :label "Quit" :activate-callback 'leave))
  (:layouts (default (vertically () one two editor
                       (horizontally () menu set arm tell quit))))
  (:geometry :left 0 :top 0 :width 600 :height 400))

(defun open-menu (gadget)
  (gui-log:note "MENU ~A" (menu-choose '("first" "second") :associated-window gadget)))

(defun set-elsewhere (gadget)
  (let ((field (find-pane-named (pane-frame gadget) 'one)))
    (clim-sys:make-process
     (lambda ()
       (setf (climi::port-keyboard-input-focus (port field)) field)
       (gui-log:note "SET")))))

(defun arm (gadget)
  (declare (ignore gadget))
  (setf *armed* t)
  (gui-log:note "ARMED"))

(defun tell (gadget)
  (gui-log:note "TEXT~{ ~S~}"
                (loop for name in '(one two editor)
                      collect (gadget-value (find-pane-named (pane-frame gadget) name)))))

(defun note-closed-sheets (port)
  (loop for (role sheet) in `((focus ,(climi::port-focused-sheet port))
                              (pointer ,(pointer-sheet (port-pointer port))))
        when (and sheet (not (sheet-grafted-p sheet)))
          do (gui-log:note "HELD ~(~A~) ~A" role sheet)))

(defvar *other* (make-application-frame 'other :pretty-name "Other"))

(defvar *process*
  (clim-sys:make-process
   (lambda ()
     (run-frame-top-level *other*)
     (note-closed-sheets (find-port))
     (gui-log:note "CLOSED other"))))

(clim-sys:process-wait "other" (lambda () (eq (frame-state *other*) :enabled)))

(run-frame-top-level (make-application-frame 'fields :pretty-name "Fields"
                                                     :frame-manager (find-frame-manager)))
(sb-thread:join-thread *process*)
(gui-log:note "CLOSED fields")
