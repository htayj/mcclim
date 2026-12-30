(defpackage #:sdl2-same-geometry
  (:use #:clim #:clim-lisp))

(in-package #:sdl2-same-geometry)

(defvar *positions* 0)
(defvar *sizes* 0)

;;; A window that has appeared is moved without SDL2.
(dolist (name '(mcclim-sdl2::set-window-position mcclim-sdl2::move-x11-window))
  (sb-int:encapsulate name 'count
                      (lambda (function &rest arguments)
                        (incf *positions*)
                        (apply function arguments))))

(sb-int:encapsulate 'mcclim-sdl2::set-window-size 'count
                    (lambda (function &rest arguments)
                      (incf *sizes*)
                      (apply function arguments)))

;;; A request answers with one value.
(mcclim-sdl2::define-sdl2-request window-geometry (mirror)
  (multiple-value-list (mcclim-sdl2::get-window-dimensions mirror)))

(define-application-frame sdl2-same-geometry ()
  ()
  (:pretty-name "McCLIM Same Geometry")
  (:pane :interactor))

(defun report (name)
  (gui-log:note "GEOMETRY ~A: ~D positions, ~D sizes, window ~{~D~^ ~}"
                name *positions* *sizes*
                (window-geometry (sheet-mirror (frame-top-level-sheet *application-frame*))
                                 :synchronize t))
  (setf *positions* 0 *sizes* 0))

(defun ask (x y width height)
  (mcclim-sdl2::change-window-size
   (sheet-mirror (frame-top-level-sheet *application-frame*)) x y width height :synchronize t))

(define-sdl2-same-geometry-command (com-opened :name t) ()
  (report "opened"))

(define-sdl2-same-geometry-command (com-twice :name t) ()
  (ask 40 50 320 210)
  (ask 40 50 320 210)
  (report "twice"))

(define-sdl2-same-geometry-command (com-move :name t) ()
  (ask 60 70 320 210)
  (report "move"))

(define-sdl2-same-geometry-command (com-grow :name t) ()
  (ask 60 70 330 220)
  (report "grow"))

(define-sdl2-same-geometry-command (com-back :name t) ()
  (ask 60 70 330 220)
  (report "back"))

(define-sdl2-same-geometry-command (com-quit :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'sdl2-same-geometry :width 300 :height 200))
(gui-log:note "GEOMETRY stopped")
