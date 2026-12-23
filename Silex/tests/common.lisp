(defpackage "SILEX/TESTS"
  (:use "CLIM-LISP" "CLIM" "CLIM-EXTENSIONS"))
(in-package "SILEX/TESTS")

(5am:in-suite* :silex)

(defun run-tests ()
  (5am:run! :silex))

(defmacro ist (test &body body)
  (when (constantp test)
    (setf test `(not (null ,test))))
  `(let ((^it (progn ,@body)))
     (5am:is ,test)
     ^it))

;; (defmacro ev (form event-type)
;;   `(let ((^it ,form))
;;      (assert ,test)
;;      ^it))

(defun true (x)
  (not (null x)))


;;; This special-tailored sheet is used to test event flow. We mute all output.
;;; Tests are executed against the null backend so they can run headless.

(defclass test-sheet (;; only input
                      standard-sheet-input-mixin
                      sheet-mute-repainting-mixin
                      sheet-mute-output-mixin
                      ;; normal scaffolding
                      sheet-identity-transformation-mixin
                      sheet-parent-mixin
                      sheet-leaf-mixin
                      top-level-sheet-mixin
                      mirrored-sheet-mixin
                      basic-sheet)
  ())

(defmacro with-test-port ((port-var sheet-var) &body body)
  `(flet ((open-sheet (port)
            (let ((sheet (make-instance 'test-sheet))
                  (graft (find-graft :port port)))
              (sheet-adopt-child graft sheet)
              (climb:enable-mirror port sheet)
              sheet))
          (kill-sheet (sheet)
            (sheet-disown-child (graft sheet) sheet)))
     (let* ((,port-var (clim:find-port :server-path '(:null)))
            (,sheet-var (open-sheet ,port-var)))
       (unwind-protect (progn ,@body)
         (kill-sheet ,sheet-var)
         (destroy-port ,port-var)))))

;;; Events for degrafted sheets

(defclass event-log-sheet (test-sheet)
  ((handled :initform '() :accessor handled-events)))

(defmethod handle-event ((sheet event-log-sheet) event)
  (push event (handled-events sheet)))

(defun handled-after-degraft-p (make-event)
  (let* ((port (find-port :server-path '(:null)))
         (graft (find-graft :port port))
         (sheet (make-instance 'event-log-sheet)))
    (unwind-protect
         (progn
           (sheet-adopt-child graft sheet)
           (let ((event (funcall make-event sheet)))
             (queue-event sheet event)
             (sheet-disown-child graft sheet)
             (let ((queued (climi::queue-read-no-hang (climi::sheet-event-queue sheet))))
               (5am:is (eq event queued))
               (handle-event (event-sheet queued) queued)
               (not (null (member event (handled-events sheet)))))))
      (destroy-port port))))


(5am:def-test degraft.display-events ()
  "Events that report display activity are ignored once the sheet is degrafted."
  (flet ((make (class &rest initargs)
           (lambda (sheet)
             (apply #'make-instance class :sheet sheet initargs))))
    (dolist (make-event (list (make 'pointer-motion-event :x 1 :y 1)
                              (make 'pointer-enter-event :x 1 :y 1)
                              (make 'pointer-exit-event :x 1 :y 1)
                              (make 'pointer-button-press-event
                                    :x 1 :y 1 :button +pointer-left-button+)
                              (make 'key-press-event
                                    :key-name :a :key-character #\a :key-code 0)
                              (make 'window-repaint-event :region +everywhere+)
                              (make 'window-configuration-event
                                    :region (make-rectangle* 0 0 10 10))
                              (make 'climb:window-unmap-event :region nil)
                              (make 'window-manager-delete-event)
                              (make 'climb:window-manager-focus-event)))
      (5am:is (null (handled-after-degraft-p make-event))))))

(5am:def-test degraft.client-events ()
  "Events created by the client are handled even if the sheet is degrafted."
  (flet ((make (class &rest initargs)
           (lambda (sheet)
             (apply #'make-instance class :sheet sheet initargs))))
    (dolist (make-event (list (make 'timer-event)
                              (make 'climi::lambda-event :thunk (constantly nil))
                              (make 'climi::selection-abort-event
                                    :request nil :failure :degrafted)))
      (5am:is (true (handled-after-degraft-p make-event))))))

(5am:def-test degraft.unmap-top-level ()
  "A queued unmap event does not reach the mirror of a degrafted sheet."
  (let* ((port (find-port :server-path '(:null)))
         (graft (find-graft :port port))
         (sheet (make-instance 'climi::top-level-sheet-pane :frame nil)))
    (unwind-protect
         (progn
           (sheet-adopt-child graft sheet)
           (queue-event sheet (make-instance 'climb:window-unmap-event
                                             :sheet sheet :region nil))
           (sheet-disown-child graft sheet)
           (5am:finishes
             (handle-event sheet (climi::queue-read-no-hang
                                  (climi::sheet-event-queue sheet)))))
      (destroy-port port))))
