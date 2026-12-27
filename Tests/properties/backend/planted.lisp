(cl:in-package #:clim-properties)

(define-planted-defect backend.port-is-not-forgotten
    (:suite :mcclim.properties.backend.scripted
     :method (destroy-port :after (climi::basic-port)))
  (lambda (port)
    (declare (ignore port))))

(define-planted-defect backend.modifier-state-is-nil
    (:suite :mcclim.properties.backend.scripted
     :method (port-modifier-state (sheets-port)))
  (lambda (port)
    (declare (ignore port))
    nil))

(define-planted-defect backend.timeout-in-milliseconds
    (:suite :mcclim.properties.backend.scripted
     :method (process-next-event (backend-scripted-port)))
  (lambda (port &key wait-function timeout)
    (call-original port :wait-function wait-function
                        :timeout (and timeout (/ timeout 1000)))))

(define-planted-defect backend.timeout-before-wait-function
    (:suite :mcclim.properties.backend.scripted
     :method (process-next-event (backend-scripted-port)))
  (lambda (port &key wait-function timeout)
    (if timeout
        (call-original port :timeout timeout)
        (call-original port :wait-function wait-function))))

(define-planted-defect backend.wait-function-ends-as-timeout
    (:suite :mcclim.properties.backend.scripted
     :method (process-next-event (backend-scripted-port)))
  (lambda (port &key wait-function timeout)
    (let ((values (multiple-value-list
                   (call-original port :wait-function wait-function :timeout timeout))))
      (if (first values)
          (values-list values)
          (values nil :timeout)))))

(define-planted-defect backend.graft-is-made-anew
    (:suite :mcclim.properties.backend.scripted
     :method (climb:make-graft :around (climi::basic-port)))
  (lambda (port &rest options)
    (let ((graft (apply #'call-original port options)))
      (setf (climi::port-grafts port) (remove graft (climi::port-grafts port)))
      graft)))

(define-planted-defect backend.graft-is-too-narrow
    (:suite :mcclim.properties.backend.scripted :method (graft-width (sheets-graft)))
  (lambda (graft &key (units :device))
    (if (eq units :device)
        (1- (call-original graft :units units))
        (call-original graft :units units))))

(define-planted-defect backend.graft-inches-are-millimeters
    (:suite :mcclim.properties.backend.scripted :method (graft-height (sheets-graft)))
  (lambda (graft &key (units :device))
    (call-original graft :units (if (eq units :inches) :millimeters units))))

(define-planted-defect backend.screen-is-counted-in-pixels
    (:suite :mcclim.properties.backend.scripted :method (graft-height (sheets-graft)))
  (lambda (graft &key (units :device))
    (call-original graft :units (if (eq units :screen-sized) :device units))))

(define-planted-defect backend.missing-iconify-hides-the-window
    (:suite :mcclim.properties.backend.scripted
     :method (climb:shrink-mirror (clim-null:null-port mirrored-sheet-mixin)))
  (lambda (port sheet)
    (declare (ignore port))
    (setf (sheet-enabled-p sheet) nil)))

(define-planted-defect backend.missing-cursors-warn
    (:suite :mcclim.properties.backend.scripted
     :method (climb:set-sheet-pointer-cursor (clim-null:null-port t t)))
  (lambda (port sheet cursor)
    (declare (ignore sheet cursor))
    (warn "No cursors on ~A." port)))

(define-planted-defect backend.missing-move-is-claimed
    (:suite :mcclim.properties.backend.scripted
     :method (climb:move-mirror-pixels (t t t t t t t t)))
  (lambda (&rest arguments)
    (declare (ignore arguments))
    t))

(define-planted-defect backend.missing-grab-is-claimed
    (:suite :mcclim.properties.backend.null
     :method (climb:port-grab-pointer (climi::basic-port t t)))
  (lambda (port pointer sheet &key multiple-window)
    (declare (ignore port pointer sheet multiple-window))
    t))

(define-planted-defect backend.missing-bury-is-claimed
    (:suite :mcclim.properties.backend.null
     :method (bury-mirror (clim-null:null-port t)))
  (lambda (port sheet)
    (declare (ignore port sheet))
    t))

(define-planted-defect backend.missing-title-is-an-error
    (:suite :mcclim.properties.backend.null
     :method (climb:set-mirror-name (clim-null:null-port t t)))
  (lambda (port sheet name)
    (declare (ignore sheet name))
    (error "No titles on ~A." port)))

(define-planted-defect backend.missing-icon-is-an-error
    (:suite :mcclim.properties.backend.null
     :method (climb:set-mirror-icon (clim-null:null-port t t)))
  (lambda (port sheet icon)
    (declare (ignore sheet icon))
    (error "No icons on ~A." port)))

(define-planted-defect backend.missing-warp-is-an-error
    (:suite :mcclim.properties.backend.null
     :method ((setf climb::.pointer-screen-position-star.) (t t standard-pointer)))
  (lambda (x y pointer)
    (declare (ignore x y))
    (error "~A cannot be moved." pointer)))

(define-planted-defect backend.missing-grab-warns
    (:suite :mcclim.properties.backend.null
     :method (climb:port-grab-pointer (climi::basic-port t t)))
  (lambda (port pointer sheet &key multiple-window)
    (declare (ignore pointer sheet multiple-window))
    (warn "No grabs on ~A." port)))

(define-planted-defect backend.image-has-the-indices-as-colors
    (:suite :mcclim.properties.backend :function climb:image-of-pattern)
  (lambda (pattern)
    (if (typep pattern 'climi::indexed-pattern)
        (make-instance 'clime:image-pattern :array (clime:pattern-array pattern))
        (call-original pattern))))

(define-planted-defect backend.only-an-image-is-an-icon
    (:suite :mcclim.properties.backend.scripted
     :method (climb:set-mirror-icon (sheets-port mirrored-sheet-mixin t)))
  (lambda (port sheet icon)
    (check-type icon (or null clime:image-pattern))
    (call-original port sheet icon)))

(define-planted-defect backend.wrong-icon-ends-another-process
    (:suite :mcclim.properties.backend.scripted
     :method (climb:set-mirror-icon (sheets-port mirrored-sheet-mixin t)))
  (lambda (port sheet icon)
    (unless (typep icon '(or null cons clime:pattern))
      (join-own-process
       (start-own-process
        (lambda () (invoke-debugger (make-condition 'simple-error :format-control "No icon"))))
       :timeout 5))
    (call-original port sheet icon)))
