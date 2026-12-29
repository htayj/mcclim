(cl:in-package #:clim-properties)

;;; What each backend lacks is taken from Documentation/Fork/backend-contract.md, section 4.

(define-backend-subject :null
  :server-path '(:null)
  :lacks '(:text-widths :fonts :inner-mirrors :x-windows :stacking :title :icon :iconify :iconify-events :geometry-events
           :events :pointer :pointer-warp :grab :cursors :keys :text-input
           :pixels :read-pixels :copy-area :copy-functions :move-pixels :buffering
           :external-clipboard :connection-loss :pages :event-loop-thread))

;;; What several backends do not do yet

(defparameter *backend-halves-go-down*
  '(backend.pixels.halves-are-rounded-up
    "the renderer rounds an edge on the center of a pixel down"
    ((:draw 2 1 1 20 20 :red (0 0) nil))))

(defparameter *backend-pixmap-is-no-mirror*
  '(backend.pixmap.output-can-be-finished
    "finishing the output to a pixmap is an error"
    :finish))

;;; Backends with windows

(define-backend-subject :clx
  :server-path '(:clx-ttf)
  :display t
  :lacks '(:inner-mirrors :geometry-is-final :text-input :pages)
  :known-failures (list *backend-pixmap-is-no-mirror*))

(define-backend-subject :clx-fb
  :server-path '(:clx-fb)
  :display t
  :lacks '(:inner-mirrors :geometry-is-final :text-input :buffering :pages)
  :known-failures (list *backend-halves-go-down* *backend-pixmap-is-no-mirror*))

(define-backend-subject :sdl2
  :server-path '(:sdl2)
  :systems '("mcclim-sdl2")
  :display t
  :lacks '(:inner-mirrors :geometry-is-final :iconify-events :buffering
           :pages :single-process)
  :known-failures (list *backend-halves-go-down* *backend-pixmap-is-no-mirror*
                        '(backend.window.starts-as-its-sheet
                          "a top-level sheet that is enabled already is not shown" t)))

;;; Backends that write a picture or a file. Their port is of use only inside the
;;; output to a drawing stream.

(defparameter *backend-lacks-of-files*
  (set-difference *backend-capabilities*
                  (append '(:text-widths :fonts) *backend-common-capabilities*)))

(defun backend-call-with-medium-of-stream (function stream)
  "Call FUNCTION with the medium that draws on STREAM. While STREAM records, it has another."
  (with-output-recording-options (stream :record nil :draw t)
    (funcall function (sheet-medium stream))))

(define-backend-subject :raster
  :server-path '(:raster :width 1 :height 1)
  :call-with-port (lambda (function)
                    (climb:with-output-to-drawing-stream
                        (stream :raster :pattern :width 40 :height 30)
                      (funcall function (port stream))))
  :lacks (set-difference *backend-lacks-of-files*
                         '(:pixels :read-pixels :pixmaps :copy-area :copy-functions
                           :move-pixels))
  :known-failures (list *backend-halves-go-down*))

(define-backend-subject :ps
  :server-path (list :ps :stream (make-broadcast-stream)
                         :device-type :a4 :page-orientation :portrait)
  :call-with-port (lambda (function)
                    (climb:with-output-to-drawing-stream (stream :ps (make-broadcast-stream))
                      (funcall function (port stream))))
  :call-with-medium (lambda (function)
                      (climb:with-output-to-drawing-stream
                          (stream :ps (make-broadcast-stream))
                        (backend-call-with-medium-of-stream function stream)))
  :lacks (remove :pages *backend-lacks-of-files*))

(define-backend-subject :pdf
  :server-path (list :pdf :stream (make-broadcast-stream)
                          :device-type :a4 :page-orientation :portrait)
  :call-with-port (lambda (function)
                    (uiop:with-temporary-file (:pathname file :type "pdf")
                      (climb:with-output-to-drawing-stream (stream :pdf file)
                        (funcall function (port stream)))))
  :call-with-medium (lambda (function)
                      (uiop:with-temporary-file (:pathname file :type "pdf")
                        (climb:with-output-to-drawing-stream (stream :pdf file)
                          (backend-call-with-medium-of-stream function stream))))
  :lacks (remove :pages *backend-lacks-of-files*))

(define-backend-subject :svg
  :server-path '(:svg)
  :call-with-port (lambda (function)
                    (climb:with-output-to-drawing-stream (stream :svg nil :width 100 :height 80)
                      (funcall function (port stream))))
  :lacks *backend-lacks-of-files*
  :known-failures
  '((backend.port.found-again "each server path gets an id, so no port is found again"
     (:find :find))))
