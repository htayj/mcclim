(in-package "CLIM-USER")

(defvar *cached*)

(define-application-frame table-then-text ()
  ((rows :initform (loop for i below 6 collect i) :accessor rows))
  (:menu-bar nil)
  (:panes (cached :application :display-function '(display-rows t) :incremental-redisplay t
                               :end-of-page-action :allow :width 200 :height 250)
          (plain :application :display-function '(display-rows nil)
                              :end-of-page-action :allow :width 200 :height 250)
          (interactor :interactor :height 100))
  (:layouts (default (vertically () (horizontally () cached plain) interactor)))
  (:geometry :left 0 :top 0))

(defmacro possibly-cached ((stream id value) &body body)
  `(flet ((body () ,@body))
     (if *cached*
         (updating-output (,stream :unique-id ,id :cache-value ,value) (body))
         (body))))

(defun display-rows (frame pane *cached*)
  (let* ((rows (rows frame))
         (table (formatting-table (pane)
                  (dolist (row rows)
                    (possibly-cached (pane row row)
                      (formatting-row (pane)
                        (formatting-cell (pane) (format pane "row ~D" row))
                        (formatting-cell (pane) (format pane "~D" (* row row))))))))
         (bottom (bounding-rectangle-max-y table)))
    (possibly-cached (pane 'total (length rows))
      (format pane "~%~D rows" (length rows)))
    (multiple-value-bind (x y) (stream-cursor-position pane)
      (gui-log:note "~:[PLAIN~;CACHED~] ~D rows: text ~A the table, cursor ~D ~D" *cached*
                    (length rows) (if (<= bottom y) "below" "in") (round x) (round y)))))

(define-table-then-text-command (com-drop :name t) ()
  (setf (rows *application-frame*) (remove 2 (rest (rows *application-frame*)))))

(define-table-then-text-command (com-grow :name t) ()
  (setf (rows *application-frame*) (loop for i below 100 collect i)))

(define-table-then-text-command (com-leave :name t) ()
  (frame-exit *application-frame*))

(run-frame-top-level (make-application-frame 'table-then-text))
