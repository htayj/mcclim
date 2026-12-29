(in-package #:mcclim-sdl2)

;;; Handling the keyboard with SDL2.

;;; Requests
(define-sdl2-request sdl2-get-keyboard-focus ()
  (let* ((win (sdl2-ffi.functions:sdl-get-keyboard-focus))
         (wid (sdl2-ffi.functions:sdl-get-window-id win)))
    (find-sdl2-resource *sdl2-port* wid)))

(define-sdl2-request sdl2-grab-keyboard (mirror grabbed)
  (let ((window (sdl2-mirror-window mirror)))
    (sdl2-ffi.functions:sdl-set-window-keyboard-grab window grabbed)))

(define-sdl2-request sdl2-get-modifier-state ()
  (sdl2-mod-to-clim-mod (sdl2-ffi.functions:sdl-get-mod-state)))

(defmethod port-modifier-state ((port sdl2-port))
  (sdl2-get-modifier-state :synchronize t))

(defun last-modifier-state (port)
  (or (slot-value port 'last-modifier-state)
      (setf (last-modifier-state port) (port-modifier-state port))))

;;; Keyboard SDL2 event handlers.
;;;
;;; McCLIM specifies a standard set of keys that have defined names. Some of
;;; them are expected to be mapped to characters. SDL handles text input
;;; differently than direct key-release and key-press events: all :keyup and
;;; :keydown SDL events are related to the keyboard's key matrix and all
;;; locale influenced input is handled with :textinput, :textinput-ext, and
;;; :textediting events.
;;;
;;; SDL emits both these "key matrix events" and "locale influenced events"
;;; simultaneously which complicates input handling for McCLIM. The "locale
;;; events" are also used by SDL2 for IME input processing. We handle this in
;;; McCLIM by ignoring the :keyup and :keydown events when the :textediting or
;;; :textinput events are more appropriate, as determined by the
;;; DEFER-TO-TEXT-INPUT-P heuristic below. A release follows the decision for its press,
;;; although the modifiers can have changed between them.

(defparameter *command-modifiers* (logior +control-key+ +meta-key+ +super-key+ +hyper-key+))

(defun defer-to-text-input-p (port character modifier-state)
  "Whether a press comes as text. If IME is active, we still want to have direction and
modified key presses handled by SDL."
  (and (ime-enabled-p port)
       character
       (graphic-char-p character)
       (not (logtest modifier-state *command-modifiers*))
       (not (alx:when-let ((sheet (climi::keyboard-input-target port)))
              (sheet-wants-key-events-p sheet)))))

(defun key-deferred-p (port class scancode key-code character modifier-state repeatp)
  (let ((deferred (defer-to-text-input-p port character modifier-state))
        (decisions (key-decisions port)))
    (setf (command-characters port) '())
    (ecase class
      (key-press-event
       ;; SDL sends the text of some of these keys too, right after the press.
       (when (logtest modifier-state *command-modifiers*)
         (setf (command-characters port)
               (list* character (when (< key-code char-code-limit)
                                  (list (code-char key-code))))))
       (unless (and repeatp (eq (gethash scancode decisions) :event))
         (setf (gethash scancode decisions) (if deferred :text :event)))
       deferred)
      (key-release-event
       (let ((decision (gethash scancode decisions)))
         (remhash scancode decisions)
         (if decision (eq decision :text) deferred))))))

(defun forget-keys (port)
  "Another window may get the releases of the keys that are held now."
  (clrhash (key-decisions port))
  (setf (command-characters port) '()))

(defun process-keyboard-event (window-id keysym class &optional repeatp)
  (with-sdl2-window (mirror port) window-id
    (let ((sheet (sdl2-resource-clim-object mirror))
          (pointer (port-pointer port))
          (scancode (plus-c:c-ref keysym sdl2-ffi:sdl-keysym :scancode))
          (key-code (plus-c:c-ref keysym sdl2-ffi:sdl-keysym :sym))
          (modifier (plus-c:c-ref keysym sdl2-ffi:sdl-keysym :mod)))
      (multiple-value-bind (mod-state key-name character)
          (sdl2-key-to-clim-key scancode key-code modifier)
        (setf (last-modifier-state port) mod-state)
        (when (key-deferred-p port class scancode key-code character mod-state repeatp)
          (return-from process-keyboard-event nil))
        (multiple-value-bind (x y)
            (climi::sheet-pointer-position sheet pointer)
          (make-instance class
                         :sheet sheet :x x :y y
                         :modifier-state mod-state
                         ;; :scan-code scancode
                         ;; :scan-name scanname
                         :key-code key-code
                         :key-name key-name
                         :key-character character
                         :repeat-p repeatp))))))

(defun held-press-p (scancode)
  (when (member scancode *held-presses*)
    (setf *held-presses* (remove scancode *held-presses* :count 1))
    t))

(define-sdl2-handler (ev :keydown) (window-id keysym repeat)
  (let ((held-p (held-press-p (plus-c:c-ref keysym sdl2-ffi:sdl-keysym :scancode))))
    (process-keyboard-event window-id keysym 'key-press-event (or held-p (plusp repeat)))))

(define-sdl2-handler (ev :keyup) (window-id keysym)
  (process-keyboard-event window-id keysym 'key-release-event))

;;; The support for IME.
;;; https://wiki.libsdl.org/SDL2/Tutorials-TextInput
;;;
;;; There is no way to correlate keyboard input with text input in SDL2, we
;;; manually translate keys to characters because. This works fine for basic
;;; ASCII editing.

;;;
;;; We either receive duplicated events (i.e M-b will produce [:b :meta] key
;;; press and "b" text input, which is ignored here) or there is no text input
;;; event when control is pressed (that's not deterministic it seems). For SDL2
;;; description see:
;;;
;;;     https://github.com/libsdl-org/SDL/issues/5977
;;;
(defun text-of-command-p (string characters)
  (and (= (length string) 1)
       (some (lambda (character)
               (and character (char-equal character (char string 0))))
             characters)))

(define-sdl2-handler (ev :textinput) (window-id text)
  (with-sdl2-window (mirror port) window-id
    (when (ime-enabled-p port)
      (alx:when-let* ((focused-sheet (climi::keyboard-input-target port))
                      (string (cffi:foreign-string-to-lisp
                               (plus-c:c-ref ev sdl2-ffi:sdl-event :text :text plus-c:&))))
        (setf (composition-sheet port) nil)
        (unless (text-of-command-p string (shiftf (command-characters port) '()))
          (distribute-event port
                            (make-instance 'window-ime-commit-event
                                           :sheet focused-sheet
                                           :text string)))))))

;;; NB: For desktop systems, text input is enabled by default in SDL2 but we
;;; also explicitly enable it in the IME flow.
;;; CMM 2026-10-18
(define-sdl2-handler (ev :textediting) (window-id text start length)
  (with-sdl2-window (mirror port) window-id
    (alx:when-let ((focused-sheet (climi::keyboard-input-target port)))
      (let ((string (cffi:foreign-string-to-lisp
                     (plus-c:c-ref ev sdl2-ffi:sdl-event :edit :text plus-c:&))))
        (setf (composition-sheet port) (when (plusp (length string)) focused-sheet))
        (distribute-event port
                          (make-instance 'window-ime-preedit-event
                                         :sheet focused-sheet
                                         :text string
                                         :cursor-start start
                                         :cursor-end (+ start length)))))))

;;; This event is useful for IME long text input between IME commit
;;; events. Unfortunately upstream cl-sdl2 doesn't generate access to it at
;;; this time. The user or upstream needs to update the cl-sdl2 spec files to
;;; access this event. -- CMM 2026-09-10
#+(or)
(define-sdl2-handler (ev :textediting-ext) (text start length)
  (alx:when-let* ((port *sdl2-port*)
                  (focused-sheet (climi::keyboard-input-target port)))
    (distribute-event port
                      (make-instance 'window-ime-preedit-event
                                     :sheet focused-sheet
                                     :text text
                                     :cursor-start start
                                     :cursor-end (+ start length)))))

(define-sdl2-request sdl2-text-input-active-p ()
  (sdl2-ffi.functions:sdl-is-text-input-active))

#+(or)
(define-sdl2-request sdl2-text-input-shown-p ()
  (sdl2-ffi.functions:sdl-is-text-input-shown))

(define-sdl2-request sdl2-start-text-input ()
  (sdl2-ffi.functions:sdl-start-text-input))

(define-sdl2-request sdl2-set-text-input-rect (x y w h)
  (sdl2-ffi.functions:sdl-set-text-input-rect (sdl2:make-rect x y w h)))

;;; SDL_ClearComposition does nothing on X11. The input method starts anew when text input does.
(define-sdl2-request sdl2-restart-text-input ()
  (when (= 1 (sdl2-ffi.functions:sdl-is-text-input-active))
    (sdl2-ffi.functions:sdl-stop-text-input)
    (sdl2-ffi.functions:sdl-start-text-input)))

(defmethod port-discard-composition ((port sdl2-port))
  (sdl2-restart-text-input)
  (alx:when-let ((sheet (shiftf (composition-sheet port) nil)))
    (distribute-event port (make-instance 'window-ime-preedit-event :sheet sheet))))

(defmethod set-mirror-ime :after ((port sdl2-port) sheet enabled-p)
  (declare (ignore sheet enabled-p))
  (if (ime-enabled-p port)
      (sdl2-start-text-input)
      (port-discard-composition port)))

(defmethod set-mirror-ime-region :after ((port sdl2-port) sheet region)
  (declare (ignore port))
  (unless (eq +nowhere+ region)
    (with-bounding-rectangle* (x y :width w :height h) region
      (sdl2-set-text-input-rect (climi::round-coordinate x)
                                (climi::round-coordinate y)
                                (climi::round-coordinate w)
                                (climi::round-coordinate h)))))

#+ (or)
;;; Mentioned, but not documented(!)
(define-sdl2-handler (ev :keymapchanged) ()
  (log:debug "Keymap changed (???)"))
