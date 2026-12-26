(cl:in-package #:clim-tests)

(def-suite* :mcclim.ledger.lambda-lists
  :in :mcclim.ledger)

(defun named-arguments (operator)
  "The names of all arguments in the lambda list of OPERATOR, nested ones too."
  (let ((names '()))
    (labels ((visit (form)
               (cond ((null form))
                     ((symbolp form)
                      (push (symbol-name form) names))
                     ((consp form)
                      (visit (car form))
                      (visit (cdr form))))))
      (visit (sb-introspect:function-lambda-list (or (macro-function operator)
                                                     (fdefinition operator)))))
    names))

(defparameter *named-arguments*
  '((with-bounding-rectangle* left top right bottom)
    (accepting-values
     own-window exit-boxes initially-select-query-identifier modify-initial-query
     resynchronize-every-pass resize-frame align-prompts label scroll-bars
     x-position y-position width height command-table frame-class)
    (make-application-frame pretty-name left top right bottom width height)
    (horizontally spacing)
    (vertically spacing)
    (spacing thickness)
    (outlining thickness)
    (labelling label label-alignment)
    (make-clim-stream-pane display-after-commands)
    (formatting-item-list stream-width stream-height)
    (format-items
     stream printer presentation-type x-spacing y-spacing n-columns n-rows
     max-width max-height cell-align-x cell-align-y initial-spacing row-wise
     move-cursor record-type)))

(test ledger.named-arguments
  "Operators name the keywords that the specification gives them."
  (loop for (operator . names) in *named-arguments*
        for actual = (named-arguments operator)
        do (is (null (set-difference (mapcar #'symbol-name names) actual :test #'string=))
               "~s does not name all of ~s" operator names)))

(test ledger.named-arguments.others-still-accepted
  "Naming the keywords of the specification does not reject the others."
  (finishes (macroexpand-1 '(horizontally (:equalize-height nil :background +red+) a)))
  (finishes (macroexpand-1 '(spacing (:background +red+) a)))
  (finishes (macroexpand-1 '(accepting-values (s :own-window t :background +red+) a)))
  (is (equal '(1 4 3 1)
             (with-bounding-rectangle* (x1 nil x2 :y2 y2 :width width)
                 (make-rectangle* 1 2 3 4)
               (list x1 y2 x2 (- width 1)))))
  (is (= 4 (with-bounding-rectangle* (:y2 y2) (make-rectangle* 1 2 3 4) y2)))
  (is (= 2 (with-bounding-rectangle* (nil y1) (make-rectangle* 1 2 3 4) y1))))

(test ledger.without-scheduling
  "The form can be compiled and returns the values of its body."
  (is (equal '(1 2) (multiple-value-list
                     (funcall (compile nil '(lambda ()
                                             (clim-sys:without-scheduling
                                               (values 1 2)))))))))
