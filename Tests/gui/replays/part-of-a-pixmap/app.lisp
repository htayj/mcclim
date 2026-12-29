(in-package "CLIM-USER")

(define-application-frame part-of-a-pixmap () ()
  (:menu-bar nil)
  (:geometry :left 0 :top 0 :width 400 :height 200)
  (:panes (canvas :application :display-function 'display-parts :display-time t
                               :scroll-bars nil))
  (:layouts (default canvas)))

(defun draw-parts (pane y)
  "Draw parts of a pixmap of four coloured squares in a row."
  (let ((pixmap (with-output-to-pixmap (medium pane :width 40 :height 40)
                  (draw-rectangle* medium 0 0 20 20 :ink +red+)
                  (draw-rectangle* medium 20 0 40 20 :ink +green+)
                  (draw-rectangle* medium 0 20 20 40 :ink +blue+)
                  (draw-rectangle* medium 20 20 40 40 :ink +black+))))
    (climi::draw-pixmap* pane pixmap 10 y)
    (climi::draw-pixmap* pane pixmap 80 y :from-x 20)
    (climi::draw-pixmap* pane pixmap 150 y :from-y 20)
    (climi::draw-pixmap* pane pixmap 220 y :copy-ws 20 :copy-hs 20)
    (climi::draw-pixmap* pane pixmap 280 y :from-x 10 :from-y 10 :copy-ws 20 :copy-hs 20
                                           :transformation
                                           (make-translation-transformation 10 0))))

(defun display-parts (frame pane)
  (declare (ignore frame))
  (draw-parts pane 10))

(define-part-of-a-pixmap-command (com-draw :keystroke #\d) ()
  (let ((pane (find-pane-named *application-frame* 'canvas)))
    (with-output-recording-options (pane :record nil :draw t)
      (draw-parts pane 110))
    (finish-output pane))
  (gui-log:note "DRAWN"))

(define-part-of-a-pixmap-command (com-refresh :keystroke #\r) ()
  (window-refresh (find-pane-named *application-frame* 'canvas))
  (gui-log:note "REFRESHED"))

(define-part-of-a-pixmap-command (com-leave :keystroke #\q) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'part-of-a-pixmap))
(gui-log:note "LEFT")
