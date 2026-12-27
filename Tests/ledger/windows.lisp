(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.windows
  :in :mcclim.ledger)

(defun rounded-values (values)
  (mapcar #'round values))

(test ledger.window-inside
  "The inside of a window is what shows, wherever the window was scrolled to."
  (with-scrolled-pane (pane)
    (multiple-value-bind (width height)
        (bounding-rectangle-size (sheet-region (pane-viewport pane)))
      (let ((edges (rounded-values (list 0 0 width height))))
        (is (< height 2010))
        (is (equal edges (rounded-values (multiple-value-list
                                          (clim-extensions:window-inside-edges pane)))))
        (is (equal edges (rounded-values
                          (list (clim:window-inside-left pane) (clim:window-inside-top pane)
                                (clim:window-inside-right pane)
                                (clim:window-inside-bottom pane)))))
        (is (equal (cddr edges)
                   (rounded-values (multiple-value-list
                                    (clim-extensions:window-inside-size pane)))))
        (is (equal (cddr edges)
                   (rounded-values (list (clim:window-inside-width pane)
                                         (clim:window-inside-height pane))))))
      (is (equal '(0 0 0 0) (multiple-value-list (clim:window-margins pane)))))))

(test ledger.window-set-viewport-position
  (with-scrolled-pane (pane)
    (clim:window-set-viewport-position pane 25 70)
    (is (equal '(25 70)
               (rounded-values (multiple-value-list (window-viewport-position pane)))))
    (is (region-equal (window-viewport pane)
                      (clim:viewport-viewport-region (pane-viewport pane)))))
  (with-ledger-frame (frame 'viewport-frame :width 300 :height 400)
    (let ((pane (find-pane-named frame 'fixed)))
      (clim:window-set-viewport-position pane 25 70)
      (is (equal '(0 0) (multiple-value-list (window-viewport-position pane)))))))

(test ledger.window-tree
  (with-scrolled-pane (pane)
    (let ((top (frame-top-level-sheet (pane-frame pane))))
      (is (eq (sheet-parent pane) (clim:window-parent pane)))
      (is (equal (sheet-children top) (clim:window-children top)))
      (is (eq (graft pane) (clim:window-root pane)))
      (is (eq top (clim:window-top-level-window pane)))
      (is (eq top (clim:window-top-level-window top)))
      (is (null (clim:window-top-level-window (graft pane))))
      (loop for (object window-p stream-p) in `((nil nil nil) ("a" nil nil) (,pane t t) (,top t nil)
                                                (,(graft pane) nil nil)
                                                (,(pane-viewport pane) nil nil)
                                                (,(pane-frame pane) nil nil))
            do (is (eq window-p (clim:windowp object)))
               (is (eq stream-p (clim:window-stream-p object)))))))

(defclass ledger-stream-sheet (clim:clim-stream-sheet) ())
(defgeneric window-kind (object)
  (:method (object) nil)
  (:method ((object clim:clim-stream-sheet)) :stream)
  (:method ((object clim:top-level-sheet)) :top)
  (:method ((object clim:viewport)) :viewport))

(test ledger.window-classes
  "The second name of a class is good for TYPEP, methods and subclasses."
  (with-scrolled-pane (pane)
    (loop with top = (frame-top-level-sheet (pane-frame pane))
          for (object kind name old-name)
            in `((,pane :stream clim:clim-stream-sheet clim-stream-pane)
                 (,top :top clim:top-level-sheet climi::top-level-sheet-pane)
                 (,(pane-viewport pane) :viewport clim:viewport climi::viewport-pane))
          do (is (eq kind (window-kind object)))
             (is (typep object name))
             (is (not (typep "a" name)))
             (is (eq old-name (class-name (find-class name))))
             (is (search (symbol-name old-name)
                         (string-upcase (princ-to-string (make-instance old-name)))))))
  (is (eq :stream (window-kind (make-instance 'ledger-stream-sheet))))
  (is (typep (make-instance 'ledger-stream-sheet) 'clim-stream-pane)))

(defun sheet-place (sheet)
  (rounded-values (multiple-value-list (transform-position (sheet-transformation sheet) 0 0))))

(test ledger.position-sheet-carefully
  "A window stays on its graft."
  (with-ledger-frame (frame 'viewport-frame :width 300 :height 400)
    (let ((top (frame-top-level-sheet frame)))
      (setf (slot-value (graft top) 'climi::region) (make-bounding-rectangle 0 0 1200 852))
      (loop for (x y . place) in '((50 60 50 60) (5000 6000 900 452) (-50 -60 0 0))
            do (clim:position-sheet-carefully top x y)
               (is (equal place (sheet-place top))))
      (clim:position-sheet-near-pointer top 90 100)
      (is (equal '(90 100) (sheet-place top)))
      (let* ((pane (find-pane-named frame 'fixed))
             (place (sheet-place pane)))
        (clim:position-sheet-carefully pane 70 80)
        (is (equal place (sheet-place pane)))
        (is (equal '(90 100) (sheet-place top)))))))

(define-application-frame resizing-frame () ()
  (:menu-bar nil)
  (:panes (canvas :application :scroll-bars nil))
  (:layouts (default canvas)))

(test ledger.window-set-inside-size
  "A frame with one pane takes the size that the pane asks for."
  (with-ledger-frame (frame 'resizing-frame :width 300 :height 400)
    (let ((pane (find-pane-named frame 'canvas)))
      (clim:window-set-inside-size pane 250 190)
      (is (equal '(250 190) (rounded-values (multiple-value-list
                                             (clim-extensions:window-inside-size pane))))))))

(test ledger.open-window-stream-cursor
  "The cursor is active but not shown unless :INITIAL-CURSOR-VISIBILITY says otherwise."
  (loop with port = (find-port :server-path '(:null))
        with clim-sys:*multiprocessing-p* = nil
        for (options visibility) in '((() :off)
                                      ((:initial-cursor-visibility :off) :off)
                                      ((:initial-cursor-visibility :on) :on)
                                      ((:initial-cursor-visibility nil) nil))
        for window = (apply #'open-window-stream :port port options)
        do (is (eq visibility (cursor-visibility (stream-text-cursor window)))
               "~S gives ~S" options (cursor-visibility (stream-text-cursor window)))
           (destroy-frame (pane-frame window))
        finally (destroy-port port)))
