(cl:in-package #:clim-properties)

;;; Slots with bindings of each process, against a model of them. Several processes work on the
;;; same objects, but only one at a time, so that the model knows what each of them finds.

(defun dynamic-slots-define-base (again)
  "Define the class of the objects. With AGAIN, its slots have other places in the objects."
  (eval `(clim-sys:define-class-with-dynamic-slots dynamic-slots-base ()
           (,@(when again '((added :initform :added)))
            (plain :initarg :plain :dynamic nil :accessor dynamic-slots-plain)
            ,@(when again '((another :initform :another)))
            (shared :initarg :shared :dynamic t :accessor dynamic-slots-shared)
            (own :initarg :own :initform :first :dynamic :tls :accessor dynamic-slots-own)
            (empty :dynamic :tls :accessor dynamic-slots-empty)))))

(dynamic-slots-define-base nil)

(clim-sys:define-class-with-dynamic-slots dynamic-slots-longer (dynamic-slots-base)
  ((before :initform 0)
   (own :initform :second :dynamic :tls)))

(clim-sys:define-class-with-dynamic-slots dynamic-slots-other (dynamic-slots-base)
  ((shared :initarg :shared :dynamic nil)
   (plain :initarg :plain :dynamic :tls)))

(defparameter *dynamic-slots-classes*
  '((dynamic-slots-base (plain :plain) (shared :shared) (own :own :first) (empty :own))
    (dynamic-slots-longer (plain :plain) (shared :shared) (own :own :second) (empty :own))
    (dynamic-slots-other (plain :own :given) (shared :plain) (own :own :first) (empty :own))
    (dynamic-slots-base (plain :plain) (shared :shared) (own :own :first) (empty :own)))
  "The classes of the objects, and for each slot whether all processes share it, each has its own, or it is plain.
For one of a process also the value that it finds there first.")

(defun dynamic-slots-reader (slot)
  (ecase slot
    (plain 'dynamic-slots-plain)
    (shared 'dynamic-slots-shared)
    (own 'dynamic-slots-own)
    (empty 'dynamic-slots-empty)))

(clim-sys:define-dynamic-slot-reader dynamic-slots-quick-plain (dynamic-slots-base plain))
(clim-sys:define-dynamic-slot-reader dynamic-slots-quick-shared (dynamic-slots-base shared))
(clim-sys:define-dynamic-slot-reader dynamic-slots-quick-own (dynamic-slots-base own))
(clim-sys:define-dynamic-slot-reader dynamic-slots-quick-empty (dynamic-slots-base empty))

(defun dynamic-slots-quick-read (object slot)
  (ecase slot
    (plain (dynamic-slots-quick-plain object))
    (shared (dynamic-slots-quick-shared object))
    (own (dynamic-slots-quick-own object))
    (empty (dynamic-slots-quick-empty object))))

(defun dynamic-slots-perform (object slot operation value)
  (handler-case
      (ecase operation
        (:read (funcall (dynamic-slots-reader slot) object))
        (:quick-read (dynamic-slots-quick-read object slot))
        (:slot-value (slot-value object slot))
        (:with-slots (with-slots (plain shared own empty) object
                       (ecase slot (plain plain) (shared shared) (own own) (empty empty))))
        (:boundp (and (slot-boundp object slot) t))
        (:write (funcall (fdefinition `(setf ,(dynamic-slots-reader slot))) value object))
        (:set-slot-value (setf (slot-value object slot) value))
        (:makunbound (slot-makunbound object slot) :done))
    (unbound-slot () :unbound)))

;;; The processes

(defstruct (dynamic-slots-worker (:copier nil))
  (request nil) (reply nil)
  (asked (sb-thread:make-semaphore)) (answered (sb-thread:make-semaphore)))

(defun dynamic-slots-answer (worker value)
  (setf (dynamic-slots-worker-reply worker) value)
  (sb-thread:signal-semaphore (dynamic-slots-worker-answered worker)))

