(cl:in-package #:clim-properties)

(5am:def-suite :mcclim.properties.backend :in :mcclim.properties)

;;; A subject describes a backend to the suite. A property of the suite names no
;;; backend, only the capabilities it needs. It becomes one property of the harness
;;; for each subject, so BACKEND.PORT.FOUND-AGAIN runs as BACKEND.NULL.PORT.FOUND-AGAIN.

(defparameter *backend-common-capabilities* '(:port :graft :medium :text-metrics)
  "What no backend may lack.")

(defparameter *backend-capabilities*
  (append *backend-common-capabilities*
          '(:mirrors :inner-mirrors :x-windows :stacking :title :icon :iconify :iconify-events
            :geometry-is-final :geometry-events)
          '(:text-widths :fonts)
          '(:events :pointer :pointer-warp :grab :cursors :keys :text-input)
          '(:pixels :read-pixels :pixmaps :copy-area :copy-functions :move-pixels :buffering)
          '(:external-clipboard :connection-loss :files :pages :event-loop-thread
            :single-process)))

(defstruct (backend-subject (:copier nil))
  (name (error "required") :read-only t)
  (server-path (error "required") :read-only t)
  (systems '() :read-only t)
  (call-with-port nil :read-only t)
  (call-with-medium nil :read-only t)
  (display nil :read-only t)
  (lacks '() :read-only t)
  (known-failures '() :read-only t)
  (skips '() :read-only t))

(defstruct (backend-property (:copier nil))
  (name (error "required") :read-only t)
  (needs '() :read-only t)
  (refuses nil :read-only t)
  (instantiate (error "required") :read-only t))

(defvar *backend-subjects* '())
(defvar *backend-properties* '())
(defvar *backend-pins* '() "Lists of a pin's name, a property's name and descriptors.")

(defvar *backend-subject*)
(setf (documentation '*backend-subject* 'variable) "The subject of the running property.")

(defun backend-has-p (capability &optional (subject *backend-subject*))
  (assert (member capability *backend-capabilities*))
  (not (member capability (backend-subject-lacks subject))))

(defun backend-check-capabilities (capabilities)
  (let ((unknown (set-difference capabilities *backend-capabilities*)))
    (when unknown
      (error "~{~S~^, ~} ~:[is no capability~;are no capabilities~] of a backend."
             unknown (rest unknown)))))

(defun backend-check-subject (subject)
  (let ((name (backend-subject-name subject))
        (lacks (backend-subject-lacks subject)))
    (backend-check-capabilities lacks)
    (let ((missing (intersection lacks *backend-common-capabilities*)))
      (when missing
        (error "The subject ~S lacks ~{~S~^, ~}, which every backend needs." name missing)))
    (when (and (backend-has-p :mirrors subject)
               (eq (backend-has-p :geometry-is-final subject)
                   (backend-has-p :geometry-events subject)))
      (error "The subject ~S has to lack one of :GEOMETRY-IS-FINAL and :GEOMETRY-EVENTS."
             name))))

(defun backend-active-p (subject)
  "Whether SUBJECT runs in this image: one of those that MCCLIM_BACKEND names, or by
default each one that needs no display."
  (let ((chosen (environment-value "MCCLIM_BACKEND")))
    (if chosen
        (member (backend-subject-name subject) (uiop:split-string chosen)
                :test #'string-equal)
        (not (backend-subject-display subject)))))

(defun backend-load-systems ()
  "Load what the subjects of this image need besides MCCLIM."
  (dolist (subject (remove-if-not #'backend-active-p *backend-subjects*))
    (mapc #'asdf:load-system (backend-subject-systems subject))))

(defun backend-suite-name (subject)
  (alexandria:make-keyword
   (format nil "MCCLIM.PROPERTIES.BACKEND.~A" (backend-subject-name subject))))

(defun backend-instance-name (name subject)
  "The name of the property or pin NAME for SUBJECT."
  (let ((prefix "BACKEND."))
    (assert (uiop:string-prefix-p prefix (symbol-name name)))
    (alexandria:format-symbol '#:clim-properties "~A~A.~A" prefix
                              (backend-subject-name subject)
                              (subseq (symbol-name name) (length prefix)))))

(defun backend-known-failure (name subject)
  "The symptom and the pinned descriptors if SUBJECT is known to fail the property NAME."
  (let ((entry (assoc name (backend-subject-known-failures subject))))
    (values (second entry) (cddr entry))))

(defun backend-applies-p (property subject)
  (or (null (backend-property-refuses property))
      (not (backend-has-p (backend-property-refuses property) subject))))

(defun backend-skip-reason (property subject)
  (let ((lacks (remove-if (lambda (capability) (backend-has-p capability subject))
                          (backend-property-needs property))))
    (if lacks
        (format nil "lacks ~{~(~S~)~^ ~}" lacks)
        (second (assoc (backend-property-name property) (backend-subject-skips subject))))))

(defun backend-define-pin (pin name descriptors)
  (eval `(define-regression ,pin ,name ,@descriptors)))

(defun backend-instantiate-pin (pin property subject)
  (destructuring-bind (pin-name property-name &rest descriptors) pin
    (when (and (eq property-name (backend-property-name property))
               (not (backend-known-failure property-name subject)))
      (backend-define-pin (backend-instance-name pin-name subject)
                          (backend-instance-name property-name subject)
                          descriptors))))

(defun backend-instantiate (property subject)
  (when (and (backend-active-p subject) (backend-applies-p property subject))
    (let* ((name (backend-property-name property))
           (instance-name (backend-instance-name name subject)))
      (multiple-value-bind (symptom descriptors) (backend-known-failure name subject)
        (register-property
         (funcall (backend-property-instantiate property)
                  :name instance-name
                  :suite (backend-suite-name subject)
                  :known-failure symptom
                  :skip-reason (lambda () (backend-skip-reason property subject))
                  :subject subject))
        (eval `(5am:def-test ,instance-name (:suite ,(backend-suite-name subject))
                 (run-property-test ',instance-name)))
        (when symptom
          (backend-define-pin (alexandria:symbolicate instance-name '#:.known)
                              instance-name descriptors)))
      (unless (backend-skip-reason property subject)
        (dolist (pin *backend-pins*)
          (backend-instantiate-pin pin property subject))))))

(defun backend-replace (new list key)
  "LIST with NEW at its end instead of the element with the same KEY."
  (append (remove (funcall key new) list :key key) (list new)))

(defun backend-register-subject (subject)
  (backend-check-subject subject)
  (setf *backend-subjects*
        (backend-replace subject *backend-subjects* #'backend-subject-name))
  (when (backend-active-p subject)
    (unless (5am:get-test (backend-suite-name subject))
      (5am::make-suite (backend-suite-name subject) :in :mcclim.properties.backend))
    (dolist (property *backend-properties*)
      (backend-instantiate property subject))))

(defun backend-register-property (property)
  (backend-check-capabilities (backend-property-needs property))
  (alexandria:when-let ((refuses (backend-property-refuses property)))
    (backend-check-capabilities (list refuses)))
  (setf *backend-properties*
        (backend-replace property *backend-properties* #'backend-property-name))
  (dolist (subject *backend-subjects*)
    (backend-instantiate property subject)))

(defun backend-register-pin (pin)
  (let ((property (or (find (second pin) *backend-properties* :key #'backend-property-name)
                      (error "There is no property ~S of backends." (second pin)))))
    (setf *backend-pins* (backend-replace pin *backend-pins* #'first))
    (dolist (subject *backend-subjects*)
      (when (and (backend-active-p subject)
                 (backend-applies-p property subject)
                 (not (backend-skip-reason property subject)))
        (backend-instantiate-pin pin property subject)))))

(defmacro define-backend-subject (name &key server-path systems call-with-port
                                         call-with-medium display lacks known-failures skips)
  "Describe a backend. LACKS lists the capabilities it does not have. KNOWN-FAILURES
is a list of (property symptom descriptor...). SKIPS is one of (property reason), for a
failure that does not happen every time. CALL-WITH-PORT calls its argument with a
port that is ready for use, if FIND-PORT alone does not give one. CALL-WITH-MEDIUM does
the same with a medium, if MAKE-MEDIUM with the graft gives none that measures text. SYSTEMS are loaded
before a run if MCCLIM does not include the backend."
  `(backend-register-subject
    (make-backend-subject :name ,name :server-path ,server-path :systems ,systems
                          :call-with-port ,call-with-port
                          :call-with-medium ,call-with-medium
                          :display ,display :lacks ,lacks
                          :known-failures ,known-failures :skips ,skips)))

(defmacro define-backend-property (name (&rest bindings)
                                   (&key needs refuses (cost :light) max-size)
                                   &body body)
  "Like DEFPROPERTY, for every subject. NEEDS lists the capabilities without which it
is skipped. With REFUSES it runs only for the subjects that lack that capability."
  (check-type cost (member :light :stateful :heavy))
  (let ((parameters (mapcar #'first bindings)))
    (alexandria:with-gensyms (instance-name suite known-failure skip-reason subject)
      `(progn
         (backend-register-property
          (make-backend-property
           :name ',name :needs ',needs :refuses ,refuses
           :instantiate
           (lambda (&key ((:name ,instance-name)) ((:suite ,suite))
                         ((:known-failure ,known-failure)) ((:skip-reason ,skip-reason))
                         ((:subject ,subject)))
             (make-property
              :name ,instance-name :suite ,suite :cost ,cost :max-size ,max-size
              :known-failure ,known-failure :skip-reason ,skip-reason
              :parameters ',parameters
              :make-generator (lambda ()
                                (generator (tuple ,@(mapcar #'second bindings))))
              :body (lambda ,parameters
                      (let ((*backend-subject* ,subject))
                        ,@body))))))
         ',name))))

(defmacro define-backend-regression (name property &rest descriptors)
  "Pin a case of PROPERTY for every subject that runs it."
  `(backend-register-pin '(,name ,property ,@descriptors)))

(5am:def-test backend.a-subject-is-chosen (:suite :mcclim.properties.backend)
  (5am:is (some #'backend-active-p *backend-subjects*)
          "MCCLIM_BACKEND=~A names none of ~{~(~A~)~^, ~}"
          (environment-value "MCCLIM_BACKEND")
          (mapcar #'backend-subject-name *backend-subjects*)))

(defun backend-report-subjects (results)
  (dolist (subject *backend-subjects*)
    (let* ((suite (backend-suite-name subject))
           (own (remove suite results :test-not #'eq
                                      :key (lambda (result) (property-suite (car result))))))
      (when own
        (multiple-value-bind (skipped run)
            (loop for (property . skip-reason) in own
                  if skip-reason count t into skipped
                    else count t into run
                         and count (property-known-failure property) into known
                  finally (return (values skipped (list (- run known) known))))
          (format t "~&BACKEND-SUBJECT ~(~A~) run=~D known-failures=~D skipped=~D~%"
                  (backend-subject-name subject) (first run) (second run) skipped))))))

(pushnew 'backend-report-subjects *run-reports*)

;;; What the bodies use

(defun backend-now ()
  "Elapsed time in seconds. GET-INTERNAL-REAL-TIME moves in steps of 1 to 4 ms."
  (multiple-value-bind (seconds nanoseconds)
      (sb-unix:clock-gettime sb-unix:clock-monotonic)
    (+ seconds (/ nanoseconds 1000000000))))

(defmacro with-backend-ports ((&key (processes '(not (backend-has-p :single-process))))
                              &body body)
  "Run BODY with an empty list of ports and destroy those it leaves behind. Without
PROCESSES nothing but BODY reads events, so that is the default where it is possible."
  `(let ((clim-sys:*multiprocessing-p* ,processes)
         (climi::*all-ports* '())
         (climi::*default-frame-manager* nil))
     (unwind-protect (progn ,@body)
       (mapc #'destroy-port (copy-list climi::*all-ports*)))))

(defun backend-find-port ()
  (find-port :server-path (backend-subject-server-path *backend-subject*)))

(defun call-with-backend-port (function)
  (let ((call-with-port (backend-subject-call-with-port *backend-subject*)))
    (if call-with-port
        (funcall call-with-port function)
        (funcall function (backend-find-port)))))

(defmacro with-backend-port ((port &rest options) &body body)
  `(with-backend-ports ,options
     (call-with-backend-port (lambda (,port) ,@body))))

(defclass backend-window (mirrored-sheet-mixin climi::top-level-sheet-mixin
                          sheet-multiple-child-mixin sheet-parent-mixin
                          permanent-medium-sheet-output-mixin standard-repainting-mixin
                          standard-sheet-input-mixin
                          sheet-translation-mixin basic-sheet)
  ())

(defun call-with-backend-window (port function &key icon (enabled-p t) (x 0) (y 0))
  (let ((window (make-instance 'backend-window :name 'backend-window
                                               :pretty-name "Backend"
                                               :icon icon
                                               :enabled-p enabled-p
                                               :transformation
                                               (make-translation-transformation x y)
                                               :region (make-rectangle* 0 0 120 80)))
        (graft (find-graft :port port)))
    (sheet-adopt-child graft window)
    (unwind-protect (funcall function window)
      (when (member window (sheet-children graft))
        (sheet-disown-child graft window)))))

(defmacro with-backend-window ((window port &rest options) &body body)
  `(call-with-backend-window ,port (lambda (,window) ,@body) ,@options))
