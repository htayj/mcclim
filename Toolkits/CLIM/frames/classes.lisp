(in-package "CLIM-INTERNALS")

(defparameter *prepared-packages* '("CLIM" "SILICA" "SPATIAL-TREES")
  "Parts of the names of the packages whose classes PREPARE-CLASSES prepares.")

(defvar *class-mutex* (sb-thread:make-mutex :name "preparing classes"))

(defun classes-superclasses-first ()
  "Every class below STANDARD-OBJECT and its superclasses, each one after its superclasses."
  (let ((below (make-hash-table :test 'eq))
        (seen (make-hash-table :test 'eq))
        (classes '()))
    (labels ((descend (class)
               (unless (gethash class below)
                 (setf (gethash class below) t)
                 (mapc #'descend (c2mop:class-direct-subclasses class))))
             (visit (class)
               (unless (gethash class seen)
                 (setf (gethash class seen) t)
                 (mapc #'visit (c2mop:class-direct-superclasses class))
                 (push class classes))))
      (descend (find-class 'standard-object))
      (loop for class being each hash-key of below do (visit class)))
    (nreverse classes)))

(defun in-prepared-package-p (class)
  (let* ((name (class-name class))
         (package (and (symbolp name) (symbol-package name))))
    (and package
         (some (lambda (part) (search part (package-name package))) *prepared-packages*))))

(defun classes-to-prepare (roots)
  "The classes of ROOTS and of the prepared packages with everything below them, and the
superclasses of all these, each one after its superclasses."
  (let ((classes (classes-superclasses-first))
        (wanted (make-hash-table :test 'eq)))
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
      (remove-if-not #'wanted-p classes))))

(defun finalize-superclasses (classes)
  "Finalize those of CLASSES that have subclasses, and return all that are finalized then."
  (let ((ready (make-hash-table :test 'eq)))
    (loop for class in classes
          for supers-ready = (every (lambda (superclass) (gethash superclass ready))
                                    (c2mop:class-direct-superclasses class))
          when (and supers-ready
                    (not (typep class 'c2mop:forward-referenced-class)))
            do (setf (gethash class ready) t)
               (when (and (c2mop:class-direct-subclasses class)
                          (not (c2mop:class-finalized-p class)))
                 (c2mop:finalize-inheritance class))
               and when (and (c2mop:class-finalized-p class)
                             (typep class '(or standard-class
                                            c2mop:funcallable-standard-class)))
                     collect class)))

(defun prepare-classes (&rest class-names)
  "Finalize the classes of CLIM and all their subclasses that have subclasses themselves, and
do the same for CLASS-NAMES and everything below them.

SBCL finalizes a class when it needs to, and does not wait for the superclasses. A superclass
that comes later makes the layouts of its subclasses invalid until somebody asks for the type
of an instance. If several processes do that at the same time, TYPEP can fail in SBCL. Loading
McCLIM and MAKE-APPLICATION-FRAME call this function. Call it with the names of your own
classes that are not based on classes of CLIM, if several processes use them."
  (sb-thread:with-mutex (*class-mutex* :timeout 10)
    (dolist (class (finalize-superclasses (classes-to-prepare (mapcar #'find-class class-names))))
      (assert (typep (c2mop:class-prototype class) class))))
  (values))
