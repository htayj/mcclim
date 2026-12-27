(in-package #:clim-user)

(defun light-file (name)
  (merge-pathnames name (uiop:ensure-directory-pathname (uiop:getenv "MCCLIM_LIGHT_DIR"))))

(defun light-backend ()
  (if (equal (uiop:getenv "MCCLIM_LIGHT_BACKEND") "clx") :clx-ttf :sdl2))

(defun check-small-load ()
  (let ((loaded (asdf:already-loaded-systems)))
    (dolist (name (append '("mcclim" "mcclim/looks" "mcclim/extensions" "mcclim-bitmaps"
                            "opticl" "pngload" "zpb-exif" "cl-jpeg" "clim-pdf" "cl-pdf"
                            "clim-postscript" "clim-postscript-font" "mcclim-svg"
                            "mcclim-clx-fb" "mcclim-franz" "mcclim-layouts/tab"
                            "conditional-commands" "mcclim-bidi" "cl-unicode")
                          (ecase (light-backend)
                            (:clx-ttf '("cl-ppcre" "mcclim-render" "mcclim-sdl2" "sdl2"))
                            (:sdl2 '("mcclim-clx" "clx")))))
      (assert (not (member name loaded :test #'equal)) () "Light load included ~A" name))
    (assert (member "mcclim-fonts/truetype" loaded :test #'equal))
    (assert (member :clim *features*))
    (assert (sb-mop:class-finalized-p (find-class 'application-pane)))))

(check-small-load)

(defun display-light-window (frame pane)
  (declare (ignore frame))
  (write-line "A small window" pane))

(defun show-light-window (frame)
  (redisplay-frame-panes frame)
  (finish-output (frame-standard-output frame))
  (uiop:run-program '("xdotool" "search" "--sync" "--onlyvisible" "--name" "Light window")))

(define-application-frame light-window () ()
  (:menu-bar nil)
  (:pane :application :display-function 'display-light-window)
  (:geometry :width 300 :height 200)
  (:top-level (show-light-window)))

(defun write-light-pdf ()
  (clim-pdf:with-output-to-pdf-stream (stream (light-file "line.pdf"))
    (draw-line* stream 2 3 40 50)))

(defun write-light-ps ()
  (clim:with-output-to-postscript-stream (stream (light-file "line.ps"))
    (draw-line* stream 2 3 40 50)))

(defun read-icon (name)
  (make-pattern-from-bitmap-file
   (merge-pathnames (format nil "Auxiliary/data/icons/~A.png" name) fork-scripts:*root*)
   :format :png))

(defun write-icon ()
  (climi::write-bitmap-file climi::*default-icon-small* (light-file "icon.png") :format :png))

(defun check-advice (name function)
  (let ((condition (handler-case (progn (funcall function) nil) (error (c) c))))
    (assert (and condition (search name (princ-to-string condition) :test #'char-equal))
            () "Expected advice to load ~A, got ~A" name condition)))

(defun open-light-window ()
  (let ((port (find-port)))
    (unwind-protect
         (progn
           (assert (eq (first (port-server-path port)) (light-backend)))
           (run-frame-top-level (make-application-frame 'light-window :pretty-name "Light window")
                                :port port))
      (destroy-port port))))

(defun check-light ()
  (check-small-load)
  (let ((unexpected (list nil)))
    (sb-int:encapsulate 'sb-pcl::install-optimized-constructor 'window
      (lambda (function ctor)
        (let ((name (sb-pcl::ctor-class-or-name ctor))
              (args (sb-pcl::ctor-initargs ctor)))
          (when (and (symbolp name)
                     (or (member (symbol-name name)
                                 '("CLX-GRAFT" "CLX-WINDOW" "CLX-BASIC-POINTER" "CLX-RENDER-MEDIUM"
                                   "SDL2-GRAFT" "SDL2-SW-MIRROR" "SDL2-POINTER" "SDL2-SW-MEDIUM"
                                   "STANDARD-FRAME-MANAGER" "STANDARD-TREE-OUTPUT-HISTORY"
                                   "TLS-RECORD-CONTEXT") :test #'equal)
                         (and (eq name 'climi::concurrent-queue) (null args))
                         (and (eq name 'climi::standard-text-cursor)
                              (eq (first args) :sheet) (null (cddr args)))
                         (and (eq name 'climi::basic-medium) (member :stream args))))
            (sb-ext:atomic-push name (car unexpected))))
        (funcall function ctor)))
    (unwind-protect (open-light-window)
      (sb-int:unencapsulate 'sb-pcl::install-optimized-constructor 'window))
    (assert (null (car unexpected)) () "Compiled window constructors: ~S" (car unexpected)))
  (check-advice "clim-pdf" #'write-light-pdf)
  (check-advice "clim-postscript" #'write-light-ps)
  (check-advice "mcclim-bitmaps" (lambda () (read-icon "mcclim-logo-round")))
  (check-advice "mcclim-bitmaps" #'write-icon)
  (check-small-load))

(defun check-full-load ()
  (let ((large climi::*default-icon-large*) (small climi::*default-icon-small*))
    (asdf:load-system "mcclim")
    (assert (equalp (climi::pattern-array large)
                    (climi::pattern-array (read-icon "mcclim-logo-round"))))
    (assert (equalp (climi::pattern-array small)
                    (climi::pattern-array (read-icon "mcclim-logo-round-small")))))
  (write-icon)
  (write-light-ps)
  (write-light-pdf)
  (dolist (name '("icon.png" "line.ps" "line.pdf"))
    (with-open-file (in (light-file name) :element-type '(unsigned-byte 8))
      (assert (> (file-length in) 100))
      (assert (= (read-byte in) (if (equal name "icon.png") 137 37))))))
