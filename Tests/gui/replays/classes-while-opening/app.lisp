(in-package "CLIM-USER")

(defvar *failures* 0)
(defvar *renewed* (list '()))
(defvar *watched* nil)

(defun check (what classes)
  (gui-log:note "~A ~D~{ ~A~}" what (length classes) classes)
  (when classes
    (incf *failures*)))

(defun invalid-p (class)
  (sb-kernel:layout-invalid
   (sb-kernel:classoid-layout (sb-kernel:layout-classoid (sb-pcl::class-wrapper class)))))

(defun unprepared-classes ()
  (loop for class in (climi::classes-to-prepare '())
        when (if (c2mop:class-finalized-p class)
                 (invalid-p class)
                 (c2mop:class-direct-subclasses class))
          collect (class-name class)))

(sb-int:encapsulate 'sb-pcl::%force-cache-flushes 'watch
                    (lambda (function class)
                      (when *watched*
                        (sb-ext:atomic-push (class-name class) (car *renewed*)))
                      (funcall function class)))

(unless (find-package "MCCLIM-SDL2")
  (check "UNPREPARED AFTER LOADING" (unprepared-classes)))

(define-application-frame host () ()
  (:menu-bar t)
  (:pane :application)
  (:geometry :left 0 :top 0 :width 200 :height 100))

(define-host-command (com-leave :menu "Leave") ()
  (frame-exit *application-frame*))

(defclass late-pane (application-pane) ((late :initform nil)))
(defclass middle-pane (late-pane) ())
(defclass leaf-pane (middle-pane) ())
(mapc #'c2mop:finalize-inheritance (mapcar #'find-class '(leaf-pane middle-pane late-pane)))

(define-application-frame guest () ()
  (:menu-bar nil)
  (:pane (scrolling () (make-pane 'leaf-pane)))
  (:geometry :left 300 :top 0 :width 200 :height 100))

(defun open-and-close (manager gate)
  (loop until (car gate) do (sb-thread:thread-yield))
  (handler-case
      (progn (destroy-frame (make-application-frame 'guest :frame-manager manager :enable t))
             nil)
    (error (condition) (substitute #\Space #\Newline (princ-to-string condition)))))

(defun open-at-once (manager count)
  (let* ((gate (list nil))
         (threads (loop repeat count
                        collect (sb-thread:make-thread #'open-and-close
                                                       :arguments (list manager gate)))))
    (setf (car gate) t)
    (remove nil (mapcar #'sb-thread:join-thread threads))))

(define-host-command (com-open :menu "Open") ()
  (let ((manager (frame-manager *application-frame*)))
    (sb-thread:make-thread
     (lambda ()
       (check "UNPREPARED BEFORE THE THREADS" (unprepared-classes))
       (setf *watched* t)
       (let ((errors (open-at-once manager 4)))
         (setf *watched* nil)
         (check "ERRORS" errors))
       (check "RENEWED WHILE OPENING" (remove-duplicates (car *renewed*)))
       (gui-log:note "OPENED")))))

(run-frame-top-level (make-application-frame 'host))
(gui-log:note "HOST ENDED")

(gui-log:leave :code (if (zerop *failures*) 0 1))
