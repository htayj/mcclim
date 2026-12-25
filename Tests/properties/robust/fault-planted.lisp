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

(define-planted-defect robust.repaint-restores-a-removed-medium
    (:suite :mcclim.properties.robust :method (handle-repaint :around (basic-pane t)))
  (lambda (pane region)
    (multiple-value-prog1 (call-original pane region)
      (setf (medium-background pane) (pane-background pane)))))

(define-planted-defect robust.lost-connections-are-not-noticed
    (:suite :mcclim.properties.robust :function climi::call-until-port-terminates)
  (lambda (port function)
    (declare (ignore port))
    (funcall function)))