(defun dynamic-slots-call-bound (function object slot value)
  "A form with a constant name remembers the place of the slot, one with a variable does not."
  (macrolet ((bind (&rest slots)
               `(ecase slot
                  ,@(loop for name in slots
                          collect `(,name (if (evenp value)
                                              (clim-sys:slot-dlet (((object ',name) value))
                                                (funcall function))
                                              (clim-sys:slot-dlet (((object slot) value))
                                                (funcall function))))))))
    (bind plain shared own empty)))

(defun dynamic-slots-serve (worker)
  "Perform requests until :UNBIND. A request to bind is served inside of the binding."
  (flet ((answer (value) (dynamic-slots-answer worker value)))
    (loop
      (sb-thread:wait-on-semaphore (dynamic-slots-worker-asked worker))
      (destructuring-bind (operation &optional object slot value)
          (dynamic-slots-worker-request worker)
        (case operation
          (:stop (throw 'dynamic-slots-end t))
          (:unbind (return))
          (:bind (dynamic-slots-call-bound (lambda ()
                                             (answer :done)
                                             (dynamic-slots-serve worker))
                                           object slot value)
           (answer :done))
          (otherwise (answer (dynamic-slots-perform object slot operation value))))))))

(defun dynamic-slots-ask (worker &rest request)
  (setf (dynamic-slots-worker-request worker) request)
  (sb-thread:signal-semaphore (dynamic-slots-worker-asked worker))
  (holds (sb-thread:wait-on-semaphore (dynamic-slots-worker-answered worker)
                                      :timeout *threads-longest*)
         "no answer to ~S" request)
  (dynamic-slots-worker-reply worker))

;;; The model

(defstruct (dynamic-slots-model (:copier nil))
  (values (make-hash-table :test 'equal))
  (bindings (make-hash-table)))

(defun dynamic-slots-place (model process object slot kind first)
  "The cons whose CAR is what PROCESS finds in SLOT of the object with the index OBJECT."
  (or (cdr (assoc (list object slot) (gethash process (dynamic-slots-model-bindings model))
                  :test #'equal))
      (alexandria:ensure-gethash (list (and (eq kind :own) process) object slot)
                                 (dynamic-slots-model-values model)
                                 (list first))))

(defun dynamic-slots-expect (model process object slot operation value)
  (destructuring-bind (kind &optional (first :unbound))
      (rest (assoc slot (rest (elt *dynamic-slots-classes* object))))
    (when (and (eq kind :plain) (eq operation :bind))
      (return-from dynamic-slots-expect :refused))
    (let ((place (dynamic-slots-place model process object slot kind
                                      (if (eq kind :own) first :given))))
      (ecase operation
        ((:read :quick-read :slot-value :with-slots) (first place))
        (:boundp (not (eq (first place) :unbound)))
        ((:write :set-slot-value) (setf (first place) value))
        (:makunbound (setf (first place) :unbound) :done)
        (:bind (push (list* (list object slot) (list value))
                     (gethash process (dynamic-slots-model-bindings model)))
         :done)))))

;;; The law

(define-generator gen-dynamic-slots-step () #'listp
  (frequency
   (12 (tuple (gen-integer-in 0 2) (gen-integer-in 0 3) (gen-member 'plain 'shared 'own 'empty)
              (gen-member :read :quick-read :quick-read :slot-value :with-slots :boundp :write :set-slot-value
                          :makunbound :bind :bind)
              (gen-integer-in 0 99)))
   (2 (tuple (gen-integer-in 0 2) (gen-member :unbind)))
   (1 (tuple (gen-member :define-again)))))

(defun dynamic-slots-check (steps)
  (let* ((model (make-dynamic-slots-model))
         (again nil)
         (objects (loop for (class) in *dynamic-slots-classes*
                        collect (make-instance class :plain :given :shared :given)))
         (workers (loop repeat 3 collect (make-dynamic-slots-worker))))
    (flet ((steps ()
             (unwind-protect
                  (dolist (step steps)
                    (cond ((equal step '(:define-again))
                           (dynamic-slots-define-base (setf again (not again))))
                          ((eq (second step) :unbind)
                           (when (pop (gethash (first step) (dynamic-slots-model-bindings model)))
                             (dynamic-slots-ask (elt workers (first step)) :unbind)))
                          (t
                           (destructuring-bind (process object slot operation value) step
                             (let ((expected (dynamic-slots-expect model process object slot
                                                                   operation value)))
                               (unless (eq expected :refused)
                                 (let ((found (dynamic-slots-ask (elt workers process) operation
                                                                 (elt objects object) slot value)))
                                   (holds (equal expected found) "~S gives ~S and not ~S"
                                          step found expected))))))))
               (dolist (worker workers)
                 (setf (dynamic-slots-worker-request worker) '(:stop))
                 (sb-thread:signal-semaphore (dynamic-slots-worker-asked worker))))))
      (apply #'threads-run #'steps
             (loop for worker in workers
                   collect (let ((worker worker))
                             (lambda ()
                               (handler-bind ((error (lambda (condition)
                                                       (dynamic-slots-answer
                                                        worker (type-of condition)))))
                                 (catch 'dynamic-slots-end
                                   (dynamic-slots-serve worker))))))))))

(defproperty threads.slots.each-process-has-its-bindings
    ((steps (list (gen-dynamic-slots-step) :min-length 1 :max-length 40)))
    (:suite :mcclim.properties.threads)
  (unwind-protect (dynamic-slots-check steps)
    (dynamic-slots-define-base nil)))

(define-regression threads.slots.each-process-has-its-bindings.plain-slot-of-a-subclass
  threads.slots.each-process-has-its-bindings
  ((0 0 shared :read 0) (0 2 shared :read 0) (0 2 shared :write 1) (1 2 shared :read 0)
   (0 0 plain :read 0) (0 2 plain :write 2) (1 2 plain :read 0)))

(define-regression threads.slots.each-process-has-its-bindings.defined-again-inside-a-binding
  threads.slots.each-process-has-its-bindings
  ((0 0 own :bind 1) (1 0 own :read 0) (0 1 shared :bind 2) (:define-again) (0 0 own :read 0)
   (0 1 shared :read 0) (1 1 shared :read 0) (0 :unbind) (0 1 shared :read 0) (:define-again)
   (0 :unbind) (0 0 own :read 0)))

(define-regression threads.slots.each-process-has-its-bindings.empty-slots
  threads.slots.each-process-has-its-bindings
  ((0 0 empty :boundp 0) (0 0 empty :read 0) (0 0 empty :write 1) (1 0 empty :read 0)
   (0 0 empty :with-slots 0) (0 0 empty :bind 2) (0 0 empty :makunbound 0) (0 0 empty :read 0)
   (0 :unbind) (0 0 empty :slot-value 0)))

(define-regression threads.slots.each-process-has-its-bindings.bound-first-after-a-definition
  threads.slots.each-process-has-its-bindings
  ((:define-again) (2 0 shared :bind 0) (2 0 shared :read 0)))

(define-regression threads.slots.each-process-has-its-bindings.own-bound-first-after-a-definition
  threads.slots.each-process-has-its-bindings
  ((:define-again) (0 0 own :bind 0)))

(define-regression
    threads.slots.each-process-has-its-bindings.subclass-bound-first-after-a-definition
  threads.slots.each-process-has-its-bindings
  ((:define-again) (0 2 plain :bind 0)))

(define-regression threads.slots.each-process-has-its-bindings.second-object-of-before-a-definition
  threads.slots.each-process-has-its-bindings
  ((:define-again) (0 0 own :read 0) (0 0 own :bind 0) (0 :unbind) (0 3 own :bind 2)
   (0 3 own :read 0)))

(define-regression threads.slots.each-process-has-its-bindings.place-from-before-a-definition
  threads.slots.each-process-has-its-bindings
  ((0 0 own :bind 0) (0 :unbind) (:define-again) (0 0 own :bind 2) (0 0 own :read 0) (0 :unbind)
   (0 3 own :bind 4) (0 3 own :read 0) (0 1 own :bind 6) (0 1 own :read 0)))

(define-regression threads.slots.each-process-has-its-bindings.read-quickly-after-a-definition
  threads.slots.each-process-has-its-bindings
  ((0 0 own :quick-read 0) (0 0 own :bind 1) (0 0 own :quick-read 0) (1 0 own :quick-read 0)
   (0 1 own :quick-read 0) (:define-again) (0 0 own :quick-read 0) (0 3 own :quick-read 0)
   (0 1 own :quick-read 0) (0 :unbind) (0 0 own :quick-read 0)))

(define-regression threads.slots.each-process-has-its-bindings.read-quickly-in-each-class
  threads.slots.each-process-has-its-bindings
  ((0 0 shared :quick-read 0) (0 2 shared :quick-read 0) (0 2 shared :write 1)
   (1 2 shared :quick-read 0) (0 0 shared :quick-read 0) (0 0 plain :quick-read 0)
   (0 2 plain :write 2) (1 2 plain :quick-read 0) (0 2 plain :quick-read 0)
   (0 0 empty :quick-read 0) (0 0 empty :write 3) (0 0 empty :quick-read 0)
   (1 0 empty :quick-read 0) (0 0 empty :makunbound 0) (0 0 empty :quick-read 0)))

(define-planted-defect threads.reader-keeps-its-first-place
    (:suite :mcclim.properties.threads :function clim-sys/dynamic-vars::slot-value-from-place)
  (lambda (object slot-name memory)
    (clim-sys/dynamic-vars::bring-up-to-date object slot-name)
    (if (car memory)
        (clim-sys/dynamic-vars::%dynamic-variable-value
         (sb-mop:standard-instance-access object (cdr (car memory))))
        (call-original object slot-name memory))))

(define-planted-defect threads.reader-does-not-say-that-a-slot-is-unbound
    (:suite :mcclim.properties.threads :function clim-sys/dynamic-vars::slot-value-from-place)
  (lambda (object slot-name memory)
    (handler-case (call-original object slot-name memory)
      (unbound-slot () nil))))

(define-planted-defect threads.binding-reads-an-old-layout
    (:suite :mcclim.properties.threads :function clim-sys/dynamic-vars::bring-up-to-date)
  (constantly nil))

(define-planted-defect threads.binding-remembers-the-class-and-not-the-layout
    (:suite :mcclim.properties.threads :function clim-sys/dynamic-vars::slot-dvar-from-place)
  (lambda (object slot-name memory)
    (let ((slots (sb-mop:class-slots (class-of object))))
      (if (eq slots (first (car memory)))
          (sb-mop:standard-instance-access object (rest (car memory)))
          (prog1 (clim-sys/dynamic-vars::slot-dvar* object slot-name)
            (setf (car memory)
                  (cons slots (sb-mop:slot-definition-location
                               (find slot-name slots :key #'sb-mop:slot-definition-name)))))))))

(define-planted-defect threads.binding-keeps-its-first-place
    (:suite :mcclim.properties.threads :function clim-sys/dynamic-vars::slot-dvar-from-place)
  (lambda (object slot-name memory)
    (clim-sys/dynamic-vars::bring-up-to-date object slot-name)
    (unless (car memory)
      (setf (car memory) (sb-mop:slot-definition-location
                          (find slot-name (sb-mop:class-slots (class-of object))
                                :key #'sb-mop:slot-definition-name))))
    (sb-mop:standard-instance-access object (car memory))))

(define-planted-defect threads.processes-share-a-binding
    (:suite :mcclim.properties.threads :function clim-sys/dynamic-vars::find-tls-entry)
  (lambda (process table)
    (declare (ignore process))
    (first (clim-sys/dynamic-vars::tls-table-entries table))))
