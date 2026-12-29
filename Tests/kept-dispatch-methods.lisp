;;; In a fresh Lisp with the kept dispatch code: methods that a program adds to a function of
;;; the lists run, whether they come before the first window or after it.

(in-package "CLIM-USER")

(defclass own-pane (application-pane) ())
(defclass own-rack (vrack-pane) ())

(define-application-frame own-panes () ()
  (:menu-bar nil)
  (:panes (own (make-pane 'own-pane :width 200 :height 100)))
  (:layouts (default (make-pane 'own-rack :contents (list own)))))

(defvar *called* '())

(defun note-call (when pane)
  (pushnew (list when (type-of pane)) *called* :test #'equal))

(defun open-own-panes (port)
  "Open and close a window, and return the methods that ran."
  (setf *called* '())
  (let* ((manager (find-frame-manager :port port))
         (frame (make-application-frame 'own-panes :frame-manager manager)))
    (enable-frame frame)
    (redisplay-frame-panes frame :force-p t)
    (destroy-frame frame))
  *called*)

(defun kept-for-compose-space-p ()
  (loop for generator being the hash-values
          of (symbol-value (climi::pcl-symbol "*FGENS*")) using (hash-key key)
        thereis (and (eq (climi::call-pcl "FGEN-SYSTEM" generator) 'climi::mcclim)
                     (member 'compose-space (alexandria:flatten key)))))

(defun check-methods-of-programs (backend)
  (setf clim-sys:*multiprocessing-p* nil)
  (assert (kept-for-compose-space-p) () "The code for COMPOSE-SPACE was not loaded")
  (eval '(defmethod compose-space :around ((pane own-pane) &key width height)
          (declare (ignore width height))
          (note-call :before-the-window pane)
          (call-next-method)))
  (let ((port (find-port :server-path (list backend))))
    (assert (equal '((:before-the-window own-pane)) (open-own-panes port)))
    (eval '(defmethod compose-space :around ((pane own-rack) &key width height)
            (declare (ignore width height))
            (note-call :after-the-window pane)
            (call-next-method)))
    (let ((called (open-own-panes port)))
      (assert (null (set-exclusive-or '((:before-the-window own-pane) (:after-the-window own-rack))
                                      called :test #'equal))
              () "After the first window these methods ran: ~S" called)))
  (format t "~&PASS: methods of a program before and after the first window, ~(~A~)~%" backend)
  t)
