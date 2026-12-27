(defpackage #:frame-colors-probe
  (:use #:clim #:clim-lisp))

(in-package #:frame-colors-probe)

(define-application-frame frame-colors-probe () ()
  (:menu-bar nil)
  (:pointer-documentation t)
  (:panes (canvas (make-pane 'application-pane :scroll-bars nil :display-function 'display))
          (absent (make-pane 'application-pane :scroll-bars nil :display-function 'display))
          (field text-field :value "field")
          (own push-button :label "own" :foreground +black+ :background +green+)
          (color push-button :label "Color" :activate-callback 'give-colors)
          (other push-button :label "Layout" :activate-callback 'change-layout)
          (menu push-button :label "Menu" :activate-callback 'open-menu)
          (ask push-button :label "Ask" :activate-callback 'open-dialog)
          (quit push-button :label "Quit" :activate-callback 'leave))
  (:layouts (first (vertically ()
                     (40 (horizontally () (100 color) (100 other) (100 menu) (100 ask) (100 quit)))
                     (+fill+ canvas) (40 field) (40 own)))
            (second (vertically ()
                      (40 (horizontally ()
                            (100 color) (100 other) (100 menu) (100 ask) (100 quit)))
                      (+fill+ absent) (40 field) (40 own))))
  (:geometry :left 0 :top 0 :width 500 :height 400))

(defun display (frame stream)
  (declare (ignore frame))
  (write-line "one line" stream))

(defun give-colors (gadget)
  (let ((frame (pane-frame gadget)))
    (setf (frame-foreground frame) +yellow+
          (frame-background frame) +blue+
          (frame-text-style frame) '(:sans-serif :bold 18))
    (gui-log:note "COLORED")))

(defun change-layout (gadget)
  (setf (frame-current-layout (pane-frame gadget)) 'second))

(defun open-menu (gadget)
  (gui-log:note "CHOSEN ~A"
                (menu-choose '("entry") :associated-window (find-pane-named (pane-frame gadget)
                                                                            'canvas))))

(defun open-dialog (gadget)
  (notify-user (pane-frame gadget) "message" :title "dialog")
  (gui-log:note "ANSWERED"))

(defun leave (gadget)
  (frame-exit (pane-frame gadget)))

(run-frame-top-level (make-application-frame 'frame-colors-probe))
(gui-log:note "FIRST ENDED")
(run-frame-top-level (make-application-frame 'frame-colors-probe
                                             :foreground +yellow+ :background +blue+
                                             :text-style '(:sans-serif :bold 18)
                                             :current-layout 'second))
