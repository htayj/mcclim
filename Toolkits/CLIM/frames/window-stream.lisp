;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;  (c) copyright 2002 Gilbert Baumann <gbaumann@common-lisp.net>
;;;  (c) copyright 2002 Alexey Dejneka <adejneka>
;;;  (c) copyright 2003 Andy Hefner <ahefner@common-lisp.net>
;;;  (c) copyright 2017 Daniel Kochmanski <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; 29.4.5 Creating a Standalone CLIM Window
;;;

(in-package #:clim-internals)

(defclass window-stream (clim-stream-pane)
  ())

(define-application-frame a-window-stream (standard-application-frame
                                           standard-encapsulating-stream
                                           standard-extended-input-stream
                                           fundamental-character-output-stream)
  ((initargs :initform '()
             :initarg :initargs)
   (reader :initform nil
           :initarg :reader
           :documentation "The top level sheet whose process reads the events of this frame, or NIL.")
   (loop-running-p :initform nil
                   :documentation "Whether the frame has an event loop of its own that runs now.")
   stream
   pane)
  (:pane
   (with-slots (initargs stream pane) *application-frame*
     (multiple-value-setq (pane stream)
       (apply #'make-clim-stream-pane :name 'a-window-stream-pane
                                      :display-time nil
                                      :type 'window-stream
                                      :height 400 :width 700
                                      initargs))
     pane)))

(defmethod frame-event-queue ((frame a-window-stream))
  (if-let ((reader (slot-value frame 'reader)))
    (sheet-event-queue reader)
    (call-next-method)))

(defmethod frame-events-read-p ((frame a-window-stream))
  (with-slots (reader loop-running-p) frame
    (if reader
        (frame-events-read-p (pane-frame reader))
        loop-running-p)))

(defun find-reader (input-buffer frame-manager)
  "The top level sheet of the frame with INPUT-BUFFER, if FRAME-MANAGER has one."
  (when-let ((frame (find-if (lambda (frame)
                               (and (typep frame 'standard-application-frame)
                                    (eq (frame-input-buffer frame) input-buffer)))
                             (frame-manager-frames frame-manager))))
    (frame-top-level-sheet frame)))

;;; The label of a pane is a pane around it. That of a window of its own is its title too.

(defun window-label-pane (window)
  (loop for pane = (sheet-parent window) then (sheet-parent pane)
        while (typep pane '(or viewport-pane scroller-pane label-pane))
        when (typep pane 'label-pane)
          return pane))

(defun window-title-frame (window)
  (when (typep window '(or window-stream top-level-sheet-pane))
    (pane-frame window)))

(defun window-label (window)
  "The text of the option :LABEL that WINDOW was made with, or the title of a window, or NIL."
  (if-let ((pane (window-label-pane window)))
    (clime:label-pane-label pane)
    (when-let ((frame (window-title-frame window)))
      (frame-pretty-name frame))))

(defun (setf window-label) (label window)
  "Show LABEL. A picture leaves the title alone. Nothing happens if WINDOW has no place for a label, as always on Genera."
  (let ((pane (window-label-pane window))
        (frame (window-title-frame window)))
    (when (and pane (not (equal label (clime:label-pane-label pane))))
      (setf (clime:label-pane-label pane) label))
    (when (and frame (not (label-picture-size label)))
      (let ((title (label-text label)))
        (unless (equal title (frame-pretty-name frame))
          (setf (frame-pretty-name frame) title)))))
  label)

(defmethod close ((stream window-stream) &key abort)
  (declare (ignore abort))
  (when-let* ((frame (pane-frame stream))
              (fm (frame-manager frame)))
    (disown-frame fm frame)
    (let ((sheet (frame-top-level-sheet frame)))
      (unless (slot-value frame 'reader)
        (event-unread sheet (make-instance 'lambda-event
                                           :sheet sheet
                                           :thunk (lambda () (frame-exit frame)))))))
  (when (next-method-p)
    (call-next-method)))

;;; The process of the stream reads events without running the frame. If a caller reads them, its own
;;; frame reports the lost port.
(defmethod end-frame-with-port ((frame a-window-stream) condition)
  (when (frame-manager frame)
    (if (and condition (null (slot-value frame 'reader)))
        (let ((sheet (frame-top-level-sheet frame)))
          (disown-frame (frame-manager frame) frame)
          (event-unread sheet (make-instance 'lambda-event
                                             :sheet sheet
                                             :thunk (lambda ()
                                                      (frame-terminated frame condition)
                                                      (frame-exit frame)))))
        (close (encapsulating-stream-stream frame))))
  nil)

(defun open-window-stream (&rest args
                           &key port left top right bottom width height foreground background
                                text-style vertical-spacing end-of-line-action end-of-page-action
                                output-record draw record (initial-cursor-visibility :off)
                                text-margin save-under input-buffer scroll-bars borders label
                           &allow-other-keys)
  (declare (ignore foreground background text-style vertical-spacing end-of-line-action
                   end-of-page-action output-record draw record text-margin save-under scroll-bars
                   borders))
  (setf port (or port (find-port)))
  ;; Input buffers in the spec are not well defined for panes but at least we
  ;; know that they are vectors while event queues are deliberately
  ;; unspecified. OPEN-WINDOW-STREAM description is fudged in this regard by
  ;; allowing to specify input-buffer as either. -- jd 2019-06-21
  (with-keywords-removed
      (args (:port :left :top :right :bottom :width :height :input-buffer
             :initial-cursor-visibility))
    (let* ((fm (find-frame-manager :port port))
           (frame (apply #'make-application-frame 'a-window-stream
                         :frame-manager fm
                         :pretty-name (if (or (null label) (label-picture-size label)) "McCLIM Window" label)
                         :left left
                         :top top
                         :right right
                         :bottom bottom
                         :width width
                         :height height
                         :initargs args
                         :reader (and input-buffer (find-reader input-buffer fm))
                         (if (null input-buffer)
                             '()
                             (list :frame-input-buffer input-buffer)))))
      ;; Adopt and enable the pane
      (when (eq (frame-state frame) :disowned)
        (adopt-frame fm frame))
      (setf (cursor-visibility (stream-text-cursor (encapsulating-stream-stream frame)))
            initial-cursor-visibility)
      (unless (or (eq (frame-state frame) :enabled)
                  (eq (frame-state frame) :shrunk))
        (enable-frame frame))
      ;; Start a new thread to run the event loop, if necessary.
      (let ((*application-frame* frame))
        (stream-set-input-focus (encapsulating-stream-stream frame)))
      (when *multiprocessing-p*
        (unless input-buffer
          (redisplay-frame-panes frame :force-p t)
          (clim-sys:make-process (lambda ()
                                   (let ((*application-frame* frame))
                                     (letf (((slot-value frame 'loop-running-p) t))
                                       (standalone-event-loop))))
                                 :name "Window Stream event loop")))
      (encapsulating-stream-stream frame))))

(defun standalone-event-loop ()
  "An simple event loop for applications that want all events to be handled by
 handle-event methods, which also handles FRAME-EXIT."
  (with-application-frame (frame)
    (block nil
      (handler-bind ((frame-exit (lambda (condition)
                                   (when (eq (frame-exit-frame condition) frame)
                                     (return)))))
        (when-let* ((sheet (frame-top-level-sheet frame))
                    (queue (sheet-event-queue sheet)))
          ;; QUEUE-READ in single-process mode calls PROCESS-NEXT-EVENT itself.
          (loop (force-frame-output frame)
                (let ((event (queue-read queue)))
                  (handle-event (event-sheet event) event))))))
    (when-let ((fm (frame-manager frame)))
      (disown-frame fm frame))))

(defmethod invoke-with-output-to-drawing-stream (continuation backend (window null) &rest args)
  (let* ((port (find-port :server-path backend))
         (window (apply #'open-window-stream :port port :input-buffer nil args)))
    (multiple-value-prog1 (funcall continuation window)
      (finish-output window))))
