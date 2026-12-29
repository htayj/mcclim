(pushnew :mcclim-without-kept-dispatch-code *features*)
(load (merge-pathnames "setup.lisp" *load-truename*))
(in-package "FORK-SCRIPTS")

(defvar *sdl2* (equal (uiop:getenv "MCCLIM_KEEP_BACKEND") "sdl2"))

(flet ((file (name) (merge-pathnames name (uiop:pathname-parent-directory-pathname
                                           (uiop:pathname-directory-pathname *load-truename*)))))
  (handler-bind ((warning #'muffle-warning))
    (asdf:load-system "mcclim")
    (when *sdl2* (asdf:load-system "mcclim-sdl2")))
  (assert-loaded-from-checkout)
  (load (file "Tests/dispatch-code.lisp"))
  (uiop:symbol-call "CLIM-INTERNALS" "START-RECORDING")
  (with-compilation-unit ()
    (dolist (name '("speed/measure" "speed/actions" "speed/limits" "dispatch-code-windows"))
      (load (file (format nil "Tests/~A.lisp" name)))))
  (uiop:symbol-call "CLIM-SPEED" "OPEN-EACH-WINDOW" (if *sdl2* :sdl2 :clx-ttf))
  (let ((list (file (if *sdl2* "Backends/SDL2/kept-dispatch.lisp" "Auxiliary/kept-dispatch.lisp"))))
    (end-run (cond ((uiop:getenvp "MCCLIM_KEEP_CHECK")
                    (uiop:symbol-call "CLIM-INTERNALS" "CHECK-LISTS" list))
                   (t
                    (multiple-value-call #'uiop:symbol-call "CLIM-INTERNALS" "WRITE-LISTS" list
                      (uiop:symbol-call "CLIM-INTERNALS" "RECORDED-LISTS"))
                    t)))))
