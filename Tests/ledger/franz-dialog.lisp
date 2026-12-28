(defpackage #:print-order
  (:use #:clim-lisp #:clim)
  (:export #:print-order #:print-proof #:exercise-order #:exercise-fields))

(in-package #:print-order)

(define-application-frame print-order () ()
  (:menu-bar nil)
  (:panes (order :application :scroll-bars nil :display-time nil)
          (details :application :scroll-bars nil :display-time nil))
  (:layouts (normal (vertically () (300 order) details)))
  (:geometry :width 620 :height 480))

(defun order-fields (stream stock observe)
  (let ((copies (accept 'integer :stream stream :query-identifier :copies
                                 :prompt "Copies" :default 2))
        (record nil))
    (terpri stream)
    (with-room-for-graphics (stream)
      (setf record (with-output-as-presentation (stream copies 'integer)
                     (draw-rectangle* stream 0 0 (* copies 30) 36 :ink +blue+))))
    (terpri stream)
    (assert (= (* copies 30) (bounding-rectangle-width record)))
    (let ((label (present stock 'string :stream stream :view +text-field-view+)))
      (assert (equal stock (presentation-object label))))
    (terpri stream)
    (funcall observe :outer copies stock (bounding-rectangle-width record))
    (values copies stock)))

(defun edit-stock (frame stock observe)
  (let ((stream (find-pane-named frame 'details)))
    (restart-case
        (accepting-values (stream)
          (prog1 (accept 'string :stream stream :query-identifier :stock
                                 :prompt "Stock" :default stock)
            (funcall observe :inner stock)))
      (abort ()
        (funcall observe :cancelled stock)
        stock))))

(defun ask-order (frame observe)
  (let ((stream (find-pane-named frame 'order))
        (stock nil))
    (accepting-values (stream :resynchronize-every-pass t)
      (unless stock (setf stock (edit-stock frame "linen" observe)))
      (order-fields stream stock observe))))

(defun finishing-fields (stream observe &key (editor +text-editor-view+) (choices +list-pane-view+))
  (let ((notes (accept 'string :stream stream :prompt nil :query-identifier :notes
                              :default "Ready" :view editor)))
    (terpri stream)
    (let ((trim (accept '(member :square :round :bevel) :stream stream :prompt nil
                        :query-identifier :trim :default :round :view choices)))
      (funcall observe :finishing notes trim)
      (values notes trim))))

(defun ask-finishing (frame observe)
  (let ((stream (find-pane-named frame 'order)))
    (accepting-values (stream)
      (finishing-fields stream observe))))

(defun send-key (pane character)
  (queue-event pane (make-instance 'key-press-event :sheet pane
                                   :key-name (intern (string character) :keyword)
                                   :key-character character :x 0 :y 0
                                   :modifier-state +control-key+)))

(defun check-defaults (stage &rest values)
  (ecase stage
    (:outer (assert (equalp values '(2 "linen" 60))))
    (:finishing (assert (equal values '("Ready" :round))))))

(defun exercise-order (frame)
  (with-look-and-feel-realization ((frame-manager frame) frame)
    (let ((order (find-pane-named frame 'order))
          (cancelled nil))
      (flet ((check (stage &rest values)
               (case stage
                 (:inner (assert (equal values '("linen"))))
                 (:cancelled (setf cancelled t))
                 (otherwise (apply #'check-defaults stage values)))))
        (send-key (find-pane-named frame 'details) #\])
        (send-key order #\[)
        (assert (equal '(2 "linen") (multiple-value-list (ask-order frame #'check))))
        (assert cancelled)
        (send-key order #\[)
        (assert (equal '("Ready" :round) (multiple-value-list (ask-finishing frame #'check))))))))

(define-application-frame print-proof () ()
  (:menu-bar nil)
  (:panes (fields :accept-values :scroll-bars nil :display-time nil))
  (:layouts (normal fields))
  (:geometry :width 620 :height 480))

(defun exercise-fields (frame)
  (let ((stream (find-pane-named frame 'fields)))
    (with-look-and-feel-realization ((frame-manager frame) frame)
      (flet ((display-fields (frame stream)
               (declare (ignore frame))
               (order-fields stream "linen" #'check-defaults)
               (finishing-fields stream #'check-defaults)))
        (clime:accept-values-pane-displayer frame stream :displayer #'display-fields)
        (let ((children (sheet-children stream)))
          (assert (= 1 (count-if (lambda (child) (typep child 'text-editor)) children)))
          (assert (= 1 (count-if (lambda (child) (typep child 'list-pane)) children))))))))
