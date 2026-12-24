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
  (lambda (record stream &optional errorp)
    (declare (ignore record stream errorp))))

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
