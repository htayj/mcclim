(cl:in-package #:clim-tests)

(def-suite* :mcclim.classes
  :in :mcclim)

(defun layout-valid-p (class)
  (null (sb-kernel:layout-invalid
         (sb-kernel:classoid-layout
          (sb-kernel:layout-classoid (sb-pcl::class-wrapper class))))))

(defun unprepared-classes (classes)
  "Those of CLASSES that are not finalized or have an invalid layout."
  (remove-if (lambda (class)
               (and (c2mop:class-finalized-p class) (layout-valid-p class)))
             classes))

(defmacro with-late-superclass ((base middle leaf &rest supers) &body body)
  "Evaluate BODY where BASE, a superclass of MIDDLE and LEAF, was finalized after them."
  `(progn
     (defclass ,base ,supers ((slot :initform nil)))
     (defclass ,middle (,base) ())
     (defclass ,leaf (,middle) ())
     (unwind-protect
          (let ((classes (mapcar #'find-class '(,base ,middle ,leaf))))
            (mapc #'c2mop:finalize-inheritance (reverse classes))
            (is (equal (rest classes) (unprepared-classes classes)))
            ,@body)
       (setf (find-class ',leaf) nil
             (find-class ',middle) nil
             (find-class ',base) nil))))

(defun walks (function)
  "How many times FUNCTION makes PREPARE-CLASSES look at every class."
  (let ((walks 0))
    (sb-int:encapsulate 'climi::walk-classes 'count
                        (lambda (function roots)
                          (incf walks)
                          (funcall function roots)))
    (unwind-protect (funcall function)
      (sb-int:unencapsulate 'climi::walk-classes 'count))
    walks))

(defun make-plain-frame ()
  (make-application-frame 'standard-application-frame))

(test prepare-classes.based-on-clim
  (with-late-superclass (late-pane middle-pane leaf-pane basic-pane)
    (climi::prepare-classes)
    (is (null (unprepared-classes classes)))))

(test prepare-classes.named
  (with-late-superclass (late-thing middle-thing leaf-thing)
    (let ((climi::*prepared-packages* '("CLIM-INTERNALS"))
          (climi::*class-record* nil))
      (climi::prepare-classes)
      (is (equal (rest classes) (unprepared-classes classes)))
      (climi::prepare-classes 'middle-thing)
      (is (null (unprepared-classes classes))))))

(test prepare-classes.before-a-frame
  (with-late-superclass (late-gadget middle-gadget leaf-gadget basic-gadget)
    (make-application-frame 'standard-application-frame)
    (is (null (unprepared-classes classes)))))

(test prepare-classes.not-yet-finalized
  (defclass unready-pane (basic-pane) ((slot :initform nil)))
  (defclass unready-leaf-pane (unready-pane) ())
  (unwind-protect
       (progn
         (climi::prepare-classes)
         (is-true (c2mop:class-finalized-p (find-class 'unready-pane)))
         (is-true (c2mop:class-finalized-p (find-class 'unready-leaf-pane)))
         (is (null (unprepared-classes (climi::classes-to-prepare '())))))
    (setf (find-class 'unready-leaf-pane) nil
          (find-class 'unready-pane) nil)))

(test prepare-classes.undefined-superclass
  (defclass orphan-pane (basic-pane missing-pane) ())
  (defclass orphan-leaf-pane (orphan-pane) ())
  (unwind-protect
       (progn
         (make-plain-frame)
         (is-false (c2mop:class-finalized-p (find-class 'orphan-pane)))
         (is (= 0 (walks #'make-plain-frame)))
         (defclass missing-pane () ((slot :initform nil)))
         (is (plusp (walks #'make-plain-frame)))
         (is-true (c2mop:class-finalized-p (find-class 'orphan-pane)))
         (is (null (unprepared-classes
                    (mapcar #'find-class '(missing-pane orphan-pane orphan-leaf-pane))))))
    (setf (find-class 'orphan-leaf-pane) nil
          (find-class 'orphan-pane) nil
          (find-class 'missing-pane) nil)))

(test prepare-classes.first-instances
  (make-plain-frame)
  (defclass default-view (view)
    ((slot :initarg :slot) (tag :initarg :tag))
    (:default-initargs :slot t))
  (sb-int:encapsulate 'sb-pcl::update-gfs-of-class 'pause
                      (lambda (function class)
                        (when (eq class (find-class 'default-view))
                          (sleep 1/5))
                        (funcall function class)))
  (unwind-protect
       (progn
         (is (plusp (walks #'make-plain-frame)))
         (let* ((initargs (list :tag 1))
                (processes (loop with class = (find-class 'default-view)
                                 repeat 3
                                 collect (start-own-process
                                          (lambda ()
                                            (slot-boundp (apply #'make-instance class initargs)
                                                         'slot)))
                                 do (sleep 1/20))))
           (is (every #'identity (mapcar #'join-own-process processes)))))
    (sb-int:unencapsulate 'sb-pcl::update-gfs-of-class 'pause)
    (setf (find-class 'default-view) nil)))

(defclass stubborn-class (standard-class) ())

(defmethod c2mop:validate-superclass ((class stubborn-class) (superclass standard-class))
  t)

(defmethod c2mop:finalize-inheritance ((class stubborn-class))
  (error "~S is never finalized" class))

(test prepare-classes.never-finalized
  (defclass stubborn-pane (basic-pane) () (:metaclass stubborn-class))
  (defclass stubborn-leaf-pane (stubborn-pane) () (:metaclass stubborn-class))
  (defclass willing-pane (basic-pane) ())
  (let ((classes (mapcar #'find-class '(stubborn-pane stubborn-leaf-pane willing-pane))))
    (unwind-protect
         (progn
           (finishes (make-plain-frame))
           (is (equal (subseq classes 0 2) (unprepared-classes classes)))
           (is (= 0 (walks #'make-plain-frame))))
      (c2mop:remove-direct-subclass (find-class 'basic-pane) (first classes))
      (dolist (class classes)
        (setf (find-class (class-name class)) nil)))))

(test prepare-classes.nothing-changed
  (make-plain-frame)
  (is (= 0 (walks (lambda () (loop repeat 10 do (make-plain-frame))))))
  (climi::prepare-classes)
  (let ((bytes (sb-ext:get-bytes-consed))
        (time (get-internal-run-time)))
    (loop repeat 1000 do (climi::prepare-classes))
    (format fiveam:*test-dribble* "~&1000 calls with ~D classes: ~D ms, ~D bytes~%"
            (floor (length climi::*class-record*) 3)
            (floor (- (get-internal-run-time) time) (/ internal-time-units-per-second 1000))
            (- (sb-ext:get-bytes-consed) bytes))
    (is (< (- (sb-ext:get-bytes-consed) bytes) 500000))))

(test prepare-classes.layout-reader
  "If this test fails, this SBCL gives no sign of a changed class any more, and each frame that is
made looks at every class. Look for another sign in FIND-LAYOUT-READER."
  (is-true climi::*layout-reader*)
  (is-true (climi::find-layout-reader)))

(test prepare-classes.without-a-sign
  (let ((climi::*layout-reader* nil)
        (climi::*class-record* nil))
    (with-late-superclass (late-pane middle-pane leaf-pane basic-pane)
      (is (= 2 (walks (lambda () (make-plain-frame) (make-plain-frame)))))
      (is (null (unprepared-classes classes))))))

(test prepare-classes.one-class-for-another
  (defclass first-pane (basic-pane) ())
  (make-plain-frame)
  (let ((before (c2mop:class-direct-subclasses (find-class 'basic-pane))))
    (c2mop:remove-direct-subclass (find-class 'basic-pane) (find-class 'first-pane))
    (setf (find-class 'first-pane) nil)
    (defclass second-pane (basic-pane) ())
    (unwind-protect
         (progn
           (is (= (length before)
                  (length (c2mop:class-direct-subclasses (find-class 'basic-pane)))))
           (is (plusp (walks #'make-plain-frame))))
      (setf (find-class 'second-pane) nil))))

(test prepare-classes.defined-between-two-frames
  (make-plain-frame)
  (with-late-superclass (late-mixin middle-mixin leaf-mixin)
    (defclass mixed-pane (leaf-mixin basic-pane) ())
    (defclass mixed-leaf-pane (mixed-pane) ())
    (unwind-protect
         (progn
           (make-plain-frame)
           (is (null (unprepared-classes
                      (list* (find-class 'mixed-pane) (find-class 'mixed-leaf-pane)
                             classes)))))
      (setf (find-class 'mixed-leaf-pane) nil
            (find-class 'mixed-pane) nil))))

(test prepare-classes.redefined
  (with-late-superclass (late-pane middle-pane leaf-pane basic-pane)
    (make-plain-frame)
    (is (null (unprepared-classes classes)))
    (defclass late-pane (basic-pane) ((slot :initform nil) (another :initform nil)))
    (is (plusp (walks #'make-plain-frame)))
    (is (null (unprepared-classes classes)))
    (make-instances-obsolete 'late-pane)
    (is (equal (rest classes) (unprepared-classes classes)))
    (make-plain-frame)
    (is (null (unprepared-classes classes)))))

(test prepare-classes.new-superclass
  (with-late-superclass (late-mixin middle-mixin leaf-mixin)
    (defclass changed-pane (basic-pane) ())
    (defclass changed-leaf-pane (changed-pane) ())
    (unwind-protect
         (let ((panes (mapcar #'find-class '(changed-pane changed-leaf-pane))))
           (c2mop:finalize-inheritance (second panes))
           (make-plain-frame)
           (defclass changed-pane (leaf-mixin basic-pane) ())
           (make-plain-frame)
           (is (null (unprepared-classes (append panes classes)))))
      (setf (find-class 'changed-leaf-pane) nil
            (find-class 'changed-pane) nil))))

(test prepare-classes.defined-by-another-thread
  (let* ((names (loop for index below 12
                      collect (alexandria:symbolicate "THREAD-PANE-" (princ-to-string index))))
         (done nil)
         (makers (loop repeat 2
                       collect (start-own-process
                                (lambda ()
                                  (loop until done do (make-plain-frame)))))))
    (unwind-protect
         (progn
           (unwind-protect
                (loop for (superclass class) on (cons 'basic-pane names)
                      while class
                      do (c2mop:ensure-class class
                                             :direct-superclasses (list superclass)
                                             :direct-slots `((:name ,class))))
             (setf done t)
             (mapc #'join-own-process makers))
           (make-plain-frame)
           (is (null (unprepared-classes (mapcar #'find-class names)))))
      (dolist (name (reverse names))
        (setf (find-class name) nil)))))

(defun typep-race-failures (mode)
  "Whether something failed in Tools/typep-race, in a Lisp of its own."
  (let ((status (nth-value
                 2 (uiop:run-program
                    (list sb-ext:*runtime-pathname*
                          "--core" (uiop:native-namestring sb-ext:*core-pathname*)
                          "--script" (uiop:native-namestring
                                      (asdf:system-relative-pathname
                                       "mcclim" "Tools/typep-race/race.lisp"))
                          mode)
                    :ignore-error-status t))))
    (ecase status
      (0 nil)
      (1 t))))

(test typep-race.superclass-late
  "If this test fails, this SBCL may no longer need PREPARE-CLASSES."
  (is-true (typep-race-failures "late")))

(test typep-race.superclass-first
  (is-false (typep-race-failures "first")))

(test typep-race.finalized-by-several-threads
  "If this test fails, this SBCL may no longer need classes without subclasses to be prepared."
  (is-true (typep-race-failures "leaf")))
