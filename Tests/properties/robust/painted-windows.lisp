(cl:in-package #:clim-properties)

;;; A window that goes while another process paints it

(defclass gated-pane (climi::basic-pane)
  ((painter :initform nil :accessor gated-painter)))

(defmethod handle-repaint ((pane gated-pane) region)
  (declare (ignore region))
  (let ((painter (shiftf (gated-painter pane) nil)))
    (when painter
      (funcall painter))))

(defvar *painted-windows* (make-hash-table :weakness :key :synchronized t)
  "What happened to each window under test, the last first.")

(defmethod climi::destroy-mirror :before
    ((port mcclim-null::null-port) (sheet climi::top-level-sheet-pane))
  (when (nth-value 1 (gethash sheet *painted-windows*))
    (push :destroyed (gethash sheet *painted-windows*))))

(define-application-frame gated-frame () ()
  (:menu-bar nil)
  (:pane (make-pane 'gated-pane :width 50 :height 50)))

(defproperty robust.window-stays-while-it-is-painted
    ((way (gen-member :disown-frame :destroy-port)) (painter (gen-member :draws :hangs)))
    (:suite :mcclim.properties.robust :cost :heavy)
  "The mirror is destroyed after the repaint. The end does not wait so long for a repaint that hangs,
That one destroys it then, unless the connection has gone with the port."
  (classify (list way painter))
  (with-ending-port (port manager)
    (let* ((frame (make-application-frame 'gated-frame :frame-manager manager))
           (inside (sb-thread:make-semaphore))
           (gate (sb-thread:make-semaphore))
           (window nil))
      (enable-frame frame)
      (setf window (frame-top-level-sheet frame)
            (gethash window *painted-windows*) '()
            (gated-painter (frame-panes frame))
            (lambda ()
              (sb-thread:signal-semaphore inside)
              (ecase painter
                (:draws (loop repeat 50
                              while (sheet-mirror window)
                              do (sleep 1/100)))
                (:hangs (sb-thread:wait-on-semaphore gate :timeout 20)))
              (push :painted (gethash window *painted-windows*))))
      (let ((process (start-own-process (lambda ()
                                          (repaint-sheet window +everywhere+)
                                          :painted)))
            (start nil))
        (holds (sb-thread:wait-on-semaphore inside :timeout 20) "nothing was painted")
        (setf start (ending-now))
        (ecase way
          (:disown-frame (disown-frame manager frame))
          (:destroy-port (destroy-port port)))
        (holds (< (- (ending-now) start) 8) "the end waits for the repaint")
        (holds (null (sheet-mirror window)))
        (sb-thread:signal-semaphore gate)
        (holds (eq :painted (ending-join process)))
        (holds (equal (if (and (eq painter :hangs) (eq way :destroy-port))
                          '(:painted)
                          '(:painted :destroyed))
                      (reverse (gethash window *painted-windows*)))
               "the mirror went during the repaint, or never")))))

(define-planted-defect robust.mirrors-go-during-a-repaint
    (:suite :mcclim.properties.robust :function climi::call-between-repaints)
  (lambda (sheet function)
    (declare (ignore sheet))
    (funcall function)
    t))

(define-planted-defect robust.mirrors-in-use-stay-for-ever
    (:suite :mcclim.properties.robust :function climi::destroy-left-mirrors)
  (lambda (sheet)
    (declare (ignore sheet))))

(define-regression robust.window-stays-while-it-is-painted.disowned
    robust.window-stays-while-it-is-painted :disown-frame :draws)

(define-regression robust.window-stays-while-it-is-painted.port-destroyed
    robust.window-stays-while-it-is-painted :destroy-port :draws)

(define-regression robust.window-stays-while-it-is-painted.disowned-and-hangs
    robust.window-stays-while-it-is-painted :disown-frame :hangs)

(define-regression robust.window-stays-while-it-is-painted.port-destroyed-and-hangs
    robust.window-stays-while-it-is-painted :destroy-port :hangs)
