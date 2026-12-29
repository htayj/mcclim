(cl:in-package #:clim-properties)

(define-planted-defect robust.requests-are-dropped
    (:suite :mcclim.properties.robust :method (handle-event (sheet climi::lambda-event)))
  (lambda (sheet event)
    (declare (ignore sheet event))))

(define-planted-defect robust.waiting-does-not-block
    (:suite :mcclim.properties.robust
     :method (climi::queue-listen-or-wait (climi::simple-queue t t)))
  (lambda (queue timeout wait-function)
    (declare (ignore timeout))
    (call-original queue 0 wait-function)))

(define-planted-defect robust.background-is-not-repainted
    (:suite :mcclim.properties.robust
     :method (handle-repaint :before (climi::always-repaint-background-mixin t)))
  (lambda (sheet region)
    (declare (ignore sheet region))))

(define-planted-defect robust.moved-sheets-are-not-repainted
    (:suite :mcclim.properties.robust :function climi::dispatch-repaint-region)
  (lambda (&rest arguments)
    (declare (ignore arguments))))

(define-planted-defect robust.resizing-is-ignored
    (:suite :mcclim.properties.robust
     :method (handle-event (climi::mirrored-sheet-mixin window-configuration-event)))
  (lambda (sheet event)
    (declare (ignore sheet event))))

(define-planted-defect robust.tracking-buffers-stale-sheet
    (:suite :mcclim.properties.robust
     :method (event-read (climi::standard-sheet-input-mixin)))
  (lambda (sheet)
    (let ((event (call-original sheet)))
      (with-output-buffered ((event-sheet event))
        event))))

(define-planted-defect robust.redisplay-keeps-old-records
    (:suite :mcclim.properties.robust :function erase-output-record)
  (constantly nil))

(define-planted-defect robust.menu-bar-answers-open-menus
    (:suite :mcclim.properties.robust :function climi::choose-menu-bar-item)
  (lambda (item frame)
    (declare (ignore frame))
    (climi::throw-object-ptype item 'climi::menu-item)))

(define-planted-defect robust.menu-bar-answers-other-frames
    (:suite :mcclim.properties.robust :function climi::choose-menu-bar-item)
  (lambda (item frame)
    (let ((climi::*top-level-frame* frame))
      (call-original item frame))))

(define-planted-defect robust.refused-text-becomes-a-value
    (:suite :mcclim.properties.robust :function climi::update-query)
  (lambda (query ptype default default-type view)
    (when (climi::av-query-refused-text-p query)
      (climi::av-update-query query (climi::query-current-value query) ptype))
    (call-original query ptype default default-type view)))

(define-planted-defect robust.cursor-ignores-pending-text
    (:suite :mcclim.properties.robust
     :method (stream-cursor-position (climi::standard-extended-output-stream)))
  (lambda (stream)
    (climi::cursor-position (climi::stream-text-cursor stream))))

(define-planted-defect robust.leaving-streams-is-ignored
    (:suite :mcclim.properties.robust
     :method (climi::frame-input-context-wait-handler (standard-application-frame t t)))
  (lambda (frame stream event)
    (declare (ignore frame stream event))))

(define-planted-defect robust.hidden-panes-are-not-redisplayed
    (:suite :mcclim.properties.robust :method (redisplay-frame-panes (application-frame)))
  (lambda (frame &rest arguments)
    (when (sheet-viewable-p (frame-top-level-sheet frame))
      (apply #'call-original frame arguments))))

(define-planted-defect robust.repaint-ends-inside-pixels
    (:suite :mcclim.properties.robust :function climi::region-of-whole-pixels)
  (lambda (sheet region)
    (declare (ignore sheet))
    region))

(define-planted-defect robust.dialog-fields-read-input
    (:suite :mcclim.properties.robust
     :method (climi::accept-reads-input-p (climi::accept-values-mixin)))
  (lambda (dialog)
    (declare (ignore dialog))
    t))

(define-planted-defect robust.motion-must-match-a-button
    (:suite :mcclim.properties.robust
     :method (frame-find-innermost-applicable-presentation (standard-application-frame t t t t)))
  (lambda (frame context stream x y &key event)
    (find-innermost-applicable-presentation context stream x y :frame frame :event event)))

(define-planted-defect robust.drags-leave-the-highlight
    (:suite :mcclim.properties.robust :function climi::set-highlighted-presentation)
  (lambda (stream presentation &rest arguments)
    (if (and climi::*dragged-presentation* (null presentation))
        presentation
        (apply #'call-original stream presentation arguments))))

(define-planted-defect robust.drags-unhighlight-in-the-current-frame
    (:suite :mcclim.properties.robust :function climi::set-highlighted-presentation)
  (lambda (stream presentation &rest arguments)
    (if (and climi::*dragged-presentation* (null presentation))
        (climi::unhighlight-highlighted-presentation stream)
        (apply #'call-original stream presentation arguments))))

(define-planted-defect robust.closed-media-ask-no-port-for-fonts
    (:suite :mcclim.properties.robust :function climi::medium-font-port)
  (lambda (medium)
    (port medium)))

(define-planted-defect robust.closed-media-forget-their-pane
    (:suite :mcclim.properties.robust :function climi::medium-font-port)
  (lambda (medium)
    (or (port medium)
        (error 'climi::sheet-is-not-grafted :sheet nil))))

(define-planted-defect robust.vertical-thumb-keeps-the-exact-value
    (:suite :mcclim.properties.robust :function climi::scroller-pane/vertical-drag-callback)
  (lambda (pane new-value)
    (call-original pane new-value)
    (setf (slot-value (climi::scroller-pane-vertical-scroll-bar pane) 'climi::value) new-value)))

(define-planted-defect robust.horizontal-thumb-keeps-the-exact-value
    (:suite :mcclim.properties.robust :function climi::scroller-pane/horizontal-drag-callback)
  (lambda (pane new-value)
    (call-original pane new-value)
    (setf (slot-value (climi::scroller-pane-horizontal-scroll-bar pane) 'climi::value) new-value)))

(define-planted-defect robust.closed-menu-scrolls
    (:suite :mcclim.properties.robust :method (handle-event :around (basic-gadget pointer-scroll-event)))
  (lambda (gadget event)
    (let ((pane (climi::menu-scroll-pane-of gadget)))
      (if (and pane (null (port pane)))
          (climi::point-at-moved-items pane)
          (call-original gadget event)))))
