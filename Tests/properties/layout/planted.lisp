(cl:in-package #:clim-properties)

(define-planted-defect layout.horizontal-box-sums-heights
    (:suite :mcclim.properties.layout
     :method (climi::box-layout-mixin/horizontally-compose-space (climi::box-layout-mixin)))
  (lambda (pane)
    (destructuring-bind (width min-width max-width &rest heights)
        (layout-components (call-original pane))
      (declare (ignore heights))
      (destructuring-bind (height min-height max-height)
          (loop for component from 3 below 6
                collect (loop for child in (sheet-children pane)
                              sum (nth component (layout-components (compose-space child)))))
        (make-space-requirement
         :width width :min-width min-width :max-width max-width
         :height height :min-height min-height :max-height max-height)))))

(define-planted-defect layout.vertical-spacing-once-less
    (:suite :mcclim.properties.layout
     :method (climi::box-layout-mixin/vertically-compose-space (climi::box-layout-mixin)))
  (lambda (pane)
    (let ((missing (if (rest (sheet-children pane)) (- (climi::pane-y-spacing pane)) 0)))
      (space-requirement+* (call-original pane)
                           :height missing :min-height missing :max-height missing))))

(define-planted-defect layout.allocation-ignores-maximum
    (:suite :mcclim.properties.layout :function climi::layout-child)
  (lambda (child align-x align-y x y width height)
    (destructuring-bind (max-width max-height)
        (let ((requirement (compose-space child)))
          (list (space-requirement-max-width requirement)
                (space-requirement-max-height requirement)))
      (call-original child
                     (if (> width max-width) :expand align-x)
                     (if (> height max-height) :expand align-y)
                     x y width height))))

(define-planted-defect layout.enable-stays-disabled
    (:suite :mcclim.properties.layout :method (enable-frame (application-frame)))
  (lambda (frame)
    (call-original frame)
    (setf (slot-value frame 'climi::state) :disabled)))

(define-planted-defect layout.change-keeps-cached-requirement
    (:suite :mcclim.properties.layout
     :method (change-space-requirements :before (climi::layout-protocol-mixin)))
  (lambda (pane &rest options)
    (declare (ignore pane options))))

(define-planted-defect layout.batch-forgets-the-sizes
    (:suite :mcclim.properties.layout
     :method (change-space-requirements :before (climi::space-requirement-options-mixin)))
  (lambda (pane &rest options)
    (unless climi::*changing-space-requirements*
      (apply #'call-original pane options))))

(define-planted-defect layout.same-size-keeps-the-origin
    (:suite :mcclim.properties.layout :function climi::%layout-sheet)
  (lambda (sheet &optional width height)
    (if (and width (every #'= (list width height)
                          (multiple-value-list (bounding-rectangle-size sheet))))
        (allocate-space sheet width height)
        (call-original sheet width height))))

(define-planted-defect layout.stream-pane-grows-with-its-output
    (:suite :mcclim.properties.layout :method (compose-space (climi::clim-stream-pane)))
  (lambda (pane &rest options)
    (declare (ignore options))
    (with-bounding-rectangle* (:width width :height height) (stream-output-history pane)
      (make-space-requirement :width (max width 100) :min-width (min width 100)
                              :height (max height 100) :min-height (min height 100)
                              :max-width +fill+ :max-height +fill+))))

(define-planted-defect layout.every-output-causes-a-layout
    (:suite :mcclim.properties.layout
     :method (climi::output-changes-space-p (climi::clim-stream-pane)))
  (lambda (pane)
    (declare (ignore pane))
    t))

(define-planted-defect layout.only-the-parent-is-the-viewport
    (:suite :mcclim.properties.layout :method (pane-viewport (sheet)))
  (lambda (pane)
    (let ((parent (sheet-parent pane)))
      (and (typep parent 'climi::viewport-pane) parent))))

(define-planted-defect layout.window-opens-before-the-display
    (:suite :mcclim.properties.layout :function climi::open-frame)
  (lambda (frame)
    (enable-frame frame)))

(define-planted-defect layout.second-call-adds-to-the-first
    (:suite :mcclim.properties.layout :method (window-clear (clim-stream-pane)))
  (lambda (pane)
    (declare (ignore pane))
    nil))

(define-planted-defect layout.measured-size-ignores-the-screen
    (:suite :mcclim.properties.layout :function climi::frame-size-on-screen)
  (lambda (frame)
    (climi::frame-geometry* frame)))

(define-planted-defect layout.left-display-stays-in-the-history
    (:suite :mcclim.properties.layout :function climi::call-with-panes-ahead)
  (lambda (panes continuation)
    (declare (ignore panes))
    (funcall continuation)))

(define-planted-defect layout.changed-contents-are-not-painted
    (:suite :mcclim.properties.layout :function climi::note-pane-contents-changed)
  (lambda (pane)
    (change-space-requirements pane)))

(define-planted-defect layout.changed-contents-get-no-space
    (:suite :mcclim.properties.layout :function climi::note-pane-contents-changed)
  (lambda (pane)
    (when (sheet-grafted-p pane)
      (dispatch-repaint pane +everywhere+))))

(define-planted-defect layout.old-text-measures-are-kept
    (:suite :mcclim.properties.layout :function climi::forget-text-measures)
  (constantly nil))

(define-planted-defect layout.stream-text-style-stays-in-its-thread
    (:suite :mcclim.properties.layout
     :method (climi::adopt-text-style (climi::clim-stream-pane t)))
  (lambda (pane text-style)
    (setf (medium-text-style pane) text-style)))

(define-planted-defect layout.stream-text-style-replaces-a-bound-one
    (:suite :mcclim.properties.layout :function climi::follow-text-style)
  (lambda (medium stream)
    (let ((style (climi::stream-own-text-style stream)))
      (setf (medium-text-style medium) style
            (climi::followed-text-style medium) style))))

(define-planted-defect layout.inactive-button-stays-pressed
    (:suite :mcclim.properties.layout
     :method (climi::end-gadget-press (climi::push-button-pane)))
  (lambda (pane &key release-p)
    (when release-p
      (call-original pane :release-p t))))

(define-planted-defect layout.inactive-thumb-stays-dragged
    (:suite :mcclim.properties.layout :method (climi::end-gadget-press (climi::scroll-bar-pane)))
  (lambda (pane &key release-p)
    (declare (ignore pane release-p))))

(define-planted-defect layout.deactivation-calls-as-a-release
    (:suite :mcclim.properties.layout :method (climi::end-gadget-press (climi::scroll-bar-pane)))
  (lambda (pane &key release-p)
    (declare (ignore release-p))
    (call-original pane :release-p t)))

(define-planted-defect layout.failing-client-prevents-the-repaint
    (:suite :mcclim.properties.layout :function climi::call-and-repaint-gadget)
  (lambda (gadget function)
    (funcall function)
    (dispatch-repaint gadget (climi::sheet-visible-region gadget))))

(define-planted-defect layout.missing-label-is-called-nil
    (:suite :mcclim.properties.layout :function climi::label-text)
  #'string)

(define-planted-defect layout.slider-asks-for-too-little-space
    (:suite :mcclim.properties.layout :method (compose-space (climi::slider-pane)))
  (lambda (pane &key &allow-other-keys)
    (declare (ignore pane))
    (make-space-requirement :width 20 :height 20)))

(define-planted-defect layout.new-text-gadgets-call-back
    (:suite :mcclim.properties.layout
     :method (initialize-instance :after (climi::text-editing-gadget)))
  (lambda (gadget &key value &allow-other-keys)
    (setf (gadget-value gadget :invoke-callback t) value)))

(define-planted-defect layout.fields-are-redisplayed-inside-their-body
    (:suite :mcclim.properties.layout :function climi::av-change-query)
  (lambda (query value)
    (let ((climi::*displayed-query* nil))
      (call-original query value))))

(define-planted-defect layout.identifiers-are-compared-by-identity
    (:suite :mcclim.properties.layout :function climi::get-from-map)
  (lambda (map value test)
    (call-original map value (if (eq test #'equal) #'eql test))))

(define-planted-defect layout.shown-frames-stay-open
    (:suite :mcclim.properties.layout :method (climi::frame-stays-open-p (t)))
  (lambda (frame)
    (declare (ignore frame))
    t))

(define-planted-defect layout.frame-is-taken-without-a-lock
    (:suite :mcclim.properties.layout :function climi::take-frame)
  (lambda (frame)
    (unless (climi::process-running-p (climi::frame-runner frame))
      (setf (climi::frame-runner frame) (clim-sys:current-process)))))

(define-planted-defect layout.dead-process-keeps-its-frame
    (:suite :mcclim.properties.layout :function climi::process-running-p)
  (lambda (process)
    (and process t)))

(define-planted-defect layout.white-fields-take-the-foreground-of-the-frame
    (:suite :mcclim.properties.layout :function climi::pane-colors)
  (lambda (pane)
    (multiple-value-bind (foreground background) (call-original pane)
      (values (or (climi::frame-drawing-colors (pane-frame pane)) foreground) background))))

(define-planted-defect layout.default-colors-before-the-frame
    (:suite :mcclim.properties.layout :function climi::pane-colors)
  (lambda (pane)
    (climi::pane-default-colors pane)))

(define-planted-defect layout.selected-items-in-the-highlight-ink
    (:suite :mcclim.properties.layout :function climi::distinct-ink)
  (lambda (ink ground)
    (declare (ignore ground))
    ink))

(define-planted-defect layout.frame-options-miss-absent-panes
    (:suite :mcclim.properties.layout :function climi::frame-drawing-panes)
  (lambda (frame)
    (remove-if-not #'sheet-grafted-p (call-original frame))))

(define-planted-defect layout.frame-options-wait-for-a-repaint
    (:suite :mcclim.properties.layout :function climi::frame-drawing-panes)
  (lambda (frame)
    (declare (ignore frame))
    '()))

(define-planted-defect layout.dialogs-ignore-the-calling-frame
    (:suite :mcclim.properties.layout
     :method (climi::frame-drawing-colors (climi::standard-application-frame)))
  (lambda (frame)
    (values (frame-foreground frame) (frame-background frame))))

(define-planted-defect layout.panes-take-the-colors-around-them
    (:suite :mcclim.properties.layout :function climi::pane-frame-colors)
  (lambda (pane)
    (loop for parent = (sheet-parent pane) then (sheet-parent parent)
          while (typep parent 'climi::basic-pane)
          do (let ((foreground (slot-value parent 'climi::pane-foreground))
                   (background (slot-value parent 'climi::pane-background)))
               (when (or foreground background)
                 (return (values foreground background))))
          finally (return (call-original pane)))))

(define-planted-defect layout.panes-of-a-running-frame-get-no-colors
    (:suite :mcclim.properties.layout :function climi::frame-drawing-colors)
  (lambda (frame)
    (if (and frame (eq (frame-state frame) :enabled))
        (values nil nil)
        (call-original frame))))

(define-planted-defect layout.menus-keep-the-colors-of-the-frame
    (:suite :mcclim.properties.layout :function climi::pane-colors)
  (lambda (pane)
    (if (typep pane 'climi::menu-pane)
        (climi::frame-drawing-colors (pane-frame pane))
        (call-original pane))))

(define-planted-defect layout.new-output-keeps-the-color-of-its-time
    (:suite :mcclim.properties.layout
     :method (climi::adopt-colors (clim-stream-pane t t)))
  (lambda (pane foreground background)
    (call-original pane foreground background)
    (setf (medium-ink pane) foreground)))

(define-planted-defect layout.panes-without-a-frame-have-no-colors
    (:suite :mcclim.properties.layout :function climi::pane-colors)
  (lambda (pane)
    (if (pane-frame pane)
        (call-original pane)
        (values nil nil))))

(define-planted-defect layout.panes-ask-the-accessors-of-the-program
    (:suite :mcclim.properties.layout
     :method (climi::frame-drawing-colors (climi::standard-application-frame)))
  (lambda (frame)
    (let ((foreground (frame-foreground frame))
          (background (frame-background frame)))
      (if (or foreground background)
          (values foreground background)
          (call-original frame)))))

(define-planted-defect layout.edges-stay-grey
    (:suite :mcclim.properties.layout :function climi::frame-shades)
  (lambda (sheet)
    (declare (ignore sheet))
    (values climi::*3d-dark-color* climi::*3d-normal-color* climi::*3d-light-color*
            climi::*3d-inner-color* nil)))

(define-planted-defect layout.inactive-texts-in-the-background
    (:suite :mcclim.properties.layout :function climi::draw-engraved)
  (lambda (pane function)
    (funcall function 0 (pane-background pane))))

(define-planted-defect layout.usual-grey-gets-shades
    (:suite :mcclim.properties.layout :function climi::draw-engraved)
  (lambda (pane function)
    (if (nth-value 1 (climi::pane-frame-colors pane))
        (funcall function 0 (pane-foreground pane))
        (call-original pane function))))

(define-planted-defect layout.raised-panes-take-the-color-of-texts
    (:suite :mcclim.properties.layout
     :method (climi::pane-frame-colors (climi::raised-pane)))
  (lambda (pane)
    (let ((foreground (climi::frame-drawing-colors (pane-frame pane))))
      (values foreground foreground))))

(define-planted-defect layout.shades-by-the-look-of-the-color
    (:suite :mcclim.properties.layout :function climi::frame-shades)
  (lambda (sheet)
    (let ((background (nth-value 1 (climi::pane-frame-colors sheet))))
      (if (and background (eq background (pane-background sheet)))
          (values +black+ background +white+ +black+ t)
          (call-original sheet)))))

(define-planted-defect layout.two-setters-at-once
    (:suite :mcclim.properties.layout :function climi::update-pane-colors)
  (lambda (pane &key again)
    (let ((colors (multiple-value-list (climi::pane-colors pane))))
      (when (or again (not (equal colors (climi::pane-adopted-colors pane))))
        (climi::adopt-colors pane (first colors) (second colors))
        (setf (climi::pane-adopted-colors pane) colors)
        t))))

(define-planted-defect layout.repaint-brings-old-colors-back
    (:suite :mcclim.properties.layout :function climi::update-pane-colors)
  (lambda (pane &key again)
    (declare (ignore again))
    (call-original pane)))

(define-planted-defect layout.hidden-panes-of-dialogs-are-forgotten
    (:suite :mcclim.properties.layout :function climi::frame-drawing-panes)
  (lambda (frame)
    (remove-if (lambda (pane)
                 (and (not (eq frame (pane-frame pane)))
                      (not (sheet-grafted-p pane))))
               (call-original frame))))

(define-planted-defect layout.unsuitable-inks-are-stored
    (:suite :mcclim.properties.layout :function climi::check-frame-ink)
  (lambda (ink ground-p)
    (declare (ignore ink ground-p))
    nil))

(define-planted-defect layout.wheel-forgets-parts-of-a-step
    (:suite :mcclim.properties.layout :function climi::whole-wheel-steps)
  (lambda (pane event)
    (declare (ignore pane))
    (values (truncate (climi::pointer-event-delta-y event)))))

(define-planted-defect layout.wheel-keeps-the-rest-when-it-turns
    (:suite :mcclim.properties.layout :function climi::whole-wheel-steps)
  (lambda (pane event)
    (multiple-value-bind (steps rest)
        (truncate (+ (climi::wheel-rest pane)
                     (rationalize (climi::pointer-event-delta-y event))))
      (setf (climi::wheel-rest pane) rest)
      steps)))

(define-planted-defect layout.wheel-over-a-pane-stops-within-a-pixel
    (:suite :mcclim.properties.layout :function climi::wheel-place)
  (lambda (place rest distance first last)
    (declare (ignore rest))
    (values (alexandria:clamp (+ (rational place) distance) first last) 0)))

(define-planted-defect layout.wheel-counts-pixels-from-the-edge-of-the-contents
    (:suite :mcclim.properties.layout :function climi::wheel-place)
  (lambda (place rest distance first last)
    (multiple-value-bind (whole rest)
        (call-original (- place first) rest distance 0 (- last first))
      (values (+ whole first) rest))))

(define-planted-defect layout.wheel-over-a-pane-drops-the-rest
    (:suite :mcclim.properties.layout :function climi::wheel-place)
  (lambda (place rest distance first last)
    (declare (ignore rest))
    (values (call-original place 0 distance first last) 0)))

(define-planted-defect layout.bar-takes-the-part-of-a-pixel-from-the-origin
    (:suite :mcclim.properties.layout :function climi::viewport-child-place)
  (lambda (child)
    (transform-position (sheet-transformation child) 0 0)))

(define-planted-defect layout.bar-steps-by-parts-of-a-pixel
    (:suite :mcclim.properties.layout :function climi::scroll-by-bar)
  (lambda (bar direction distance)
    (setf (gadget-value bar :invoke-callback t)
          (alexandria:clamp (- (gadget-value bar) (* direction distance))
                            (gadget-min-value bar) (gadget-max-value bar)))))

(define-planted-defect layout.vertical-bar-forgets-the-other-direction
    (:suite :mcclim.properties.layout :function climi::scroller-pane/vertical-drag-callback)
  (lambda (pane value)
    (call-original pane value)
    (let ((child (climi::pane-contents pane)))
      (climi::move-viewport-child
       child 0 (nth-value 1 (climi::viewport-child-place child))))))

(define-planted-defect layout.wheel-over-a-pane-ends-within-a-pixel
    (:suite :mcclim.properties.layout :function climi::wheel-place)
  (lambda (place rest distance first last)
    (multiple-value-bind (whole rest) (call-original place rest distance first last)
      (values (if (= whole (floor last)) last whole) rest))))

(define-planted-defect layout.wheel-over-a-pane-keeps-the-rest-when-it-turns
    (:suite :mcclim.properties.layout :function climi::wheel-place)
  (lambda (place rest distance first last)
    (call-original place 0 (+ rest distance) first last)))

(define-planted-defect layout.wheel-keeps-the-rest-when-a-program-scrolls
    (:suite :mcclim.properties.layout :function climi::move-viewport-child)
  (lambda (child x y)
    (let ((rests (climi::viewport-wheel-rests (climi::pane-viewport child))))
      (call-original child x y)
      (setf (climi::viewport-wheel-rests (climi::pane-viewport child)) rests))))

(define-planted-defect layout.wheel-ignores-the-quanta
    (:suite :mcclim.properties.layout :function climi::slider-value-after-steps)
  (lambda (pane steps)
    (alexandria:clamp (+ (gadget-value pane) steps)
                      (gadget-min-value pane) (gadget-max-value pane))))

(define-planted-defect layout.panes-change-color-one-by-one
    (:suite :mcclim.properties.layout :function climi::call-with-pane-drawing-change)
  (lambda (function panes)
    (multiple-value-prog1 (funcall function)
      (dolist (pane (funcall panes))
        (when (and (climi::update-pane-colors pane) (sheet-grafted-p pane))
          (dispatch-repaint pane +everywhere+))
        (when (climi::update-pane-text-style pane)
          (climi::forget-text-measures pane)
          (climi::note-pane-contents-changed pane))))))

(define-planted-defect layout.media-keep-old-colors
    (:suite :mcclim.properties.layout :function climi::follow-colors)
  (lambda (medium stream)
    (setf (climi::followed-colors medium) (climi::stream-own-colors stream))))

(define-planted-defect layout.a-body-uses-the-medium-around-it
    (:suite :mcclim.properties.layout :function climi::copy-recording-medium)
  (lambda (medium stream)
    (declare (ignore stream))
    medium))

(define-planted-defect layout.a-body-keeps-the-colors-of-the-program
    (:suite :mcclim.properties.layout :function climi::copy-recording-medium)
  (lambda (medium stream)
    (let ((copy (call-original medium stream)))
      (setf (medium-foreground copy) (medium-foreground medium)
            (medium-background copy) (medium-background medium))
      copy)))

(define-planted-defect layout.documents-name-the-medium-of-windows
    (:suite :mcclim.properties.layout :function climi::context-medium-class)
  (lambda (stream)
    (declare (ignore stream))
    (find-class 'climi::recording-context-medium)))

(define-planted-defect layout.media-of-programs-are-copied
    (:suite :mcclim.properties.layout :function climi::context-medium-class)
  (lambda (stream)
    (class-of (sheet-medium stream))))

(define-planted-defect layout.media-lose-the-colors-of-the-program
    (:suite :mcclim.properties.layout :function climi::follow-colors)
  (lambda (medium stream)
    (let ((colors (climi::stream-own-colors stream)))
      (setf (medium-foreground medium) (first colors)
            (medium-background medium) (second colors)
            (climi::followed-colors medium) colors))))

(define-planted-defect layout.wheel-jumps-through-small-ranges
    (:suite :mcclim.properties.layout :function climi::slider-wheel-step)
  (lambda (value min-value max-value)
    (declare (ignore value min-value max-value))
    1))

(define-planted-defect layout.icon-only-on-the-frame
    (:suite :mcclim.properties.layout
     :method (note-frame-icon-changed (standard-frame-manager standard-application-frame t)))
  (lambda (manager frame icon)
    (declare (ignore manager frame icon))
    nil))

(define-planted-defect layout.drag-forgets-the-offset
    (:suite :mcclim.properties.layout
     :method (frame-drag-and-drop-feedback
              (standard-application-frame t encapsulating-stream t t t t t)))
  (lambda (frame item wrapper initial-x initial-y x y state)
    (declare (ignore initial-x initial-y))
    (call-original frame item wrapper 0 0 x y state)))

(define-planted-defect layout.help-drops-secondary-values
    (:suite :mcclim.properties.layout :method (frame-manager-display-help (t t t t)))
  (lambda (manager frame stream continuation)
    (values (call-original manager frame stream continuation))))

(define-planted-defect layout.preedit-never-ends
    (:suite :mcclim.properties.layout
     :method (handle-event :after (clim-stream-pane window-ime-preedit-event)))
  (lambda (pane event)
    (unless (zerop (length (ime-text event)))
      (call-original pane event))))

(define-planted-defect layout.scroll-bottom-goes-to-the-top
    (:suite :mcclim.properties.layout :method (scroll-to-bottom-callback (scroll-bar t t)))
  (lambda (bar client id)
    (scroll-to-top-callback bar client id)))

(define-planted-defect layout.new-items-leave-stale-values
    (:suite :mcclim.properties.layout
     :method ((setf list-pane-items) :after (t climi::meta-list-pane)))
  (lambda (items pane &key invoke-callback)
    (declare (ignore items pane invoke-callback))
    nil))

(define-planted-defect layout.wheel-stops-beside-the-end
    (:suite :mcclim.properties.layout :function climi::slider-value-in-range)
  (lambda (value min-value max-value tolerance)
    (declare (ignore tolerance))
    (alexandria:clamp value min-value max-value)))

(define-planted-defect layout.boxes-have-their-buttons-backwards
    (:suite :mcclim.properties.layout :function climi::box-buttons)
  (lambda (pane)
    (reverse (call-original pane))))

(define-planted-defect layout.check-boxes-tell-each-button
    (:suite :mcclim.properties.layout
     :method (value-changed-callback :before (t check-box t t)))
  (lambda (button box identifier value)
    (declare (ignore identifier))
    (setf (gadget-value box :invoke-callback t)
          (if value
              (adjoin button (gadget-value box))
              (remove button (gadget-value box))))))

(define-planted-defect layout.values-stay-above-a-new-maximum
    (:suite :mcclim.properties.layout
     :method ((setf gadget-max-value) :after (t climi::range-gadget)))
  (lambda (value gadget)
    (declare (ignore value gadget))))

(define-planted-defect layout.scroll-bars-count-at-least-one
    (:suite :mcclim.properties.layout :function climi::scroll-bar-extent)
  (lambda (pane)
    (max 1 (call-original pane))))

(define-planted-defect layout.size-alone-is-rigid
    (:suite :mcclim.properties.layout :function climi::merge-one-option)
  (lambda (pane size user-size user-min user-max min max)
    (if (and (realp user-size) (null user-min) (null user-max))
        (values user-size user-size user-size)
        (call-original pane size user-size user-min user-max min max))))

(define-planted-defect layout.new-contents-are-not-laid-out
    (:suite :mcclim.properties.layout :method ((setf silica:pane-contents) (t climi::scroller-pane)))
  (lambda (contents pane)
    (let ((viewport (climi::pane-viewport (silica:pane-contents pane))))
      (sheet-disown-child viewport (silica:pane-contents pane))
      (sheet-adopt-child viewport contents)
      (dispatch-repaint pane +everywhere+)
      contents)))

(define-planted-defect layout.scroll-bars-keep-their-client
    (:suite :mcclim.properties.layout :method ((setf silica:pane-contents) (t climi::scroller-pane)))
  (lambda (contents pane)
    (let* ((bars (scroller-bars pane))
           (clients (mapcar #'gadget-client bars)))
      (prog1 (call-original contents pane)
        (mapc (lambda (bar client) (setf (gadget-client bar) client)) bars clients)))))

(define-planted-defect layout.new-label-is-only-stored
    (:suite :mcclim.properties.layout :function (setf window-label))
  (lambda (label window)
    (setf (slot-value (climi::window-label-pane window) 'climi::label) label)))

(define-planted-defect layout.new-scroll-bars-are-not-connected
    (:suite :mcclim.properties.layout :function climi::exchange-scroll-bar)
  (lambda (pane slot orientation bar)
    (prog1 (call-original pane slot orientation bar)
      (when bar
        (reinitialize-instance bar :drag-callback nil :value-changed-callback nil)))))

(define-planted-defect layout.viewport-region-does-not-scroll
    (:suite :mcclim.properties.layout :function (setf viewport-viewport-region))
  (lambda (region viewport)
    (declare (ignore viewport))
    region))

(define-planted-defect layout.frame-state-is-only-stored
    (:suite :mcclim.properties.layout :method ((setf frame-state) (t application-frame)))
  (lambda (state frame)
    (setf (slot-value frame 'climi::state) state)))

(define-planted-defect layout.choices-show-their-names
    (:suite :mcclim.properties.layout :function climi::choice-label)
  (lambda (stream name printer text-style)
    (declare (ignore stream printer text-style))
    name))

(define-planted-defect layout.choices-without-the-options-of-their-view
    (:suite :mcclim.properties.layout :function climi::make-choice-button)
  (lambda (stream view indicator-type id name printer)
    (call-original stream (make-instance (class-of view)) indicator-type id name printer)))

(define-planted-defect layout.button-as-low-as-its-label
    (:suite :mcclim.properties.layout :method (compose-space (climi::toggle-button-pane)))
  (lambda (pane &key width height)
    (declare (ignore width height))
    (let ((spacing (* 2 (climi::pane-y-spacing pane))))
      (space-requirement+* (climi::compose-label-space pane)
                           :height spacing :min-height spacing))))

(define-planted-defect layout.inactive-pictures-in-full-colour
    (:suite :mcclim.properties.layout :function climi::draw-engraved-label*)
  (lambda (pane x1 y1 x2 y2)
    (if (climi::label-picture-size (gadget-label pane))
        (climi::draw-label* pane x1 y1 x2 y2)
        (call-original pane x1 y1 x2 y2))))

(define-planted-defect layout.panes-of-choices-ignore-the-printer
    (:suite :mcclim.properties.layout :function climi::choice-name-key)
  (lambda (stream view choices name-key printer)
    (declare (ignore stream view choices printer))
    name-key))

(define-planted-defect layout.names-stay-as-they-are
    (:suite :mcclim.properties.layout :function climi::label-of-name)
  #'identity)

(define-planted-defect layout.pictures-as-high-as-a-line
    (:suite :mcclim.properties.layout :function climi::highest-label)
  (lambda (pane labels &optional space)
    (declare (ignore labels space))
    (text-style-height (climi::pane-text-style pane) pane)))

(define-planted-defect layout.boxes-stay-in-one-column
    (:suite :mcclim.properties.layout :function climi::button-box-table)
  (constantly nil))

(define-planted-defect layout.gadget.box-selects-its-first-button
    (:suite :mcclim.properties.layout :function climi::chosen-button)
  (lambda (selection choices buttons)
    (if (and (stringp selection) buttons)
        (first buttons)
        (call-original selection choices buttons))))

(define-planted-defect layout.gadget.radio-buttons-look-like-check-buttons
    (:suite :mcclim.properties.layout :function climi::box-choice-buttons)
  (lambda (choices indicator-type)
    (declare (ignore indicator-type))
    (call-original choices :some-of)))

(define-planted-defect layout.window-opens-before-the-before-methods
    (:suite :mcclim.properties.layout :function climi::leave-destroyed-port)
  (lambda (frame)
    (call-original frame)
    (when (eq (frame-state frame) :disabled)
      (climi::open-frame frame))))

(define-planted-defect layout.enabled-before-the-top-level-without-its-size
    (:suite :mcclim.properties.layout :method (enable-frame :around (application-frame)))
  (lambda (frame)
    (let ((climi::*unopened-frame* nil))
      (call-original frame))))

(define-planted-defect layout.initialization-finds-no-panes
    (:suite :mcclim.properties.layout :function climi::make-adoptable-frame)
  (lambda (class frame-manager initargs)
    (declare (ignore frame-manager))
    (apply #'make-instance class initargs)))

(define-planted-defect layout.panes-are-made-before-the-after-methods
    (:suite :mcclim.properties.layout
     :method (shared-initialize :after (standard-application-frame t)))
  (lambda (frame slot-names &rest options)
    (apply #'call-original frame slot-names options)
    (frame-panes frame)))

(define-planted-defect layout.frame-adopted-early-stays-adopted
    (:suite :mcclim.properties.layout
     :method (climi::frame-adopted-early-p (standard-application-frame)))
  (constantly nil))
