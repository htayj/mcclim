(in-package "CLIM-INTERNALS")

(defparameter *prepared-packages* '("CLIM" "SILICA" "SPATIAL-TREES" "CLUFFER")
  "Parts of the names of the packages whose classes PREPARE-CLASSES prepares.")

(defvar *class-mutex* (sb-thread:make-mutex :name "preparing classes"))

(defun find-layout-reader ()
  "The function of SBCL that returns the layout of a class, or NIL if there is none or if its
value does not change with the class. It has no public name."
  (let ((reader (find-symbol "CLASS-WRAPPER" "SB-PCL"))
        (class (make-instance 'standard-class
                              :direct-superclasses (list (find-class 'standard-object)))))
    (unwind-protect
         (when (and reader (fboundp reader))
           (flet ((new-layout-p (function)
                    (let ((before (funcall reader class)))
                      (funcall function class)
                      (not (eq before (funcall reader class))))))
             (when (and (new-layout-p (lambda (class)
                                        (reinitialize-instance
                                         class :direct-slots '((:name slot)))
                                        (c2mop:finalize-inheritance class)))
                        (new-layout-p #'make-instances-obsolete)
                        (not (new-layout-p #'identity)))
               (fdefinition reader))))
      (c2mop:remove-direct-subclass (find-class 'standard-object) class))))

(defvar *layout-reader* (find-layout-reader)
  "NIL makes PREPARE-CLASSES look at every class in each call.")

(defvar *class-record* nil
  "A vector with three elements for each class of the last walk: the class, the list of its
direct subclasses and its layout. NIL if the next call has to walk in any case.")

(defun classes-unchanged-p (record)
  "Whether no class was defined, redefined or finalized since the walk that made RECORD.
A definition puts a new list of subclasses into the superclass. Everything that can make a
layout invalid gives a new one to the class where it starts."
  (declare (type (or null simple-vector) record))
  (let ((reader *layout-reader*))
    (declare (type (or null function) reader))
    (and record
         reader
         (loop for index of-type fixnum from 0 below (length record) by 3
               for class = (svref record index)
               always (and (eq (svref record (+ index 1)) (c2mop:class-direct-subclasses class))
                           (eq (svref record (+ index 2)) (funcall reader class)))))))

(defun classes-superclasses-first ()
  "Every class below STANDARD-OBJECT and its superclasses, each one after its superclasses.
The second value is a table with the direct subclasses and the layout of each. They are read
before a class is looked at, so that a change in the meantime shows."
  (let ((signs (make-hash-table :test 'eq))
        (below (make-hash-table :test 'eq))
        (seen (make-hash-table :test 'eq))
        (classes '()))
    (labels ((signs (class)
               (or (gethash class signs)
                   (setf (gethash class signs)
                         (cons (c2mop:class-direct-subclasses class)
                               (and *layout-reader* (funcall *layout-reader* class))))))
             (descend (class)
               (unless (gethash class below)
                 (setf (gethash class below) t)
                 (mapc #'descend (car (signs class)))))
             (visit (class)
               (unless (gethash class seen)
                 (setf (gethash class seen) t)
                 (signs class)
                 (mapc #'visit (c2mop:class-direct-superclasses class))
                 (push class classes))))
      (descend (find-class 'standard-object))
      (loop for class being each hash-key of below do (visit class)))
    (values (nreverse classes) signs)))

(defun in-prepared-package-p (class)
  (let* ((name (class-name class))
         (package (and (symbolp name) (symbol-package name))))
    (and package
         (some (lambda (part) (search part (package-name package))) *prepared-packages*))))

(defun classes-to-prepare (roots)
  "The classes of ROOTS and of the prepared packages with everything below them, and the
superclasses of all these, each one after its superclasses. The second value is a record of them."
  (multiple-value-bind (classes signs) (classes-superclasses-first)
    (let ((wanted (make-hash-table :test 'eq)))
      (flet ((wanted-p (class) (gethash class wanted)))
        (dolist (class classes)
          (when (or (member class roots)
                    (in-prepared-package-p class)
                    (some #'wanted-p (c2mop:class-direct-superclasses class)))
            (setf (gethash class wanted) t)))
        (dolist (class (reverse classes))
          (when (wanted-p class)
            (dolist (superclass (c2mop:class-direct-superclasses class))
              (setf (gethash superclass wanted) t))))
        (let ((prepared (remove-if-not #'wanted-p classes)))
          (values prepared
                  (coerce (loop for class in prepared
                                for (subclasses . layout) = (gethash class signs)
                                collect class
                                collect subclasses
                                collect layout)
                          'simple-vector)))))))

(defun finalize-superclasses (classes)
  "Finalize those of CLASSES that have subclasses, and return all that are finalized then.
A class is left out while one of its superclasses is not defined."
  (let ((ready (make-hash-table :test 'eq))
        (finalized '()))
    (dolist (class classes)
      (when (and (not (typep class 'c2mop:forward-referenced-class))
                 (every (lambda (superclass) (gethash superclass ready))
                        (c2mop:class-direct-superclasses class)))
        (setf (gethash class ready) t)
        (when (and (c2mop:class-direct-subclasses class)
                   (not (c2mop:class-finalized-p class)))
          (c2mop:finalize-inheritance class))
        (when (and (c2mop:class-finalized-p class)
                   (typep class '(or standard-class c2mop:funcallable-standard-class)))
          (push class finalized))))
    (nreverse finalized)))

(defun walk-classes (roots)
  "Prepare the classes and return a record of them, or NIL if there is no sign of a change."
  (multiple-value-bind (classes record) (classes-to-prepare roots)
    (dolist (class (finalize-superclasses classes))
      (assert (typep (c2mop:class-prototype class) class)))
    (and *layout-reader* record)))

(defun prepare-classes (&rest class-names)
  "Finalize the classes of CLIM and all their subclasses that have subclasses themselves, and
do the same for CLASS-NAMES and everything below them.

SBCL finalizes a class when it needs to, and does not wait for the superclasses. A superclass
that comes later makes the layouts of its subclasses invalid until somebody asks for the type
of an instance. If several processes do that at the same time, TYPEP can fail in SBCL. Loading
McCLIM and MAKE-APPLICATION-FRAME call this function. Call it with the names of your own
classes that are not based on classes of CLIM, if several processes use them.

Without CLASS-NAMES this returns at once if no class has changed since the last call."
  (let ((roots (mapcar #'find-class class-names)))
    (unless (and (null roots) (classes-unchanged-p *class-record*))
      (sb-thread:with-mutex (*class-mutex* :timeout 10)
        (when roots
          (walk-classes roots))
        (loop repeat 3
              until (classes-unchanged-p *class-record*)
              do (setf *class-record* (walk-classes '()))
              while *class-record*))))
  (values))
