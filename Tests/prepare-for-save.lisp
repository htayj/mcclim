(in-package #:clim-user)

(defun image-state ()
  (list (copy-list climi::*all-ports*)
        (sb-thread:list-all-threads)
        (directory #p"/proc/self/fd/*" :resolve-symlinks nil)
        (copy-list sb-alien::*shared-objects*)
        (copy-tree *default-server-path*) *default-frame-manager*
        *default-text-style* *undefined-text-style*
        (alexandria:hash-table-alist climi::*command-tables*)))

(defun check-null-preparation ()
  (let ((samples 0))
    (sb-int:encapsulate 'climi::display-sample-frame 'count
                        (lambda (function frame)
                          (funcall function frame)
                          (incf samples)))
    (unwind-protect
         (let ((before (image-state)))
           (dotimes (i 2)
             (clime:prepare-for-save)
             (assert (= samples (* 2 (1+ i))))
             (assert (equal before (image-state)))))
      (sb-int:unencapsulate 'climi::display-sample-frame 'count))
    (assert (sb-mop:class-finalized-p (find-class 'application-pane)))
    (assert (sb-mop:class-finalized-p (find-class 'text-field-pane)))))

(defun display-ready-window (frame pane)
  (declare (ignore frame))
  (write-line "Ready" pane))

(mcclim-sdl2::define-sdl2-request image-ping (token)
  (assert (mcclim-sdl2::sdl2-thread-p))
  token)

(defun check-visible (frame)
  (redisplay-frame-panes frame)
  (finish-output (frame-standard-output frame))
  (uiop:run-program '("xdotool" "search" "--sync" "--onlyvisible" "--name" "Ready window"))
  (let* ((sheet (frame-top-level-sheet frame))
         (done nil)
         (event (make-instance 'climi::lambda-event :sheet sheet :thunk (lambda () (setf done t)))))
    (queue-event sheet event)
    (loop for next = (event-read-with-timeout sheet :timeout 5)
          do (assert next)
          until (eq event next))
    (handle-event sheet event)
    (assert done)))

(define-application-frame ready-window () ()
  (:menu-bar nil)
  (:pane :application :display-function 'display-ready-window)
  (:geometry :width 300 :height 200)
  (:top-level (check-visible)))

(defvar *painted-classes* nil)
(defvar *after-restart* nil)

(defun display-program (frame pane)
  (write-line "Program" pane)
  (pushnew (class-name (class-of frame)) *painted-classes*)
  (when *after-restart*
    (let ((sheet (frame-top-level-sheet frame)))
      (queue-event sheet (make-instance 'climi::lambda-event :sheet sheet
                                         :thunk (lambda () (frame-exit frame)))))))

(define-application-frame program-window () ()
  (:menu-bar nil)
  (:panes (output :application :display-function 'display-program)
          (input :interactor))
  (:layouts (default (vertically () output input)))
  (:geometry :width 300 :height 200))

(defvar *program-starts* 0)

(defmethod run-frame-top-level :before ((frame program-window) &key)
  (incf *program-starts*))

(define-application-frame other-program-window () ()
  (:menu-bar nil)
  (:pane :application :display-function 'display-program)
  (:geometry :width 300 :height 200))

(define-application-frame button-window () ()
  (:menu-bar nil)
  (:pane :push-button :label "Button")
  (:geometry :width 300 :height 200))

(defun ignore-input (frame)
  (loop until (climi::frame-ended-p frame) do (sleep 1/100)))

(define-application-frame busy-window () ()
  (:menu-bar nil)
  (:pane :application)
  (:geometry :width 300 :height 200)
  (:top-level (ignore-input)))

(defun expect-preparation-error (text &rest args)
  (let ((before (image-state))
        (condition (handler-case (progn (apply #'clime:prepare-for-save args) nil)
                     (error (c) c))))
    (assert (and condition (search text (princ-to-string condition) :test #'char-equal))
            () "Expected an error mentioning ~A, got ~A" text condition)
    (assert (equal before (image-state)))))

(defun check-preparation (backend)
  (let ((path (list backend))
        (threads (sb-thread:list-all-threads))
        (default *default-server-path*)
        (manager *default-frame-manager*))
    (clime:prepare-for-save :server-path path)
    (climb:with-port (port :null)
      (assert (member port climi::*all-ports*))
      (expect-preparation-error "open port" :server-path path))
    (let ((climi::*preparation-timeout* 1))
      (expect-preparation-error "Timed out" :server-path path :frame-class 'busy-window))
    (clime:prepare-for-save :server-path path :frame-class 'button-window)
    (dolist (classes '(program-window (other-program-window program-window)))
      (setf *painted-classes* nil *program-starts* 0)
      (clime:prepare-for-save :server-path path :frame-class classes)
      (assert (= *program-starts* 1))
      (assert (alexandria:set-equal (alexandria:ensure-list classes) *painted-classes*)))
    (assert (null climi::*all-ports*))
    (assert (eq default *default-server-path*))
    (assert (eq manager *default-frame-manager*))
    (assert (null (set-difference (sb-thread:list-all-threads) threads)))))

(defun check-window (backend)
  (assert (null climi::*all-ports*))
  (let ((port (find-port :server-path (list backend))))
    (unwind-protect
         (dotimes (i 2)
           (when (eq backend :sdl2)
             (let ((token (gensym)))
               (assert (eq token (image-ping token :synchronize 5)))))
           (run-frame-top-level (make-application-frame 'ready-window :pretty-name "Ready window")
                                :port port))
      (destroy-port port)))
  (assert (null climi::*all-ports*)))

(defvar *opened-in-hook* nil)

(defun check-startup (when)
  (when (equal (uiop:getenv "MCCLIM_TEST_HOOK") when)
    (check-window :sdl2)
    (setf *opened-in-hook* when)))

(defun early-restart () (check-startup "early"))
(defun late-restart () (check-startup "late"))
(push 'late-restart sb-ext:*init-hooks*)

(defun call-counting-compilations (function)
  "What SBCL compiles for generic functions and constructors while FUNCTION runs."
  (let ((compiled '())
        (lock (sb-thread:make-mutex)))
    (sb-int:encapsulate 'sb-pcl::pcl-compile 'count
                        (lambda (compile expression &rest args)
                          (let ((callers (sb-debug:list-backtrace :count 40)))
                            (sb-thread:with-mutex (lock)
                              (push (cons expression callers) compiled)))
                          (apply compile expression args)))
    (unwind-protect (funcall function)
      (sb-int:unencapsulate 'sb-pcl::pcl-compile 'count))
    (reverse compiled)))

(defun print-compilation (compilation)
  (let ((*print-length* 5) (*print-level* 3) (*print-pretty* nil))
    (format t "Compiled: ~A~%" (first compilation))
    (loop for caller in (rest compilation)
          for text = (prin1-to-string caller)
          when (or (search "GENERIC-FUNCTION" text) (search "CLIM" text))
            do (format t "  ~A~%" (subseq text 0 (min 160 (length text))))
            and count t into printed
          until (eql printed 5))))

(defun open-program-window (backend)
  (let ((port (find-port :server-path (list backend))))
    (unwind-protect
         (run-frame-top-level (make-application-frame 'program-window) :port port)
      (destroy-port port))))

(defun check-nothing-compiled (backend)
  "The program has prepared this window, so opening it finds everything compiled."
  (uiop:run-program (list "xdotool" "mousemove" "--sync"
                          "60" (if (uiop:getenvp "MCCLIM_TEST_POINTER_OUTSIDE") "600" "60")))
  (let ((compiled (call-counting-compilations (lambda () (open-program-window backend)))))
    (mapc #'print-compilation compiled)
    (assert (null compiled) ()
            "The first window with ~A compiled ~D functions" backend (length compiled))))

(defun check-program-restart (backend)
  (assert (equal *painted-classes* '(program-window)))
  (setf *after-restart* t *painted-classes* nil)
  (check-nothing-compiled backend)
  (assert (equal *painted-classes* '(program-window)))
  (assert (null climi::*all-ports*)))

(defun check-restart (backend)
  (let ((hook (uiop:getenvp "MCCLIM_TEST_HOOK")))
    (assert (equal hook *opened-in-hook*))
    (unless hook (check-window backend)))
  (when *painted-classes*
    (assert (member 'program-window *painted-classes*))
    (setf *after-restart* t *painted-classes* nil)
    (open-program-window backend)
    (assert (equal *painted-classes* '(program-window)))
    (assert (null climi::*all-ports*))))

(defun class-walks ()
  "How many times CLIME:PREPARE-CLASSES looks at every class."
  (let ((walks 0))
    (sb-int:encapsulate 'climi::walk-classes 'count
                        (lambda (function roots)
                          (incf walks)
                          (funcall function roots)))
    (unwind-protect (clime:prepare-classes)
      (sb-int:unencapsulate 'climi::walk-classes 'count))
    walks))

(defun check-classes ()
  "The record of the classes that was saved is still right, and sees a class defined now."
  (assert (= 0 (class-walks)))
  (dolist (class (climi::classes-to-prepare '()))
    (assert (sb-mop:class-finalized-p class))
    (assert (not (sb-kernel:layout-invalid
                  (sb-kernel:classoid-layout
                   (sb-kernel:layout-classoid (sb-pcl::class-wrapper class)))))))
  (sb-mop:ensure-class 'pane-after-restart :direct-superclasses '(application-pane))
  (assert (plusp (class-walks)))
  (assert (sb-mop:class-finalized-p (find-class 'pane-after-restart)))
  (assert (= 0 (class-walks))))

(defun check-headless ()
  (assert (null climi::*all-ports*))
  (check-classes)
  (sb-int:encapsulate 'climi::display-sample-frame 'headless
    (lambda (&rest args)
      (declare (ignore args))
      (error "Started preparation before checking the server path.")))
  (unwind-protect
       (dolist (path '((:clx-ttf) (:sdl2)))
         (expect-preparation-error "display" :server-path path))
    (sb-int:unencapsulate 'climi::display-sample-frame 'headless))
  (assert (zerop (sdl2-ffi.functions:sdl-was-init 0)))
  (assert (zerop (hash-table-count sdl2::*user-events*)))
  (assert (gethash :clim-image-ping sdl2::*user-event-codes*))
  (let ((next (sdl2-ffi.functions:sdl-register-events 1)))
    (maphash (lambda (name code)
               (assert (< code next))
               (assert (eq name (gethash code sdl2::*user-event-types*))))
             sdl2::*user-event-codes*)))
