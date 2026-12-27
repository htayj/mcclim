(in-package #:mcclim-sdl2)

;;; Usually ports start with a software renderer, and then evolve towards faster
;;; drawing. A separate base port with null medium saves us from the refactor in
;;; the future, because medium is often tightly coupled with mirror and port.

(defmethod make-medium ((port sdl2-port) sheet)
  (make-instance 'mcclim-null:null-medium :port port :sheet sheet))

;;; SDL2 window on Wayland is not shown until the surface is created. For our
;;; null mirror to be visible, we need to do a minimal amount of "rendering".
;;; On other platforms if we don't do this, we can have a buffer with garbage,
;;; so overall calling this function is beneficial in all cases.
(define-sdl2-request prepare-surface (mirror)
  (with-existing-window (window mirror)
    (let* ((surface (sdl2:get-window-surface window))
           (width (sdl2:surface-width surface))
           (height (sdl2:surface-height surface))
           (rectangle (sdl2:make-rect 0 0 width height)))
      (sdl2-ffi.functions:sdl-lock-surface surface)
      (unwind-protect
           (sdl2-ffi.functions:sdl-fill-rect surface rectangle #x002828)
        (sdl2-ffi.functions:sdl-unlock-surface surface))
      (sdl2-ffi.functions:sdl-update-window-surface window))))

(defmethod realize-mirror ((port sdl2-port) (sheet unmanaged-sheet-mixin))
  (with-bounding-rectangle* (x y :width w :height h) sheet
    (let* ((title "(McCLIM)")
           (flags '(:hidden :borderless))
           (mirror (sdl2-create-mirror
                    'sdl2-mirror sheet title x y w h flags :synchronize t)))
      (register-resource port mirror)
      (when (sheet-enabled-p sheet)
        (show-window mirror))
      mirror)))

(defmethod realize-mirror ((port sdl2-port) (sheet top-level-sheet-mixin))
  (with-bounding-rectangle* (x y :width w :height h) sheet
    (let* ((title (sheet-pretty-name sheet))
           (flags '(:hidden :resizable))
           (mirror (sdl2-create-mirror
                    'sdl2-mirror sheet title x y w h flags :synchronize t)))
      (register-resource port mirror)
      (alx:when-let ((icon (sheet-icon sheet)))
        (change-window-icon mirror (sdl2-ensure-image port (alx:ensure-car icon)
                                                      :synchronize t)))
      mirror)))

#+ (or) ;; SDL2 port does not implement mirrored sub-windows.
(defmethod realize-mirror ((port sdl2-port) (sheet mirrored-sheet-mixin))
  (error "ENOTIMLEMENTED"))

(defmethod destroy-mirror ((port sdl2-port) (sheet mirrored-sheet-mixin))
  (alx:when-let ((mirror (sheet-direct-mirror sheet)))
    (destroy-window mirror :synchronize t)
    (deregister-resource port mirror)))

(defmethod set-mirror-geometry
    ((port sdl2-port) (sheet mirrored-sheet-mixin) region)
  (with-bounding-rectangle* (x1 y1 x2 y2 :width w :height h) region
    (alx:when-let ((mirror (sheet-direct-mirror sheet)))
      (change-window-size mirror x1 y1 w h))
    (values x1 y1 x2 y2)))

(defmethod enable-mirror ((port sdl2-port) (sheet mirrored-sheet-mixin))
  (alx:when-let ((window (sheet-direct-mirror sheet)))
    (show-window window)
    (prepare-surface window)))

(defmethod disable-mirror ((port sdl2-port) (sheet mirrored-sheet-mixin))
  (alx:when-let ((window (sheet-direct-mirror sheet)))
    (hide-window window)))

;;; The following functions are specific to top-level sheets.

(defmethod set-mirror-name
    ((port sdl2-port) (sheet top-level-sheet-mixin) name)
  (alx:when-let ((window (sheet-direct-mirror sheet)))
    (change-window-title window name)))

(defmethod set-mirror-icon
    ((port sdl2-port) (sheet top-level-sheet-mixin) icon)
  (alx:when-let ((mirror (sheet-direct-mirror sheet)))
    (alx:if-let ((icon (sheet-icon sheet)))
      (change-window-icon mirror (sdl2-ensure-image port (alx:ensure-car icon)
                                                    :synchronize t))
      (log:warn "Unsupported operation: remove a window icon."))))

(defmethod shrink-mirror ((port sdl2-port) (sheet top-level-sheet-mixin))
  (alx:when-let ((window (sheet-direct-mirror sheet)))
    (minimize-window window)))

(defmethod unshrink-mirror ((port sdl2-port) (sheet top-level-sheet-mixin))
  (alx:when-let ((window (sheet-direct-mirror sheet)))
    (restore-window window)))

(defmethod raise-mirror ((port sdl2-port) (sheet top-level-sheet-mixin))
  (alx:when-let ((window (sheet-direct-mirror sheet)))
    (raise-window window)))

(defmethod bury-mirror ((port sdl2-port) (sheet top-level-sheet-mixin))
  (alx:when-let ((window (sheet-direct-mirror sheet)))
    (bury-window window)))


;;; Requests
(define-sdl2-request create-window (title x y w h flags)
  (setf x (floor x) y (floor y) w (ceiling w) h (ceiling h))
  (let* ((flags (autowrap:mask-apply 'sdl-window-flags flags))
         (window (sdl2-ffi.functions:sdl-create-window
                  title x y w h flags)))
    (sdl2-ffi.functions:sdl-get-window-id window)))

(define-sdl2-request destroy-window (mirror)
  (free-sdl2-resource mirror)
  nil)

(define-sdl2-request change-window-title (mirror title)
  (with-existing-window (window mirror)
    (sdl2-ffi.functions:sdl-set-window-title window title)))

;;; FIXME SDL2 can't remove the icon(!).
(define-sdl2-request change-window-icon (mirror object)
  (with-existing-window (window mirror)
    (sdl2-ffi.functions:sdl-set-window-icon window (sdl2-image-surface object))))

(defun set-window-position (window position)
  (sdl2-ffi.functions:sdl-set-window-position window (first position) (second position)))

(defun set-window-size (window size)
  (sdl2-ffi.functions:sdl-set-window-size window (first size) (second size)))

(defun forget-other-geometry (mirror &key position size)
  "Forget what was last asked for if the window reports another POSITION or SIZE."
  (when (and position (not (equal position (sdl2-mirror-position mirror))))
    (setf (sdl2-mirror-position mirror) nil))
  (when (and size (not (equal size (sdl2-mirror-size mirror))))
    (setf (sdl2-mirror-size mirror) nil)))

(defun forget-geometry (mirror)
  (setf (sdl2-mirror-position mirror) nil
        (sdl2-mirror-size mirror) nil))

;;; Setting the position of a hidden window takes 10 ms with sdl2-compat, also if it is there
;;; already. SDL 3 only makes a note of the position. A hidden window that is not resizable moves
;;; when its size is set, so the size has to follow each new position. Otherwise a menu is
;;; shown first and then moved.
(define-sdl2-request change-window-size (mirror x y w h)
  (with-existing-window (window mirror)
    (let ((position (list (floor x) (floor y)))
          (size (list (ceiling w) (ceiling h))))
      (cond ((not (equal position (sdl2-mirror-position mirror)))
             (setf (sdl2-mirror-position mirror) position
                   (sdl2-mirror-size mirror) size
                   (sdl2-mirror-unplaced-p mirror) nil)
             (set-window-position window position)
             (set-window-size window size))
            ((not (equal size (sdl2-mirror-size mirror)))
             (setf (sdl2-mirror-size mirror) size)
             (set-window-size window size))))))

(defvar *show-order* 0)

(define-sdl2-request hide-window (mirror)
  (with-existing-window (window mirror)
    (setf (sdl2-mirror-show-order mirror) nil)
    (sdl2-ffi.functions:sdl-hide-window window)))

(define-sdl2-request show-window (mirror)
  (with-existing-window (window mirror)
    (setf (sdl2-mirror-show-order mirror) (incf *show-order*))
    (when (shiftf (sdl2-mirror-unplaced-p mirror) nil)
      (map-unplaced-window window))
    (sdl2-ffi.functions:sdl-show-window window)))

(define-sdl2-request minimize-window (mirror)
  (with-existing-window (window mirror)
    (forget-geometry mirror)
    (sdl2-ffi.functions:sdl-minimize-window window)))

(define-sdl2-request maximize-window (mirror)
  (with-existing-window (window mirror)
    (forget-geometry mirror)
    (sdl2-ffi.functions:sdl-maximize-window window)))

(define-sdl2-request restore-window (mirror)
  (with-existing-window (window mirror)
    (forget-geometry mirror)
    (sdl2-ffi.functions:sdl-restore-window window)))

;;; Specified by SDL2 but doesn't seem to work on X11.
(define-sdl2-request raise-window (mirror)
  (with-existing-window (window mirror)
    (sdl2-ffi.functions:sdl-raise-window window)))

;;; SDL2 has no function for this, so X is asked directly.
(define-sdl2-request bury-window (mirror)
  (with-existing-window (window mirror)
    (multiple-value-bind (display x11-window) (find-x11-window window)
      (cond (display
             (call-x11 "XLowerWindow" display x11-window)
             (call-x11 "XFlush" display))
            (t
             (log:warn "A window can be buried only on X11."))))))

;;; https://wiki.libsdl.org/SDL2/SDL_GetWindowSize
;;;
;;; FIXME we use GET-WINDOW-SIZE but on platforms with HIGHDPI support it may
;;; return a different result than i.e GL-GET-DRAWABLE-SIZE. Incorporate that
;;; distinction into the backend.
(define-sdl2-request get-window-size (mirror)
  (let ((window (sdl2-mirror-window mirror)))
    (plus-c:c-with ((w :int) (h :int))
      (sdl2-ffi.functions:sdl-get-window-size window
                                              (w plus-c:&)
                                              (h plus-c:&))
      (values w h))))

(define-sdl2-request get-window-position (mirror)
  (let ((window (sdl2-mirror-window mirror)))
    (plus-c:c-with ((x :int) (y :int))
      (sdl2-ffi.functions:sdl-get-window-position window
                                                  (x plus-c:&)
                                                  (y plus-c:&))
      (values x y))))

(define-sdl2-request get-window-dimensions (mirror)
  (let ((window (sdl2-mirror-window mirror)))
    (plus-c:c-with ((x :int) (y :int) (w :int) (h :int))
      (sdl2-ffi.functions:sdl-get-window-position window
                                                  (x plus-c:&)
                                                  (y plus-c:&))
      (sdl2-ffi.functions:sdl-get-window-size window
                                              (w plus-c:&)
                                              (h plus-c:&))
      (values x y w h))))


;;; Window SDL2 event handlers.

;;; Between pressing quit and the actual close the user may still use the
;;; window for a brief period, so i.e a window event may sneak in. The window
;;; event handler should ignore events to windows that are already destroyed.

(define-sdl2-handler (ev :windowevent) (event window-id timestamp data1 data2)
  (with-sdl2-window (mirror port) window-id
    (declare (ignore port))
    (let ((sheet (sdl2-mirror-sheet mirror))
          (event-key (autowrap:enum-key '(:enum (windowevent.event)) event)))
      (handle-sdl2-window-event event-key sheet timestamp data1 data2))))

(defgeneric handle-sdl2-window-event (event-key sheet timestamp data1 data2)
  (:method (event-key sheet timestamp data1 data2)
    (log:info "Unhandled window event ~s." event-key)))

;;; Close and redraw.

(defmethod handle-sdl2-window-event ((key (eql :close)) sheet stamp d1 d2)
  (make-instance 'window-manager-delete-event :sheet sheet :timestamp stamp))

;;; https://forums.libsdl.org/viewtopic.php?p=34408
;;;
;;; FIXME The :EXPOSED event is signaled when the window is obscured by
;;; another and the part of the content should be redrawn SDL2 does not
;;; include in the event the information about the exposed rectangle. That
;;; forces us to redraw whole window. Kind of gross, but may be mitigated by
;;; using a compositing window manager.
(defmethod handle-sdl2-window-event ((key (eql :exposed)) sheet stamp d1 d2)
  (log:info "Window exposed")
  (make-instance 'window-repaint-event :sheet sheet :region +everywhere+))

;;; SDL2 sends no :MOVED or :SIZE-CHANGED event when the window is created, so
;;; the geometry is reported when the window is shown.
(defmethod handle-sdl2-window-event ((key (eql :shown)) sheet stamp d1 d2)
  (log:info "Window shown")
  (alx:when-let ((mirror (sheet-mirror sheet)))
    (multiple-value-bind (x y w h) (get-window-dimensions mirror)
      (forget-other-geometry mirror :position (list x y) :size (list w h))
      (log:info "Window is shown at [~a ~a] with size [~a ~a]" x y w h)
      (distribute-event *sdl2-port*
                        (make-instance 'window-configuration-event
                                       :sheet sheet
                                       :region (make-bounding-rectangle
                                                x y (+ x w) (+ y h))))))
  (make-instance 'window-map-event :sheet sheet))

(defmethod handle-sdl2-window-event ((key (eql :hidden)) sheet stamp d1 d2)
  (log:info "Window hidden")
  (make-instance 'window-unmap-event :sheet sheet))

;;; FIXME we access the internal interface sheet-mirror-geometry - we should
;;; either query the window position with sdl2 interfaces, export the
;;; interface, or move updating the mirror geometry to the backend. Because it
;;; is not an obvious decision I'm leaving this until we resolve the issue.

(defmethod handle-sdl2-window-event ((key (eql :moved)) sheet stamp d1 d2)
  (log:info "Window position changed to ~s ~s" d1 d2)
  (alx:when-let ((mirror (sheet-mirror sheet)))
    (forget-other-geometry mirror :position (list d1 d2)))
  (with-bounding-rectangle* (:width w :height h)
      (climi::sheet-mirror-geometry sheet)
    (make-instance 'window-configuration-event
                   :sheet sheet
                   :region (make-bounding-rectangle d1 d2 (+ d1 w) (+ d2 h)))))

(defmethod handle-sdl2-window-event ((key (eql :size-changed)) sheet stamp d1 d2)
  (log:info "Window size changed to ~s ~s" d1 d2)
  (alx:when-let ((mirror (sheet-mirror sheet)))
    (forget-other-geometry mirror :size (list d1 d2)))
  (with-bounding-rectangle* (x y) (climi::sheet-mirror-geometry sheet)
    (make-instance 'window-configuration-event
                   :sheet sheet
                   :region (make-bounding-rectangle x y (+ x d1) (+ y d2)))))

;;; Keyboard focus

(defmethod handle-sdl2-window-event ((key (eql :focus-gained)) sheet stamp d1 d2)
  (setf (last-modifier-state *sdl2-port*) nil)
  (make-instance 'window-manager-focus-event :sheet sheet))

(defmethod handle-sdl2-window-event ((key (eql :focus-lost)) sheet stamp d1 d2)
  (log:debug "Window keyboard focus lost (ignoring)"))

(defmethod handle-sdl2-window-event ((key (eql :take-focus)) sheet stamp d1 d2)
  (log:debug "Window keyboard take focus opportunity (ignoring)"))

;;; Pointer focus

;;; XXX SDL2 specifies both enter and leave events as window events while
;;; McCLIM treats them as pointer events. To generate an appropriate boundary
;;; event we need to query the pointer position.

(defmethod handle-sdl2-window-event ((key (eql :enter)) sheet stamp d1 d2)
  (let* ((port *sdl2-port*)
         (pointer (port-pointer port))
         (button-state (sdl2-button-bitmask-to-clim-button (held-buttons pointer)))
         (modifier-state (last-modifier-state port)))
    (multiple-value-bind (x y) (climi::sheet-pointer-position sheet pointer)
      (make-instance 'pointer-enter-event
                     :sheet sheet :modifier-state modifier-state
                     :button-state button-state
                     :pointer pointer :x x :y y))))

(defmethod handle-sdl2-window-event ((key (eql :leave)) sheet stamp d1 d2)
  (let* ((port *sdl2-port*)
         (pointer (port-pointer port))
         (button-state (sdl2-button-bitmask-to-clim-button (held-buttons pointer)))
         (modifier-state (last-modifier-state port)))
    (multiple-value-bind (x y) (climi::sheet-pointer-position sheet pointer)
      (make-instance 'pointer-exit-event
                     :sheet sheet :modifier-state modifier-state
                     :button-state button-state
                     :pointer pointer :x x :y y))))
