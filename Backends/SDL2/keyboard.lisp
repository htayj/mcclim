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

;;; Keyboard SDL2 event handlers.
;;;
;;; FIXME McCLIM specifies a standard set of keys that have defined names. Some
;;; of them are expected to be mapped to characters. While SDL handles text
;;; input and keyboard layouts, this is not very useful because there is no
;;; specified way to correlate keys and text. That's why we manually process
;;; keys into a very narrow set of characters (roughly ASCII).

(defun process-keyboard-event (window-id keysym class)
  (with-sdl2-window (mirror port) window-id
    (let ((sheet (sdl2-resource-clim-object mirror))
          (pointer (port-pointer port))
          (scancode (plus-c:c-ref keysym sdl2-ffi:sdl-keysym :scancode))
          (key-code (plus-c:c-ref keysym sdl2-ffi:sdl-keysym :sym))
          (modifier (plus-c:c-ref keysym sdl2-ffi:sdl-keysym :mod)))
      (multiple-value-bind (x y)
          (climi::sheet-pointer-position sheet pointer)
        (multiple-value-bind (mod-state key-name character)
            (sdl2-key-to-clim-key scancode key-code modifier)
          (make-instance class
                         :sheet sheet :x x :y y
                         :modifier-state mod-state
                         ;; :scan-code scancode
                         ;; :scan-name scanname
                         :key-code key-code
                         :key-name key-name
                         :key-character character))))))

(define-sdl2-handler (ev :keydown) (window-id keysym repeat)
  (process-keyboard-event window-id keysym 'key-press-event))

(define-sdl2-handler (ev :keyup) (window-id keysym)
  (process-keyboard-event window-id keysym 'key-release-event))

;;; The support for IME.
;;; https://wiki.libsdl.org/SDL2/Tutorials-TextInput
;;;
;;; There is no way to correlate keyboard input with text input in SDL2, we
;;; manually translate keys to characters because. This works fine for basic
;;; ASCII editing.

;;;
;;; FIXME we either receive duplicated events (i.e M-b will produce [:b :meta]
;;; key press and "b" text input) or there is no text input event when control
;;; is pressed (that's not deterministic it seems). For SDL2 description see:
;;;
;;;     https://github.com/libsdl-org/SDL/issues/5977
;;;
#+ (or)
(define-sdl2-handler (ev :textinput) (window-id text)
  (with-sdl2-window (mirror port) window-id
    (let ((sheet (sdl2-resource-clim-object mirror))
          (modifier-state (port-modifier-state port))
          (string (cffi:foreign-string-to-lisp
                   (plus-c:c-ref ev sdl2-ffi:sdl-event :text :text plus-c:&))))
      (multiple-value-bind (x y)
          (climi::sheet-pointer-position sheet (port-pointer port))
        (make-instance 'text-input-event :sheet sheet :x x :y y
                                         :string string
                                         :modifier-state modifier-state)))))

#+ (or)
;;; This should not happen because we don't call StartTextInput().
(define-sdl2-handler (ev :textediting) (text)
  (let ((string (cffi:foreign-string-to-lisp
                 (plus-c:c-ref ev sdl2-ffi:sdl-event :text :text plus-c:&))))
    (log:warn "Unexpected :TEXTEDITING event (~s)" string)))

#+ (or)
;;; Mentioned, but not documented(!)
(define-sdl2-handler (ev :keymapchanged) ()
  (log:debug "Keymap changed (???)"))
