(in-package #:mcclim-sdl2)

(defclass sdl2-pointer (standard-pointer)
  ((held-buttons :initform 0 :accessor held-buttons
                 :documentation "A bitmask of SDL2, as of the last event.")
   (last-position :initform nil :accessor last-position
                  :documentation "A list of mirror, x and y, as of the last event.")))

(defmethod port-pointer ((port sdl2-port))
  (or (call-next-method)
      (setf (port-pointer port)
            (climi::make-instance-for-setup 'sdl2-pointer :port port))))

;;; FIXME: The specification requires us to return only a single button. For now
;;; pick a canonical order after the clx backend: R, M, L, W-UP, W-DN.
(defun sdl2-button-bitmask-to-clim-button (button-state)
  (cond ((logtest (expt 2 2) button-state) +pointer-right-button+)
        ((logtest (expt 2 1) button-state) +pointer-middle-button+)
        ((logtest (expt 2 0) button-state) +pointer-left-button+)
        ((logtest (expt 2 3) button-state) +pointer-wheel-up+)
        ((logtest (expt 2 4) button-state) +pointer-wheel-down+)
        ((zerop button-state)       climi::+pointer-no-button+)))

(defun sdl2-button-to-clim-button (button)
  (cond ((= button sdl2-ffi:+sdl-button-left+) +pointer-left-button+)
        ((= button sdl2-ffi:+sdl-button-middle+) +pointer-middle-button+)
        ((= button sdl2-ffi:+sdl-button-right+) +pointer-right-button+)
        ((= button sdl2-ffi:+sdl-button-x1+) +pointer-wheel-down+)
        ((= button sdl2-ffi:+sdl-button-x2+) +pointer-wheel-up+)
        (t climi::+pointer-no-button+)))

(defun sdl2-button-bitmask-to-clim-state (bitmask)
  (loop with state = climi::+pointer-no-button+
        for button from sdl2-ffi:+sdl-button-left+ to sdl2-ffi:+sdl-button-x2+
        when (logbitp (1- button) bitmask)
          do (setf state (logior state (sdl2-button-to-clim-button button)))
        finally (return state)))

;;; https://wiki.libsdl.org/SDL2/SDL_GetGlobalMouseState
;;;
;;; SDL2 does not distinguish between different pointers and treats them all
;;; as a "mouse". That's fine for a desktop, but there is a problem that it
;;; does not pick some events from pointers other than a primary one until a
;;; button is pressed, because it queries only the primary pointer.
(define-sdl2-request sdl2-get-global-mouse-state ()
  (plus-c:c-with ((x :int) (y :int))
    (let ((buttons (sdl2-ffi.functions:sdl-get-global-mouse-state
                    (x plus-c:&)
                    (y plus-c:&))))
      (list x y (sdl2-button-bitmask-to-clim-state buttons)))))

(define-sdl2-request sdl2-get-mouse-state ()
  (plus-c:c-with ((x :int) (y :int))
    (let ((buttons (sdl2-ffi.functions:sdl-get-mouse-state
                    (x plus-c:&)
                    (y plus-c:&))))
      (list x y (sdl2-button-bitmask-to-clim-state buttons)))))

(defun port-pointer-state (port pointer)
  (declare (ignore port pointer))
  (apply #'values (sdl2-get-mouse-state :synchronize t)))

(defmethod pointer-button-state ((pointer sdl2-pointer))
  (multiple-value-bind (x y button-state)
      (port-pointer-state (port pointer) pointer)
    (declare (ignore x y))
    button-state))

(defmethod pointer-screen-position ((pointer sdl2-pointer))
  (alx:when-let ((state (sdl2-get-global-mouse-state :synchronize t)))
    (destructuring-bind (x y button-state) state
      (declare (ignore button-state))
      (values x y))))

;;; https://wiki.libsdl.org/SDL2/SDL_WarpMouseGlobal
(define-sdl2-request sdl2-warp-mouse-global (x y)
  (sdl2-ffi.functions:sdl-warp-mouse-global x y)
  nil)

(clim-sys:defmethod* (setf pointer-screen-position)
    (x y (pointer sdl2-pointer))
  (sdl2-warp-mouse-global (climi::round-coordinate x) (climi::round-coordinate y)
                          :synchronize t))


;;; Global grab
(define-sdl2-request sdl2-capture-mouse (enabled)
  (zerop (sdl2-ffi.functions:sdl-capture-mouse (sdl2-bool enabled))))

(define-sdl2-request sdl2-set-window-grab (mirror enabled)
  (alx:when-let ((window (sdl2-mirror-window mirror)))
    (sdl2-ffi.functions:sdl-set-window-grab window (sdl2-bool enabled))
    t))

(define-sdl2-request sdl2-get-window-grab (mirror)
  (alx:when-let ((window (sdl2-mirror-window mirror)))
    (eql (sdl2-bool t) (sdl2-ffi.functions:sdl-get-window-grab window))))

(define-sdl2-request sdl2-get-grabbed-window ()
  (alx:when-let ((window (sdl2-ffi.functions:sdl-get-grabbed-window)))
    (find-sdl2-resource *sdl2-port*
                        (sdl2-ffi.functions:sdl-get-window-id window))))

(defmethod port-grab-pointer
    ((port sdl2-port) (pointer sdl2-pointer) sheet &key multiple-window)
  (if multiple-window
      (sdl2-capture-mouse t :synchronize t)
      (alx:when-let ((mirror (sheet-mirror sheet)))
        (sdl2-set-window-grab mirror t :synchronize t))))

(defmethod port-ungrab-pointer ((port sdl2-port) (pointer sdl2-pointer) sheet)
  (declare (ignore port pointer))
  (alx:when-let ((mirror (sheet-mirror sheet)))
    (if (not (sdl2-get-window-grab mirror :synchronize t))
        (sdl2-capture-mouse nil)
        (sdl2-set-window-grab mirror nil))))

;;; The cursor is set for all SDL2 windows.
(define-sdl2-request sdl2-set-cursor (cursor)
  (sdl2-ffi.functions:sdl-set-cursor (sdl2-cursor-ptr cursor)))

;;; Returns an object of type SDL2-FFI:SDL-CURSOR. It is not "our" resource.
(define-sdl2-request sdl2-get-cursor ()
  (sdl2-ffi.functions:sdl-get-cursor))

(define-sdl2-request sdl2-set-pointer-cursor (design)
  (sdl2-set-cursor
   (ensure-resource (*sdl2-port* (list :cursor design))
     (etypecase design
       (symbol (sdl2-create-system-cursor design :synchronize t))
       (design (sdl2-create-color-cursor design :synchronize t))))))

(defmethod (setf pointer-cursor) ((design image-pattern) (pointer sdl2-pointer))
  (sdl2-set-pointer-cursor design :synchronize t))

(defmethod (setf pointer-cursor) ((object symbol) (pointer sdl2-pointer))
  (sdl2-set-pointer-cursor object :synchronize t))


;;; Sheet pointer cursor:

(define-sdl2-request sdl2-get-mouse-focus ()
  (let* ((win (sdl2-ffi.functions:sdl-get-mouse-focus))
         (wid (sdl2-ffi.functions:sdl-get-window-id win)))
    (find-sdl2-resource *sdl2-port* wid)))

(defmethod set-sheet-pointer-cursor
    ((port sdl2-port) (sheet mirrored-sheet-mixin) cursor)
  (let ((cursor (if (typep cursor 'image-pattern) cursor (known-pointer-cursor cursor)))
        (mirror (sdl2-get-mouse-focus :synchronize t)))
    (when (and mirror (eq mirror (sheet-direct-mirror sheet)))
      (setf (pointer-cursor (port-pointer port)) cursor))))

(defmethod distribute-event :before ((port sdl2-port) (event pointer-enter-event))
  (setf (pointer-cursor (pointer-event-pointer event))
        (sheet-pointer-cursor (event-sheet event))))


;;; Mouse SDL2 event handlers.

;;; The variable WHICH contains the mouse ID or SDL2-FFI:+SDL-TOUCH-MOUSEID+ for
;;; touch events. If we decide to support finger events, then we should ignore
;;; touch events or accept the fact that we receive duplicated input.
;;;
;;; https://wiki.libsdl.org/SDL2/SDL_MouseMotionEvent
;;; https://wiki.libsdl.org/SDL2/SDL_TouchFingerEvent

(defun send-button-release (window button)
  "Send WINDOW the event of the X server for the release of BUTTON of SDL2."
  (multiple-value-bind (display x11-window) (find-x11-window window)
    (when display
      (cffi:with-foreign-object (event :uint8 192)
        (dotimes (index 192)
          (setf (cffi:mem-aref event :uint8 index) 0))
        (setf (cffi:mem-ref event :int 0) +x11-button-release+
              (cffi:mem-ref event :pointer 24) display
              (cffi:mem-ref event :pointer 32) x11-window
              ;; X counts the four directions of the wheel as the buttons 4 to 7.
              (cffi:mem-ref event :uint 84) (if (< button 4) button (+ button 4))
              (cffi:mem-ref event :int 88) 1)
        (call-x11 "XSendEvent" display x11-window
                  (cffi:null-pointer) (cffi:null-pointer) event)
        (call-x11 "XSync" display)))))

(defun mirror-pointer (mirror)
  "The pointer of the port that MIRROR belongs to."
  (port-pointer (port (sdl2-mirror-sheet mirror))))

(defun call-with-living-window (function window)
  "Call FUNCTION with WINDOW, or with a hidden window if another client has destroyed WINDOW."
  (multiple-value-bind (display x11-window) (find-x11-window window)
    (if (or (null display) (nth-value 2 (x11-window-state display x11-window)))
        (funcall function window)
        (let ((other (sdl2-ffi.functions:sdl-create-window
                      "" 0 0 1 1 (autowrap:mask-apply 'sdl-window-flags '(:hidden)))))
          (unwind-protect (funcall function other)
            (sdl2-ffi.functions:sdl-destroy-window other)
            (autowrap:invalidate other))))))

;;; When a window goes while a button is held in it, the X server gives the release to what is
;;; then under the pointer, perhaps to no window of ours. SDL2 would take the button for held
;;; and ignore the next press. So the release comes before the window goes.
(defun release-held-buttons (mirror)
  (let ((window (sdl2-mirror-window mirror))
        (pointer (mirror-pointer mirror))
        (held (cffi:foreign-funcall "SDL_GetMouseState" :pointer (cffi:null-pointer)
                                                        :pointer (cffi:null-pointer) :uint32)))
    (when (and (plusp held)
               (or (eq mirror (first (last-position pointer)))
                   (cffi:pointer-eq (autowrap:ptr window)
                                    (cffi:foreign-funcall "SDL_GetMouseFocus" :pointer))))
      (call-with-living-window
       (lambda (window)
         (loop for button from 1 to (integer-length held)
               when (logbitp (1- button) held)
                 do (send-button-release window button))
         (cffi:foreign-funcall "SDL_PumpEvents" :void))
       window)
      (setf (held-buttons pointer) 0))))

(define-sdl2-request release-buttons-in (x11-window hidden-p)
  "Release the buttons that are held in the window with the number X11-WINDOW, if HIDDEN-P is true
or nobody can see the window now."
  (dolist (port (sdl2-clients *sdl2-port*))
    (let ((mirror (first (last-position (port-pointer port)))))
      (when (and mirror
                 (not (sdl2-resource-deallocated-p mirror))
                 (multiple-value-bind (display window) (find-x11-window (sdl2-mirror-window mirror))
                   (and display
                        (= x11-window (cffi:pointer-address window))
                        (or hidden-p
                            (not (nth-value 3 (x11-window-state display window)))))))
        (release-held-buttons mirror)))))

(defun forget-held-buttons (mirror)
  "Another program has hidden the window of MIRROR, and the releases may never come."
  (let ((pointer (mirror-pointer mirror)))
    (when (eq mirror (first (last-position pointer)))
      (setf (held-buttons pointer) 0))))

(defun forget-last-position (mirror)
  "Let the frame of MIRROR go. The pointer may never move over another window."
  (let ((pointer (mirror-pointer mirror)))
    (when (eq mirror (first (last-position pointer)))
      (setf (last-position pointer) nil))))

(defvar *ignore-touch-events* t)

;;; While a button is held or the mouse is captured, SDL2 sends the events to the
;;; window where that began. CLIM expects them in the window under the pointer,
;;; for example in a menu that was opened by the press.
(defun find-window-under-pointer (port mirror x y)
  "The mirror under the pointer and the position in it. X and Y are in MIRROR."
  (multiple-value-bind (window-x window-y) (get-window-position mirror)
    (let ((screen-x (+ window-x x))
          (screen-y (+ window-y y))
          (best mirror) (best-x x) (best-y y) (best-rank nil))
      (flet ((rank (candidate)
               ;; Menus are above the other windows, the last one on top.
               (let ((order (sdl2-mirror-show-order candidate)))
                 (if (typep (sdl2-mirror-sheet candidate) 'unmanaged-sheet-mixin)
                     (list 1 0 order)
                     (list 0 (if (eq candidate mirror) 1 0) order))))
             (higher-rank-p (rank-1 rank-2)
               (loop for a in rank-1
                     for b in rank-2
                     unless (= a b)
                       return (> a b))))
        (map-sdl2-resources
         (lambda (id candidate)
           (declare (ignore id))
           (when (and (typep candidate 'sdl2-mirror)
                      (not (sdl2-resource-deallocated-p candidate))
                      (sdl2-mirror-show-order candidate))
             (multiple-value-bind (left top width height)
                 (get-window-dimensions candidate)
               (let ((x (- screen-x left))
                     (y (- screen-y top))
                     (rank (rank candidate)))
                 (when (and (< -1 x width)
                            (< -1 y height)
                            (or (null best-rank)
                                (higher-rank-p rank best-rank)))
                   (setf best candidate best-x x best-y y best-rank rank))))))
         port))
      (values best best-x best-y))))

(defun pointer-event-target (port mirror x y button-held-p)
  (let ((grabbed (climi::port-grabbed-sheet port)))
    (if (and (not (sheetp grabbed))
             (or grabbed button-held-p))
        (find-window-under-pointer port mirror x y)
        (values mirror x y))))

(define-sdl2-handler (ev :mousemotion)
    (window-id which state x y #|timestamp xrel yrel|#)
  (when (and *ignore-touch-events*
             (= which sdl2-ffi:+sdl-touch-mouseid+))
    (return-from handle-sdl2-event))
  (with-sdl2-window (mirror port) window-id
    (let ((pointer (port-pointer port)))
      (setf (held-buttons pointer) state
            (last-position pointer) (list mirror x y))
      (multiple-value-bind (mirror x y)
          (pointer-event-target port mirror x y (plusp state))
        (make-instance 'pointer-motion-event
                       :sheet (sdl2-resource-clim-object mirror)
                       :modifier-state (last-modifier-state port)
                       :button-state (sdl2-button-bitmask-to-clim-state state)
                       :pointer pointer
                       :x x :y y)))))

(defun last-position-in-mirror (port pointer mirror)
  (destructuring-bind (&optional last-mirror x y) (last-position pointer)
    (if (eq last-mirror mirror)
        (values x y)
        (port-pointer-state port pointer))))

(define-sdl2-handler (ev :mousewheel)
    (window-id which x y direction precise-x precise-y)
  (declare (ignore x y))
  (when (and *ignore-touch-events*
             (= which sdl2-ffi:+sdl-touch-mouseid+))
    (return-from handle-sdl2-event))
  (with-sdl2-window (mirror port) window-id
    (let ((sheet (sdl2-resource-clim-object mirror))
          (pointer (port-pointer port)))
      (multiple-value-bind (x y) (last-position-in-mirror port pointer mirror)
        (make-instance 'pointer-scroll-event
                       :sheet sheet :modifier-state (last-modifier-state port)
                       :pointer pointer :x x :y y
                       :button (sdl2-button-bitmask-to-clim-button (held-buttons pointer))
                       :button-state (sdl2-button-bitmask-to-clim-state (held-buttons pointer))
                       :delta-x precise-x :delta-y (- precise-y))))))

;;; FIXME McCLIM does not provide abstraction for multiple clicks.
(defun process-pointer-button-event (window-id which button clicks x y class)
  (declare (ignore clicks))
  (when (and *ignore-touch-events*
             (= which sdl2-ffi:+sdl-touch-mouseid+))
    (return-from process-pointer-button-event))
  (with-sdl2-window (mirror port) window-id
    (let ((pointer (port-pointer port))
          (releasep (eq class 'pointer-button-release-event)))
      (setf (ldb (byte 1 (1- button)) (held-buttons pointer)) (if releasep 0 1)
            (last-position pointer) (list mirror x y))
      (multiple-value-bind (mirror x y)
          (pointer-event-target port mirror x y releasep)
        (make-instance class
                       :sheet (sdl2-resource-clim-object mirror)
                       :pointer pointer
                       :x x :y y
                       :button (sdl2-button-to-clim-button button)
                       :button-state (sdl2-button-bitmask-to-clim-state (held-buttons pointer))
                       :modifier-state (last-modifier-state port))))))

(define-sdl2-handler (ev :mousebuttondown)
    (window-id which button state clicks x y)
  (declare (ignore state))
  (process-pointer-button-event
   window-id which button clicks x y 'pointer-button-press-event))

(define-sdl2-handler (ev :mousebuttonup)
    (window-id which button state clicks x y)
  (declare (ignore state))
  (process-pointer-button-event
   window-id which button clicks x y 'pointer-button-release-event))

