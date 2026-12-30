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
      mirror)))

(defmethod realize-mirror ((port sdl2-port) (sheet top-level-sheet-mixin))
  (with-bounding-rectangle* (x y :width w :height h) sheet
    (let* ((title (sheet-pretty-name sheet))
           (flags '(:hidden :resizable))
           (icon (find-icon-image port sheet))
           (mirror (sdl2-create-mirror
                    'sdl2-mirror sheet title x y w h flags :synchronize t)))
      (register-resource port mirror)
      (when icon
        (change-window-icon mirror icon))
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
      (when (sdl2-mirror-limits mirror)
        (tell-size-limits mirror sheet w h))
      (change-window-size mirror x1 y1 w h))
    (values x1 y1 x2 y2)))

(defun tell-size-limits (mirror sheet width height)
  "Tell the window manager how small and how large the user can make the window of SHEET."
  (when (and (typep sheet 'climi::top-level-sheet-pane)
             (not (typep sheet 'unmanaged-sheet-mixin)))
    (multiple-value-bind (min-width min-height max-width max-height)
        (climi::window-size-limits-to-tell sheet width height)
      (limit-window-size mirror
                         (max 1 (floor min-width)) (max 1 (floor min-height))
                         (max 1 (ceiling max-width)) (max 1 (ceiling max-height))))))

(defmethod note-size-limits-changed ((port sdl2-port) (sheet climi::top-level-sheet-pane))
  (let ((mirror (sheet-direct-mirror sheet)))
    (when (sdl2-mirror-limits mirror)
      (with-bounding-rectangle* (:width width :height height) sheet
        (tell-size-limits mirror sheet width height)))))

;;; The generic methods have made the mirror and put it in its place before. Shown any earlier, the
;;; window would jump.
(defmethod climi::note-sheet-grafted-internal :after
    ((port sdl2-port) (sheet mirrored-sheet-mixin))
  (when (climi::%sheet-mirror-enabled-p sheet)
    (enable-mirror port sheet)))

;;; The limits are told first when the window is about to be shown and has its size.
(defmethod enable-mirror :before ((port sdl2-port) (sheet climi::top-level-sheet-pane))
  (alx:when-let ((mirror (sheet-direct-mirror sheet)))
    (unless (sdl2-mirror-limits mirror)
      (with-bounding-rectangle* (:width width :height height) sheet
        (tell-size-limits mirror sheet width height)))))

(defmethod enable-mirror ((port sdl2-port) (sheet mirrored-sheet-mixin))
  (alx:when-let ((window (sheet-direct-mirror sheet)))
    (show-window window)
    (prepare-surface window)))

(defmethod disable-mirror ((port sdl2-port) (sheet mirrored-sheet-mixin))
  (alx:when-let ((window (sheet-direct-mirror sheet)))
    (hide-window window)))

;;; The loop finds the pointer through the port of the sheet, so it has to be done before that goes.
(defmethod climi::hide-left-mirror ((port sdl2-port) (sheet mirrored-sheet-mixin))
  (alx:when-let ((window (sheet-direct-mirror sheet)))
    (hide-window window :synchronize t)))

;;; The following functions are specific to top-level sheets.

(defmethod set-mirror-name
    ((port sdl2-port) (sheet top-level-sheet-mixin) name)
  (alx:when-let ((window (sheet-direct-mirror sheet)))
    (change-window-title window name)))

(defmethod set-mirror-icon
    ((port sdl2-port) (sheet top-level-sheet-mixin) icon)
  (alx:when-let ((mirror (sheet-direct-mirror sheet)))
    (alx:if-let ((icon (find-icon-image port sheet)))
      (change-window-icon mirror icon)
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

(defun window-with-keyboard-p (display x11-window)
  (cffi:with-foreign-objects ((focus :unsigned-long) (revert-to :int))
    (call-x11 "XGetInputFocus" display focus revert-to)
    (= (cffi:mem-ref focus :unsigned-long) (cffi:pointer-address x11-window))))

(defun last-window-with-keyboard (mirror)
  "The window on the screen that had the keyboard last, other than that of MIRROR, or NIL."
  (let ((best nil))
    (map-sdl2-resources
     (lambda (id candidate)
       (declare (ignore id))
       (when (and (typep candidate 'sdl2-mirror)
                  (not (eq candidate mirror))
                  (not (sdl2-resource-deallocated-p candidate))
                  (sdl2-mirror-show-order candidate)
                  (sdl2-mirror-focus-order candidate)
                  (or (null best)
                      (> (sdl2-mirror-focus-order candidate) (sdl2-mirror-focus-order best))))
         (setf best candidate)))
     *sdl2-port*)
    (when best
      (sdl2-mirror-window best))))

(defun pass-keyboard-on (mirror)
  "Give the keyboard back before the window of MIRROR closes, if it has it. SDL2 leaves this to
the window manager. Without one, X would give the keyboard to nobody."
  (multiple-value-bind (display x11-window) (find-x11-window (sdl2-mirror-window mirror))
    (when (and display
               (not (nth-value 1 (x11-window-state
                                  display (call-x11 "XDefaultRootWindow" display))))
               (window-with-keyboard-p display x11-window))
      (alx:when-let ((window (last-window-with-keyboard mirror)))
        (let ((x11-window (nth-value 1 (find-x11-window window))))
          (when (x11-window-state display x11-window)
            (call-x11 "XSetInputFocus" display x11-window)))))))

(define-sdl2-request destroy-window (mirror)
  (unless (sdl2-resource-deallocated-p mirror)
    (release-held-buttons mirror)
    (forget-last-position mirror)
    (pass-keyboard-on mirror))
  (free-sdl2-resource mirror)
  nil)

(define-sdl2-request change-window-title (mirror title)
  (with-existing-window (window mirror)
    (sdl2-ffi.functions:sdl-set-window-title window title)))

;;; FIXME SDL2 can't remove the icon(!).
(define-sdl2-request change-window-icon (mirror object)
  (with-existing-window (window mirror)
    (sdl2-ffi.functions:sdl-set-window-icon window (sdl2-image-surface object))))

(defconstant +sdl-window-hidden+ #x8)
(defconstant +sdl-window-full-screen+ #x1)
(defconstant +sdl-window-minimized+ #x40)
(defconstant +sdl-window-maximized+ #x80)

(defun window-flags (window)
  (cffi:foreign-funcall "SDL_GetWindowFlags" :pointer (autowrap:ptr window) :uint32))

(defun call-without-waiting-if-hidden (function window)
  "Call FUNCTION, which changes WINDOW. sdl2-compat waits after each change until the window
system has confirmed it, in steps of 10 ms. Nobody sees a hidden window in between.
SDL_ShowWindow returns when the window is there, and drops the confirmations on its way. It
must not wait for them, or it takes 100 ms."
  (let* ((hint "SDL_VIDEO_SYNC_WINDOW_OPERATIONS")
         (value (and (logtest +sdl-window-hidden+ (window-flags window))
                     (sdl2-ffi.functions:sdl-get-hint hint))))
    (cond ((equal value "1")
           (sdl2-ffi.functions:sdl-set-hint hint "0")
           (unwind-protect (funcall function)
             (sdl2-ffi.functions:sdl-set-hint hint value)))
          (t
           (funcall function)))))

(defmacro without-waiting-if-hidden ((window) &body body)
  `(call-without-waiting-if-hidden (lambda () ,@body) ,window))

(defun set-window-position (window position)
  (without-waiting-if-hidden (window)
    (sdl2-ffi.functions:sdl-set-window-position window (first position) (second position))))

(defun set-window-size (window size)
  (without-waiting-if-hidden (window)
    (sdl2-ffi.functions:sdl-set-window-size window (first size) (second size))))

(defun forget-other-geometry (mirror &key position size)
  "Forget what was last asked for if the window reports another POSITION or SIZE."
  (when (and position (not (equal position (sdl2-mirror-position mirror))))
    (setf (sdl2-mirror-position mirror) nil))
  (when (and size (not (equal size (sdl2-mirror-size mirror))))
    (setf (sdl2-mirror-size mirror) nil)))

(defun forget-geometry (mirror)
  (setf (sdl2-mirror-position mirror) nil
        (sdl2-mirror-size mirror) nil))

(defun placed-when-shown-p (mirror)
  "True for a hidden window that SHOW-WINDOW moves to its place. SDL2 must not hear of the place
before, since it would move the window again after it is shown. SDL2 does not know where the
window belongs until then."
  (and (null (sdl2-mirror-show-order mirror))
       (not (eq (window-kind (sdl2-mirror-sheet mirror)) :menu))
       (find-x11-window (sdl2-mirror-window mirror))
       t))

(defun window-maximized-p (window)
  (logtest +sdl-window-maximized+ (window-flags window)))

(defun window-full-screen-p (window)
  (logtest +sdl-window-full-screen+ (window-flags window)))

(defun window-only-minimized-p (window)
  (= +sdl-window-minimized+
     (logand (window-flags window) (logior +sdl-window-minimized+ +sdl-window-hidden+))))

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
             (cond ((placed-when-shown-p mirror))
                   ((sdl2-mirror-inside-placed-p mirror)
                    (move-x11-window window (first position) (second position)))
                   (t
                    (set-window-position window position)))
             (set-window-size window size))
            ((not (equal size (sdl2-mirror-size mirror)))
             (setf (sdl2-mirror-size mirror) size)
             (set-window-size window size)))
      ;; SDL2 ignores a new geometry for a full-screen window and for a maximized one, as all
      ;; windows are with i3, and sends no event. The sheet has the geometry that it asked for until it hears of another.
      (when (or (window-maximized-p window)
                (window-full-screen-p window))
        (alx:when-let ((event (window-configuration (sdl2-mirror-sheet mirror))))
          (distribute-event *sdl2-port* event))))))

;;; SDL2 refuses a smallest size above the largest one. With each limit it also asks for the last
;;; size again, so only a limit that changes is told, and before a new size.
(define-sdl2-request limit-window-size (mirror min-width min-height max-width max-height)
  (with-existing-window (window mirror)
    (destructuring-bind (&optional old-min-width old-min-height old-max-width old-max-height)
        (sdl2-mirror-limits mirror)
      (flet ((tell-smallest ()
               (unless (and (eql min-width old-min-width) (eql min-height old-min-height))
                 (without-waiting-if-hidden (window)
                   (sdl2-ffi.functions:sdl-set-window-minimum-size
                    window min-width min-height))))
             (tell-largest (width height)
               (without-waiting-if-hidden (window)
                 (sdl2-ffi.functions:sdl-set-window-maximum-size window width height))))
        (when (and old-max-width
                   (or (< old-max-width min-width) (< old-max-height min-height)))
          (setf old-max-width (max old-max-width max-width)
                old-max-height (max old-max-height max-height))
          (tell-largest old-max-width old-max-height))
        (tell-smallest)
        (unless (and (eql max-width old-max-width) (eql max-height old-max-height))
          (tell-largest max-width max-height)))
      (setf (sdl2-mirror-limits mirror)
            (list min-width min-height max-width max-height)))))

(defvar *show-order* 0)

(defun margins-around-window (window)
  "The width at the left and the height at the top of the frame around WINDOW."
  (cffi:with-foreign-objects ((top :int) (left :int) (bottom :int) (right :int))
    (if (zerop (cffi:foreign-funcall "SDL_GetWindowBordersSize" :pointer (autowrap:ptr window)
                                     :pointer top :pointer left :pointer bottom :pointer right
                                     :int))
        (list (cffi:mem-ref left :int) (cffi:mem-ref top :int))
        (list 0 0))))

(defun window-position (window)
  (cffi:with-foreign-objects ((x :int) (y :int))
    (sdl2-ffi.functions:sdl-get-window-position window x y)
    (list (cffi:mem-ref x :int) (cffi:mem-ref y :int))))

(define-sdl2-request get-window-margins (mirror)
  (or (with-existing-window (window mirror)
        (if (sdl2-mirror-show-order mirror)
            (margins-around-window window)
            (sdl2-mirror-margins mirror)))
      (list 0 0)))

(defmethod window-frame-margins ((port sdl2-port) (sheet climi::top-level-sheet-pane))
  (values-list (get-window-margins (sheet-direct-mirror sheet) :synchronize t)))

;;; SDL2 takes the frame off a place that it is asked for, as some window managers want it. I3 does not,
;;; so the window would come too far to the left and the top. All follow the gravity or need none.
(define-sdl2-request place-by-inside (mirror)
  (with-existing-window (window mirror)
    (when (sdl2-mirror-show-order mirror)
      (when (setf (sdl2-mirror-inside-placed-p mirror) (tell-gravity window +static-gravity+))
        (tell-place-of-inside window)))))

(defmethod note-window-shown ((port sdl2-port) (sheet climi::top-level-sheet-pane))
  (place-by-inside (sheet-direct-mirror sheet)))

;;; The place of a window that is shown for the first time is that of the whole window. Later it is
;;; that of its inside, but a window manager takes the place that is set here for the whole window.
(defun place-to-show (mirror)
  (alx:when-let ((position (sdl2-mirror-position mirror)))
    (mapcar #'- position (sdl2-mirror-margins mirror))))

(define-sdl2-request hide-window (mirror)
  (with-existing-window (window mirror)
    ;; Nobody asked for a place that the window manager or the user has chosen.
    (when (sdl2-mirror-show-order mirror)
      (setf (sdl2-mirror-margins mirror) (margins-around-window window)
            (sdl2-mirror-position mirror) (window-position window)))
    (setf (sdl2-mirror-show-order mirror) nil)
    (release-held-buttons mirror)
    (pass-keyboard-on mirror)
    (sdl2-ffi.functions:sdl-hide-window window)))

(define-sdl2-request show-window (mirror)
  (with-existing-window (window mirror)
    (setf (sdl2-mirror-show-order mirror) (incf *show-order*))
    (cond ((window-only-minimized-p window)
           (setf (sdl2-mirror-restoring-p mirror) t)
           (sdl2-ffi.functions:sdl-restore-window window))
          (t
           (when (shiftf (sdl2-mirror-inside-placed-p mirror) nil)
             (tell-gravity window +north-west-gravity+))
           (let ((unplaced-p (shiftf (sdl2-mirror-unplaced-p mirror) nil)))
             (unless (eq (window-kind (sdl2-mirror-sheet mirror)) :menu)
               (map-window window (unless unplaced-p (place-to-show mirror)))))
           (without-waiting-if-hidden (window)
             (sdl2-ffi.functions:sdl-show-window window))))))

(define-sdl2-request minimize-window (mirror)
  (with-existing-window (window mirror)
    (forget-geometry mirror)
    (release-held-buttons mirror)
    (sdl2-ffi.functions:sdl-minimize-window window)))

(define-sdl2-request maximize-window (mirror)
  (with-existing-window (window mirror)
    (forget-geometry mirror)
    (sdl2-ffi.functions:sdl-maximize-window window)))

(define-sdl2-request restore-window (mirror)
  (with-existing-window (window mirror)
    (forget-geometry mirror)
    (sdl2-ffi.functions:sdl-restore-window window)))

(define-sdl2-request raise-window (mirror)
  (with-existing-window (window mirror)
    (let ((hint "SDL_WINDOW_ACTIVATE_WHEN_RAISED"))
      ;; Otherwise SDL2 also takes the keyboard from the window that the user works in.
      (sdl2-ffi.functions:sdl-set-hint hint "0")
      (unwind-protect (sdl2-ffi.functions:sdl-raise-window window)
        (sdl2-ffi.functions:sdl-set-hint hint "1")))))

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

;;; SDL2 sends no event when the screen changes its size, so we ask with each window event and
;;; before a new window needs the size.
(define-sdl2-handler (ev :windowevent) (event window-id timestamp data1 data2)
  (update-screen-size)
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

;;; SDL2 reports the place and the size with an event each, but an event queue keeps only the
;;; last WINDOW-CONFIGURATION-EVENT of a sheet. So each of them has the whole geometry.
(defun window-configuration (sheet)
  "The event for the present place and size of the window of SHEET, or NIL without one."
  (alx:when-let* ((mirror (sheet-direct-mirror sheet))
                  (existsp (not (sdl2-resource-deallocated-p mirror))))
    (multiple-value-bind (x y w h) (get-window-dimensions mirror)
      (when (and (sdl2-mirror-position mirror) (placed-when-shown-p mirror))
        (setf (values x y) (values-list (sdl2-mirror-position mirror))))
      (forget-other-geometry mirror :position (list x y) :size (list w h))
      (log:info "Window is at [~a ~a] with size [~a ~a]" x y w h)
      (make-instance 'window-configuration-event
                     :sheet sheet
                     :region (make-bounding-rectangle x y (+ x w) (+ y h))))))

;;; SDL2 sends no :MOVED or :SIZE-CHANGED event when the window is created, so
;;; the geometry is reported when the window is shown.
(defmethod handle-sdl2-window-event ((key (eql :shown)) sheet stamp d1 d2)
  (log:info "Window shown")
  (alx:when-let ((event (window-configuration sheet)))
    (distribute-event *sdl2-port* event))
  (make-instance 'window-map-event :sheet sheet))

(defmethod handle-sdl2-window-event ((key (eql :hidden)) sheet stamp d1 d2)
  (log:info "Window hidden")
  (alx:when-let ((mirror (sheet-direct-mirror sheet)))
    (forget-held-buttons mirror))
  (make-instance 'window-unmap-event :sheet sheet))

(defmethod handle-sdl2-window-event ((key (eql :moved)) sheet stamp d1 d2)
  (window-configuration sheet))

(defmethod handle-sdl2-window-event ((key (eql :size-changed)) sheet stamp d1 d2)
  (window-configuration sheet))

;;; SDL2 sends :RESTORED also for a window that is no longer maximized.
(defmethod handle-sdl2-window-event ((key (eql :minimized)) sheet stamp d1 d2)
  (alx:when-let ((mirror (sheet-direct-mirror sheet)))
    (setf (sdl2-mirror-minimized-p mirror) t
          (sdl2-mirror-restoring-p mirror) nil)
    (make-instance 'window-manager-iconify-event :sheet sheet)))

(defmethod handle-sdl2-window-event ((key (eql :restored)) sheet stamp d1 d2)
  (alx:when-let ((mirror (sheet-direct-mirror sheet)))
    (when (shiftf (sdl2-mirror-minimized-p mirror) nil)
      (make-instance (if (shiftf (sdl2-mirror-restoring-p mirror) nil)
                         'window-map-event
                         'window-manager-deiconify-event)
                     :sheet sheet))))

;;; Keyboard focus

(defvar *focus-order* 0)

(defmethod handle-sdl2-window-event ((key (eql :focus-gained)) sheet stamp d1 d2)
  (setf (last-modifier-state *sdl2-port*) nil)
  (alx:when-let ((mirror (sheet-direct-mirror sheet)))
    (setf (sdl2-mirror-focus-order mirror) (incf *focus-order*)))
  (unless (typep sheet 'unmanaged-sheet-mixin)
    (make-instance 'window-manager-focus-event :sheet sheet)))


;;; Without a window manager SDL2 gives the keyboard to each menu that it shows.
(defmethod handle-sdl2-window-event ((key (eql :focus-lost)) sheet stamp d1 d2)
  (alx:when-let ((port (port sheet)))
    (let* ((window (cffi:foreign-funcall "SDL_GetKeyboardFocus" :pointer))
           (id (unless (cffi:null-pointer-p window)
                 (cffi:foreign-funcall "SDL_GetWindowID" :pointer window :uint32))))
      (unless (and id (eq port (nth-value 1 (find-sdl2-resource port id))))
        (forget-keys port)
        (make-instance 'window-manager-unfocus-event :sheet sheet)))))

(defmethod handle-sdl2-window-event ((key (eql :take-focus)) sheet stamp d1 d2)
  (log:debug "Window keyboard take focus opportunity (ignoring)"))

;;; Pointer focus

;;; XXX SDL2 specifies both enter and leave events as window events while
;;; McCLIM treats them as pointer events. To generate an appropriate boundary
;;; event we need to query the pointer position.

(defmethod handle-sdl2-window-event ((key (eql :enter)) sheet stamp d1 d2)
  (let* ((port *sdl2-port*)
         (pointer (port-pointer port))
         (button-state (sdl2-button-bitmask-to-clim-state (held-buttons pointer)))
         (modifier-state (last-modifier-state port)))
    (multiple-value-bind (x y) (climi::sheet-pointer-position sheet pointer)
      (make-instance 'pointer-enter-event
                     :sheet sheet :modifier-state modifier-state
                     :button-state button-state
                     :pointer pointer :x x :y y))))

(defmethod handle-sdl2-window-event ((key (eql :leave)) sheet stamp d1 d2)
  (let* ((port *sdl2-port*)
         (pointer (port-pointer port))
         (button-state (sdl2-button-bitmask-to-clim-state (held-buttons pointer)))
         (modifier-state (last-modifier-state port)))
    (multiple-value-bind (x y) (climi::sheet-pointer-position sheet pointer)
      (make-instance 'pointer-exit-event
                     :sheet sheet :modifier-state modifier-state
                     :button-state button-state
                     :pointer pointer :x x :y y))))
