(in-package #:clim-internals)

;;;; Part VI: Extended Stream Input Facilities

;; CLIM Specification says that E-I-S is a subclass of INPUT-STREAM,
;; but it does not say what is it. We infer it is a base class for
;; all CLIM input streams (standard-input-stream included).
(defclass input-stream (fundamental-input-stream) ())

;;; 22.2 Extended Input Streams

(define-protocol-class extended-input-stream (input-stream))

;;; 22.2.1 The Extended Stream Input Protocol

(define-accessor stream-input-buffer (buffer stream))
(define-keyword-generic stream-pointer-position (stream &key pointer timeout)
  (:documentation "The position is known at once, so that TIMEOUT has no effect."))
(defgeneric* (setf stream-pointer-position) (x y stream &key pointer))
(define-keyword-generic stream-set-pointer-position (stream x y &key pointer))
(defgeneric stream-set-input-focus (stream))
(defgeneric stream-restore-input-focus (stream old-focus)
  (:documentation "Give the input focus back to OLD-FOCUS, the value of
STREAM-SET-INPUT-FOCUS for STREAM. NIL leaves the focus where it is."))
(define-keyword-generic stream-read-gesture
    (stream &key timeout peek-p input-wait-test
            input-wait-handler pointer-button-press-handler))
(define-keyword-generic stream-input-wait (stream &key timeout input-wait-test))
(defgeneric stream-unread-gesture (stream gesture))

(defgeneric numeric-argument (stream)
  (:method (stream)
    (declare (ignore stream))
    1))

(defgeneric (setf numeric-argument) (value stream))

;;; 22.2.2 Extended Input Stream Conditions

(defgeneric abort-gesture-event (condition))
(defgeneric accelerator-gesture-event (condition))
(defgeneric accelerator-gesture-numeric-argument (condition))

;;; McCLIM relies on a text editor class (by default DREI-INPUT-EDITING-MIXIN)
;;; to perform the user interaction and display for input editing. Also, that
;;; class must update the stream buffer and the insertion pointer, cause
;;; rescans to happen, and handle activation gestures.
(defgeneric stream-process-gesture (stream gesture type)
  (:documentation "If gesture is an input editing command,
stream-process-gesture performs the input editing operation on
the input editing stream `stream' and returns NIL. Otherwise, it
returns the two values `gesture' and `type'."))

;;; 22.5 Pointer Tracking

;; tracking-pointer
;; dragging-output

(define-keyword-generic drag-output-record
    (stream output &key repaint erase feedback finish-on-release multiple-window))

;;; 24 Input Editing and Completion Facilities
(with-system-redefinition-allowed
  (when (and (fboundp 'interactive-stream-p)
             (not (typep (fdefinition 'interactive-stream-p)
                         'generic-function)))
    (fmakunbound 'interactive-stream-p))
  (defgeneric interactive-stream-p (stream)
    (:method (stream)
      (cl:interactive-stream-p stream))))

(define-keyword-generic invoke-with-input-editor-typeout
    (stream continuation &key erase))

(defgeneric stream-scroll-after-motion-commands (stream)
  (:documentation "Whether the window scrolls to the insertion pointer when a
command has moved it.")
  (:method (stream)
    (declare (ignore stream))
    t))
(defgeneric (setf stream-scroll-after-motion-commands) (value stream)
  (:method (value stream)
    (declare (ignore stream))
    value))
(defgeneric invoke-with-input-editing
    (stream continuation input-sensitizer initial-contents class))

;;; McCLIM internal function: remove the next item from an input editing stream.
;;; For ordinary input streams it is equivalent to STREAM-READ-GESTURE.
(defgeneric stream-discard-gesture (stream gesture)
  (:method ((stream input-stream) gesture)
    (declare (ignore gesture))
    (stream-read-gesture stream)))

;;; McCLIM internal function: false if ACCEPT on STREAM only makes a field, so
;;; that waiting gestures belong to somebody else.
(defgeneric accept-reads-input-p (stream)
  (:method (stream)
    (declare (ignore stream))
    t))

;;; 24.5 Completion

(define-keyword-generic complete-input (stream function &key partial-completers
                                                             allow-any-input
                                                             possibility-printer
                                                             help-displays-possibilities))
