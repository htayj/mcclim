(in-package "CLIM-USER")

(defvar *armed* nil)

(defun note (control &rest arguments)
  (gui-log:note "~?" control arguments))

(defun fault-point (site)
  (when (eq site *armed*)
    (setf *armed* nil)
    (error "injected at ~(~A~)" site)))

(defun take-restart (condition hook)
  (declare (ignore hook))
  (note "DEBUGGER ~A" condition)
  (unless (search "injected" (princ-to-string condition))
    (note "~A" (with-output-to-string (stream)
                 (sb-debug:print-backtrace :stream stream :count 40
                                           :print-frame-source nil))))
  (let ((restart (find-if (lambda (restart)
                            (or (eq (restart-name restart) 'climi::skip-redisplay)
                                (string= (princ-to-string restart)
                                         "Return to application command loop.")))
                          (compute-restarts condition))))
    (cond (restart (invoke-restart restart))
          (t (note "NO RESTART")
             (sb-ext:exit :code 1 :abort t)))))

(setf sb-ext:*invoke-debugger-hook* 'take-restart)

(defun note-place (name pane)
  (multiple-value-bind (x y)
      (transform-position (sheet-native-transformation pane)
                          (/ (bounding-rectangle-width pane) 2)
                          (/ (bounding-rectangle-height pane) 2))
    (note "PLACE ~A ~D ~D" name (round x) (round y))))

(define-application-frame bystander ()
  ((presses :initform 0 :accessor presses))
  (:menu-bar nil)
  (:panes (button :push-button :label "Press"
                               :activate-callback
                               (lambda (gadget)
                                 (note "BYSTANDER ~D"
                                       (incf (presses (gadget-client gadget)))))))
  (:layouts (default button))
  (:geometry :left 700 :top 0 :width 200 :height 100))

(define-bystander-command com-bystander-leave ()
  (frame-exit *application-frame*))

(define-application-frame victim ()
  ((answers :initform 0 :accessor answers)
   (clears :initform 0 :accessor clears))
  (:menu-bar nil)
  (:panes (display :application :display-function 'display-answers
                                :display-time :command-loop :scroll-bars nil)
          (button :push-button :label "Fail"
                               :activate-callback (lambda (gadget)
                                                    (declare (ignore gadget))
                                                    (fault-point :callback)))
          (interactor :interactor))
  (:layouts (default (vertically () (1/3 display) button (+fill+ interactor))))
  (:geometry :left 0 :top 0 :width 600 :height 400))

(defun display-answers (frame stream)
  (format stream "Answers: ~D" (answers frame))
  (fault-point :display))

(define-victim-command (com-answer :name "Answer") ()
  (note "ANSWER ~D" (incf (answers *application-frame*))))

(define-victim-command (com-fail :name "Fail")
    ((site '(member :display :command :callback :track :menu :dialog)))
  (setf *armed* site)
  (let ((stream (find-pane-named *application-frame* 'display)))
    (case site
      (:command (fault-point :command))
      (:track (tracking-pointer (stream :multiple-window t)
                (:pointer-motion () (fault-point :track))))
      (:menu (menu-choose '(1 2) :printer (lambda (item stream)
                                            (format stream "~D" item)
                                            (when (= item 2) (fault-point :menu)))))
      (:dialog (accepting-values (*query-io* :own-window t)
                 (accept 'integer :stream *query-io* :prompt "Number" :default 1)
                 (fault-point :dialog)))))
  (note "ARMED ~(~A~)" site))

(defvar *bystander*)

(define-victim-command (com-report :name "Report") ()
  (note "THREADS ~D" (length (clim-sys:all-processes)))
  (note "GRAB ~A" (climi::port-grabbed-sheet (port *application-frame*))))

(define-victim-command (com-clear :name "Clear") ()
  (window-clear (find-pane-named *application-frame* 'interactor))
  (note "CLEARED ~D" (incf (clears *application-frame*))))

(define-victim-command (com-leave :name "Leave") ()
  (execute-frame-command *bystander* '(com-bystander-leave))
  (frame-exit *application-frame*))

(setf *bystander* (make-application-frame 'bystander :pretty-name "Bystander"))
(defvar *thread*
  (clim-sys:make-process (lambda () (run-frame-top-level *bystander*)) :name "bystander"))

(clim-sys:process-wait "bystander"
                       (lambda () (eq (frame-state *bystander*) :enabled)))

(defmethod run-frame-top-level :before ((frame victim) &key)
  (note-place "fail" (find-pane-named frame 'button)))

(let ((frame (make-application-frame 'victim :pretty-name "Victim"
                                             :frame-manager (find-frame-manager))))
  (run-frame-top-level frame)
  (sb-thread:join-thread *thread*)
  (note "BOTH ENDED"))
