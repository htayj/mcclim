(in-package "CLIM-USER")

;;; A second connection to the X server sees what happens to each window on the screen, in the
;;; order in which the server does it.
(defun watch-windows ()
  (let ((display (xlib:open-default-display))
        (geometries (make-hash-table))
        (mapped (make-hash-table)))
    (setf (xlib:window-event-mask (xlib:screen-root (xlib:display-default-screen display)))
          '(:substructure-notify))
    (xlib:display-finish-output display)
    (gui-log:note "WATCHING")
    (loop
      (xlib:event-case (display :force-output-p t)
        (:create-notify (window x y width height)
          (setf (gethash (xlib:window-id window) geometries) (list x y width height))
          t)
        (:configure-notify (window x y width height)
          (let ((id (xlib:window-id window))
                (geometry (list x y width height)))
            (when (and (gethash id mapped) (not (equal geometry (gethash id geometries))))
              (gui-log:note "CHANGED ~D ~S" id geometry))
            (setf (gethash id geometries) geometry))
          t)
        (:map-notify (window)
          (let ((id (xlib:window-id window)))
            (gui-log:note "~:[SHOWN~;AGAIN~] ~D ~S" (gethash id mapped) id
                          (gethash id geometries))
            (setf (gethash id mapped) t))
          t)
        (otherwise () t)))))

(define-presentation-type thing ())

(define-application-frame places () ()
  (:pretty-name "McCLIM Menu Places")
  (:panes (canvas :application :scroll-bars nil :display-function 'display-thing))
  (:layouts (default canvas)))

(defun display-thing (frame pane)
  (declare (ignore frame))
  (with-output-as-presentation (pane 'thing 'thing)
    (draw-rectangle* pane 300 200 590 460 :ink +light-blue+)))

(define-places-command com-look ((thing 'thing :gesture :select))
  (gui-log:note "LOOK ~A" thing))

(define-places-command com-take ((thing 'thing :gesture :describe))
  (gui-log:note "TAKE ~A" thing))

(define-places-command com-quit ()
  (frame-exit *application-frame*))

(make-command-table 'inner :errorp nil :menu '(("Look" :command (com-look thing))
                                               ("Take" :command (com-take thing))))
(make-command-table 'outer :errorp nil :menu '(("Look" :command (com-look thing))
                                               ("Inner" :menu inner)
                                               ("Quit" :command com-quit)))
(add-menu-item-to-command-table 'places "Outer" :menu 'outer)

(clim-sys:make-process #'watch-windows :name "watching")

(run-frame-top-level
 (make-application-frame 'places :left 680 :top 400 :width 600 :height 500))
(gui-log:note "STOPPED")
