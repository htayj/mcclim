;;; ---------------------------------------------------------------------------
;;;   License: LGPL-2.1+ (See file 'Copyright' for details).
;;; ---------------------------------------------------------------------------
;;;
;;;  (c) Copyright 2025-2026 by Daniel Kochmański <daniel.turtleware.eu>
;;;
;;; ---------------------------------------------------------------------------
;;;
;;; ACCEPT-VALUES-PANE is an extension present in various CLIM implementations.
;;; THe main difference between ACCEPT-VALUES-PANE and ACCEPTING-VALUES macro is
;;; that the latter may be implemented as synchronous call over a stream, while
;;; the pane must not block frame's top level loop.
;;;
;;; To avoid advancing the command loop in the host frame and redisplaying other
;;; panes, dialog interactions are implemented with presentation actions, unless
;;; the pane is resynchronized either with a call to ACCEPT-VALUES-RESYNCHRONIZE
;;; or when the flag RESYNCHRONIZE-EVERY-PASS is true and one of queries change.
;;;
;;; This pane type accepts all common values of :DISPLAY-TIME. When the stream
;;; is redisplayed, then all queries are created from scratch. Otherwise dialogs
;;; are redisplayed individually on change or because of resynchronization, and
;;; their state is based on the previous iteration.
;;;
;;; ---------------------------------------------------------------------------
;;;

(in-package "CLIM-INTERNALS")

(define-command-table accept-values-pane)

(defclass accept-values-pane (clim-stream-pane)
  ())

(defun accept-values-pane-displayer
    (frame stream &key &allow-other-keys)
  (format stream "The pane of type :ACCEPT-VALUES is not implemented yet."))
