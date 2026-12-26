(in-package "CLIM-USER")

(defparameter *texts* '("ABCDEFGHIJKLMNOPQRSTU" "VWXYZabcdefghijklmnop" "qrstuvwxyz0123456789")
  "Short enough for half of the window. A pane grows with its output, whatever its
:MAX-WIDTH is, and then the place of the glyphs depends on who draws first.")

(defvar *pause* nil
  "True while a process that reads the state of the glyphs waits, so that another one
can come between this and what it writes.")

(defmethod clim-clx::next-glyph-id :around ((port clim-clx::clx-ttf-port))
  (prog1 (call-next-method)
    (when *pause* (sleep 1/1000))))

(defmethod clim-clx::glyph-set :around ((port clim-clx::clx-ttf-port))
  (or (call-next-method)
      (progn (when *pause* (sleep 1/50))
             nil)))

(defun fresh-glyphs (port)
  (loop for font being the hash-values of (slot-value port 'mcclim-truetype::text-style-cache)
        do (dolist (slot '(mcclim-truetype::ltr-glyph-info mcclim-truetype::rtl-glyph-info
                           mcclim-truetype::ttb-glyph-info mcclim-truetype::btt-glyph-info))
             (setf (slot-value font slot) (mcclim-truetype::make-glyph-table))))
  (when (typep port 'clim-clx::clx-ttf-port)
    (clim-clx::free-glyph-set port)))

(defun draw-lines (pane sizes)
  (dolist (size sizes)
    (loop for text in *texts*
          for row from (+ 1 (* 3 (- size 7)))
          do (draw-text* pane text 5 (* 19 row)
                         :text-style (make-text-style :sans-serif :roman size))))
  (finish-output pane))

(define-application-frame glyphs ()
  ()
  (:menu-bar nil)
  (:panes (left :application :scroll-bars nil :display-time nil)
          (right :application :scroll-bars nil :display-time nil)
          (together :push-button :label "Together"
                                 :activate-callback (lambda (gadget) (draw gadget t)))
          (alone :push-button :label "Alone"
                              :activate-callback (lambda (gadget) (draw gadget nil)))
          (leave :push-button :label "Leave"
                              :activate-callback (lambda (gadget)
                                                   (frame-exit (gadget-client gadget)))))
  (:layouts (default (vertically ()
                       (horizontally () together alone leave)
                       (:fill (horizontally () (1/2 left) (1/2 right))))))
  (:geometry :left 0 :top 0 :width 1000 :height 860))

(defun pane-sizes (frame)
  (loop for name in '(left right)
        for pane = (find-pane-named frame name)
        collect (list (round (bounding-rectangle-width pane))
                      (round (bounding-rectangle-height pane)))))

(defun draw (gadget together)
  (let* ((frame (gadget-client gadget))
         (sizes (loop for size from 7 to 20 collect size))
         (go nil)
         (drawings (loop for (name order) in `((left ,sizes) (right ,(reverse sizes)))
                         collect (let ((pane (find-pane-named frame name)) (order order))
                                   (window-clear pane)
                                   (lambda () (draw-lines pane order)))))
         (pane-sizes (pane-sizes frame)))
    (fresh-glyphs (port frame))
    (if together
        (let ((processes (loop for drawing in drawings
                               collect (let ((drawing drawing))
                                         (clim-sys:make-process
                                          (lambda ()
                                            (loop until go do (sb-ext:spin-loop-hint))
                                            (funcall drawing)))))))
          (setf *pause* t
                go t)
          (mapc #'sb-thread:join-thread processes)
          (setf *pause* nil))
        (mapc #'funcall drawings))
    (gui-log:note "~:[SIZES CHANGED~;SIZES KEPT~] ~S ~S" (equal pane-sizes (pane-sizes frame))
                  pane-sizes (pane-sizes frame))
    (gui-log:note "DRAWN ~A" (if together "TOGETHER" "ALONE"))))

(defmethod run-frame-top-level :before ((frame glyphs) &key)
  (dolist (name '(together alone leave))
    (let ((pane (find-pane-named frame name)))
      (multiple-value-bind (x y)
          (transform-position (sheet-native-transformation pane)
                              (/ (bounding-rectangle-width pane) 2)
                              (/ (bounding-rectangle-height pane) 2))
        (gui-log:note "PLACE ~A ~D ~D" name (round x) (round y))))))

(run-frame-top-level (make-application-frame 'glyphs :pretty-name "Glyphs"))
