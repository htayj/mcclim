;;; Syntactic sugar for code cariosity.

(in-package #:mcclim-sdl2)


;;; Bitmasks, type accessors etc -- cl-libsdl2 has incomplete definitions, so
;;; we use these only as a reference, while the actual data is curbed from
;;; wiki.libsdl.org and the library source code (via autowrap and manually).

;;; https://wiki.libsdl.org/SDL_Init
(autowrap:define-bitmask-from-constants (sdl-init-flags)
  sdl2-ffi:+sdl-init-timer+
  sdl2-ffi:+sdl-init-audio+
  sdl2-ffi:+sdl-init-video+
  sdl2-ffi:+sdl-init-joystick+
  sdl2-ffi:+sdl-init-haptic+
  sdl2-ffi:+sdl-init-gamecontroller+
  sdl2-ffi:+sdl-init-events+
  sdl2-ffi:+sdl-init-sensor+
  sdl2-ffi:+sdl-init-noparachute+       ; ignored (compatibility)
  sdl2-ffi:+sdl-init-everything+)

(autowrap:define-bitmask-from-enum
    (sdl2-keymod sdl2-ffi:sdl-keymod))

(autowrap:define-bitmask-from-enum
    (sdl2-cursor-flags sdl2-ffi:sdl-system-cursor))

(defun sdl2-bool (value)
  (if value
      (autowrap:enum-value 'sdl2-ffi:sdl-bool :true)
      (autowrap:enum-value 'sdl2-ffi:sdl-bool :false)))

(defun map-system-cursor (cursor-name)
  (autowrap:mask 'sdl2-cursor-flags
                 (ecase (known-pointer-cursor cursor-name)
                   ((:default :arrow)     :system-cursor-arrow)
                   ((:prompt :i-beam)     :system-cursor-ibeam)
                   ((:button :hand)       :system-cursor-hand)
                   ((:busy :wait)         :system-cursor-wait)
                   ((:not-allowed)        :system-cursor-no)
                   ((:position)           :system-cursor-crosshair)
                   ((:move)               :system-cursor-sizeall)
                   ((:arrow-we)           :system-cursor-sizewe)
                   ((:arrow-ns)           :system-cursor-sizens)
                   ((:grab)               :system-cursor-hand) ;not perfect
                   ((:help)               :system-cursor-hand) ;not perfect
                   ((:horizontal-scroll :horizontal-thumb :scroll-left :scroll-right)
                    :system-cursor-sizewe)
                   ((:vertical-scroll :vertical-thumb :scroll-up :scroll-down)
                    :system-cursor-sizens)
                   ((:lower-left :upper-right) :system-cursor-sizenesw)
                   ((:lower-right :upper-left) :system-cursor-sizenwse)
                   ;; Not perfect either.
                   ((:vertical-pointer)   :system-cursor-arrow)
                   ((:pencil)             :system-cursor-crosshair)
                   ((:rotate)             :system-cursor-sizeall)
                   ((:choose)             :system-cursor-hand))))

;; https://wiki.libsdl.org/SDL2/SDL_WindowFlags
(autowrap:define-bitmask-from-enum
    (sdl-window-flags sdl2-ffi:sdl-window-flags))

;;; https://wiki.libsdl.org/SDL_Event - describes the event data structure.
;;; CL-SDL2 provides an abstraction that allows referring to SDL2 constants as
;;; keywords (via autowrap) - for example SDL_QuitEvent becomes :QUIT. Event
;;; types will be used to specialize the function HANDLE-SDL2-EVENT.

;;; https://wiki.libsdl.org/SDL_Event
(defvar *event-type-accessors*
  '(((:audiodeviceadded :audiodeviceremoved)                                     :adevice)
    ((:clipboardupdate)                                                          :common)
    ((:controlleraxismotion)                                                     :caxis)
    ((:controllerbuttondown :controllerbuttonup)                                 :cbutton)
    ((:controllerdeviceadded :controllerdeviceremoved :controllerdeviceremapped) :cdevice)
    ((:dollargesture :dollarrecord)                                              :dgesture)
    ((:dropfile :droptext :dropbegin :dropcomplete)                              :drop)
    ((:fingermotion :fingerdown :fingerup)                                       :tfinger)
    ((:keydown :keyup)                                                           :key)
    ((:joyaxismotion)                                                            :jaxis)
    ((:joyballmotion)                                                            :jball)
    ((:joyhatmotion)                                                             :jhat)
    ((:joybuttondown :joybuttonup)                                               :jbutton)
    ((:joydeviceadded :joydeviceremoved)                                         :jdevice)
    ((:mousemotion)                                                              :motion)
    ((:mousebuttondown :mousebuttonup)                                           :button)
    ((:mousewheel)                                                               :wheel)
    ((:multigesture)                                                             :mgesture)
    ((:quit)                                                                     :quit)
    ((:syswmevent)                                                               :syswm)
    ((:textediting)                                                              :edit)
    ;; Only available when cl-sdl2 upstream or the local user updates the spec
    ;; files -- CMM 2026-09-10
    ;; ((:textediting-ext)                                                           :edit-ext)
    ((:textinput)                                                                :text)
    ((:userevent)                                                                :user)
    ((:windowevent)                                                              :window)))

;;; https://wiki.libsdl.org/SDL_WindowEventID
(autowrap:define-enum-from-constants (windowevent.event)
  sdl2-ffi:+sdl-windowevent-none+
  sdl2-ffi:+sdl-windowevent-shown+
  sdl2-ffi:+sdl-windowevent-hidden+
  sdl2-ffi:+sdl-windowevent-exposed+
  sdl2-ffi:+sdl-windowevent-moved+
  sdl2-ffi:+sdl-windowevent-resized+      ; always preceded by size-changed
  sdl2-ffi:+sdl-windowevent-size-changed+ ; use this event to handle all resizes
  sdl2-ffi:+sdl-windowevent-minimized+
  sdl2-ffi:+sdl-windowevent-maximized+
  sdl2-ffi:+sdl-windowevent-restored+
  sdl2-ffi:+sdl-windowevent-enter+
  sdl2-ffi:+sdl-windowevent-leave+
  sdl2-ffi:+sdl-windowevent-focus-gained+
  sdl2-ffi:+sdl-windowevent-focus-lost+
  sdl2-ffi:+sdl-windowevent-close+
  sdl2-ffi:+sdl-windowevent-take-focus+
  sdl2-ffi:+sdl-windowevent-hit-test+)

(autowrap:define-enum-from-constants (display-orientation)
  sdl2-ffi:+sdl-orientation-unknown+
  sdl2-ffi:+sdl-orientation-landscape+
  sdl2-ffi:+sdl-orientation-landscape-flipped+
  sdl2-ffi:+sdl-orientation-portrait+
  sdl2-ffi:+sdl-orientation-portrait-flipped+)


;;; SDL2 is expected to run in the main thread.

(defparameter *multiprocessing-p* clim-sys:*multiprocessing-p*)

(defvar *initialized-p* nil)
(defvar *initialized-cv* (clim-sys:make-condition-variable))
(defvar *initialized-lock* (clim-sys:make-lock "SDL2 init cv lock"))

(defvar *connection-lost-p* nil)
(defvar *x11-display* nil)
(defvar *text-owners* '()
  "The X window that owned each selection after our last text, as a property list.")
(defvar *half-quit-p* nil)

(define-condition sdl2-connection-lost (error) ()
  (:report "The connection to the window system is lost."))

(define-condition sdl2-loop-ended (sdl2-connection-lost) ()
  (:report "SDL2 is not initialized, or its loop has ended."))

(defvar *process-exits-p* nil)

(defun call-x11 (name &rest pointers)
  (alx:when-let ((function (cffi:foreign-symbol-pointer name)))
    (destructuring-bind (&optional (a (cffi:null-pointer)) (b (cffi:null-pointer))
                           (c (cffi:null-pointer)) (d (cffi:null-pointer))
                           (e (cffi:null-pointer)) (f (cffi:null-pointer))
                           (g (cffi:null-pointer)) (h (cffi:null-pointer)))
        pointers
      (cffi:foreign-funcall-pointer function () :pointer a :pointer b :pointer c :pointer d
                                                :pointer e :pointer f :pointer g :pointer h
                                                :pointer))))

(cffi:defcallback handle-connection-error :int ((display :pointer))
  (unless (and *x11-display* (cffi:pointer-eq display *x11-display*))
    (error 'sdl2-connection-lost))
  0)

;;; The handler that Xlib has by itself ends the process. A request can always fail, since any
;;; window can be gone by the time that the server reads the request. SDL2 wakes its loop with an
;;; event to one of the windows, on another connection and in the process that pushes an event,
;;; so this runs in any process. A handler must not make requests, and it must return.
;;;
;;; Xlib has one handler for all connections of the process. If another library has set one, it
;;; keeps the errors of every display that is not known to be the one of SDL2.
(defvar *other-error-handler* nil
  "The handler for X errors that another library had set before SDL2 started, or NIL.")

(cffi:defcallback log-request-error :int ((display :pointer) (event :pointer))
  (cond ((and *other-error-handler*
              (not (and *x11-display* (cffi:pointer-eq display *x11-display*))))
         (cffi:foreign-funcall-pointer *other-error-handler* ()
                                       :pointer display :pointer event :int))
        (t
         (unless *connection-lost-p*
           (handler-case
               (log:warn "X error ~d for request ~d.~d about the resource #x~x"
                         (cffi:mem-ref event :uint8 32) (cffi:mem-ref event :uint8 33)
                         (cffi:mem-ref event :uint8 34) (cffi:mem-ref event :unsigned-long 16))
             (error () nil)))
         0)))

(defun load-x11 ()
  (sb-alien:load-shared-object "libX11.so.6" :dont-save t))

(defun handle-request-errors ()
  (let* ((own (cffi:callback log-request-error))
         (other (call-x11 "XSetErrorHandler" own)))
    (unless (cffi:pointer-eq other own)
      (call-x11 "XSetErrorHandler")
      (let ((default (call-x11 "XSetErrorHandler" own)))
        (setf *other-error-handler* (if (cffi:pointer-eq other default) nil other))))))

(defun stop-handling-request-errors ()
  "Put back the handler from before, unless another library has set its own meanwhile."
  (when (cffi:foreign-symbol-pointer "XSetErrorHandler")
    (let ((current (call-x11 "XSetErrorHandler" (or *other-error-handler* (cffi:null-pointer)))))
      (unless (cffi:pointer-eq current (cffi:callback log-request-error))
        (call-x11 "XSetErrorHandler" current)))))

(cffi:defcallback note-lost-connection :void ((display :pointer) (data :pointer))
  (declare (ignore display data))
  (unless *connection-lost-p*
    (setf *connection-lost-p* t)
    (sdl2:push-user-event :clim-sdl2-connection-lost nil)))

(defconstant +sdl-syswm-x11+ 2)

;;; SDL2 gets a click from the device, and once more when a window manager that held it back
;;; lets it go. It knows the second one only while the button is down, so a short click comes
;;; twice. The X server gives both the same time. SDL2 hides that time, but passes on every X
;;; event just before the event that it makes of it.
(defconstant +sdl-syswmevent+ #x201)
(defconstant +sdl-mousemotion+ #x400)
(defconstant +sdl-mousebuttondown+ #x401)
(defconstant +sdl-mousebuttonup+ #x402)
(defconstant +x11-button-press+ 4)
(defconstant +x11-button-release+ 5)
(defconstant +x11-generic-event+ 35)

(defvar *x11-button-time* nil)
(defvar *last-button-events* '()
  "For a press and for a release, the time, window and button of the last one.")

(defun x11-button-time (x11-event)
  "The time of a press or release, which XInput2 has in the data of a generic event. An event of
SEND-BUTTON-RELEASE has the time 0."
  (flet ((button-event-p (type)
           (<= +x11-button-press+ type +x11-button-release+)))
    (let ((type (cffi:mem-ref x11-event :int)))
      (cond ((button-event-p type)
             (cffi:mem-ref x11-event :unsigned-long 56))
            ((and (= type +x11-generic-event+)
                  (button-event-p (cffi:mem-ref x11-event :int 36)))
             (let ((data (cffi:mem-ref x11-event :pointer 48)))
               (unless (cffi:null-pointer-p data)
                 (cffi:mem-ref data :unsigned-long 40))))))))

;;; SDL2 forgets its keys when the keyboard leaves, and takes the first press of a key that is still
;;; held for a new one. The X server tells which keys are down right after the keyboard has come.
;;; To ask it later would be wrong, as it also knows of the key that is pressed just then.
(defconstant +sdl-keydown+ #x300)
(defconstant +x11-key-press+ 2)
(defconstant +x11-key-release+ 3)
(defconstant +x11-focus-in+ 9)
(defconstant +x11-keymap-notify+ 11)

(defvar *x11-focus-came-p* nil
  "Whether the last X event said that the keyboard has come.")
(defvar *x11-held-keys* '()
  "For each key that was down when the keyboard came, its code and the time of its last release.")
(defvar *x11-held-press-p* nil
  "Whether the last X event was a press of one of *X11-HELD-KEYS*.")
(defvar *held-presses* '()
  "The scan codes of such presses that the port has not handled yet.")

(defun x11-key-event (x11-event)
  "The type, key and time of a press or release of a key, which can be an event of XInput2."
  (flet ((key-event-p (type)
           (<= +x11-key-press+ type +x11-key-release+)))
    (let ((type (cffi:mem-ref x11-event :int)))
      (cond ((key-event-p type)
             (values type (cffi:mem-ref x11-event :unsigned-int 84)
                     (cffi:mem-ref x11-event :unsigned-long 56)))
            ((and (= type +x11-generic-event+)
                  (key-event-p (cffi:mem-ref x11-event :int 36)))
             (let ((data (cffi:mem-ref x11-event :pointer 48)))
               (unless (cffi:null-pointer-p data)
                 (values (cffi:mem-ref x11-event :int 36) (cffi:mem-ref data :int 56)
                         (cffi:mem-ref data :unsigned-long 40)))))))))

(defun x11-keys-down (x11-event)
  (loop for key from 8 below 256
        when (logbitp (mod key 8) (cffi:mem-aref x11-event :uint8 (+ 40 (floor key 8))))
          collect key))

(defun held-key-event-p (type key time)
  "Whether a press is one of a key that was down when the keyboard came. A key that is held gives a
release and a press with the same time."
  (alx:when-let ((held (assoc key *x11-held-keys*)))
    (cond ((= type +x11-key-release+)
           (setf (cdr held) time)
           nil)
          ((member (cdr held) (list nil time))
           t)
          (t
           (setf *x11-held-keys* (remove held *x11-held-keys*))
           nil))))

(defun note-x11-key-event (x11-event)
  (let ((focus-came-p (shiftf *x11-focus-came-p* nil))
        (event-type (cffi:mem-ref x11-event :int)))
    (setf *x11-held-press-p* nil)
    (cond ((= event-type +x11-focus-in+)
           (setf *x11-focus-came-p* t
                 *x11-held-keys* '()))
          ((= event-type +x11-keymap-notify+)
           (when focus-came-p
             (setf *x11-held-keys* (mapcar #'list (x11-keys-down x11-event)))))
          (t
           (multiple-value-bind (type key time) (x11-key-event x11-event)
             (when type
               (setf *x11-held-press-p* (held-key-event-p type key time))))))))

;;; SDL2 says nothing of a window that a window manager has taken out of its frame by the time that
;;; SDL2 reads that the window is hidden. If the window manager hides only the frame, for another
;;; desktop, the window itself is not hidden, but the pointer leaves it.
;;; A request made here would run at once, inside of SDL2.
(defconstant +x11-leave-notify+ 8)
(defconstant +x11-unmap-notify+ 18)

(defun note-x11-hiding-event (x11-event)
  (let ((type (cffi:mem-ref x11-event :int)))
    (when (and (or (= type +x11-unmap-notify+) (= type +x11-leave-notify+))
               (plusp (cffi:foreign-funcall "SDL_GetMouseState" :pointer (cffi:null-pointer)
                                                                :pointer (cffi:null-pointer) :uint32)))
      (if (= type +x11-unmap-notify+)
          (sdl2:push-user-event :clim-release-buttons-in
                                (list (cffi:mem-ref x11-event :unsigned-long 40) t))
          (sdl2:push-user-event :clim-release-buttons-in
                                (list (cffi:mem-ref x11-event :unsigned-long 32) nil))))))

;;; When the pointer comes back to a window with a button held, SDL2 notes the new place too early and
;;; then drops the motion to it as one that changes nothing. It goes on with the old place outside, and
;;; the next press belongs to no window. An event of a grab is only a motion for SDL2. The first of the
;;; two repeats the old place, so that the second one is a change. The program does not get to know of
;;; the first one, nor of the second one if SDL2 has told it the new place already.
(defconstant +x11-enter-notify+ 7)
(defconstant +x11-notify-grab+ 1)
(defconstant +old-place+ 1)
(defconstant +new-place+ 2)

(defvar *x11-place* nil
  "+OLD-PLACE+ or +NEW-PLACE+ if the last X event was one of PUT-BACK-X11-MOTION.")
(defvar *last-motion* nil
  "The window and the place of the last motion that the port got.")

(defun put-back-x11-motion (x11-event place x y)
  "Let SDL2 read next that the pointer is at X and Y in the window of the crossing event X11-EVENT.
PLACE stands for the inner window, which SDL2 does not look at."
  (cffi:with-foreign-object (event :uint8 192)
    (dotimes (index 192)
      (setf (cffi:mem-aref event :uint8 index) (cffi:mem-aref x11-event :uint8 index)))
    (setf (cffi:mem-ref event :int) +x11-leave-notify+
          (cffi:mem-ref event :unsigned-long 48) place
          (cffi:mem-ref event :int 64) x
          (cffi:mem-ref event :int 68) y
          (cffi:mem-ref event :int 80) +x11-notify-grab+)
    (call-x11 "XPutBackEvent" (cffi:mem-ref x11-event :pointer 24) event)))

(defun hidden-motion-p (window-id x y)
  (let ((motion (list window-id x y)))
    (or (eql *x11-place* +old-place+)
        (and (eql *x11-place* +new-place+)
             (equal motion *last-motion*))
        (progn (setf *last-motion* motion)
               nil))))

(defun note-x11-return (x11-event)
  (setf *x11-place* (when (= +x11-leave-notify+ (cffi:mem-ref x11-event :int))
                      (find (cffi:mem-ref x11-event :unsigned-long 48)
                            (list +old-place+ +new-place+))))
  (when (= +x11-enter-notify+ (cffi:mem-ref x11-event :int))
    (cffi:with-foreign-objects ((old-x :int) (old-y :int))
      (let ((held (cffi:foreign-funcall "SDL_GetMouseState" :pointer old-x :pointer old-y :uint32))
            (focus (cffi:foreign-funcall "SDL_GetMouseFocus" :pointer)))
        (when (and (plusp held)
                   (not (cffi:null-pointer-p focus))
                   (eql (cffi:mem-ref x11-event :unsigned-long 32)
                        (alx:when-let ((window (nth-value 1 (find-x11-window focus))))
                          (cffi:pointer-address window))))
          (put-back-x11-motion x11-event +new-place+ (cffi:mem-ref x11-event :int 64)
                               (cffi:mem-ref x11-event :int 68))
          (put-back-x11-motion x11-event +old-place+
                               (cffi:mem-ref old-x :int) (cffi:mem-ref old-y :int)))))))

(defun repeated-button-event-p (type window-id button)
  (when (and *x11-button-time* (plusp *x11-button-time*))
    (let ((event (list *x11-button-time* window-id button)))
      (or (equal event (getf *last-button-events* type))
          (progn (setf (getf *last-button-events* type) event)
                 nil)))))

(cffi:defcallback keep-event-p :int ((data :pointer) (event :pointer))
  (declare (ignore data))
  (let ((type (cffi:mem-ref event :uint32)))
    (sdl2-bool
     (cond ((= type +sdl-syswmevent+)
            (let ((message (cffi:mem-ref event :pointer 8)))
              (when (= +sdl-syswm-x11+ (cffi:mem-ref message :int 4))
                (let ((x11-event (cffi:inc-pointer message 8)))
                  (note-x11-key-event x11-event)
                  (note-x11-hiding-event x11-event)
                  (note-x11-return x11-event)
                  (setf *x11-button-time* (x11-button-time x11-event)))))
            nil)
           ((= type +sdl-keydown+)
            (when *x11-held-press-p*
              (alx:appendf *held-presses* (list (cffi:mem-ref event :int 16))))
            t)
           ((= type +sdl-mousemotion+)
            (not (hidden-motion-p (cffi:mem-ref event :uint32 8)
                                  (cffi:mem-ref event :int 20) (cffi:mem-ref event :int 24))))
           ((or (= type +sdl-mousebuttondown+) (= type +sdl-mousebuttonup+))
            (not (repeated-button-event-p type (cffi:mem-ref event :uint32 8)
                                          (cffi:mem-ref event :uint8 16))))
           (t t)))))

(defun drop-repeated-button-events ()
  (setf *x11-button-time* nil
        *last-button-events* '()
        *x11-place* nil
        *last-motion* nil
        *x11-focus-came-p* nil
        *x11-held-keys* '()
        *x11-held-press-p* nil
        *held-presses* '())
  (cffi:foreign-funcall "SDL_SetEventFilter" :pointer (cffi:callback keep-event-p)
                                             :pointer (cffi:null-pointer) :void)
  (cffi:foreign-funcall "SDL_EventState" :uint32 +sdl-syswmevent+ :int 1 :uint8))

(defun find-x11-window (window)
  "The X display and the X window of an SDL2 window, or NIL."
  (cffi:with-foreign-object (info :uint8 256)
    (cffi:foreign-funcall "SDL_GetVersion" :pointer info :void)
    (when (and (= 1 (cffi:foreign-funcall "SDL_GetWindowWMInfo"
                                          :pointer (autowrap:ptr window) :pointer info :int))
               (= +sdl-syswm-x11+ (cffi:mem-ref info :int 4)))
      (values (cffi:mem-ref info :pointer 8)
              (cffi:make-pointer (cffi:mem-ref info :unsigned-long 16))))))

(defun watch-connection (window)
  (unless *x11-display*
    (alx:when-let ((display (find-x11-window window)))
      (load-x11)
      (when (cffi:foreign-symbol-pointer "XSetIOErrorExitHandler")
        (setf *x11-display* display)
        (call-x11 "XSetIOErrorHandler" (cffi:callback handle-connection-error))
        (call-x11 "XSetIOErrorExitHandler" display (cffi:callback note-lost-connection))))))

(defun sdl2-thread-p ()
  (or (and (null *multiprocessing-p*) *initialized-p*)
      (eq (clim-sys:current-process) *initialized-p*)))

(defun assert-sdl2-thread ()
  (assert (sdl2-thread-p)))

(defun %init-sdl2 ()
  (unless *initialized-p*
    (when *half-quit-p*
      (error "SDL2 cannot be started again after its server was shut down."))
    (setf *connection-lost-p* nil
          *x11-display* nil
          *text-owners* '())
    ;; Otherwise every application keeps the monitor awake.
    (sdl2-ffi.functions:sdl-set-hint "SDL_VIDEO_ALLOW_SCREENSAVER" "1")
    (sdl2-ffi.functions:sdl-init (autowrap:mask-apply 'sdl-init-flags '(:video :events)))
    ;; Otherwise SDL2 drops a click that comes together with the focus.
    (sdl2-ffi.functions:sdl-set-hint "SDL_MOUSE_FOCUS_CLICKTHROUGH" "1")
    ;; Otherwise the first drawing replaces the X window by one for OpenGL, and
    ;; the window is unmapped and mapped again. Wayland has no other way to draw.
    (when (equal (sdl2-ffi.functions:sdl-get-current-video-driver) "x11")
      (sdl2-ffi.functions:sdl-set-hint "SDL_FRAMEBUFFER_ACCELERATION" "0")
      (load-x11)
      (handle-request-errors)
      (drop-repeated-button-events))
    (clim-sys:with-lock-held (*initialized-lock*)
      (setf *initialized-p* (clim-sys:current-process))
      (clim-sys:condition-notify *initialized-cv*))
    (log:info "Hello!")))

(defun %quit-sdl2 ()
  (when *initialized-p*
    (log:info "Good bye.")
    (setf *initialized-p* nil)
    (handler-case (sdl2-ffi.functions:sdl-quit)
      (sdl2-connection-lost ()
        (setf *half-quit-p* t)))
    (stop-handling-request-errors)))

(defun %read-sdl2 (event timeout)
  (let ((rc (if (null timeout)
                (sdl2-ffi.functions:sdl-wait-event event)
                (sdl2-ffi.functions:sdl-wait-event-timeout event timeout))))
    (= rc 1)))

;;; This implements semantics of process-next-event but without distributing
;;; the event - there is no need for the port argument.
(defun %next-sdl2 (wait-function timeout)
  (when (maybe-funcall wait-function)
    (return-from %next-sdl2 (values nil :wait-function)))
  (sdl2:with-sdl-event (event)
    (alx:if-let ((ev (%read-sdl2 event timeout)))
      (let ((event-type (sdl2:get-event-type event)))
        (values (handle-sdl2-event event-type event) event-type))
      (if (maybe-funcall wait-function)
          (values nil :wait-function)
          (values nil :timeout)))))

;;; The function HANDLE-SDL2-EVENT performs libsdl calls and must be called
;;; from the same thread. All methods for that function must be specified with
;;; DEFINE-SDL2-HANDLER, or a macro DEFINE-SDL2-REQUEST that is used to define
;;; also functions that perform safe asynchronous calls with user-specified
;;; events.

(defgeneric handle-sdl2-event (key event)
  (:method (key event)
    (log:debug "Ignoring ~s ~a" key event)))

;;; Requests are submitted in a slightly roundabout way to ensure receiving
;;; results from the requesting thread:
;;;
;;; - the request pushes an sdl event with a queue to read the result
;;; - the main thread reads the event and invokes the event handler
;;; - the event handler sends the return value by a received queue
;;;
;;; When the request is not synchronized (default), then no queue is send and
;;; the return value is ignored.
;;;
;;; Any thread may make a request, and CL-SDL2 keeps the user data of the events
;;; in a table that is not synchronized.
(unless (sb-ext:hash-table-synchronized-p sdl2::*user-events*)
  (setf sdl2::*user-events* (make-hash-table :synchronized t)))

(defstruct (failed-request (:constructor make-failed-request (condition)))
  "The reply to a request whose body signalled CONDITION."
  (condition (error "required") :read-only t))

(defun reply-value (reply)
  "The value of REPLY in the process that made the request, where an error belongs."
  (if (failed-request-p reply)
      (error (failed-request-condition reply))
      reply))

(defun answer-request (name queue function)
  "Call FUNCTION in the SDL2 thread and send its value to QUEUE, which is NIL if nobody
waits. An error goes to QUEUE or into the log, and the loop goes on; only a lost
connection concerns the loop itself."
  (let ((reply nil))
    (unwind-protect
         (block nil
           (handler-bind ((serious-condition
                            (lambda (condition)
                              (setf reply (make-failed-request condition))
                              (unless (typep condition 'sdl2-connection-lost)
                                (unless queue
                                  (log:error "The request ~s failed: ~a" name condition))
                                (return)))))
             (setf reply (funcall function))))
      (when queue
        (tch:push-queue reply queue)))
    reply))

(defun sdl2-loop-ended-p (process)
  (not (and process (clim-sys:process-state process))))

(defun refuse-request ()
  "Signal that nobody answers. While the program ends, return NIL instead: its processes are
being terminated, and the requests come from their cleanup."
  (unless *process-exits-p*
    (cerror "Ignore request" 'sdl2-loop-ended)))

(defun await-reply (queue process)
  "Wait for what PROCESS answers. Another loop may have started since the request."
  (loop
    ;; The loop may send its last reply and end while this process waits.
    (let ((ended (sdl2-loop-ended-p process)))
      (multiple-value-bind (reply answeredp) (tch:try-pop-queue queue :timeout (if ended 0 0.5))
        (cond (answeredp
               (return (reply-value reply)))
              (*connection-lost-p*
               (error 'sdl2-connection-lost))
              (ended
               (return (refuse-request))))))))

;;; FIXME queues should be reused (make a pool).
;;; NIH implement our own "user events" similar to cl-sdl2
;;; FIXME we want to return multiple values from handlers
(defmacro define-sdl2-request (name args &body body)
  (assert (null (intersection args lambda-list-keywords)))
  (alx:with-gensyms (sync queue process timeout)
    (let ((event-type (intern (format nil "CLIM-~a" name) :keyword))
          (user-data `(list ,@args :synchronize ,queue))
          (user-data-no-sync `(list ,@args)))
      `(progn
         (sdl2:register-user-event-type ,event-type)
         (defun ,name (,@args &key ((:synchronize ,sync) nil))
           (cond
             ((sdl2-thread-p)
              (call-with-port (lambda ()
                                (handle-sdl2-event ,event-type ,user-data-no-sync))))
             (*connection-lost-p*
              (error 'sdl2-connection-lost))
             ((sdl2-loop-ended-p *initialized-p*)
              (refuse-request))
             ((null ,sync)
              (sdl2:push-user-event ,event-type ,user-data-no-sync)
              nil)
             ((let ((,queue (tch:make-queue))
                    (,process *initialized-p*)
                    (,timeout (and (numberp ,sync) ,sync)))
                (sdl2:push-user-event ,event-type ,user-data)
                (if ,timeout
                    (reply-value (tch:try-pop-queue ,queue :timeout ,timeout))
                    (await-reply ,queue ,process))))))
         (define-sdl2-handler (^event ,event-type) ,args
           (assert-sdl2-thread)
           (block ,name ,@body))))))

(defmacro define-sdl2-handler ((event type) args &body body)
  (alx:with-gensyms (event-key)
    `(defmethod handle-sdl2-event ((,event-key (eql ,type)) ,event)
       (declare (ignorable ,event-key ,event))
       ,@(expand-handler-for-event event type args body))))

(defun expand-handler-for-event (event-var event-type args body)
  (alx:if-let ((r-key (second (find event-type *event-type-accessors*
                                    :key #'first :test #'member))))
    (expand-handler-for-core-event event-var r-key args body)
    (expand-handler-for-user-event event-var event-type args body)))

(defun expand-handler-for-core-event (event-var reference args body)
  (when (null args)
    (return-from expand-handler-for-core-event body))
  `((let ,(loop for arg-name in args
                for arg-key = (alx:make-keyword arg-name)
                for arg-val = `(plus-c:c-ref
                                ,event-var sdl2-ffi:sdl-event ,reference ,arg-key)
                collect `(,arg-name ,arg-val))
      (declare (ignorable ,@args))
      ,@body)))

(defun expand-user-event-args (event-var)
  ;; When the event-var is a list then we are called "directly" so there is no
  ;; need get user data from the event. Otherwise it is an asynchronous call.
  `(if (listp ,event-var)
       ,event-var
       (let ((code (plus-c:c-ref ,event-var sdl2-ffi:sdl-event :user :code)))
         (prog1 (sdl2::get-user-data code)
           (sdl2::free-user-data code)))))

(defun expand-handler-for-user-event (event-var event-type args body)
  (alx:with-gensyms (queue function)
    `((destructuring-bind (,@args &key ((:synchronize ,queue) nil))
          ,(expand-user-event-args event-var)
        (declare (ignorable ,@args))
        (flet ((,function () ,@body))
          (if (listp ,event-var)
              (,function)
              (answer-request ,event-type ,queue #',function)))))))
