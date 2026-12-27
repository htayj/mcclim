;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 2022 by Daniel Kochmański <daniel@turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; Standard keys
;;;
;;; In this file we define the standard set of key names that must be uniform
;;; between backends - they are denoted by keywords. Key names correspond to
;;; real keys unaffected by the modifier state. The standardized keys are
;;; keywords with the following names:
;;;
;;; letters     A B C D E F G H I J K L M N O P Q R S T U V W X Y Z
;;; digits      0 1 2 3 4 5 6 7 8 9
;;; misc        ! " # $ % & ' ( ) * + , - . / : ; < = > ? @ [ \ ] ^ _ ` { | } ~
;;; mod keys    LSHIFT LCTRL LMETA LALT LSUPER LHYPER
;;;             RSHIFT RCTRL RMETA RALT RSUPER RHYPER
;;; lock keys   MODE-SWITCH NUM-LOCK CAPS-LOCK SCROLL-LOCK
;;; navigation  UP DOWN LEFT RIGHT PAGE-UP PAGE-DOWN HOME END MENU
;;; editing     RETURN BACKSPACE INSERT DELETE ESCAPE TAB SPACE
;;; function    F1 to F24
;;; other       PRINT PAUSE
;;; keypad      KP-ENTER KP-ADD KP-SUBTRACT KP-MULTIPLY KP-DIVIDE KP-EQUAL
;;;   Num Lock  KP-0 to KP-9 KP-DECIMAL
;;;   without   KP-INSERT KP-END KP-DOWN KP-PAGE-DOWN KP-LEFT KP-BEGIN KP-RIGHT
;;;             KP-HOME KP-UP KP-PAGE-UP KP-DELETE
;;;
;;; Examples: :a :x :|3| :! :|,| :lctrl :caps-lock :backspace
;;;
;;; Other key names are keywords too, but may differ between backends. A program may
;;; also use the names in STANDARD-KEY-NAME for the keys above.

