(in-package "CLIM-USER")

(define-application-frame shown-fields ()
  ((rows :initform 2 :accessor rows))
  (:menu-bar nil)
  (:command-table (shown-fields :inherit-from (accept-values-pane)))
  (:panes (keys :application :scroll-bars nil :max-height 20 :min-height 20 :height 20)
          (fields :accept-values :display-time :command-loop :scroll-bars nil
                                 :display-function '(clime:accept-values-pane-displayer
                                                     :displayer display-shown-fields)))
  (:layouts (default (vertically () keys (+fill+ fields))))
  (:geometry :left 0 :top 0 :width 500 :height 400))

(defun display-shown-fields (frame pane)
  (dotimes (row (rows frame))
    (accept 'string :stream pane :prompt (format nil "Field ~D" row) :default "one"
                    :query-identifier (list row "given"))
    (fresh-line pane)
    (accept 'string :stream pane :prompt "without a default"
                    :query-identifier (list row "missing"))
    (fresh-line pane)))

(defun note-shown-fields (frame)
  (let ((pane (find-pane-named frame 'fields)))
    (gui-log:note "SHOWN ~S" (loop for field in (sort (copy-list (sheet-children pane)) #'<
                                                      :key (lambda (sheet)
                                                             (nth-value 1 (transform-position
                                                                           (sheet-transformation sheet)
                                                                           0 0))))
                                   collect (gadget-value field)))))

(defmethod run-frame-top-level ((frame shown-fields) &key &allow-other-keys)
  (redisplay-frame-panes frame :force-p t)
  (note-shown-fields frame)
  (let ((keys (find-pane-named frame 'keys)))
    (climi::with-input-focus (keys)
      (dolist (rows '(2 3 1 2))
        (read-gesture :stream keys)
        (setf (rows frame) rows)
        (redisplay-frame-panes frame)
        (note-shown-fields frame))
      (read-gesture :stream keys))))

(run-frame-top-level (make-application-frame 'shown-fields))
