(cl:in-package #:clim-properties)

(define-planted-defect robust.grab-outlives-errors
    (:suite :mcclim.properties.robust :function climi::invoke-with-pointer-grabbed)
  (lambda (function port sheet &key pointer multiple-window)
    (climi::port-grab-pointer port (or pointer (port-pointer port)) sheet
                              :multiple-window multiple-window)
    (multiple-value-prog1 (funcall function)
      (climi::port-ungrab-pointer port (or pointer (port-pointer port)) sheet))))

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
    (:suite :mcclim.properties.robust :method (destroy-port :after (climi::basic-port)))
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
