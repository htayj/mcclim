(cl:in-package #:clim-tests)

(def-suite* :mcclim.classes
  :in :mcclim)

(defun layout-valid-p (class)
  (null (sb-kernel:layout-invalid
         (sb-kernel:classoid-layout (sb-kernel:find-classoid (class-name class))))))

(defun unprepared-classes (classes)
  "Those of CLASSES that can make a layout invalid when they are finalized, or have an invalid one."
  (remove-if (lambda (class)
               (if (c2mop:class-finalized-p class)
                   (layout-valid-p class)
                   (null (c2mop:class-direct-subclasses class))))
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

(test prepare-classes.based-on-clim
  (with-late-superclass (late-pane middle-pane leaf-pane basic-pane)
    (climi::prepare-classes)
    (is (null (unprepared-classes classes)))))

(test prepare-classes.named
  (with-late-superclass (late-thing middle-thing leaf-thing)
    (climi::prepare-classes)
    (is (equal (rest classes) (unprepared-classes classes)))
    (climi::prepare-classes 'middle-thing)
    (is (null (unprepared-classes classes)))))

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
         (is (null (unprepared-classes (climi::classes-to-prepare '())))))
    (setf (find-class 'unready-leaf-pane) nil
          (find-class 'unready-pane) nil)))

(test prepare-classes.undefined-superclass
  (defclass orphan-pane (basic-pane missing-pane) ())
  (defclass orphan-leaf-pane (orphan-pane) ())
  (unwind-protect
       (progn
         (finishes (climi::prepare-classes))
         (is-false (c2mop:class-finalized-p (find-class 'orphan-pane))))
    (setf (find-class 'orphan-leaf-pane) nil
          (find-class 'orphan-pane) nil)))

(defun typep-race-failures (mode)
  "Whether TYPEP failed in Tools/typep-race, in a Lisp of its own."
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

(test typep-race.leaf-finalized-by-several-threads
  (is-false (typep-race-failures "leaf")))
