(in-package "CLIM-USER")

;;; CLX runs twice, with TrueType fonts and with the fonts of the X server.
(defparameter *server-paths*
  (if (string= (uiop:getenv "GUI_BACKEND") "clx")
      '((:clx-ttf) (:clx))
      (list clim-internals::*default-server-path*)))

(defparameter *characters* '(#\W #\M #\i #\j #\f #\Space))

(defparameter *styles*
  '((:fix :roman 14) (:sans-serif :roman 24) (:serif :italic 24) (:serif (:bold :italic) 18)))

(define-application-frame widths ()
  ()
  (:menu-bar nil)
  (:panes (screen :application :scroll-bars nil :display-time nil)
          (button :push-button :label "Leave"
                               :activate-callback (lambda (gadget)
                                                    (frame-exit (gadget-client gadget))))
          (field :text-field :ncolumns 20)
          (wide-field :text-field :ncolumns 80))
  (:layouts (default (vertically () button field wide-field (:fill screen))))
  (:geometry :left 0 :top 0 :width 600 :height 420))

(defun advance (sheet text style)
  (nth-value 2 (text-size sheet text :text-style style)))

(defun check-width (name style what width advance)
  (gui-log:note "~:[WRONG~;RIGHT~] ~A ~S ~A ~D, the cursor moves by ~D"
                (= width advance) name style what width advance))

(defun check-widths (name sheet medium)
  (loop for spec in *styles*
        for style = (parse-text-style spec)
        do (loop for character in *characters*
                 for text = (string character)
                 for advance = (advance medium text style)
                 for what = (char-name character)
                 do (check-width name spec what
                                 (climb:text-style-character-width style sheet character) advance)
                    (check-width name spec (format nil "~A of the medium" what)
                                 (climb:text-style-character-width style medium character)
                                 advance))
           (check-width name spec "text style" (text-style-width style sheet)
                        (advance medium "M" style))
           (assert (eq (eq (first spec) :fix) (text-style-fixed-width-p style sheet)))))

(defmethod run-frame-top-level :around ((frame widths) &key)
  (let ((path (climi::port-server-path (port frame)))
        (screen (find-pane-named frame 'screen))
        (button (find-pane-named frame 'button)))
    (assert (stream-recording-p screen))
    (with-sheet-medium (medium button)
      (check-widths (format nil "~A recording" (first path)) screen medium)
      (with-output-recording-options (screen :record nil :draw t)
        (check-widths (format nil "~A drawing" (first path)) screen medium))
      (check-widths (format nil "~A button" (first path)) button medium))
    (dolist (name '(field wide-field))
      (let ((field (find-pane-named frame name)))
        (gui-log:note "~A ~A ~D columns ~D pixels, ~S" name (first path)
                      (climi::text-editor-ncolumns field)
                      (space-requirement-min-width (compose-space field))
                      (medium-text-style field))))
    (multiple-value-bind (x y)
        (transform-position (sheet-native-transformation button)
                            (/ (bounding-rectangle-width button) 2)
                            (/ (bounding-rectangle-height button) 2))
      (gui-log:note "MEASURED ~A ~D ~D" (first path) (round x) (round y))))
  (call-next-method))

(dolist (path *server-paths*)
  (run-frame-top-level
   (make-application-frame 'widths :frame-manager (find-frame-manager :server-path path))))
(gui-log:note "FINISHED")
