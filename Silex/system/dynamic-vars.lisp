;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 2024-2026 Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; First class dynamic and thread-local variables
;;; Metaclass with dynamic and thread-local slots
;;; Adapted from: https://turtleware.eu/tag/mop.html
;;; For development notes see: /Documentation/Notes/dynamic-vars.org
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; [2026-02-16 Daniel Kochmański]
;;;
;;; I've removed variations of dynamic variables and thread-local variables to
;;; have uniform behavior as well as removed function trampolines for binds to
;;; avoid consuming up stack (it became unreadable).
;;;
;;; Moreover the abstraction is defined in a separate package, because we really
;;; want to use "CLOSER-COMMON-LISP" here, so that it works on broken MOPs like
;;; LW (McCLIM is not ready to use "CLOSER-COMMON-LISP" due to some issues with
;;; gf keyword args). Additional kludge is added for LispWorks to make it work.
;;;

(eval-when (:compile-toplevel :execute :load-toplevel)
  (when (member :lispworks *features*)
    (unless (member :std-access-kludge *features*)
      (format t "~&;; Using STD-ACCESS-KLUDGE LispWorks.~%")
      (push :std-access-kludge *features*))))

#+ (or)                                 ;for standalone tests
(progn
 (eval-when (:compile-toplevel :execute :load-toplevel)
   (ql:quickload "closer-mop")
   (ql:quickload "bordeaux-threads"))

 (cl:defpackage "CLIM-SYS"
   (:use "CL")
   (:export "MAKE-LOCK" "WITH-LOCK-HELD" "CURRENT-PROCESS" "PROCESS-STATE"))
 (cl:in-package "CLIM-SYS")

 (defun make-lock ()
   (bt:make-lock))

 (defun current-process ()
   (bt:current-thread))

 (defun process-state (process)
   (bt:thread-alive-p process))

 (defmacro with-lock-held ((var) &body body)
   `(bt:with-lock-held (,var) ,@body)))

(defpackage "CLIM-SYS/DYNAMIC-VARS"
  (:use "CLOSER-COMMON-LISP" "CLIM-SYS")
  (:local-nicknames ("MOP" "C2MOP")))
(in-package "CLIM-SYS/DYNAMIC-VARS")

(defgeneric dynamic-variable-bindings (dvar))
(defgeneric (setf dynamic-variable-bindings) (value dvar))
(defgeneric dynamic-variable-entry (dvar)
  (:documentation "The entry (process . bindings) of the current process. It stays the same one as
long as the process lives, so a binding form looks it up once."))
(defgeneric dynamic-variable-value (dvar))
(defgeneric (setf dynamic-variable-value) (value dvar))
(defgeneric dynamic-variable-bound-p (dvar))
(defgeneric dynamic-variable-makunbound (dvar))

(defgeneric make-dynamic-variable-using-key (key &rest initargs)
  (:method (class &rest initargs)
    (apply #'make-instance class initargs))
  (:method ((class (eql t)) &rest initargs)
    (apply #'make-instance 'dynamic-variable initargs))
  (:method ((class (eql :tls)) &rest initargs)
    (apply #'make-dynamic-variable-using-key 'thread-local-variable initargs))
  (:method ((class null) &rest initargs)
    (declare (ignore class initargs))
    (error "Making a dynamic variable that is not, huh?")))

(defun make-dynamic-variable (&rest initargs)
  (apply #'make-dynamic-variable-using-key t initargs))

(defun make-thread-local-variable (&rest initargs)
  (apply #'make-dynamic-variable-using-key
         'thread-local-variable initargs))

(defmacro create-tls-variable (&optional (form nil fp) &rest initargs)
  `(make-thread-local-variable 
    ,@(when fp `(:initfun (lambda () ,form)))
    ,@initargs))

(defmacro define-tls-variable (name &rest initform-and-initargs)
  `(defvar ,name (create-tls-variable ,@initform-and-initargs)))

(defmacro define-tls-parameter (name &rest initform-and-initargs)
  `(defparameter ,name (create-tls-variable ,@initform-and-initargs)))


(defmacro dlet (bindings &body body)
  (flet ((pred (binding)
           (and (listp binding) (= 2 (length binding)))))
    (unless (every #'pred bindings)
      (error "DLET: bindings must be lists of two values.~%~
              Invalid bindings:~%~{ ~s~%~}" (remove-if #'pred bindings))))
  (loop for (var val) in bindings
        collect var into vars
        collect val into vals
        finally (return `(dynamic-variable-progv (,@vars) (,@vals)
                           ,@body))))

(defmacro dset (&rest pairs)
  `(setf ,@(loop for (var val) on pairs by #'cddr
                 collect `(dref ,var)
                 collect val)))

