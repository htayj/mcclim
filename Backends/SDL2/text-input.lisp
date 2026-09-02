;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) copyright 2023-2026 Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; This file contains standard key mappings for SDL2. The underlying backend
;;; reports keyboard events as a SCANCODE, a KEYCODE and a MODIFIER. Text input
;;; it signaled separately by issuing :TEXTINPUT and :TEXTEDITING events, but
;;; this is not very useful for McCLIM, because there is no way to correlate
;;; keys and characters, so events would have duplicates. For that reason, at
;;; least currently, we ignore them and directly coerce SDL2 keyboard events to
;;; CLIM keyboard events by mapping them to key names and characters. The set of
;;; recognized keys and characters is rather limited, but sufficient for basic
;;; editing and standard CLIM gestures.

(in-package #:mcclim-sdl2)

(defparameter *keysym-from-code* (make-hash-table))
(defparameter *keysym-from-name* (make-hash-table))


(defstruct (keysym (:constructor make-keysym
                       (keycode keyname character shift-character)))
  keycode keyname character shift-character)

(defmacro define-keysym (keyname keycode &optional character shift-character)
  `(let ((keysym (make-keysym ,keycode ,keyname ,character ,shift-character)))
     (setf (gethash ,keyname *keysym-from-name*) keysym
           (gethash ,keycode *keysym-from-code*) keysym)))

(defun find-keysym (code-or-name)
  (etypecase code-or-name
    (integer (gethash code-or-name *keysym-from-code*))
    (symbol  (gethash code-or-name *keysym-from-name*))))

(defun sdl2-mod-to-clim-mod (state)
  (flet ((maybe-mod (mod &rest mask)
           (if (plusp (logand state (autowrap:mask-apply 'sdl2-keymod mask)))
               mod
               0)))
    (logior (maybe-mod +shift-key+ :shift)
            (maybe-mod +control-key+ :ctrl)
            (maybe-mod +meta-key+ :lalt)
            (maybe-mod +super-key+ :lgui)
            (maybe-mod +hyper-key+ :rgui))))

(defun sdl2-key-to-clim-key (scancode keycode modifier)
  (declare (ignore scancode))
  (alx:if-let ((keysym (find-keysym keycode)))
    (let ((mod-state (sdl2-mod-to-clim-mod modifier)))
      (values mod-state
              (keysym-keyname keysym)
              (if (zerop (logand mod-state +shift-key+))
                  (keysym-character keysym)
                  (keysym-shift-character keysym))))
    (let ((mod-state (sdl2-mod-to-clim-mod modifier))
          (key-name (intern (sdl2-ffi.functions:sdl-get-key-name keycode))))
      (log:warn "Non-portable key ~s" key-name)
      (values mod-state key-name nil))))

;;; Characters
;;;
;;; As it often happens, SDL2 keycodes have a direct correspondence with ASCII
;;; lower-case character codes.
(loop for lower-code from (char-code #\a) upto (char-code #\z)
      for upper-code from (char-code #\A) upto (char-code #\Z)
      for lower-char = (code-char lower-code)
      for upper-char = (code-char upper-code)
      for key-code = lower-code
      for key-name = (alx:make-keyword (string upper-char))
      do (let ((sldk-key (alx:format-symbol "SDL2-FFI" "+SDLK-~C+" upper-char)))
           ;; This is a sanity test, can be skipped.
           (assert (eql key-code (symbol-value sldk-key))))
         (define-keysym key-name key-code lower-char upper-char))

;;; Digits
;;; 
;;; Similar story.
(loop for digit across "1234567890"
      for alter across "!@#$%^&*()"
      for key-code = (char-code digit)
      for key-name = (alx:make-keyword (string digit))
      do (let ((sldk-key (alx:format-symbol "SDL2-FFI" "+SDLK-~C+" digit)))
           ;; This is a sanity test, can be skipped.
           (assert (eql key-code (symbol-value sldk-key))))
      do (define-keysym key-name key-code digit alter))

;;; Miscelanous
;;; 
;;; The mechanism is the same as above, but constructing +SLDK-*+ names would be
;;; tedious, so we skip the sanity test.
(loop for misc-a across "`-=[]\\;',./"
      for misc-b across "~_+{}|:\"<>?"
      for key-code = (char-code misc-a)
      for key-name = (alx:make-keyword (string misc-a))
      do (define-keysym key-name key-code misc-a misc-b))

;;; Editing keys
;;; 
;;; Modifier doesn't affect them (is that correct?). In any case we list each
;;; SDL2 keycode to ensure that codes match.
;;; 
;;; NOTE linefeed does not exist in sdl2 keycodes.
(loop for (code . char) in `((,sdl2-ffi:+sdlk-backspace+ . #\backspace)
                             (,sdl2-ffi:+sdlk-tab+       . #\tab)
                             (,sdl2-ffi:+sdlk-return+    . #\return)
                             (,sdl2-ffi:+sdlk-space+     . #\space)
                             (,sdl2-ffi:+sdlk-delete+    . #\rubout)
                             (,sdl2-ffi:+sdlk-escape+    . #\escape))
      for key-code = (char-code char)
      for key-name = (alx:make-keyword (string-upcase (char-name char)))
      do (assert (eql code key-code))
         (define-keysym key-name key-code char char))

;;; Modifier keys
;;; 
;;; SDL3 additionally defines meta and hyper keys:
;;;
;;;   (define-keysym :lmeta sdl2-ffi:+sdlk-lmeta+)
;;;   (define-keysym :rmeta sdl2-ffi:+sdlk-rmeta+)
;;;   (define-keysym :lhyper sdl2-ffi:+sdlk-lhyper+)
;;;   (define-keysym :rhyper sdl2-ffi:+sdlk-rhyper+)
;;; 
;;; While no SDL version defines super keys
;;; 
;;;   (define-keysym :lsuper sdl2-ffi:+sdlk-lsuper)
;;;   (define-keysym :rsuper sdl2-ffi:+sdlk-rsuper)
;;; 
;;; 
(loop for (name code) on `(:lshift ,sdl2-ffi:+sdlk-lshift+
                           :rshift ,sdl2-ffi:+sdlk-rshift+
                           :lctrl  ,sdl2-ffi:+sdlk-lctrl+
                           :rctrl  ,sdl2-ffi:+sdlk-rctrl+
                           :lalt   ,sdl2-ffi:+sdlk-lalt+
                           :ralt   ,sdl2-ffi:+sdlk-ralt+)
      by #'cddr
      do (define-keysym name code))

;;; Lock keys
(loop for (name code) on `(:scroll-lock ,sdl2-ffi:+sdlk-scrolllock+
                           :num-lock    ,sdl2-ffi:+sdlk-numlockclear+ ;clear?
                           :mode-switch ,sdl2-ffi:+sdlk-mode+
                           :caps-lock   ,sdl2-ffi:+sdlk-capslock+)
      by #'cddr
      do (define-keysym name code))

;;; Navigation keys
(loop for (name code) on `(:up        ,sdl2-ffi:+sdlk-up+
                           :down      ,sdl2-ffi:+sdlk-down+
                           :left      ,sdl2-ffi:+sdlk-left+
                           :right     ,sdl2-ffi:+sdlk-right+
                           :menu      ,sdl2-ffi:+sdlk-menu+
                           :page-up   ,sdl2-ffi:+sdlk-pageup+
                           :page-down ,sdl2-ffi:+sdlk-pagedown+
                           :home      ,sdl2-ffi:+sdlk-home+  
                           :end       ,sdl2-ffi:+sdlk-end+
                           :menu      ,sdl2-ffi:+sdlk-menu+
                           :insert    ,sdl2-ffi:+sdlk-insert+
                           :delete    ,sdl2-ffi:+sdlk-delete+)
      by #'cddr
      do (define-keysym name code))
