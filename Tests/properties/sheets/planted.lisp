(cl:in-package #:clim-properties)

(define-planted-defect sheets.allocation-ignores-siblings
    (:suite :mcclim.properties.sheets :method (sheet-allocated-region (basic-sheet sheet)))
  (lambda (parent child)
    (declare (ignore parent))
    (transform-region (sheet-transformation child) (sheet-region child))))

(define-planted-defect sheets.rectangle-uses-forward-map
    (:suite :mcclim.properties.sheets
     :method (map-sheet-rectangle*-to-child (sheet-parent-mixin t t t t)))
  (lambda (sheet x1 y1 x2 y2)
    (map-sheet-rectangle*-to-parent sheet x1 y1 x2 y2)))

(define-planted-defect sheets.oval-swaps-radii
    (:suite :mcclim.properties.sheets :function draw-oval)
  (lambda (sheet center rx ry &rest options)
    (apply #'call-original sheet center ry rx options)))

(define-planted-defect sheets.pulse-does-not-repeat
    (:suite :mcclim.properties.sheets :method (handle-event :before (t climi::pulse-event)))
  (lambda (sheet event) (declare (ignore sheet event))))

(define-planted-defect sheets.timeout-before-timer
    (:suite :mcclim.properties.sheets
     :method (event-read-with-timeout (standard-sheet-input-mixin)))
  (lambda (sheet &key timeout wait-function)
    (if (and timeout (plusp timeout))
        (progn (when wait-function (funcall wait-function)) (values nil :timeout))
        (call-original sheet :timeout timeout :wait-function wait-function))))

(define-planted-defect sheets.disown-keeps-parent
    (:suite :mcclim.properties.sheets
     :method (sheet-disown-child :after (t sheet-parent-mixin)))
  (lambda (sheet child &key errorp)
    (declare (ignore sheet child errorp))))

(define-planted-defect sheets.adoption-loses-siblings
    (:suite :mcclim.properties.sheets
     :method (sheet-adopt-child (sheet-multiple-child-mixin sheet-parent-mixin)))
  (lambda (sheet child)
    (let ((children (sheet-children sheet)))
      (sb-thread:thread-yield)
      (setf (sheet-children sheet) (cons child children)))))

(define-planted-defect sheets.reordering-loses-siblings
    (:suite :mcclim.properties.sheets :method (reorder-sheets (basic-sheet t)))
  (lambda (sheet new-ordering)
    (let ((before (sheet-children sheet)))
      (call-original sheet new-ordering)
      (sb-thread:thread-yield)
      (when (and (rest new-ordering) (null (set-exclusive-or before new-ordering)))
        (setf (sheet-children sheet) new-ordering)))
    sheet))

(define-planted-defect sheets.degraft-stops-at-children
    (:suite :mcclim.properties.sheets
     :method (sheet-disown-child :after (basic-sheet sheet)))
  (lambda (sheet child &key errorp)
    (declare (ignore errorp))
    (note-sheet-disowned child)
    (when (sheet-grafted-p sheet)
      (climi::map-over-sheets (lambda (descendant)
                                (climi::note-sheet-degrafted-internal (port sheet) descendant))
                              child)
      (mapc #'note-sheet-degrafted (cons child (sheet-children child))))))

(define-planted-defect sheets.enabling-is-silent
    (:suite :mcclim.properties.sheets :function (setf sheet-enabled-p))
  (lambda (enabled sheet)
    (let ((notifications (and (typep sheet 'sheets-probe)
                              (copy-list (sheets-notifications sheet)))))
      (call-original enabled sheet)
      (when (typep sheet 'sheets-probe)
        (setf (sheets-notifications sheet) notifications))
      enabled)))

(define-planted-defect sheets.disabled-child-gets-events
    (:suite :mcclim.properties.sheets :function climi::compute-pointer-event-sheet)
  (lambda (event)
    (labels ((innermost (sheet x y)
               (dolist (child (sheet-children sheet) sheet)
                 (multiple-value-bind (child-x child-y) (map-sheet-position-to-child child x y)
                   (when (region-contains-position-p (sheet-region child) child-x child-y)
                     (return (if (sheet-direct-mirror child)
                                 sheet
                                 (innermost child child-x child-y))))))))
      (innermost (event-sheet event) (pointer-event-x event) (pointer-event-y event)))))

(define-planted-defect sheets.parents-are-read-again
    (:suite :mcclim.properties.sheets :function climi::sheets-below-graft)
  (lambda (sheet)
    (let ((sheets (call-original sheet)))
      (loop for (sheet ancestor) on sheets
            while ancestor
            do (sheet-direct-mirror (sheet-parent sheet)))
      sheets)))

(define-planted-defect sheets.repaints-need-a-grafted-sheet
    (:suite :mcclim.properties.sheets :function climi::call-unless-degrafted)
  (lambda (sheet function)
    (declare (ignore sheet))
    (funcall function)))

(define-planted-defect sheets.repaints-ignore-every-degrafted-sheet
    (:suite :mcclim.properties.sheets :function climi::call-unless-degrafted)
  (lambda (sheet function)
    (declare (ignore sheet))
    (handler-case (funcall function)
      (climi::sheet-is-not-grafted ()))))

(define-planted-defect sheets.focus-needs-a-grafted-sheet
    (:suite :mcclim.properties.sheets
     :method (climi::update-sheet-ime-position
              (climi::standard-extended-input-stream)))
  (lambda (sheet)
    (port-keyboard-input-focus (port sheet))
    (call-original sheet)))

(define-planted-defect sheets.reordering-needs-a-list
    (:suite :mcclim.properties.sheets :method (reorder-sheets (basic-sheet t)))
  (lambda (sheet new-ordering)
    (when (rest new-ordering)
      (slot-value sheet 'climi::children))
    (call-original sheet new-ordering)))

(define-planted-defect sheets.parent-is-tested-and-read-again
    (:suite :mcclim.properties.sheets :method (sheet-viewable-p (basic-sheet)))
  (lambda (sheet)
    (and (sheet-parent sheet)
         (sheet-enabled-p sheet)
         (sheet-viewable-p (sheet-parent sheet)))))

(define-planted-defect sheets.exits-outermost-first
    (:suite :mcclim.properties.sheets :function climi::synthesize-boundary-events)
  (lambda (port event)
    (let ((dispatch #'climi::dispatch-event-copy)
          (exits '())
          (enters '()))
      (setf (fdefinition 'climi::dispatch-event-copy)
            (lambda (sheet event &optional class)
              (if (eq class 'pointer-exit-event)
                  (push (list sheet event class) exits)
                  (push (list sheet event class) enters))))
      (multiple-value-prog1
          (unwind-protect (call-original port event)
            (setf (fdefinition 'climi::dispatch-event-copy) dispatch))
        (loop for arguments in (append exits (reverse enters))
              do (apply dispatch arguments))))))

(define-planted-defect sheets.tracking-buffers-stale-sheet
    (:suite :mcclim.properties.sheets
     :method (event-read (standard-sheet-input-mixin)))
  (lambda (sheet)
    (let ((event (call-original sheet)))
      (with-output-buffered ((event-sheet event))
        event))))

(define-planted-defect sheets.stale-events-are-handled
    (:suite :mcclim.properties.sheets :method (sheet-grafted-p (basic-sheet)))
  (lambda (sheet)
    (let ((parent (sheet-parent sheet)))
      (or (null parent) (sheet-grafted-p parent)))))

(define-planted-defect sheets.grab-ignores-coordinates
    (:suite :mcclim.properties.sheets :function climi::do-get-pointer-position)
  (lambda (sheet event)
    (declare (ignore sheet))
    (values (pointer-event-x event) (pointer-event-y event))))

(define-planted-defect sheets.release-keeps-pressed-sheet
    (:suite :mcclim.properties.sheets :function (setf climi::port-pressed-sheet))
  (lambda (sheet port)
    (when sheet
      (call-original sheet port))))

(define-planted-defect sheets.lost-release-keeps-the-pressed-sheet
    (:suite :mcclim.properties.sheets :function climi::other-button-held-p)
  (lambda (event)
    (or (typep event 'pointer-button-press-event)
        (call-original event))))

(define-planted-defect sheets.any-release-ends-the-press
    (:suite :mcclim.properties.sheets :function climi::other-button-held-p)
  (lambda (event)
    (and (typep event 'pointer-button-press-event)
         (call-original event))))

(define-planted-defect sheets.hidden-window-keeps-the-pressed-sheet
    (:suite :mcclim.properties.sheets :function climi::forget-pressed-sheet)
  (lambda (port window)
    (declare (ignore port window))))

(define-planted-defect sheets.closed-window-keeps-focus
    (:suite :mcclim.properties.sheets
     :method (climi::note-sheet-degrafted-internal
              :after (basic-port climi::top-level-sheet-mixin)))
  (lambda (port window)
    (declare (ignore port window))))

(define-planted-defect sheets.closed-window-gets-focus
    (:suite :mcclim.properties.sheets :function climi::in-closed-window-p)
  (lambda (sheet)
    (declare (ignore sheet))
    nil))

(define-planted-defect sheets.raise-leaves-mirror
    (:suite :mcclim.properties.sheets :method (raise-sheet (sheet-parent-mixin)))
  (lambda (sheet)
    (when (sheet-parent sheet)
      (climi::raise-sheet-internal sheet (sheet-parent sheet)))))

(define-planted-defect sheets.destroy-keeps-cursor
    (:suite :mcclim.properties.sheets
     :method (climi::destroy-mirror :after (basic-port t)))
  (lambda (port sheet)
    (declare (ignore port sheet))))

(define-planted-defect sheets.reports-after-a-request-are-ignored
    (:suite :mcclim.properties.sheets :function climi::%report-of-older-request-p)
  (lambda (sheet region)
    (or (call-original sheet region)
        (not (null (climi::%sheet-mirror-requests sheet))))))

(define-planted-defect sheets.the-latest-answer-is-ignored
    (:suite :mcclim.properties.sheets :function climi::%report-of-older-request-p)
  (lambda (sheet region)
    (let ((open (length (climi::%sheet-mirror-requests sheet))))
      (or (call-original sheet region)
          (< (length (climi::%sheet-mirror-requests sheet)) open)))))

(define-planted-defect sheets.pointer-position-on-the-screen
    (:suite :mcclim.properties.sheets :function climi::pointer-reference-sheet)
  (lambda (pointer)
    (find-graft :port (port pointer))))

(define-planted-defect sheets.pointer-elsewhere-has-a-position
    (:suite :mcclim.properties.sheets :function climi::sheet-pointer-position)
  (lambda (sheet pointer)
    (multiple-value-bind (x y) (call-original sheet pointer)
      (values (or x 0) (or y 0)))))

(define-planted-defect sheets.events-ask-the-pointer-for-its-buttons
    (:suite :mcclim.properties.sheets :method (pointer-button-state (pointer-event)))
  (lambda (event)
    (pointer-button-state (pointer-event-pointer event))))