(defmacro dref (variable)
  `(dynamic-variable-value ,variable))

(defmacro dynamic-variable-progv (vars vals &body body)
  (multiple-value-bind (let-bindings var-bindings cleanup)
   (loop for dvar in vars
         for dsym = (gensym)
         for dval = (if vals (pop vals) '+fake-unbound+)
         collect `(,dsym (dynamic-variable-entry ,dvar))
           into vsyms
         collect `(push ,dval (cdr ,dsym))
           into binds
         collect `(pop (cdr ,dsym))
           into frees
         finally
            (return (values vsyms binds frees)))
    `(let ,let-bindings
       ,@var-bindings
       (unwind-protect (progn ,@body)
         ,@cleanup))))


;;; Few processes ever use one variable, so the bindings are kept in a list of
;;; (process . bindings). Readers walk it without a lock. That is safe because the
;;; spine of the list is never modified and only the process itself writes to its
;;; entry. An entry is added under the lock, and that drops those of the processes
;;; that have ended.
(defstruct (tls-table (:constructor make-tls-table ()) (:copier nil) (:predicate nil))
  (entries '() :type list)
  (lock (clim-sys:make-lock) :read-only t))

(defun find-tls-entry (process table)
  (loop for entry in (tls-table-entries table)
        when (eq process (car entry))
          return entry))

(defun add-tls-entry (process table bindings)
  (clim-sys:with-lock-held ((tls-table-lock table))
    (setf (tls-table-entries table)
          (acons process bindings
                 (remove-if-not #'clim-sys:process-state (tls-table-entries table)
                                :key #'car))))
  bindings)

(defun ensure-tls-entry (table bindings)
  (let ((process (clim-sys:current-process)))
    (or (find-tls-entry process table)
        (progn (add-tls-entry process table bindings)
               (find-tls-entry process table)))))



(defvar +fake-unbound+ 'unbound)
(defvar +cell-unbound+ '(no-binding))

(defclass dynamic-variable ()
  ((tls-table
    :initform (make-tls-table)
    :reader dynamic-variable-tls-table)
   (top-value
    :initform +fake-unbound+
    :accessor dynamic-variable-top-value)))

(defmethod dynamic-variable-bindings ((dvar dynamic-variable))
  (let ((entry (find-tls-entry (clim-sys:current-process)
                               (dynamic-variable-tls-table dvar))))
    (if entry
        (cdr entry)
        +cell-unbound+)))

(defmethod dynamic-variable-entry ((dvar dynamic-variable))
  (ensure-tls-entry (dynamic-variable-tls-table dvar) +cell-unbound+))

(defmethod (setf dynamic-variable-bindings) (value (dvar dynamic-variable))
  (let* ((process (clim-sys:current-process))
         (table (dynamic-variable-tls-table dvar))
         (entry (find-tls-entry process table)))
    (if entry
        (setf (cdr entry) value)
        (add-tls-entry process table value))))

(defmethod dynamic-variable-value ((dvar dynamic-variable))
  (let ((tls-value (%dynamic-variable-value dvar)))
    (when (eq tls-value +fake-unbound+)
      (error 'unbound-variable :name "(unnamed)"))
    tls-value))

(defmethod (setf dynamic-variable-value) (value (dvar dynamic-variable))
  (let ((tls-binds (dynamic-variable-bindings dvar)))
    (if (eq tls-binds +cell-unbound+)
        (setf (dynamic-variable-top-value dvar) value)
        (setf (car tls-binds) value))))

(defmethod dynamic-variable-bound-p ((dvar dynamic-variable))
  (not (eq +fake-unbound+ (%dynamic-variable-value dvar))))

(defmethod dynamic-variable-makunbound ((dvar dynamic-variable))
  (setf (dynamic-variable-value dvar) +fake-unbound+))


(defclass thread-local-variable (dynamic-variable)
  ((tls-initfun
    :initarg :initfun
    :initform nil
    :accessor thread-local-variable-initfun)
   (tls-initval
    :initarg :initval
    :initform +fake-unbound+
    :accessor thread-local-variable-initval)))

(defmethod dynamic-variable-bindings ((tvar thread-local-variable))
  (flet ((make-new-tls-bindings ()
           (let ((initval (thread-local-variable-initval tvar))
                 (initfun (thread-local-variable-initfun tvar)))
             (cond
               ((not (eq +fake-unbound+ initval))
                (list initval))
               ((not (null initfun))
                (list (funcall initfun)))
               (t
                (list +fake-unbound+))))))
    (let* ((process (clim-sys:current-process))
           (table (dynamic-variable-tls-table tvar))
           (entry (find-tls-entry process table)))
      (cond ((null entry)
             (add-tls-entry process table (make-new-tls-bindings)))
            ((cdr entry))
            (t
             (setf (cdr entry) (make-new-tls-bindings)))))))

(defun %dynamic-variable-value (dvar)
  (let ((bindings (cdr (find-tls-entry (clim-sys:current-process)
                                       (dynamic-variable-tls-table dvar)))))
    (cond ((and bindings (not (eq bindings +cell-unbound+)))
           (car bindings))
          ((typep dvar 'thread-local-variable)
           (car (dynamic-variable-bindings dvar)))
          (t
           (dynamic-variable-top-value dvar)))))

(defmethod dynamic-variable-entry ((tvar thread-local-variable))
  (let ((entry (ensure-tls-entry (dynamic-variable-tls-table tvar) '())))
    (unless (cdr entry)
      (dynamic-variable-bindings tvar))
    entry))


;;; Slot definitions
;;; There is a considerable boilerplate involving customizing slots.
;;;
;;; - direct slot definition: local to a single defclass form
;;;
;;; - effective slot definition: combination of all direct slots with the same
;;;   name in the class and its superclasses
;;;
(defclass dynamic-direct-slot (mop:standard-direct-slot-definition)
  ((dynamic :initform nil :initarg :dynamic :reader dynamic-variable-type)))

;;; The metaobject protocol did not specify an elegant way to communicate
;;; between the direct slot definition and the effective slot definition.
;;; Luckily we have dynamic bindings! :-)
(defvar *kludge/mop-deficiency/dynamic-variable-type* nil)

;;; DYNAMIC-EFFECTIVE-SLOT is implemented to return as slot-value values of the
;;; dynamic variable that is stored with the instance.
;;;
;;; It would be nice if we could specify :ALLOCATION :DYNAMIC for the slot, but
;;; then STANDARD-INSTANCE-ACCESS would go belly up. We could make a clever
;;; workaround, but who cares?
(defclass dynamic-effective-slot (mop:standard-effective-slot-definition)
  ((dynamic :initform *kludge/mop-deficiency/dynamic-variable-type*
            :reader dynamic-variable-type)))

(defmethod make-dynamic-variable-using-key
    ((key dynamic-effective-slot) &rest initargs)
  (let* ((dvar-type (dynamic-variable-type key))
         (dvar (make-dynamic-variable-using-key dvar-type)))
    (when (typep dvar 'thread-local-variable)
      (loop with slot-initargs = (mop:slot-definition-initargs key)
            for (key val) on initargs by #'cddr
            when (member key slot-initargs) do
              (setf (thread-local-variable-initval dvar) val))
      (setf (thread-local-variable-initfun dvar)
            (mop:slot-definition-initfunction key)))
    dvar))

(defmethod mop:slot-value-using-class
    ((class standard-class)
     object
     (slotd dynamic-effective-slot))
  (let ((value (%dynamic-variable-value (slot-dvar object slotd))))
    (if (eq value +fake-unbound+)
        (slot-unbound class object (mop:slot-definition-name slotd))
        value)))

(defmethod (setf mop:slot-value-using-class)
    (new-value
     (class standard-class)
     object
     (slotd dynamic-effective-slot))
  (dset (slot-dvar object slotd) new-value))

(defmethod mop:slot-boundp-using-class
  ((class standard-class)
   object
   (slotd dynamic-effective-slot))
  (dynamic-variable-bound-p (slot-dvar object slotd)))

(defmethod mop:slot-makunbound-using-class
  ((class standard-class)
   object
   (slotd dynamic-effective-slot))
  (dynamic-variable-makunbound (slot-dvar object slotd)))


;;; This is a metaclass that allows defining dynamic slots that are bound with
;;; the operator SLOT-DLET, and, depending on the type, may have thread-local
;;; top value.
;;;
;;; The metaclass CLASS-WITH-DYNAMIC-SLOTS specifies alternative effective slot
;;; definitions for slots with an initarg :dynamic.
(defclass class-with-dynamic-slots (standard-class) ())

;;; This is the superclass of all instances of CLASS-WITH-DYNAMIC-SLOTS.
(defclass object-with-dynamic-slots ()
  (#+std-access-kludge
   (locs :reader locations)))

(defmacro define-class-with-dynamic-slots (name supers slots &rest options)
  (unless supers
    (setf supers '(object-with-dynamic-slots)))
  `(defclass ,name ,supers ,slots
     (:metaclass class-with-dynamic-slots)
     ,@options))

