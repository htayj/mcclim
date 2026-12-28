(cl:in-package #:clim-tests)

(def-suite* :mcclim.frames
  :in :mcclim)

(define-application-frame adoption-test-frame () ()
  (:menu-bar nil)
  (:panes (out :application))
  (:layouts (default out)))

(define-condition adoption-refused (error) ())

(defclass refusing-frame-manager (clim-null:null-frame-manager)
  ((refusal :initarg :refusal :accessor refusal)
   (adoptee :reader adoptee)))

(defmethod adopt-frame :after ((manager refusing-frame-manager) (frame application-frame))
  (setf (slot-value manager 'adoptee) frame)
  (ecase (refusal manager)
    (:signal (error 'adoption-refused))
    (:throw (throw 'adoption-refused :throw))
    ((nil) nil)))

(defun try-adoption (manager entry)
  (let ((climi::*default-frame-manager* manager))
    (catch 'adoption-refused
      (handler-case
          (ecase entry
            (:make (make-application-frame 'adoption-test-frame :frame-manager manager))
            (:run (run-frame-top-level (make-application-frame 'adoption-test-frame)
                                       :port (port manager)))
            (:adopt (adopt-frame manager (make-application-frame 'adoption-test-frame))))
        (adoption-refused () :signal)))))

(test adoption-unwinds
  "A non-local exit from an after method undoes only the adoption in progress."
  (let ((port (make-instance 'clim-null:null-port :server-path '(:null))))
    (unwind-protect
         (dolist (exit '(:signal :throw))
           (dolist (entry '(:make :run :adopt))
             (let ((manager (make-instance 'refusing-frame-manager :port port :refusal exit)))
               (is (eq exit (try-adoption manager entry)))
               (let ((frame (adoptee manager)))
                 (is (eq :disowned (frame-state frame)))
                 (is (null (frame-manager frame)))
                 (is (null (frame-manager-frames manager)))
                 (is (not (sheet-grafted-p (frame-top-level-sheet frame))))
                 (when (frame-manager frame) (destroy-frame frame))
                 (setf (refusal manager) nil)
                 (adopt-frame manager frame)
                 (signals error (adopt-frame manager frame))
                 (is (eq manager (frame-manager frame)))
                 (destroy-frame frame)))))
      (destroy-port port))))

(test parse-define-application.smoke
  "Test errors signaled by `define-application-frame' at
macroexpansion time."

  ;; Valid.
  (finishes
    (macroexpand '(define-application-frame foo () ()
                   (:geometry :width 1 :height 2)
                   (:panes (foo :label) (bar :label))
                   (:layouts (default foo) (alternate bar)))))
  ;; Invalid argument type  for `:geometry' option.
  (signals error
    (macroexpand '(define-application-frame foo () ()
                   (:geometry 1))))
  ;; Invalid argument count  for `:geometry' option.
  (signals error
    (macroexpand '(define-application-frame foo () ()
                   (:geometry :diameter 1))))
  ;; Invalid argument type for `:panes' option.
  (signals error
    (macroexpand '(define-application-frame foo () ()
                   (:panes (1)))))
  ;; Repeated pane name in `:panes' option.
  (signals error
    (macroexpand '(define-application-frame foo () ()
                   (:panes (foo :label) (foo :abel)))))
  ;; Invalid argument type for `:layouts' option.
  (signals error
    (macroexpand '(define-application-frame foo () ()
                   (:layouts (1)))))
  ;; Repeated pane name in `:layouts' option.
  (signals error
    (macroexpand '(define-application-frame foo () ()
                   (:layouts (foo bar) (foo baz))))))
