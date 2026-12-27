(in-package "CL-USER")

(defvar *arguments* (rest sb-ext:*posix-argv*))
(defvar *mode* (intern (string-upcase (or (first *arguments*) "late")) "KEYWORD"))
(defvar *rounds* (parse-integer (or (second *arguments*) "3")))
(defvar *pause* (/ (parse-integer (or (third *arguments*) "2000")) 1d6))
(defvar *threads* (parse-integer (or (fourth *arguments*) "8")))
(defvar *pairs* 40)

(defvar *thread* nil)
(sb-ext:defglobal *events* (list nil))
(sb-ext:defglobal *renewals* (list 0))
(sb-ext:defglobal *failures* (list 0))

(defun note (&rest event)
  (sb-ext:atomic-push (cons *thread* event) (car *events*)))

(defun pause (longest)
  (when (plusp longest)
    (sleep (random longest))))

(defun watch-layouts ()
  (sb-int:encapsulate
   'sb-pcl::%force-cache-flushes 'watch
   (lambda (function class)
     (if (null *thread*)
         (funcall function class)
         (let ((name (class-name class)))
           (note name "wants a new layout")
           (pause *pause*)
           (sb-kernel::with-world-lock ()
             (let ((valid (null (sb-kernel:layout-invalid (sb-pcl::class-wrapper class)))))
               (funcall function class)
               (sb-ext:atomic-incf (car *renewals*))
               (note name (if valid "replaces a valid layout" "replaces an invalid layout"))))))))
  (sb-int:encapsulate
   'sb-pcl::check-wrapper-validity 'watch
   (lambda (function instance)
     (multiple-value-prog1 (funcall function instance)
       (when *thread*
         (pause (/ *pause* 2))))))
  (sb-int:encapsulate
   'sb-pcl::update-gfs-of-class 'watch
   (lambda (function class)
     (when *thread*
       (pause *pause*))
     (funcall function class))))

(defun make-class (name superclass &optional slot)
  (sb-mop:ensure-class name
                       :metaclass 'standard-class
                       :direct-superclasses (and superclass (list superclass))
                       :direct-slots (and slot `((:name ,slot :initargs (,slot))))
                       :direct-default-initargs (and slot `((,slot t ,(constantly t))))))

(defun make-trials ()
  "Return a list of (SUPER SUB INSTANCE-OF-SUB). The last one is NIL in the mode LEAF, where the
threads make it."
  (let* ((base (make-class (gensym "BASE") nil 'slot))
         (pairs (loop repeat *pairs*
                      collect (let ((super (make-class (gensym "SUPER") base)))
                                (list super (make-class (gensym "SUB") super 'other))))))
    (ecase *mode*
      (:late)
      ((:first :leaf)
       (sb-mop:finalize-inheritance base)))
    (loop for (super sub) in pairs
          do (sb-mop:finalize-inheritance super)
          collect (list super sub (if (eq *mode* :leaf) nil (make-instance sub)))
            into trials
          finally (sb-mop:finalize-inheritance base)
                  (return trials))))

(defun tell-failure (trial condition)
  (unless (or (typep condition 'unbound-slot)
              (search "failed AVER" (princ-to-string condition)))
    (error condition))
  (when (= (sb-ext:atomic-incf (car *failures*)) 0)
    (destructuring-bind (super sub instance) trial
      (declare (ignore instance))
      (format t "~&Thread ~D: ~A~%" *thread* condition)
      (loop for (thread name what) in (reverse (car *events*))
            when (member name (list (class-name super) (class-name sub)))
              do (format t "  ~D  ~:[SUB  ~;SUPER~] ~A~%" thread
                         (eq name (class-name super)) what)))))

(defun run-trials (thread trials arrived)
  (let ((*thread* thread)
        (*random-state* (make-random-state t)))
    (loop for trial in trials
          for goal from *threads* by *threads*
          do (sb-ext:atomic-incf (car arrived))
             (loop while (< (car arrived) goal) do (sb-ext:spin-loop-hint))
             (handler-case
                 (destructuring-bind (super sub instance) trial
                   (when (eq *mode* :leaf)
                     (pause *pause*))
                   (let ((instance (or instance (apply #'make-instance sub (list 'slot t)))))
                     (assert (slot-value instance 'other))
                     (assert (typep instance sub))
                     (assert (typep instance super))))
               (error (condition) (tell-failure trial condition))))))

(defun run-round ()
  (setf (car *events*) nil)
  (let ((trials (make-trials))
        (arrived (list 0)))
    (mapc #'sb-thread:join-thread
          (loop for thread from 1 to *threads*
                collect (sb-thread:make-thread #'run-trials
                                               :arguments (list thread trials arrived))))))

(watch-layouts)
(loop repeat *rounds* do (run-round))
(format t "~&SBCL ~A, ~(~A~), ~D threads: ~D failures and ~D new layouts in ~D trials~%"
        (lisp-implementation-version) *mode* *threads*
        (car *failures*) (car *renewals*) (* *rounds* *pairs*))
(sb-ext:exit :code (if (zerop (car *failures*)) 0 1))
