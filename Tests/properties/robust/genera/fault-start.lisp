(defvar *fault-frame* nil)
(defvar *fault-process* nil)
(defvar *fault-log* '())
(defvar *fault-armed* nil)
(defvar *fault-before* nil)

(defun fault-note (&rest things)
  (push things *fault-log*))

(defun fault-point (site)
  (when (eq site *fault-armed*)
    (setq *fault-armed* nil)
    (error "Injected at ~A" site)))

(defun fault-real-stream (stream)
  (if (typep stream 'clim-internals::standard-encapsulating-stream)
      (fault-real-stream (slot-value stream 'clim-internals::stream))
      stream))

(defun fault-state ()
  (let ((stream (clim:get-frame-pane *fault-frame* 'canvas)))
    (list :recording (clim:stream-recording-p stream)
          :drawing (clim:stream-drawing-p stream)
          :in-history (eq (clim:stream-current-output-record stream)
                          (clim:stream-output-history stream))
          :end-of-line (clim:stream-end-of-line-action stream)
          :view (type-of (clim:stream-default-view stream))
          :table (let ((table (clim:frame-command-table *fault-frame*)))
                   (if (symbolp table) table (clim:command-table-name table)))
          :name (clim:frame-pretty-name *fault-frame*)
          :clipped (not (eq (clim:medium-clipping-region (clim:sheet-medium stream))
                            clim:+everywhere+))
          :identity (clim:identity-transformation-p
                     (clim:medium-transformation (clim:sheet-medium stream)))
          :frames (length (clim:frame-manager-frames (clim:frame-manager *fault-frame*))))))

(defun fault-restart (condition)
  (let ((restarts (compute-restarts condition)))
    (fault-note :signalled (princ-to-string condition)
                :restarts (mapcar #'(lambda (restart)
                                      (list (restart-name restart)
                                            (princ-to-string restart)))
                                  restarts))
    (let ((restart (find 'abort restarts :key #'restart-name)))
      (when restart (invoke-restart restart)))))

(defun fault-display (frame stream)
  (declare (ignore frame))
  (write-string "display" stream)
  (fault-point :display))

(clim:define-application-frame fault-probe ()
  ((answers :initform 0 :accessor fault-answers))
  (:menu-bar nil)
  (:panes (canvas :application :display-function 'fault-display
                               :incremental-redisplay t :scroll-bars nil)
          (interactor :interactor))
  (:layouts (default (clim:vertically () canvas interactor))))

(define-fault-probe-command (com-fault-body :name "Body") ()
  (let ((stream (clim:get-frame-pane clim:*application-frame* 'canvas)))
    (clim:with-output-recording-options (stream :record t :draw nil)
      (clim:with-drawing-options (stream :clipping-region (clim:make-rectangle* 0 0 9 9)
                                         :transformation (clim:make-translation-transformation 3 4))
        (clim:with-new-output-record (stream)
          (fault-point :body))))))

(define-fault-probe-command (com-fault-answer :name "Answer") ()
  (incf (fault-answers clim:*application-frame*)))

(define-fault-probe-command (com-fault-dialog :name "Dialog") ()
  (let ((stream (clim:get-frame-pane clim:*application-frame* 'canvas)))
    (catch 'fault-out
      (clim:accepting-values (stream)
        (clim:accept 'integer :stream stream :prompt "Number" :default 1)
        (throw 'fault-out nil)))
    (fault-note :after-dialog (fault-state))))

(define-fault-probe-command (com-fault-window :name "Window") ()
  (catch 'fault-out
    (clim:accepting-values (*query-io* :own-window t)
      (clim:accept 'integer :stream *query-io* :prompt "Number" :default 1)
      (throw 'fault-out nil)))
  (fault-note :after-window (fault-state)))

(define-fault-probe-command (com-fault-menu :name "Menu") ()
  (catch 'fault-out
    (clim:menu-choose '(1 2) :printer #'(lambda (item stream)
                                          (princ item stream)
                                          (throw 'fault-out nil))))
  (fault-note :after-menu (fault-state)))

(define-fault-probe-command (com-fault-destroy :name "Destroy") ()
  (fault-note :destroying (clim:frame-state clim:*application-frame*))
  (clim:destroy-frame clim:*application-frame*)
  (fault-note :destroyed (clim:frame-state clim:*application-frame*)))

(progn
  (setq *fault-process*
        (process:process-run-function
         "Fault probe frame"
         #'(lambda ()
             (setq *fault-frame*
                   (clim:make-application-frame 'fault-probe
                                                :left 100 :top 80 :width 500 :height 300))
             (handler-bind ((error #'fault-restart))
               (fault-note :returned
                           (multiple-value-list (clim:run-frame-top-level *fault-frame*))
                           (clim:frame-state *fault-frame*))))))
  (process:process-wait-with-timeout
   "Fault probe frame" 1200
   #'(lambda () (and *fault-frame*
                     (eq (clim:frame-state *fault-frame*) :enabled))))
  (sleep 1)
  (setq *fault-before* (fault-state)))
