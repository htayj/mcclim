(cl:in-package #:clim-properties)

(define-planted-defect robust.grab-outlives-errors
    (:suite :mcclim.properties.robust :function climi::invoke-with-pointer-grabbed)
  (lambda (function port sheet &key pointer multiple-window)
    (let* ((port (or port (port sheet)))
           (pointer (or pointer (port-pointer port))))
      (climi::port-grab-pointer port pointer sheet :multiple-window multiple-window)
      (multiple-value-prog1 (funcall function)
        (climi::port-ungrab-pointer port pointer sheet)))))

(define-planted-defect robust.refused-grab-is-noted
    (:suite :mcclim.properties.robust
     :method (climi::port-grab-pointer :around (climi::basic-port t t)))
  (lambda (port pointer sheet &rest arguments)
    (handler-bind ((error (lambda (condition)
                            (declare (ignore condition))
                            (setf (climi::port-grabbed-sheet port) sheet))))
      (apply #'call-original port pointer sheet arguments))))

(define-planted-defect robust.motion-ends-grab
    (:suite :mcclim.properties.robust
     :method (climi::track-event (climi::tracking-pointer-state pointer-motion-event t t)))
  (lambda (state event x y)
    (let ((sheet (climi::tracked-sheet state)))
      (climi::port-ungrab-pointer (port sheet) (port-pointer (port sheet)) sheet))
    (call-original state event x y)))

(define-planted-defect robust.menus-outlive-their-use
    (:suite :mcclim.properties.robust
     :method (disown-frame (climi::standard-frame-manager climi::menu-frame)))
  (lambda (manager frame)
    (declare (ignore manager))
    (disable-frame frame)))

(define-planted-defect robust.pointer-cursors-outlive-their-windows
    (:suite :mcclim.properties.robust :method (destroy-mirror :after (climi::basic-port t)))
  (lambda (port sheet)
    (declare (ignore port sheet))))

(define-planted-defect robust.margins-outlive-errors
    (:suite :mcclim.properties.robust :function climi::invoke-with-temporary-page)
  (lambda (stream function &key margins (move-cursor t))
    (declare (ignore move-cursor))
    (let ((old (climi::stream-text-margins stream)))
      (setf (climi::stream-text-margins stream) margins)
      (multiple-value-prog1 (funcall function stream)
        (setf (climi::stream-text-margins stream) old)))))

(define-planted-defect robust.cleared-panes-keep-pixels
    (:suite :mcclim.properties.robust
     :method (climi::stream-clear-output-history (climi::standard-output-recording-stream)))
  (lambda (stream)
    (clear-output-record (stream-output-history stream))))

(define-planted-defect robust.ports-are-never-forgotten
    (:suite :mcclim.properties.robust :function climi::forget-port)
  (lambda (port)
    (declare (ignore port))))

(define-planted-defect robust.skipped-panes-end-the-frame
    (:suite :mcclim.properties.robust
     :method (redisplay-frame-pane :around (application-frame t)))
  (lambda (frame pane &rest arguments)
    (handler-bind ((error (lambda (condition)
                            (declare (ignore condition))
                            (frame-exit frame))))
      (apply #'call-original frame pane arguments))))

(define-planted-defect robust.removed-sheets-get-focus
    (:suite :mcclim.properties.robust
     :method (sheet-disown-child :after (climi::basic-sheet sheet)))
  (lambda (parent child &rest arguments)
    (apply #'call-original parent child arguments)
    (when (sheet-grafted-p parent)
      (setf (climi::port-focused-sheet (port parent)) child))))

(define-planted-defect robust.cleared-panes-keep-their-updating-record
    (:suite :mcclim.properties.robust :function climi::recorded-updating-record)
  (lambda (pane)
    (climi::updating-record pane)))

(define-planted-defect robust.interrupted-output-counts-as-displayed
    (:suite :mcclim.properties.robust
     :method (climi::output-record-complete-p (standard-updating-output-record)))
  (lambda (record)
    (declare (ignore record))
    t))

(define-planted-defect robust.abandoned-text-stays-open
    (:suite :mcclim.properties.robust
     :method (invoke-with-new-output-record (output-recording-stream t t)))
  (lambda (stream continuation record-type &rest arguments)
    (let ((open nil) (completed nil))
      (unwind-protect
           (multiple-value-prog1
               (apply #'call-original stream
                      (lambda (&rest arguments)
                        (unwind-protect (apply continuation arguments)
                          (setf open (climi::stream-current-text-output-record stream))))
                      record-type arguments)
             (setf completed t))
        (unless completed
          (setf (climi::stream-current-text-output-record stream) open))))))

(define-planted-defect robust.graphs-are-announced-elsewhere
    (:suite :mcclim.properties.robust :function climi::stream-add-dirty-region)
  (lambda (stream region)
    (call-original stream
                   (if (typep region 'climi::standard-graph-output-record)
                       (make-rectangle* 0 0 6 6)
                       region))))

(define-planted-defect robust.stream-text-is-transformed
    (:suite :mcclim.properties.robust :function climi::make-draw-text-output-record)
  (lambda (stream &rest arguments)
    (let ((record (apply #'call-original stream arguments)))
      (setf (climi::graphics-state-transformation record) (medium-transformation stream))
      record)))

(define-planted-defect robust.debugger-ends-the-grab
    (:suite :mcclim.properties.robust :function climi::invoke-with-pointer-grabbed)
  (lambda (function port sheet &key pointer multiple-window)
    (let* ((port (or port (port sheet)))
           (pointer (or pointer (port-pointer port))))
      (flet ((ungrab (&rest condition)
               (declare (ignore condition))
               (climi::port-ungrab-pointer port pointer sheet)))
        (climi::port-grab-pointer port pointer sheet :multiple-window multiple-window)
        (unwind-protect (handler-bind ((serious-condition #'ungrab))
                          (funcall function))
          (ungrab))))))

(define-planted-defect robust.grabbed-releases-keep-the-press
    (:suite :mcclim.properties.robust
     :method (distribute-event (climi::basic-port pointer-event)))
  (lambda (port event)
    (let ((pressed (climi::port-pressed-sheet port))
          (grabbed (climi::port-grabbed-sheet port)))
      (call-original port event)
      (when grabbed
        (setf (climi::port-pressed-sheet port) pressed)))))

(define-planted-defect robust.failed-repaints-are-dropped
    (:suite :mcclim.properties.robust :function climi::repaint-window)
  (lambda (sheet region &optional failures)
    (declare (ignore failures))
    (repaint-sheet sheet region)))

(define-planted-defect robust.failed-repaints-never-end
    (:suite :mcclim.properties.robust :function climi::repaint-one-sheet)
  (lambda (sheet region)
    (let ((climi::*failed-repaints* '()))
      (call-original sheet region))))

(define-planted-defect robust.repaint-uses-the-port-of-a-removed-sheet
    (:suite :mcclim.properties.robust :method (handle-repaint :around (basic-pane t)))
  (lambda (pane region)
    (multiple-value-prog1 (call-original pane region)
      (climi::port-force-output (port pane)))))

(define-planted-defect robust.lost-connections-are-not-noticed
    (:suite :mcclim.properties.robust :function climi::call-until-port-terminates)
  (lambda (port function)
    (declare (ignore port))
    (funcall function)))

(define-planted-defect robust.dialogs-outlive-their-caller
    (:suite :mcclim.properties.robust
     :method (frame-exit (climi::standard-application-frame)))
  (lambda (frame)
    (when (member climi::*top-level-frame* (list frame nil))
      (call-original frame))))

(define-planted-defect robust.ended-frames-sleep
    (:suite :mcclim.properties.robust :function climi::wake-ended-frame)
  (lambda (frame)
    (declare (ignore frame))))

(define-planted-defect robust.destroyed-frames-wait
    (:suite :mcclim.properties.robust
     :method (destroy-frame (application-frame)))
  (lambda (frame)
    (if (climi::frame-process frame)
        (disable-frame frame)
        (call-original frame))))

(define-planted-defect robust.closed-window-streams-wait
    (:suite :mcclim.properties.robust :method (close (climi::window-stream)))
  (lambda (stream &key abort)
    (declare (ignore abort))
    (disown-frame (frame-manager (pane-frame stream)) (pane-frame stream))))

(define-planted-defect robust.refused-frames-stay-adopted
    (:suite :mcclim.properties.robust
     :method (enable-frame (application-frame)))
  (lambda (frame)
    (handler-bind ((error (lambda (condition)
                            (declare (ignore condition))
                            (setf (climi::%frame-manager frame) nil))))
      (call-original frame))))

(define-planted-defect robust.command-level-offers-no-abort
    (:suite :mcclim.properties.robust :function climi::invoke-at-command-level)
  (lambda (frame continuation)
    (declare (ignore frame))
    (values (funcall continuation) nil)))

(define-planted-defect robust.frames-offer-no-exit
    (:suite :mcclim.properties.robust :function climi::invoke-with-exit-restart)
  (lambda (frame continuation)
    (declare (ignore frame))
    (funcall continuation)))

(define-planted-defect robust.frames-offer-no-top-level
    (:suite :mcclim.properties.robust :function climi::invoke-with-top-level-restart)
  (lambda (frame continuation)
    (declare (ignore frame))
    (funcall continuation)))

(define-planted-defect robust.translators-swallow-errors
    (:suite :mcclim.properties.robust
     :method (climi::call-presentation-translator
              (climi::presentation-translator t t t t t t t)))
  (lambda (&rest arguments)
    (handler-case (apply #'call-original arguments)
      (error () (values nil nil nil)))))

(define-planted-defect robust.dead-ports-are-forgotten
    (:suite :mcclim.properties.robust
     :method (climi::frame-terminated (climi::standard-application-frame t)))
  (lambda (frame cause)
    (declare (ignore frame))
    (with-simple-restart (abort "Forget it")
      (error 'climi::frame-port-terminated :frame *application-frame* :cause cause))))

(define-planted-defect robust.adoptions-overwrite-each-other
    (:suite :mcclim.properties.robust
     :method (adopt-frame :after (climi::headless-frame-manager application-frame)))
  (lambda (manager frame)
    (let ((frames (frame-manager-frames manager)))
      (sleep 1/100000)
      (setf (slot-value manager 'climi::frames) (cons frame frames)))))

(define-planted-defect robust.frames-ignore-their-dead-port
    (:suite :mcclim.properties.robust
     :method (handle-event (climi::top-level-sheet-mixin climi::port-terminated-event)))
  (lambda (sheet event)
    (declare (ignore sheet event))))

(define-planted-defect robust.flushes-reach-dead-ports
    (:suite :mcclim.properties.robust :method (medium-force-output :around (basic-medium)))
  (lambda (medium)
    (let ((port (port medium)))
      (unless (or (null port) (climi::port-alive-p port))
        (error 'climi::port-is-terminated :port port :condition "a flush")))
    (call-original medium)))

(define-planted-defect robust.presses-beside-a-menu-reach-the-pane
    (:suite :mcclim.properties.robust :function climi::close-menu-beside)
  (lambda (sheet event)
    (declare (ignore sheet event))
    nil))

(define-planted-defect robust.releases-beside-a-menu-reach-the-pane
    (:suite :mcclim.properties.robust :function climi::close-menu-beside)
  (lambda (sheet event)
    (declare (ignore event))
    (when (climi::beside-menu-p sheet)
      (funcall climi::*press-beside-menu*))))

(define-planted-defect robust.inactive-gadgets-hold-a-menu-open
    (:suite :mcclim.properties.robust :function climi::close-menu-beside)
  (lambda (sheet event)
    (unless (and (typep sheet 'gadget) (not (gadget-active-p sheet)))
      (call-original sheet event))))

(define-planted-defect robust.menus-count-as-beside-themselves
    (:suite :mcclim.properties.robust :function climi::beside-menu-p)
  (lambda (sheet)
    (and climi::*press-beside-menu* (eq (pane-frame sheet) *application-frame*))))

(define-planted-defect robust.missing-grab-is-told-in-the-pane
    (:suite :mcclim.properties.robust :function climi::invoke-with-pointer-grabbed)
  (lambda (function port sheet &key pointer multiple-window)
    (let* ((port (or port (port sheet)))
           (pointer (or pointer (port-pointer port))))
      (cond ((climi::port-grab-pointer port pointer sheet :multiple-window multiple-window)
             (unwind-protect (funcall function)
               (climi::port-ungrab-pointer port pointer sheet)))
            (t
             (warn "Port ~A failed to grab a pointer." port)
             (funcall function))))))

(defvar *fault-aborted-frame* nil)

(define-planted-defect robust.aborted-commands-are-not-displayed
    (:suite :mcclim.properties.robust :function climi::invoke-at-command-level)
  (lambda (frame continuation)
    (if (eq frame (shiftf *fault-aborted-frame* nil))
        (values nil nil)
        (multiple-value-bind (value abortedp) (call-original frame continuation)
          (when abortedp
            (setf *fault-aborted-frame* frame))
          (values value abortedp)))))

(define-planted-defect robust.refused-windows-count-as-shown
    (:suite :mcclim.properties.robust
     :method ((setf sheet-enabled-p) :after (t mirrored-sheet-mixin)))
  (lambda (enabled sheet)
    (when (and (sheet-direct-mirror sheet)
               (not (eq sheet climi::*visibility-event-sheet*)))
      (if enabled
          (climb:enable-mirror (port sheet) sheet)
          (climb:disable-mirror (port sheet) sheet)))))

(define-planted-defect robust.failed-layouts-stay-open
    (:suite :mcclim.properties.robust
     :method (climi::call-with-only-layout (climi::top-level-sheet-pane t t)))
  (lambda (sheet size function)
    (declare (ignore size))
    (unless (climi::layout-process sheet)
      (setf (climi::layout-process sheet) (clim-sys:current-process))
      (funcall function)
      (setf (climi::layout-process sheet) nil))))

(define-planted-defect robust.frames-without-space-stay-adopted
    (:suite :mcclim.properties.robust
     :method (adopt-frame :around (climi::standard-frame-manager
                                   climi::standard-application-frame)))
  (lambda (manager frame)
    (handler-bind ((error (lambda (condition)
                            (declare (ignore condition))
                            (setf (climi::%frame-manager frame) nil))))
      (call-original manager frame))))