;;; Implementation details (relevant to backend developers):
;;; 
;;; The keyboard event is intialized with the KEY-NAME and the MODIFIER-STATE.
;;; Backend may optionally provide the initialization argument KEY-CHARACTER
;;; to provide an argument KEY-CHARACTER being a result of combining KEY-NAME
;;; with the MODIFIER-STATE under the current layout. If KEY-CHARACTER is
;;; _not_ supplied then McCLIM will try to perform a minimal translation:
;;;
;;; - [ none] letter, digit or misc - the corresponding character
;;; - [ none] :return #\Newline
;;; - [shift] letter - upcase letter character
;;; - [shift] digit or some of the interpunction
;;;           :|0| #\)    :|'| #\"    :|=| #\+
;;;           :|1| #\!    :|,| #\<
;;;           :|2| #\@    :|-| #\_
;;;           :|3| #\#    :|.| #\>
;;;           :|4| #\$    :|/| #\?
;;;           :|5| #\%    :|;| #\:
;;;           :|6| #\^    :|[| #\{
;;;           :|7| #\&    :|\| #\|
;;;           :|8| #\*    :|]| #\}
;;;           :|9| #\(    :|`| #\~
;;;
;;; Other combinations won't be translated to any character. If the backend
;;; decides to provide its own character value then McCLIM won't override it,
;;; so the programmer should not rely on this translation. If the backend
;;; supports alternative keyboard layouts, then for example :y may yield #\z.
;;;
;;; This is an important clue - key names represent a physical layout of the
;;; keyboard while characters represent the logical layout. Depending on the
;;; scenario we want to define a gesture on a physical key or on a character:
;;;
;;;     (define-gesture-name :abort          :keyboard  (:c  :control))
;;;     (define-gesture-name :possibilities  :keyboard  (#\? :control))
;;;

(in-package #:clim-internals)

(defconstant +no-key+         #x0000)
(defconstant +shift-key+      #x0100)
(defconstant +control-key+    #x0200)
(defconstant +meta-key+       #x0400)   ; casually mapped from ALT-L
(defconstant +super-key+      #x0800)   ; "alien" key (or "win", "cmd")
(defconstant +hyper-key+      #x1000)   ; yet have to see it being used
(defconstant +alt-key+        #x2000)   ; not exported (hence not used)

(defparameter *keysym-from-code* (make-hash-table))
(defparameter *keysym-from-name* (make-hash-table))

(defstruct (keysym (:constructor make-keysym
                       (keycode keyname character shift-character)))
  keycode keyname character shift-character)

(defmacro define-keysym (keyname keycode &optional character shift-character)
  `(let ((keysym (make-keysym ,keycode ,keyname ,character ,shift-character)))
     (when ,keyname
       (setf (gethash ,keyname *keysym-from-name*) keysym))
     (when ,keycode
       (setf (gethash ,keycode *keysym-from-code*) keysym))
     t))

(defun standard-key-name (name)
  "The standard name of the key that is also called NAME, or NAME."
  (case name
    (:esc :escape)
    (:rubout :delete)
    (:prior :page-up)
    (:next :page-down)
    (:kp-prior :kp-page-up)
    (:kp-next :kp-page-down)
    (:shift-left :lshift)
    (:shift-right :rshift)
    (:control-left :lctrl)
    (:control-right :rctrl)
    (:meta-left :lmeta)
    (:meta-right :rmeta)
    (:alt-left :lalt)
    (:alt-right :ralt)
    (:super-left :lsuper)
    (:super-right :rsuper)
    (:hyper-left :lhyper)
    (:hyper-right :rhyper)
    (otherwise name)))

(defun keypad-key-plain-name (name)
  "The name of the key outside of the keypad that does the same without Num Lock, or NIL."
  (case name
    (:kp-insert :insert)
    (:kp-end :end)
    (:kp-down :down)
    (:kp-page-down :page-down)
    (:kp-left :left)
    (:kp-right :right)
    (:kp-home :home)
    (:kp-up :up)
    (:kp-page-up :page-up)
    (:kp-delete :delete)))

(defun keypad-key-name-p (name)
  (and (keywordp name) (alexandria:starts-with-subseq "KP-" (symbol-name name))))

(defun find-keysym (code-or-name)
  (etypecase code-or-name
    (integer (gethash code-or-name *keysym-from-code*))
    (symbol  (gethash (standard-key-name code-or-name) *keysym-from-name*))))

(defun find-keysym-keyname (code-or-name)
  (when-let ((keysym (find-keysym code-or-name)))
    (keysym-keyname keysym)))

(defun find-keysym-keycode (code-or-name)
  (when-let ((keysym (find-keysym code-or-name)))
    (keysym-keycode keysym)))

(defun find-keysym-character (code-or-name mod-state)
  (when-let ((keysym (find-keysym code-or-name)))
    (if (zerop (logand mod-state +shift-key+))
        (keysym-character keysym)
        (keysym-shift-character keysym))))

(macrolet ((defalpha ()
             `(progn
                ,@(loop for lower-code from (char-code #\a) upto (char-code #\z)
                        for upper-code from (char-code #\A) upto (char-code #\Z)
                        for lower-char = (code-char lower-code)
                        for upper-char = (code-char upper-code)
                        for key-code = lower-code
                        for key-name = (make-keyword (string upper-char))
                        collect `(define-keysym ,key-name ,key-code ,lower-char ,upper-char))))
           (defmisc ()
             `(progn
                ,@(loop for misc-a across "`-=[]\\;',./"
                        for misc-b across "~_+{}|:\"<>?"
                        for key-code = (char-code misc-a)
                        for key-name = (make-keyword (string misc-a))
                        collect `(define-keysym ,key-name ,key-code ,misc-a ,misc-b))))
           (defedit ()
             `(progn
                ,@(loop for (key-name char) in '((:backspace #\backspace) (:tab #\tab)
                                                 (:return #\return) (:space #\space)
                                                 (:delete #\rubout) (:escape #\escape))
                        for key-code = (char-code char)
                        collect `(define-keysym ,key-name ,key-code ,char ,char))))
           (defkeypad ()
             `(progn
                ,@(loop for (key-name char) in '((:kp-enter #\return) (:kp-add #\+)
                                                 (:kp-subtract #\-) (:kp-multiply #\*)
                                                 (:kp-divide #\/) (:kp-equal #\=)
                                                 (:kp-0 #\0) (:kp-1 #\1) (:kp-2 #\2)
                                                 (:kp-3 #\3) (:kp-4 #\4) (:kp-5 #\5)
                                                 (:kp-6 #\6) (:kp-7 #\7) (:kp-8 #\8)
                                                 (:kp-9 #\9) (:kp-decimal #\.)
                                                 (:kp-separator #\,)
                                                 (:kp-insert nil) (:kp-end nil) (:kp-down nil)
                                                 (:kp-page-down nil) (:kp-left nil)
                                                 (:kp-begin nil) (:kp-right nil) (:kp-home nil)
                                                 (:kp-up nil) (:kp-page-up nil)
                                                 (:kp-delete #\rubout))
                        collect `(define-keysym ,key-name nil ,char ,char))))
           ;;; Keysyms below are defined only to document known symbols in code,
           ;;; key codes are entirely depend on the backend.
           (defmods ()
             `(progn
                ,@(loop for key-name in '(:lshift :lctrl :lmeta :lalt :lsuper :lhyper
                                          :rshift :rctrl :rmeta :ralt :rsuper :rhyper)
                        collect `(define-keysym ,key-name nil nil nil))))
           (deflock ()
             `(progn
                ,@(loop for key-name in '(:scroll-lock :num-lock :mode-switch :caps-lock)
                        collect `(define-keysym ,key-name nil nil nil))))
           (defnavi ()
             `(progn
                ,@(loop for key-name in '(:up :down :left :right  :menu
                                          :page-up :page-down :home :end :insert
                                          :print :pause)
                        collect `(define-keysym ,key-name nil nil nil))))
           (deffuns ()
             `(progn
                ,@(loop for i from 1 upto 24
                        for key-name = (make-keyword (format nil "F~D" i))
                        collect `(define-keysym ,key-name nil nil nil)))))
  (defalpha)
  (defmisc)
  (defedit)
  (defmods)
  (deflock)
  (defnavi)
  (deffuns)
  (defkeypad))

(defun compute-keyboard-event-character (key-code key-name modifier-state)
  (find-keysym-character (or key-code key-name) modifier-state))
