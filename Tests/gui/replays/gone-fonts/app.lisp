(defpackage "GONE-FONTS"
  (:use "CLIM-LISP" "CLIM"))
(in-package "GONE-FONTS")

(defvar *directory*
  (uiop:ensure-directory-pathname
   (format nil "~Agone-fonts-~36R" (uiop:temporary-directory)
           (random (expt 36 10) (make-random-state t)))))

(defvar *warnings* 0)

(defun note-warning (condition)
  (when (search "cannot be opened" (princ-to-string condition))
    (incf *warnings*)
    (muffle-warning condition)))

(defun draw-line (stream number family face)
  (draw-text* stream (format nil "~A ~A" family face) 10 (* 20 (1+ number))
              :text-style (make-text-style family face 13)))

(defun display-fonts (frame stream)
  (declare (ignore frame))
  (handler-bind ((warning #'note-warning))
    (loop with number = -1
          for family in '(:fix :serif :sans-serif)
          do (loop for face in '(:roman :italic (:bold :italic) :bold)
                   do (draw-line stream (incf number) family face))))
  (gui-log:note "DRAWN ~D warnings" *warnings*))

(define-application-frame gone-fonts () ()
  (:menu-bar nil)
  (:panes (stream :application :scroll-bars nil :display-function 'display-fonts))
  (:layouts (default (vertically (:width 300 :height 270) stream)))
  (:geometry :left 0 :top 0 :width 300 :height 270))

(define-gone-fonts-command (com-redisplay :keystroke (#\r :control)) ()
  (redisplay-frame-pane *application-frame* 'stream :force-p t))

(define-gone-fonts-command (com-bring-back :keystroke (#\b :control)) ()
  (ensure-directories-exist *directory*)
  (loop for (nil . file) in mcclim-truetype:*families/faces*
        unless (probe-file file)
          do (uiop:copy-file (cl-dejavu:font-pathname (file-namestring file)) file))
  (let ((stream (find-pane-named *application-frame* 'stream)))
    (handler-bind ((warning #'note-warning))
      (gui-log:note "BACK ~A ~A, ~D warnings"
                    (clime:font-face-name
                     (clime:font-face (climb:text-style-mapping (port stream)
                                                                (make-text-style :serif :bold 17))))
                    (text-style-mapping-exists-p (port stream) '(:serif :bold 17))
                    *warnings*))))

(define-gone-fonts-command (com-leave :keystroke (#\q :control)) ()
  (uiop:delete-directory-tree *directory* :validate t :if-does-not-exist :ignore)
  (frame-exit *application-frame*))

(defun take-away-all-but (names)
  (setf mcclim-truetype:*families/faces*
        (loop for (style . file) in mcclim-truetype:*families/faces*
              collect (cons style (if (member (pathname-name file) names :test #'string=)
                                      file
                                      (merge-pathnames (file-namestring file) *directory*))))))

(take-away-all-but '("DejaVuSans" "DejaVuSerif-Italic"))
(run-frame-top-level (make-application-frame 'gone-fonts))
