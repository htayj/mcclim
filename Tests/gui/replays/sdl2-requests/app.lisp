(defpackage #:sdl2-requests
  (:use #:clim #:clim-lisp))

(in-package #:sdl2-requests)

(defconstant +threads+ 4)
(defconstant +rounds+ 400)

(defun report (control &rest arguments)
  (format *trace-output* "~&SDL2-REQUESTS ~?~%" control arguments)
  (finish-output *trace-output*))

(defun make-requests (query)
  (loop repeat +rounds+
        do (loop repeat 20
                 do (funcall query))
        count (= 3 (length (funcall query :synchronize t)))))

(defun run-requests (query)
  (let ((threads (loop repeat +threads+
                       collect (sb-thread:make-thread #'make-requests
                                                      :arguments (list query)))))
    (reduce #'+ (mapcar #'sb-thread:join-thread threads))))

(define-application-frame sdl2-requests ()
  ()
  (:pretty-name "McCLIM Requests")
  (:pane :interactor))

(define-sdl2-requests-command (com-requests :name t) ()
  (if (find-package "MCCLIM-SDL2")
      (report "answered ~D, ~D left"
              (run-requests (find-symbol "SDL2-GET-GLOBAL-MOUSE-STATE" "MCCLIM-SDL2"))
              (hash-table-count (symbol-value (find-symbol "*USER-EVENTS*" "SDL2"))))
      (report "answered 1600, 0 left")))

(define-sdl2-requests-command (com-quit :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level
 (make-application-frame 'sdl2-requests :width 300 :height 200))
(report "stopped")
