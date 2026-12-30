(cl:in-package #:clim-properties)

(define-planted-defect backend.port-is-not-forgotten
    (:suite :mcclim.properties.backend.scripted
     :function climi::forget-port)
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

(define-planted-defect backend.text-ends-before-its-width
    (:suite :mcclim.properties.backend.scripted :method (text-size (sheets-medium t)))
  (lambda (medium string &rest arguments)
    (multiple-value-bind (width height x y baseline)
        (apply #'call-original medium string arguments)
      (values width height (floor x 2) y baseline))))

(define-planted-defect backend.lines-lose-width
    (:suite :mcclim.properties.backend.scripted
     :method (text-size :around (climi::multiline-medium-mixin t)))
  (lambda (medium string &rest arguments)
    (multiple-value-bind (width height x y baseline)
        (apply #'call-original medium string arguments)
      (values (if (find #\Newline (string string)) (floor width 2) width) height x y baseline))))

(define-planted-defect backend.start-within-a-line-is-ignored
    (:suite :mcclim.properties.backend.scripted :method (text-size (sheets-medium t)))
  (lambda (medium string &key text-style (start 0) end)
    (let ((start (if (and (plusp start) (char/= #\Newline (char string (1- start)))) 0 start)))
      (call-original medium string :text-style text-style :start start :end end))))

(define-planted-defect backend.fixed-width-varies
    (:suite :mcclim.properties.backend.scripted
     :method (climb:text-style-character-width (t sheets-medium t)))
  (lambda (text-style medium character)
    (if (eql character #\i) 4 (call-original text-style medium character))))

(define-planted-defect backend.ink-ends-at-the-start
    (:suite :mcclim.properties.backend.scripted
     :method (climb:text-bounding-rectangle* (clim-null:null-medium t)))
  (lambda (medium string &rest arguments)
    (multiple-value-bind (left top right bottom)
        (apply #'call-original medium string arguments)
      (values left top right bottom 0 0))))

(define-planted-defect backend.ink-is-upside-down
    (:suite :mcclim.properties.backend.scripted
     :method (climb:text-bounding-rectangle* (clim-null:null-medium t)))
  (lambda (medium string &rest arguments)
    (multiple-value-bind (left top right bottom x y)
        (apply #'call-original medium string arguments)
      (values left bottom right top x y))))

(define-planted-defect backend.bounds-are-lower-than-the-line
    (:suite :mcclim.properties.backend.scripted
     :method (climb:text-bounding-rectangle* (clim-null:null-medium t)))
  (lambda (medium string &rest arguments)
    (multiple-value-bind (left top right bottom x y)
        (apply #'call-original medium string arguments)
      (values left (/ top 2) right bottom x y))))

(define-planted-defect backend.ink-of-lines-is-too-close
    (:suite :mcclim.properties.backend.scripted :function climi::line-advance)
  (lambda (medium text-style)
    (multiple-value-bind (dx dy) (call-original medium text-style)
      (values dx (1- dy)))))

(define-planted-defect backend.ink-of-a-character-is-an-error
    (:suite :mcclim.properties.backend.scripted
     :method (climb:text-bounding-rectangle* :around (climi::multiline-medium-mixin t)))
  (lambda (medium string &rest arguments)
    (check-type string string)
    (apply #'call-original medium string arguments)))

(define-planted-defect backend.tabs-are-too-close
    (:suite :mcclim.properties.backend.scripted :function climi::tab-column-width)
  (lambda (medium text-style)
    (* 7/8 (call-original medium text-style))))

(define-planted-defect backend.a-tab-at-a-stop-stays-there
    (:suite :mcclim.properties.backend.scripted :function climi::tab-stop-after)
  (lambda (distance column-width)
    (if (and (plusp distance) (zerop (mod distance column-width)))
        distance
        (call-original distance column-width))))

(define-planted-defect backend.a-tab-has-no-height
    (:suite :mcclim.properties.backend.scripted
     :method (climb:text-bounding-rectangle* :around (climi::multiline-medium-mixin t)))
  (lambda (medium string &rest arguments)
    (multiple-value-bind (left top right bottom x y)
        (apply #'call-original medium string arguments)
      (if (every (lambda (character) (char= character #\Tab)) (string string))
          (values left 0 right 0 x y)
          (values left top right bottom x y)))))

(define-planted-defect backend.ink-after-a-tab-is-at-the-start
    (:suite :mcclim.properties.backend.scripted
     :method (climb:text-bounding-rectangle* :around (climi::multiline-medium-mixin t)))
  (lambda (medium string &rest arguments)
    (multiple-value-bind (left top right bottom x y)
        (apply #'call-original medium string arguments)
      (values left top (if (find #\Tab (string string)) 1 right) bottom x y))))

(define-planted-defect backend.size-without-a-font
    (:suite :mcclim.properties.backend.raster
     :method (text-style-mapping :around (port text-style)))
  (lambda (port text-style &rest arguments)
    (unless (eql 17 (text-style-size text-style))
      (apply #'call-original port text-style arguments))))

(define-planted-defect backend.rectangles-are-a-pixel-too-wide
    (:suite :mcclim.properties.backend.raster
     :method (medium-draw-rectangle* (mcclim-render:render-medium-mixin t t t t t)))
  (lambda (medium x1 y1 x2 y2 filled)
    (call-original medium x1 y1 (1+ x2) y2 filled)))

(define-planted-defect backend.one-side-rounds-down
    (:suite :mcclim.properties.backend.raster :function mcclim-render::rectangle-pixels)
  (lambda (x1 y1 x2 y2)
    (multiple-value-bind (left top right bottom) (call-original x1 y1 x2 y2)
      (declare (ignore right))
      (values left top (ceiling (- x2 1/2)) bottom))))

(define-planted-defect backend.clearing-ignores-the-clip
    (:suite :mcclim.properties.backend.raster
     :method (medium-clear-area (mcclim-render:render-medium-mixin t t t t)))
  (lambda (medium x1 y1 x2 y2)
    (climi::letf (((medium-clipping-region medium) +everywhere+))
      (call-original medium x1 y1 x2 y2))))

(define-planted-defect backend.finishing-takes-a-pixmap-for-a-mirror
    (:suite :mcclim.properties.backend.raster
     :method (medium-finish-output (climi::basic-medium)))
  (lambda (medium)
    (check-type (medium-drawable medium) (not mcclim-render::image-pixmap-mixin))
    (call-original medium)))

(define-planted-defect backend.text-heads-for-a-whole-pixel
    (:suite :mcclim.properties.backend.raster :function climi::text-direction)
  (lambda (&rest places)
    (apply #'call-original (mapcar #'climi::round-coordinate places))))

(define-planted-defect backend.raster-draws-only-for-a-sheet
    (:suite :mcclim.properties.backend.raster
     :method (make-medium (mcclim-raster-image::raster-image-port t)))
  (lambda (port sheet)
    (if sheet
        (call-original port sheet)
        (make-instance 'basic-medium :port port :sheet sheet))))

(define-planted-defect backend.svg-outputs-share-a-port
    (:suite :mcclim.properties.backend :function mcclim-svg::output-server-path)
  (lambda (type args)
    (list* type args)))

(define-planted-defect backend.copies-begin-a-pixel-too-low
    (:suite :mcclim.properties.backend.raster :function mcclim-render::%combine-images)
  (lambda (target source x y width height to-x to-y &optional clip)
    (call-original target source x (if (plusp y) (1- y) y) width height to-x to-y clip)))

(define-planted-defect backend.a-cut-at-the-left-moves-only-the-target
    (:suite :mcclim.properties.backend.raster :function mcclim-render::%combine-images)
  (lambda (target source x y width height to-x to-y &optional clip)
    (if (minusp to-x)
        (call-original target source x y (+ width to-x) height 0 to-y clip)
        (call-original target source x y width height to-x to-y clip))))

(define-planted-defect backend.copies-fill-the-box-around-the-clip
    (:suite :mcclim.properties.backend.raster :function mcclim-render::%combine-images)
  (lambda (target source x y width height to-x to-y &optional clip)
    (call-original target source x y width height to-x to-y
                   (and clip (bounding-rectangle clip)))))

(define-planted-defect backend.copies-ignore-the-clip
    (:suite :mcclim.properties.backend.raster
     :method (medium-copy-area (mcclim-render::image-pixmap-mixin
                                t t t t mcclim-render:render-medium-mixin t t)))
  (lambda (source from-x from-y width height target to-x to-y)
    (climi::letf (((medium-clipping-region target) +everywhere+))
      (call-original source from-x from-y width height target to-x to-y))))

(define-planted-defect backend.copies-take-the-target-for-the-source
    (:suite :mcclim.properties.backend.raster :function mcclim-render::%combine-pixels)
  (lambda (function &rest arguments)
    (apply #'call-original
           (cond ((eql function boole-andc1) boole-andc2)
                 ((eql function boole-orc2) boole-orc1)
                 (t function))
           arguments)))

(define-planted-defect backend.pixmaps-have-sides-exchanged
    (:suite :mcclim.properties.backend.raster
     :method (allocate-pixmap (mcclim-render:render-medium-mixin t t)))
  (lambda (medium width height)
    (call-original medium height width)))

(define-planted-defect backend.lines-lie-a-little-lower
    (:suite :mcclim.properties.backend.raster
     :method (medium-draw-line* (mcclim-render:render-medium-mixin t t t t)))
  (lambda (medium x1 y1 x2 y2)
    (call-original medium x1 (+ y1 6) x2 (+ y2 6))))

(define-planted-defect backend.pixmaps-start-opaque
    (:suite :mcclim.properties.backend.raster
     :method (medium-clear-area (mcclim-render:render-medium-mixin t t t t)))
  (lambda (medium x1 y1 x2 y2)
    (climi::letf (((medium-background medium) +white+))
      (call-original medium x1 y1 x2 y2))))

(define-planted-defect backend.a-page-loses-its-output
    (:suite :mcclim.properties.backend.ps
     :method (new-page (clim-postscript::postscript-stream)))
  (lambda (stream)
    (clear-output-record (stream-output-history stream))
    (call-original stream)))

(define-planted-defect backend.a-file-has-only-one-page
    (:suite :mcclim.properties.backend.ps
     :method (new-page (clim-postscript::postscript-stream)))
  (lambda (stream)
    (unless (clim-postscript::postscript-pages stream)
      (call-original stream))))