(defmacro instance-access (object location)
  #-std-access-kludge
  `(mop:standard-instance-access ,object ,location)
  #+std-access-kludge
  `(aref (locations ,object) ,location))

(defun allocate-dynamic-slot (object location value)
  #-std-access-kludge
  (setf (mop:standard-instance-access object location) value)
  #+std-access-kludge
  (let ((array (locations object)))
    (unless (< location (length array))
      (adjust-array array (1+ location)))
    (setf (aref array location) value)))

(defun initialize-dynamic-slot (object location value)
  #-std-access-kludge
  (setf (mop:standard-instance-access object location) value)
  #+std-access-kludge
  (let ((array (locations object)))
    (unless (< location (length array))
      (adjust-array array (1+ location)))
    (setf (aref array location) value)))

;;; Class with dynamic slots may be subclasses of the standard class.
(defmethod mop:validate-superclass ((class class-with-dynamic-slots)
                                    (super standard-class))
  t)

;;; When allocating the instance we initialize all dynamic slots to a fresh
;;; symbol that represents the dynamic variable.
(defmethod allocate-instance ((class class-with-dynamic-slots) &rest initargs)
  (let ((object (call-next-method)))
    #+std-access-kludge
    (let ((locs (find 'locs (mop:class-slots class)
                      :key #'mop:slot-definition-name)))
      (setf (slot-value object locs) (make-array 0 :adjustable t)))
    (loop for slotd in (mop:class-slots class)
          when (typep slotd 'dynamic-effective-slot) do
            (initialize-dynamic-slot
             object (mop:slot-definition-location slotd)
             (apply #'make-dynamic-variable-using-key slotd initargs)))
    object))

;;; When the implementation bypasses SLOT-*-USING-CLASS, we need to pick up
;;; initialized values from the write location.
#+std-access-kludge
(defmethod initialize-instance :after ((object object-with-dynamic-slots)
                                       &rest initargs)
  (loop with class = (class-of object)
        for slotd in (mop:class-slots class)
        when (typep slotd 'dynamic-effective-slot) do
          (let* ((location (mop:slot-definition-location slotd))
                 (umm-val (mop:standard-instance-access object location)))
            (unless (eql umm-val clos::*slot-unbound*)
              (dset (instance-access object location) umm-val)))))

;;; To improve potential composability of CLASS-WITH-DYNAMIC-SLOTS with other
;;; metaclasses we treat specially only slots that has :DYNAMIC in initargs,
;;; otherwise we call the next method.
(defmethod mop:direct-slot-definition-class
    ((class class-with-dynamic-slots) &rest initargs)
  (loop for (key) on initargs by #'cddr
        when (eq key :dynamic)
          do (return-from mop:direct-slot-definition-class
               (find-class 'dynamic-direct-slot)))
  (call-next-method))

(defmethod mop:compute-effective-slot-definition
    ((class class-with-dynamic-slots)
     name
     direct-slotds)
  (declare (ignore name))
  (let ((latest-slotd (first direct-slotds)))
    (if (typep latest-slotd 'dynamic-direct-slot)
        (let ((*kludge/mop-deficiency/dynamic-variable-type*
                (dynamic-variable-type latest-slotd)))
          (call-next-method))
        (call-next-method))))

(defmethod mop:effective-slot-definition-class
    ((class class-with-dynamic-slots) &rest initargs)
  (declare (ignore initargs))
  (if *kludge/mop-deficiency/dynamic-variable-type*
      (find-class 'dynamic-effective-slot)
      (call-next-method)))

;;; Accessing and binding symbols behind the slot. We don't use SLOT-VALUE,
;;; because it will return the _value_ of the dynamic variable, and not the
;;; variable itself.
(defun slot-dvar (object slotd)
  (check-type slotd dynamic-effective-slot)
  (instance-access
   object (mop:slot-definition-location slotd)))

(defun bring-up-to-date (object slot-name)
  "Give OBJECT the present layout of its class, which can have been defined again. INSTANCE-ACCESS
does not do that, but each usual access to a slot does."
  #+sbcl (when (sb-kernel:layout-invalid (sb-kernel:layout-of object))
           (slot-boundp object slot-name))
  #-sbcl (slot-boundp object slot-name))

(defun slot-dvar* (object slot-name)
  (bring-up-to-date object slot-name)
  (let* ((class (class-of object))
         (slotd (find slot-name (mop:class-slots class)
                      :key #'mop:slot-definition-name)))
    (slot-dvar object slotd)))

#+sbcl
(defun remember-place (object slotd memory)
  (setf (car memory)
        (cons (sb-kernel:layout-of object) (mop:slot-definition-location slotd))))

(defun slot-dvar-from-place (object slot-name memory)
  "Like SLOT-DVAR*. The car of MEMORY keeps the layout of the last object and the location of the
slot in it, as one cons, because all processes share it."
  #-sbcl (declare (ignore memory))
  #-sbcl (slot-dvar* object slot-name)
  #+sbcl
  (progn
    (bring-up-to-date object slot-name)
    (let ((place (car memory)))
      (if (eq (sb-kernel:layout-of object) (car place))
          (instance-access object (cdr place))
          (prog1 (slot-dvar* object slot-name)
            (remember-place object
                            (find slot-name (mop:class-slots (class-of object))
                                  :key #'mop:slot-definition-name)
                            memory))))))

(defun slot-value-from-place (object slot-name memory)
  "Like SLOT-VALUE, with MEMORY as for SLOT-DVAR-FROM-PLACE. A subclass can have a usual slot of
that name, which is not remembered."
  #-sbcl (declare (ignore memory))
  #-sbcl (slot-value object slot-name)
  #+sbcl
  (progn
    (bring-up-to-date object slot-name)
    (let ((place (car memory)))
      (if (eq (sb-kernel:layout-of object) (car place))
          (let ((value (%dynamic-variable-value (instance-access object (cdr place)))))
            (if (eq value +fake-unbound+)
                (slot-value object slot-name)
                value))
          (let ((slotd (find slot-name (mop:class-slots (class-of object))
                             :key #'mop:slot-definition-name)))
            (when (typep slotd 'dynamic-effective-slot)
              (remember-place object slotd memory))
            (slot-value object slot-name))))))

(defmacro define-dynamic-slot-reader (name (class slot-name))
  "Define the method NAME, which reads the slot of CLASS faster than a :READER of the slot does."
  `(defmethod ,name ((object ,class))
     (slot-value-from-place object ',slot-name (load-time-value (list nil)))))

(defmacro slot-dlet (bindings &body body)
  "A form with the name of a slot as a constant remembers where it found the slot."
  `(dlet ,(loop for ((object slot-name) val) in bindings
                collect (if (constantp slot-name)
                            `((slot-dvar-from-place ,object ,slot-name
                                                    (load-time-value (list nil)))
                              ,val)
                            `((slot-dvar* ,object ,slot-name) ,val)))
     ,@body))
