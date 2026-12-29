(in-package "CLIM-USER")

(define-presentation-type item ())

(define-application-frame quiet-sheets ()
  ((version :initform 0 :accessor version))
  (:menu-bar nil)
  (:panes (items :application :display-function 'display-items :scroll-bars :both
                              :display-time :command-loop)
          (button (make-pane 'push-button :label "Nothing")))
  (:layouts (default (vertically (:width 300 :height 300) (100 button) (200 items))))
  (:geometry :left 0 :top 0 :width 300 :height 300)
  (:top-level (show-steps)))

(defun display-items (frame pane)
  (with-output-as-presentation (pane (version frame) 'item :single-box t)
    (draw-rectangle* pane 20 20 150 150 :ink +light-blue+)))

(defvar *questions* 0 "For the pointer, since the last step.")

(sb-int:encapsulate 'climi::synthesize-pointer-motion-event 'quiet-sheets
                    (lambda (function &rest arguments)
                      (incf *questions*)
                      (apply function arguments)))

(defun wait-for-key (frame)
  (loop until (eql (read-gesture :stream (find-pane-named frame 'items)) #\Space)))

(defun highlighted (frame)
  (let ((highlighted (car (climi::frame-highlited-presentation frame))))
    (if highlighted (presentation-object highlighted) "nothing")))

(defun show-steps (frame)
  (redisplay-frame-panes frame :force-p t)
  (gui-log:note "ready")
  (dolist (force-p '(nil nil t nil))
    (wait-for-key frame)
    (with-input-context ('item) ()
        (progn
          (setf *questions* 0)
          (incf (version frame))
          (redisplay-frame-panes frame :force-p force-p)
          (gui-log:note "~D questions" *questions*)
          (gui-log:note "version ~D, highlighted ~A" (version frame) (highlighted frame)))
      (t nil))))

(run-frame-top-level (make-application-frame 'quiet-sheets))
